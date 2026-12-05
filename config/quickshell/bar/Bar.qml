// Верхня панель для одного монітора — відповідник waybar hyprland.jsonc.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.services
import qs.widgets

PanelWindow {
    id: bar
    required property var modelData
    screen: modelData
    readonly property string monitorName: modelData.name
    readonly property string hypr: Quickshell.env("HOME") + "/.config/hypr"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }
    function ipc(target, fn) { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/qs", "ipc", "call", target, fn]) }

    anchors { top: !Config.bottom; bottom: Config.bottom; left: true; right: true }
    margins { top: Config.bottom ? 0 : 8; bottom: Config.bottom ? 8 : 0; left: 10; right: 10 }
    implicitHeight: Config.barHeight
    color: "transparent"
    WlrLayershell.namespace: "quickshell-bar"
    WlrLayershell.layer: WlrLayer.Top

    // ════════ ліво ════════
    RowLayout {
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        spacing: 8

        Rectangle {   // лаунчер — M3 Expressive: коло → заокруглений квадрат (наведення) → ще квадратніше (натискання)
            id: launch
            visible: Config.mod("launcher")
            implicitWidth: Config.barHeight + 6; implicitHeight: Config.barHeight
            radius: lma.pressed ? Theme.rSm : lma.containsMouse ? Theme.rMd : height / 2
            Behavior on radius { SpringFast {} }
            color: Theme.primary
            Behavior on color { ColorAnimation { duration: Theme.effDefault } }
            Rectangle {   // шар стану
                anchors.fill: parent; radius: parent.radius; color: Theme.primaryFg
                opacity: lma.pressed ? 0.12 : lma.containsMouse ? 0.08 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
            }
            Symbol {
                anchors.centerIn: parent
                name: "apps"; size: 22; fill: 1; weight: 600
                color: Theme.primaryFg
                scale: lma.pressed ? 0.82 : lma.containsMouse ? 1.15 : 1
                Behavior on scale { SpringFast {} }
            }
            MouseArea { id: lma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.ipc("launcher", "toggle") }
        }

        Workspaces { monitorName: bar.monitorName; visible: Config.mod("workspaces") }

        Island {   // submap (resize тощо)
            id: submap
            property string mapName: ""
            visible: mapName !== ""
            color: Theme.tertiaryContainer
            Chip { symbol: "aspect_ratio"; symbolFill: 1; text: submap.mapName; fg: Theme.tertiaryContainerFg; hoverable: false }
            Connections {
                target: Hyprland
                function onRawEvent(e) { if (e.name === "submap") submap.mapName = e.data }
            }
        }

        Island {   // заголовок активного вікна
            visible: Config.mod("title")
            readonly property bool here: HyprState.focusedMonitor === bar.monitorName || HyprState.focusedMonitor === ""
            readonly property string title: here ? HyprState.activeTitle : ""
            Text {
                text: parent.parent.title !== "" ? parent.parent.title : "Робочий стіл"
                color: Theme.surfaceVariantFg
                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium
                elide: Text.ElideRight
                Layout.maximumWidth: Config.titleWidth
            }
        }
    }

    // ════════ центр ════════
    RowLayout {
        anchors.centerIn: parent
        spacing: 8

        Clock { visible: Config.mod("clock") }

        Weather {}   // погода + попап прогнозу (bar/Weather.qml)

        Media { show: Config.mod("media") }
    }

    // ════════ право ════════
    RowLayout {
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 8

        // privacy: мікрофон/камера/екран — JSON від gamecenter daemon
        JsonFile { id: privacy; path: bar.runDir + "/privacy-waybar.json" }
        Island {
            visible: (privacy.data.text ?? "") !== "" && Config.mod("privacy")
            padding: 4
            color: Theme.alpha(Theme.tertiaryContainer, 0.9)
            Chip {
                text: (privacy.data.text ?? "").replace(/<[^>]+>/g, "")
                tooltip: privacy.data.tooltip ?? ""
                fg: Theme.tertiaryContainerFg
                onClicked: bar.run(`${bar.hypr}/settings-app/hyprsettings.py sound`)
            }
        }

        // запис екрана: таймер лише поки йде запис
        Island {
            id: rec
            property int started: 0
            property int now: 0
            visible: started > 0 && Config.mod("recording")
            padding: 4
            color: Theme.errorContainer
            FileView {
                path: bar.runDir + "/record.start"
                watchChanges: true
                printErrors: false
                onFileChanged: reload()
                onLoaded: rec.started = parseInt(text()) || 0
                onLoadFailed: rec.started = 0
            }
            Timer { interval: 1000; repeat: true; running: rec.started > 0; triggeredOnStart: true; onTriggered: rec.now = Date.now() / 1000 }
            Chip {
                readonly property int s: Math.max(0, rec.now - rec.started)
                symbol: "radio_button_checked"; symbolFill: 1
                text: String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0")
                fg: Theme.errorContainerFg
                tooltip: "Йде запис екрана. Натисніть, щоб зупинити"
                onClicked: bar.run(`${bar.hypr}/scripts/record.sh stop`)
            }
        }

        // мова
        Island {
            id: lang
            visible: Config.mod("language")
            padding: 4
            property string layout: ""
            // «клавіатури», якими не друкують (кнопки ноутбука, гарнітури, віртуальні) — їхня розкладка не показується
            readonly property var notTyping: /video-bus|power-button|sleep-button|extra-buttons|consumer-control|system-control|avrcp|hotkey|wmi|vinput|virtual|ydotool/i
            readonly property string short: layout.startsWith("Ukr") ? "UA" : layout.startsWith("English") ? "EN" : layout.slice(0, 2).toUpperCase()
            Chip { symbol: "keyboard"; text: lang.short; wght: Theme.wEmphasized; tooltip: "Розкладка: " + lang.layout }
            Connections {
                target: Hyprland
                function onRawEvent(e) {
                    if (e.name !== "activelayout") return
                    const p = e.data.split(",")
                    if (!lang.notTyping.test(p[0])) lang.layout = p.slice(1).join(",")
                }
            }
            Process {
                running: true
                command: ["hyprctl", "devices", "-j"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const k = JSON.parse(text).keyboards
                            const typing = k.filter(x => !lang.notTyping.test(x.name))
                            lang.layout = (typing.find(x => x.main) || typing[0] || k[0]).active_keymap
                        } catch (e) {}
                    }
                }
            }
        }

        StatusIsland {}

        Island {   // трей
            id: trayIsland
            visible: SystemTray.items.values.length > 0 && Config.mod("tray")
            TrayMenu { id: trayMenu; owner: trayIsland }
            color: Theme.alpha(Theme.surfaceContainerHigh, 0.9)
            padding: 10
            spacing: 8
            Repeater {
                model: SystemTray.items.values.slice().reverse()
                delegate: Item {
                    id: ti
                    required property var modelData
                    implicitWidth: 22; implicitHeight: 22
                    opacity: modelData.status === Status.Passive ? 0.6 : 1
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3; radius: 8
                        color: ti.modelData.status === Status.NeedsAttention ? Theme.tertiary
                             : tma.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.12) : "transparent"
                    }
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 18
                        source: {
                            const i = ti.modelData.icon
                            // деякі програми віддають "назва?path=тека" — шукаємо файл у тій теці
                            if (i.includes("?path=")) {
                                const [n, p] = i.split("?path=")
                                return "file://" + p + "/" + n.slice(n.lastIndexOf("/") + 1) + ".png"
                            }
                            return i
                        }
                    }
                    MouseArea {
                        id: tma
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: e => {
                            const m = ti.modelData
                            if (e.button === Qt.MiddleButton) m.secondaryActivate()
                            else if (e.button === Qt.RightButton || m.onlyMenu) {
                                if (m.hasMenu) trayMenu.openFor(ti, m)   // власне меню в стилі панелі (bar/TrayMenu.qml)
                            } else m.activate()
                        }
                        onWheel: w => ti.modelData.scroll(w.angleDelta.y, false)
                    }
                    Tooltip { target: ti; show: tma.containsMouse && !(trayMenu.visible && trayMenu.trayItem === ti.modelData); text: ti.modelData.tooltipTitle || ti.modelData.title || ti.modelData.id }
                }
            }
        }

        // ігровий центр — лише в ігровому режимі (daemon пише порожній text інакше)
        JsonFile { id: games; path: bar.runDir + "/gamecenter-waybar.json" }
        Island {
            visible: (games.data.text ?? "") !== "" && Config.mod("games")
            padding: 4
            color: Theme.alpha(Theme.tertiaryContainer, 0.9)
            Chip {
                text: (games.data.text ?? "").replace(/<[^>]+>/g, "")
                tooltip: (games.data.tooltip ?? "").replace(/<[^>]+>/g, "")
                fg: Theme.tertiaryContainerFg
                onClicked: bar.ipc("gamecenter", "toggle")
                onRightClicked: bar.run(`${bar.hypr}/scripts/gamemode.sh toggle`)
            }
        }

        Mail {}   // Gmail (bar/Mail.qml)

        // сповіщення: клік — центр, правий клік — «Не турбувати»
        Island {
            visible: Config.mod("notifications")
            padding: 4
            Chip {
                // M3 Expressive: активний стан — кольорова заливка і залита іконка
                symbol: Notifs.dnd ? "notifications_off" : Notifs.count > 0 ? "notifications_active" : "notifications"
                symbolFill: Notifs.dnd || Notifs.count > 0 ? 1 : 0
                text: Notifs.count > 0 && !Notifs.dnd ? String(Notifs.count) : ""
                wght: Theme.wEmphasized
                fg: Notifs.dnd ? Theme.tertiaryContainerFg : Notifs.count > 0 ? Theme.primaryContainerFg : Theme.surfaceFg
                bg: Notifs.dnd ? Theme.tertiaryContainer : Notifs.count > 0 ? Theme.primaryContainer : "transparent"
                hoverBg: Notifs.dnd || Notifs.count > 0 ? bg : Theme.alpha(Theme.surfaceContainerHighest, 0.95)
                tooltip: Notifs.dnd ? "Не турбувати" : Notifs.count ? `Сповіщень: ${Notifs.count}` : "Немає сповіщень"
                onClicked: Notifs.centerOpen = !Notifs.centerOpen
                onRightClicked: Notifs.dnd = !Notifs.dnd
            }
        }

        Island {   // налаштування + живлення
            visible: Config.mod("settings") || Config.mod("power")
            padding: 3
            Chip {
                visible: Config.mod("settings")
                symbol: "settings"; iconSize: 17; hPad: 10; tooltip: "Налаштування"
                onClicked: bar.run(`${bar.hypr}/settings-app/hyprsettings.py`)
                onRightClicked: bar.run(`${bar.hypr}/scripts/settings.sh`)
            }
            Chip {
                visible: Config.mod("power")
                symbol: "power_settings_new"; symbolFill: 1; iconSize: 17; hPad: 10; tooltip: "Живлення"
                fg: Theme.primaryContainerFg; bg: Theme.primaryContainer; hoverBg: Theme.alpha(Theme.primaryContainer, 0.8)
                onClicked: bar.ipc("power", "toggle")
            }
        }
    }
}
