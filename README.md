# fretboard-cards

Interactive **guitar/bass fretboard** and **vocal-lyrics timeline** card parsers, pure-NumPy physical-modeling WAV preview synthesizers (`<150ms`), a zero-dependency CLI, and drop-in **QtQuick / QML** UI components.

Built for LLM music assistants, DAW sidecars, desktop HUDs, and audio prototyping tools that want rich playable musical cards from lightweight inline JSON tags.

## Features

- **Guitar Chord & Bass Fretboard Library (`fretboard_cards.fretboard`)**
  - Open chords, barre shapes, rock/punk power chords, plus automatic movable E/A-shape voicing generation for any chord symbol (`F#m9`, `Dbmaj7`, `Eb7`, `Fmaj7(#11)`, etc.).
  - Ergonomic 4-string bass (`EADG`) and 6-string guitar riff (`EADGBE`) note mapping.
  - Parses inline `[[FRETBOARD:{...}]]` tags and optionally auto-detects plain-text chord/bass progressions (`D5 -> Bb5 -> F5 -> C5`).
- **Pure-NumPy Karplus-Strong Guitar & Electric Bass Synth (`fretboard_cards.fretboard_synth`)**
  - Renders 48 kHz stereo WAV previews in `<150ms` with only `numpy` and the Python standard library.
  - Guitar grooves: `8ths`, `strum`, `sync`, `arp`, plus single-chord down-strum audition.
  - Bass grooves: `groove`, `8ths`, `step`, plus single-note pluck audition.
  - Subtle studio metronome click for instant tempo/pocket feel.
- **Vocal & Lyrics Arrangement Timeline (`fretboard_cards.lyrics` & `fretboard_cards.lyrics_synth`)**
  - Parses inline `[[LYRICS:{...}]]` tags into bar-mapped sections, vocal layers (`Lead`, `Double L/R`, `Harmony`, `Whisper`, `Falsetto`, `Chop`), and beat-aligned pitch contours (auto-generates singable diatonic contours when `notes` are omitted).
  - Warm vocal-formant synthesizer with subtle vibrato, tucked harmony chord bed, stereo doubling for `Double L/R` / `Harmony` layers, and single-line audition with a 2-beat count-in.
- **Reusable QtQuick 6 / QML Cards (`qml/FretboardCard.qml`, `qml/LyricsCard.qml`)**
  - Zero external theme or shell dependencies — configure colors/fonts via standard QML properties and hook playback/saving via clean signals.

## Installation

```bash
pip install -e .
```

With test dependencies:

```bash
pip install -e ".[dev]"
pytest
```

## Inline Tag Schemas (for LLM UIs)

Embed these tags in assistant replies; `parse_all_cards()` strips them from the displayed text and returns normalized card JSON objects.

### `[[FRETBOARD:...]]` — Guitar Chords

```text
[[FRETBOARD:{"kind":"guitar","title":"Chorus Chords","tuning":"EADGBE","bpm":124,"rhythm":"strum","chords":["G","D","Em","C"]}]]
```

Custom voicings are also supported inside `chords`:

```json
{
  "name": "Cadd9",
  "frets": [-1, 3, 2, 0, 3, 0],
  "root": [1],
  "barre": {"fret": 1, "from": 0, "to": 5}
}
```

### `[[FRETBOARD:...]]` — Bass Line / Guitar Riff

```text
[[FRETBOARD:{"kind":"bass","title":"Verse Bass (Dm)","tuning":"EADG","bpm":128,"rhythm":"groove","notes":[{"bar":"B1","string":1,"fret":5,"note":"D","root":true},{"bar":"B1","string":2,"fret":7,"note":"A","root":false},{"bar":"B2","string":0,"fret":6,"note":"Bb","root":true}]}]]
```

String index convention:
- Guitar (`EADGBE`): `0=E, 1=A, 2=D, 3=G, 4=B, 5=e`
- Bass (`EADG`): `0=E, 1=A, 2=D, 3=G`
- Fret values: `-1` muted (`×`), `0` open (`○`), `1..24` fretted

### `[[LYRICS:...]]` — Vocal & Lyrics Arrangement

