import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ColumnLayout {
  id: root
  required property var panelRoot
  required property string label
  required property string ctrlKey
  required property int currentValue
  required property int minVal
  required property int maxVal
  property int stepVal: 1
  property string prefix: ""

  spacing: Style.space(2)
  Layout.fillWidth: true

  RowLayout {
    Layout.fillWidth: true

    Text {
      textFormat: Text.PlainText
      text: root.label
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      color: Commons.Color.foreground
      Layout.fillWidth: true
    }

    Text {
      textFormat: Text.PlainText
      text: root.prefix + String(root.currentValue)
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      font.bold: true
      color: Commons.Color.accent
    }
  }

  PanelSlider {
    bar: root.panelRoot.bar
    Layout.fillWidth: true
    minimum: root.minVal
    maximum: root.maxVal
    step: root.stepVal
    integer: true
    value: root.currentValue
    onMoved: function(v) {
      root.panelRoot.activePreset = "custom"
      root.panelRoot.setControl(root.ctrlKey, v)
    }
  }
}
