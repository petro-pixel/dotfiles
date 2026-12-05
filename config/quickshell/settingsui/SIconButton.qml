// Кругла кнопка-іконка (стандартна M3): шар стану, морфінг при натисканні, підказка.
import QtQuick
import qs.services
import qs.widgets

Rectangle {
    id: root
    property string icon: ""
    property string tooltip: ""
    property color fg: Theme.surfaceVariantFg
    signal clicked()
    implicitWidth: 40; implicitHeight: 40
    radius: m.pressed ? Theme.rMd : 20
    Behavior on radius { SpringFast {} }
    color: Theme.alpha(Theme.surfaceFg, m.pressed ? 0.12 : m.containsMouse ? 0.08 : 0)
    Symbol { anchors.centerIn: parent; name: root.icon; size: 21; color: root.fg; fill: m.containsMouse ? 1 : 0 }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
    Tooltip { target: root; text: root.tooltip; show: m.containsMouse }
}
