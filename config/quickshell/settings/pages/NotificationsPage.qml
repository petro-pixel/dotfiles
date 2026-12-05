// Сповіщення: «Не турбувати», час показу й положення спливаючих (config.json, спільний із swaync).
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Сповіщення"
    property var st: null
    Component.onCompleted: SettingsBackend.get("notifications", r => page.st = r)
    function set(k, v) { SettingsBackend.set("notifications", k, v, r => page.st = r) }

    SGroup {
        SRow {
            icon: "do_not_disturb_on"
            title: "Не турбувати"
            subtitle: "Сповіщення не спливають, але зберігаються в центрі"
            SSwitch { checked: Notifs.dnd; onToggled: v => Notifs.dnd = v }
        }
    }
    SGroup {
        title: "Спливаючі сповіщення"
        SRow {
            icon: "timer"
            title: "Час показу"
            SStepper { from: 2; to: 30; value: page.st?.timeout ?? 6; suffix: " с"; onMoved: v => page.set("timeout", v) }
        }
        SRow {
            icon: "place"
            title: "Положення"
            SDropdown { model: page.st?.positions ?? []; value: page.st?.position; onActivated: v => page.set("position", v) }
        }
    }
    SGroup {
        SRow { icon: "notifications"; title: "Відкрити центр сповіщень"; subtitle: "Win + N"; clickable: true
               onClicked: Notifs.centerOpen = true }
        SRow { icon: "clear_all"; title: "Очистити всі сповіщення"; clickable: true
               onClicked: SettingsBackend.call("notifications", "clear") }
    }
}
