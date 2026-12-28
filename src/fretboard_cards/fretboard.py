"""Guitar Chord & Bass Fretboard Visualizer Library and Tag Parser.

Parses ``[[FRETBOARD:{...}]]`` blocks emitted by LLM assistants or music tools
and optionally detects plain-text guitar chord or bass line progressions into
normalized, UI-ready fretboard card dictionaries.

String indexing convention:
  - Guitar (6 strings, EADGBE): 0=Low E, 1=A, 2=D, 3=G, 4=B, 5=High e
  - Bass   (4 strings, EADG):   0=E, 1=A, 2=D, 3=G
  - Fret values: -1 = muted (x), 0 = open (o), 1..24 = fret number
"""

from __future__ import annotations

import hashlib
import json
import re
from typing import Any

# Semitone offsets from C
NOTE_TO_SEMI: dict[str, int] = {
    "C": 0, "C#": 1, "Db": 1,
    "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "Fb": 4, "E#": 5,
    "F": 5, "F#": 6, "Gb": 6,
    "G": 7, "G#": 8, "Ab": 8,
    "A": 9, "A#": 10, "Bb": 10,
    "B": 11, "Cb": 11, "B#": 0,
}

# Standard guitar chord voicings (Low E -> High e). Roots list marks root string indices.
CHORD_LIBRARY: dict[str, dict[str, Any]] = {
    # Open Major / Minor / Extended favorites
    "C":      {"frets": [-1, 3, 2, 0, 1, 0], "root": [1]},
    "Cmaj7":  {"frets": [-1, 3, 2, 0, 0, 0], "root": [1]},
    "Cadd9":  {"frets": [-1, 3, 2, 0, 3, 0], "root": [1]},
    "Csus2":  {"frets": [-1, 3, 0, 0, 3, 3], "root": [1]},
    "C7":     {"frets": [-1, 3, 2, 3, 1, 0], "root": [1]},
    "Cm":     {"frets": [-1, 3, 5, 5, 4, 3], "root": [1], "barre": {"fret": 3, "from": 1, "to": 5}},
    "Cm7":    {"frets": [-1, 3, 5, 3, 4, 3], "root": [1], "barre": {"fret": 3, "from": 1, "to": 5}},
    "D":      {"frets": [-1, -1, 0, 2, 3, 2], "root": [2]},
    "Dmaj7":  {"frets": [-1, -1, 0, 2, 2, 2], "root": [2]},
    "Dsus2":  {"frets": [-1, -1, 0, 2, 3, 0], "root": [2]},
    "Dsus4":  {"frets": [-1, -1, 0, 2, 3, 3], "root": [2]},
    "Dadd9":  {"frets": [-1, 5, 4, 2, 3, 0], "root": [1]},
    "D7":     {"frets": [-1, -1, 0, 2, 1, 2], "root": [2]},
    "Dm":     {"frets": [-1, -1, 0, 2, 3, 1], "root": [2]},
    "Dm7":    {"frets": [-1, -1, 0, 2, 1, 1], "root": [2]},
    "Dm9":    {"frets": [-1, 5, 3, 5, 5, -1], "root": [1]},
    "E":      {"frets": [0, 2, 2, 1, 0, 0], "root": [0]},
    "Em":     {"frets": [0, 2, 2, 0, 0, 0], "root": [0]},
    "Em7":    {"frets": [0, 2, 2, 0, 3, 0], "root": [0]},
    "Em9":    {"frets": [0, 2, 4, 0, 3, 2], "root": [0]},
    "E7":     {"frets": [0, 2, 0, 1, 0, 0], "root": [0]},
    "F":      {"frets": [1, 3, 3, 2, 1, 1], "root": [0], "barre": {"fret": 1, "from": 0, "to": 5}},
    "Fmaj7":  {"frets": [-1, -1, 3, 2, 1, 0], "root": [2]},
    "Fadd9":  {"frets": [-1, -1, 3, 2, 1, 3], "root": [2]},
    "Fm":     {"frets": [1, 3, 3, 1, 1, 1], "root": [0], "barre": {"fret": 1, "from": 0, "to": 5}},
    "Fm7":    {"frets": [1, 3, 1, 1, 1, 1], "root": [0], "barre": {"fret": 1, "from": 0, "to": 5}},
    "G":      {"frets": [3, 2, 0, 0, 3, 3], "root": [0]},
    "Gmaj7":  {"frets": [3, 2, 0, 0, 0, 2], "root": [0]},
    "G6":     {"frets": [3, 2, 0, 0, 0, 0], "root": [0]},
    "G7":     {"frets": [3, 2, 0, 0, 0, 1], "root": [0]},
    "Gm":     {"frets": [3, 5, 5, 3, 3, 3], "root": [0], "barre": {"fret": 3, "from": 0, "to": 5}},
    "Gm7":    {"frets": [3, 5, 3, 3, 3, 3], "root": [0], "barre": {"fret": 3, "from": 0, "to": 5}},
    "A":      {"frets": [-1, 0, 2, 2, 2, 0], "root": [1]},
    "Amaj7":  {"frets": [-1, 0, 2, 1, 2, 0], "root": [1]},
    "Asus2":  {"frets": [-1, 0, 2, 2, 0, 0], "root": [1]},
    "Asus4":  {"frets": [-1, 0, 2, 2, 3, 0], "root": [1]},
    "A7":     {"frets": [-1, 0, 2, 0, 2, 0], "root": [1]},
    "Am":     {"frets": [-1, 0, 2, 2, 1, 0], "root": [1]},
    "Am7":    {"frets": [-1, 0, 2, 0, 1, 0], "root": [1]},
    "Am9":    {"frets": [-1, 0, 2, 4, 1, 0], "root": [1]},
    "Bb":     {"frets": [-1, 1, 3, 3, 3, 1], "root": [1], "barre": {"fret": 1, "from": 1, "to": 5}},
    "Bbmaj7": {"frets": [-1, 1, 3, 2, 3, 1], "root": [1], "barre": {"fret": 1, "from": 1, "to": 5}},
    "Bbm":    {"frets": [-1, 1, 3, 3, 2, 1], "root": [1], "barre": {"fret": 1, "from": 1, "to": 5}},
    "B":      {"frets": [-1, 2, 4, 4, 4, 2], "root": [1], "barre": {"fret": 2, "from": 1, "to": 5}},
    "Bm":     {"frets": [-1, 2, 4, 4, 3, 2], "root": [1], "barre": {"fret": 2, "from": 1, "to": 5}},
    "Bm7":    {"frets": [-1, 2, 4, 2, 3, 2], "root": [1], "barre": {"fret": 2, "from": 1, "to": 5}},
    "Eb":     {"frets": [-1, 6, 8, 8, 8, 6], "root": [1], "barre": {"fret": 6, "from": 1, "to": 5}},
    "Ebmaj7": {"frets": [-1, 6, 8, 7, 8, 6], "root": [1], "barre": {"fret": 6, "from": 1, "to": 5}},
    "Ab":     {"frets": [4, 6, 6, 5, 4, 4], "root": [0], "barre": {"fret": 4, "from": 0, "to": 5}},
    "Abmaj7": {"frets": [4, 6, 5, 5, 4, 4], "root": [0], "barre": {"fret": 4, "from": 0, "to": 5}},
    "F#m":    {"frets": [2, 4, 4, 2, 2, 2], "root": [0], "barre": {"fret": 2, "from": 0, "to": 5}},
    "F#m7":   {"frets": [2, 4, 2, 2, 2, 2], "root": [0], "barre": {"fret": 2, "from": 0, "to": 5}},

    # Rock / Punk Power Chords (5) — standard ergonomic shapes
    "E5":  {"frets": [0, 2, 2, -1, -1, -1], "root": [0]},
    "F5":  {"frets": [1, 3, 3, -1, -1, -1], "root": [0]},
    "F#5": {"frets": [2, 4, 4, -1, -1, -1], "root": [0]},
    "Gb5": {"frets": [2, 4, 4, -1, -1, -1], "root": [0]},
    "G5":  {"frets": [3, 5, 5, -1, -1, -1], "root": [0]},
    "G#5": {"frets": [4, 6, 6, -1, -1, -1], "root": [0]},
    "Ab5": {"frets": [4, 6, 6, -1, -1, -1], "root": [0]},
    "A5":  {"frets": [-1, 0, 2, 2, -1, -1], "root": [1]},
    "A#5": {"frets": [-1, 1, 3, 3, -1, -1], "root": [1]},
    "Bb5": {"frets": [-1, 1, 3, 3, -1, -1], "root": [1]},
    "B5":  {"frets": [-1, 2, 4, 4, -1, -1], "root": [1]},
    "C5":  {"frets": [-1, 3, 5, 5, -1, -1], "root": [1]},
    "C#5": {"frets": [-1, 4, 6, 6, -1, -1], "root": [1]},
    "Db5": {"frets": [-1, 4, 6, 6, -1, -1], "root": [1]},
    "D5":  {"frets": [-1, 5, 7, 7, -1, -1], "root": [1]},
    "D#5": {"frets": [-1, 6, 8, 8, -1, -1], "root": [1]},
    "Eb5": {"frets": [-1, 6, 8, 8, -1, -1], "root": [1]},
}


