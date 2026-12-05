// Меню сесії (Win+Shift+E, кнопка «power»): великі кнопки, клавіші-підказки, Esc/клік повз — закрити.
// qs ipc call power toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.widgets

Scope {
    id: root
    property bool open: false
    readonly property string hypr: Quickshell.env("HOME") + "/.config/hypr"

    readonly property var actions: [
        { key: "L", icon: "lock", label: "Заблокувати",     cmd: "loginctl lock-session" },
        { key: "S", icon: "bedtime", label: "Сон",             cmd: "systemctl suspend" },
        { key: "E", icon: "logout", label: "Вийти",           cmd: "hyprctl dispatch 'hl.dsp.exit()'" },
        { key: "P", icon: "speed", label: "Режим живлення",  cmd: root.hypr + "/scripts/power-profile.sh menu" },
        { key: "R", icon: "restart_alt", label: "Перезавантажити", cmd: "systemctl reboot", danger: true },
        { key: "O", icon: "power_settings_new", label: "Вимкнути",        cmd: "systemctl poweroff", danger: true }
    ]
    function act(a) { root.open = false; Quickshell.execDetached(["sh", "-c", "sleep 0.15; " + a.cmd]) }

    IpcHandler {
        target: "power"
        function toggle(): void { root.open = !root.open }
        function open(): void { root.open = true }
        function close(): void { root.open = false }
    }

    PanelWindow {
        id: win
        visible: root.open || fade.running
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "quickshell-session"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle {
            id: bg
            anchors.fill: parent
            color: Theme.alpha(Theme.surface, root.open ? 0.6 : 0)
            Behavior on color { ColorAnimation { id: fade; duration: 220 } }
            MouseArea { anchors.fill: parent; onClicked: root.open = false }
            focus: root.open
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) { root.open = false; return }
                const k = e.text.toUpperCase()
                // і латиниця, і та сама клавіша в українській розкладці
                const ua = { "Д": "L", "І": "S", "У": "E", "З": "P", "К": "R", "Щ": "O" }
                const a = root.actions.find(x => x.key === k || x.key === ua[k])
                if (a) root.act(a)
            }
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 16
            opacity: root.open ? 1 : 0
            scale: root.open ? 1 : 0.85
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on scale { SpringDefault {} }

            Repeater {
                model: root.actions
                Rectangle {
                    id: btn
                    required property var modelData
                    required property int index
                    implicitWidth: 150; implicitHeight: 170
                    radius: ma.pressed ? Theme.rLg : ma.containsMouse ? 40 : Theme.rXl - 4
                    color: ma.containsMouse ? (modelData.danger ? Theme.errorContainer : Theme.primaryContainer)
                         : Theme.alpha(Theme.surfaceContainerHigh, 0.95)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.6)
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    Behavior on radius { SpringFast {} }
                    readonly property color fg: ma.containsMouse ? (modelData.danger ? Theme.errorContainerFg : Theme.primaryContainerFg) : Theme.surfaceFg

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 10
                        Symbol { Layout.alignment: Qt.AlignHCenter; name: btn.modelData.icon; fill: ma.containsMouse ? 1 : 0; color: btn.modelData.danger && !ma.containsMouse ? Theme.error : btn.fg; size: 44 }
                        Text { Layout.alignment: Qt.AlignHCenter; text: btn.modelData.label; color: btn.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold }
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: 26; implicitHeight: 22; radius: 6
                            color: Theme.alpha(btn.fg, 0.12)
                            Text { anchors.centerIn: parent; text: btn.modelData.key; color: btn.fg; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Bold }
                        }
                    }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.act(btn.modelData) }
                }
            }
        }
    }
}
