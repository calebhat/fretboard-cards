"""fretboard-cards: Guitar/bass fretboard & vocal-lyrics card parsers and pure-NumPy WAV synthesizers."""

from __future__ import annotations

from typing import Any

from .fretboard import (
    CHORD_LIBRARY,
    NOTE_TO_SEMI,
    detect_fretboards,
    lookup_guitar_chord,
    normalize_fretboard,
    parse_fretboard_tags,
    resolve_bass_note,
)
from .fretboard_synth import (
    BASS_OPEN_HZ,
    GUITAR_OPEN_HZ,
    SR as FRETBOARD_SR,
    detect_default_rhythm,
    render_bass_preview,
    render_guitar_preview,
    render_single_bass_note_preview,
    render_single_chord_preview,
    synthesize_fretboard_wav,
)
from .lyrics import (
    CONTOUR_TEMPLATES,
    export_lyrics_cue_sheet,
    midi_to_note_name,
    normalize_layer,
    normalize_lyrics_card,
    normalize_lyrics_line,
    parse_lyrics_tags,
    parse_note_to_midi,
)
from .lyrics_synth import (
    SR as LYRICS_SR,
    render_lyrics_preview,
    synthesize_lyrics_wav,
)

__version__ = "0.1.0"


def parse_all_cards(
    text: str,
    *,
    auto_detect: bool = False,
    default_bpm: float | None = None,
    default_key: str | None = None,
) -> dict[str, Any]:
    """Parse both [[FRETBOARD:...]] and [[LYRICS:...]] tags from LLM or plain text."""
    after_fb, fretboards = parse_fretboard_tags(text, auto_detect=auto_detect)
    clean_text, lyrics = parse_lyrics_tags(
        after_fb,
        default_bpm=default_bpm,
        default_key=default_key,
    )
    return {
        "clean_text": clean_text,
        "fretboards": fretboards,
        "lyrics": lyrics,
    }


__all__ = [
    "__version__",
    "BASS_OPEN_HZ",
    "CHORD_LIBRARY",
    "CONTOUR_TEMPLATES",
    "FRETBOARD_SR",
    "GUITAR_OPEN_HZ",
    "LYRICS_SR",
    "NOTE_TO_SEMI",
    "detect_default_rhythm",
    "detect_fretboards",
    "export_lyrics_cue_sheet",
    "lookup_guitar_chord",
    "midi_to_note_name",
    "normalize_fretboard",
    "normalize_layer",
    "normalize_lyrics_card",
    "normalize_lyrics_line",
    "parse_all_cards",
    "parse_fretboard_tags",
    "parse_lyrics_tags",
    "parse_note_to_midi",
    "render_bass_preview",
    "render_guitar_preview",
    "render_lyrics_preview",
    "render_single_bass_note_preview",
    "render_single_chord_preview",
    "resolve_bass_note",
    "synthesize_fretboard_wav",
    "synthesize_lyrics_wav",
]
