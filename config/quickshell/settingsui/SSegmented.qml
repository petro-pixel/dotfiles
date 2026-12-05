// Група з'єднаних кнопок M3 Expressive: вибрана — primary і повністю кругла, решта — тональні з малими
// внутрішніми кутами; натиснута трохи розширюється. model: [[підпис, значення, іконка], …]
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

RowLayout {
    id: root
    property var model: []
    property var value
    signal activated(var value)
    spacing: 3
    Repeater {
        model: root.model
        delegate: Rectangle {
            id: seg
            required property var modelData
            required property int index
            readonly property bool sel: modelData[1] === root.value
            readonly property bool first: index === 0
            readonly property bool last: index === root.model.length - 1
            Layout.fillWidth: true
            Layout.preferredWidth: (sm.pressed ? 1.12 : 1) * 100
            Behavior on Layout.preferredWidth { SpringFast {} }
            implicitHeight: 52
            readonly property real big: height / 2
            readonly property real small: sel ? big : 8
            topLeftRadius: first || sel ? big : small; bottomLeftRadius: topLeftRadius
            topRightRadius: last || sel ? big : small; bottomRightRadius: topRightRadius
            Behavior on topLeftRadius { SpringFast {} }
            Behavior on topRightRadius { SpringFast {} }
            Behavior on bottomLeftRadius { SpringFast {} }
            Behavior on bottomRightRadius { SpringFast {} }
            color: sel ? Theme.primary : Theme.surfaceContainerHigh
            Behavior on color { ColorAnimation { duration: Theme.effDefault } }
            Rectangle {
                anchors.fill: parent
                topLeftRadius: seg.topLeftRadius; topRightRadius: seg.topRightRadius
                bottomLeftRadius: seg.bottomLeftRadius; bottomRightRadius: seg.bottomRightRadius
                color: seg.sel ? Theme.primaryFg : Theme.surfaceFg
                opacity: sm.pressed ? 0.12 : sm.containsMouse ? 0.08 : 0
            }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Symbol { visible: (seg.modelData[2] ?? "") !== ""; name: seg.modelData[2] ?? ""; size: 20; fill: seg.sel ? 1 : 0
                         color: seg.sel ? Theme.primaryFg : Theme.surfaceFg }
                Text {
                    text: seg.modelData[0]
                    color: seg.sel ? Theme.primaryFg : Theme.surfaceFg
                    font: Qt.font({ family: Theme.font, pixelSize: 14, weight: seg.sel ? Font.Bold : Font.Medium })
                }
            }
            MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (!seg.sel) { root.value = seg.modelData[1]; root.activated(seg.modelData[1]) } }
        }
    }
}
