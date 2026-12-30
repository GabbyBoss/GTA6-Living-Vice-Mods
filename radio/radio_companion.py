"""ViceFM Live Radio Companion (Public Standalone Edition).

Auto-detects running GTA VI compatibility layers (`vodka.exe`, `vodka-continued.exe`, `tequila.exe`),
watches `plugins/yandex_radio.log` + `vise.log`, smoothly ducks audio during host breaks,
maintains a continuous virtual station timeline, and falls back to uninterrupted music if offline.
"""
from __future__ import annotations

import asyncio
import ctypes as ct
import io
import logging
import math
import os
import sys
import time
import winsound
from pathlib import Path
from typing import Optional, Tuple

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

import vice_radio_engine as engine

RADIO_DIR = Path(__file__).resolve().parent
load_dotenv(RADIO_DIR / '.env')

TARGET_EXES = (
    'vodka.exe', 'vodka-continued.exe', 'tequila.exe',
    'americas.exe', 'gta6.exe', 'gtavi.exe', 'recomp.exe',
    'game_scarlett_master.exe',
)
TARGET_EXE_KEYWORDS = ('vodka', 'tequila', 'americas', 'gta6', 'gtavi', 'scarlett')
EXCLUDED_EXE_KEYWORDS = ('launcher', 'setup', 'installer', 'updater', 'crash', 'unins', 'radio')
GAME_WINDOW_KEYWORDS = ('vodka', 'americas', 'gta vi', 'gta 6', 'grand theft auto', 'tequila', 'scarlett')
DUCK_DEPTH = 0.34

K = ct.WinDLL('kernel32', use_last_error=True)
U = ct.WinDLL('user32')
K.OpenProcess.restype = K.CreateMutexW.restype = U.GetForegroundWindow.restype = ct.c_void_p

_radio_pid = 0


def _is_game_exe(name_lower: str) -> bool:
    custom = os.getenv('GAME_EXE_NAME', '').strip().lower()
    if custom and name_lower == custom:
        return True
    if any(bad in name_lower for bad in EXCLUDED_EXE_KEYWORDS):
        return False
    if name_lower in TARGET_EXES:
        return True
    return name_lower.endswith('.exe') and any(kw in name_lower for kw in TARGET_EXE_KEYWORDS)


