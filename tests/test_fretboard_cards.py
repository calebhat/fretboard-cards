"""Unit tests for fretboard-cards parsers, synthesizers, and CLI."""

from __future__ import annotations

import json
import wave
from pathlib import Path

import numpy as np
import pytest

from fretboard_cards import (
    FRETBOARD_SR,
    LYRICS_SR,
    detect_default_rhythm,
    detect_fretboards,
    export_lyrics_cue_sheet,
    lookup_guitar_chord,
    midi_to_note_name,
    normalize_fretboard,
    normalize_layer,
    normalize_lyrics_card,
    parse_all_cards,
    parse_fretboard_tags,
    parse_lyrics_tags,
    parse_note_to_midi,
    render_bass_preview,
    render_guitar_preview,
    render_lyrics_preview,
    resolve_bass_note,
    synthesize_fretboard_wav,
    synthesize_lyrics_wav,
)
from fretboard_cards.cli import main as cli_main


def _read_wav_pcm(path: Path) -> tuple[int, int, int, np.ndarray]:
    with wave.open(str(path), "rb") as wf:
        channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        framerate = wf.getframerate()
        raw = wf.readframes(wf.getnframes())
    pcm = np.frombuffer(raw, dtype=np.int16)
    return channels, sampwidth, framerate, pcm


def test_chord_voicing_lookup_library_and_movable():
    g = lookup_guitar_chord("G")
    assert g is not None
    assert g["name"] == "G"
    assert g["frets"] == [3, 2, 0, 0, 3, 3]
    assert g["root"] == [0]

    # Parenthetical extension preserved on label while resolving base voicing
    f_ext = lookup_guitar_chord("Fmaj7(#11)")
    assert f_ext is not None
    assert f_ext["name"] == "Fmaj7(#11)"
    assert len(f_ext["frets"]) == 6

    # Movable chords not hardcoded in CHORD_LIBRARY
    for sym in ("C#m", "C#m7", "F#m9", "Dbmaj7", "Eb7", "G#5"):
        voicing = lookup_guitar_chord(sym)
        assert voicing is not None, f"Expected voicing for {sym}"
        assert voicing["name"] == sym
        assert len(voicing["frets"]) == 6
        assert any(f >= 0 for f in voicing["frets"])

    assert lookup_guitar_chord("") is None
    assert lookup_guitar_chord("H#dim") is None


def test_bass_note_resolution_and_normalization():
    s_e, f_e = resolve_bass_note("E")
    assert (s_e, f_e) == (0, 0)
    s_d, f_d = resolve_bass_note("D")
    assert (s_d, f_d) == (1, 5)

    card = normalize_fretboard({
        "kind": "bass",
        "title": "Chorus Bass",
        "notes": ["D", {"bar": "B2", "string": 0, "fret": 6, "note": "Bb", "root": True}],
        "bpm": 124,
    })
    assert card is not None
    assert card["kind"] == "bass"
    assert card["strings"] == 4
    assert len(card["notes"]) == 2
    assert card["notes"][0]["string"] == 1 and card["notes"][0]["fret"] == 5
    assert card["notes"][1]["string"] == 0 and card["notes"][1]["fret"] == 6
    assert card["previewId"].startswith("fb:")


def test_parse_fretboard_tags_and_plain_text_detection():
    reply = (
        "Track driving 8th-note power chords at 142 BPM on the chorus.\n"
        '[[FRETBOARD:{"kind":"guitar","title":"Chorus Wall","tuning":"EADGBE","chords":["D5","Bb5","F5","C5"]}]]'
    )
    cleaned, fbs = parse_fretboard_tags(reply)
    assert "[[FRETBOARD:" not in cleaned
    assert len(fbs) == 1
    fb = fbs[0]
    assert fb["kind"] == "guitar"
    assert fb["bpm"] == 142.0
    assert fb["rhythm"] == "8ths"
    assert [c["name"] for c in fb["chords"]] == ["D5", "Bb5", "F5", "C5"]

    plain = "Try strumming guitar chords D5 -> Bb5 -> F5 -> C5 at 136 BPM."
    _, fbs_strict = parse_fretboard_tags(plain, auto_detect=False)
    assert fbs_strict == []

    _, fbs_auto = parse_fretboard_tags(plain, auto_detect=True)
    assert len(fbs_auto) == 1
    assert fbs_auto[0]["kind"] == "guitar"
    assert fbs_auto[0]["bpm"] == 136.0
    assert len(fbs_auto[0]["chords"]) == 4

    bass_plain = "Play a live bass line: Dm -> Bb -> F -> C"
    detected = detect_fretboards(bass_plain)
    assert len(detected) == 1
    assert detected[0]["kind"] == "bass"
    assert [n["note"] for n in detected[0]["notes"]] == ["D", "Bb", "F", "C"]


