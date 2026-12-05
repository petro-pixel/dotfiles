// Повзунок M3 Expressive: хвиляста доріжка (WavyBar), ручка-риска, іконка зліва, відсоток справа.
import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    id: root
    property real value: 0          // 0..1
    property string icon: ""
    signal moved(real v)
    signal iconClicked()
    spacing: 10

    Rectangle {
        implicitWidth: 36; implicitHeight: 36; radius: 18
        color: ima.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.1) : "transparent"
        Symbol { anchors.centerIn: parent; name: root.icon; fill: 1; color: Theme.surfaceFg; size: 20 }
        MouseArea { id: ima; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.iconClicked() }
    }

    Item {
        id: track
        Layout.fillWidth: true
        implicitHeight: 28
        readonly property real shown: drag.pressed ? drag.live : root.value
        WavyBar {   // M3 Expressive: хвиляста заповнена частина, біжить під час наведення/перетягування
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            value: track.shown
            thickness: 6; amplitude: 3.5; wavelength: 28
            moving: drag.pressed || drag.containsMouse
        }
        Rectangle {   // ручка
            x: Math.max(0, Math.min(parent.width - width, parent.width * Math.min(1, track.shown) - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: drag.pressed ? 4 : 6; height: drag.pressed ? 28 : 24; radius: 3
            Behavior on width { SpringFast {} }
            Behavior on height { SpringFast {} }
            color: Theme.primary
            Behavior on x { enabled: !drag.pressed; NumberAnimation { duration: 120 } }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            property real live: 0
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            function at(x) { return Math.max(0, Math.min(1, x / width)) }
            onPressed: e => { live = at(e.x); root.moved(live) }
            onPositionChanged: e => { if (pressed) { live = at(e.x); root.moved(live) } }
            onWheel: w => root.moved(Math.max(0, Math.min(1, root.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }

    Text {
        Layout.preferredWidth: 38
        horizontalAlignment: Text.AlignRight
        text: Math.round(track.shown * 100) + "%"
        color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium
    }
}
