pragma Singleton
// Налаштування оболонки: ~/.config/quickshell/settings.json (пише програма налаштувань → «Панель»).
// Файл стежиться: зміни застосовуються одразу, без перезапуску.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var defaults: ({
        position: "top",            // top | bottom
        height: 38,
        opacity: 0.78,              // непрозорість острівців
        workspaces: 5,              // скільки робочих столів видно завжди
        workspaceStyle: "numbers",  // numbers | dots
        clock24: true,
        clockSeconds: false,
        clockDate: false,           // дата поруч із часом
        titleWidth: 330,
        modules: {
            launcher: true, workspaces: true, title: true,
            clock: true, weather: true, media: true,
            privacy: true, recording: true, language: true,
            network: true, bluetooth: true, volume: true, brightness: true, battery: true,
            tray: true, games: true, mail: true, notifications: true, settings: true, power: true
        }
    })

    property var user: { try { return JSON.parse(file.text() || "{}") } catch (e) { return {} } }
    function get(k) { return user[k] !== undefined ? user[k] : defaults[k] }
    function mod(k) { const m = user.modules || {}; return m[k] !== undefined ? m[k] : defaults.modules[k] }

    readonly property bool bottom: get("position") === "bottom"
    readonly property int barHeight: get("height")
    readonly property real islandOpacity: get("opacity")
    readonly property int workspaces: get("workspaces")
    readonly property bool dots: get("workspaceStyle") === "dots"
    readonly property bool clock24: get("clock24")
    readonly property bool clockSeconds: get("clockSeconds")
    readonly property bool clockDate: get("clockDate")
    readonly property int titleWidth: get("titleWidth")
    // відступ для бічних панелей (центр сповіщень, ігровий центр), щоб не налізали на бар
    readonly property int panelTop: bottom ? 10 : barHeight + 16
    readonly property int panelBottom: bottom ? barHeight + 16 : 10

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/quickshell/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
}
