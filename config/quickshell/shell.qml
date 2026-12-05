//@ pragma UseQApplication
// Quickshell — оболонка робочого столу. План і стан переходу: PLAN.md
// Перемикач: ~/.config/hypr/scripts/shell.sh quickshell|waybar
import QtQuick
import Quickshell
import Quickshell.Io
import qs.bar
import qs.notifs
import qs.osd
import qs.menu
import qs.session
import qs.lock
import qs.gamecenter
import qs.services
import qs.settings

ShellRoot {
    id: shell
    property bool barVisible: true

    Variants {
        model: shell.barVisible ? Quickshell.screens : []
        Bar {}
    }

    Popups {}
    Center {}
    Osd {}
    Menu {}
    Launcher {}
    PowerMenu {}
    Lock {}
    Settings {}
    GameCenter {}

    // qs ipc call bar toggle|show|hide   (напр. board.py present on/off)
    IpcHandler {
        target: "bar"
        function toggle(): void { shell.barVisible = !shell.barVisible }
        function show(): void { shell.barVisible = true }
        function hide(): void { shell.barVisible = false }
    }

    // Notifs — singleton; звертання тут гарантує, що сервер сповіщень стартує одразу
    Component.onCompleted: Notifs.dnd
}
