// Робочі столи: 1–5 завжди видно (як persistent-workspaces у waybar), активний — широка пігулка primary.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.widgets

Island {
    id: root
    required property string monitorName   // назва виходу цього бару (eDP-1…)
    padding: Config.dots ? 12 : 5
    spacing: 4

    readonly property var wsList: {
        const own = HyprState.workspaces.filter(w => w.id > 0 && w.monitor === root.monitorName)
        const ids = new Set(Array.from({ length: Config.workspaces }, (_, i) => i + 1))
        own.forEach(w => ids.add(w.id))
        return [...ids].sort((a, b) => a - b).map(id => ({ id: id, ws: own.find(w => w.id === id) || null }))
    }
    readonly property int activeId: HyprState.activeByMonitor[monitorName] ?? 1

    Repeater {
        model: root.wsList
        delegate: Rectangle {
            id: btn
            required property var modelData
            readonly property bool active: modelData.id === root.activeId
            readonly property bool empty: !modelData.ws || modelData.ws.windows === 0
            readonly property bool urgent: false
            readonly property bool pressed: ma.pressed
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: Config.dots ? 12 : Math.max(20, Config.barHeight - 10)
            // M3 Expressive: активний стіл — широка таблетка, що «вистрибує» на пружині;
            // натиснутий — трохи ширший і квадратніший
            implicitWidth: Config.dots ? (active ? 32 : 12) : (active ? 50 : pressed ? 36 : 30)
            radius: pressed ? Theme.rSm : height / 2
            color: urgent ? Theme.error
                 : active ? Theme.primary
                 : Config.dots ? (btn.empty ? "transparent" : Theme.surfaceVariantFg)
                 : !btn.empty ? Theme.alpha(Theme.secondaryContainer, 0.95)       // зайнятий — тонова заливка
                 : "transparent"
            Behavior on implicitWidth { SpringFast {} }
            Behavior on radius { SpringFast {} }
            Behavior on color { ColorAnimation { duration: Theme.effDefault } }

            // шар стану (hover 8 %, натискання 12 %)
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: btn.active ? Theme.primaryFg : Theme.surfaceFg
                opacity: btn.pressed ? 0.12 : ma.containsMouse ? 0.08 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
            }

            // у стилі «крапки» порожні столи — контур, зайняті — заповнені
            border.width: Config.dots && !active && !urgent ? 2 : 0
            border.color: Theme.surfaceVariantFg
            Text {
                anchors.centerIn: parent
                visible: !Config.dots
                text: btn.modelData.id
                // вага змінного шрифту плавно росте на активному столі
                property real wg: btn.active ? Theme.wHeavy : btn.empty ? Theme.wRegular : Theme.wMedium
                Behavior on wg { NumberAnimation { duration: Theme.effSlow; easing.type: Easing.OutCubic } }
                font: Qt.font({ family: Theme.font, pixelSize: btn.active ? 15 : 14, variableAxes: { "wght": wg } })
                renderType: Text.NativeRendering
                color: btn.urgent ? Theme.errorFg
                     : btn.active ? Theme.primaryFg
                     : btn.empty ? Theme.alpha(Theme.surfaceVariantFg, 0.5) : Theme.secondaryContainerFg
                Behavior on color { ColorAnimation { duration: Theme.effDefault } }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: HyprState.focusWorkspace(btn.modelData.id)
            }
        }
    }

    // прокрутка по всьому острівцю — сусідній робочий стіл
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => HyprState.focusWorkspace(e.angleDelta.y > 0 ? "e-1" : "e+1")
    }
}
