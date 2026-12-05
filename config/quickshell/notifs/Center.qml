// Центр сповіщень і швидких налаштувань (Win+N, дзвіночок у панелі). Клік поза панеллю / Esc — закрити.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Widgets
import qs.services
import qs.widgets

PanelWindow {
    id: win
    readonly property string hypr: Quickshell.env("HOME") + "/.config/hypr"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }
    function runClose(cmd) { Notifs.centerOpen = false; run(cmd) }

    visible: Notifs.centerOpen || slide.running
    anchors { top: true; right: true; bottom: true }
    margins { top: Config.panelTop; right: 10; bottom: Config.panelBottom }
    implicitWidth: 420
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "quickshell-center"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: Notifs.centerOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    HyprlandFocusGrab {
        active: Notifs.centerOpen
        windows: [win]
        onCleared: Notifs.centerOpen = false
    }

    // стани перемикачів, яких немає в нативних модулях
    property bool gamemode: false
    property bool nightlight: false
    Process { id: gmP; command: [win.hypr + "/scripts/gamemode.sh", "active"]; stdout: StdioCollector { onStreamFinished: win.gamemode = text.trim() === "true" } }
    Process { id: nlP; command: [win.hypr + "/scripts/nightlight.sh", "active"]; stdout: StdioCollector { onStreamFinished: win.nightlight = text.trim() === "true" } }
    function refreshToggles() { gmP.running = true; nlP.running = true }
    Connections { target: Notifs; function onCenterOpenChanged() { if (Notifs.centerOpen) win.refreshToggles() } }

    // яскравість
    property real bright: 0
    FileView { id: brCur; path: "/sys/class/backlight/amdgpu_bl1/brightness"; blockLoading: true }
    FileView { id: brMax; path: "/sys/class/backlight/amdgpu_bl1/max_brightness"; blockLoading: true }
    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true; running: win.visible
        onTriggered: { brCur.reload(); win.bright = parseInt(brCur.text()) / Math.max(1, parseInt(brMax.text())) }
    }

    Rectangle {
        id: panel
        width: parent.width
        height: parent.height
        radius: 24
        color: Theme.alpha(Theme.surfaceContainer, 0.94)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.6)
        focus: true
        Keys.onEscapePressed: Notifs.centerOpen = false

        transform: Translate { id: tr; x: Notifs.centerOpen ? 0 : 440 }
        // M3 Expressive: виїжджає на пружині (default spatial), ховається так само
        SpringAnimation { id: slide; target: tr; property: "x"; spring: 5.2; damping: 0.40; epsilon: 0.5 }
        Connections { target: Notifs; function onCenterOpenChanged() { slide.to = Notifs.centerOpen ? 0 : 440; slide.from = tr.x; slide.restart() } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 14

            // ── швидкі перемикачі (M3 Expressive): великі плитки з підписом і станом ──
            readonly property var wifiNet: {
                const d = Networking.devices.values.find(x => x.type === DeviceType.Wifi)
                return d ? d.networks.values.find(n => n.connected) ?? null : null
            }
            readonly property var btConn: Bluetooth.devices.values.filter(d => d.connected)
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 8; columnSpacing: 8
                Repeater {
                    model: [
                        { icon: Networking.wifiEnabled ? "wifi" : "wifi_off", on: Networking.wifiEnabled, label: "Wi‑Fi",
                          sub: !Networking.wifiEnabled ? "Вимкнено" : parent.parent.wifiNet ? parent.parent.wifiNet.name : "Не підключено",
                          act: () => win.run(win.hypr + "/scripts/radio.sh wifi toggle"),
                          more: () => win.runClose(win.hypr + "/settings-app/hyprsettings.py network") },
                        { icon: Bluetooth.defaultAdapter?.enabled ? (parent.parent.btConn.length ? "bluetooth_connected" : "bluetooth") : "bluetooth_disabled",
                          on: Bluetooth.defaultAdapter?.enabled ?? false, label: "Bluetooth",
                          sub: !(Bluetooth.defaultAdapter?.enabled ?? false) ? "Вимкнено" : parent.parent.btConn.length ? parent.parent.btConn.map(d => d.name).join(", ") : "Увімкнено",
                          act: () => { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled },
                          more: () => win.runClose(win.hypr + "/settings-app/hyprsettings.py bluetooth") },
                        { icon: "sports_esports", on: win.gamemode, label: "Ігровий режим", sub: win.gamemode ? "Увімкнено" : "Вимкнено",
                          act: () => { win.run(win.hypr + "/scripts/gamemode.sh toggle"); delayRefresh.restart() } },
                        { icon: "bedtime", on: win.nightlight, label: "Нічне світло", sub: win.nightlight ? "Увімкнено" : "Вимкнено",
                          act: () => { win.run(win.hypr + "/scripts/nightlight.sh toggle"); delayRefresh.restart() } },
                        { icon: Notifs.dnd ? "do_not_disturb_on" : "notifications", on: Notifs.dnd, label: "Не турбувати", sub: Notifs.dnd ? "Увімкнено" : "Вимкнено",
                          act: () => Notifs.dnd = !Notifs.dnd },
                        { icon: "speed", on: false, label: "Режим живлення", sub: "Змінити…",
                          act: () => win.runClose(win.hypr + "/scripts/power-profile.sh menu") }
                    ]
                    Rectangle {
                        id: tile
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 64
                        // увімкнено — заокруглений прямокутник primary, вимкнено — таблетка; натискання — квадратніше
                        radius: tma.pressed ? Theme.rMd : modelData.on ? Theme.rXl - 6 : height / 2
                        Behavior on radius { SpringFast {} }
                        color: modelData.on ? Theme.primary : Theme.surfaceContainerHigh
                        Behavior on color { ColorAnimation { duration: Theme.effDefault } }
                        Rectangle {   // шар стану
                            anchors.fill: parent; radius: parent.radius
                            color: tile.modelData.on ? Theme.primaryFg : Theme.surfaceFg
                            opacity: tma.pressed ? 0.12 : tma.containsMouse ? 0.08 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 12
                            spacing: 10
                            Rectangle {   // іконка в колі
                                implicitWidth: 44; implicitHeight: 44; radius: 22
                                color: tile.modelData.on ? Theme.alpha(Theme.primaryFg, 0.14) : Theme.surfaceContainerHighest
                                Symbol {
                                    anchors.centerIn: parent
                                    name: tile.modelData.icon
                                    fill: tile.modelData.on ? 1 : 0
                                    color: tile.modelData.on ? Theme.primaryFg : Theme.surfaceFg
                                    size: 22
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: tile.modelData.label
                                    color: tile.modelData.on ? Theme.primaryFg : Theme.surfaceFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.labelLg, weight: Font.Bold })
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: tile.modelData.sub
                                    color: tile.modelData.on ? Theme.alpha(Theme.primaryFg, 0.8) : Theme.surfaceVariantFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.labelMd })
                                    elide: Text.ElideRight
                                }
                            }
                        }
                        MouseArea {
                            id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            // правий клік — докладні налаштування (Wi‑Fi, Bluetooth)
                            onClicked: e => { if (e.button === Qt.RightButton && tile.modelData.more) tile.modelData.more(); else tile.modelData.act() }
                        }
                    }
                }
                Timer { id: delayRefresh; interval: 700; onTriggered: win.refreshToggles() }
            }

            // ── дії: круглі кнопки ──
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [
                        { icon: "gamepad", tip: "Геймпад", act: () => win.runClose(win.hypr + "/scripts/gamepad.sh menu") },
                        { icon: "screen_record", tip: "Запис екрана", act: () => win.runClose(win.hypr + "/scripts/record.sh toggle") },
                        { icon: "screenshot_region", tip: "Скріншот", act: () => win.runClose("sleep 0.4; " + win.hypr + "/scripts/screenshot.sh") },
                        { icon: "wallpaper", tip: "Шпалери й тема", act: () => win.runClose(win.hypr + "/scripts/wallpaper.sh") },
                        { icon: "lock", tip: "Заблокувати", act: () => win.runClose("loginctl lock-session") },
                        { icon: "settings", tip: "Налаштування", act: () => win.runClose(win.hypr + "/settings-app/hyprsettings.py") }
                    ]
                    Rectangle {
                        id: ab
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: ama.pressed ? Theme.rMd : height / 2
                        Behavior on radius { SpringFast {} }
                        color: ama.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                        Behavior on color { ColorAnimation { duration: Theme.effFast } }
                        Symbol { anchors.centerIn: parent; name: ab.modelData.icon; size: 21; color: Theme.surfaceFg
                                 fill: ama.containsMouse ? 1 : 0 }
                        MouseArea { id: ama; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ab.modelData.act() }
                        Tooltip { target: ab; text: ab.modelData.tip; show: ama.containsMouse }
                    }
                }
            }

            // ── гучність і яскравість ──
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: sliders.implicitHeight + 20
                radius: 16
                color: Theme.surfaceContainerHigh
                ColumnLayout {
                    id: sliders
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
                    spacing: 4
                    PwObjectTracker { objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : [] }
                    Slider {
                        Layout.fillWidth: true
                        readonly property var sink: Pipewire.defaultAudioSink
                        icon: sink?.audio?.muted ? "volume_off" : "volume_up"
                        value: sink?.audio?.volume ?? 0
                        onMoved: v => { if (sink) { sink.audio.muted = false; sink.audio.volume = v } }
                        onIconClicked: if (sink) sink.audio.muted = !sink.audio.muted
                    }
                    Slider {
                        Layout.fillWidth: true
                        icon: "brightness_high"
                        value: win.bright
                        onMoved: v => {
                            win.bright = v
                            const max = parseInt(brMax.text()), val = Math.max(Math.round(max / 100), Math.round(v * max))
                            Quickshell.execDetached(["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                                "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", "amdgpu_bl1", String(val)])
                        }
                    }
                }
            }

            // ── плеєр ──
            Rectangle {
                id: mp
                readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
                visible: player !== null && (player.trackTitle ?? "") !== ""
                Layout.fillWidth: true
                implicitHeight: 84
                radius: 16
                color: Theme.secondaryContainer
                RowLayout {
                    anchors.fill: parent; anchors.margins: 10; spacing: 12
                    ClippingRectangle {
                        implicitWidth: 64; implicitHeight: 64; radius: 12; color: Theme.surfaceContainerHigh
                        Image { anchors.fill: parent; source: mp.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: mp.player?.trackTitle ?? ""; color: Theme.secondaryContainerFg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: mp.player?.trackArtist ?? ""; color: Theme.secondaryContainerFg; opacity: 0.8; font.family: Theme.font; font.pixelSize: 12 }
                    }
                    Chip { icon: "skip_previous"; iconSize: 18; fg: Theme.secondaryContainerFg; onClicked: mp.player?.previous() }
                    Chip { icon: mp.player?.isPlaying ? "pause" : "play_arrow"; iconSize: 18; fg: Theme.primaryFg; bg: Theme.primary; hoverBg: Theme.alpha(Theme.primary, 0.85); hPad: 11; onClicked: mp.player?.togglePlaying() }
                    Chip { icon: "skip_next"; iconSize: 18; fg: Theme.secondaryContainerFg; onClicked: mp.player?.next() }
                }
            }

            // ── заголовок сповіщень ──
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: Notifs.count ? `Сповіщення · ${Notifs.count}` : "Сповіщення"
                    color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold
                }
                Chip {
                    visible: Notifs.count > 0
                    icon: "clear_all"; text: "Очистити"; fontSize: 13
                    bg: Theme.surfaceContainerHigh
                    onClicked: Notifs.clearAll()
                }
            }

            // ── список ──
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 8
                model: ScriptModel { values: Notifs.history }
                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
                remove: Transition { NumberAnimation { property: "x"; to: 440; duration: 200; easing.type: Easing.InCubic } }
                displaced: Transition { NumberAnimation { property: "y"; duration: 220; easing.type: Easing.OutCubic } }
                delegate: NotifCard {
                    required property var modelData
                    notif: modelData
                    width: list.width
                    onClosed: modelData.dismiss()
                }

                Column {
                    anchors.centerIn: parent
                    visible: Notifs.count === 0
                    spacing: 8
                    Symbol { anchors.horizontalCenter: parent.horizontalCenter; name: Notifs.dnd ? "notifications_off" : "notifications"; color: Theme.outline; size: 52; weight: 300 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Немає сповіщень"; color: Theme.outline; font.family: Theme.font; font.pixelSize: 14 }
                }
            }
        }
    }
}
