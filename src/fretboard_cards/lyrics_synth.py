"""Warm Vocal-Formant + Beat-Pocket Sonic Preview Synthesizer for Lyrics Cards.

Synthesizes a musical, breathy vocal-melody guide + soft harmonic chord bed +
crisp studio beat click in <150ms (pure NumPy, 48 kHz stereo WAV), allowing
instant audition of a full lyric arrangement or any individual lyric line.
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
CACHE_DIR = Path(tempfile.gettempdir()) / "fretboard-cards-lyrics-previews"

NOTE_TO_SEMI: dict[str, int] = {
    "C": 0, "C#": 1, "DB": 1, "D": 2, "D#": 3, "EB": 3, "E": 4,
    "F": 5, "F#": 6, "GB": 6, "G": 7, "G#": 8, "AB": 8, "A": 9,
    "A#": 10, "BB": 10, "B": 11,
}


def _midi_to_hz(midi: int) -> float:
    return 440.0 * (2.0 ** ((float(midi) - 69.0) / 12.0))


def _mix_add(dst: np.ndarray, src: np.ndarray, start_sample: int) -> None:
    if start_sample >= len(dst) or start_sample < 0:
        return
    end = min(len(dst), start_sample + len(src))
    dst[start_sample:end] += src[: end - start_sample]


def _formant_filter_fft(sig: np.ndarray, f1: float = 460.0, f2: float = 1080.0, f3: float = 2550.0) -> np.ndarray:
    """Shape a harmonic source through warm vocal vowel formants ('ooh'/'ahh')."""
    n = len(sig)
    if n < 16:
        return sig
    freqs = np.fft.rfftfreq(n, 1.0 / SR)

    def _peak(fc: float, bw: float, gain: float) -> np.ndarray:
        return gain / (1.0 + ((freqs - fc) / bw) ** 2)

    resp = (
        0.16
        + _peak(f1, 95.0, 1.05)
        + _peak(f2, 165.0, 0.72)
        + _peak(f3, 280.0, 0.24)
    )
    resp *= 1.0 / np.sqrt(1.0 + (freqs / 5200.0) ** 4)
    safe_f = np.maximum(freqs, 1.0)
    resp *= 1.0 / np.sqrt(1.0 + (110.0 / safe_f) ** 4)
    resp[0] = 0.0
    out = np.fft.irfft(np.fft.rfft(sig) * resp, n=n).astype(np.float32)
    return out


def _synth_vocal_note(
    freq_hz: float,
    dur_s: float,
    velocity: float = 1.0,
    breathy: bool = True,
    bright: bool = False,
    rng: np.random.Generator | None = None,
) -> np.ndarray:
    """Synthesize a warm, expressive breathy vocal-formant guide tone with gentle vibrato."""
    n = max(256, int(dur_s * SR))
    t = np.arange(n, dtype=np.float32) / SR
    if rng is None:
        rng = np.random.default_rng(int(freq_hz * 100) & 0xFFFF)

    # Gentle natural pitch scoop on attack + subtle vibrato blooming after 140ms
    vib_onset = np.clip((t - 0.14) / 0.22, 0.0, 1.0)
    vib = 1.0 + (0.0065 * vib_onset * np.sin(2.0 * math.pi * 5.2 * t))
    scoop = 1.0 - 0.014 * np.exp(-t / 0.032)
    inst_freq = freq_hz * vib * scoop
    phase = 2.0 * math.pi * np.cumsum(inst_freq, dtype=np.float64) / SR

    # Rich glottal-like harmonic spectrum (1/k rolloff up to 10 harmonics)
    sig = np.zeros(n, dtype=np.float32)
    for k in range(1, 11):
        if freq_hz * k > 7500.0:
            break
        amp = 1.0 / (k ** 1.15)
        sig += (amp * np.sin(k * phase)).astype(np.float32)

    if breathy:
        air = rng.uniform(-1.0, 1.0, n).astype(np.float32)
        sig += air * 0.065

    # Blend controlled fundamental under formant-shaped harmonics (avoid boomy sine dominance)
    fund = np.sin(phase).astype(np.float32)
    if bright:
        sig = _formant_filter_fft(sig, f1=640.0, f2=1280.0, f3=2680.0)
    else:
        sig = _formant_filter_fft(sig, f1=440.0, f2=980.0, f3=2450.0)
    warmth = 1.15 if freq_hz < 220.0 else 1.0
    f0_w = 0.08
    sig = (sig * 0.94 + fund * f0_w * warmth).astype(np.float32)

    # Smooth musical ADSR envelope
    env = np.ones(n, dtype=np.float32)
    atk_n = min(int(0.024 * SR), n // 3)
    rel_n = min(int(0.085 * SR), n // 2)
    if atk_n > 1:
        env[:atk_n] = np.linspace(0.0, 1.0, atk_n, dtype=np.float32) ** 0.7
    if rel_n > 1:
        env[-rel_n:] *= np.linspace(1.0, 0.0, rel_n, dtype=np.float32) ** 1.2
    env *= (0.88 + 0.12 * np.exp(-t / max(0.18, dur_s * 0.6)))

    sig *= env
    pk = float(np.max(np.abs(sig))) if n > 0 else 1.0
    if pk > 1e-6:
        sig /= pk
    return sig * float(velocity) * 0.72


def _synth_warm_pad_chord(root_midi: int, is_minor: bool, dur_s: float, level: float = 0.14) -> np.ndarray:
    """Soft electric-piano / pad chord bed providing harmonic context under the vocal guide."""
    n = max(256, int(dur_s * SR))
    t = np.arange(n, dtype=np.float32) / SR
    intervals = [0, 3, 7, 10] if is_minor else [0, 4, 7, 11]
    base = root_midi - 12 if root_midi >= 60 else root_midi
    pad = np.zeros(n, dtype=np.float32)
    for iv in intervals:
        hz = _midi_to_hz(base + iv)
        pad += (0.75 * np.sin(2.0 * math.pi * hz * t) + 0.18 * np.sin(4.0 * math.pi * hz * t)).astype(np.float32)
    pad /= len(intervals)
    atk_n = min(int(0.06 * SR), n // 3)
    rel_n = min(int(0.18 * SR), n // 2)
    if atk_n > 1:
        pad[:atk_n] *= np.linspace(0.0, 1.0, atk_n, dtype=np.float32)
    if rel_n > 1:
        pad[-rel_n:] *= np.linspace(1.0, 0.0, rel_n, dtype=np.float32)
    return pad * level


def _apply_articulation_dip(
    sig: np.ndarray,
    *,
    dip_db: float = -12.0,
    dip_half_ms: float = 32.0,
) -> np.ndarray:
    """Apply a smooth cosine articulation dip at the head of a syllable to separate consecutive notes."""
    n = len(sig)
    dip_half_n = min(n // 2, max(16, int(round(dip_half_ms * 0.001 * SR))))
    if dip_half_n <= 0:
        return sig
    dip_gain = 10.0 ** (dip_db / 20.0)
    ramp = dip_gain + (1.0 - dip_gain) * 0.5 * (1.0 - np.cos(np.linspace(0.0, math.pi, dip_half_n, dtype=np.float32)))
    out = sig.copy()
    out[:dip_half_n] *= ramp
    return out


def _add_click_track(mix: np.ndarray, total_beats: int, beat_s: float, level: float = 0.13) -> None:
    n = len(mix)
    for b in range(total_beats):
        pos = int(round(b * beat_s * SR))
        if pos >= n - 64:
            break
        is_down = (b % 4 == 0)
        cl_len = min(int(0.024 * SR), n - pos)
        t = np.arange(cl_len, dtype=np.float32) / SR
        if is_down:
            body = (
                0.72 * np.sin(2.0 * math.pi * 1620.0 * t)
                + 0.34 * np.sin(2.0 * math.pi * 810.0 * t)
            ) * np.exp(-t / 0.0075)
            gain = level * 2.30
        else:
            body = (
                0.72 * np.sin(2.0 * math.pi * 1120.0 * t)
                + 0.32 * np.sin(2.0 * math.pi * 560.0 * t)
            ) * np.exp(-t / 0.0065)
            gain = level * 2.05
        tpk = float(np.max(np.abs(body)))
        if tpk > 1e-6:
            body = body / tpk
        mix[pos : pos + cl_len] += (body * gain).astype(np.float32)


def _write_stereo_wav(path: Path, left: np.ndarray, right: np.ndarray) -> None:
    peak = max(
        float(np.max(np.abs(left))) if len(left) else 1.0,
        float(np.max(np.abs(right))) if len(right) else 1.0,
    )
    if peak > 1e-6:
        scale = 0.84 / peak
        left = left * scale
        right = right * scale
    stereo = np.stack([left, right], axis=1)
    pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def _parse_key_root(key_str: str) -> tuple[int, bool]:
    raw = str(key_str or "Dm").strip()
    is_minor = raw.lower().endswith("m") and not raw.lower().endswith("maj")
    root_tok = raw[:-1] if is_minor else raw.split()[0]
    semi = NOTE_TO_SEMI.get(root_tok.upper(), 2)
    return 60 + semi, is_minor


def render_lyrics_preview(card: dict[str, Any], line_index: int | None = None) -> tuple[np.ndarray, np.ndarray]:
    """Render stereo (left, right) float32 vocal-formant preview buffers at 48 kHz."""
    lines = card.get("lines") or []
    if not lines:
        z = np.zeros(SR, dtype=np.float32)
        return z, z

    bpm = max(60.0, min(220.0, float(card.get("bpm") or 128.0)))
    beat_s = 60.0 / bpm
    key_root, is_minor = _parse_key_root(str(card.get("key") or "Dm"))

    if line_index is not None and 0 <= line_index < len(lines):
        selected = [lines[line_index]]
        count_in_beats = 2.0  # Quick 2-beat count-in to lock onto Beat 1
    else:
        selected = list(lines)
        count_in_beats = 0.0

    # Place selected lines compactly in playback time (preserving bar spacing up to 2-bar gap)
    placements: list[tuple[float, float, dict[str, Any]]] = []
    cursor_beats = count_in_beats
    prev_end_bar: float | None = None
    for ln in selected:
        bar = float(ln.get("bar") or 1)
        bars = max(0.5, float(ln.get("bars") or 2.0))
        if prev_end_bar is not None:
            gap_bars = bar - prev_end_bar
            if 0.0 < gap_bars <= 2.0:
                cursor_beats += max(1, int(round(gap_bars))) * 4.0
            elif gap_bars > 2.0:
                cursor_beats += 4.0  # Compress long silent gaps to 1 clean downbeat-aligned bar
            cursor_beats = math.ceil((cursor_beats - 1e-6) / 4.0) * 4.0
        dur_beats = bars * 4.0
        placements.append((cursor_beats, dur_beats, ln))
        cursor_beats += dur_beats
        prev_end_bar = bar + bars

    total_beats = int(math.ceil(cursor_beats))
    total_s = cursor_beats * beat_s + 0.55
    n_total = int(total_s * SR)
    left = np.zeros(n_total, dtype=np.float32)
    right = np.zeros(n_total, dtype=np.float32)
    rng = np.random.default_rng(2026)

    for start_beat, dur_beats, ln in placements:
        midis = ln.get("midi") or []
        beats = ln.get("beats") or []
        layer = str(ln.get("layer") or "Lead").lower()
        sec = str(ln.get("section") or "").lower()
        is_double = ("double" in layer or "l/r" in layer or "harm" in layer)
        is_bright = any(k in sec for k in ("build", "drop", "chorus", "hook")) or ("falsetto" in layer)
        is_breathy = ("whisper" in layer or "breathy" in str(ln.get("delivery") or "").lower() or not is_bright)

        # Warm tucked harmony bed under each line
        bed_root = int(midis[0]) if midis else key_root
        pad = _synth_warm_pad_chord(bed_root, is_minor, dur_beats * beat_s, level=0.13)
        bed_pos = int(start_beat * beat_s * SR)
        _mix_add(left, pad, bed_pos)
        _mix_add(right, pad, bed_pos)

        if not midis:
            continue
        for ni, mval in enumerate(midis):
            b_off = float(beats[ni]) if ni < len(beats) else (ni * (dur_beats / max(1, len(midis))))
            if ni + 1 < len(beats):
                n_dur_beats = max(0.32, min(2.2, float(beats[ni + 1]) - b_off - 0.06))
            else:
                n_dur_beats = max(0.55, min(2.4, dur_beats - b_off - 0.15))

            hz = _midi_to_hz(int(mval))
            pos = max(0, int((start_beat + b_off) * beat_s * SR))
            vox = _synth_vocal_note(hz, n_dur_beats * beat_s, velocity=0.95, breathy=is_breathy, bright=is_bright, rng=rng)
            if ni > 0:
                vox = _apply_articulation_dip(vox, dip_db=-12.0, dip_half_ms=32.0)
            _mix_add(left, vox, pos)
            _mix_add(right, vox, pos)

            # For Double L/R or Harmony layers, add wide stereo shimmer doubles
            if is_double:
                detune_l = _synth_vocal_note(hz * 1.0045, n_dur_beats * beat_s, velocity=0.52, breathy=True, bright=is_bright, rng=rng)
                detune_r = _synth_vocal_note(hz * 0.9955, n_dur_beats * beat_s, velocity=0.52, breathy=True, bright=is_bright, rng=rng)
                _mix_add(left, detune_l, pos + int(0.011 * SR))
                _mix_add(right, detune_r, pos + int(0.017 * SR))

    # Subtle airy room width (gentle 14ms/19ms stereo breath reflection)
    d_l = int(0.014 * SR)
    d_r = int(0.019 * SR)
    if n_total > d_r:
        wet_l = np.concatenate([np.zeros(d_l, dtype=np.float32), right[:-d_l]]) * 0.16
        wet_r = np.concatenate([np.zeros(d_r, dtype=np.float32), left[:-d_r]]) * 0.16
        left += wet_l
        right += wet_r

    # Crisp studio beat pocket click (balanced with new harmonic click voicing)
    click = np.zeros(n_total, dtype=np.float32)
    _add_click_track(click, total_beats, beat_s, level=0.07)
    left += click
    right += click
    return left, right


def synthesize_lyrics_wav(
    card: dict[str, Any],
    line_index: int | None = None,
    *,
    output_path: str | Path | None = None,
    cache_dir: str | Path | None = None,
) -> dict[str, Any]:
    """Synthesize (or return cached) 48 kHz stereo WAV for a lyrics card or single line."""
    target_cache = Path(cache_dir) if cache_dir is not None else CACHE_DIR
    if output_path is not None:
        wav_path = Path(output_path)
        need_render = True
    else:
        key_payload = json.dumps({"card": card, "line_index": line_index}, sort_keys=True)
        digest = hashlib.sha1(key_payload.encode("utf-8")).hexdigest()[:12]
        suffix = f"ln{line_index}" if line_index is not None else "all"
        wav_path = target_cache / f"lyr-{suffix}-{digest}.wav"
        need_render = not wav_path.exists() or wav_path.stat().st_size < 1000

    if need_render:
        left, right = render_lyrics_preview(card, line_index=line_index)
        _write_stereo_wav(wav_path, left, right)

    dur = round(max(0.4, (wav_path.stat().st_size - 44) / (SR * 4)), 2)
    return {
        "ok": True,
        "path": str(wav_path),
        "duration": dur,
        "bpm": float(card.get("bpm") or 128.0),
        "single": line_index is not None,
    }


if __name__ == "__main__":
    import sys

    req = json.loads(sys.stdin.read() or "{}")
    li = req.get("lineIndex")
    out = synthesize_lyrics_wav(
        req.get("lyricsCard") or {},
        line_index=int(li) if li is not None else None,
        output_path=req.get("output") or None,
    )
    print(json.dumps(out))