```text
[[LYRICS:{"title":"Verse Vocals","key":"G","bpm":112,"lines":[{"section":"Verse 1","bar":1,"bars":2,"lyric":"Holding onto neon light","layer":"Lead","delivery":"warm, intimate","notes":["G4","A4","B4","D5"],"beats":[0,1.5,3,4.5]}]}]]
```

If `notes` or `beats` are omitted on a line, a key-matched singable contour and 16th-quantized beat grid are generated automatically.

## Python API

```python
from fretboard_cards import (
    parse_all_cards,
    synthesize_fretboard_wav,
    synthesize_lyrics_wav,
)

reply = (
    "Track the chorus at 124 BPM.\n"
    '[[FRETBOARD:{"kind":"guitar","title":"Chorus","chords":["G","D","Em","C"]}]]\n'
    '[[LYRICS:{"title":"Chorus Vox","key":"G","bpm":124,"lines":[{"section":"Chorus","bar":1,"bars":2,"lyric":"Light up the skyline tonight","layer":"Double L/R"}]}]]'
)

parsed = parse_all_cards(reply)
print(parsed["clean_text"])

guitar_wav = synthesize_fretboard_wav(parsed["fretboards"][0], bpm=124, rhythm="strum", output_path="chorus-guitar.wav")
lyrics_wav = synthesize_lyrics_wav(parsed["lyrics"][0], output_path="chorus-vox.wav")
print(guitar_wav, lyrics_wav)
```

## CLI Usage

Parse tagged text (from `--text`, `--input`, or stdin):

```bash
fretboard-cards parse --text 'Chorus 124 BPM [[FRETBOARD:{"kind":"guitar","chords":["G","D","Em","C"]}]]'
```

Enable plain-text progression auto-detection:

```bash
fretboard-cards parse --auto-detect --text "Strum guitar chords D5 -> Bb5 -> F5 -> C5 at 136 BPM"
```

Synthesize WAV previews directly from chords, bass notes, JSON files, or tagged text:

```bash
fretboard-cards render-wav --chords "G,D,Em,C" --bpm 124 --rhythm strum -o chorus.wav
fretboard-cards render-wav --bass "D,Bb,F,C" --bpm 128 --rhythm groove -o bass.wav
fretboard-cards render-wav --text '[[LYRICS:{"title":"Hook","key":"Dm","bpm":126,"lines":[{"section":"Chorus","bar":1,"bars":2,"lyric":"Carry me home"}]}]]' -o hook.wav
```

## QtQuick / QML Integration

Copy or import `qml/FretboardCard.qml` and `qml/LyricsCard.qml` in any QtQuick 6, PySide6, or Quickshell application:

```qml
import QtQuick
import QtQuick.Layouts

ColumnLayout {
  spacing: 10

  FretboardCard {
    cardData: myParsedFretboardCard
    surfaceColor: "#090D16"
    textColor: "#F8FAFC"
    accentColor: "#F59E0B"
    isPlaying: audioController.playingId === cardData.previewId

    onPlayRequested: (card, groove) => audioController.playFretboard(card, groove)
    onStopRequested: () => audioController.stop()
    onSingleItemClicked: (card, item) => audioController.playSingle(card, item)
  }

  LyricsCard {
    cardData: myParsedLyricsCard
    surfaceColor: "#090D16"
    textColor: "#F8FAFC"
    accentColor: "#F43F5E"
    isPlayingAll: audioController.playingId === cardData.cardId
    playingLineIndex: audioController.playingLineIndex

    onPlayAllRequested: (card) => audioController.playLyrics(card, -1)
    onPlayLineRequested: (card, lineIndex) => audioController.playLyrics(card, lineIndex)
    onStopRequested: () => audioController.stop()
    onBarCueRequested: (bar, bars) => dawBridge.cueLoop(bar, bars)
    onSaved: (updatedCard, syncRequested) => store.saveLyrics(updatedCard, syncRequested)
  }
}
```

## License

MIT — see [LICENSE](LICENSE).

---

## Part of the NOVA Open-Source Suite

This repository is part of the modular [**NOVA Open-Source Suite**](https://github.com/calebhat/nova-suite) — [browse all `nova-suite` repositories on GitHub](https://github.com/calebhat?tab=repositories&q=topic:nova-suite).
