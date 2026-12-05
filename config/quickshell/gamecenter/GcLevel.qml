// Рядок «назва — шкала — значення». good: повна шкала — це добре (батарея).
import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    id: r
    property string label: ""
    property real value: 0
    property string text: ""
    property bool good: false
    Layout.fillWidth: true
    spacing: 10
    readonly property color barColor: good ? (value < 0.6 ? Theme.error : Theme.primary)
                                     : (value > 0.85 ? Theme.error : value > 0.7 ? Theme.tertiary : Theme.primary)
    Text { Layout.preferredWidth: 78; text: r.label; color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight }
    Item {
        Layout.fillWidth: true
        implicitHeight: 8
        Rectangle { anchors.fill: parent; radius: 4; color: Theme.surfaceContainerHighest }
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, r.value)); height: parent.height; radius: 4; color: r.barColor
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        }
    }
    Text { Layout.preferredWidth: 120; horizontalAlignment: Text.AlignRight; text: r.text; color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 12 }
}
