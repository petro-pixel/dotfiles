pragma Singleton
// Google (пошта, Calendar, Tasks) через акаунт GNOME Online Accounts — дані дає hypr/scripts/google.py.
// Кеш $XDG_RUNTIME_DIR/google.json оновлюється раз на 5 хв (і при відкритті попапів); нагадування за 10 хв до подій.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/google.py"
    property var data: ({})
    readonly property bool ready: data.account !== undefined
    readonly property bool ok: data.ok === true
    readonly property int unread: data.unread ?? 0          // свіжі (7 днів) непрочитані з «Основних»
    readonly property int unreadAll: data.unreadAll ?? 0
    readonly property var mails: data.mails ?? []
    readonly property var events: data.events ?? []
    readonly property var tasks: data.tasks ?? []
    readonly property bool busy: refreshP.running

    function refresh() { if (!refreshP.running) refreshP.running = true }
    function dayKey(d) { return Qt.formatDate(d, "yyyy-MM-dd") }
    function eventsOn(d) {   // події, що йдуть цього дня (багатоденні — на кожен день)
        const k = dayKey(d)
        return events.filter(e => e.allDay ? (e.day <= k && k < e.end.slice(0, 10)) : e.day === k)
    }
    function open(url) { Quickshell.execDetached(["xdg-open", url]) }

    // завдання: одразу прибрати з UI, потім позначити в Google (скрипт сам оновить кеш)
    function complete(t) {
        const d = Object.assign({}, data); d.tasks = tasks.filter(x => x.id !== t.id); data = d
        Quickshell.execDetached([script, "complete", t.list, t.id])
    }

    FileView {
        id: cache
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/google.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.data = JSON.parse(text()) } catch (e) {} }
    }
    Process { id: refreshP; command: [root.script]; stdout: StdioCollector {} }
    Timer { interval: 300000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    // нагадування за 10 хв (кожну подію — один раз)
    property var reminded: ({})
    Timer {
        interval: 30000; running: true; repeat: true
        onTriggered: {
            const now = Date.now()
            for (const e of root.events) {
                if (e.allDay) continue
                const mins = (new Date(e.start).getTime() - now) / 60000
                const key = e.id + e.start
                if (mins > 0 && mins <= 10 && !root.reminded[key]) {
                    root.reminded[key] = true
                    Quickshell.execDetached(["notify-send", "-a", "Google Календар", "-i", "x-office-calendar",
                                             e.title, `Через ${Math.round(mins)} хв · ${Qt.formatTime(new Date(e.start), "HH:mm")}`
                                             + (e.location ? " · " + e.location : "")])
                }
            }
        }
    }
}
