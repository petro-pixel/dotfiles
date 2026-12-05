// OSD: гучність/яскравість зі смужкою або короткий текст (мова, режими…).
// qs ipc call osd show "Текст" іконка [відсоток] [dim]   — так само як scripts/osd.sh
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.widgets

Scope {
    id: root
    property string text: ""
    property string icon: ""
    property int pct: -1
    property bool dim: false
    property bool shown: false

    // freedesktop-іконка → гліф Nerd Font (ширше покриття й колір теми)
    function glyph(name, p) {
        const n = name || ""
        const lvl = (a) => a[Math.min(a.length - 1, Math.floor(Math.max(0, p) / 100 * a.length))]
        if (/microphone|mic/.test(n)) return /muted|off|disabled/.test(n) ? "mic_off" : "mic"   // раніше за «muted»
        if (/muted|volume-zero/.test(n)) return "volume_off"
        if (/volume|audio|sound|speaker/.test(n)) return p >= 0 ? lvl(["volume_mute", "volume_down", "volume_up"]) : "volume_up"
        if (/brightness|display/.test(n)) return p >= 0 ? lvl(["brightness_low", "brightness_medium", "brightness_high"]) : "brightness_high"
        if (/keyboard|input|layout/.test(n)) return "keyboard"
        if (/bluetooth/.test(n)) return /disabled|off/.test(n) ? "bluetooth_disabled" : "bluetooth"
        if (/wireless|wifi|network/.test(n)) return /disabled|off/.test(n) ? "wifi_off" : "wifi"
        if (/power-profile-performance/.test(n)) return "speed"
        if (/power-profile-power-saver/.test(n)) return "eco"
        if (/power-profile/.test(n)) return "speed"
        if (/game|joystick|input-gaming/.test(n)) return "sports_esports"
        if (/night|weather-clear-night/.test(n)) return "bedtime"
        if (/camera|record|media-record/.test(n)) return "screen_record"
        if (/caps/.test(n)) return "keyboard_capslock"
        if (/battery/.test(n)) return "battery_full"
        if (/airplane/.test(n)) return "airplanemode_active"
        if (/notification|dnd|bell/.test(n)) return "notifications_off"
        if (/touchpad/.test(n)) return "touchpad_mouse"
        if (n.length <= 2) return n   // уже гліф
        return "info"
    }

    function show(t, i, p, d) {
        root.text = t; root.icon = i; root.pct = p; root.dim = d
        root.shown = true
        hide.restart()
    }
    Timer { id: hide; interval: 1500; onTriggered: root.shown = false }

    IpcHandler {
        target: "osd"
        function show(text: string, icon: string, pct: string, dim: string): void {
            root.show(text, icon, pct === "" ? -1 : Math.max(0, Math.min(150, parseInt(pct))), dim !== "")
        }
    }

    PanelWindow {
        id: win
        visible: root.shown || fade.running
        anchors.bottom: true
        margins.bottom: 90
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: box.width
        implicitHeight: box.height
        color: "transparent"
        WlrLayershell.namespace: "quickshell-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        mask: Region {}   // кліки проходять крізь OSD

        Rectangle {
            id: box
            // M3 Expressive: більша таблетка, іконка в кольоровому колі, хвиляста смуга, поява на пружині
            width: root.pct >= 0 ? 340 : Math.max(200, label.implicitWidth + 90)
            height: 64
            radius: height / 2
            color: Theme.alpha(Theme.surfaceContainer, 0.94)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.8
            transformOrigin: Item.Bottom
            Behavior on opacity { NumberAnimation { id: fade; duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { SpringFast {} }
            Behavior on width { SpringDefault {} }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 20
                spacing: 12
                Rectangle {
                    implicitWidth: 44; implicitHeight: 44; radius: 22
                    color: root.dim ? Theme.surfaceContainerHighest : Theme.primaryContainer
                    Behavior on color { ColorAnimation { duration: Theme.effDefault } }
                    Symbol {
                        anchors.centerIn: parent
                        name: root.glyph(root.icon, root.pct)
                        fill: root.dim ? 0 : 1
                        color: root.dim ? Theme.outline : Theme.primaryContainerFg
                        size: 24
                    }
                }
                WavyBar {   // смужка: хвиля біжить, поки OSD на екрані
                    id: osdBar
                    visible: root.pct >= 0
                    Layout.fillWidth: true
                    property real shownPct: Math.min(1, root.pct / 100)
                    Behavior on shownPct { SpringDefault {} }
                    value: shownPct
                    thickness: 6; amplitude: 3.5; wavelength: 26
                    color: root.dim ? Theme.outline : Theme.primary
                    wavy: !root.dim
                    moving: root.shown && !root.dim
                }
                Text {
                    id: label
                    Layout.fillWidth: root.pct < 0
                    horizontalAlignment: root.pct < 0 ? Text.AlignHCenter : Text.AlignRight
                    Layout.preferredWidth: root.pct >= 0 ? 44 : -1
                    text: root.pct >= 0 && !root.dim ? root.pct + "%" : root.text
                    color: root.dim ? Theme.outline : Theme.surfaceFg
                    font: Qt.font({ family: Theme.font, pixelSize: 15, variableAxes: { "wght": 750 } })
                    renderType: Text.NativeRendering
                }
            }
        }
    }
}