def lookup_guitar_chord(symbol: str) -> dict[str, Any] | None:
    """Resolve a chord symbol (e.g. 'D5', 'Bbmaj7', 'F#m9', 'Cadd9') into a 6-string voicing."""
    raw = str(symbol or "").strip()
    if not raw:
        return None
    # Strip trailing parenthetical extensions like (#11) for lookup while keeping original label
    clean = re.sub(r"\([^)]*\)", "", raw).strip()
    if clean in CHORD_LIBRARY:
        entry = dict(CHORD_LIBRARY[clean])
        entry["name"] = raw
        return entry

    m = re.match(r"^([A-G][#b]?)(.*)$", clean)
    if not m:
        return None
    root_name, qual = m.group(1), m.group(2).strip()
    if root_name not in NOTE_TO_SEMI:
        return None
    semi = NOTE_TO_SEMI[root_name]

    # Compute movable E-shape (string 0, E=4) vs A-shape (string 1, A=9) fret positions
    f_e = (semi - 4) % 12
    f_a = (semi - 9) % 12
    # Prefer lower-neck ergonomic position (1..7)
    use_a = (1 <= f_a <= 6) or (f_e > 7)
    f = f_a if use_a else f_e

    if qual == "5":
        if use_a:
            return {"name": raw, "frets": [-1, f, f + 2, f + 2, -1, -1], "root": [1]}
        return {"name": raw, "frets": [f, f + 2, f + 2, -1, -1, -1], "root": [0]}

    q = qual.lower()
    if q in ("m", "min"):
        if use_a:
            return {
                "name": raw,
                "frets": [-1, f, f + 2, f + 2, f + 1, f],
                "root": [1],
                "barre": {"fret": f, "from": 1, "to": 5} if f > 0 else None,
            }
        return {
            "name": raw,
            "frets": [f, f + 2, f + 2, f, f, f],
            "root": [0],
            "barre": {"fret": f, "from": 0, "to": 5} if f > 0 else None,
        }

    if q in ("m7", "min7"):
        if use_a:
            return {
                "name": raw,
                "frets": [-1, f, f + 2, f, f + 1, f],
                "root": [1],
                "barre": {"fret": f, "from": 1, "to": 5} if f > 0 else None,
            }
        return {
            "name": raw,
            "frets": [f, f + 2, f, f, f, f],
            "root": [0],
            "barre": {"fret": f, "from": 0, "to": 5} if f > 0 else None,
        }

    if q in ("m9", "min9"):
        f_root = f_a if f_a >= 2 else f_a + 12
        return {"name": raw, "frets": [-1, f_root, f_root - 2, f_root, f_root, -1], "root": [1]}

    if q in ("maj7", "maj9", "M7"):
        if use_a:
            return {
                "name": raw,
                "frets": [-1, f, f + 2, f + 1, f + 2, f],
                "root": [1],
                "barre": {"fret": f, "from": 1, "to": 5} if f > 0 else None,
            }
        return {"name": raw, "frets": [f, -1, f + 1, f + 1, f, -1], "root": [0]}

    if q in ("7", "dom7"):
        if use_a:
            return {
                "name": raw,
                "frets": [-1, f, f + 2, f, f + 2, f],
                "root": [1],
                "barre": {"fret": f, "from": 1, "to": 5} if f > 0 else None,
            }
        return {
            "name": raw,
            "frets": [f, f + 2, f, f + 1, f, f],
            "root": [0],
            "barre": {"fret": f, "from": 0, "to": 5} if f > 0 else None,
        }

    if q in ("sus2", "add9", "6sus4", "sus4", ""):
        if use_a:
            return {
                "name": raw,
                "frets": [-1, f, f + 2, f + 2, f + 2, f],
                "root": [1],
                "barre": {"fret": f, "from": 1, "to": 5} if f > 0 else None,
            }
        return {
            "name": raw,
            "frets": [f, f + 2, f + 2, f + 1, f, f],
            "root": [0],
            "barre": {"fret": f, "from": 0, "to": 5} if f > 0 else None,
        }

    return None


