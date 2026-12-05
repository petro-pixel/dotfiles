pragma Singleton
// Міст до hypr/settings-app/backend.py: JSON-рядки через stdin/stdout.
// Процес запускається з першим запитом і зупиняється за хвилину після закриття вікна налаштувань.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/settings-app/backend.py"
    property bool wanted: false            // вікно відкрите або щойно було
    property bool ready: false
    property int nextId: 1
    property var pending: ({})
    property var queue: []
    signal toast(string text)

    function request(obj, cb) {
        obj.id = root.nextId++
        if (cb) root.pending[obj.id] = cb
        root.wanted = true; idle.stop()
        if (root.ready) proc.write(JSON.stringify(obj) + "\n")
        else root.queue.push(obj)
    }
    function get(page, cb) { request({ op: "get", page: page }, cb) }
    function set(page, key, value, cb) { request({ op: "set", page: page, key: key, value: value }, cb) }
    function call(page, key, value, cb) { request({ op: "call", page: page, key: key, value: value ?? null }, cb) }
    function release() { idle.restart() }  // вікно закрито — зупинити згодом

    function onLine(line) {
        let m
        try { m = JSON.parse(line) } catch (e) { return }
        if (m.event === "ready") {
            root.ready = true
            for (const q of root.queue) proc.write(JSON.stringify(q) + "\n")
            root.queue = []
        } else if (m.event === "toast") {
            root.toast(m.data)
        } else if (m.id !== undefined) {
            const cb = root.pending[m.id]
            delete root.pending[m.id]
            if (!m.ok) { console.warn("settings backend:", m.error); root.toast("Помилка: " + m.error) }
            else if (cb) cb(m.result)
        }
    }

    Process {
        id: proc
        command: [root.script]
        running: root.wanted
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.onLine(line) }
        onExited: { root.ready = false; if (root.wanted) respawn.restart() }   // упав або оновився — підняти знову
    }
    Timer { id: respawn; interval: 500; onTriggered: { proc.running = false; proc.running = root.wanted } }
    Timer { id: idle; interval: 60000; onTriggered: root.wanted = false }
}
