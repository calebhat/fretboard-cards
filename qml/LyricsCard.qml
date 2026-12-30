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
  property bool draftBpmLocked: false
  property var draftLines: []
  property var _draftStore: []
  property int draftVersion: 0

  // Active Apple-style dropdown menu state for inline edit rows
  property int openMenuRow: -1
  property string openMenuKind: "" // "" | "bars" | "layer"
  property real openMenuX: 12
  property real openMenuY: 48

  readonly property var layerOptions: ["Lead", "Double L/R", "Harmony", "Whisper", "Falsetto", "Chop"]
  readonly property var barSpanOptions: [
    { value: 1, label: "1 bar",  hint: "Short pickup / tag" },
    { value: 2, label: "2 bars", hint: "Standard vocal phrase" },
    { value: 4, label: "4 bars", hint: "Extended sustained line" }
  ]

  function closeMenus() {
    openMenuRow = -1
    openMenuKind = ""
  }

  function toggleRowMenu(rowIdx, kind, anchorItem) {
    if (openMenuRow === rowIdx && openMenuKind === kind) {
      closeMenus()
      return
    }
    var pt = anchorItem ? anchorItem.mapToItem(lyrCard, 0, anchorItem.height) : ({ x: 16, y: 80 })
    openMenuX = pt.x
    openMenuY = pt.y + 4
    openMenuRow = rowIdx
    openMenuKind = kind
  }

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
    closeMenus()
    draftTitle = String((cardData && cardData.title) || "Vocal & Lyrics Arrangement")
    draftKey = String((cardData && cardData.key) || "Dm")
    draftBpm = Math.round(Number((cardData && cardData.bpm) || 128))
    draftBpmLocked = Boolean(cardData && cardData.bpmLocked)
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
    Qt.callLater(function() {
      if (titleEdit) titleEdit.cursorPosition = 0
    })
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
      bpmLocked: Boolean(draftBpmLocked),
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
    closeMenus()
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
    closeMenus()
    if (idx < 0 || idx >= _draftStore.length || _draftStore.length <= 1) return
    var next = _draftStore.slice()
    next.splice(idx, 1)
    _draftStore = next
    draftLines = next.slice()
    draftVersion += 1
  }

  function saveDraft(syncRequested) {
    closeMenus()
    var payload = buildDraftCard()
    if (!payload.lines || payload.lines.length === 0) return
    saved(payload, Boolean(syncRequested))
    editMode = false
  }

  Layout.fillWidth: true
  Layout.topMargin: 5
  Layout.preferredHeight: lyrCol.implicitHeight + 20
  implicitHeight: lyrCol.implicitHeight + 20
  radius: 10
  z: openMenuRow >= 0 ? 30 : 0
  color: Qt.rgba(surfaceColor.r, surfaceColor.g, surfaceColor.b, 0.86)
  border.width: 1
  border.color: editMode
    ? Qt.rgba(editAccentColor.r, editAccentColor.g, editAccentColor.b, 0.62)
    : Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.44)

  Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

  // Subtle top glass specular highlight
  Rectangle {
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: 12
    anchors.rightMargin: 12
    anchors.topMargin: 1
    height: 1
    radius: 1
    color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.10)
  }

  // Click-outside dismiss catcher when a dropdown select popover is open
  MouseArea {
    visible: lyrCard.openMenuRow >= 0 && lyrCard.openMenuKind.length > 0
    anchors.fill: parent
    z: 40
    onClicked: lyrCard.closeMenus()
  }

  Keys.onEscapePressed: {
    if (lyrCard.openMenuRow >= 0) lyrCard.closeMenus()
  }

  ColumnLayout {
    id: lyrCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 10
    spacing: 8

    // =========================================================================
    // HEADER ROW 1: Accent Dot + Full Title + Collapse (zero crushed titles!)
    // =========================================================================
    RowLayout {
      Layout.fillWidth: true
      spacing: 6

      Rectangle {
        width: 8
        height: 8
        radius: 4
        color: lyrCard.editMode ? lyrCard.editAccentColor : lyrCard.accentColor
        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
      }

      Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: String((lyrCard.cardData && lyrCard.cardData.title) ? lyrCard.cardData.title : "Vocal & Lyrics Arrangement")
        color: lyrCard.editMode ? lyrCard.editAccentColor : lyrCard.accentColor
        font.family: lyrCard.fontFamily
        font.pixelSize: lyrCard.captionFontSize + 1
        font.bold: true
      }

      // Collapse / Expand Toggle
      Rectangle {
        id: foldBtn
        width: 24
        height: 24
        radius: 6
        scale: foldMouse.pressed ? 0.94 : 1.0
        color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, foldMouse.containsMouse ? 0.16 : 0.08)
        border.width: 1
        border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, foldMouse.containsMouse ? 0.24 : 0.12)

        Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "\u25BE"
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.84)
          font.family: lyrCard.fontFamily
          font.pixelSize: 11
          rotation: lyrCard.expanded ? 0 : -90
          Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        MouseArea {
          id: foldMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: lyrCard.tooltipRequested(foldBtn, lyrCard.expanded ? "Collapse vocal timeline" : "Expand vocal timeline")
          onExited: lyrCard.tooltipDismissed(foldBtn)
          onClicked: {
            lyrCard.closeMenus()
            if (lyrCard.editMode) lyrCard.editMode = false
            lyrCard.expanded = !lyrCard.expanded
          }
        }
      }
    }

    // =========================================================================
    // HEADER ROW 2: Wrapping Flow Controls (BPM/Key + Play/Stop + Edit/Save)
    // =========================================================================
    Flow {
      Layout.fillWidth: true
      spacing: 6

      // Key & BPM pill
      Rectangle {
        visible: !lyrCard.editMode
        width: metaTxt.implicitWidth + 12
        height: 24
        radius: 6
        color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
        border.width: 1
        border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16)
        Text {
          id: metaTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: Math.round(Number((lyrCard.cardData && lyrCard.cardData.bpm) || 128)) + " \u00B7 " + String((lyrCard.cardData && lyrCard.cardData.key) || "Dm")
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.88)
          font.family: lyrCard.fontFamily
          font.pixelSize: 10
          font.bold: true
        }
      }

      // Vocal Melody Sonic Preview Play / Stop Button
      Rectangle {
        id: playAllBtn
        width: playAllTxt.implicitWidth + 14
        height: 24
        radius: 6
        scale: playAllMouse.pressed ? 0.96 : 1.0
        color: lyrCard.isPlayingAll
          ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, playAllMouse.containsMouse ? 0.36 : 0.26)
          : Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, playAllMouse.containsMouse ? 0.30 : 0.18)
        border.width: 1
        border.color: lyrCard.isPlayingAll ? lyrCard.editAccentColor : Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, playAllMouse.containsMouse ? 0.92 : 0.74)

        Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

        Text {
          id: playAllTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: lyrCard.isPlayingAll ? "\u25A0 Stop" : "\u25B6 Play"
          color: lyrCard.isPlayingAll ? lyrCard.editAccentColor : lyrCard.accentColor
          font.family: lyrCard.fontFamily
          font.pixelSize: 10
          font.bold: true
        }
        MouseArea {
          id: playAllMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: lyrCard.tooltipRequested(playAllBtn, lyrCard.isPlayingAll ? "Stop vocal melody preview" : "Play vocal melody + chord bed + beat pocket preview")
          onExited: lyrCard.tooltipDismissed(playAllBtn)
          onClicked: {
            lyrCard.closeMenus()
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
        id: editBtn
        width: editBtnTxt.implicitWidth + 14
        height: 24
        radius: 6
        scale: editBtnMouse.pressed ? 0.96 : 1.0
        color: lyrCard.editMode
          ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, editBtnMouse.containsMouse ? 0.34 : 0.22)
          : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, editBtnMouse.containsMouse ? 0.18 : 0.09)
        border.width: 1
        border.color: lyrCard.editMode
          ? lyrCard.editAccentColor
          : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, editBtnMouse.containsMouse ? 0.34 : 0.20)

        Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

        Text {
          id: editBtnTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: lyrCard.editMode ? "\u2713 Save" : "\u270E Edit"
          color: lyrCard.editMode ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.92)
          font.family: lyrCard.fontFamily
          font.pixelSize: 10
          font.bold: true
        }
        MouseArea {
          id: editBtnMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: lyrCard.tooltipRequested(editBtn, lyrCard.editMode ? "Save edited lyrics, bar timing & melody notes" : "Edit lyrics, bar placement, layers & melody notes")
          onExited: lyrCard.tooltipDismissed(editBtn)
          onClicked: {
            if (lyrCard.editMode) lyrCard.saveDraft(false)
            else lyrCard.enterEditMode()
          }
        }
      }
    }

    // =========================================================================
    // VIEW MODE: PER-BAR VISUAL VOCAL TIMELINE + BEAT GRID + PITCH CONTOUR
    // =========================================================================
    ColumnLayout {
      visible: opacity > 0.01 && !lyrCard.editMode && lyrCard.lineList.length > 0
      opacity: (lyrCard.expanded && !lyrCard.editMode) ? 1.0 : 0.0
      Layout.fillWidth: true
      spacing: 7

      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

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
          spacing: 5

          // Section Divider Header
          RowLayout {
            visible: lineWrap.showSecHeader
            Layout.fillWidth: true
            Layout.topMargin: lineWrap.index > 0 ? 4 : 0
            spacing: 7

            Rectangle {
              implicitWidth: secTxt.implicitWidth + 12
              height: 18
              radius: 5
              color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.22)
              border.width: 1
              border.color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.48)
              Text {
                id: secTxt
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: String(lineWrap.modelData.section || "SECTION").toUpperCase()
                color: lineWrap.lCol
                font.family: lyrCard.fontFamily
                font.pixelSize: 9
                font.letterSpacing: 0.6
                font.bold: true
              }
            }

            Text {
              visible: String(lineWrap.modelData.delivery || "").length > 0
              Layout.fillWidth: true
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: String(lineWrap.modelData.delivery || "")
              color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.66)
              font.family: lyrCard.fontFamily
              font.pixelSize: 10
              font.italic: true
            }
          }

          // Per-Bar Vocal Phrase Lane Card
          Rectangle {
            id: phraseBox
            Layout.fillWidth: true
            Layout.preferredHeight: phraseCol.implicitHeight + 16
            implicitHeight: phraseCol.implicitHeight + 16
            radius: 8
            color: lineWrap.isLinePlaying
              ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.14)
              : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, phraseHover.containsMouse ? 0.095 : 0.055)
            border.width: lineWrap.isLinePlaying ? 1.4 : 1
            border.color: lineWrap.isLinePlaying
              ? lyrCard.editAccentColor
              : Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, phraseHover.containsMouse ? 0.56 : 0.26)

            Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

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
              anchors.margins: 8
              spacing: 5

              // Top Row: Bar Range Cue Pill + Layer Badge + Single-Line Play Button
              RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                  implicitWidth: barLbl.implicitWidth + 12
                  height: 20
                  radius: 5
                  scale: barMouse.pressed ? 0.96 : 1.0
                  color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, barMouse.containsMouse ? 0.34 : 0.20)
                  border.width: 1
                  border.color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.58)
                  Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                  Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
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
                  implicitWidth: layLbl.implicitWidth + 12
                  height: 20
                  radius: 5
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
                  border.width: 1
                  border.color: Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, 0.38)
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
                  implicitWidth: lnPlayTxt.implicitWidth + 12
                  height: 20
                  radius: 5
                  scale: lnPlayMouse.pressed ? 0.94 : 1.0
                  color: lineWrap.isLinePlaying
                    ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.30)
                    : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, lnPlayMouse.containsMouse ? 0.18 : 0.08)
                  border.width: 1
                  border.color: lineWrap.isLinePlaying
                    ? lyrCard.editAccentColor
                    : Qt.rgba(lineWrap.lCol.r, lineWrap.lCol.g, lineWrap.lCol.b, lnPlayMouse.containsMouse ? 0.65 : 0.38)
                  Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                  Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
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
                lineHeight: 1.24
              }

              // Per-Bar Beat Grid & Vocal Pitch Contour Visualizer
              Canvas {
                id: contourCanvas
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                implicitHeight: 50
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
                  var allowPickup = startBar > 1
                  var minBeat = 0
                  if (allowPickup) {
                    for (var bi = 0; bi < beats.length; bi++) {
                      var bv = Number(beats[bi])
                      if (isFinite(bv) && bv < minBeat) minBeat = bv
                    }
                  }
                  var pickupLead = allowPickup ? Math.min(1.5, Math.ceil(Math.max(0, -minBeat) * 2.0) / 2.0) : 0
                  var visSpan = pickupLead + totalBeats

                  var padL = 4
                  var padR = 6
                  var topY = 18
                  var botY = height - 5
                  var gridW = Math.max(20, width - padL - padR)
                  var gridH = Math.max(16, botY - topY)

                  ctx.fillStyle = "rgba(15,23,42,0.58)"
                  ctx.fillRect(padL, topY - 2, gridW, gridH + 4)

                  // Subtle tinted anacrusis pickup gutter [-pickupLead, 0) left of BAR N downbeat
                  if (pickupLead > 0) {
                    var puW = (pickupLead / visSpan) * gridW
                    ctx.fillStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.11)
                    ctx.fillRect(padL, topY - 2, puW, gridH + 4)
                  }

                  // Barlines & Beat ticks
                  var intBars = Math.max(1, Math.ceil(spanBars))
                  for (var b = 0; b <= intBars * 4; b++) {
                    var bx = padL + ((b + pickupLead) / visSpan) * gridW
                    if (bx > padL + gridW + 1) break
                    var isBarLine = (b % 4 === 0)
                    ctx.strokeStyle = (b === 0 && pickupLead > 0)
                      ? "rgba(248,250,252,0.52)"
                      : (isBarLine ? "rgba(248,250,252,0.30)" : "rgba(248,250,252,0.10)")
                    ctx.lineWidth = (b === 0 && pickupLead > 0) ? 1.6 : (isBarLine ? 1.2 : 1.0)
                    ctx.beginPath()
                    ctx.moveTo(bx, topY - 2)
                    ctx.lineTo(bx, botY + 2)
                    ctx.stroke()

                    if (isBarLine && b < intBars * 4) {
                      ctx.font = "700 8.5px monospace"
                      ctx.textAlign = "left"
                      ctx.fillStyle = "rgba(248,250,252,0.58)"
                      ctx.fillText("BAR " + (startBar + Math.floor(b / 4)), bx + 3, 11)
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
                    var rawB = (ni < beats.length) ? Number(beats[ni]) : (ni * (totalBeats / midis.length))
                    var bOff = allowPickup ? Math.max(-pickupLead, rawB) : Math.max(0, rawB)
                    var nextB = (ni + 1 < beats.length) ? Number(beats[ni + 1]) : Math.min(totalBeats, bOff + (totalBeats / midis.length) * 0.85)
                    var durB = Math.max(0.4, Math.min(2.2, nextB - bOff - 0.12))
                    var nx = padL + ((bOff + pickupLead) / visSpan) * gridW
                    var nw = Math.max(12, (durB / visSpan) * gridW)
                    var normP = (Number(midis[ni]) - minM) / Math.max(1, (maxM - minM))
                    var ny = botY - 5 - normP * (gridH - 18)
                    pts.push({ x: nx, w: nw, y: ny, label: (ni < notes.length) ? String(notes[ni]) : "" })
                  }

                  ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.58)
                  ctx.lineWidth = 1.6
                  ctx.beginPath()
                  for (var ci = 0; ci < pts.length; ci++) {
                    var cx = pts[ci].x + pts[ci].w * 0.35
                    var cy = pts[ci].y
                    if (ci === 0) ctx.moveTo(cx, cy)
                    else ctx.lineTo(cx, cy)
                  }
                  ctx.stroke()

                  var lastAboveRight = -999
                  var lastBelowRight = -999
                  for (var pi = 0; pi < pts.length; pi++) {
                    var p = pts[pi]
                    var barW = Math.min(p.w, padL + gridW - p.x)
                    ctx.fillStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.88)
                    ctx.fillRect(p.x, p.y - 3.5, barW, 7)
                    ctx.fillStyle = "#FFFFFF"
                    ctx.fillRect(p.x, p.y - 3.5, 2.5, 7)

                    // Stagger pitch labels above/below with horizontal collision spacing so 8th-note melodies stay readable
                    if (p.label) {
                      var lblStr = String(p.label)
                      var lblW = lblStr.length * 4.8 + 6
                      var drawAbove = (p.x >= lastAboveRight) || (pi % 2 === 0 && p.x >= lastBelowRight)
                      if (drawAbove && p.x >= lastAboveRight) {
                        var lx = Math.min(padL + gridW - lblW + 2, p.x)
                        if (lx >= padL + (pickupLead > 0 ? 18 : 0)) {
                          ctx.font = "700 7.5px monospace"
                          ctx.textAlign = "left"
                          ctx.fillStyle = "rgba(248,250,252,0.92)"
                          ctx.fillText(lblStr, lx, Math.max(topY + 8, p.y - 5))
                          lastAboveRight = lx + lblW
                        }
                      } else if (p.x >= lastBelowRight) {
                        var lx2 = Math.min(padL + gridW - lblW + 2, p.x)
                        if (lx2 >= padL + (pickupLead > 0 ? 18 : 0)) {
                          ctx.font = "700 7.5px monospace"
                          ctx.textAlign = "left"
                          ctx.fillStyle = "rgba(248,250,252,0.82)"
                          ctx.fillText(lblStr, lx2, Math.min(botY - 1, p.y + 11.5))
                          lastBelowRight = lx2 + lblW
                        }
                      }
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
      visible: opacity > 0.01 && lyrCard.editMode
      opacity: (lyrCard.expanded && lyrCard.editMode) ? 1.0 : 0.0
      Layout.fillWidth: true
      spacing: 7

      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

      RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
          Layout.fillWidth: true
          height: 26
          radius: 6
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
          border.width: 1
          border.color: titleEdit.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.20)
          Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
          TextInput {
            id: titleEdit
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            verticalAlignment: Text.AlignVCenter
            text: lyrCard.draftTitle
            color: lyrCard.textColor
            selectionColor: lyrCard.editAccentColor
            font.family: lyrCard.fontFamily
            font.pixelSize: 11
            font.bold: true
            clip: true
            onTextEdited: lyrCard.draftTitle = text
          }
        }

        Rectangle {
          width: 48
          height: 26
          radius: 6
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
          border.width: 1
          border.color: keyEdit.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.20)
          Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
          TextInput {
            id: keyEdit
            anchors.fill: parent
            clip: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: lyrCard.draftKey
            color: lyrCard.accentColor
            font.family: lyrCard.fontFamily
            font.pixelSize: 11
            font.bold: true
            onTextEdited: lyrCard.draftKey = text
          }
        }

        Rectangle {
          width: lockTxt.implicitWidth + 14
          height: 26
          radius: 6
          color: lyrCard.draftBpmLocked
            ? Qt.rgba(245 / 255, 158 / 255, 11 / 255, 0.22)
            : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
          border.width: 1
          border.color: lyrCard.draftBpmLocked
            ? Qt.rgba(245 / 255, 158 / 255, 11 / 255, 0.62)
            : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.20)
          Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
          Text {
            id: lockTxt
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: lyrCard.draftBpmLocked ? "LOCK" : "SYNC"
            color: lyrCard.draftBpmLocked ? "#FCD34D" : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.80)
            font.family: lyrCard.fontFamily
            font.pixelSize: 9.5
            font.bold: true
          }
          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: lyrCard.tooltipRequested(parent, lyrCard.draftBpmLocked ? "BPM locked to card (click to sync)" : "BPM synced to host (click to lock)")
            onExited: lyrCard.tooltipDismissed(parent)
            onClicked: lyrCard.draftBpmLocked = !lyrCard.draftBpmLocked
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
          readonly property bool barsOpen: lyrCard.openMenuRow === index && lyrCard.openMenuKind === "bars"
          readonly property bool layerOpen: lyrCard.openMenuRow === index && lyrCard.openMenuKind === "layer"

          Layout.fillWidth: true
          Layout.preferredHeight: editRowCol.implicitHeight + 16
          implicitHeight: editRowCol.implicitHeight + 16
          radius: 8
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.06)
          border.width: 1
          border.color: Qt.rgba(lCol.r, lCol.g, lCol.b, 0.40)

          ColumnLayout {
            id: editRowCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 6

            Flow {
              Layout.fillWidth: true
              spacing: 5

              // Unified Bar Start Stepper (- | B1-2 | +)
              Rectangle {
                width: barStepRow.implicitWidth + 6
                height: 22
                radius: 5
                color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.08)
                border.width: 1
                border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16)

                Row {
                  id: barStepRow
                  anchors.centerIn: parent
                  spacing: 4

                  Rectangle {
                    width: 18
                    height: 18
                    radius: 4
                    color: decMouse.containsMouse ? Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16) : "transparent"
                    Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "\u2212"; color: lyrCard.textColor; font.family: lyrCard.fontFamily; font.pixelSize: 11; font.bold: true }
                    MouseArea {
                      id: decMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: lyrCard.updateDraftField(editRowCard.index, "bar", Math.max(1, Number(editRowCard.modelData.bar) - 1))
                    }
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: lyrCard.barRangeLabel(editRowCard.modelData.bar, editRowCard.modelData.bars)
                    color: "#FFFFFF"
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                  }

                  Rectangle {
                    width: 18
                    height: 18
                    radius: 4
                    color: incMouse.containsMouse ? Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16) : "transparent"
                    Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "+"; color: lyrCard.textColor; font.family: lyrCard.fontFamily; font.pixelSize: 11; font.bold: true }
                    MouseArea {
                      id: incMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: lyrCard.updateDraftField(editRowCard.index, "bar", Math.min(200, Number(editRowCard.modelData.bar) + 1))
                    }
                  }
                }
              }

              // Apple-style Dropdown Select for Bar Length (1, 2, 4 bars)
              Rectangle {
                id: spanSelectBtn
                width: spanRow.implicitWidth + 12
                height: 22
                radius: 5
                scale: spanMouse.pressed ? 0.96 : 1.0
                color: editRowCard.barsOpen
                  ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.22)
                  : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, spanMouse.containsMouse ? 0.15 : 0.09)
                border.width: 1
                border.color: editRowCard.barsOpen
                  ? lyrCard.editAccentColor
                  : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, spanMouse.containsMouse ? 0.30 : 0.18)

                Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                Row {
                  id: spanRow
                  anchors.centerIn: parent
                  spacing: 4
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: Math.round(Number(editRowCard.modelData.bars) || 2) + "b"
                    color: editRowCard.barsOpen ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.90)
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                  }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: "\u25BE"
                    color: editRowCard.barsOpen ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.75)
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 11
                    rotation: editRowCard.barsOpen ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                  }
                }
                MouseArea {
                  id: spanMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: lyrCard.tooltipRequested(spanSelectBtn, "Select line length (1, 2, or 4 bars)")
                  onExited: lyrCard.tooltipDismissed(spanSelectBtn)
                  onClicked: lyrCard.toggleRowMenu(editRowCard.index, "bars", spanSelectBtn)
                }
              }

              // Apple-style Dropdown Select for Vocal Layer
              Rectangle {
                id: layerSelectBtn
                width: edLayRow.implicitWidth + 12
                height: 22
                radius: 5
                scale: layerMouse.pressed ? 0.96 : 1.0
                color: Qt.rgba(editRowCard.lCol.r, editRowCard.lCol.g, editRowCard.lCol.b, editRowCard.layerOpen ? 0.30 : (layerMouse.containsMouse ? 0.26 : 0.18))
                border.width: 1
                border.color: Qt.rgba(editRowCard.lCol.r, editRowCard.lCol.g, editRowCard.lCol.b, editRowCard.layerOpen ? 0.88 : 0.56)

                Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                Row {
                  id: edLayRow
                  anchors.centerIn: parent
                  spacing: 5
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: String(editRowCard.modelData.layer || "Lead")
                    color: editRowCard.lCol
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                  }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: "\u25BE"
                    color: editRowCard.lCol
                    font.family: lyrCard.fontFamily
                    font.pixelSize: 11
                    rotation: editRowCard.layerOpen ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                  }
                }
                MouseArea {
                  id: layerMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: lyrCard.tooltipRequested(layerSelectBtn, "Select vocal layer")
                  onExited: lyrCard.tooltipDismissed(layerSelectBtn)
                  onClicked: lyrCard.toggleRowMenu(editRowCard.index, "layer", layerSelectBtn)
                }
              }

              Rectangle {
                width: 22
                height: 22
                radius: 5
                scale: prevEditMouse.pressed ? 0.94 : 1.0
                color: Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, prevEditMouse.containsMouse ? 0.28 : 0.18)
                border.width: 1
                border.color: Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.50)
                Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "\u25B6"; color: lyrCard.editAccentColor; font.family: lyrCard.fontFamily; font.pixelSize: 9 }
                MouseArea {
                  id: prevEditMouse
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
                width: 22
                height: 22
                radius: 5
                scale: delMouse.pressed ? 0.94 : 1.0
                color: Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, delMouse.containsMouse ? 0.28 : 0.16)
                border.width: 1
                border.color: Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, delMouse.containsMouse ? 0.65 : 0.34)
                Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "\u00D7"; color: lyrCard.accentColor; font.family: lyrCard.fontFamily; font.pixelSize: 12; font.bold: true }
                MouseArea {
                  id: delMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: lyrCard.removeDraftLine(editRowCard.index)
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              height: 28
              radius: 6
              color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.80)
              border.width: 1
              border.color: lyricInput.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.22)
              Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
              TextInput {
                id: lyricInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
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
              spacing: 6

              Rectangle {
                width: 82
                height: 24
                radius: 5
                color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.68)
                border.width: 1
                border.color: secInput.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.18)
                Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                TextInput {
                  id: secInput
                  anchors.fill: parent
                  anchors.leftMargin: 6
                  anchors.rightMargin: 6
                  verticalAlignment: Text.AlignVCenter
                  text: String(editRowCard.modelData.section || "Verse 1")
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.88)
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 10
                  clip: true
                  onTextEdited: lyrCard.setDraftText(editRowCard.index, "section", text)
                }
              }

              Rectangle {
                Layout.fillWidth: true
                height: 24
                radius: 5
                color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.68)
                border.width: 1
                border.color: notesInput.activeFocus ? lyrCard.editAccentColor : Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.18)
                Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                TextInput {
                  id: notesInput
                  anchors.fill: parent
                  anchors.leftMargin: 7
                  anchors.rightMargin: 7
                  verticalAlignment: Text.AlignVCenter
                  text: String(editRowCard.modelData.notesText || "")
                  color: lyrCard.editAccentColor
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 10
                  clip: true
                  onTextEdited: lyrCard.setDraftText(editRowCard.index, "notesText", text)
                }
                Text {
                  visible: notesInput.text.length === 0
                  anchors.fill: parent
                  anchors.leftMargin: 7
                  anchors.rightMargin: 7
                  verticalAlignment: Text.AlignVCenter
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: "Notes (auto if blank, e.g. C3 D3 G3 A3)"
                  color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.48)
                  font.family: lyrCard.fontFamily
                  font.pixelSize: 10
                }
              }
            }
          }
        }
      }

      // Bottom Edit Action Bar: + Line | Cancel | Save | Save & Sync
      RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
          implicitWidth: addLnTxt.implicitWidth + 14
          height: 26
          radius: 6
          scale: addLnMouse.pressed ? 0.96 : 1.0
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, addLnMouse.containsMouse ? 0.16 : 0.10)
          border.width: 1
          border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.24)
          Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
          Text { id: addLnTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: "+ Line"; color: lyrCard.textColor; font.family: lyrCard.fontFamily; font.pixelSize: 10; font.bold: true }
          MouseArea {
            id: addLnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: lyrCard.addDraftLine()
          }
        }

        Item { Layout.fillWidth: true }

        Rectangle {
          implicitWidth: cancelTxt.implicitWidth + 14
          height: 26
          radius: 6
          scale: cancelMouse.pressed ? 0.96 : 1.0
          color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, cancelMouse.containsMouse ? 0.14 : 0.08)
          border.width: 1
          border.color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.16)
          Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
          Text { id: cancelTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: "Cancel"; color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.80); font.family: lyrCard.fontFamily; font.pixelSize: 10; font.bold: true }
          MouseArea {
            id: cancelMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              lyrCard.closeMenus()
              lyrCard.editMode = false
            }
          }
        }

        Rectangle {
          visible: lyrCard.showSyncButton
          implicitWidth: syncBtnTxt.implicitWidth + 14
          height: 26
          radius: 6
          scale: syncBtnMouse.pressed ? 0.96 : 1.0
          color: Qt.rgba(lyrCard.accentColor.r, lyrCard.accentColor.g, lyrCard.accentColor.b, syncBtnMouse.containsMouse ? 0.34 : 0.24)
          border.width: 1
          border.color: lyrCard.accentColor
          Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
          Text { id: syncBtnTxt; anchors.centerIn: parent; textFormat: Text.PlainText; text: lyrCard.syncButtonLabel; color: lyrCard.accentColor; font.family: lyrCard.fontFamily; font.pixelSize: 10; font.bold: true }
          MouseArea {
            id: syncBtnMouse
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

  // Apple-style Floating Dropdown Popover for Line Length (bars) & Vocal Layer
  Rectangle {
    id: rowSelectMenu
    readonly property bool menuOpen: lyrCard.editMode && lyrCard.openMenuRow >= 0 && lyrCard.openMenuKind.length > 0
    readonly property var targetLine: (lyrCard.openMenuRow >= 0 && lyrCard.openMenuRow < lyrCard.draftLines.length)
      ? lyrCard.draftLines[lyrCard.openMenuRow]
      : null
    z: 60
    visible: opacity > 0.01
    opacity: menuOpen ? 1.0 : 0.0
    scale: menuOpen ? 1.0 : 0.96
    transformOrigin: Item.TopLeft
    width: lyrCard.openMenuKind === "bars" ? 160 : 148
    height: (lyrCard.openMenuKind === "bars" ? barsMenuCol.implicitHeight : layerMenuCol.implicitHeight) + 10
    x: Math.max(10, Math.min(lyrCard.width - width - 10, lyrCard.openMenuX))
    y: {
      var below = lyrCard.openMenuY
      var maxY = lyrCard.height - height - 8
      return (below <= maxY) ? below : Math.max(8, lyrCard.openMenuY - height - 28)
    }
    radius: 9
    color: Qt.rgba(lyrCard.surfaceColor.r, lyrCard.surfaceColor.g, lyrCard.surfaceColor.b, 0.98)
    border.width: 1
    border.color: Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.56)

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // Bar Length Options
    ColumnLayout {
      id: barsMenuCol
      visible: lyrCard.openMenuKind === "bars"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: 5
      spacing: 2

      Repeater {
        model: lyrCard.barSpanOptions

        Rectangle {
          id: barOpt
          required property var modelData
          readonly property bool isCurrent: Boolean(rowSelectMenu.targetLine && Math.round(Number(rowSelectMenu.targetLine.bars) || 2) === modelData.value)
          Layout.fillWidth: true
          height: 30
          radius: 6
          color: isCurrent
            ? Qt.rgba(lyrCard.editAccentColor.r, lyrCard.editAccentColor.g, lyrCard.editAccentColor.b, 0.22)
            : (barOptMouse.containsMouse ? Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.11) : "transparent")
          Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 6

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 0
              Text {
                textFormat: Text.PlainText
                text: String(barOpt.modelData.label)
                color: barOpt.isCurrent ? lyrCard.editAccentColor : lyrCard.textColor
                font.family: lyrCard.fontFamily
                font.pixelSize: 10
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: String(barOpt.modelData.hint)
                color: Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.62)
                font.family: lyrCard.fontFamily
                font.pixelSize: 8
              }
            }

            Text {
              visible: barOpt.isCurrent
              textFormat: Text.PlainText
              text: "\u2713"
              color: lyrCard.editAccentColor
              font.family: lyrCard.fontFamily
              font.pixelSize: 11
              font.bold: true
            }
          }

          MouseArea {
            id: barOptMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              lyrCard.updateDraftField(lyrCard.openMenuRow, "bars", barOpt.modelData.value)
              lyrCard.closeMenus()
            }
          }
        }
      }
    }

    // Vocal Layer Options
    ColumnLayout {
      id: layerMenuCol
      visible: lyrCard.openMenuKind === "layer"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: 5
      spacing: 2

      Repeater {
        model: lyrCard.layerOptions

        Rectangle {
          id: layOpt
          required property string modelData
          readonly property color optCol: lyrCard.layerColor(modelData)
          readonly property bool isCurrent: Boolean(rowSelectMenu.targetLine && String(rowSelectMenu.targetLine.layer || "Lead") === modelData)
          Layout.fillWidth: true
          height: 26
          radius: 6
          color: isCurrent
            ? Qt.rgba(optCol.r, optCol.g, optCol.b, 0.22)
            : (layOptMouse.containsMouse ? Qt.rgba(lyrCard.textColor.r, lyrCard.textColor.g, lyrCard.textColor.b, 0.11) : "transparent")
          Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 7

            Rectangle {
              width: 7
              height: 7
              radius: 4
              color: layOpt.optCol
            }

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: layOpt.modelData
              color: layOpt.isCurrent ? layOpt.optCol : lyrCard.textColor
              font.family: lyrCard.fontFamily
              font.pixelSize: 10
              font.bold: layOpt.isCurrent
            }

            Text {
              visible: layOpt.isCurrent
              textFormat: Text.PlainText
              text: "\u2713"
              color: layOpt.optCol
              font.family: lyrCard.fontFamily
              font.pixelSize: 11
              font.bold: true
            }
          }

          MouseArea {
            id: layOptMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              lyrCard.updateDraftField(lyrCard.openMenuRow, "layer", layOpt.modelData)
              lyrCard.closeMenus()
            }
          }
        }
      }
    }
  }
}
