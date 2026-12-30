import QtQuick
import QtQuick.Layouts

Rectangle {
  id: fbCard

  // Core data payload produced by fretboard_cards.normalize_fretboard / parse_fretboard_tags
  required property var cardData

  // Theme & typography customization properties (zero external shell/theme dependencies)
  property color surfaceColor: "#090D16"
  property color textColor: "#F8FAFC"
  property color accentColor: isGuitarChords ? "#F59E0B" : "#A78BFA"
  property color secondaryAccentColor: "#38D39F"
  property string fontFamily: "sans-serif"
  property int captionFontSize: 11

  // External playback & fold state
  property bool isPlaying: false
  property bool startExpanded: true
  property bool expanded: startExpanded
  property bool rhythmMenuOpen: false
  onStartExpandedChanged: expanded = startExpanded

  // Signals for host applications (QtQuick, Quickshell, PySide6, etc.)
  signal playRequested(var card, string groove)
  signal stopRequested(var card)
  signal singleItemClicked(var card, var item)
  signal rhythmChanged(string groove)
  signal tooltipRequested(var item, string message)
  signal tooltipDismissed(var item)

  readonly property string kind: String((cardData && cardData.kind) ? cardData.kind : "guitar")
  readonly property bool isGuitarChords: kind === "guitar"
  readonly property var chordList: (cardData && cardData.chords && cardData.chords.length > 0) ? cardData.chords : []
  readonly property var noteList: (cardData && cardData.notes && cardData.notes.length > 0) ? cardData.notes : []
  readonly property int stringCount: (cardData && Number(cardData.strings) > 0) ? Number(cardData.strings) : (kind === "bass" ? 4 : 6)
  readonly property var guitarRhythmOptions: [
    { id: "8ths",  label: "8ths",  hint: "Driving 8th-note pulse" },
    { id: "strum", label: "Strum", hint: "Open acoustic strum" },
    { id: "sync",  label: "Sync",  hint: "Syncopated push groove" },
    { id: "arp",   label: "Arp",   hint: "Broken string arpeggio" }
  ]
  readonly property var bassRhythmOptions: [
    { id: "groove", label: "Groove", hint: "Locked pocket bass" },
    { id: "8ths",   label: "8ths",   hint: "Steady driving 8ths" },
    { id: "step",   label: "Step",   hint: "Clean note-by-note" }
  ]
  readonly property var activeRhythmOptions: isGuitarChords ? guitarRhythmOptions : bassRhythmOptions
  property string activeRhythm: (cardData && cardData.rhythm) ? String(cardData.rhythm) : (isGuitarChords ? "8ths" : "groove")
  readonly property string cardPreviewId: String((cardData && cardData.previewId) ? cardData.previewId : (kind + ":" + String((cardData && cardData.title) || "")))
  readonly property string rhythmLabel: {
    if (activeRhythm === "8ths") return "8ths"
    if (activeRhythm === "strum") return "Strum"
    if (activeRhythm === "sync") return "Sync"
    if (activeRhythm === "arp") return "Arp"
    if (activeRhythm === "step") return "Step"
    return "Groove"
  }
  property int hoveredStep: -1

  function selectRhythm(grooveId) {
    var next = String(grooveId || "")
    if (!next) return
    fbCard.activeRhythm = next
    fbCard.rhythmMenuOpen = false
    fbCard.rhythmChanged(fbCard.activeRhythm)
    if (fbCard.isPlaying) {
      fbCard.stopRequested(fbCard.cardData)
      fbCard.playRequested(fbCard.cardData, fbCard.activeRhythm)
    }
  }

  Layout.fillWidth: true
  Layout.topMargin: 5
  Layout.preferredHeight: fbCol.implicitHeight + 20
  implicitHeight: fbCol.implicitHeight + 20
  radius: 10
  z: rhythmMenuOpen ? 30 : 0
  color: Qt.rgba(surfaceColor.r, surfaceColor.g, surfaceColor.b, 0.86)
  border.width: 1
  border.color: fbCard.isPlaying
    ? Qt.rgba(secondaryAccentColor.r, secondaryAccentColor.g, secondaryAccentColor.b, 0.65)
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
    color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.10)
  }

  // Click-outside dismiss catcher when groove dropdown is open
  MouseArea {
    visible: fbCard.rhythmMenuOpen
    anchors.fill: parent
    z: 40
    onClicked: fbCard.rhythmMenuOpen = false
  }

  Keys.onEscapePressed: {
    if (fbCard.rhythmMenuOpen) {
      fbCard.rhythmMenuOpen = false
    }
  }

  ColumnLayout {
    id: fbCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 10
    spacing: 8

    // Header Row 1: Accent Dot + Full Title + Collapse (zero crushed titles at narrow widths!)
    RowLayout {
      id: headerRow
      Layout.fillWidth: true
      spacing: 6

      Rectangle {
        width: 8
        height: 8
        radius: 4
        color: fbCard.isPlaying ? fbCard.secondaryAccentColor : fbCard.accentColor
        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
      }

      Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: String((fbCard.cardData && fbCard.cardData.title) ? fbCard.cardData.title : (fbCard.isGuitarChords ? "Guitar Chords" : "Bass Line"))
        color: fbCard.accentColor
        font.family: fbCard.fontFamily
        font.pixelSize: fbCard.captionFontSize + 1
        font.bold: true
      }

      // Collapse / Expand Toggle Button
      Rectangle {
        id: foldBtn
        width: 24
        height: 24
        radius: 6
        scale: foldMouse.pressed ? 0.94 : 1.0
        color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, foldMouse.containsMouse ? 0.16 : 0.08)
        border.width: 1
        border.color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, foldMouse.containsMouse ? 0.24 : 0.12)

        Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "\u25BE"
          color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.84)
          font.family: fbCard.fontFamily
          font.pixelSize: 11
          rotation: fbCard.expanded ? 0 : -90
          Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        MouseArea {
          id: foldMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: fbCard.tooltipRequested(foldBtn, fbCard.expanded ? "Collapse fretboard diagram" : "Expand fretboard diagram")
          onExited: fbCard.tooltipDismissed(foldBtn)
          onClicked: {
            fbCard.rhythmMenuOpen = false
            fbCard.expanded = !fbCard.expanded
          }
        }
      }
    }

    // Header Row 2: Wrapping Flow Controls (Groove Select + Play/Stop)
    Flow {
      id: controlsFlow
      Layout.fillWidth: true
      spacing: 6

      // Apple-style Dropdown Select for Rhythm Groove
      Rectangle {
        id: rhythmTrigger
        width: rhyRow.implicitWidth + 14
        height: 24
        radius: 6
        scale: rhyMouse.pressed ? 0.97 : 1.0
        color: fbCard.rhythmMenuOpen
          ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.20)
          : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, rhyMouse.containsMouse ? 0.14 : 0.08)
        border.width: 1
        border.color: fbCard.rhythmMenuOpen
          ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.72)
          : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, rhyMouse.containsMouse ? 0.30 : 0.16)

        Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

        Row {
          id: rhyRow
          anchors.centerIn: parent
          spacing: 5

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: (fbCard.cardData && fbCard.cardData.bpm ? (Math.round(Number(fbCard.cardData.bpm)) + " \u00B7 ") : "") + fbCard.rhythmLabel
            color: fbCard.rhythmMenuOpen ? fbCard.accentColor : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.90)
            font.family: fbCard.fontFamily
            font.pixelSize: 10
            font.bold: true
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "\u25BE"
            color: fbCard.rhythmMenuOpen ? fbCard.accentColor : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.75)
            font.family: fbCard.fontFamily
            font.pixelSize: 11
            rotation: fbCard.rhythmMenuOpen ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
          }
        }

        MouseArea {
          id: rhyMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: fbCard.tooltipRequested(rhythmTrigger, "Select preview groove (" + fbCard.rhythmLabel + ")")
          onExited: fbCard.tooltipDismissed(rhythmTrigger)
          onClicked: fbCard.rhythmMenuOpen = !fbCard.rhythmMenuOpen
        }
      }

      // Sonic Preview Play / Stop Button
      Rectangle {
        id: playBtn
        width: playTxt.implicitWidth + 16
        height: 24
        radius: 6
        scale: playMouse.pressed ? 0.96 : 1.0
        color: fbCard.isPlaying
          ? Qt.rgba(fbCard.secondaryAccentColor.r, fbCard.secondaryAccentColor.g, fbCard.secondaryAccentColor.b, playMouse.containsMouse ? 0.36 : 0.26)
          : Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, playMouse.containsMouse ? 0.30 : 0.18)
        border.width: 1
        border.color: fbCard.isPlaying ? fbCard.secondaryAccentColor : Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, playMouse.containsMouse ? 0.92 : 0.74)

        Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

        Text {
          id: playTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: fbCard.isPlaying ? "\u25A0 Stop" : "\u25B6 Play"
          color: fbCard.isPlaying ? fbCard.secondaryAccentColor : fbCard.accentColor
          font.family: fbCard.fontFamily
          font.pixelSize: 10
          font.bold: true
        }
        MouseArea {
          id: playMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: fbCard.tooltipRequested(playBtn, fbCard.isPlaying ? "Stop audio preview" : ("Play " + (fbCard.isGuitarChords ? "guitar chords" : "bass line") + " in " + fbCard.rhythmLabel + " groove"))
          onExited: fbCard.tooltipDismissed(playBtn)
          onClicked: {
            fbCard.rhythmMenuOpen = false
            if (fbCard.isPlaying) fbCard.stopRequested(fbCard.cardData)
            else fbCard.playRequested(fbCard.cardData, fbCard.activeRhythm)
          }
        }
      }
    }

    // =========================================================================
    // MODE A: GUITAR CHORD BOXES (2-column fret-numbered diagrams)
    // =========================================================================
    GridLayout {
      id: guitarGrid
      visible: opacity > 0.01 && fbCard.isGuitarChords && fbCard.chordList.length > 0
      opacity: fbCard.expanded ? 1.0 : 0.0
      Layout.fillWidth: true
      columns: 2
      rowSpacing: 8
      columnSpacing: 8

      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

      Repeater {
        model: fbCard.chordList
        Rectangle {
          id: chordBox
          required property var modelData
          Layout.fillWidth: true
          Layout.preferredHeight: 152
          implicitHeight: 152
          radius: 8
          scale: chordMouse.pressed ? 0.98 : 1.0
          color: chordMouse.pressed
            ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.22)
            : (chordMouse.containsMouse ? Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.11) : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.055))
          border.width: chordMouse.containsMouse ? 1.4 : 1
          border.color: chordMouse.pressed
            ? fbCard.secondaryAccentColor
            : (chordMouse.containsMouse ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.78) : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.14))

          Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
          Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

          Text {
            opacity: chordMouse.containsMouse ? 1.0 : 0.0
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.rightMargin: 8
            z: 2
            textFormat: Text.PlainText
            text: "\u25B6"
            color: fbCard.accentColor
            font.family: fbCard.fontFamily
            font.pixelSize: 10
            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
          }

          MouseArea {
            id: chordMouse
            anchors.fill: parent
            z: 3
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: fbCard.tooltipRequested(chordBox, "Click to strum " + String(chordBox.modelData.name || "chord"))
            onExited: fbCard.tooltipDismissed(chordBox)
            onClicked: fbCard.singleItemClicked(fbCard.cardData, chordBox.modelData)
          }

          Canvas {
            id: chordCanvas
            anchors.fill: parent
            property var chord: chordBox.modelData
            onChordChanged: requestPaint()
            onWidthChanged: requestPaint()
            Component.onCompleted: requestPaint()

            onPaint: {
              var ctx = getContext("2d")
              ctx.clearRect(0, 0, width, height)
              var c = chord
              if (!c || !c.frets || c.frets.length < 6) return

              var frets = c.frets
              var roots = (c.root && c.root.length !== undefined) ? c.root : []
              var barre = c.barre || null

              // Compute visible 4-fret window
              var minF = 99, maxF = 0
              for (var i = 0; i < 6; i++) {
                var fv = Number(frets[i])
                if (fv > 0) {
                  if (fv < minF) minF = fv
                  if (fv > maxF) maxF = fv
                }
              }
              var baseFret = 1
              if (maxF > 4 && minF < 99) {
                baseFret = minF
              }
              var numRows = Math.max(4, (maxF - baseFret) + 1)
              if (numRows > 7) numRows = 7

              // Chord name header clamped clear of top-right hover play icon
              var cName = String(c.name || "")
              ctx.font = "700 12.5px monospace"
              ctx.textAlign = "center"
              ctx.fillStyle = String(fbCard.textColor)
              var maxChordW = Math.max(48, width - 38)
              if (ctx.measureText(cName).width > maxChordW) {
                while (cName.length > 3 && ctx.measureText(cName + "..").width > maxChordW) {
                  cName = cName.slice(0, -1)
                }
                cName = cName + ".."
              }
              ctx.fillText(cName, width * 0.5, 18)

              // Balanced grid bounds so outer string dots never crowd the card edges
              var leftPad = baseFret > 1 ? 32 : 22
              var rightPad = 22
              var gridX = leftPad
              var gridW = Math.max(72, width - leftPad - rightPad)
              var gridY = 38
              var gridH = height - 60
              var strStep = gridW / 5.0
              var fretStep = gridH / numRows

              // Top nut (open position) OR fret number badge ("5fr")
              if (baseFret === 1) {
                ctx.fillStyle = "rgba(248,250,252,0.92)"
                ctx.fillRect(gridX - 1, gridY - 2, gridW + 2, 4)
              } else {
                ctx.font = "700 10px monospace"
                ctx.textAlign = "right"
                ctx.fillStyle = String(fbCard.accentColor)
                ctx.fillText(baseFret + "fr", gridX - 6, gridY + fretStep * 0.5 + 3)
                ctx.strokeStyle = "rgba(248,250,252,0.34)"
                ctx.lineWidth = 1.4
                ctx.beginPath()
                ctx.moveTo(gridX, gridY)
                ctx.lineTo(gridX + gridW, gridY)
                ctx.stroke()
              }

              // Horizontal fret wires
              ctx.strokeStyle = "rgba(248,250,252,0.22)"
              ctx.lineWidth = 1
              for (var r = 1; r <= numRows; r++) {
                var fy = gridY + r * fretStep
                ctx.beginPath()
                ctx.moveTo(gridX, fy)
                ctx.lineTo(gridX + gridW, fy)
                ctx.stroke()
              }

              // Vertical guitar strings (Low E thicker -> High e thinner)
              var sNames = ["E", "A", "D", "G", "B", "e"]
              for (var s = 0; s < 6; s++) {
                var sx = gridX + s * strStep
                ctx.strokeStyle = "rgba(248,250,252," + (0.48 - s * 0.04) + ")"
                ctx.lineWidth = 2.0 - s * 0.22
                ctx.beginPath()
                ctx.moveTo(sx, gridY)
                ctx.lineTo(sx, gridY + gridH)
                ctx.stroke()

                ctx.font = "600 9.5px monospace"
                ctx.textAlign = "center"
                ctx.fillStyle = "rgba(248,250,252,0.58)"
                ctx.fillText(sNames[s], sx, gridY + gridH + 14)
              }

              // Optional Barre bar
              if (barre && Number(barre.fret) >= baseFret) {
                var bRow = Number(barre.fret) - baseFret
                if (bRow >= 0 && bRow < numRows) {
                  var bx0 = gridX + Math.max(0, Number(barre.from)) * strStep
                  var bx1 = gridX + Math.min(5, Number(barre.to)) * strStep
                  var by = gridY + (bRow + 0.5) * fretStep
                  ctx.strokeStyle = "rgba(88,196,220,0.48)"
                  ctx.lineWidth = 13
                  ctx.lineCap = "round"
                  ctx.beginPath()
                  ctx.moveTo(bx0, by)
                  ctx.lineTo(bx1, by)
                  ctx.stroke()
                }
              }

              // Muted (x), Open (o), and Fretted Dots with fret numbers
              for (var si = 0; si < 6; si++) {
                var fval = Number(frets[si])
                var px = gridX + si * strStep
                if (fval < 0) {
                  ctx.font = "700 11px monospace"
                  ctx.textAlign = "center"
                  ctx.fillStyle = "rgba(244,63,94,0.90)"
                  ctx.fillText("\u00D7", px, gridY - 6)
                } else if (fval === 0) {
                  ctx.strokeStyle = String(fbCard.secondaryAccentColor)
                  ctx.lineWidth = 1.7
                  ctx.beginPath()
                  ctx.arc(px, gridY - 9, 4.2, 0, Math.PI * 2)
                  ctx.stroke()
                } else {
                  var rowIdx = fval - baseFret
                  if (rowIdx >= 0 && rowIdx < numRows) {
                    var py = gridY + (rowIdx + 0.5) * fretStep
                    var isRoot = false
                    for (var ri = 0; ri < roots.length; ri++) {
                      if (Number(roots[ri]) === si) { isRoot = true; break }
                    }
                    ctx.beginPath()
                    ctx.arc(px, py, 7.8, 0, Math.PI * 2)
                    ctx.fillStyle = isRoot ? String(fbCard.accentColor) : "#58C4DC"
                    ctx.fill()
                    ctx.strokeStyle = "rgba(9,13,22,0.88)"
                    ctx.lineWidth = 1.2
                    ctx.stroke()

                    ctx.font = "700 9.5px monospace"
                    ctx.textAlign = "center"
                    ctx.fillStyle = String(fbCard.surfaceColor)
                    ctx.fillText(String(fval), px, py + 3.2)
                  }
                }
              }
            }
          }
        }
      }
    }

    // =========================================================================
    // MODE B: HORIZONTAL BASS / GUITAR RIFF FRETBOARD + INTERACTIVE STEP STRIP
    // =========================================================================
    ColumnLayout {
      visible: opacity > 0.01 && !fbCard.isGuitarChords && fbCard.noteList.length > 0
      opacity: fbCard.expanded ? 1.0 : 0.0
      Layout.fillWidth: true
      spacing: 7

      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: fbCard.stringCount === 4 ? 112 : 138
        implicitHeight: fbCard.stringCount === 4 ? 112 : 138
        radius: 8
        color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.055)
        border.width: 1
        border.color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.14)

        Canvas {
          id: neckCanvas
          anchors.fill: parent
          property var notes: fbCard.noteList
          property int strCount: fbCard.stringCount
          property int activeStep: fbCard.hoveredStep
          onNotesChanged: requestPaint()
          onActiveStepChanged: requestPaint()
          onWidthChanged: requestPaint()
          Component.onCompleted: requestPaint()

          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var list = notes || []
            if (list.length === 0) return

            var minF = 99, maxF = 0
            for (var i = 0; i < list.length; i++) {
              var fv = Number(list[i].fret)
              if (fv < minF) minF = fv
              if (fv > maxF) maxF = fv
            }
            var startF = minF <= 2 ? 0 : Math.max(0, minF - 1)
            var endF = Math.max(startF + 7, maxF + 1)
            var cols = (endF - startF) + 1

            var leftPad = 26
            var rightPad = 14
            var topPad = 15
            var botPad = 24
            var neckX = leftPad
            var neckW = Math.max(120, width - leftPad - rightPad)
            var neckY = topPad
            var neckH = height - topPad - botPad
            var colW = neckW / cols
            var rowStep = strCount > 1 ? (neckH / (strCount - 1)) : neckH

            // Subtle fretboard backing
            ctx.fillStyle = "rgba(15,23,42,0.62)"
            ctx.fillRect(neckX, neckY - 4, neckW, neckH + 8)

            // Fret wires, inlay dots (3,5,7,9,12), and bottom fret numbers
            var inlays = [3, 5, 7, 9, 12, 15]
            for (var c = 0; c < cols; c++) {
              var fNum = startF + c
              var fx = neckX + (c + 1) * colW
              if (fNum === 0) {
                ctx.fillStyle = "rgba(248,250,252,0.88)"
                ctx.fillRect(fx - 2, neckY - 4, 3.5, neckH + 8)
              } else {
                ctx.strokeStyle = "rgba(248,250,252,0.22)"
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.moveTo(fx, neckY - 4)
                ctx.lineTo(fx, neckY + neckH + 4)
                ctx.stroke()
              }
              if (inlays.indexOf(fNum) !== -1) {
                ctx.fillStyle = "rgba(248,250,252,0.14)"
                ctx.beginPath()
                ctx.arc(neckX + (c + 0.5) * colW, neckY + neckH * 0.5, 4, 0, Math.PI * 2)
                ctx.fill()
              }
              var showFretTick = (cols <= 11) || fNum === 0 || fNum === startF || fNum === endF || inlays.indexOf(fNum) !== -1
              if (showFretTick) {
                ctx.font = "600 9px monospace"
                ctx.textAlign = "center"
                ctx.fillStyle = fNum === 0 ? String(fbCard.secondaryAccentColor) : "rgba(248,250,252,0.58)"
                ctx.fillText(String(fNum), neckX + (c + 0.5) * colW, height - 7)
              }
            }

            // Horizontal strings (TAB orientation: highest string on TOP, Low E on BOTTOM)
            var sLabels = strCount === 4 ? ["E", "A", "D", "G"] : ["E", "A", "D", "G", "B", "e"]
            for (var s = 0; s < strCount; s++) {
              var rowFromTop = (strCount - 1) - s
              var sy = neckY + rowFromTop * rowStep
              ctx.strokeStyle = "rgba(248,250,252," + (0.52 - s * 0.05) + ")"
              ctx.lineWidth = 2.4 - s * 0.30
              ctx.beginPath()
              ctx.moveTo(neckX, sy)
              ctx.lineTo(neckX + neckW, sy)
              ctx.stroke()

              ctx.font = "700 10px monospace"
              ctx.textAlign = "right"
              ctx.fillStyle = "rgba(248,250,252,0.78)"
              ctx.fillText(sLabels[s], neckX - 8, sy + 3.5)
            }

            // Plot every bass/riff note on its exact string & fret (with repeat counts & adaptive radius)
            var countsByPos = {}
            for (var ci = 0; ci < list.length; ci++) {
              var cObj = list[ci]
              var ck = Math.max(0, Math.min(strCount - 1, Number(cObj.string) || 0)) + ":" + (Number(cObj.fret) || 0)
              countsByPos[ck] = (countsByPos[ck] || 0) + 1
            }
            var drawnPos = {}
            var baseDotR = Math.min(8.5, Math.max(5.5, colW * 0.42))
            for (var ni = 0; ni < list.length; ni++) {
              var nObj = list[ni]
              var ns = Math.max(0, Math.min(strCount - 1, Number(nObj.string) || 0))
              var nf = Number(nObj.fret) || 0
              var posKey = ns + ":" + nf
              var isHi = (activeStep === ni)
              if (drawnPos[posKey] && !isHi) continue
              drawnPos[posKey] = true
              var colIdx = nf - startF
              if (colIdx < 0 || colIdx >= cols) continue
              var nx = neckX + (colIdx + 0.5) * colW
              var ny = neckY + ((strCount - 1) - ns) * rowStep
              var isRt = Boolean(nObj.root)
              var dotR = isHi ? Math.min(9.5, baseDotR + 1.0) : baseDotR

              if (isHi) {
                ctx.beginPath()
                ctx.arc(nx, ny, dotR + 3.5, 0, Math.PI * 2)
                ctx.fillStyle = "rgba(255,255,255,0.28)"
                ctx.fill()
              }

              ctx.beginPath()
              ctx.arc(nx, ny, dotR, 0, Math.PI * 2)
              ctx.fillStyle = isHi ? "#FFFFFF" : (isRt ? String(fbCard.accentColor) : String(fbCard.secondaryAccentColor))
              ctx.fill()
              ctx.strokeStyle = String(fbCard.surfaceColor)
              ctx.lineWidth = 1.2
              ctx.stroke()

              ctx.font = dotR < 7 ? "700 7px monospace" : "700 8.5px monospace"
              ctx.textAlign = "center"
              ctx.fillStyle = String(fbCard.surfaceColor)
              ctx.fillText(String(nObj.note || nf), nx, ny + 2.8)

              var repCount = countsByPos[posKey] || 1
              if (repCount > 1 && !isHi) {
                ctx.font = "700 7px monospace"
                ctx.textAlign = "left"
                ctx.fillStyle = "rgba(248,250,252,0.85)"
                ctx.fillText("x" + repCount, nx + dotR * 0.65, ny - dotR * 0.45)
              }
            }
          }
        }
      }

      // Interactive play-order sequence strip (hovering highlights exact fret on neck)
      Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
          model: fbCard.noteList
          Rectangle {
            id: stepPill
            required property var modelData
            required property int index
            readonly property var sNames: fbCard.stringCount === 4 ? ["E", "A", "D", "G"] : ["E", "A", "D", "G", "B", "e"]
            readonly property string sName: sNames[Math.max(0, Math.min(sNames.length - 1, Number(modelData.string) || 0))]
            readonly property bool isHi: fbCard.hoveredStep === index
            implicitWidth: stepTxt.implicitWidth + 14
            height: 22
            radius: 6
            scale: stepMouse.pressed ? 0.96 : 1.0
            color: isHi
              ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.34)
              : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.08)
            border.width: 1
            border.color: isHi
              ? fbCard.accentColor
              : Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, modelData.root ? 0.45 : 0.22)

            Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

            Text {
              id: stepTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: (stepPill.index + 1) + ". " + stepPill.sName + String(stepPill.modelData.fret) + " (" + String(stepPill.modelData.note || "") + ")"
              color: stepPill.isHi ? "#FFFFFF" : (stepPill.modelData.root ? fbCard.accentColor : fbCard.secondaryAccentColor)
              font.family: fbCard.fontFamily
              font.pixelSize: 10
              font.bold: true
            }

            MouseArea {
              id: stepMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: {
                fbCard.hoveredStep = stepPill.index
                fbCard.tooltipRequested(stepPill, "Click to pluck " + stepPill.sName + String(stepPill.modelData.fret) + " (" + String(stepPill.modelData.note || "") + ")")
              }
              onExited: {
                if (fbCard.hoveredStep === stepPill.index) fbCard.hoveredStep = -1
                fbCard.tooltipDismissed(stepPill)
              }
              onClicked: fbCard.singleItemClicked(fbCard.cardData, stepPill.modelData)
            }
          }
        }
      }
    }
  }

  // Apple-style Floating Popover Menu for Rhythm / Groove Selection
  Rectangle {
    id: rhythmMenu
    z: 60
    visible: opacity > 0.01
    opacity: fbCard.rhythmMenuOpen ? 1.0 : 0.0
    scale: fbCard.rhythmMenuOpen ? 1.0 : 0.96
    transformOrigin: Item.TopRight
    width: 176
    height: rhythmMenuCol.implicitHeight + 10
    x: Math.max(10, Math.min(fbCard.width - width - 10, controlsFlow.x + rhythmTrigger.x + rhythmTrigger.width - width))
    y: fbCard.rhythmMenuOpen ? (controlsFlow.y + rhythmTrigger.y + rhythmTrigger.height + 14) : (controlsFlow.y + rhythmTrigger.y + rhythmTrigger.height + 8)
    radius: 9
    color: Qt.rgba(fbCard.surfaceColor.r, fbCard.surfaceColor.g, fbCard.surfaceColor.b, 0.98)
    border.width: 1
    border.color: Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.52)

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    ColumnLayout {
      id: rhythmMenuCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: 5
      spacing: 2

      Repeater {
        model: fbCard.activeRhythmOptions

        Rectangle {
          id: rhyOpt
          required property var modelData
          readonly property bool isCurrent: fbCard.activeRhythm === modelData.id
          Layout.fillWidth: true
          height: 30
          radius: 6
          color: isCurrent
            ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.22)
            : (rhyOptMouse.containsMouse ? Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.11) : "transparent")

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
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: String(rhyOpt.modelData.label || "")
                color: rhyOpt.isCurrent ? fbCard.accentColor : fbCard.textColor
                font.family: fbCard.fontFamily
                font.pixelSize: 10
                font.bold: true
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: String(rhyOpt.modelData.hint || "")
                color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.62)
                font.family: fbCard.fontFamily
                font.pixelSize: 8
              }
            }

            Text {
              visible: rhyOpt.isCurrent
              textFormat: Text.PlainText
              text: "\u2713"
              color: fbCard.accentColor
              font.family: fbCard.fontFamily
              font.pixelSize: 11
              font.bold: true
            }
          }

          MouseArea {
            id: rhyOptMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: fbCard.selectRhythm(rhyOpt.modelData.id)
          }
        }
      }
    }
  }
}
