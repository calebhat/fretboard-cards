"""Lyrics & Vocal Arrangement Timeline Library and Tag Parser.

Parses explicit ``[[LYRICS:{...}]]`` blocks into structured, bar-mapped,
editable vocal arrangement cards with:
  - Per-bar timing (start bar + bar span)
  - Vocal layer badges (Lead, Double L/R, Harmony, Whisper, Falsetto, Chop)
  - Beat-aligned phrase slots + pitch contour notes (note names + MIDI)
  - Optional JSON cue-sheet export for external DAWs or HUD overlays
"""

from __future__ import annotations

import hashlib
import json
import re
import time
from pathlib import Path
from typing import Any

NOTE_TO_SEMI: dict[str, int] = {
    "C": 0, "B#": 0,
    "C#": 1, "DB": 1,
    "D": 2,
    "D#": 3, "EB": 3,
    "E": 4, "FB": 4,
    "F": 5, "E#": 5,
    "F#": 6, "GB": 6,
    "G": 7,
    "G#": 8, "AB": 8,
    "A": 9,
    "A#": 10, "BB": 10,
    "B": 11, "CB": 11,
}

SEMI_TO_NOTE_SHARP = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
SEMI_TO_NOTE_FLAT = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]

MINOR_INTERVALS = [0, 2, 3, 5, 7, 8, 10]
MAJOR_INTERVALS = [0, 2, 4, 5, 7, 9, 11]

# Natural singable vocal contour templates (scale degree indices: 0=root, 2=3rd, 3=4th, 4=5th, 6=7th, 7=octave)
CONTOUR_TEMPLATES: list[list[int]] = [
    [0, 2, 3, 4, 2, 0],       # Gentle rise & resolve
    [2, 3, 4, 4, 3, 2],       # Storytelling mid-register arc
    [0, 2, 4, 5, 4, 2],       # Emotional lift
    [4, 3, 2, 0, 2, 0],       # Tender cadence down
    [4, 5, 6, 7, 6, 4],       # Pre-chorus / Build soar
    [7, 6, 4, 5, 4, 2],       # Anthemic drop hook
]


def parse_note_to_midi(note_str: str, default_octave: int = 4) -> int | None:
    """Convert a pitch name such as 'D4', 'Bb3', or 'F#5' to a clamped MIDI number (36..88)."""
    raw = str(note_str or "").strip()
    if not raw:
        return None
    m = re.match(r"^([A-Ga-g])([#b♯♭]?)(-?\d)?$", raw)
    if not m:
        return None
    letter = m.group(1).upper()
    acc = m.group(2).replace("♯", "#").replace("♭", "b")
    oct_s = m.group(3)
    key = (letter + acc).upper()
    if key not in NOTE_TO_SEMI:
        return None
    octave = int(oct_s) if oct_s is not None else default_octave
    midi = (octave + 1) * 12 + NOTE_TO_SEMI[key]
    return max(36, min(88, midi))


def midi_to_note_name(midi: int, use_flats: bool = True) -> str:
    """Convert a MIDI note number to a pitch name (e.g. 62 -> 'D4')."""
    m = max(24, min(108, int(midi)))
    names = SEMI_TO_NOTE_FLAT if use_flats else SEMI_TO_NOTE_SHARP
    return f"{names[m % 12]}{(m // 12) - 1}"


def _scale_notes_for_key(key_str: str, base_octave: int = 3) -> tuple[list[int], bool]:
    raw = str(key_str or "Dm").strip()
    m = re.match(r"^([A-Ga-g][#b]?)\s*(m|min|minor|maj|major)?", raw, re.IGNORECASE)
    if not m:
        root_semi, is_minor, use_flats = 2, True, True
    else:
        rk = m.group(1)[0].upper() + (m.group(1)[1:].lower() if len(m.group(1)) > 1 else "")
        root_semi = NOTE_TO_SEMI.get(rk.upper(), 2)
        qual = (m.group(2) or "").lower()
        is_minor = qual.startswith("m") and not qual.startswith("maj")
        use_flats = ("b" in rk) or (rk in ("D", "F", "G", "C") and is_minor) or (rk == "F" and not is_minor)

    intervals = MINOR_INTERVALS if is_minor else MAJOR_INTERVALS
    # Keep default auto-generated range comfortable & moderate (<= D4 default, <= F4 max)
    base_midi = (base_octave + 1) * 12 + root_semi
    if base_midi > 55:
        base_midi -= 12
    raw_scale = [base_midi + iv for iv in intervals] + [base_midi + 12 + iv for iv in intervals[:4]]
    scale = [min(65, max(48, n)) for n in raw_scale]
    return scale, use_flats


