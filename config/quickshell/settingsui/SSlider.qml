// Повзунок M3 Expressive: товста доріжка (хвиляста, якщо wavy), ручка-риска, значення праворуч.
// moved(v) — під час перетягування (живий попередній перегляд), committed(v) — коли відпустили.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

RowLayout {
    id: root
    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 0.01
    property bool wavy: false
    property var format: v => Math.round(v * 100) + "%"
    signal moved(real value)
    signal committed(real value)
    spacing: 12
    implicitWidth: 300

    readonly property real frac: (shown - from) / Math.max(1e-9, to - from)
    readonly property real shown: drag.pressed ? drag.live : value
    function snap(f) { const v = from + Math.max(0, Math.min(1, f)) * (to - from); return Math.round(v / step) * step }

    Item {
        id: track
        Layout.fillWidth: true
        implicitHeight: 44
        WavyBar {
            visible: root.wavy
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            value: root.frac; thickness: 8; amplitude: 4
            moving: drag.pressed || drag.containsMouse
        }
        Rectangle {   // рівна доріжка: залита частина + решта з проміжком біля ручки
            visible: !root.wavy
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(8, parent.width * root.frac - 6); height: 16; radius: 8
            topRightRadius: 3; bottomRightRadius: 3
            color: Theme.primary
        }
        Rectangle {
            visible: !root.wavy
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width * root.frac + 6
            width: Math.max(0, parent.width - x); height: 16; radius: 8
            topLeftRadius: 3; bottomLeftRadius: 3
            color: Theme.secondaryContainer
        }
        Rectangle {   // ручка
            x: Math.max(0, Math.min(parent.width - width, parent.width * root.frac - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: drag.pressed ? 3 : 5; height: 44; radius: 3
            color: Theme.primary
            Behavior on width { SpringFast {} }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            property real live: 0
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: e => { live = root.snap(e.x / width); root.moved(live) }
            onPositionChanged: e => { if (pressed) { const v = root.snap(e.x / width); if (v !== live) { live = v; root.moved(v) } } }
            onReleased: { root.value = live; root.committed(live) }
            onWheel: w => { const v = Math.max(root.from, Math.min(root.to, root.value + (w.angleDelta.y > 0 ? root.step : -root.step) * 2))
                            root.value = v; root.moved(v); root.committed(v) }
        }
    }
    Text {
        Layout.preferredWidth: 48
        horizontalAlignment: Text.AlignRight
        text: root.format(root.shown)
        color: Theme.surfaceFg
        font: Qt.font({ family: Theme.font, pixelSize: 14, variableAxes: { "wght": 700 } })
        renderType: Text.NativeRendering
    }
}
