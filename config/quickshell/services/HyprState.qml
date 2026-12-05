pragma Singleton
// Стан Hyprland для панелі.
// Чому не Hyprland.workspaces/monitors: у quickshell 0.3 з Lua-конфігом Hyprland 0.56 запити
// j/workspaces, j/monitors розбираються в порожнечу (події socket2 при цьому працюють).
// Тож: слухаємо події → перечитуємо `hyprctl -j` лише коли щось змінилось (з дебаунсом).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property var workspaces: []          // [{id, name, monitor, windows, urgent}]
    property var activeByMonitor: ({})   // "eDP-1" → id активного робочого столу
    property string focusedMonitor: ""
    property string activeTitle: ""
    property string activeClass: ""

    function dispatch(lua) { Quickshell.execDetached(["hyprctl", "dispatch", lua]) }
    function focusWorkspace(w) { dispatch(`hl.dsp.focus({ workspace = "${w}" })`) }

    readonly property var refreshOn: ["workspace", "workspacev2", "createworkspace", "createworkspacev2",
        "destroyworkspace", "destroyworkspacev2", "moveworkspace", "moveworkspacev2", "focusedmon", "focusedmonv2",
        "openwindow", "closewindow", "movewindow", "movewindowv2", "monitoradded", "monitoraddedv2",
        "monitorremoved", "monitorremovedv2", "renameworkspace"]

    Connections {
        target: Hyprland
        function onRawEvent(e) {
            if (e.name === "activewindow") {
                const i = e.data.indexOf(",")
                root.activeClass = e.data.slice(0, i)
                root.activeTitle = e.data.slice(i + 1)
            }
            if (root.refreshOn.includes(e.name)) debounce.restart()
        }
    }
    Timer { id: debounce; interval: 40; onTriggered: { wsProc.running = true; monProc.running = true } }

    Process {
        id: wsProc
        command: ["hyprctl", "-j", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.workspaces = JSON.parse(text).map(w => ({ id: w.id, name: w.name, monitor: w.monitor,
                        windows: w.windows }))
                } catch (e) {}
            }
        }
    }
    Process {
        id: monProc
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const m = JSON.parse(text), a = {}
                    m.forEach(x => { a[x.name] = x.activeWorkspace.id; if (x.focused) root.focusedMonitor = x.name })
                    root.activeByMonitor = a
                } catch (e) {}
            }
        }
    }
    Process {
        id: winProc
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: { try { const w = JSON.parse(text); root.activeTitle = w.title || ""; root.activeClass = w.class || "" } catch (e) {} }
        }
    }
    Component.onCompleted: { wsProc.running = true; monProc.running = true; winProc.running = true }
}