def normalize_layer(layer_raw: str, section: str = "") -> str:
    """Normalize a vocal layer label into a canonical badge name."""
    s = f"{layer_raw} {section}".lower()
    if any(k in s for k in ("double", "l/r", "wide", "stack")):
        return "Double L/R"
    if any(k in s for k in ("harm", "3rd", "5th", "oct")):
        return "Harmony"
    if any(k in s for k in ("whisper", "breathy adlib", "air")):
        return "Whisper"
    if any(k in s for k in ("falsetto", "head", "soar", "high")):
        return "Falsetto"
    if any(k in s for k in ("chop", "vocoder", "glitch")):
        return "Chop"
    return "Lead"


def _default_beats_for_count(count: int, total_beats: float) -> list[float]:
    """Distribute vocal phrase hits naturally across the bar span."""
    n = max(1, count)
    # Leave ~1.25 beats of breathing space at the end of a 2-bar (8-beat) phrase
    usable = max(1.0, total_beats - (1.25 if total_beats >= 6.0 else 0.5))
    if n == 1:
        return [0.0]
    step = usable / n
    # Quantize gently to 1/4 beat (16th-note) grid for crisp visual alignment
    return [round(round((i * step) * 4.0) / 4.0, 2) for i in range(n)]


def _auto_melody_for_line(
    lyric: str,
    section: str,
    line_idx: int,
    bars: float,
    key_str: str,
) -> tuple[list[str], list[int], list[float]]:
    words = [w for w in re.split(r"\s+", lyric.strip()) if w]
    n_notes = max(2, min(8, len(words)))
    scale, use_flats = _scale_notes_for_key(key_str)
    sec_low = section.lower()
    if any(k in sec_low for k in ("build", "pre", "lift")):
        tpl = CONTOUR_TEMPLATES[4]
    elif any(k in sec_low for k in ("drop", "chorus", "hook")):
        tpl = CONTOUR_TEMPLATES[5]
    else:
        tpl = CONTOUR_TEMPLATES[line_idx % 4]

    midis: list[int] = []
    for i in range(n_notes):
        deg = tpl[int(round(i * (len(tpl) - 1) / max(1, n_notes - 1)))]
        midis.append(scale[min(len(scale) - 1, max(0, deg))])
    names = [midi_to_note_name(m, use_flats=use_flats) for m in midis]
    beats = _default_beats_for_count(n_notes, max(2.0, bars * 4.0))
    return names, midis, beats


