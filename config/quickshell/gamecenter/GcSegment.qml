// Сегментований перемикач Material 3: [["ключ", "Підпис"], …]
import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    id: seg
    property var options: []
    property var current
    signal picked(var key)
    Layout.fillWidth: true
    spacing: 4
    Repeater {
        model: seg.options
        Rectangle {
            required property var modelData
            required property int index
            readonly property bool on: modelData[0] === seg.current
            Layout.fillWidth: true
            implicitHeight: 34
            topLeftRadius: index === 0 ? 17 : 6; bottomLeftRadius: topLeftRadius
            topRightRadius: index === seg.options.length - 1 ? 17 : 6; bottomRightRadius: topRightRadius
            color: on ? Theme.secondaryContainer : ma.containsMouse ? Theme.surfaceContainerHighest : Theme.alpha(Theme.surfaceContainerHighest, 0.55)
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            Text {
                anchors.centerIn: parent
                text: (parent.on ? "✓ " : "") + parent.modelData[1]
                color: parent.on ? Theme.secondaryContainerFg : Theme.surfaceFg
                font.family: Theme.font; font.pixelSize: 12; font.weight: parent.on ? Font.Bold : Font.Medium
            }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: seg.picked(parent.modelData[0]) }
        }
    }
}
