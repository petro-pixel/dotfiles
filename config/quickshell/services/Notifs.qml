pragma Singleton
// Сервер сповіщень (замість swaync/mako) + правила, звуки, «Не турбувати», історія.
// Керування: ~/.config/hypr/scripts/notif.sh  (qs ipc call notifs …)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Singleton {
    id: root

    property bool dnd: false
    property bool centerOpen: false
    property var popups: []                       // показані зараз картки (Notification)
    readonly property var history: server.trackedNotifications.values.filter(n => !n.transient && n.appName !== "osd").slice().reverse()
    readonly property int count: history.length
    readonly property string home: Quickshell.env("HOME")

    // правила з колишнього swaync/config.json
    readonly property var silentApps: /^(osd|Telegram|TelegramDesktop|telegram-desktop|discord|Discord|vesktop|Телефон|Кліпи)$/
    function ignored(n) {
        return n.appName === "KDE Connect" && /(вхідний дзвінок|пропущений дзвінок|incoming call|missed call)/i.test(n.body)
    }
    // час показу й положення — з ~/.config/swaync/config.json (його змінює програма налаштувань)
    property var cfg: { try { return JSON.parse(cfgFile.text() || "{}") } catch (e) { return {} } }
    readonly property string position: cfg.positionX || "right"
    FileView {
        id: cfgFile
        path: root.home + "/.config/swaync/config.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    function timeoutFor(n) {
        if (n.urgency === NotificationUrgency.Critical) return (cfg["timeout-critical"] || 0) * 1000
        if (n.expireTimeout > 0) return n.expireTimeout
        return (n.urgency === NotificationUrgency.Low ? (cfg["timeout-low"] || 4) : (cfg.timeout || 6)) * 1000
    }

    function removePopup(n) { root.popups = root.popups.filter(p => p !== n) }
    function clearAll() { root.history.forEach(n => n.dismiss()); root.popups = [] }
    function closePopups() { root.popups = [] }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true
        inlineReplySupported: true

        onNotification: n => {
            if (root.ignored(n)) return              // не відстежувати → зникає
            n.tracked = true
            const critical = n.urgency === NotificationUrgency.Critical
            if (!root.dnd || critical) {
                root.popups = [n, ...root.popups.filter(p => p !== n)].slice(0, 5)
                if (!root.silentApps.test(n.appName))
                    Quickshell.execDetached([root.home + "/.config/hypr/scripts/sound.sh", "notify"])
            }
            if (n.transient || n.appName === "osd") {
                const t = root.timeoutFor(n) || 4000
                Qt.callLater(() => expireLater.createObject(root, { notif: n, ms: t }))
            }
        }
    }

    // тимчасові (transient) сповіщення прибираються й з історії
    Component {
        id: expireLater
        Timer {
            property var notif
            property int ms
            interval: ms; running: true
            onTriggered: { if (notif) { root.removePopup(notif); notif.expire() } destroy() }
        }
    }

    // стан DND переживає перезапуск оболонки
    FileView {
        id: dndFile
        path: Quickshell.statePath("dnd")
        printErrors: false
        blockLoading: true
        onLoaded: root.dnd = text().trim() === "true"
    }
    onDndChanged: dndFile.setText(dnd ? "true" : "false")

    IpcHandler {
        target: "notifs"
        function toggle(): void { root.centerOpen = !root.centerOpen }
        function open(): void { root.centerOpen = true }
        function close(): void { root.centerOpen = false }
        function closePopups(): void { root.closePopups() }
        function clear(): void { root.clearAll() }
        function dndOn(): void { root.dnd = true }
        function dndOff(): void { root.dnd = false }
        function dndToggle(): void { root.dnd = !root.dnd }
        function dndGet(): string { return root.dnd ? "true" : "false" }
        function count(): int { return root.count }
    }
}