def find_game_processes() -> list[Tuple[int, Path]]:
    ids = (ct.c_ulong * 4096)()
    nb = ct.c_ulong()
    ct.windll.psapi.EnumProcesses(ids, ct.sizeof(ids), ct.byref(nb))
    found: list[Tuple[int, Path]] = []
    for pid in ids[: nb.value // 4]:
        h = ct.c_void_p(K.OpenProcess(0x1000, 0, pid))
        if not h:
            continue
        try:
            buf = ct.create_unicode_buffer(1024)
            sz = ct.c_ulong(1024)
            if K.QueryFullProcessImageNameW(h, 0, buf, ct.byref(sz)):
                p = Path(buf.value)
                if _is_game_exe(p.name.lower()):
                    found.append((int(pid), p))
        finally:
            K.CloseHandle(h)
    return found


def find_game_process() -> Optional[Tuple[int, Path]]:
    procs = find_game_processes()
    return procs[0] if procs else None


def is_foreground(pid: int, extra_pids: Optional[set[int]] = None) -> bool:
    hwnd = ct.c_void_p(U.GetForegroundWindow())
    if not hwnd:
        return False
    x = ct.c_ulong()
    U.GetWindowThreadProcessId(hwnd, ct.byref(x))
    if x.value == pid or (extra_pids and x.value in extra_pids):
        return True
    try:
        tbuf = ct.create_unicode_buffer(256)
        if U.GetWindowTextW(hwnd, tbuf, 256) > 0:
            title_l = tbuf.value.lower()
            if any(kw in title_l for kw in GAME_WINDOW_KEYWORDS) and not any(
                bad in title_l for bad in ('браузер', 'browser', 'chrome', 'edge', 'firefox', 'github', 'playground', 'libertycity', 'mapgenie')
            ):
                return True
    except Exception:
        pass
    return False


class YandexLogState:
    """Tracks native yandex_radio.asi state independently so it NEVER clobbers SMTC mode."""
    def __init__(self) -> None:
        self.on = False
        self.play = False
        self.paused = False
        self.key = ''
        self.pending = ''
        self.counter = 0
        self.stamp = 0.0

    def feed(self, line: str):
        if 'game_paused=true' in line:
            self.paused = True
        elif 'game_paused=false' in line:
            self.paused = False

        if any(s in line for s in ('link: sent next song', 'link: sent previous song', 'собираем музыку', 'Collecting music')):
            self.key = self.pending = ''
            self.stamp = time.monotonic()
            return None
        if any(s in line for s in ('guard: game ', 'inject: feeding off', 'link: ours=false', 'game_paused=true', 'radio_on=false')):
            self.on = self.play = False
            self.pending = self.key = ''
        elif 'link: song text -> ' in line:
            k = line.split('link: song text -> ', 1)[1].strip()
            self.pending = k if k.strip(' /') else ''
            if not self.pending:
                self.key = ''
        elif 'link: ours=true radio_on=true' in line:
            self.on = 'yandex=paused' not in line
            self.play = 'yandex=playing' in line

        if self.on and self.play and self.pending and self.pending != self.key:
            old = self.key
            self.key = self.pending
            self.counter += 1
            self.stamp = time.monotonic()
            return old, self.key
        return None


# Backward-compatible alias for QA tests
RadioState = YandexLogState


PLAYER_PROCESS_KEYWORDS = (
    'яндекс музыка', 'yandexmusic', 'spotify', 'applemusic', 'itunes',
    'aimp', 'foobar2000', 'vlc', 'musicbee', 'winamp', 'tidal', 'deezer',
    'chrome', 'msedge', 'browser', 'firefox', 'opera', 'brave', 'vivaldi',
)


def _collect_duck_sessions():
    from pycaw.pycaw import AudioUtilities
    my_pid = os.getpid()
    players, game = [], []
    for s in AudioUtilities.GetAllSessions():
        try:
            if s.ProcessId == my_pid:
                continue
            vol = s.SimpleAudioVolume
            old = vol.GetMasterVolume()
            if old <= 0.02 or vol.GetMute():
                continue
            pname = (s.Process.name() if s.Process else '').lower()
            if s.State == 1 and any(kw in pname for kw in PLAYER_PROCESS_KEYWORDS):
                players.append([vol, old, old])
            elif s.ProcessId == _radio_pid:
                game.append([vol, old, old])
        except Exception:
            continue
    return players if players else game


async def _poll_smtc(music_source: str = 'auto') -> Optional[Tuple[str, str]]:
    """Return (track_key, app_id) for the currently playing Windows SMTC media session."""
    try:
        from winrt.windows.media.control import (
            GlobalSystemMediaTransportControlsSessionManager as Mgr,
            GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
        )
        mgr = await Mgr.request_async()
        sessions = list(mgr.get_sessions() or [])
        cur = mgr.get_current_session()
        if cur:
            sessions = [cur] + [s for s in sessions if s.source_app_user_model_id != cur.source_app_user_model_id]

        src = (music_source or 'auto').strip().lower()
        for sess in sessions:
            try:
                info = sess.get_playback_info()
                if not info or info.playback_status != Status.PLAYING:
                    continue
                app_id = (sess.source_app_user_model_id or '').lower()
                if src == 'spotify' and 'spotify' not in app_id:
                    continue
                if src == 'yandex' and 'yandex' not in app_id:
                    continue
                if src == 'browser' and not any(b in app_id for b in ('chrome', 'edge', 'firefox', 'yandex', 'opera', 'brave', 'vivaldi', 'browser', '308046b0af4a39cb')):
                    continue
                props = await sess.try_get_media_properties_async()
                if not props:
                    continue
                title = (props.title or '').strip()
                artist = (props.artist or '').strip()
                if not title:
                    continue
                key = f'{title} / {artist}' if artist else title
                return key, app_id
            except Exception:
                continue
    except Exception:
        pass
    return None


async def play_with_ducking(clip: Tuple[bytes, float], valid) -> bool:
    if not valid():
        return False
    saved = []
    try:
        try:
            saved = _collect_duck_sessions()
            for n in range(1, 11):
                if not valid():
                    return False
                frac = 0.5 * (1.0 - math.cos(math.pi * n / 10))
                for v in saved:
                    if abs(v[0].GetMasterVolume() - v[2]) <= 0.005:
                        val = max(0.05, v[1] * (1.0 - DUCK_DEPTH * frac))
                        v[0].SetMasterVolume(val, None)
                        v[2] = val
                await asyncio.sleep(0.022)
        except Exception:
            pass

        wav_bytes, dur = clip
        out_path = RADIO_DIR / 'onair.wav'
        out_path.write_bytes(wav_bytes)
        if not valid():
            return False
        winsound.PlaySound(str(out_path), winsound.SND_FILENAME | winsound.SND_ASYNC | winsound.SND_NODEFAULT)
        end = time.monotonic() + dur + 0.16
        finished = False
        try:
            while time.monotonic() < end:
                await asyncio.sleep(0.05)
                if not valid():
                    return False
            finished = True
            return True
        finally:
            if not finished:
                winsound.PlaySound(None, 0)
    finally:
        for n in range(1, 13):
            frac = 0.5 * (1.0 - math.cos(math.pi * n / 12))
            for v in saved:
                try:
                    if abs(v[0].GetMasterVolume() - v[2]) <= 0.006:
                        lo = v[1] * (1.0 - DUCK_DEPTH)
                        val = lo + (v[1] - lo) * frac
                        v[0].SetMasterVolume(val, None)
                        v[2] = val
                except Exception:
                    pass
            await asyncio.sleep(0.024)


def pack_wav(x, sr: int) -> Tuple[bytes, float]:
    buf = io.BytesIO()
    sf.write(buf, x, int(sr), format='WAV', subtype='PCM_16')
    return buf.getvalue(), len(x) / float(sr)


async def run_loop(pid: int, game_exe: Path) -> None:
    global _radio_pid
    _radio_pid = pid
    music_source = os.getenv('MUSIC_SOURCE', 'auto').strip().lower() or 'auto'
    radio_log = Path(os.getenv('RADIO_LOG_PATH', '')) if os.getenv('RADIO_LOG_PATH') else (game_exe.parent / 'plugins' / 'yandex_radio.log')
    vise_log = Path(os.getenv('VISE_LOG_PATH', '')) if os.getenv('VISE_LOG_PATH') else (game_exe.parent / 'vise.log')
    proc = ct.c_void_p(K.OpenProcess(0x100000, False, pid))
    ylog = YandexLogState()
    task = None
    heard = seq = None
    last_key = ''
    last_t = 0.0
    active_key = ''
    first_break_done = False

    # Independent SMTC state (never clobbered by yandex_radio.log!)
    smtc_last_poll = 0.0
    smtc_playing = False
    smtc_key = ''
    smtc_app = ''
    smtc_counter = 0
    smtc_stamp = 0.0

    # Active unified track state
    cur_mode = ''  # 'ylog' or 'smtc'
    cur_on = False
    cur_play = False
    cur_key = ''
    cur_counter = 0
    cur_stamp = 0.0

    log_fp = None
    game_pids: set[int] = {pid}
    pids_last_refresh = 0.0

    def alive() -> bool:
        return bool(proc and K.WaitForSingleObject(proc, 0) == 258)

    def active() -> bool:
        return alive() and cur_on and not ylog.paused and is_foreground(pid, game_pids)

    logging.info('ViceFM Companion attached to %s (pid=%d, music_source=%s)', game_exe.name, pid, music_source)
    print(f'[OK] Подключено к {game_exe.name} (источник музыки: {music_source})')
    print('[INFO] Включите музыку в плеере или браузере и вернитесь в окно GTA VI.')

    try:
        while alive():
            now = time.monotonic()
            if now - pids_last_refresh >= 5.0:
                pids_last_refresh = now
                game_pids = {p_id for p_id, _ in find_game_processes()} | {pid}

            # 1) Feed yandex_radio.log if present (tracks pause + native Yandex Music desktop app)
            use_ylog = music_source in ('auto', 'yandex') and radio_log.exists()
            if radio_log.exists():
                if log_fp is None:
                    log_fp = radio_log.open('rb')
                    log_fp.seek(max(0, radio_log.stat().st_size - 64000))
                if log_fp.tell() > radio_log.stat().st_size:
                    log_fp.seek(0)
                for raw in log_fp:
                    ylog.feed(raw.decode('utf-8', 'replace'))

            native_yandex_active = bool(use_ylog and ylog.on and ylog.play and ylog.key)

            # 2) Poll universal Windows SMTC whenever native Yandex desktop session isn't actively feeding
            if not native_yandex_active and (now - smtc_last_poll >= 0.65):
                smtc_last_poll = now
                smtc = await _poll_smtc(music_source)
                if smtc:
                    s_key, s_app = smtc
                    smtc_playing = True
                    smtc_app = s_app
                    if s_key != smtc_key:
                        smtc_key = s_key
                        smtc_counter += 1
                        smtc_stamp = now
                        logging.info('SMTC track [%s]: %s', s_app, s_key)
                        print(f'[ТРЕК • SMTC] {s_key} ({s_app})')
                else:
                    smtc_playing = False

            # 3) Pick active source cleanly without cross-talk
            if native_yandex_active:
                if cur_mode != 'ylog':
                    cur_mode = 'ylog'
                    print('[ПЛЕЕР] Яндекс Музыка (встроенная станция в игре)')
                cur_on, cur_play = ylog.on, ylog.play
                cur_key, cur_counter, cur_stamp = ylog.key, ylog.counter, ylog.stamp
            elif smtc_playing and smtc_key:
                if cur_mode != 'smtc':
                    cur_mode = 'smtc'
                    print(f'[ПЛЕЕР] Внешний плеер / браузер через Windows SMTC ({smtc_app})')
                cur_on, cur_play = True, True
                cur_key, cur_counter, cur_stamp = smtc_key, smtc_counter, smtc_stamp
            else:
                cur_on, cur_play = False, False

            if task and task.done():
                try:
                    if task.result():
                        heard, last_key, last_t = seq, active_key, time.monotonic()
                        first_break_done = True
                except Exception:
                    logging.exception('break error')
                    heard = seq
                task = None

            if not task and cur_counter != heard and cur_key and cur_key == last_key and (time.monotonic() - last_t) < 420.0:
                heard = cur_counter

            if not task and cur_counter != heard and cur_key and cur_play and active() and (time.monotonic() - cur_stamp) > 0.90:
                seq, active_key = cur_counter, cur_key
                want_force = not first_break_done
                def valid(n=seq, k=cur_key):
                    return active() and cur_play and cur_counter == n and cur_key == k
                async def _job(k=cur_key, v=valid, f_first=want_force):
                    try:
                        res = await asyncio.wait_for(engine.make_break(k, vise_log_path=vise_log, force=f_first), 42)
                        if res is None or not v():
                            return True
                        print(f'[ЭФИР] Ведущие выходят в эфир перед треком: {k}')
                        return await play_with_ducking(pack_wav(*res), v)
                    except Exception as e:
                        logging.warning('break skipped/fallback (%s: %s)', type(e).__name__, e)
                        print(f'[ИНФО] Пропуск выхода ведущих ({type(e).__name__}) — продолжается музыка.')
                        return True
                task = asyncio.create_task(_job())

            await asyncio.sleep(0.12 if cur_on else 0.45)
    finally:
        if log_fp:
            try:
                log_fp.close()
            except Exception:
                pass
        await engine.close_http()
        if proc:
            K.CloseHandle(proc)


if __name__ == '__main__':
    log_path = RADIO_DIR / 'companion.log'
    if log_path.exists() and log_path.stat().st_size > 4 * 1024 * 1024:
        log_path.write_text('', encoding='utf-8')
    logging.basicConfig(filename=log_path, format='%(asctime)s %(message)s', level=logging.INFO)
    mutex = K.CreateMutexW(None, False, 'Local\\ViceFMCompanionPublic')
    if not mutex or ct.get_last_error() == 183:
        sys.exit(0)
    print('============================================================')
    print('  Русский Вайс-Сити — ИИ-радио (GTA VI) v1.5.2')
    print('  Ожидание запуска игры (vodka / vodka-continued / tequila)...')
    print('============================================================')
    while True:
        found = find_game_process()
        if found:
            asyncio.run(run_loop(*found))
            print('[INFO] Игра закрыта. Ожидание нового запуска...')
        time.sleep(1.0)