def resolve_bass_note(note_name: str) -> tuple[int, int]:
    """Map a bass note name (e.g. 'D', 'Bb', 'F', 'C') to an ergonomic 4-string (string 0..3, fret 0..9)."""
    m = re.match(r"^([A-G][#b]?)", str(note_name or "").strip())
    if not m or m.group(1) not in NOTE_TO_SEMI:
        return (0, 0)
    semi = NOTE_TO_SEMI[m.group(1)]
    # Prefer E string (4) for E..A# (frets 0..6), A string (9) for A..E (frets 0..7)
    f_e = (semi - 4) % 12
    f_a = (semi - 9) % 12
    if f_e <= 6 and f_e != 5:  # E(0), F(1), F#(2), G(3), Ab(4), Bb(6)
        return (0, f_e)
    if f_a <= 7:               # A(0), Bb(1), B(2), C(3), C#(4), D(5), Eb(6), E(7)
        return (1, f_a)
    return (0, f_e)


def normalize_fretboard(obj: dict[str, Any]) -> dict[str, Any] | None:
    """Validate & enrich a fretboard spec into a clean UI-ready dictionary."""
    if not isinstance(obj, dict):
        return None
    kind = str(obj.get("kind") or "").lower().strip()
    if not kind:
        kind = "bass" if obj.get("notes") else "guitar"

    if kind in ("guitar", "chords", "guitar_chords"):
        raw_chords = obj.get("chords") or []
        chords: list[dict[str, Any]] = []
        for item in raw_chords[:8]:
            if isinstance(item, str):
                looked = lookup_guitar_chord(item)
                if looked:
                    chords.append(looked)
            elif isinstance(item, dict):
                name = str(item.get("name") or item.get("chord") or "").strip()
                frets = item.get("frets")
                if isinstance(frets, list) and len(frets) == 6:
                    norm_f = [int(x) if isinstance(x, (int, float)) else -1 for x in frets]
                    c_out: dict[str, Any] = {
                        "name": name or "Chord",
                        "frets": norm_f,
                        "root": [int(r) for r in (item.get("root") or []) if isinstance(r, int) and 0 <= r <= 5],
                    }
                    if isinstance(item.get("barre"), dict):
                        b = item["barre"]
                        c_out["barre"] = {
                            "fret": int(b.get("fret", 1)),
                            "from": int(b.get("from", 0)),
                            "to": int(b.get("to", 5)),
                        }
                    chords.append(c_out)
                elif name:
                    looked = lookup_guitar_chord(name)
                    if looked:
                        chords.append(looked)
        if not chords:
            return None
        res_g: dict[str, Any] = {
            "kind": "guitar",
            "title": str(obj.get("title") or "Guitar Chords").strip(),
            "tuning": str(obj.get("tuning") or "EADGBE").strip(),
            "chords": chords,
        }
        if obj.get("bpm"):
            res_g["bpm"] = round(float(obj["bpm"]), 1)
        if obj.get("rhythm"):
            res_g["rhythm"] = str(obj["rhythm"]).lower().strip()
        res_g["previewId"] = "fb:" + hashlib.sha1(json.dumps(res_g, sort_keys=True).encode()).hexdigest()[:10]
        return res_g

    if kind in ("bass", "riff", "bassline", "guitar_riff"):
        strings_cnt = 6 if (kind == "guitar_riff" or str(obj.get("tuning", "")).upper() == "EADGBE") else 4
        raw_notes = obj.get("notes") or []
        notes: list[dict[str, Any]] = []
        for idx, item in enumerate(raw_notes[:16]):
            if isinstance(item, str):
                s_idx, fret = resolve_bass_note(item)
                notes.append({
                    "step": idx + 1,
                    "bar": f"#{idx + 1}",
                    "string": s_idx,
                    "fret": fret,
                    "note": item,
                    "root": True,
                })
            elif isinstance(item, dict):
                n_label = str(item.get("note") or "").strip()
                if "string" in item and "fret" in item:
                    s_idx = max(0, min(strings_cnt - 1, int(item["string"])))
                    fret = max(0, min(24, int(item["fret"])))
                else:
                    s_idx, fret = resolve_bass_note(n_label)
                notes.append({
                    "step": idx + 1,
                    "bar": str(item.get("bar") or f"#{idx + 1}").strip(),
                    "string": s_idx,
                    "fret": fret,
                    "note": n_label or f"F{fret}",
                    "root": bool(item.get("root", False)),
                })
        if not notes:
            return None
        res_b: dict[str, Any] = {
            "kind": "bass" if strings_cnt == 4 else "riff",
            "title": str(obj.get("title") or ("Bass Line" if strings_cnt == 4 else "Guitar Riff")).strip(),
            "tuning": str(obj.get("tuning") or ("EADG" if strings_cnt == 4 else "EADGBE")).strip(),
            "strings": strings_cnt,
            "notes": notes,
        }
        if obj.get("bpm"):
            res_b["bpm"] = round(float(obj["bpm"]), 1)
        if obj.get("rhythm"):
            res_b["rhythm"] = str(obj["rhythm"]).lower().strip()
        res_b["previewId"] = "fb:" + hashlib.sha1(json.dumps(res_b, sort_keys=True).encode()).hexdigest()[:10]
        return res_b
    return None