def normalize_lyrics_line(
    raw: dict[str, Any],
    idx: int,
    default_bar: int,
    key_str: str,
    prev_section: str = "Verse 1",
) -> dict[str, Any] | None:
    """Validate and enrich a single lyric line with notes, MIDI pitches, and beat offsets."""
    if not isinstance(raw, dict):
        return None
    lyric = str(raw.get("lyric") or raw.get("text") or "").strip()
    if not lyric:
        return None

    section = str(raw.get("section") or prev_section or "Verse 1").strip()
    try:
        bar = max(1, int(raw.get("bar") if raw.get("bar") is not None else default_bar))
    except (TypeError, ValueError):
        bar = max(1, default_bar)
    try:
        bars = float(raw.get("bars") if raw.get("bars") is not None else 2.0)
        bars = max(0.5, min(16.0, bars))
    except (TypeError, ValueError):
        bars = 2.0

    layer = normalize_layer(str(raw.get("layer") or ""), section if not raw.get("layer") else "")
    delivery = str(raw.get("delivery") or raw.get("cue") or "").strip()
    total_beats = bars * 4.0

    # Parse explicit notes (either list of strings ["D4","F4"] or space-separated string "D4 F4 G4 A4")
    raw_notes = raw.get("notes")
    parsed_names: list[str] = []
    parsed_midis: list[int] = []
    if isinstance(raw_notes, str):
        tokens = [t.strip() for t in re.split(r"[\s,→>-]+", raw_notes) if t.strip()]
    elif isinstance(raw_notes, list):
        tokens = [str(t).strip() for t in raw_notes if str(t).strip()]
    else:
        tokens = []

    _, use_flats = _scale_notes_for_key(key_str)
    for tok in tokens[:16]:
        mv = parse_note_to_midi(tok)
        if mv is not None:
            parsed_midis.append(mv)
            parsed_names.append(midi_to_note_name(mv, use_flats=use_flats))

    # Parse explicit beat offsets (allow anacrusis pickup beats [-1.5, 0) when bar > 1; clamp against >=4-beat bar)
    raw_beats = raw.get("beats")
    parsed_beats: list[float] = []
    allow_pickup = bar > 1
    beat_lo = -1.5 if allow_pickup else 0.0
    beat_hi = max(total_beats, 4.0) - 0.25
    if isinstance(raw_beats, list):
        for b in raw_beats[:16]:
            try:
                bv = max(beat_lo, min(beat_hi, float(b)))
                parsed_beats.append(round(bv, 2))
            except (TypeError, ValueError):
                pass

    if not parsed_midis:
        parsed_names, parsed_midis, auto_beats = _auto_melody_for_line(lyric, section, idx, bars, key_str)
        if not parsed_beats:
            parsed_beats = auto_beats

    if len(parsed_beats) != len(parsed_midis):
        parsed_beats = _default_beats_for_count(len(parsed_midis), total_beats)

    # Ensure beats are strictly non-decreasing
    parsed_beats.sort()

    bars_clean: int | float = int(bars) if abs(bars - round(bars)) < 1e-4 else round(bars, 2)
    return {
        "id": str(raw.get("id") or f"l{idx + 1}"),
        "section": section,
        "bar": bar,
        "bars": bars_clean,
        "lyric": lyric,
        "layer": layer,
        "delivery": delivery,
        "notes": parsed_names,
        "midi": parsed_midis,
        "beats": parsed_beats,
    }


def _phrases_to_legacy_lines(phrases: list[Any], layer_name: str) -> list[dict[str, Any]]:
    out: list[dict[str, Any]] = []
    for ph in phrases:
        if not isinstance(ph, dict):
            continue
        item = dict(ph)
        if not item.get("layer"):
            item["layer"] = layer_name
        out.append(item)
    return out


