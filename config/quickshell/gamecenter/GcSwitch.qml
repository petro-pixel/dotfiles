// Рядок із вимикачем Material 3.
import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    id: row
    property string text: ""
    property bool checked: false
    signal toggled(bool v)
    Layout.fillWidth: true
    Text { Layout.fillWidth: true; text: row.text; color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 13 }
    Rectangle {
        implicitWidth: 52; implicitHeight: 30; radius: 15
        color: row.checked ? Theme.primary : Theme.surfaceContainerHighest
        border.width: row.checked ? 0 : 2
        border.color: Theme.outline
        Behavior on color { ColorAnimation { duration: Theme.anim } }
        Rectangle {
            width: row.checked ? 22 : 16; height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: row.checked ? parent.width - width - 4 : 7
            color: row.checked ? Theme.primaryFg : Theme.outline
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 180 } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: row.toggled(!row.checked) }
    }
}