def detect_fretboards(text: str) -> list[dict[str, Any]]:
    """Detect arrow-separated guitar chord or bass progressions in plain text."""
    low = text.lower()
    has_guitar = any(k in low for k in ("guitar", "power chord", "strum", "chords ("))
    has_bass = any(k in low for k in ("live bass", "electric bass", "bass line", "bassline", "play bass", "bass guitar"))
    if not (has_guitar or has_bass):
        return []

    # Look for arrow-separated progressions like "D5 -> Bb5 -> F5 -> C5" or "Dm9 → Bbmaj7 → Fadd9 → C"
    prog_pat = re.compile(
        r"\b([A-G][#b]?(?:maj7|maj9|min7|min9|m7|m9|add9|sus2|sus4|6sus4|m|5|7)?(?:\(#11\))?)"
        r"(?:\s*(?:→|->|–|—)\s*"
        r"([A-G][#b]?(?:maj7|maj9|min7|min9|m7|m9|add9|sus2|sus4|6sus4|m|5|7)?(?:\(#11\))?)){1,7}"
    )
    m = prog_pat.search(text)
    if not m:
        return []

    span = m.group(0)
    tokens = [t.strip() for t in re.split(r"\s*(?:→|->|–|—)\s*", span) if t.strip()]
    if len(tokens) < 2:
        return []

    out: list[dict[str, Any]] = []
    if has_guitar:
        chords = [c for c in (lookup_guitar_chord(tok) for tok in tokens) if c]
        if len(chords) >= 2:
            norm_g = normalize_fretboard({
                "kind": "guitar",
                "title": "Guitar Chords · " + " → ".join(tokens),
                "tuning": "EADGBE",
                "chords": chords[:6],
            })
            if norm_g:
                out.append(norm_g)
    if has_bass and not has_guitar:
        notes = []
        for idx, tok in enumerate(tokens[:8]):
            note_only = re.match(r"^([A-G][#b]?)", tok)
            if not note_only:
                continue
            nl = note_only.group(1)
            s_idx, fret = resolve_bass_note(nl)
            notes.append({
                "step": idx + 1,
                "bar": f"B{idx + 1}",
                "string": s_idx,
                "fret": fret,
                "note": nl,
                "root": True,
            })
        if len(notes) >= 2:
            norm_b = normalize_fretboard({
                "kind": "bass",
                "title": "Bass Line · " + " → ".join(n["note"] for n in notes),
                "tuning": "EADG",
                "strings": 4,
                "notes": notes,
            })
            if norm_b:
                out.append(norm_b)
    return out


