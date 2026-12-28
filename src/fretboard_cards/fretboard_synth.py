"""Physical-modeling sonic preview synthesizer for guitar chords and bass lines.

Synthesizes rhythm-accurate 48 kHz stereo WAV previews in <150ms using pure NumPy:
  - Guitar chords: Karplus-Strong plucked waveguide strings (EADGBE) with strum
    stagger (down/up), palm-mute damping, warm amp saturation + cabinet LPF,
    and selectable rhythm grooves ('8ths', 'strum', 'sync', 'arp').
  - Bass lines: Warm punchy plucked electric bass (EADG) playing exact string+fret
    pitches grouped by bar in rhythmic grooves ('groove', '8ths', 'step').
  - Subtle tucked click track for instant tempo and pocket feel.
"""

from __future__ import annotations

import hashlib
import json
import math
import tempfile
import wave
from pathlib import Path
from typing import Any

import numpy as np

SR = 48000
CACHE_DIR = Path(tempfile.gettempdir()) / "fretboard-cards-previews"

# Open string frequencies (Hz): Low E -> High e
GUITAR_OPEN_HZ = [82.4069, 110.0000, 146.8324, 195.9977, 246.9417, 329.6276]
BASS_OPEN_HZ   = [41.2034, 55.0000,  73.4162,  97.9989]


