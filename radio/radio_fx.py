"""
Vice Ru FM Clean Podcast Studio Processor (Pure NumPy, 0 GPU).
v12: Intimate, warm, dry close-mic podcast sound. No multiband pumping, no radio honk, no hiss, no reverb.
"""

from __future__ import annotations

import re
import numpy as np

TARGET_SR = 44100


def _next_fast_len(n: int) -> int:
    best = 1 << (max(1, n) - 1).bit_length()
    p2 = 1
    while p2 < best:
        p3 = p2
        while p3 < best:
            p5 = p3
            while p5 < n:
                p5 *= 5
            if p5 < best:
                best = p5
            p3 *= 3
        p2 *= 2
    return best


def _envelope_rms(x: np.ndarray, sr: int, win_ms: float = 85.0, hop_ms: float = 12.0, smooth_taps: int = 9) -> np.ndarray:
    n = len(x)
    hop = max(1, int(sr * hop_ms / 1000.0))
    win = max(1, int(sr * win_ms / 1000.0))
    edges = np.arange(0, n + hop, hop)
    power = np.r_[0.0, np.cumsum(x.astype(np.float64) ** 2)]
    lo = np.maximum(edges - win // 2, 0)
    hi = np.minimum(edges + win // 2, n)
    env = np.sqrt(np.maximum(0.0, (power[hi] - power[lo]) / np.maximum(1, hi - lo))).astype(np.float32)
    if smooth_taps > 1 and len(env) >= smooth_taps:
        pad = smooth_taps // 2
        kernel = np.ones(smooth_taps, dtype=np.float32) / float(smooth_taps)
        env = np.convolve(np.pad(env, pad, mode='edge'), kernel, mode='valid')[:len(env)]
    return np.interp(np.arange(n, dtype=np.float32), edges.astype(np.float32), env).astype(np.float32)


def _podcast_eq_and_deess(x: np.ndarray, sr: int, speaker: str, cfg: dict) -> np.ndarray:
    """Single clean linear-phase podcast mic EQ + gentle sibilance polish (zero multiband phase artifacts)."""
    n = len(x)
    nfft = _next_fast_len(n)
    spec = np.fft.rfft(x, n=nfft)
    freqs = np.fft.rfftfreq(nfft, d=1.0 / sr)

    hpf_hz = float(cfg['hpf_hz'])
    lpf_hz = min(float(cfg['lpf_hz']), sr * 0.45)
    hpf = 1.0 / np.sqrt(1.0 + (hpf_hz / np.maximum(freqs, 1.0)) ** 4)
    lpf = 1.0 / np.sqrt(1.0 + (freqs / lpf_hz) ** 4)
    lf = np.log2(np.maximum(freqs, 20.0))

    db = np.zeros_like(freqs, dtype=np.float32)
    if speaker == 'both':
        db += 1.0 * np.exp(-0.5 * ((lf - np.log2(165.0)) / 0.55) ** 2)
        db -= 1.3 * np.exp(-0.5 * ((lf - np.log2(320.0)) / 0.44) ** 2)
        db += 1.1 * np.exp(-0.5 * ((lf - np.log2(3050.0)) / 0.55) ** 2)
        db -= 0.7 * np.exp(-0.5 * ((lf - np.log2(6600.0)) / 0.30) ** 2)
        if sr >= 32000:
            db += cfg['air_db'] * np.exp(-0.5 * ((lf - np.log2(11000.0)) / 0.60) ** 2)
    elif speaker == 'nastya':
        db += cfg['nastya_warm_db'] * np.exp(-0.5 * ((lf - np.log2(190.0)) / 0.52) ** 2)   # Close-mic warmth
        db -= cfg['mud_cut_db'] * np.exp(-0.5 * ((lf - np.log2(360.0)) / 0.44) ** 2)       # Remove room boxiness
        db += cfg['clarity_db'] * np.exp(-0.5 * ((lf - np.log2(2900.0)) / 0.55) ** 2)      # Natural vocal presence
        db -= 0.8 * np.exp(-0.5 * ((lf - np.log2(6700.0)) / 0.30) ** 2)                    # Soften harsh S
        if sr >= 32000:
            db += cfg['air_db'] * np.exp(-0.5 * ((lf - np.log2(11000.0)) / 0.60) ** 2)     # Clean condenser air
    else:
        db += cfg['anton_warm_db'] * np.exp(-0.5 * ((lf - np.log2(125.0)) / 0.50) ** 2)    # Warm SM7B chest
        db -= cfg['mud_cut_db'] * np.exp(-0.5 * ((lf - np.log2(285.0)) / 0.44) ** 2)       # Remove room boxiness
        db += cfg['clarity_db'] * np.exp(-0.5 * ((lf - np.log2(3200.0)) / 0.55) ** 2)      # Crisp podcast diction
        db -= 0.7 * np.exp(-0.5 * ((lf - np.log2(6500.0)) / 0.30) ** 2)
        if sr >= 32000:
            db += cfg['air_db'] * np.exp(-0.5 * ((lf - np.log2(11000.0)) / 0.60) ** 2)

    eq_spec = spec * (hpf * lpf * (10.0 ** (db / 20.0))).astype(np.float32)
    y = np.fft.irfft(eq_spec, n=nfft)[:n].astype(np.float32)

    # Very gentle split de-esser only on sharp sibilant spikes
    deess_db = float(cfg.get('deess_cut_db', 2.5))
    if deess_db > 0.1:
        sib_mask = np.exp(-0.5 * ((lf - np.log2(6700.0)) / 0.32) ** 2).astype(np.float32)
        sib = np.fft.irfft(eq_spec * sib_mask, n=nfft)[:n].astype(np.float32)
        sib_env = _envelope_rms(sib, sr, win_ms=16.0, hop_ms=6.0, smooth_taps=5)
        full_rms = max(0.01, float(np.sqrt(np.mean(y * y))))
        thresh = 0.24 * full_rms
        min_dg = float(10.0 ** (-deess_db / 20.0))
        dg = np.clip(np.maximum(sib_env / max(thresh, 1e-4), 1.0) ** (-0.50), min_dg, 1.0).astype(np.float32)
        y = (y - sib * (1.0 - dg)).astype(np.float32)

    return y


def _opto_leveler(x: np.ndarray, sr: int, amount: float = 0.35) -> np.ndarray:
    """Smooth LA-2A style single-band podcast leveler: even volume without robotic pumping."""
    if amount <= 0.01:
        return x
    act = np.abs(x) > 0.010
    ref_rms = max(0.01, float(np.sqrt(np.mean(x[act] ** 2))) if np.any(act) else float(np.sqrt(np.mean(x * x))))
    x = (x * (0.120 / ref_rms)).astype(np.float32)
    env = _envelope_rms(x, sr, win_ms=90.0, hop_ms=12.0, smooth_taps=9)
    # Apply gain reduction/lift only where speech is present so quiet breaths stay natural
    speech_w = np.clip((env - 0.012) / 0.022, 0.0, 1.0).astype(np.float32)
    raw_g = np.clip((0.120 / np.maximum(env, 0.022)) ** amount, 0.76, 1.24).astype(np.float32)
    g = 1.0 + speech_w * (raw_g - 1.0)
    return (x * g).astype(np.float32)


def assemble_podcast_stereo(
    turns_mono: list[np.ndarray],
    speakers: list[str],
    gaps_s: list[float],
    sr: int,
    pan_spread: float = 0.065,
) -> np.ndarray:
    lead_in = int(sr * 0.045)
    tail_out = int(sr * 0.090)
    starts = []
    pos = lead_in
    max_end = pos
    for i, clip in enumerate(turns_mono):
        starts.append(pos)
        end = pos + len(clip)
        if end > max_end:
            max_end = end
        if i < len(gaps_s):
            gap_samples = int(sr * gaps_s[i])
            min_gap = -min(int(sr * 0.025), len(clip) // 6)
            pos = max(0, end + max(gap_samples, min_gap))
    total_len = max_end + tail_out

    stereo = np.zeros((total_len, 2), dtype=np.float32)
    for start, clip, sp in zip(starts, turns_mono, speakers):
        pan = -pan_spread if sp == 'nastya' else pan_spread
        angle = (pan + 1.0) * 0.25 * np.pi
        g_l = float(np.cos(angle)) * np.sqrt(2.0)
        g_r = float(np.sin(angle)) * np.sqrt(2.0)
        n = len(clip)
        stereo[start:start + n, 0] += clip * g_l
        stereo[start:start + n, 1] += clip * g_r
    return stereo


PRESETS = {
    'podcast_clean_v12': {
        'pure_both': False,
        'anton_warm_db': 1.6,
        'nastya_warm_db': 1.4,
        'mud_cut_db': 1.5,
        'clarity_db': 1.0,
        'air_db': 0.5,
        'hpf_hz': 68.0,
        'lpf_hz': 16000.0,
        'deess_cut_db': 2.5,
        'leveler_amount': 0.34,
        'pan_spread': 0.065,
        'target_rms': 0.082,
        'peak_ceil': 0.58,
    },
    'pure_zeroshot_v7': {
        'pure_both': True,
        'anton_warm_db': 0.0,
        'nastya_warm_db': 0.0,
        'mud_cut_db': 0.0,
        'clarity_db': 0.0,
        'air_db': 0.0,
        'hpf_hz': 60.0,
        'lpf_hz': 17000.0,
        'deess_cut_db': 0.0,
        'leveler_amount': 0.0,
        'pan_spread': 0.06,
        'target_rms': 0.078,
        'peak_ceil': 0.60,
    },
}

DEFAULT_PRESET = 'podcast_clean_v12'


def process_turn(x: np.ndarray, speaker: str, sr: int = TARGET_SR, preset: str = DEFAULT_PRESET) -> np.ndarray:
    cfg = PRESETS.get(preset, PRESETS[DEFAULT_PRESET])
    x = np.asarray(x, dtype=np.float32)

    # Gentle trim that preserves natural human lead-in breath and soft word tails
    nz = np.flatnonzero(np.abs(x) > 0.004)
    if len(nz) > int(sr * 0.02):
        x = x[max(0, nz[0] - int(sr * 0.032)):min(len(x), nz[-1] + int(sr * 0.058))].copy()
    x -= float(np.mean(x))

    if not cfg.get('pure_both'):
        x = _podcast_eq_and_deess(x, sr, speaker, cfg)
        x = _opto_leveler(x, sr, amount=cfg['leveler_amount'])

    act = np.abs(x) > 0.010
    rms2 = max(0.01, float(np.sqrt(np.mean(x[act] ** 2))) if np.any(act) else float(np.sqrt(np.mean(x * x))))
    x = (x * (0.125 / rms2)).astype(np.float32)

    fade = min(int(sr * 0.010), len(x) // 4)
    if fade > 1:
        ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
        x[:fade] *= ramp
        x[-fade:] *= ramp[::-1]
    return x


_QUICK_PICKUP = re.compile(
    r'^(?:\[[^\]]+\]\s*)?(?:ой|ага|да\b|нет\b|подожди|стой|серьёзно|ну\b|ладно|кстати|эй|вот|точн|зато)',
    re.I,
)


def master_dialogue(
    turns: list[np.ndarray],
    speakers: list[str],
    lines: list[str],
    sr: int = TARGET_SR,
    preset: str = DEFAULT_PRESET,
) -> np.ndarray:
    cfg = PRESETS.get(preset, PRESETS[DEFAULT_PRESET])
    proc_turns = [process_turn(t, sp, sr=sr, preset=preset) for t, sp in zip(turns, speakers)]

    gaps_s = []
    for i in range(len(proc_turns) - 1):
        cur_txt = lines[i].strip() if i < len(lines) else ''
        nxt_txt = lines[i + 1].strip() if (i + 1) < len(lines) else ''
        if i == 0:
            gaps_s.append(0.180)
        elif _QUICK_PICKUP.match(nxt_txt):
            gaps_s.append(0.015)
        elif cur_txt.endswith('?') or cur_txt.endswith('?!'):
            gaps_s.append(0.065)
        elif i == len(proc_turns) - 2:
            gaps_s.append(0.115)
        else:
            gaps_s.append(0.085)

    stereo = assemble_podcast_stereo(
        proc_turns,
        speakers,
        gaps_s,
        sr=sr,
        pan_spread=cfg['pan_spread'],
    )

    mono_ref = 0.5 * (stereo[:, 0] + stereo[:, 1])
    active = np.abs(mono_ref) > 0.010
    rms_act = float(np.sqrt(np.mean(mono_ref[active] ** 2))) if np.any(active) else 0.10
    stereo *= (cfg['target_rms'] / max(rms_act, 0.01))

    ceil = float(cfg['peak_ceil'])
    stereo = (ceil * np.tanh(stereo / ceil)).astype(np.float32)

    fade_in = min(int(sr * 0.018), len(stereo) // 8)
    fade_out = min(int(sr * 0.035), len(stereo) // 8)
    if fade_in > 8:
        stereo[:fade_in] *= np.linspace(0.0, 1.0, fade_in, dtype=np.float32)[:, None]
    if fade_out > 8:
        stereo[-fade_out:] *= np.linspace(1.0, 0.0, fade_out, dtype=np.float32)[:, None]

    return np.clip(stereo, -0.92, 0.92)


def master_mono_fallback(x: np.ndarray, sr: int = 24000, preset: str = DEFAULT_PRESET) -> np.ndarray:
    cfg = PRESETS.get(preset, PRESETS[DEFAULT_PRESET])
    x = np.asarray(x, dtype=np.float32)
    nz = np.flatnonzero(np.abs(x) > 0.005)
    if len(nz) < int(sr * 0.12):
        raise ValueError('clip too quiet/short')
    x = x[max(0, nz[0] - int(sr * 0.030)):min(len(x), nz[-1] + int(sr * 0.055))].copy()
    x -= float(np.mean(x))
    if not cfg.get('pure_both'):
        x = _podcast_eq_and_deess(x, sr, 'both', cfg)
        x = _opto_leveler(x, sr, amount=cfg['leveler_amount'])

    active = np.abs(x) > 0.010
    rms_act = float(np.sqrt(np.mean(x[active] ** 2))) if np.any(active) else 0.10
    x *= (cfg['target_rms'] / max(rms_act, 0.01))
    ceil = float(cfg['peak_ceil'])
    x = (ceil * np.tanh(x / ceil)).astype(np.float32)
    return np.clip(x, -0.92, 0.92)