def test_parse_lyrics_tags_and_cue_sheet(tmp_path: Path):
    assert parse_note_to_midi("A4") == 69
    assert parse_note_to_midi("Bb3") == 58
    assert midi_to_note_name(62, use_flats=True) == "D4"
    assert normalize_layer("wide double L/R") == "Double L/R"
    assert normalize_layer("harmony 3rd") == "Harmony"

    reply = (
        "Here is your vocal arrangement.\n"
        '[[LYRICS:{"title":"Midnight Hook","key":"Dm","bpm":126,"lines":['
        '{"section":"Verse 1","bar":1,"bars":2,"lyric":"Holding onto neon light","layer":"Lead","delivery":"breathy","notes":["D4","F4","G4","A4"],"beats":[0,1.5,3,4.5]},'
        '{"section":"Chorus","bar":5,"bars":2,"lyric":"Watch the skyline turn to gold","layer":"Double L/R"}'
        "]}]]"
    )
    cleaned, cards = parse_lyrics_tags(reply)
    assert "[[LYRICS:" not in cleaned
    assert len(cards) == 1
    card = cards[0]
    assert card["cardId"].startswith("lyr:")
    assert card["bpm"] == 126.0
    assert len(card["lines"]) == 2
    assert card["lines"][0]["midi"] == [62, 65, 67, 69]
    assert card["lines"][0]["beats"] == [0.0, 1.5, 3.0, 4.5]
    # Second line omitted explicit notes -> auto-generated diatonic contour
    assert len(card["lines"][1]["midi"]) >= 2
    assert len(card["lines"][1]["beats"]) == len(card["lines"][1]["midi"])
    assert card["lines"][1]["layer"] == "Double L/R"

    cue_file = tmp_path / "cue.json"
    cue_lines = export_lyrics_cue_sheet(card, output_path=cue_file)
    assert len(cue_lines) == 2
    assert cue_lines[1]["startBeats"] == 16.0
    assert cue_file.exists()
    persisted = json.loads(cue_file.read_text(encoding="utf-8"))
    assert persisted["title"] == "Midnight Hook"
    assert len(persisted["lines"]) == 2


def test_parse_all_cards_combined():
    text = (
        "Verse groove at 118 BPM.\n"
        '[[FRETBOARD:{"kind":"guitar","title":"Verse","chords":["G","D","Em","C"]}]]\n'
        '[[LYRICS:{"title":"Verse Vox","key":"G","lines":[{"section":"Verse","bar":1,"bars":2,"lyric":"Stay a little longer"}]}]]'
    )
    parsed = parse_all_cards(text, default_bpm=118.0)
    assert parsed["clean_text"] == "Verse groove at 118 BPM."
    assert len(parsed["fretboards"]) == 1
    assert len(parsed["lyrics"]) == 1
    assert parsed["lyrics"][0]["bpm"] == 118.0


@pytest.mark.parametrize("rhythm", ["8ths", "strum", "sync", "arp"])
def test_karplus_strong_guitar_wav_synthesis(tmp_path: Path, rhythm: str):
    card = normalize_fretboard({
        "kind": "guitar",
        "title": f"Test Guitar {rhythm}",
        "chords": ["G", "D", "Em", "C"],
        "bpm": 124,
    })
    assert card is not None
    assert detect_default_rhythm(card) == rhythm

    buf = render_guitar_preview(card, bpm=124.0, rhythm=rhythm)
    assert buf.dtype == np.float32
    assert np.all(np.isfinite(buf))
    assert float(np.sqrt(np.mean(buf ** 2))) > 1e-3

    out_wav = tmp_path / f"guitar-{rhythm}.wav"
    res = synthesize_fretboard_wav(card, bpm=124.0, rhythm=rhythm, output_path=out_wav)
    assert res["ok"] is True
    assert out_wav.exists() and out_wav.stat().st_size > 10000

    ch, sw, sr, pcm = _read_wav_pcm(out_wav)
    assert (ch, sw, sr) == (2, 2, FRETBOARD_SR)
    assert pcm.size > FRETBOARD_SR
    peak = int(np.max(np.abs(pcm)))
    assert 5000 < peak <= 32700  # audible and normalized with headroom (no hard clip)


