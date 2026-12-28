import QtQuick
import QtQuick.Layouts

Rectangle {
  id: lyrCard

  // Core data payload produced by fretboard_cards.normalize_lyrics_card / parse_lyrics_tags
  required property var cardData

  // Theme & typography customization properties (zero external shell/theme dependencies)
  property color surfaceColor: "#090D16"
  property color textColor: "#F8FAFC"
  property color accentColor: "#F43F5E"
  property color editAccentColor: "#38D39F"
  property string fontFamily: "sans-serif"
  property int captionFontSize: 11
  property int bodyFontSize: 12

  // External playback, fold, and sync button state
  property bool isPlayingAll: false
  property int playingLineIndex: -1
  property bool startExpanded: true
  property bool expanded: startExpanded
  property bool showSyncButton: true
  property string syncButtonLabel: "Save & Sync"
  onStartExpandedChanged: if (!editMode) expanded = startExpanded

  // Signals for host applications (QtQuick, Quickshell, PySide6, etc.)
  signal playAllRequested(var card)
  signal playLineRequested(var card, int lineIndex)
  signal stopRequested()
  signal barCueRequested(int bar, real bars)
  signal saved(var updatedCard, bool syncRequested)
  signal tooltipRequested(var item, string message)
  signal tooltipDismissed(var item)

  readonly property string cardId: String((cardData && cardData.cardId) ? cardData.cardId : ("lyr:" + String((cardData && cardData.title) || "")))
  readonly property var lineList: (cardData && cardData.lines && cardData.lines.length > 0) ? cardData.lines : []

  property bool editMode: false
  property string draftTitle: ""
  property string draftKey: "Dm"
  property int draftBpm: 128
  property var draftLines: []
  property var _draftStore: []
  property int draftVersion: 0

  readonly property var layerOptions: ["Lead", "Double L/R", "Harmony", "Whisper", "Falsetto", "Chop"]

  function layerColor(layerName) {
    var s = String(layerName || "Lead").toLowerCase()
    if (s.indexOf("double") >= 0 || s.indexOf("l/r") >= 0) return "#38BDF8"
    if (s.indexOf("harm") >= 0) return "#A78BFA"
    if (s.indexOf("whisper") >= 0) return "#2DD4BF"
    if (s.indexOf("falsetto") >= 0) return "#FB7185"
    if (s.indexOf("chop") >= 0) return "#F59E0B"
    return String(accentColor)
  }

  function barRangeLabel(barVal, barsVal) {
    var b = Math.max(1, Math.round(Number(barVal) || 1))
    var sp = Math.max(1, Math.round(Number(barsVal) || 2))
    if (sp <= 1) return "B" + b
    return "B" + b + "\u2013" + (b + sp - 1)
  }

  function enterEditMode() {
    draftTitle = String((cardData && cardData.title) || "Vocal & Lyrics Arrangement")
    draftKey = String((cardData && cardData.key) || "Dm")
    draftBpm = Math.round(Number((cardData && cardData.bpm) || 128))
    var src = lineList
    var copy = []
    for (var i = 0; i < src.length; i++) {
      var ln = src[i]
      var notesStr = (ln.notes && ln.notes.length > 0) ? ln.notes.join(" ") : ""
      copy.push({
        id: String(ln.id || ("l" + (i + 1))),
        section: String(ln.section || "Verse 1"),
        bar: Math.max(1, Math.round(Number(ln.bar) || 1)),
        bars: Math.max(1, Number(ln.bars) || 2),
        lyric: String(ln.lyric || ""),
        layer: String(ln.layer || "Lead"),
        delivery: String(ln.delivery || ""),
        notesText: notesStr
      })
    }
    _draftStore = copy
    draftLines = copy.slice()
    draftVersion += 1
    expanded = true
    editMode = true
  }

  function buildDraftCard() {
    var outLines = []
    for (var i = 0; i < _draftStore.length; i++) {
      var d = _draftStore[i]
      var lyr = String(d.lyric || "").trim()
      if (!lyr) continue
      outLines.push({
        id: d.id || ("l" + (i + 1)),
        section: String(d.section || "Verse 1").trim(),
        bar: Math.max(1, Math.round(Number(d.bar) || 1)),
        bars: Math.max(0.5, Number(d.bars) || 2),
        lyric: lyr,
        layer: String(d.layer || "Lead"),
        delivery: String(d.delivery || "").trim(),
        notes: String(d.notesText || "").trim()
      })
    }
    return {
      cardId: cardId,
      title: String(draftTitle || "Vocal & Lyrics Arrangement").trim(),
      key: String(draftKey || "Dm").trim(),
      bpm: Math.max(60, Math.min(220, Number(draftBpm) || 128)),
      lines: outLines
    }
  }

  function setDraftText(idx, field, val) {
    if (idx < 0 || idx >= _draftStore.length) return
    _draftStore[idx][field] = val
  }

  function updateDraftField(idx, field, val) {
    if (idx < 0 || idx >= _draftStore.length) return
    var next = _draftStore.slice()
    var item = Object.assign({}, next[idx])
    item[field] = val
    next[idx] = item
    _draftStore = next
    draftLines = next.slice()
  }

  function addDraftLine() {
    var next = _draftStore.slice()
    var nextBar = 1
    var lastSec = "Verse 1"
    var lastLayer = "Lead"
    if (next.length > 0) {
      var prev = next[next.length - 1]
      nextBar = Math.max(1, Math.round(Number(prev.bar) || 1) + Math.max(1, Math.round(Number(prev.bars) || 2)))
      lastSec = String(prev.section || "Verse 1")
      lastLayer = String(prev.layer || "Lead")
    }
    next.push({
      id: "l" + (next.length + 1) + "_" + Date.now(),
      section: lastSec,
      bar: nextBar,
      bars: 2,
      lyric: "New lyric line here",
      layer: lastLayer,
      delivery: "",
      notesText: ""
    })
    _draftStore = next
    draftLines = next.slice()
    draftVersion += 1
  }

  function removeDraftLine(idx) {
    if (idx < 0 || idx >= _draftStore.length || _draftStore.length <= 1) return
    var next = _draftStore.slice()
    next.splice(idx, 1)
    _draftStore = next
    draftLines = next.slice()
    draftVersion += 1
  }

  function saveDraft(syncRequested) {
    var payload = buildDraftCard()
    if (!payload.lines || payload.lines.length === 0) return
    saved(payload, Boolean(syncRequested))
    editMode = false
  }

  Layout.fillWidth: true
  Layout.topMargin: 5
  Layout.preferredHeight: lyrCol.implicitHeight + 16
  implicitHeight: lyrCol.implicitHeight + 16
  radius: 8
  color: Qt.rgba(surfaceColor.r, surfaceColor.g, surfaceColor.b, 0.74)
  border.width: 1
  border.color: editMode
    ? Qt.rgba(editAccentColor.r, editAccentColor.g, editAccentColor.b, 0.58)
    : Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.44)

  ColumnLayout {
    id: lyrCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 7
    spacing: 6

    // =========================================================================
    // HEADER ROW: Accent Dot + Title + Key/BPM + Play/Stop + Edit/Save + Fold
    // =========================================================================
    RowLayout {
      Layout.fillWidth: true
      spacing: 5

      Rectangle {
        width: 7
        height: 7
        radius: 4
        color: lyrCard.editMode ? lyrCard.editAccentColor : lyrCard.accentColor
      }

      Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: String((lyrCard.cardData && lyrCard.cardData.title) ? lyrCard.cardData.title : "Vocal & Lyrics Arrangement")
        color: lyrCard.editMode ? lyrCard.editAccentColor : lyrCard.accentColor
        font.family: lyrCard.fontFamily
        font.pixelSize: lyrCard.captionFontSize
        font.bold: true
      }

      // Key & BPM pill
      Rectangle {
        visible: !lyrCard.editMode
        implicitWidth: metaTxt.implicitWidth + 10
        height: 20
        radius: 5
        color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
        border.width: 1
        border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.14)
        Text {
          id: metaTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: Math.round(Number((lyrCard.cardData && lyrCard.cardData.bpm) || 128)) + " · " + String((lyrCard.cardData && lyrCard.cardData.key) || "Dm")
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.78)
          font.family: lyrCard.fontFamily
          font.pixelSize: 9
          font.bold: true
        }
      }

      // Vocal Melody Sonic Preview Play / Stop Button
      Rectangle {
        implicitWidth: playAllTxt.implicitWidth + 12
        height: 20
        radius: 5
        color: lyrCard.isPlayingAll
          ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.28)
          : Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, playAllMouse.containsMouse ? 0.30 : 0.18)
        border.width: 1
        border.color: lyrCard.isPlayingAll ? lyrCard.editAccentColor : lyrCard.accentColor

        Text {
          id: playAllTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: lyrCard.isPlayingAll ? "\u25A0 Stop" : "\u25B6 Play"
          color: lyrCard.isPlayingAll ? lyrCard.editAccentColor : lyrCard.accentColor
          font.family: lyrCard.fontFamily
          font.pixelSize: 9
          font.bold: true
        }
        MouseArea {
          id: playAllMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: lyrCard.tooltipRequested(parent, lyrCard.isPlayingAll ? "Stop vocal melody preview" : "Play vocal melody + chord bed + beat pocket preview")
          onExited: lyrCard.tooltipDismissed(parent)
          onClicked: {
            if (lyrCard.isPlayingAll) {
              lyrCard.stopRequested()
            } else {
              var payload = lyrCard.editMode ? lyrCard.buildDraftCard() : lyrCard.cardData
              lyrCard.playAllRequested(payload)
            }
          }
        }
      }

      // Edit / Save Button
      Rectangle {
        implicitWidth: editBtnTxt.implicitWidth + 12
        height: 20
        radius: 5
        color: lyrCard.editMode
          ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, editBtnMouse.containsMouse ? 0.34 : 0.22)
          : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, editBtnMouse.containsMouse ? 0.18 : 0.09)
        border.width: 1
        border.color: lyrCard.editMode
          ? lyrCard.editAccentColor
          : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.20)

        Text {
          id: editBtnTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: lyrCard.editMode ? "\u2713 Save" : "\u270E Edit"
          color: lyrCard.editMode ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.88)
          font.family: lyrCard.fontFamily
          font.pixelSize: 9
          font.bold: true
        }
        MouseArea {
          id: editBtnMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: lyrCard.tooltipRequested(parent, lyrCard.editMode ? "Save edited lyrics, bar timing & melody notes" : "Edit lyrics, bar placement, layers & melody notes")
          onExited: lyrCard.tooltipDismissed(parent)
          onClicked: {
            if (lyrCard.editMode) lyrCard.saveDraft(false)
            else lyrCard.enterEditMode()
          }
        }
      }

      // Collapse / Expand Toggle
      Rectangle {
        width: 20
        height: 20
        radius: 5
        color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, foldMouse.containsMouse ? 0.16 : 0.07)
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: lyrCard.expanded ? "\u25BE" : "\u25B8"
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.72)
          font.family: lyrCard.fontFamily
          font.pixelSize: 11
        }
        MouseArea {
          id: foldMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: lyrCard.tooltipRequested(parent, lyrCard.expanded ? "Collapse vocal timeline" : "Expand vocal timeline")
          onExited: lyrCard.tooltipDismissed(parent)
          onClicked: {
            if (lyrCard.editMode) lyrCard.editMode = false
            lyrCard.expanded = !lyrCard.expanded
          }
        }
      }
    }

    // =========================================================================
    // VIEW MODE: PER-BAR VISUAL VOCAL TIMELINE + BEAT GRID + PITCH CONTOUR
    // =========================================================================
    ColumnLayout {
      visible: lyrCard.expanded && !lyrCard.editMode && lyrCard.lineList.length > 0
      Layout.fillWidth: true
      spacing: 5

      Repeater {
        model: lyrCard.lineList

        ColumnLayout {
          id: lineWrap
          required property var modelData
          required property int index
          readonly property bool showSecHeader: {
            if (index === 0) return true
            var prev = lyrCard.lineList[index - 1]
            return !prev || String(prev.section || "") !== String(modelData.section || "")
          }
          readonly property color lCol: lyrCard.layerColor(modelData.layer)
          readonly property bool isLinePlaying: lyrCard.playingLineIndex === index

          Layout.fillWidth: true
          spacing: 4

          // Section Divider Header
          RowLayout {
            visible: lineWrap.showSecHeader
            Layout.fillWidth: true
            Layout.topMargin: lineWrap.index > 0 ? 4 : 0
            spacing: 6

            Rectangle {
              implicitWidth: secTxt.implicitWidth + 10
              height: 16
              radius: 4
              color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.20)
              border.width: 1
              border.color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.45)
              Text {
                id: secTxt
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: String(lineWrap.modelData.section || "SECTION").toUpperCase()
                color: lineWrap.lCol
                font.family: lyrCard.fontFamily
                font.pixelSize: 9
                font.bold: true
              }
            }

            Text {
              visible: String(lineWrap.modelData.delivery || "").length > 0
              Layout.fillWidth: true
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: String(lineWrap.modelData.delivery || "")
              color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.56)
              font.family: lyrCard.fontFamily
              font.pixelSize: 9
              font.italic: true
            }
          }

          // Per-Bar Vocal Phrase Lane Card
          Rectangle {
            id: phraseBox
            Layout.fillWidth: true
            Layout.preferredHeight: phraseCol.implicitHeight + 12
            implicitHeight: phraseCol.implicitHeight + 12
            radius: 7
            color: lineWrap.isLinePlaying
              ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.14)
              : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, phraseHover.containsMouse ? 0.09 : 0.05)
            border.width: lineWrap.isLinePlaying ? 1.4 : 1
            border.color: lineWrap.isLinePlaying
              ? lyrCard.editAccentColor
              : Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, phraseHover.containsMouse ? 0.52 : 0.24)

            MouseArea {
              id: phraseHover
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              onDoubleClicked: lyrCard.enterEditMode()
            }

            ColumnLayout {
              id: phraseCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: 6
              spacing: 4

              // Top Row: Bar Range Cue Pill + Layer Badge + Single-Line Play Button
              RowLayout {
                Layout.fillWidth: true
                spacing: 5

                Rectangle {
                  implicitWidth: barLbl.implicitWidth + 10
                  height: 18
                  radius: 4
                  color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, barMouse.containsMouse ? 0.34 : 0.18)
                  border.width: 1
                  border.color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.55)
                  Text {
                    id: barLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: lyrCard.barRangeLabel(lineWrap.modelData.bar, lineWrap.modelData.bars)
                    color: "#FFFFFF"
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                  }
                  MouseArea {
                    id: barMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: lyrCard.tooltipRequested(parent, "Cue playhead / loop to " + barLbl.text)
                    onExited: lyrCard.tooltipDismissed(parent)
                    onClicked: lyrCard.barCueRequested(Number(lineWrap.modelData.bar) || 1, Number(lineWrap.modelData.bars) || 2)
                  }
                }

                Rectangle {
                  implicitWidth: layLbl.implicitWidth + 10
                  height: 18
                  radius: 4
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
                  border.width: 1
                  border.color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.35)
                  Text {
                    id: layLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: String(lineWrap.modelData.layer || "Lead")
                    color: lineWrap.lCol
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                  }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                  implicitWidth: lnPlayTxt.implicitWidth + 10
                  height: 18
                  radius: 4
                  color: lineWrap.isLinePlaying
                    ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.30)
                    : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, lnPlayMouse.containsMouse ? 0.18 : 0.08)
                  border.width: 1
                  border.color: lineWrap.isLinePlaying
                    ? lyrCard.editAccentColor
                    : Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.35)
                  Text {
                    id: lnPlayTxt
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: lineWrap.isLinePlaying ? "\u25A0" : "\u25B6"
                    color: lineWrap.isLinePlaying ? lyrCard.editAccentColor : lineWrap.lCol
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                  }
                  MouseArea {
                    id: lnPlayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: lyrCard.tooltipRequested(parent, "Audition this vocal line (with 2-beat count-in)")
                    onExited: lyrCard.tooltipDismissed(parent)
                    onClicked: {
                      if (lineWrap.isLinePlaying) lyrCard.stopRequested()
                      else lyrCard.playLineRequested(lyrCard.cardData, lineWrap.index)
                    }
                  }
                }
              }

              // Lyric Text Line (double-click to edit)
              Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: String(lineWrap.modelData.lyric || "")
                color: lyrCard.textColor
                font.family: lyrCard.fontFamily
                font.pixelSize: lyrCard.bodyFontSize
                font.bold: true
                lineHeight: 1.22
              }

              // Per-Bar Beat Grid & Vocal Pitch Contour Visualizer
              Canvas {
                id: contourCanvas
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                implicitHeight: 42
                property var lineObj: lineWrap.modelData
                property color accent: lineWrap.lCol
                onLineObjChanged: requestPaint()
                onWidthChanged: requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                  var ctx = getContext("2d")
                  ctx.clearRect(0, 0, width, height)
                  var ln = lineObj
                  if (!ln || width < 40) return

                  var startBar = Math.max(1, Math.round(Number(ln.bar) || 1))
                  var spanBars = Math.max(1, Number(ln.bars) || 2)
                  var totalBeats = spanBars * 4.0
                  var midis = (ln.midi && ln.midi.length > 0) ? ln.midi : []
                  var notes = (ln.notes && ln.notes.length > 0) ? ln.notes : []
                  var beats = (ln.beats && ln.beats.length > 0) ? ln.beats : []

                  var padL = 4
                  var padR = 6
                  var topY = 14
                  var botY = height - 5
                  var gridW = Math.max(20, width - padL - padR)
                  var gridH = Math.max(14, botY - topY)

                  ctx.fillStyle = "rgba(15,23,42,0.52)"
                  ctx.fillRect(padL, topY - 2, gridW, gridH + 4)

                  // Barlines & Beat ticks
                  var intBars = Math.max(1, Math.ceil(spanBars))
                  for (var b = 0; b <= intBars * 4; b++) {
                    var bx = padL + (b / totalBeats) * gridW
                    if (bx > padL + gridW + 1) break
                    var isBarLine = (b % 4 === 0)
                    ctx.strokeStyle = isBarLine ? "rgba(248,250,252,0.28)" : "rgba(248,250,252,0.09)"
                    ctx.lineWidth = isBarLine ? 1.2 : 1.0
                    ctx.beginPath()
                    ctx.moveTo(bx, topY - 2)
                    ctx.lineTo(bx, botY + 2)
                    ctx.stroke()

                    if (isBarLine && b < intBars * 4) {
                      ctx.font = "700 8px monospace"
                      ctx.textAlign = "left"
                      ctx.fillStyle = "rgba(248,250,252,0.45)"
                      ctx.fillText("BAR " + (startBar + Math.floor(b / 4)), bx + 3, 9)
                    }
                  }

                  if (midis.length === 0) return

                  // Pitch vertical range normalization
                  var minM = 999, maxM = -999
                  for (var i = 0; i < midis.length; i++) {
                    var mv = Number(midis[i])
                    if (mv < minM) minM = mv
                    if (mv > maxM) maxM = mv
                  }
                  if (maxM - minM < 5) {
                    minM -= 2
                    maxM += 3
                  }

                  var pts = []
                  for (var ni = 0; ni < midis.length; ni++) {
                    var bOff = (ni < beats.length) ? Number(beats[ni]) : (ni * (totalBeats / midis.length))
                    var nextB = (ni + 1 < beats.length) ? Number(beats[ni + 1]) : Math.min(totalBeats, bOff + (totalBeats / midis.length) * 0.85)
                    var durB = Math.max(0.4, Math.min(2.2, nextB - bOff - 0.12))
                    var nx = padL + (bOff / totalBeats) * gridW
                    var nw = Math.max(10, (durB / totalBeats) * gridW)
                    var normP = (Number(midis[ni]) - minM) / Math.max(1, (maxM - minM))
                    var ny = botY - 5 - normP * (gridH - 15)
                    pts.push({ x: nx, w: nw, y: ny, label: (ni < notes.length) ? String(notes[ni]) : "" })
                  }

                  ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.55)
                  ctx.lineWidth = 1.6
                  ctx.beginPath()
                  for (var ci = 0; ci < pts.length; ci++) {
                    var cx = pts[ci].x + pts[ci].w * 0.35
                    var cy = pts[ci].y
                    if (ci === 0) ctx.moveTo(cx, cy)
                    else ctx.lineTo(cx, cy)
                  }
                  ctx.stroke()

                  for (var pi = 0; pi < pts.length; pi++) {
                    var p = pts[pi]
                    ctx.fillStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.86)
                    ctx.fillRect(p.x, p.y - 3.5, Math.min(p.w, padL + gridW - p.x), 7)
                    ctx.fillStyle = "#FFFFFF"
                    ctx.fillRect(p.x, p.y - 3.5, 2.5, 7)

                    if (p.label && p.w >= 14) {
                      ctx.font = "700 8px monospace"
                      ctx.textAlign = "left"
                      ctx.fillStyle = "rgba(248,250,252,0.88)"
                      ctx.fillText(p.label, p.x + 3, Math.max(19, p.y - 5))
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    // =========================================================================
    // INLINE EDIT MODE: EDIT LYRICS, BARS, LAYERS, MELODY NOTES & AUDITION
    // =========================================================================
    ColumnLayout {
      visible: lyrCard.expanded && lyrCard.editMode
      Layout.fillWidth: true
      spacing: 6

      RowLayout {
        Layout.fillWidth: true
        spacing: 5

        Rectangle {
          Layout.fillWidth: true
          height: 24
          radius: 5
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
          border.width: 1
          border.color: titleEdit.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.18)
          TextInput {
            id: titleEdit
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            verticalAlignment: Text.AlignVCenter
            text: lyrCard.draftTitle
            color: lyrCard.textColor
            selectionColor: lyrCard.editAccentColor
            font.family: lyrCard.fontFamily
            font.pixelSize: 10
            font.bold: true
            clip: true
            onTextEdited: lyrCard.draftTitle = text
          }
        }

        Rectangle {
          width: 44
          height: 24
          radius: 5
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
          border.width: 1
          border.color: keyEdit.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.18)
          TextInput {
            id: keyEdit
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: lyrCard.draftKey
            color: lyrCard.accentColor
            font.family: lyrCard.fontFamily
            font.pixelSize: 10
            font.bold: true
            onTextEdited: lyrCard.draftKey = text
          }
        }
      }

      Repeater {
        model: lyrCard.draftLines

        Rectangle {
          id: editRowCard
          required property var modelData
          required property int index
          readonly property color lCol: lyrCard.layerColor(modelData.layer)

          Layout.fillWidth: true
          Layout.preferredHeight: editRowCol.implicitHeight + 12
          implicitHeight: editRowCol.implicitHeight + 12
          radius: 7
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.06)
          border.width: 1
          border.color: Qt.rgba(lCol.r, lCol.g, lCol.b, 0.36)

          ColumnLayout {
            id: editRowCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 5

            RowLayout {
              Layout.fillWidth: true
              spacing: 4

              Rectangle {
                width: 18
                height: 20
                radius: 4
                color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.10)
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "-"; color: lyrCard.textColor; font.family: lyrCard.fontFamily; font.pixelSize: 11; font.bold: true }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: lyrCard.updateDraftField(editRowCard.index, "bar", Math.max(1, Number(editRowCard.modelData.bar) - 1))
                }
              }

              Text {
                textFormat: Text.PlainText
                text: lyrCard.barRangeLabel(editRowCard.modelData.bar, editRowCard.modelData.bars)
                color: "#FFFFFF"
                font.family: lyrCard.fontFamily
                font.pixelSize: 9
                font.bold: true
              }

              Rectangle {
                width: 18
                height: 20
                radius: 4
                color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.10)
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "+"; color: lyrCard.textColor; font.family: lyrCard.fontFamily; font.pixelSize: 11; font.bold: true }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: lyrCard.updateDraftField(editRowCard.index, "bar", Math.min(200, Number(editRowCard.modelData.bar) + 1))
                }
              }

              Rectangle {
                implicitWidth: spanTxt.implicitWidth + 8
                height: 20
                radius: 4
                color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.10)
                border.width: 1
                border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16)
                Text {
                  id: spanTxt
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: Math.round(Number(editRowCard.modelData.bars) || 2) + "b"
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.85)
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 9
                  font.bold: true
                }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: lyrCard.tooltipRequested(parent, "Cycle line length (1, 2, or 4 bars)")
                  onExited: lyrCard.tooltipDismissed(parent)
                  onClicked: {
                    var cur = Math.round(Number(editRowCard.modelData.bars) || 2)
                    var nxt = cur === 1 ? 2 : (cur === 2 ? 4 : 1)
                    lyrCard.updateDraftField(editRowCard.index, "bars", nxt)
                  }
                }
              }

              Rectangle {
                implicitWidth: edLayTxt.implicitWidth + 10
                height: 20
                radius: 4
                color: Qt.rgba(editRowCard.lCol.r, editRowCard.lCol.g, editRowCard.lCol.b, 0.22)
                border.width: 1
                border.color: Qt.rgba(editRowCard.lCol.r, editRowCard.lCol.g, editRowCard.lCol.b, 0.55)
                Text {
                  id: edLayTxt
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: String(editRowCard.modelData.layer || "Lead")
                  color: editRowCard.lCol
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 9
                  font.bold: true
                }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: lyrCard.tooltipRequested(parent, "Cycle vocal layer (Lead / Double L/R / Harmony / Whisper / Falsetto / Chop)")
                  onExited: lyrCard.tooltipDismissed(parent)
                  onClicked: {
                    var opts = lyrCard.layerOptions
                    var curIdx = opts.indexOf(String(editRowCard.modelData.layer || "Lead"))
                    lyrCard.updateDraftField(editRowCard.index, "layer", opts[(curIdx + 1) % opts.length])
                  }
                }
              }

              Item { Layout.fillWidth: true }

              Rectangle {
                width: 20
                height: 20
                radius: 4
                color: Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.18)
                border.width: 1
                border.color: Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.45)
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "\u25B6"; color: lyrCard.editAccentColor; font.family: lyrCard.fontFamily; font.pixelSize: 9 }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: lyrCard.tooltipRequested(parent, "Preview this edited line")
                  onExited: lyrCard.tooltipDismissed(parent)
                  onClicked: lyrCard.playLineRequested(lyrCard.buildDraftCard(), editRowCard.index)
                }
              }

              Rectangle {
                visible: lyrCard.draftLines.length > 1
                width: 20
                height: 20
                radius: 4
                color: Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, 0.16)
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "\u00D7"; color: lyrCard.accentColor; font.family: lyrCard.fontFamily; font.pixelSize: 12; font.bold: true }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: lyrCard.removeDraftLine(editRowCard.index)
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              height: 26
              radius: 5
              color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.78)
              border.width: 1
              border.color: lyricInput.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.20)
              TextInput {
                id: lyricInput
                anchors.fill: parent
                anchors.leftMargin: 7
                anchors.rightMargin: 7
                verticalAlignment: Text.AlignVCenter
                text: String(editRowCard.modelData.lyric || "")
                color: "#FFFFFF"
                selectionColor: lyrCard.accentColor
                font.family: lyrCard.fontFamily
                font.pixelSize: lyrCard.bodyFontSize - 1
                clip: true
                onTextEdited: lyrCard.setDraftText(editRowCard.index, "lyric", text)
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 5

              Rectangle {
                width: 78
                height: 22
                radius: 4
                color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.65)
                border.width: 1
                border.color: secInput.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16)
                TextInput {
                  id: secInput
                  anchors.fill: parent
                  anchors.leftMargin: 5
                  anchors.rightMargin: 5
                  verticalAlignment: Text.AlignVCenter
                  text: String(editRowCard.modelData.section || "Verse 1")
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.82)
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 9
                  clip: true
                  onTextEdited: lyrCard.setDraftText(editRowCard.index, "section", text)
                }
              }

              Rectangle {
                Layout.fillWidth: true
                height: 22
                radius: 4
                color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.65)
                border.width: 1
                border.color: notesInput.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16)
                TextInput {
                  id: notesInput
                  anchors.fill: parent
                  anchors.leftMargin: 6
                  anchors.rightMargin: 6
                  verticalAlignment: Text.AlignVCenter
                  text: String(editRowCard.modelData.notesText || "")
                  color: lyrCard.editAccentColor
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 9
                  clip: true
                  onTextEdited: lyrCard.setDraftText(editRowCard.index, "notesText", text)
                }
                Text {
                  visible: notesInput.text.length === 0
                  anchors.fill: parent
                  anchors.leftMargin: 6
                  verticalAlignment: Text.AlignVCenter
                  textFormat: Text.PlainText
                  text: "Notes (auto if blank, e.g. D4 F4 G4 A4)"
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.34)
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 9
                }
              }
            }
          }
        }
      }

      // Bottom Edit Action Bar: + Line | Cancel | Save | Save & Sync
      RowLayout {
        Layout.fillWidth: true
        spacing: 5

        Rectangle {
          implicitWidth: addLnTxt.implicitWidth + 12
          height: 24
          radius: 5
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.10)
          border.width: 1
          border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.22)
          Text { id: addLnTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: "+ Line"; color: lyrCard.textColor; font.family: lyrCard.fontFamily; font.pixelSize: 9; font.bold: true }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: lyrCard.addDraftLine()
          }
        }

        Item { Layout.fillWidth: true }

        Rectangle {
          implicitWidth: cancelTxt.implicitWidth + 12
          height: 24
          radius: 5
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
          Text { id: cancelTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: "Cancel"; color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.72); font.family: lyrCard.fontFamily; font.pixelSize: 9; font.bold: true }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: lyrCard.editMode = false
          }
        }

        Rectangle {
          implicitWidth: saveOnlyTxt.implicitWidth + 12
          height: 24
          radius: 5
          color: Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.22)
          border.width: 1
          border.color: lyrCard.editAccentColor
          Text { id: saveOnlyTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: "\u2713 Save"; color: lyrCard.editAccentColor; font.family: lyrCard.fontFamily; font.pixelSize: 9; font.bold: true }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: lyrCard.saveDraft(false)
          }
        }

        Rectangle {
          visible: lyrCard.showSyncButton
          implicitWidth: syncBtnTxt.implicitWidth + 12
          height: 24
          radius: 5
          color: Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, 0.24)
          border.width: 1
          border.color: lyrCard.accentColor
          Text { id: syncBtnTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: lyrCard.syncButtonLabel; color: lyrCard.accentColor; font.family: lyrCard.fontFamily; font.pixelSize: 9; font.bold: true }
          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: lyrCard.tooltipRequested(parent, "Save edits and notify host application to sync")
            onExited: lyrCard.tooltipDismissed(parent)
            onClicked: lyrCard.saveDraft(true)
          }
        }
      }
    }
  }
}
