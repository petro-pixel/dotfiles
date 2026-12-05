// Лічильник: − значення + (таблетки, що морфлять при натисканні).
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

RowLayout {
    id: root
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string suffix: ""
    signal moved(real value)
    spacing: 6
    function bump(d) { const v = Math.max(from, Math.min(to, Math.round((value + d) / step) * step)); if (v !== value) { value = v; moved(v) } }

    component Btn: Rectangle {
        id: b
        property string sym
        property bool can: true
        signal hit()
        implicitWidth: 40; implicitHeight: 40
        radius: m.pressed ? Theme.rMd : 20
        Behavior on radius { SpringFast {} }
        color: m.containsMouse && can ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
        opacity: can ? 1 : 0.38
        Symbol { anchors.centerIn: parent; name: b.sym; size: 20; color: Theme.surfaceFg }
        MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; enabled: b.can; cursorShape: Qt.PointingHandCursor; onClicked: b.hit() }
    }
    Btn { sym: "remove"; can: root.value > root.from; onHit: root.bump(-root.step) }
    Text {
        Layout.minimumWidth: 44
        horizontalAlignment: Text.AlignHCenter
        text: root.value + root.suffix
        color: Theme.surfaceFg
        font: Qt.font({ family: Theme.font, pixelSize: 15, variableAxes: { "wght": 700 } })
        renderType: Text.NativeRendering
    }
    Btn { sym: "add"; can: root.value < root.to; onHit: root.bump(root.step) }
}
