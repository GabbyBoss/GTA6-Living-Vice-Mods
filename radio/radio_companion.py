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
)
TARGET_EXE_KEYWORDS = ('vodka', 'tequila', 'americas', 'gta6', 'gtavi')
DUCK_DEPTH = 0.34

K = ct.WinDLL('kernel32', use_last_error=True)
U = ct.WinDLL('user32')
K.OpenProcess.restype = K.CreateMutexW.restype = U.GetForegroundWindow.restype = ct.c_void_p

_radio_pid = 0


def _is_game_exe(name_lower: str) -> bool:
    custom = os.getenv('GAME_EXE_NAME', '').strip().lower()
    if custom and name_lower == custom:
        return True
    if name_lower in TARGET_EXES:
        return True
    return name_lower.endswith('.exe') and any(kw in name_lower for kw in TARGET_EXE_KEYWORDS)


def find_game_process() -> Optional[Tuple[int, Path]]:
    ids = (ct.c_ulong * 4096)()
    nb = ct.c_ulong()
    ct.windll.psapi.EnumProcesses(ids, ct.sizeof(ids), ct.byref(nb))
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
                    return int(pid), p
        finally:
            K.CloseHandle(h)
    return None


def is_foreground(pid: int) -> bool:
    x = ct.c_ulong()
    U.GetWindowThreadProcessId(ct.c_void_p(U.GetForegroundWindow()), ct.byref(x))
    return x.value == pid


class RadioState:
    def __init__(self) -> None:
        self.on = False
        self.play = False
        self.key = ''
        self.pending = ''
        self.counter = 0
        self.stamp = 0.0

    def feed(self, line: str):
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


def _collect_duck_sessions():
    from pycaw.pycaw import AudioUtilities
    yandex, game = [], []
    for s in AudioUtilities.GetAllSessions():
        try:
            vol = s.SimpleAudioVolume
            old = vol.GetMasterVolume()
            if old <= 0.02 or vol.GetMute():
                continue
            pname = (s.Process.name() if s.Process else '').lower()
            if ('яндекс музыка' in pname or 'yandexmusic' in pname) and s.State == 1:
                yandex.append([vol, old, old])
            elif s.ProcessId == _radio_pid:
                game.append([vol, old, old])
        except Exception:
            continue
    return yandex if yandex else game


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
    radio_log = Path(os.getenv('RADIO_LOG_PATH', '')) if os.getenv('RADIO_LOG_PATH') else (game_exe.parent / 'plugins' / 'yandex_radio.log')
    vise_log = Path(os.getenv('VISE_LOG_PATH', '')) if os.getenv('VISE_LOG_PATH') else (game_exe.parent / 'vise.log')
    proc = ct.c_void_p(K.OpenProcess(0x100000, False, pid))
    state = RadioState()
    task = None
    heard = seq = None
    last_key = ''
    last_t = 0.0
    active_key = ''

    def alive() -> bool:
        return bool(proc and K.WaitForSingleObject(proc, 0) == 258)

    def active() -> bool:
        return alive() and state.on and is_foreground(pid)

    try:
        while alive() and not radio_log.exists():
            await asyncio.sleep(0.5)
        if not alive():
            return
        with radio_log.open('rb') as f:
            f.seek(max(0, radio_log.stat().st_size - 64000))
            for raw in f:
                state.feed(raw.decode('utf-8', 'replace'))
            logging.info('ViceFM Companion attached to %s (pid=%d)', game_exe.name, pid)

            while alive():
                if f.tell() > radio_log.stat().st_size:
                    f.seek(0)
                for raw in f:
                    state.feed(raw.decode('utf-8', 'replace'))
                if task and task.done():
                    try:
                        if task.result():
                            heard, last_key, last_t = seq, active_key, time.monotonic()
                    except Exception:
                        logging.exception('break error')
                        heard = seq
                    task = None
                if not task and state.counter != heard and state.key and state.key == last_key and (time.monotonic() - last_t) < 420.0:
                    heard = state.counter
                if not task and state.counter != heard and state.key and state.key == state.pending and state.play and active() and (time.monotonic() - state.stamp) > 0.90:
                    seq, active_key = state.counter, state.key
                    def valid(n=seq, k=state.key):
                        return active() and state.play and state.counter == n and state.key == k and state.pending == k
                    async def _job(k=state.key, v=valid):
                        try:
                            res = await asyncio.wait_for(engine.make_break(k, vise_log_path=vise_log), 22)
                            if res is None or not v():
                                return True
                            return await play_with_ducking(pack_wav(*res), v)
                        except Exception as e:
                            logging.info('offline/music-only fallback (%s)', type(e).__name__)
                            return True
                    task = asyncio.create_task(_job())
                await asyncio.sleep(0.10 if state.on else 0.45)
    finally:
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
    print('ViceFM Live AI Radio Companion waiting for GTA VI (vodka / vodka-continued / tequila)...')
    while True:
        found = find_game_process()
        if found:
            asyncio.run(run_loop(*found))
            break
        time.sleep(1.0)
