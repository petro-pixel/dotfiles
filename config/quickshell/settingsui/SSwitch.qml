// Перемикач M3 Expressive: вимкнено — контур і маленький кружечок; увімкнено — залитий трек,
// великий кружечок із галочкою; натискання — кружечок ще більший. Рух — пружина.
import QtQuick
import qs.services
import qs.widgets

Item {
    id: root
    property bool checked: false
    property bool enabled: true
    signal toggled(bool value)
    implicitWidth: 52; implicitHeight: 32
    opacity: enabled ? 1 : 0.38

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.primary : Theme.surfaceContainerHighest
        border.width: root.checked ? 0 : 2
        border.color: Theme.outline
        Behavior on color { ColorAnimation { duration: Theme.effDefault } }
    }
    Rectangle {   // шар стану навколо кружечка
        width: 40; height: 40; radius: 20
        x: thumb.x + thumb.width / 2 - 20; y: (root.height - 40) / 2
        color: root.checked ? Theme.primary : Theme.surfaceFg
        opacity: ma.pressed ? 0.12 : ma.containsMouse ? 0.08 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
    }
    Rectangle {
        id: thumb
        readonly property real d: ma.pressed ? 28 : root.checked ? 24 : 16
        width: d; height: d; radius: d / 2
        y: (root.height - d) / 2
        x: root.checked ? root.width - d - 4 : (ma.pressed ? 2 : 8)
        color: root.checked ? Theme.primaryFg : Theme.outline
        Behavior on x { SpringFast {} }
        Behavior on width { SpringFast {} }
        Behavior on height { SpringFast {} }
        Behavior on color { ColorAnimation { duration: Theme.effDefault } }
        Symbol {
            anchors.centerIn: parent
            name: "check"; size: 16; weight: 700
            color: Theme.primary
            opacity: root.checked ? 1 : 0
            scale: root.checked ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
            Behavior on scale { SpringFast {} }
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        anchors.margins: -6
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.checked = !root.checked; root.toggled(root.checked) }
    }
}
