"""ViceFM Live AI Radio Engine (Public Standalone Edition v21).

Features:
  - Real FM Hot-Clock (~85% uninterrupted music, 2-5 songs per block, 75% solo host, rare 30+ min long dialogues)
  - Strict GTA VI / Leonida Universe Lore Sanitizer + Semantic Anti-Repeat
  - In-game clock & weather awareness via `vicefm.luau` (`vise.log`)
  - Zero-shot voice cloning via Fish Audio (drop your own `voices/host_a.flac` + `voices/host_b.flac`)
    OR built-in Gemini 3.8 Flash TTS Russian voices (works on free Gemini API key!)
  - Graceful offline fallback (uninterrupted music if internet/API is unavailable)
  - 0% GPU usage (pure NumPy studio mastering)
"""
from __future__ import annotations

import asyncio
import base64
import hashlib
import io
import json
import logging
import os
import random
import re
import struct
import time
from pathlib import Path
from typing import List, Optional, Tuple

import aiohttp
import numpy as np
import soundfile as sf
try:
    from dotenv import load_dotenv
except ImportError:
    def load_dotenv(path=None):
        p = Path(path) if path else Path('.env')
        if p.exists():
            for line in p.read_text(encoding='utf-8-sig', errors='ignore').splitlines():
                line = line.strip()
                if line and not line.startswith('#') and '=' in line:
                    k, v = line.split('=', 1)
                    os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))

import gta_lore_db as lore
import radio_fx

RADIO_DIR = Path(__file__).resolve().parent
REPO_DIR = RADIO_DIR.parent
load_dotenv(RADIO_DIR / '.env')

CFG_PATH = REPO_DIR / 'config' / 'gta6_mods_config.json'
HISTORY_PATH = RADIO_DIR / 'broadcast.json'
CACHE_DIR = RADIO_DIR / 'fish_cache'
VOICES_DIR = RADIO_DIR / 'voices'

def _load_cfg() -> dict:
    if CFG_PATH.exists():
        try:
            return json.loads(CFG_PATH.read_text(encoding='utf-8')).get('radio', {})
        except Exception:
            pass
    return {}

RADIO_CFG = _load_cfg()
STATION_NAME = os.getenv('STATION_NAME') or RADIO_CFG.get('station_name', 'Русский Вайс-Сити')
HOST_A_NAME = os.getenv('HOST_A_NAME', 'Настя')
HOST_B_NAME = os.getenv('HOST_B_NAME', 'Антон')
COHOST_ENABLED = os.getenv('COHOST_ENABLED', '1').strip().lower() not in ('0', 'false', 'no', 'off')

GEMINI_API_BASE = 'https://generativelanguage.googleapis.com/v1beta/models/'
GEMINI_INTERACTIONS_URL = 'https://generativelanguage.googleapis.com/v1beta/interactions'
FISH_API_URL = 'https://api.fish.audio/v1/tts'

GEMINI38_TTS_MODELS = ('gemini-3.8-flash-tts', 'gemini-3.8-flash-lite-tts')
GEMINI38_PUBLIC_VOICES = {
    'host_a': 'ru-ru-podcaster-1',
    'host_b': 'ru-ru-concierge-1',
}

TARGET_SR = 44100
FM_PRESET = 'podcast_clean_v12'
CACHE_PREFIX = 'vicefm_v21_'

_cool: dict[str, float] = {}
_session: Optional[aiohttp.ClientSession] = None
_session_loop = None

try:
    recent: dict = json.loads(HISTORY_PATH.read_text(encoding='utf-8'))
except Exception:
    recent = {}


def commit() -> None:
    try:
        tmp = HISTORY_PATH.with_suffix('.tmp')
        tmp.write_text(json.dumps(recent, ensure_ascii=False, indent=1), encoding='utf-8')
        os.replace(tmp, HISTORY_PATH)
    except OSError:
        pass


def choose(key: str, seq: list):
    hist = recent.setdefault(key, [])
    pool = [s for s in seq if s not in hist[-min(12, len(seq) - 1):]] if len(seq) > 1 else list(seq)
    val = random.choice(pool or seq)
    recent[key] = (hist + [val])[-18:]
    return val