def test_single_chord_and_bass_wav_synthesis(tmp_path: Path):
    guitar_card = normalize_fretboard({"kind": "guitar", "chords": ["D5", "Bb5"]})
    assert guitar_card is not None
    single_wav = tmp_path / "single-chord.wav"
    res_single = synthesize_fretboard_wav(
        guitar_card,
        single=guitar_card["chords"][0],
        output_path=single_wav,
    )
    assert res_single["ok"] is True and res_single["single"] is True
    ch, sw, sr, pcm = _read_wav_pcm(single_wav)
    assert (ch, sw, sr) == (2, 2, FRETBOARD_SR)
    assert 5000 < int(np.max(np.abs(pcm))) <= 32700

    bass_card = normalize_fretboard({
        "kind": "bass",
        "title": "Driving Bass",
        "notes": [
            {"bar": "B1", "string": 1, "fret": 5, "note": "D", "root": True},
            {"bar": "B1", "string": 2, "fret": 7, "note": "A", "root": False},
            {"bar": "B2", "string": 0, "fret": 6, "note": "Bb", "root": True},
        ],
        "bpm": 128,
    })
    assert bass_card is not None
    for groove in ("groove", "8ths", "step"):
        buf = render_bass_preview(bass_card, bpm=128.0, rhythm=groove)
        assert np.all(np.isfinite(buf))
        assert float(np.sqrt(np.mean(buf ** 2))) > 1e-3

        out_wav = tmp_path / f"bass-{groove}.wav"
        res = synthesize_fretboard_wav(bass_card, bpm=128.0, rhythm=groove, output_path=out_wav)
        assert res["ok"] is True
        ch, sw, sr, pcm = _read_wav_pcm(out_wav)
        assert (ch, sw, sr) == (2, 2, FRETBOARD_SR)
        assert 5000 < int(np.max(np.abs(pcm))) <= 32700

    bass_single = tmp_path / "bass-single.wav"
    res_b1 = synthesize_fretboard_wav(bass_card, single=bass_card["notes"][0], output_path=bass_single)
    assert res_b1["ok"] is True and res_b1["single"] is True
    _, _, _, pcm_b1 = _read_wav_pcm(bass_single)
    assert 5000 < int(np.max(np.abs(pcm_b1))) <= 32700


def test_vocal_formant_lyrics_wav_synthesis(tmp_path: Path):
    card = normalize_lyrics_card({
        "title": "Vocal Guide Test",
        "key": "Dm",
        "bpm": 124,
        "lines": [
            {
                "section": "Verse 1",
                "bar": 1,
                "bars": 2,
                "lyric": "Shadows fading on the wall",
                "layer": "Lead",
                "delivery": "breathy",
                "notes": ["D4", "F4", "G4", "A4"],
                "beats": [0, 1.5, 3, 5],
            },
            {
                "section": "Chorus",
                "bar": 3,
                "bars": 2,
                "lyric": "Light it up and let it fall",
                "layer": "Double L/R",
                "notes": ["A4", "G4", "F4", "D4"],
                "beats": [0, 1.5, 3, 5],
            },
        ],
    })
    assert card is not None

    left, right = render_lyrics_preview(card)
    assert left.shape == right.shape
    assert np.all(np.isfinite(left)) and np.all(np.isfinite(right))
    assert float(np.sqrt(np.mean(left ** 2))) > 1e-3
    # Stereo reflection + Double L/R creates measurable stereo difference
    assert float(np.max(np.abs(left - right))) > 1e-3

    full_wav = tmp_path / "lyrics-all.wav"
    res_all = synthesize_lyrics_wav(card, output_path=full_wav)
    assert res_all["ok"] is True and res_all["single"] is False
    ch, sw, sr, pcm = _read_wav_pcm(full_wav)
    assert (ch, sw, sr) == (2, 2, LYRICS_SR)
    assert 5000 < int(np.max(np.abs(pcm))) <= 32700

    line_wav = tmp_path / "lyrics-line0.wav"
    res_line = synthesize_lyrics_wav(card, line_index=0, output_path=line_wav)
    assert res_line["ok"] is True and res_line["single"] is True
    ch_l, sw_l, sr_l, pcm_l = _read_wav_pcm(line_wav)
    assert (ch_l, sw_l, sr_l) == (2, 2, LYRICS_SR)
    assert 5000 < int(np.max(np.abs(pcm_l))) <= 32700


def test_cli_parse_and_render_wav(tmp_path: Path, capsys: pytest.CaptureFixture[str]):
    sample = (
        "Chorus at 120 BPM "
        '[[FRETBOARD:{"kind":"guitar","title":"Chorus","chords":["G","D","Em","C"]}]]'
    )
    rc = cli_main(["parse", "--text", sample, "--compact"])
    assert rc == 0
    parsed = json.loads(capsys.readouterr().out)
    assert len(parsed["fretboards"]) == 1
    assert parsed["fretboards"][0]["bpm"] == 120.0

    wav_out = tmp_path / "cli-guitar.wav"
    rc = cli_main([
        "render-wav",
        "--chords", "G,D,Em,C",
        "--bpm", "120",
        "--rhythm", "strum",
        "-o", str(wav_out),
    ])
    assert rc == 0
    meta = json.loads(capsys.readouterr().out)
    assert meta["ok"] is True
    assert Path(meta["path"]).exists()

    lyr_wav = tmp_path / "cli-lyrics.wav"
    lyr_tag = '[[LYRICS:{"title":"Hook","key":"G","bpm":112,"lines":[{"section":"Chorus","bar":1,"bars":2,"lyric":"Carry me home"}]}]]'
    rc = cli_main(["render-wav", "--text", lyr_tag, "-o", str(lyr_wav)])
    assert rc == 0
    lyr_meta = json.loads(capsys.readouterr().out)
    assert lyr_meta["ok"] is True
    assert Path(lyr_meta["path"]).exists()