def parse_fretboard_tags(
    text: str,
    *,
    auto_detect: bool = False,
) -> tuple[str, list[dict[str, Any]]]:
    """Extract ``[[FRETBOARD:{...}]]`` tags and return ``(clean_text, fretboards)``.

    Set ``auto_detect=True`` to fall back to plain-text chord/bass progression
    detection when no explicit ``[[FRETBOARD:...]]`` tag is present.
    """
    if not text:
        return "", []
    fretboards: list[dict[str, Any]] = []

    def _consume(m: re.Match[str]) -> str:
        raw_json = m.group(1).strip()
        try:
            parsed = json.loads(raw_json)
            if isinstance(parsed, list):
                for item in parsed:
                    norm = normalize_fretboard(item)
                    if norm:
                        fretboards.append(norm)
            elif isinstance(parsed, dict):
                norm = normalize_fretboard(parsed)
                if norm:
                    fretboards.append(norm)
        except Exception:
            pass
        return ""

    cleaned = re.sub(r"\[\[FRETBOARD:([\s\S]*?)\]\]", _consume, text).strip()
    if not fretboards and auto_detect:
        fretboards.extend(detect_fretboards(cleaned))

    # Extract BPM hint from surrounding text if not explicitly present on the fretboard card
    m_bpm = re.search(r"\b(\d{2,3}(?:\.\d+)?)\s*bpm\b", cleaned, re.IGNORECASE)
    hint_bpm = round(float(m_bpm.group(1)), 1) if m_bpm else None
    low = cleaned.lower()
    for fb in fretboards:
        if not fb.get("bpm") and hint_bpm and 60.0 <= hint_bpm <= 220.0:
            fb["bpm"] = hint_bpm
        if not fb.get("rhythm"):
            if fb.get("kind") == "guitar":
                if any(k in low for k in ("8th", "muted", "power chord", "punk", "chug")):
                    fb["rhythm"] = "8ths"
                elif any(k in low for k in ("syncopated", "stab", "bounce", "chop")):
                    fb["rhythm"] = "sync"
                elif any(k in low for k in ("arp", "arpegg", "fingerpick", "emo")):
                    fb["rhythm"] = "arp"
                else:
                    fb["rhythm"] = "strum"
            else:
                fb["rhythm"] = "8ths" if any(k in low for k in ("8th", "driving", "punk")) else "groove"
        if not fb.get("previewId"):
            fb["previewId"] = "fb:" + hashlib.sha1(json.dumps(fb, sort_keys=True).encode()).hexdigest()[:10]
    return cleaned, fretboards