def _one_pole_lpf(sig: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Simple 1-pole low-pass IIR filter."""
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SR
    alpha = dt / (rc + dt)
    out = np.empty_like(sig)
    y = 0.0
    a = float(alpha)
    b = 1.0 - a
    for i in range(len(sig)):
        y = a * float(sig[i]) + b * y
        out[i] = y
    return out


def _soft_lpf_fft(sig: np.ndarray, cutoff_hz: float, order: float = 2.0) -> np.ndarray:
    """Zero-loop FFT Butterworth-style low-pass filter."""
    n = len(sig)
    if n < 8:
        return sig
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    gain = 1.0 / np.sqrt(1.0 + (freqs / max(40.0, cutoff_hz)) ** (2.0 * order))
    return np.fft.irfft(np.fft.rfft(sig) * gain, n=n).astype(np.float32)


def _soft_hpf_fft(sig: np.ndarray, cutoff_hz: float, order: float = 2.0) -> np.ndarray:
    """Zero-loop FFT Butterworth-style high-pass filter."""
    n = len(sig)
    if n < 8:
        return sig
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    safe_f = np.maximum(freqs, 1e-3)
    gain = 1.0 / np.sqrt(1.0 + (cutoff_hz / safe_f) ** (2.0 * order))
    gain[0] = 0.0
    return np.fft.irfft(np.fft.rfft(sig) * gain, n=n).astype(np.float32)


def _karplus_pluck(
    freq_hz: float,
    dur_s: float,
    muted: bool = False,
    bright: float = 0.65,
    rng: np.random.Generator | None = None,
) -> np.ndarray:
    """Synthesize a single plucked guitar string using Karplus-Strong waveguide synthesis."""
    n = max(64, int(dur_s * SR))
    period = max(4, int(round(SR / max(30.0, freq_hz))))
    if rng is None:
        rng = np.random.default_rng(42)

    # Burst excitation: slightly filtered pick noise
    burst = rng.uniform(-1.0, 1.0, period).astype(np.float32)
    if period > 4:
        burst = 0.25 * np.roll(burst, -1) + 0.5 * burst + 0.25 * np.roll(burst, 1)

    decay = 0.968 if muted else (0.9945 if freq_hz < 180 else 0.9925)
    # Blend coefficient for string brightness (higher = brighter)
    b0 = 0.45 + 0.35 * bright if not muted else 0.35
    b1 = 1.0 - b0

    # Block-vectorized Karplus-Strong: processes one full pitch period per NumPy op
    out = np.zeros(n, dtype=np.float32)
    cur = burst.copy()
    pos = 0
    while pos < n:
        take = min(period, n - pos)
        out[pos:pos + take] = cur[:take]
        nxt = decay * (b0 * cur + b1 * np.roll(cur, 1))
        cur = nxt
        pos += period

    # Natural release fade at tail (no clicks)
    fade_n = min(int(0.025 * SR), n // 3)
    if fade_n > 2:
        out[-fade_n:] *= np.linspace(1.0, 0.0, fade_n, dtype=np.float32)
    # Crisp 2ms attack ramp
    atk_n = min(int(0.002 * SR), n // 4)
    if atk_n > 1:
        out[:atk_n] *= np.linspace(0.0, 1.0, atk_n, dtype=np.float32)
    return out


def _synth_guitar_chord_hit(
    frets: list[int],
    dur_s: float,
    muted: bool = False,
    upstroke: bool = False,
    velocity: float = 1.0,
    power_drive: bool = False,
    rng: np.random.Generator | None = None,
) -> np.ndarray:
    """Strum all active strings in a 6-string guitar chord with realistic stagger."""
    if rng is None:
        rng = np.random.default_rng(123)
    active = [(s, f) for s, f in enumerate(frets[:6]) if isinstance(f, (int, float)) and int(f) >= 0]
    if not active:
        return np.zeros(int(dur_s * SR), dtype=np.float32)
    if upstroke:
        active = list(reversed(active))

    stagger_s = 0.011 if muted else 0.018
    total_n = int((dur_s + stagger_s * len(active) + 0.04) * SR)
    buf = np.zeros(total_n, dtype=np.float32)

    for order_i, (s_idx, fret) in enumerate(active):
        freq = GUITAR_OPEN_HZ[s_idx] * (2.0 ** (int(fret) / 12.0))
        note_dur = max(0.08, dur_s - order_i * stagger_s * 0.4)
        bright = 0.72 if power_drive else 0.62
        pluck = _karplus_pluck(freq, note_dur, muted=muted, bright=bright, rng=rng)
        offset = int(order_i * stagger_s * SR)
        end = min(total_n, offset + len(pluck))
        weight = 1.05 if s_idx <= 1 else (0.92 if s_idx <= 3 else 0.78)
        buf[offset:end] += pluck[:end - offset] * weight

    buf /= max(1.6, math.sqrt(len(active)) * 1.15)
    return buf * float(velocity)


def _synth_bass_note(freq_hz: float, dur_s: float, velocity: float = 1.0, pop: bool = False) -> np.ndarray:
    """Warm, punchy plucked electric bass note with harmonic body and string attack."""
    n = max(128, int(dur_s * SR))
    t = np.arange(n, dtype=np.float32) / SR

    # Fundamental + 2nd/3rd/4th harmonics with progressive harmonic decay
    env1 = np.exp(-t * (2.4 if not pop else 4.2))
    env2 = np.exp(-t * (4.8 if not pop else 6.8))
    env3 = np.exp(-t * 9.5)
    env4 = np.exp(-t * 16.0)

    # Slight initial pitch scoop on attack (~+1.2% decaying in 18ms)
    pitch_mod = 1.0 + 0.012 * np.exp(-t / 0.018)
    phase = 2.0 * math.pi * freq_hz * np.cumsum(pitch_mod) / SR

    sig = (
        0.72 * np.sin(phase) * env1
        + 0.34 * np.sin(2.0 * phase) * env2
        + 0.16 * np.sin(3.0 * phase) * env3
        + (0.12 if pop else 0.06) * np.sin(4.0 * phase) * env4
    ).astype(np.float32)

    # Subtle string pluck click transient
    click_n = min(int(0.010 * SR), n)
    rng = np.random.default_rng(int(freq_hz * 100))
    click = rng.uniform(-1.0, 1.0, click_n).astype(np.float32) * np.exp(-np.arange(click_n, dtype=np.float32) / (0.0025 * SR))
    sig[:click_n] += click * (0.28 if pop else 0.16)

    # Attack / release ramps
    atk_n = min(int(0.004 * SR), n // 4)
    if atk_n > 1:
        sig[:atk_n] *= np.linspace(0.0, 1.0, atk_n, dtype=np.float32)
    rel_n = min(int(0.030 * SR), n // 3)
    if rel_n > 2:
        sig[-rel_n:] *= np.linspace(1.0, 0.0, rel_n, dtype=np.float32)

    return sig * float(velocity)


def _add_click_track(mix: np.ndarray, total_beats: int, beat_s: float, level: float = 0.14) -> None:
    """Add a subtle, crisp studio metronome pulse for clear rhythmic pocket."""
    n = len(mix)
    for b in range(total_beats):
        pos = int(round(b * beat_s * SR))
        if pos >= n - 64:
            break
        is_down = (b % 4 == 0)
        freq = 1650.0 if is_down else 1120.0
        cl_len = min(int(0.022 * SR), n - pos)
        t = np.arange(cl_len, dtype=np.float32) / SR
        tick = np.sin(2.0 * math.pi * freq * t) * np.exp(-t / 0.0045)
        mix[pos:pos + cl_len] += tick.astype(np.float32) * (level * (1.35 if is_down else 0.85))


def _mix_add(dst: np.ndarray, src: np.ndarray, start_sample: int) -> None:
    if start_sample >= len(dst) or start_sample < 0:
        return
    end = min(len(dst), start_sample + len(src))
    dst[start_sample:end] += src[:end - start_sample]


def _write_wav(path: Path, mono: np.ndarray) -> None:
    peak = float(np.max(np.abs(mono))) if len(mono) > 0 else 1.0
    if peak > 1e-6:
        mono = mono * (0.86 / peak)
    delay = int(0.0045 * SR)
    left = mono
    if len(mono) > delay:
        right = np.concatenate([np.zeros(delay, dtype=np.float32), mono[:-delay]]) * 0.96 + mono * 0.04
    else:
        right = mono.copy()
    stereo = np.stack([left, right], axis=1)
    pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def detect_default_rhythm(fb: dict[str, Any]) -> str:
    """Infer an idiomatic preview rhythm groove from a fretboard card."""
    explicit = str(fb.get("rhythm") or "").lower().strip()
    if explicit in ("8ths", "strum", "sync", "arp", "groove", "step"):
        return explicit
    kind = str(fb.get("kind") or "guitar").lower()
    title = str(fb.get("title") or "").lower()
    if kind == "bass":
        if "8th" in title or "punk" in title or "drive" in title:
            return "8ths"
        return "groove"
    chords = fb.get("chords") or []
    all_power = bool(chords) and all(str(c.get("name", "")).endswith("5") for c in chords)
    if all_power or "power" in title or "punk" in title or "8th" in title or "muted" in title:
        return "8ths"
    if "stab" in title or "sync" in title or "bounce" in title or "chop" in title:
        return "sync"
    if "arp" in title or "clean" in title or "emo" in title or "pick" in title:
        return "arp"
    return "strum"


def render_guitar_preview(fb: dict[str, Any], bpm: float, rhythm: str) -> np.ndarray:
    """Render a full guitar chord progression preview buffer (mono float32 at 48 kHz)."""
    chords = fb.get("chords") or []
    if not chords:
        return np.zeros(SR, dtype=np.float32)

    bpm = max(60.0, min(220.0, float(bpm)))
    beat_s = 60.0 / bpm
    bar_s = beat_s * 4.0
    total_bars = len(chords)
    tail_s = 0.65
    mix = np.zeros(int((total_bars * bar_s + tail_s) * SR), dtype=np.float32)
    rng = np.random.default_rng(77)

    all_power = all(str(c.get("name", "")).endswith("5") for c in chords)
    drive_mode = all_power or rhythm == "8ths"

    for bar_i, ch in enumerate(chords):
        frets = ch.get("frets") or [-1] * 6
        bar_start = bar_i * bar_s

        if rhythm == "8ths":
            # Driving 8th-notes: accent beats 1 & 3, palm-muted chugs in between
            pattern = [
                (0.0, 0.52, False, False, 1.00),
                (0.5, 0.36, True,  False, 0.72),
                (1.0, 0.42, True,  False, 0.80),
                (1.5, 0.36, True,  False, 0.72),
                (2.0, 0.52, False, False, 0.96),
                (2.5, 0.36, True,  False, 0.72),
                (3.0, 0.42, True,  False, 0.82),
                (3.5, 0.44, False, True,  0.86),
            ]
            for b_off, d_beats, muted, up, vel in pattern:
                hit = _synth_guitar_chord_hit(frets, d_beats * beat_s, muted=muted, upstroke=up, velocity=vel, power_drive=True, rng=rng)
                _mix_add(mix, hit, int((bar_start + b_off * beat_s) * SR))

        elif rhythm == "sync":
            # Syncopated electro-pop stab pocket (0, 0.75, 1.5, 2.5, 3.0)
            pattern = [
                (0.00, 0.48, False, False, 1.00),
                (0.75, 0.44, False, True,  0.90),
                (1.50, 0.55, False, False, 0.95),
                (2.50, 0.44, False, True,  0.88),
                (3.00, 0.52, True,  False, 0.85),
            ]
            for b_off, d_beats, muted, up, vel in pattern:
                hit = _synth_guitar_chord_hit(frets, d_beats * beat_s, muted=muted, upstroke=up, velocity=vel, power_drive=drive_mode, rng=rng)
                _mix_add(mix, hit, int((bar_start + b_off * beat_s) * SR))

        elif rhythm == "arp":
            # Clean ringing arpeggio across active strings
            active = [(s, f) for s, f in enumerate(frets[:6]) if isinstance(f, (int, float)) and int(f) >= 0]
            if active:
                seq = active + list(reversed(active[1:-1])) if len(active) > 2 else active
                for step in range(8):
                    s_idx, fret = seq[step % len(seq)]
                    freq = GUITAR_OPEN_HZ[s_idx] * (2.0 ** (int(fret) / 12.0))
                    note = _karplus_pluck(freq, 1.2 * beat_s, muted=False, bright=0.72, rng=rng)
                    _mix_add(mix, note * (0.95 if step % 4 == 0 else 0.78), int((bar_start + step * 0.5 * beat_s) * SR))

        else:  # "strum" — classic D - D U - U D U indie/pop-rock strum
            pattern = [
                (0.0, 1.10, False, False, 1.00),
                (1.0, 0.65, False, False, 0.82),
                (1.5, 0.95, False, True,  0.76),
                (2.5, 0.60, False, True,  0.78),
                (3.0, 0.55, False, False, 0.88),
                (3.5, 0.55, False, True,  0.78),
            ]
            for b_off, d_beats, muted, up, vel in pattern:
                hit = _synth_guitar_chord_hit(frets, d_beats * beat_s, muted=muted, upstroke=up, velocity=vel, power_drive=drive_mode, rng=rng)
                _mix_add(mix, hit, int((bar_start + b_off * beat_s) * SR))

    # Warm guitar amp saturation + realistic 12" cabinet filtering
    if drive_mode:
        mix = np.tanh(mix * 2.8) * 0.75
        mix = _soft_lpf_fft(mix, 4600.0, order=2.0)
    else:
        mix = np.tanh(mix * 1.45) * 0.85
        mix = _soft_lpf_fft(mix, 6200.0, order=1.8)
    mix = _soft_hpf_fft(mix, 130.0, order=2.0)

    _add_click_track(mix, total_bars * 4, beat_s, level=0.11)
    return mix


def render_bass_preview(fb: dict[str, Any], bpm: float, rhythm: str) -> np.ndarray:
    """Render a full bass or riff progression preview buffer (mono float32 at 48 kHz)."""
    notes = fb.get("notes") or []
    if not notes:
        return np.zeros(SR, dtype=np.float32)

    bpm = max(60.0, min(220.0, float(bpm)))
    beat_s = 60.0 / bpm
    bar_s = beat_s * 4.0
    is_6str = int(fb.get("strings") or 4) == 6
    open_hz = GUITAR_OPEN_HZ if is_6str else BASS_OPEN_HZ

    # Group notes by their 'bar' label (preserving order)
    groups: list[list[dict[str, Any]]] = []
    bar_keys: list[str] = []
    for nobj in notes:
        bk = str(nobj.get("bar") or "")
        if groups and bk and bk == bar_keys[-1]:
            groups[-1].append(nobj)
        else:
            groups.append([nobj])
            bar_keys.append(bk)

    total_bars = len(groups)
    tail_s = 0.55
    mix = np.zeros(int((total_bars * bar_s + tail_s) * SR), dtype=np.float32)

    def _note_hz(obj: dict[str, Any]) -> float:
        s = max(0, min(len(open_hz) - 1, int(obj.get("string") or 0)))
        f = max(0, min(24, int(obj.get("fret") or 0)))
        return open_hz[s] * (2.0 ** (f / 12.0))

    for bar_i, grp in enumerate(groups):
        bar_start = bar_i * bar_s
        n_root = grp[0]
        n_pop = grp[1] if len(grp) > 1 else grp[0]
        hz_r = _note_hz(n_root)
        hz_p = _note_hz(n_pop)

        if rhythm == "8ths":
            for step in range(8):
                use_pop = (len(grp) > 1 and step in (3, 7))
                hz = hz_p if use_pop else hz_r
                vel = 1.0 if step in (0, 4) else (0.86 if use_pop else 0.76)
                sig = _synth_bass_note(hz, 0.48 * beat_s, velocity=vel, pop=use_pop)
                _mix_add(mix, sig, int((bar_start + step * 0.5 * beat_s) * SR))

        elif rhythm == "step":
            slot_beats = 4.0 / len(grp)
            for gi, obj in enumerate(grp):
                sig = _synth_bass_note(_note_hz(obj), slot_beats * 0.90 * beat_s, velocity=0.95, pop=not bool(obj.get("root", True)))
                _mix_add(mix, sig, int((bar_start + gi * slot_beats * beat_s) * SR))

        else:  # "groove" — locked-to-kick root + bouncy offbeat 5th pops
            if len(grp) >= 2:
                pattern = [
                    (0.00, 0.68, hz_r, 1.00, False),
                    (0.75, 0.60, hz_r, 0.85, False),
                    (1.50, 0.72, hz_p, 0.92, True),
                    (2.50, 0.45, hz_r, 0.88, False),
                    (3.00, 0.46, hz_r, 0.92, False),
                    (3.50, 0.46, hz_p, 0.90, True),
                ]
            else:
                pattern = [
                    (0.00, 0.85, hz_r, 1.00, False),
                    (1.00, 0.70, hz_r, 0.86, False),
                    (2.00, 0.85, hz_r, 0.94, False),
                    (3.00, 0.45, hz_r, 0.86, False),
                    (3.50, 0.45, hz_r, 0.82, True),
                ]
            for b_off, d_beats, hz, vel, is_pop in pattern:
                sig = _synth_bass_note(hz, d_beats * beat_s, velocity=vel, pop=is_pop)
                _mix_add(mix, sig, int((bar_start + b_off * beat_s) * SR))

    # Warm bass amp glue + low-end clarity
    mix = np.tanh(mix * 1.65) * 0.88
    mix = _soft_lpf_fft(mix, 2100.0, order=1.8)
    mix = _soft_hpf_fft(mix, 36.0, order=2.0)

    _add_click_track(mix, total_bars * 4, beat_s, level=0.11)
    return mix


def render_single_chord_preview(chord: dict[str, Any]) -> np.ndarray:
    """Clean, ringing single down-strum of one guitar chord."""
    frets = chord.get("frets") or [-1] * 6
    name = str(chord.get("name") or "")
    is_power = name.endswith("5")
    rng = np.random.default_rng(101)
    hit = _synth_guitar_chord_hit(frets, 1.85, muted=False, upstroke=False, velocity=1.0, power_drive=is_power, rng=rng)
    if is_power:
        hit = np.tanh(hit * 2.5) * 0.78
        hit = _soft_lpf_fft(hit, 4800.0, order=2.0)
    else:
        hit = np.tanh(hit * 1.4) * 0.86
        hit = _soft_lpf_fft(hit, 6600.0, order=1.8)
    hit = _soft_hpf_fft(hit, 110.0, order=2.0)
    return hit


def render_single_bass_note_preview(note: dict[str, Any], strings: int = 4) -> np.ndarray:
    """Clean, resonant single plucked bass/riff note."""
    open_hz = GUITAR_OPEN_HZ if int(strings) == 6 else BASS_OPEN_HZ
    s = max(0, min(len(open_hz) - 1, int(note.get("string") or 0)))
    f = max(0, min(24, int(note.get("fret") or 0)))
    hz = open_hz[s] * (2.0 ** (f / 12.0))
    sig = _synth_bass_note(hz, 1.35, velocity=1.0, pop=not bool(note.get("root", True)))
    sig = np.tanh(sig * 1.6) * 0.88
    sig = _soft_lpf_fft(sig, 2200.0, order=1.8)
    sig = _soft_hpf_fft(sig, 36.0, order=2.0)
    return sig


def synthesize_fretboard_wav(
    fb: dict[str, Any],
    bpm: float = 128.0,
    rhythm: str | None = None,
    single: dict[str, Any] | None = None,
    *,
    output_path: str | Path | None = None,
    cache_dir: str | Path | None = None,
) -> dict[str, Any]:
    """Synthesize (or return cached) 48 kHz stereo WAV for a progression or single chord/note."""
    kind = str(fb.get("kind") or "guitar").lower()
    target_cache = Path(cache_dir) if cache_dir is not None else CACHE_DIR

    if single is not None:
        if output_path is not None:
            wav_path = Path(output_path)
            need_render = True
        else:
            key_payload = json.dumps({"kind": kind, "single": single, "strings": fb.get("strings", 4)}, sort_keys=True)
            digest = hashlib.sha1(key_payload.encode("utf-8")).hexdigest()[:12]
            wav_path = target_cache / f"fb-one-{kind}-{digest}.wav"
            need_render = not wav_path.exists() or wav_path.stat().st_size < 1000
        if need_render:
            if kind == "guitar":
                audio = render_single_chord_preview(single)
            else:
                audio = render_single_bass_note_preview(single, strings=int(fb.get("strings") or 4))
            _write_wav(wav_path, audio)
        dur = round(max(0.3, (wav_path.stat().st_size - 44) / (SR * 4)), 2)
        return {"ok": True, "path": str(wav_path), "single": True, "duration": dur}

    use_rhythm = rhythm if rhythm else detect_default_rhythm(fb)
    bpm_clean = round(max(60.0, min(220.0, float(bpm))), 1)

    if output_path is not None:
        wav_path = Path(output_path)
        need_render = True
    else:
        key_payload = json.dumps({"fb": fb, "bpm": bpm_clean, "rhythm": use_rhythm}, sort_keys=True)
        digest = hashlib.sha1(key_payload.encode("utf-8")).hexdigest()[:12]
        wav_path = target_cache / f"fb-{kind}-{use_rhythm}-{int(round(bpm_clean))}-{digest}.wav"
        need_render = not wav_path.exists() or wav_path.stat().st_size < 1000

    if need_render:
        if kind == "guitar":
            audio = render_guitar_preview(fb, bpm_clean, use_rhythm)
        else:
            audio = render_bass_preview(fb, bpm_clean, use_rhythm)
        _write_wav(wav_path, audio)

    dur = round(max(0.5, (wav_path.stat().st_size - 44) / (SR * 4)), 2)
    return {
        "ok": True,
        "path": str(wav_path),
        "bpm": bpm_clean,
        "rhythm": use_rhythm,
        "duration": dur,
    }


if __name__ == "__main__":
    import sys

    req = json.loads(sys.stdin.read() or "{}")
    out = synthesize_fretboard_wav(
        req.get("fretboard") or {},
        bpm=float(req.get("bpm") or 128.0),
        rhythm=req.get("rhythm") or None,
        single=req.get("single") or None,
        output_path=req.get("output") or None,
    )
    print(json.dumps(out))
