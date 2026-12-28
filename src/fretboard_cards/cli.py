"""Command-line interface for fretboard-cards (parse & render-wav)."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

from . import (
    normalize_fretboard,
    normalize_lyrics_card,
    parse_all_cards,
    synthesize_fretboard_wav,
    synthesize_lyrics_wav,
)


def _read_text_source(text: str | None, input_path: str | None) -> str:
    if text is not None:
        return text
    if input_path is not None and input_path != "-":
        return Path(input_path).read_text(encoding="utf-8")
    return sys.stdin.read()


def _cmd_parse(args: argparse.Namespace) -> int:
    raw = _read_text_source(args.text, args.input)
    result = parse_all_cards(
        raw,
        auto_detect=args.auto_detect,
        default_bpm=args.bpm,
        default_key=args.key,
    )
    indent = None if args.compact else 2
    print(json.dumps(result, indent=indent, ensure_ascii=False))
    return 0


def _load_card_for_render(args: argparse.Namespace) -> tuple[str, dict[str, Any]]:
    if args.chords:
        chords = [c.strip() for c in args.chords.split(",") if c.strip()]
        card = normalize_fretboard({
            "kind": "guitar",
            "title": args.title or "Guitar Chords",
            "chords": chords,
            "bpm": args.bpm,
            "rhythm": args.rhythm,
        })
        if not card:
            raise ValueError(f"Could not resolve any guitar chords from: {args.chords!r}")
        return "fretboard", card

    if args.bass:
        notes = [n.strip() for n in args.bass.split(",") if n.strip()]
        card = normalize_fretboard({
            "kind": "bass",
            "title": args.title or "Bass Line",
            "notes": notes,
            "bpm": args.bpm,
            "rhythm": args.rhythm,
        })
        if not card:
            raise ValueError(f"Could not resolve any bass notes from: {args.bass!r}")
        return "fretboard", card

    raw = _read_text_source(args.json_spec or args.text, args.input).strip()
    if not raw:
        raise ValueError("No input provided. Pass --chords, --bass, --json, --text, --input, or pipe via stdin.")

    # Support tagged text ([[FRETBOARD:...]] or [[LYRICS:...]]) directly
    if "[[FRETBOARD:" in raw or "[[LYRICS:" in raw:
        parsed = parse_all_cards(raw, default_bpm=args.bpm, default_key=args.key)
        if args.kind == "lyrics" or (not parsed["fretboards"] and parsed["lyrics"]):
            if not parsed["lyrics"]:
                raise ValueError("No valid [[LYRICS:...]] card found in input.")
            return "lyrics", parsed["lyrics"][0]
        if parsed["fretboards"]:
            return "fretboard", parsed["fretboards"][0]
        raise ValueError("No valid card tags found in input.")

    obj = json.loads(raw)
    if not isinstance(obj, dict):
        raise ValueError("JSON input must be an object.")

    kind = args.kind
    if not kind:
        if "lines" in obj:
            kind = "lyrics"
        else:
            kind = "fretboard"

    if kind == "lyrics":
        card = normalize_lyrics_card(obj)
        if not card:
            raise ValueError("Invalid lyrics card specification.")
        if args.bpm:
            card["bpm"] = args.bpm
        return "lyrics", card

    card = normalize_fretboard(obj)
    if not card:
        raise ValueError("Invalid fretboard card specification.")
    return "fretboard", card


def _cmd_render_wav(args: argparse.Namespace) -> int:
    card_type, card = _load_card_for_render(args)
    if card_type == "lyrics":
        res = synthesize_lyrics_wav(
            card,
            line_index=args.line_index,
            output_path=args.output,
        )
    else:
        bpm = float(args.bpm or card.get("bpm") or 128.0)
        single = None
        if args.single_index is not None:
            items = card.get("chords") if card.get("kind") == "guitar" else card.get("notes")
            items = items or []
            if not (0 <= args.single_index < len(items)):
                raise ValueError(f"--single-index {args.single_index} out of range (0..{len(items) - 1}).")
            single = items[args.single_index]
        res = synthesize_fretboard_wav(
            card,
            bpm=bpm,
            rhythm=args.rhythm or card.get("rhythm"),
            single=single,
            output_path=args.output,
        )
    indent = None if args.compact else 2
    print(json.dumps(res, indent=indent, ensure_ascii=False))
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="fretboard-cards",
        description="Parse [[FRETBOARD:...]] / [[LYRICS:...]] cards and synthesize 48 kHz WAV previews.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_parse = sub.add_parser("parse", help="Parse [[FRETBOARD:...]] and [[LYRICS:...]] tags into JSON.")
    p_parse.add_argument("--text", help="Input text string to parse.")
    p_parse.add_argument("-i", "--input", help="Input text file path (or '-' for stdin).")
    p_parse.add_argument("--auto-detect", action="store_true", help="Also detect plain-text chord/bass progressions.")
    p_parse.add_argument("--bpm", type=float, default=None, help="Fallback BPM for lyrics cards.")
    p_parse.add_argument("--key", type=str, default=None, help="Fallback musical key for lyrics cards.")
    p_parse.add_argument("--compact", action="store_true", help="Emit compact single-line JSON.")
    p_parse.set_defaults(func=_cmd_parse)

    p_wav = sub.add_parser("render-wav", help="Synthesize a 48 kHz stereo WAV preview from a card or chord/bass list.")
    p_wav.add_argument("--chords", help="Comma-separated guitar chords (e.g. 'G,D,Em,C').")
    p_wav.add_argument("--bass", help="Comma-separated bass notes (e.g. 'D,Bb,F,C').")
    p_wav.add_argument("--json", dest="json_spec", help="Inline JSON card spec.")
    p_wav.add_argument("--text", help="Inline text containing a [[FRETBOARD:...]] or [[LYRICS:...]] tag.")
    p_wav.add_argument("-i", "--input", help="JSON spec or tagged text file path (or '-' for stdin).")
    p_wav.add_argument("--kind", choices=["fretboard", "lyrics"], default=None, help="Override card type detection.")
    p_wav.add_argument("--title", default=None, help="Optional card title for --chords/--bass.")
    p_wav.add_argument("--bpm", type=float, default=None, help="Tempo in BPM (60..220).")
    p_wav.add_argument("--key", type=str, default=None, help="Fallback key for tagged lyrics.")
    p_wav.add_argument("--rhythm", default=None, help="Guitar groove (8ths|strum|sync|arp) or bass groove (groove|8ths|step).")
    p_wav.add_argument("--line-index", type=int, default=None, help="Audition a single 0-based lyric line with count-in.")
    p_wav.add_argument("--single-index", type=int, default=None, help="Audition a single 0-based chord or bass note.")
    p_wav.add_argument("-o", "--output", default=None, help="Output WAV path (defaults to temp cache path).")
    p_wav.add_argument("--compact", action="store_true", help="Emit compact single-line JSON.")
    p_wav.set_defaults(func=_cmd_render_wav)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return int(args.func(args))
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