async def _http() -> aiohttp.ClientSession:
    global _session, _session_loop
    loop = asyncio.get_running_loop()
    if _session is None or _session.closed or _session_loop is not loop:
        conn = aiohttp.TCPConnector(limit=8, ttl_dns_cache=300, keepalive_timeout=60)
        _session = aiohttp.ClientSession(connector=conn)
        _session_loop = loop
    return _session


async def close_http() -> None:
    global _session
    if _session and not _session.closed:
        await _session.close()
    _session = None


def parse_track_key(key: str) -> Tuple[str, str]:
    if ' / ' in key:
        title, artist = key.split(' / ', 1)
    elif ' - ' in key:
        artist, title = key.split(' - ', 1)
    else:
        title, artist = key, ''
    title = re.sub(r'\s*[\[(].*?[\])]', '', title).strip() or title.strip()
    artist = re.sub(r'\s*(?:feat\.?|ft\.?|featuring)\s+.*$', '', artist[:96], flags=re.I).strip(' ,-&')
    return title, artist


_HOUR_CARDINAL = {
    0: 'двенадцать', 1: 'час', 2: 'два', 3: 'три', 4: 'четыре', 5: 'пять',
    6: 'шесть', 7: 'семь', 8: 'восемь', 9: 'девять', 10: 'десять', 11: 'одиннадцать', 12: 'двенадцать',
}
_HOUR_GEN_NEXT = {
    1: 'первого', 2: 'второго', 3: 'третьего', 4: 'четвёртого', 5: 'пятого', 6: 'шестого',
    7: 'седьмого', 8: 'восьмого', 9: 'девятого', 10: 'десятого', 11: 'одиннадцатого', 12: 'двенадцатого',
}
_MIN_5 = {5: 'ноль пять', 10: 'десять', 15: 'пятнадцать', 20: 'двадцать', 25: 'двадцать пять', 35: 'тридцать пять', 40: 'сорок', 45: 'сорок пять', 50: 'пятьдесят'}


def _daypart(h24: int) -> str:
    h = h24 % 24
    return 'ночи' if h < 5 else ('утра' if h < 12 else ('дня' if h < 17 else 'вечера'))