def normalize_lyrics_card(obj: dict[str, Any], preserve_id: str | None = None) -> dict[str, Any] | None:
    """Validate & enrich a lyrics arrangement card into a clean UI-ready dictionary."""
    if not isinstance(obj, dict):
        return None
    raw_lines = obj.get("lines") or []
    raw_layers = obj.get("layers") or []
    if (not isinstance(raw_lines, list) or not raw_lines) and isinstance(raw_layers, list) and raw_layers:
        merged_raw: list[dict[str, Any]] = []
        for ly in raw_layers:
            if isinstance(ly, dict) and isinstance(ly.get("phrases"), list):
                ly_name = str(ly.get("name") or ly.get("role") or "Lead")
                merged_raw.extend(_phrases_to_legacy_lines(ly["phrases"], ly_name))
        merged_raw.sort(
            key=lambda x: (
                float(x.get("bar") or 1),
                0 if str(x.get("layer") or "").strip().lower() == "lead" else 1,
            )
        )
        raw_lines = merged_raw
    if not isinstance(raw_lines, list) or not raw_lines:
        return None

    key_str = str(obj.get("key") or "Dm").strip()
    try:
        bpm = round(max(60.0, min(220.0, float(obj.get("bpm") or 128.0))), 1)
    except (TypeError, ValueError):
        bpm = 128.0

    lines: list[dict[str, Any]] = []
    next_bar = 1
    prev_sec = "Verse 1"
    for idx, item in enumerate(raw_lines[:32]):
        if isinstance(item, str):
            item = {"lyric": item, "bar": next_bar, "bars": 2, "section": prev_sec}
        norm = normalize_lyrics_line(item, idx, next_bar, key_str, prev_section=prev_sec)
        if norm:
            lines.append(norm)
            prev_sec = norm["section"]
            next_bar = int(norm["bar"] + max(1, int(round(float(norm["bars"])))))

    if not lines:
        return None

    title = str(obj.get("title") or "Vocal & Lyrics Arrangement").strip()
    card: dict[str, Any] = {
        "title": title,
        "key": key_str,
        "bpm": bpm,
        "lines": lines,
    }
    if obj.get("bpmLocked") is not None:
        card["bpmLocked"] = bool(obj.get("bpmLocked"))
    if isinstance(raw_layers, list) and raw_layers:
        card["layers"] = list(raw_layers)
    if preserve_id:
        card["cardId"] = str(preserve_id)
    elif obj.get("cardId"):
        card["cardId"] = str(obj["cardId"])
    else:
        digest = hashlib.sha1(json.dumps(card, sort_keys=True).encode("utf-8")).hexdigest()[:10]
        card["cardId"] = f"lyr:{digest}"
    return card


def parse_lyrics_tags(
    text: str,
    default_bpm: float | None = None,
    default_key: str | None = None,
) -> tuple[str, list[dict[str, Any]]]:
    """Extract explicit ``[[LYRICS:{...}]]`` blocks and return ``(clean_text, lyrics_cards)``."""
    if not text:
        return "", []
    cards: list[dict[str, Any]] = []

    def _consume(m: re.Match[str]) -> str:
        raw_json = m.group(1).strip()
        try:
            parsed = json.loads(raw_json)
            items = parsed if isinstance(parsed, list) else [parsed]
            for item in items:
                if isinstance(item, dict):
                    if default_bpm and not item.get("bpm"):
                        item["bpm"] = default_bpm
                    if default_key and not item.get("key"):
                        item["key"] = default_key
                    norm = normalize_lyrics_card(item)
                    if norm:
                        cards.append(norm)
        except Exception:
            pass
        return ""

    cleaned = re.sub(r"\[\[LYRICS:([\s\S]*?)\]\]", _consume, text).strip()
    return cleaned, cards


def export_lyrics_cue_sheet(
    card: dict[str, Any],
    output_path: str | Path | None = None,
) -> list[dict[str, Any]]:
    """Build bar/beat-mapped cue-sheet entries and optionally persist them to JSON."""
    cue_lines: list[dict[str, Any]] = []
    for idx, ln in enumerate(card.get("lines") or []):
        bar = int(ln.get("bar") or 1)
        bars = float(ln.get("bars") or 2.0)
        sec = str(ln.get("section") or "Verse")
        layer = str(ln.get("layer") or "Lead")
        cue_lines.append({
            "index": idx + 1,
            "section": f"{sec} ({layer})" if layer and layer.lower() not in sec.lower() else sec,
            "lyric": str(ln.get("lyric") or ""),
            "bar": bar,
            "bars": bars,
            "layer": layer,
            "delivery": str(ln.get("delivery") or ""),
            "notes": list(ln.get("notes") or []),
            "beats": list(ln.get("beats") or []),
            "startBeats": round((bar - 1) * 4.0, 2),
            "lengthBeats": round(bars * 4.0, 2),
        })
    if output_path is not None:
        target = Path(output_path)
        target.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            "ts": time.time(),
            "title": card.get("title") or "Lyrics",
            "key": card.get("key") or "Dm",
            "bpm": float(card.get("bpm") or 128.0),
            "lines": cue_lines,
        }
        target.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    return cue_lines
