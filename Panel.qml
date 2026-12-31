import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.aniket1995.lenovo-webcam"
  ipcTarget: "io.github.aniket1995.lenovo-webcam"

  // Bar slot dimensions
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Hardware state
  property bool connected: false
  property bool isCameraOn: false
  property string devNode: ""
  property string camName: "Lenovo FHD Webcam"
  property int brightnessVal: 8
  property int contrastVal: 32
  property int gammaVal: 135
  property int gainVal: 8
  property int backlightVal: 4
  property string activePreset: "balanced"
  property bool isCalibrating: false
  property var pendingControls: ({})
  property var pendingAction: null
  property string runningAction: ""

  readonly property string binScript: Qt.resolvedUrl("bin/webcam-ctl").toString().replace(/^file:\/\//, "")

  function handleStatus(rawText) {
    var data = Model.parseStatus(rawText)
    if (!data) return
    root.connected = data.connected === true
    root.isCameraOn = data.enabled === true && root.connected
    root.devNode = data.device ? String(data.device) : ""
    if (data.name) root.camName = String(data.name)
    root.brightnessVal = Number(data.brightness) || 0
    root.contrastVal = Number(data.contrast) || 32
    root.gammaVal = Number(data.gamma) || 106
    root.gainVal = Number(data.gain) || 0
    root.backlightVal = Number(data.backlight_compensation) || 0
  }

  function hasPendingWork() {
    return controlDebounceTimer.running || Object.keys(root.pendingControls).length > 0 || root.pendingAction !== null
  }

  function fetchStatus() {
    if (!statusProc.running && !actionProc.running && !root.hasPendingWork()) {
      statusProc.running = true
    }
  }

  function enqueueAction(args) {
    root.pendingAction = args
    if (!actionProc.running) {
      dispatchNext()
    }
  }

  function dispatchNext() {
    if (actionProc.running) return
    if (root.pendingAction) {
      var act = root.pendingAction
      root.pendingAction = null
      root.runningAction = act[0]
      actionProc.command = [root.binScript].concat(act)
      actionProc.running = true
      return
    }
    if (controlDebounceTimer.running) return
    var keys = Object.keys(root.pendingControls)
    if (keys.length > 0) {
      var ctrl = keys[0]
      var val = root.pendingControls[ctrl]
      var next = Object.assign({}, root.pendingControls)
      delete next[ctrl]
      root.pendingControls = next
      root.runningAction = "set"
      actionProc.command = [root.binScript, "set", ctrl, String(val)]
      actionProc.running = true
    }
  }

  function togglePower() {
    root.enqueueAction(["toggle"])
  }

  function setControl(ctrl, val) {
    var rounded = Math.round(val)
    if (ctrl === "brightness") root.brightnessVal = rounded
    else if (ctrl === "contrast") root.contrastVal = rounded
    else if (ctrl === "gamma") root.gammaVal = rounded
    else if (ctrl === "gain") root.gainVal = rounded
    else if (ctrl === "backlight_compensation") root.backlightVal = rounded
    var next = Object.assign({}, root.pendingControls)
    next[ctrl] = rounded
    root.pendingControls = next
    controlDebounceTimer.restart()
  }

  function applyPreset(presetName) {
    root.activePreset = presetName
    root.pendingControls = ({})
    controlDebounceTimer.stop()
    root.enqueueAction(["preset", presetName])
  }

  function runAutoTune() {
    root.isCalibrating = true
    root.activePreset = "custom"
    root.pendingControls = ({})
    controlDebounceTimer.stop()
    root.enqueueAction(["autotune"])
  }

  Timer {
    id: controlDebounceTimer
    interval: 60
    repeat: false
    onTriggered: root.dispatchNext()
  }

  Process {
    id: actionProc
    command: [root.binScript, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        // Defer applying status if more actions/drags are queued so UI stays responsive.
        if (!root.hasPendingWork()) {
          root.handleStatus(text)
        }
        if (root.runningAction === "autotune") {
          root.isCalibrating = false
        }
      }
    }
    onExited: {
      if (root.runningAction === "autotune") {
        root.isCalibrating = false
      }
      root.runningAction = ""
      root.dispatchNext()
    }
  }

  Process {
    id: statusProc
    command: [root.binScript, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        // Ignore stale in-flight poll responses once a user edit or action is pending/running.
        if (!actionProc.running && !root.hasPendingWork()) {
          root.handleStatus(text)
        }
      }
    }
  }

  Timer {
    id: pollTimer
    interval: root.opened ? 2000 : 8000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.fetchStatus()
  }

  onOpenedChanged: {
    if (root.opened) {
      root.fetchStatus()
    }
  }

  // ---------- Status Bar Button ----------
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.iconSlot
    tooltipText: root.isCameraOn ? (root.camName + " (Active)") : (root.connected ? "Webcam Powered OFF (Privacy Mode)" : "Webcam Disconnected")

    iconComponent: Component {
      Item {
        anchors.fill: parent

        Image {
          id: camIcon
          anchors.centerIn: parent
          width: Style.space(16)
          height: Style.space(16)
          sourceSize.width: Style.space(32)
          sourceSize.height: Style.space(32)
          source: Qt.resolvedUrl("assets/camera.svg")
          fillMode: Image.PreserveAspectFit
          smooth: true
          mipmap: true
          opacity: root.isCameraOn ? 1.0 : 0.4
        }

        Rectangle {
          visible: root.connected
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(1)
          anchors.horizontalCenter: parent.horizontalCenter
          width: Style.space(8)
          height: Style.space(2)
          radius: 1
          color: root.isCameraOn ? Commons.Color.accent : Commons.Color.urgent
        }
      }
    }

    onPressed: function(b) {
      if (b === Qt.RightButton) {
        root.applyPreset("balanced")
      } else {
        root.toggle()
      }
    }
  }

  // ---------- Popup Panel ----------
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(350))
    contentHeight: panel.fittedContentHeight(contentCol.implicitHeight + Style.space(24))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(12)
        spacing: Style.space(12)

        // 1. Header with Camera Name and Interactive Power Toggle Pill
        RowLayout {
          width: parent.width

          ColumnLayout {
            spacing: Style.space(2)
            Layout.fillWidth: true

            Text {
              textFormat: Text.PlainText
              text: "Webcam Studio"
              font.family: Style.font.family
              font.pixelSize: Style.font.title
              font.bold: true
              color: Commons.Color.foreground
            }

            Text {
              textFormat: Text.PlainText
              text: root.devNode ? (root.camName + " (" + root.devNode + ")") : root.camName
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              color: "#ffffff"
              elide: Text.ElideRight
              Layout.maximumWidth: Style.space(200)
            }
          }

          // Interactive Camera Power Toggle Pill
          Rectangle {
            width: statusRow.implicitWidth + Style.space(18)
            height: Style.space(24)
            radius: Style.space(12)
            color: root.isCameraOn
              ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.18)
              : Qt.rgba(Commons.Color.urgent.r, Commons.Color.urgent.g, Commons.Color.urgent.b, 0.18)
            border.width: 1
            border.color: root.isCameraOn ? Commons.Color.accent : Commons.Color.urgent

            Row {
              id: statusRow
              anchors.centerIn: parent
              spacing: Style.space(6)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(6)
                height: Style.space(6)
                radius: 3
                color: root.isCameraOn ? Commons.Color.accent : Commons.Color.urgent
              }

              Text {
                textFormat: Text.PlainText
                text: root.isCameraOn ? "Camera ON" : "Camera OFF"
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
                color: root.isCameraOn ? Commons.Color.accent : Commons.Color.urgent
              }
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.togglePower()
            }
          }
        }

        // 2. Auto-Calibrate Action Button
        Button {
          width: parent.width
          bordered: true
          background: root.isCalibrating
            ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.28)
            : Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.12)
          foreground: Commons.Color.accent
          text: root.isCalibrating ? "Analyzing Exposure..." : "Auto-Calibrate Exposure"
          iconText: "\uf030"
          enabled: root.isCameraOn
          opacity: root.isCameraOn ? 1.0 : 0.4
          onClicked: root.runAutoTune()
        }

        PanelSeparator { width: parent.width }

        // 3. One-Click Presets Grid
        ColumnLayout {
          width: parent.width
          spacing: Style.space(6)
          enabled: root.isCameraOn
          opacity: root.isCameraOn ? 1.0 : 0.4

          Text {
            textFormat: Text.PlainText
            text: "Lighting Presets"
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            color: "#ffffff"
          }

          GridLayout {
            columns: 2
            rowSpacing: Style.space(6)
            columnSpacing: Style.space(6)
            Layout.fillWidth: true

            Button {
              Layout.fillWidth: true
              bordered: true
              text: "Balanced (Middle)"
              active: root.activePreset === "balanced"
              foreground: active ? Commons.Color.accent : Commons.Color.foreground
              background: active
                ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)
                : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.06)
              onClicked: root.applyPreset("balanced")
            }

            Button {
              Layout.fillWidth: true
              bordered: true
              text: "Daylight (Backlit)"
              active: root.activePreset === "daylight"
              foreground: active ? Commons.Color.accent : Commons.Color.foreground
              background: active
                ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)
                : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.06)
              onClicked: root.applyPreset("daylight")
            }

            Button {
              Layout.fillWidth: true
              bordered: true
              text: "Night (Low Light)"
              active: root.activePreset === "night"
              foreground: active ? Commons.Color.accent : Commons.Color.foreground
              background: active
                ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)
                : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.06)
              onClicked: root.applyPreset("night")
            }

            Button {
              Layout.fillWidth: true
              bordered: true
              text: "Factory Reset"
              active: root.activePreset === "reset"
              foreground: active ? Commons.Color.accent : Commons.Color.foreground
              background: active
                ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)
                : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.06)
              onClicked: root.applyPreset("reset")
            }
          }
        }

        PanelSeparator { width: parent.width }

        // 4. Fine-Tuning Sliders Section
        ColumnLayout {
          width: parent.width
          spacing: Style.space(8)
          enabled: root.isCameraOn
          opacity: root.isCameraOn ? 1.0 : 0.4

          Text {
            textFormat: Text.PlainText
            text: "Hardware Controls"
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            color: "#ffffff"
          }

          WebcamSliderRow {
            panelRoot: root
            label: "Backlight Compensation"
            ctrlKey: "backlight_compensation"
            currentValue: root.backlightVal
            minVal: 0
            maxVal: 6
          }

          WebcamSliderRow {
            panelRoot: root
            label: "Gamma (Shadow Midtones)"
            ctrlKey: "gamma"
            currentValue: root.gammaVal
            minVal: 72
            maxVal: 260
            stepVal: 2
          }

          WebcamSliderRow {
            panelRoot: root
            label: "Brightness"
            ctrlKey: "brightness"
            currentValue: root.brightnessVal
            minVal: -40
            maxVal: 40
            prefix: root.brightnessVal > 0 ? "+" : ""
          }

          WebcamSliderRow {
            panelRoot: root
            label: "Gain (Sensor Boost)"
            ctrlKey: "gain"
            currentValue: root.gainVal
            minVal: 0
            maxVal: 60
          }

          WebcamSliderRow {
            panelRoot: root
            label: "Contrast"
            ctrlKey: "contrast"
            currentValue: root.contrastVal
            minVal: 10
            maxVal: 55
          }
        }
      }
    }
  }
}