def format_russian_time(hour: int, minute: int) -> str:
    if hour < 0:
        return ''
    total = (hour % 24) * 60 + max(0, min(59, minute))
    rounded = int(((total + 2) // 5) * 5) % (24 * 60)
    h, m = rounded // 60, rounded % 60
    h12 = 12 if (h % 12) == 0 else (h % 12)
    dp = _daypart(h)
    if m == 0:
        return 'ровно полночь' if h == 0 else ('ровно полдень' if h == 12 else f'ровно {_HOUR_CARDINAL[h12]} {dp}')
    if m == 30:
        nh = (h + 1) % 24
        nh12 = 12 if (nh % 12) == 0 else (nh % 12)
        return f'половина {_HOUR_GEN_NEXT[nh12]} {_daypart(nh)}'
    if m == 55:
        nh = (h + 1) % 24
        nh12 = 12 if (nh % 12) == 0 else (nh % 12)
        return 'почти полночь' if nh == 0 else ('почти полдень' if nh == 12 else f'почти {_HOUR_CARDINAL[nh12]} {_daypart(nh)}')
    mw = _MIN_5.get(m, str(m))
    return f'двенадцать {mw} ночи' if h == 0 else f'{_HOUR_CARDINAL[h12]} {mw} {dp}'


def read_studio_env(vise_log_path: Optional[Path] = None) -> dict:
    p = vise_log_path or (Path(os.getenv('VISE_LOG_PATH', '')) if os.getenv('VISE_LOG_PATH') else None)
    if not p or not p.exists() or (time.time() - p.stat().st_mtime > 60):
        return {}
    try:
        with p.open('rb') as f:
            f.seek(max(0, p.stat().st_size - 16384))
            lines = f.read().decode('utf-8', 'ignore').splitlines()[-30:]
        vice_lines = [l for l in lines if 'vicefm ' in l]
        if not vice_lines:
            return {}
        kv = {k: int(v) for k, v in re.findall(r'([a-z]+)=(-?\d+)', vice_lines[-1])}
        hour, minute = kv.get('hour', -1), kv.get('min', 0)
        rain, wind = kv.get('rain', 0), kv.get('wind', 3)
        facts = []
        if rain >= 60:
            facts.append('За окном студии тропический ливень и мокрый асфальт')
        elif rain >= 12:
            facts.append('За окном студии идёт дождь')
        elif wind >= 16:
            facts.append('С океана дует свежий шквалистый ветер')
        else:
            facts.append('За окном студии сухо и ясно')
        clk, greet, tod = '', '', 'day'
        if hour >= 0:
            clk = format_russian_time(hour, minute)
            if hour < 5 or hour >= 23:
                greet, tod = 'ночной эфир', 'night'
            elif hour < 12:
                greet, tod = 'доброе утро', 'morning'
            elif hour < 17:
                greet, tod = 'добрый день', 'day'
            else:
                greet, tod = 'добрый вечер', 'evening'
            facts.append(f'В Вайс-Сити сейчас {clk}')
        return {'facts': facts, 'hour': hour, 'minute': minute, 'rain': rain, 'wind': wind,
                'clock_spoken': clk, 'greeting': greet, 'tod_bucket': tod}
    except Exception:
        return {}


ULTRA_SHORT_SOLO = [
    'А дальше — {a}, «{t}».',
    'Дальше в эфире {a} — «{t}».',
    'На волне «{st}» — {a}, «{t}».',
    '{a}, «{t}». Поехали.',
    'В колонках {a}, «{t}».',
    'Продолжаем музыкальный блок — {a}, «{t}».',
]
JINGLE_LINES = [
    'Это «{st}». Лучшая музыка Вайс-Сити без лишней болтовни.',
    '«{st}» — твой саундтрек по всему штату Леонида.',
    'Вы слушаете «{st}». Больше музыки, меньше суеты.',
    '«{st}» — от Оушен-Бич до Порт-Геллхорна.',
]
GTA_COMMERCIALS = [
    'Жажда на Вайс-Бич? Открой ледяную иКолу — вкус, который бодрит сильнее кондиционера на максимуме.',
    'Спранк — сущность жизни! Банка холодного Спранка вернёт тебя в строй в любой пробке Леониды.',
    'Проголодался? Заезжай в Бургер Шот — двойной Блидер-бургер и картошка, которые реально утоляют голод.',
    'Клакин Белл в Вайс-Сити: хрустящая курочка круглосуточно, без лишних вопросов.',
    'Амму-Нация — защищаем покой жителей Леониды на каждом углу.',
]
GTA_NEWS = [
    'Короткая сводка Уизел Ньюз: на центральной дамбе Вайс-Сити перевернулся фургон с ящиками Писвассера — движение замедлилось, но водители никуда не спешат.',
    'Новости Леониды: в магазин на Вайс-Бич снова зашёл турист с ручным аллигатором. Полиция Вайс-Сити просит оставлять питомцев дома.',
    'Из сводки Уизел Ньюз: мэрия Вайс-Сити обсуждает новый сбор за шумные спорткары на Оушен-Драйв, приехав на заседание на четырёх внедорожниках Вапид.',
    'В Порт-Геллхорне таможня вскрыла контейнер с надписью «органический кофе», а внутри оказались три тонны контрабандных фейерверков.',
    'На Старфиш-Айленд элитный автосалон поймали на продаже утопленных после шторма купе Гротти под видом лимитированной серии.',
]


DUO_BANTER = [
    (
        'В Вайс-Сити сейчас отличное настроение, правда, {hb}?',
        'Абсолютно, {ha}! Не будем тянуть — дальше в эфире {a}, «{t}».',
    ),
    (
        '{hb}, как тебе этот вайб? Идеально для поездки по Оушен-Драйв!',
        'Согласен, {ha}! С вами «{st}» — включаем {a}, «{t}».',
    ),
    (
        'Вы слушаете «{st}», в студии {ha} и {hb}. Пора добавить громкости!',
        'Да, {ha}, погнали — дальше звучит {a}, «{t}».',
    ),
    (
        'Ну что, {hb}, ещё пару треков без перерыва?',
        'Легко, {ha}! На волне «{st}» — {a}, «{t}».',
    ),
]


def _decide_break(env: dict, force: bool = False) -> dict:
    now = time.time()
    pacing = RADIO_CFG.get('pacing', {})
    min_gap = int(pacing.get('min_tracks_between_breaks', 2))
    max_gap = int(pacing.get('max_tracks_between_breaks', 5))
    long_cd = float(pacing.get('long_dialogue_min_interval_min', 30.0)) * 60.0
    news_cd = float(pacing.get('news_min_interval_min', 14.0)) * 60.0
    ad_cd = float(pacing.get('ad_min_interval_min', 18.0)) * 60.0

    silent = int(recent.get('tracks_silent', 0))
    gap = int(recent.get('target_gap', 0))
    if gap < min_gap or gap > max_gap:
        gap = random.randint(min_gap, max_gap)
        recent['target_gap'] = gap

    if not force and silent < gap:
        recent['tracks_silent'] = silent + 1
        if silent >= 1 and random.random() < 0.18:
            return {'kind': 'ultra_short'}
        return {'kind': 'none'}

    recent['tracks_silent'] = 0
    recent['target_gap'] = random.randint(min_gap, max_gap)
    last_k = recent.get('last_kind', '')
    pool = [('ultra_short', 38), ('jingle', 18), ('weather', 12)]
    if now - float(recent.get('last_news_ts', 0)) >= news_cd and last_k != 'news':
        pool.append(('news', 10))
    if now - float(recent.get('last_ad_ts', 0)) >= ad_cd and last_k != 'ad':
        pool.append(('ad', 8))
    cohost = os.getenv('COHOST_ENABLED', '1').strip().lower() not in ('0', 'false', 'no', 'off')
    if cohost and last_k != 'duo_quick':
        pool.append(('duo_quick', 16))
    if cohost and os.getenv('USE_GEMINI_AI', '0').strip().lower() not in ('0', 'false', 'no', 'off') and os.getenv('GEMINI_API_KEY') and now - float(recent.get('last_long_ts', 0)) >= long_cd and last_k != 'long_dialogue':
        pool.append(('long_dialogue', 4))

    r = random.uniform(0, sum(w for _, w in pool))
    acc = 0.0
    chosen = 'ultra_short'
    for k, w in pool:
        acc += w
        if r <= acc:
            chosen = k
            break
    recent['last_kind'] = chosen
    if chosen == 'news': recent['last_news_ts'] = now
    if chosen == 'ad': recent['last_ad_ts'] = now
    if chosen == 'long_dialogue': recent['last_long_ts'] = now
    return {'kind': chosen}


def _pick_host() -> str:
    if os.getenv('COHOST_ENABLED', '1').strip().lower() in ('0', 'false', 'no', 'off'):
        return 'host_a'
    cur = recent.get('shift_host', 'host_a')
    cnt = int(recent.get('shift_cnt', 0)) + 1
    if cnt >= random.randint(2, 4):
        cur = 'host_b' if cur == 'host_a' else 'host_a'
        cnt = 0
    recent['shift_host'] = cur
    recent['shift_cnt'] = cnt
    return cur


def _mp_pack(obj) -> bytes:
    if obj is None: return b'\xc0'
    if isinstance(obj, bool): return b'\xc3' if obj else b'\xc2'
    if isinstance(obj, int):
        if 0 <= obj <= 127: return bytes([obj])
        if -32 <= obj < 0: return bytes([obj & 0xff])
        return b'\xd3' + struct.pack('>q', obj)
    if isinstance(obj, float): return b'\xcb' + struct.pack('>d', obj)
    if isinstance(obj, bytes):
        n = len(obj)
        if n < 256: return b'\xc4' + struct.pack('>B', n) + obj
        if n < 65536: return b'\xc5' + struct.pack('>H', n) + obj
        return b'\xc6' + struct.pack('>I', n) + obj
    if isinstance(obj, str):
        b = obj.encode('utf-8'); n = len(b)
        if n < 32: return bytes([0xa0 | n]) + b
        if n < 256: return b'\xd9' + struct.pack('>B', n) + b
        if n < 65536: return b'\xda' + struct.pack('>H', n) + b
        return b'\xdb' + struct.pack('>I', n) + b
    if isinstance(obj, (list, tuple)):
        n = len(obj)
        hdr = bytes([0x90 | n]) if n < 16 else (b'\xdc' + struct.pack('>H', n))
        return hdr + b''.join(_mp_pack(v) for v in obj)
    if isinstance(obj, dict):
        n = len(obj)
        hdr = bytes([0x80 | n]) if n < 16 else (b'\xde' + struct.pack('>H', n))
        return hdr + b''.join(_mp_pack(k) + _mp_pack(v) for k, v in obj.items())
    raise TypeError(type(obj))


def _decode_audio(raw: bytes, target_sr: int = TARGET_SR) -> np.ndarray:
    x, sr = sf.read(io.BytesIO(raw), dtype='float32')
    if x.ndim > 1:
        x = x.mean(axis=1)
    if sr == target_sr:
        return x.astype(np.float32, copy=False)
    n_out = max(1, int(round(len(x) * float(target_sr) / sr)))
    spec = np.fft.rfft(x)
    out_spec = np.zeros(n_out // 2 + 1, dtype=np.complex64)
    n_keep = min(len(spec), len(out_spec))
    out_spec[:n_keep] = spec[:n_keep]
    return (np.fft.irfft(out_spec, n=n_out).astype(np.float32) * (n_out / len(x)))


def _master_stereo(x_mono: np.ndarray, sr: int = TARGET_SR, target_rms: float = 0.074) -> np.ndarray:
    x = np.asarray(x_mono, dtype=np.float32)
    x = x - float(np.mean(x))
    nz = np.where(np.abs(x) > 0.003)[0]
    if len(nz) > 400:
        x = x[max(0, int(nz[0]) - int(sr * 0.035)):min(len(x), int(nz[-1]) + int(sr * 0.14))]
    env = radio_fx._envelope_rms(x, sr, win_ms=90.0, hop_ms=16.0, smooth_taps=9)
    x = x * np.clip((0.11 / np.maximum(env, 0.022)) ** 0.28, 0.72, 1.45).astype(np.float32)
    act = x[np.abs(x) > 0.012]
    rms = float(np.sqrt(np.mean(act * act)) + 1e-8) if len(act) > 800 else float(np.sqrt(np.mean(x * x)) + 1e-8)
    x = x * (target_rms / rms)
    if float(np.max(np.abs(x))) > 0.42:
        x = (np.tanh(x / 0.42) * 0.42).astype(np.float32)
    return np.column_stack([x, x]).astype(np.float32)


def _load_local_voice_ref(speaker: str) -> list:
    mode = os.getenv('VOICE_MODE', 'preset_anton_nastya').strip().lower()
    if mode == 'custom':
        search_dirs = [VOICES_DIR / 'custom', VOICES_DIR]
    elif mode == 'preset_anton_nastya':
        search_dirs = [VOICES_DIR / 'presets' / 'anton_nastya']
    else:
        return []
    refs = []
    for d in search_dirs:
        if not d.exists():
            continue
        for ext in ('flac', 'wav'):
            for p in sorted(d.glob(f'{speaker}*.{ext}'))[:2]:
                txt_p = p.with_suffix('.txt')
                txt = txt_p.read_text(encoding='utf-8').strip() if txt_p.exists() else ''
                refs.append({'audio': p.read_bytes(), 'text': txt})
        if refs:
            break
    return refs


async def _synth_fish(turns: List[Tuple[str, str]]) -> Tuple[np.ndarray, int]:
    api_key = os.getenv('FISH_API_KEY', '').strip()
    if not api_key or _cool.get('fish', 0) > time.monotonic():
        raise RuntimeError('Fish API key missing or cooling down')
    sess = await _http()

    async def one(sp: str, txt: str):
        refs = _load_local_voice_ref(sp)
        vid = os.getenv('FISH_VOICE_HOST_A' if sp == 'host_a' else 'FISH_VOICE_HOST_B', '').strip()
        if refs:
            model = 's2.1-pro-free' if sp == 'host_a' else 's3-pro-free'
            body = _mp_pack({'text': txt, 'references': refs, 'format': 'wav', 'temperature': 0.50, 'top_p': 0.68, 'normalize': True})
            headers = {'Authorization': f'Bearer {api_key}', 'Content-Type': 'application/msgpack', 'model': model}
            kw = {'data': body}
        elif vid:
            headers = {'Authorization': f'Bearer {api_key}', 'Content-Type': 'application/json', 'model': 's3-pro-free'}
            kw = {'json': {'text': txt, 'reference_id': vid, 'format': 'wav', 'temperature': 0.52, 'top_p': 0.70, 'normalize': True}}
        else:
            raise RuntimeError('No local voice ref or Fish voice ID configured')
        async with sess.post(FISH_API_URL, headers=headers, timeout=aiohttp.ClientTimeout(total=18), **kw) as r:
            if r.status != 200:
                _cool['fish'] = time.monotonic() + (300 if r.status in (401, 403) else 60)
                raise RuntimeError(f'fish HTTP {r.status}')
            return await asyncio.to_thread(_decode_audio, await r.read(), TARGET_SR)

    wavs = await asyncio.gather(*(one(sp, txt) for sp, txt in turns))
    if len(wavs) == 1:
        return (await asyncio.to_thread(_master_stereo, wavs[0], TARGET_SR), TARGET_SR)
    sp_mapped = ['nastya' if sp == 'host_a' else 'anton' for sp, _ in turns]
    y = await asyncio.to_thread(radio_fx.master_dialogue, wavs, sp_mapped, [t for _, t in turns], TARGET_SR, FM_PRESET)
    return (y, TARGET_SR)


async def _synth_gemini(turns: List[Tuple[str, str]]) -> Tuple[np.ndarray, int]:
    api_key = os.getenv('GEMINI_API_KEY', '').strip()
    if not api_key:
        raise RuntimeError('GEMINI_API_KEY not set')
    sess = await _http()
    names = {'host_a': HOST_A_NAME, 'host_b': HOST_B_NAME}
    items = [{'type': 'text', 'text': txt, 'annotations': [{'type': 'speech_metadata', 'speaker': names[sp], 'style': 'natural warm Russian FM radio host'}]} for sp, txt in turns]
    uniq = list(dict.fromkeys(sp for sp, _ in turns))
    if len(uniq) == 1:
        speech_cfg = [{'voice': GEMINI38_PUBLIC_VOICES[uniq[0]]}]
        for it in items:
            it['annotations'][0].pop('speaker', None)
    else:
        speech_cfg = {'speakers': [{'speaker': names[sp], 'voice': GEMINI38_PUBLIC_VOICES[sp]} for sp in uniq]}

    for model in GEMINI38_TTS_MODELS:
        if _cool.get(model, 0) > time.monotonic():
            continue
        body = {'model': model, 'input': [{'type': 'user_input', 'content': items}], 'response_format': {'type': 'audio'}, 'generation_config': {'speech_config': speech_cfg}}
        async with sess.post(GEMINI_INTERACTIONS_URL, headers={'x-goog-api-key': api_key, 'Content-Type': 'application/json'}, json=body, timeout=aiohttp.ClientTimeout(total=22)) as r:
            if r.status == 200:
                resp = await r.json()
                for step in reversed(resp.get('steps', [])):
                    for c in reversed(step.get('content', [])):
                        if c.get('type') == 'audio' and c.get('data'):
                            x = await asyncio.to_thread(_decode_audio, base64.b64decode(c['data']), TARGET_SR)
                            return (await asyncio.to_thread(_master_stereo, x, TARGET_SR), TARGET_SR)
            _cool[model] = time.monotonic() + (300 if r.status == 403 else 60)
    raise RuntimeError('Gemini TTS unavailable')


async def _synth_edge(turns: List[Tuple[str, str]]) -> Tuple[np.ndarray, int]:
    """Free Russian neural TTS via Microsoft Edge-TTS (works in Russia with NO API key and NO VPN)."""
    import edge_tts
    voices = {'host_a': 'ru-RU-SvetlanaNeural', 'host_b': 'ru-RU-DmitryNeural'}
    wavs = []
    for sp, txt in turns:
        clean_txt = txt.replace('«', '"').replace('»', '"').replace('—', '-').strip()
        buf = bytearray()
        last_err = None
        for attempt in range(3):
            buf.clear()
            try:
                comm = edge_tts.Communicate(
                    clean_txt,
                    voices.get(sp, 'ru-RU-SvetlanaNeural'),
                    rate='+4%',
                    connect_timeout=8,
                    receive_timeout=12,
                )
                async for chunk in comm.stream():
                    if chunk.get('type') == 'audio':
                        buf.extend(chunk['data'])
                if buf:
                    break
            except Exception as e:
                last_err = e
                await asyncio.sleep(0.45 * (attempt + 1))
        if not buf:
            raise RuntimeError(f'edge-tts failed after retries: {last_err}')
        x = await asyncio.to_thread(_decode_audio, bytes(buf), TARGET_SR)
        wavs.append(x)
    if len(wavs) == 1:
        return (await asyncio.to_thread(_master_stereo, wavs[0], TARGET_SR), TARGET_SR)
    sp_mapped = ['nastya' if sp == 'host_a' else 'anton' for sp, _ in turns]
    y = await asyncio.to_thread(radio_fx.master_dialogue, wavs, sp_mapped, [t for _, t in turns], TARGET_SR, FM_PRESET)
    return (y, TARGET_SR)


async def synthesize(turns: List[Tuple[str, str]]) -> Tuple[np.ndarray, int]:
    mode = os.getenv('VOICE_MODE', 'preset_anton_nastya').strip().lower()
    use_gemini = os.getenv('USE_GEMINI_AI', '0').strip().lower() not in ('0', 'false', 'no', 'off')
    if mode in ('preset_anton_nastya', 'custom') and os.getenv('FISH_API_KEY', '').strip():
        try:
            return await _synth_fish(turns)
        except Exception as e:
            logging.warning('Fish TTS unavailable (%s), falling back', e)
    if mode == 'gemini_default' or (use_gemini and os.getenv('GEMINI_API_KEY', '').strip()):
        try:
            return await _synth_gemini(turns)
        except Exception as e:
            logging.warning('Gemini TTS unavailable (%s), falling back to Edge-TTS', e)
    return await _synth_edge(turns)


async def make_break(key: str, vise_log_path: Optional[Path] = None, force: bool = False) -> Optional[Tuple[np.ndarray, int]]:
    if not RADIO_CFG.get('enabled', True):
        return None
    title, artist = parse_track_key(key)
    env = read_studio_env(vise_log_path)
    plan = _decide_break(env, force=force)
    kind = plan['kind']
    if kind == 'none':
        commit()
        return None

    sp = _pick_host()
    ha = os.getenv('HOST_A_NAME', HOST_A_NAME).strip() or 'Настя'
    hb = os.getenv('HOST_B_NAME', HOST_B_NAME).strip() or 'Антон'
    st = os.getenv('STATION_NAME', STATION_NAME).strip() or 'Русский Вайс-Сити'
    cohost = os.getenv('COHOST_ENABLED', '1').strip().lower() not in ('0', 'false', 'no', 'off')

    if kind in ('duo_quick', 'long_dialogue') and cohost:
        p1, p2 = choose('duo', DUO_BANTER)
        t1 = p1.format(st=st, ha=ha, hb=hb, a=artist or 'отличный трек', t=title)
        t2 = p2.format(st=st, ha=ha, hb=hb, a=artist or 'отличный трек', t=title)
        t1, _ = lore.sanitize_gta_lore(t1, exempt_phrases=(title, artist, ha, hb))
        t2, _ = lore.sanitize_gta_lore(t2, exempt_phrases=(title, artist, ha, hb))
        clip = await synthesize([('host_a', t1), ('host_b', t2)])
        recent['recent_texts'] = (recent.get('recent_texts', []) + [t1 + ' ' + t2])[-24:]
        commit()
        return clip

    if kind == 'ultra_short':
        txt = choose('ultra', ULTRA_SHORT_SOLO).format(st=st, a=artist or 'отличный трек', t=title)
    elif kind == 'jingle':
        txt = choose('jingle', JINGLE_LINES).format(st=st)
    elif kind == 'weather':
        if env.get('rain', 0) >= 25:
            txt = f'В Вайс-Сити сейчас дождь и мокрые дороги, будьте аккуратнее за рулём. А дальше — {artist}, «{title}».'
        else:
            txt = f'В Вайс-Сити отличная погода и сухой асфальт. Дальше в эфире — {artist}, «{title}».'
    elif kind == 'news':
        cands = [n for n in GTA_NEWS if not lore.is_semantically_repetitive(n, recent.get('recent_texts', []))]
        body = choose('news', cands or GTA_NEWS)
        txt = f'{body} А дальше — {artist}, «{title}».' if artist else body
    elif kind == 'ad':
        cands = [a for a in GTA_COMMERCIALS if not lore.is_semantically_repetitive(a, recent.get('recent_texts', []))]
        txt = choose('ad', cands or GTA_COMMERCIALS)
    else:
        txt = choose('ultra', ULTRA_SHORT_SOLO).format(st=st, a=artist or 'отличный трек', t=title)

    txt, _ = lore.sanitize_gta_lore(txt, exempt_phrases=(title, artist, ha, hb))
    clip = await synthesize([(sp, txt)])
    recent['recent_texts'] = (recent.get('recent_texts', []) + [txt])[-24:]
    commit()
    return clip