def test_qml_cards_have_dropdown_selects_and_balanced_delimiters():
    qml_dir = Path(__file__).resolve().parent.parent / "qml"
    fb_src = (qml_dir / "FretboardCard.qml").read_text(encoding="utf-8")
    lyr_src = (qml_dir / "LyricsCard.qml").read_text(encoding="utf-8")

    # Apple-style dropdown selects replace click-to-cycle controls
    assert "property bool rhythmMenuOpen:" in fb_src
    assert "id: rhythmMenu" in fb_src
    assert "selectRhythm(" in fb_src
    assert "click to cycle" not in fb_src.lower()

    assert "id: rowSelectMenu" in lyr_src
    assert "toggleRowMenu(" in lyr_src
    assert "barSpanOptions" in lyr_src
    assert "cycle line length" not in lyr_src.lower()
    assert "cycle vocal layer" not in lyr_src.lower()

    # Smooth animations & zero private paths
    for name, src in (("FretboardCard.qml", fb_src), ("LyricsCard.qml", lyr_src)):
        assert "Easing.OutCubic" in src, f"Missing OutCubic animation in {name}"
        assert "/home/" not in src, f"Hardcoded /home/ path in {name}"
        assert src.count("{") == src.count("}"), f"Unbalanced braces in {name}"


def test_pickup_beats_short_bar_clamp_layers_and_synth_articulation() -> None:
    card = normalize_lyrics_card({
        "title": "Pickup & Layers",
        "key": "Dm",
        "bpm": 124,
        "bpmLocked": True,
        "layers": [
            {
                "role": "lead",
                "name": "Lead",
                "phrases": [
                    {
                        "section": "Chorus",
                        "bar": 5,
                        "bars": 0.5,
                        "lyric": "Rising now",
                        "notes": ["D4", "F4", "D4"],
                        "beats": [-0.5, 0.0, 3.5],
                    }
                ],
            },
            {
                "role": "harmony",
                "name": "Harmony",
                "phrases": [
                    {
                        "section": "Chorus",
                        "bar": 5,
                        "bars": 2,
                        "lyric": "Rising now",
                        "layer": "Harmony",
                        "notes": ["A3", "C4"],
                        "beats": [0.0, 2.0],
                    }
                ],
            },
        ],
    })
    assert card is not None
    assert card["bpmLocked"] is True
    assert len(card["layers"]) == 2
    assert len(card["lines"]) == 2
    assert card["lines"][0]["layer"] == "Lead"
    assert card["lines"][1]["layer"] == "Harmony"
    # bar > 1 preserves negative pickup beat and clamps against >=4-beat bar window
    assert card["lines"][0]["beats"][0] == -0.5
    assert card["lines"][0]["beats"][2] == 3.5

    # Bar 1 clamps negative pickup back to 0.0
    b1_card = normalize_lyrics_card({
        "title": "Bar 1 Clamp",
        "key": "Dm",
        "bpm": 124,
        "lines": [{"bar": 1, "bars": 1, "lyric": "Hello there", "notes": ["D4", "F4"], "beats": [-0.5, 0.5]}],
    })
    assert b1_card is not None and b1_card["lines"][0]["beats"][0] == 0.0

    # Long gap (> 2 bars) compresses to a clean downbeat-aligned 4-beat bar
    gap_card = normalize_lyrics_card({
        "title": "Gap Test",
        "key": "Dm",
        "bpm": 120,
        "lines": [
            {"bar": 1, "bars": 1, "lyric": "One two", "notes": ["D4", "F4"], "beats": [0.0, 1.0]},
            {"bar": 9, "bars": 1, "lyric": "Three four", "notes": ["G4", "D4"], "beats": [0.0, 1.0]},
        ],
    })
    assert gap_card is not None
    left, right = render_lyrics_preview(gap_card)
    assert left.shape == right.shape and np.all(np.isfinite(left))
    # 4 beats (line 1) + 4 beats (compressed 1-bar gap) + 4 beats (line 2) + 0.55s tail @ 120 BPM
    expected_samples = int((12.0 * 0.5 + 0.55) * LYRICS_SR)
    assert abs(len(left) - expected_samples) < 256
