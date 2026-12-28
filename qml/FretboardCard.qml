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
  readonly property var guitarRhythms: ["8ths", "strum", "sync", "arp"]
  readonly property var bassRhythms: ["groove", "8ths", "step"]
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

  Layout.fillWidth: true
  Layout.topMargin: 5
  Layout.preferredHeight: fbCol.implicitHeight + 16
  implicitHeight: fbCol.implicitHeight + 16
  radius: 8
  color: Qt.rgba(surfaceColor.r, surfaceColor.g, surfaceColor.b, 0.72)
  border.width: 1
  border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.42)

  ColumnLayout {
    id: fbCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 7
    spacing: 6

    // Header Row: Accent Dot + Title + Rhythm Pill + Play/Stop + Collapse
    RowLayout {
      Layout.fillWidth: true
      spacing: 6

      Rectangle {
        width: 7
        height: 7
        radius: 4
        color: fbCard.accentColor
      }

      Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: String((fbCard.cardData && fbCard.cardData.title) ? fbCard.cardData.title : (fbCard.isGuitarChords ? "Guitar Chords" : "Bass Line"))
        color: fbCard.accentColor
        font.family: fbCard.fontFamily
        font.pixelSize: fbCard.captionFontSize
        font.bold: true
      }

      // Interactive Rhythm Groove Cycle Pill
      Rectangle {
        implicitWidth: rhyTxt.implicitWidth + 10
        height: 20
        radius: 5
        color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, rhyMouse.containsMouse ? 0.16 : 0.08)
        border.width: 1
        border.color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.16)
        Text {
          id: rhyTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: (fbCard.cardData && fbCard.cardData.bpm ? (Math.round(Number(fbCard.cardData.bpm)) + " · ") : "") + fbCard.rhythmLabel
          color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.80)
          font.family: fbCard.fontFamily
          font.pixelSize: 9
          font.bold: true
        }
        MouseArea {
          id: rhyMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: fbCard.tooltipRequested(parent, "Preview rhythm (" + fbCard.rhythmLabel + ") — click to cycle groove")
          onExited: fbCard.tooltipDismissed(parent)
          onClicked: {
            var list = fbCard.isGuitarChords ? fbCard.guitarRhythms : fbCard.bassRhythms
            var idx = list.indexOf(fbCard.activeRhythm)
            fbCard.activeRhythm = list[(idx + 1) % list.length]
            fbCard.rhythmChanged(fbCard.activeRhythm)
            if (fbCard.isPlaying) {
              fbCard.stopRequested(fbCard.cardData)
              fbCard.playRequested(fbCard.cardData, fbCard.activeRhythm)
            }
          }
        }
      }

      // Sonic Preview Play / Stop Button
      Rectangle {
        implicitWidth: playTxt.implicitWidth + 14
        height: 20
        radius: 5
        color: fbCard.isPlaying
          ? Qt.rgba(fbCard.secondaryAccentColor.r, fbCard.secondaryAccentColor.g, fbCard.secondaryAccentColor.b, 0.28)
          : Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, playMouse.containsMouse ? 0.30 : 0.18)
        border.width: 1
        border.color: fbCard.isPlaying ? fbCard.secondaryAccentColor : fbCard.accentColor

        Text {
          id: playTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: fbCard.isPlaying ? "\u25A0 Stop" : "\u25B6 Play"
          color: fbCard.isPlaying ? fbCard.secondaryAccentColor : fbCard.accentColor
          font.family: fbCard.fontFamily
          font.pixelSize: 9
          font.bold: true
        }
        MouseArea {
          id: playMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: fbCard.tooltipRequested(parent, fbCard.isPlaying ? "Stop audio preview" : ("Play " + (fbCard.isGuitarChords ? "guitar chords" : "bass line") + " in " + fbCard.rhythmLabel + " groove"))
          onExited: fbCard.tooltipDismissed(parent)
          onClicked: {
            if (fbCard.isPlaying) fbCard.stopRequested(fbCard.cardData)
            else fbCard.playRequested(fbCard.cardData, fbCard.activeRhythm)
          }
        }
      }

      // Collapse / Expand Toggle Button
      Rectangle {
        width: 20
        height: 20
        radius: 5
        color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, foldMouse.containsMouse ? 0.16 : 0.07)
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: fbCard.expanded ? "\u25BE" : "\u25B8"
          color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.72)
          font.family: fbCard.fontFamily
          font.pixelSize: 11
        }
        MouseArea {
          id: foldMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: fbCard.tooltipRequested(parent, fbCard.expanded ? "Collapse fretboard diagram" : "Expand fretboard diagram")
          onExited: fbCard.tooltipDismissed(parent)
          onClicked: fbCard.expanded = !fbCard.expanded
        }
      }
    }

    // =========================================================================
    // MODE A: GUITAR CHORD BOXES (2-column fret-numbered diagrams)
    // =========================================================================
    GridLayout {
      visible: fbCard.expanded && fbCard.isGuitarChords && fbCard.chordList.length > 0
      Layout.fillWidth: true
      columns: 2
      rowSpacing: 6
      columnSpacing: 6

      Repeater {
        model: fbCard.chordList
        Rectangle {
          id: chordBox
          required property var modelData
          Layout.fillWidth: true
          Layout.preferredHeight: 146
          implicitHeight: 146
          radius: 7
          color: chordMouse.pressed
            ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.22)
            : (chordMouse.containsMouse ? Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.11) : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.06))
          border.width: chordMouse.containsMouse ? 1.4 : 1
          border.color: chordMouse.pressed
            ? fbCard.secondaryAccentColor
            : (chordMouse.containsMouse ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.72) : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.14))

          Behavior on color { ColorAnimation { duration: 90 } }

          Text {
            visible: chordMouse.containsMouse
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 5
            anchors.rightMargin: 7
            z: 2
            textFormat: Text.PlainText
            text: "\u25B6"
            color: fbCard.accentColor
            font.family: fbCard.fontFamily
            font.pixelSize: 10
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
              if (numRows > 5) numRows = 5

              // Chord name header
              ctx.font = "700 13px monospace"
              ctx.textAlign = "center"
              ctx.fillStyle = String(fbCard.textColor)
              ctx.fillText(String(c.name || ""), width * 0.5, 17)

              // Grid bounds
              var leftPad = baseFret > 1 ? 30 : 20
              var rightPad = 16
              var gridX = leftPad
              var gridW = Math.max(72, width - leftPad - rightPad)
              var gridY = 36
              var gridH = height - 56
              var strStep = gridW / 5.0
              var fretStep = gridH / numRows

              // Top nut (open position) OR fret number badge ("5fr")
              if (baseFret === 1) {
                ctx.fillStyle = "rgba(248,250,252,0.88)"
                ctx.fillRect(gridX - 1, gridY - 2, gridW + 2, 4)
              } else {
                ctx.font = "700 10px monospace"
                ctx.textAlign = "right"
                ctx.fillStyle = String(fbCard.accentColor)
                ctx.fillText(baseFret + "fr", gridX - 6, gridY + fretStep * 0.5 + 3)
                ctx.strokeStyle = "rgba(248,250,252,0.30)"
                ctx.lineWidth = 1.4
                ctx.beginPath()
                ctx.moveTo(gridX, gridY)
                ctx.lineTo(gridX + gridW, gridY)
                ctx.stroke()
              }

              // Horizontal fret wires
              ctx.strokeStyle = "rgba(248,250,252,0.20)"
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
                ctx.strokeStyle = "rgba(248,250,252," + (0.44 - s * 0.04) + ")"
                ctx.lineWidth = 2.0 - s * 0.22
                ctx.beginPath()
                ctx.moveTo(sx, gridY)
                ctx.lineTo(sx, gridY + gridH)
                ctx.stroke()

                ctx.font = "600 9px monospace"
                ctx.textAlign = "center"
                ctx.fillStyle = "rgba(248,250,252,0.42)"
                ctx.fillText(sNames[s], sx, gridY + gridH + 13)
              }

              // Optional Barre bar
              if (barre && Number(barre.fret) >= baseFret) {
                var bRow = Number(barre.fret) - baseFret
                if (bRow >= 0 && bRow < numRows) {
                  var bx0 = gridX + Math.max(0, Number(barre.from)) * strStep
                  var bx1 = gridX + Math.min(5, Number(barre.to)) * strStep
                  var by = gridY + (bRow + 0.5) * fretStep
                  ctx.strokeStyle = "rgba(88,196,220,0.45)"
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
                  ctx.fillStyle = "rgba(244,63,94,0.85)"
                  ctx.fillText("\u00D7", px, gridY - 6)
                } else if (fval === 0) {
                  ctx.strokeStyle = String(fbCard.secondaryAccentColor)
                  ctx.lineWidth = 1.6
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
                    ctx.arc(px, py, 8.2, 0, Math.PI * 2)
                    ctx.fillStyle = isRoot ? String(fbCard.accentColor) : "#58C4DC"
                    ctx.fill()
                    ctx.strokeStyle = "rgba(9,13,22,0.85)"
                    ctx.lineWidth = 1.2
                    ctx.stroke()

                    ctx.font = "700 9.5px monospace"
                    ctx.textAlign = "center"
                    ctx.fillStyle = String(fbCard.surfaceColor)
                    ctx.fillText(String(fval), px, py + 3.3)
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
      visible: fbCard.expanded && !fbCard.isGuitarChords && fbCard.noteList.length > 0
      Layout.fillWidth: true
      spacing: 5

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: fbCard.stringCount === 4 ? 106 : 132
        implicitHeight: fbCard.stringCount === 4 ? 106 : 132
        radius: 7
        color: Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.05)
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

            var leftPad = 24
            var rightPad = 12
            var topPad = 14
            var botPad = 22
            var neckX = leftPad
            var neckW = Math.max(120, width - leftPad - rightPad)
            var neckY = topPad
            var neckH = height - topPad - botPad
            var colW = neckW / cols
            var rowStep = strCount > 1 ? (neckH / (strCount - 1)) : neckH

            // Subtle fretboard backing
            ctx.fillStyle = "rgba(15,23,42,0.55)"
            ctx.fillRect(neckX, neckY - 4, neckW, neckH + 8)

            // Fret wires, inlay dots (3,5,7,9,12), and bottom fret numbers
            var inlays = [3, 5, 7, 9, 12, 15]
            for (var c = 0; c < cols; c++) {
              var fNum = startF + c
              var fx = neckX + (c + 1) * colW
              if (fNum === 0) {
                ctx.fillStyle = "rgba(248,250,252,0.82)"
                ctx.fillRect(fx - 2, neckY - 4, 3.5, neckH + 8)
              } else {
                ctx.strokeStyle = "rgba(248,250,252,0.20)"
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.moveTo(fx, neckY - 4)
                ctx.lineTo(fx, neckY + neckH + 4)
                ctx.stroke()
              }
              if (inlays.indexOf(fNum) !== -1) {
                ctx.fillStyle = "rgba(248,250,252,0.12)"
                ctx.beginPath()
                ctx.arc(neckX + (c + 0.5) * colW, neckY + neckH * 0.5, 4, 0, Math.PI * 2)
                ctx.fill()
              }
              ctx.font = "600 8.5px monospace"
              ctx.textAlign = "center"
              ctx.fillStyle = fNum === 0 ? String(fbCard.secondaryAccentColor) : "rgba(248,250,252,0.45)"
              ctx.fillText(String(fNum), neckX + (c + 0.5) * colW, height - 6)
            }

            // Horizontal strings (TAB orientation: highest string on TOP, Low E on BOTTOM)
            var sLabels = strCount === 4 ? ["E", "A", "D", "G"] : ["E", "A", "D", "G", "B", "e"]
            for (var s = 0; s < strCount; s++) {
              var rowFromTop = (strCount - 1) - s
              var sy = neckY + rowFromTop * rowStep
              ctx.strokeStyle = "rgba(248,250,252," + (0.48 - s * 0.05) + ")"
              ctx.lineWidth = 2.4 - s * 0.30
              ctx.beginPath()
              ctx.moveTo(neckX, sy)
              ctx.lineTo(neckX + neckW, sy)
              ctx.stroke()

              ctx.font = "700 10px monospace"
              ctx.textAlign = "right"
              ctx.fillStyle = "rgba(248,250,252,0.68)"
              ctx.fillText(sLabels[s], neckX - 7, sy + 3.5)
            }

            // Plot every bass/riff note on its exact string & fret
            for (var ni = 0; ni < list.length; ni++) {
              var nObj = list[ni]
              var ns = Math.max(0, Math.min(strCount - 1, Number(nObj.string) || 0))
              var nf = Number(nObj.fret) || 0
              var colIdx = nf - startF
              if (colIdx < 0 || colIdx >= cols) continue
              var nx = neckX + (colIdx + 0.5) * colW
              var ny = neckY + ((strCount - 1) - ns) * rowStep
              var isHi = (activeStep === ni)
              var isRt = Boolean(nObj.root)

              if (isHi) {
                ctx.beginPath()
                ctx.arc(nx, ny, 12.5, 0, Math.PI * 2)
                ctx.fillStyle = "rgba(255,255,255,0.28)"
                ctx.fill()
              }

              ctx.beginPath()
              ctx.arc(nx, ny, isHi ? 9.5 : 8.5, 0, Math.PI * 2)
              ctx.fillStyle = isHi ? "#FFFFFF" : (isRt ? String(fbCard.accentColor) : String(fbCard.secondaryAccentColor))
              ctx.fill()
              ctx.strokeStyle = String(fbCard.surfaceColor)
              ctx.lineWidth = 1.2
              ctx.stroke()

              ctx.font = "700 8.5px monospace"
              ctx.textAlign = "center"
              ctx.fillStyle = String(fbCard.surfaceColor)
              ctx.fillText(String(nObj.note || nf), nx, ny + 3)
            }
          }
        }
      }

      // Interactive play-order sequence strip (hovering highlights exact fret on neck)
      Flow {
        Layout.fillWidth: true
        spacing: 4

        Repeater {
          model: fbCard.noteList
          Rectangle {
            id: stepPill
            required property var modelData
            required property int index
            readonly property var sNames: fbCard.stringCount === 4 ? ["E", "A", "D", "G"] : ["E", "A", "D", "G", "B", "e"]
            readonly property string sName: sNames[Math.max(0, Math.min(sNames.length - 1, Number(modelData.string) || 0))]
            readonly property bool isHi: fbCard.hoveredStep === index
            implicitWidth: stepTxt.implicitWidth + 12
            height: 20
            radius: 5
            color: isHi
              ? Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, 0.34)
              : Qt.rgba(fbCard.textColor.r, fbCard.textColor.g, fbCard.textColor.b, 0.08)
            border.width: 1
            border.color: isHi
              ? fbCard.accentColor
              : Qt.rgba(fbCard.accentColor.r, fbCard.accentColor.g, fbCard.accentColor.b, modelData.root ? 0.42 : 0.18)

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
}
