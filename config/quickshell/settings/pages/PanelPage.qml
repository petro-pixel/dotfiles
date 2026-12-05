// Панель (Quickshell): оболонка й екран блокування, розміщення, робочі столи, годинник, модулі.
// Пише quickshell/settings.json — панель стежить за файлом і змінюється одразу.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Панель"
    property var st: null
    readonly property var c: st ? st.cfg : null
    Component.onCompleted: SettingsBackend.get("panel", r => page.st = r)
    function set(k, v) { SettingsBackend.set("panel", k, v, r => page.st = r) }

    SGroup {
        title: "Оболонка"
        description: "Панель, сповіщення, OSD, меню й ці налаштування"
        SRow {
            icon: "dock_to_bottom"
            title: "Оболонка"
            subtitle: "Waybar + SwayNC — стара; перемикання закриє це вікно"
            SDropdown { model: [["Quickshell", "quickshell"], ["Waybar + SwayNC", "waybar"]]; value: page.st?.shell
                        onActivated: v => page.set("shell", v) }
        }
        SRow {
            icon: "lock"
            title: "Екран блокування"
            subtitle: "Перш ніж обрати Quickshell, перевірте пароль"
            SDropdown { model: [["Quickshell", "quickshell"], ["hyprlock", "hyprlock"]]; value: page.st?.lockEngine
                        onActivated: v => page.set("lockEngine", v) }
        }
        SRow {
            icon: "key"
            title: "Перевірити екран блокування"
            subtitle: "Заблокує й сам розблокує через 20 с — лише перевірка пароля"
            clickable: true
            onClicked: SettingsBackend.call("panel", "testLock")
        }
    }

    SGroup {
        title: "Розміщення"
        SRow {
            title: "Положення панелі"
            SSegmented { width: 240; model: [["Згори", "top", "vertical_align_top"], ["Знизу", "bottom", "vertical_align_bottom"]]
                         value: page.c?.position; onActivated: v => page.set("qs.position", v) }
        }
        SRow {
            title: "Висота"
            SStepper { from: 28; to: 56; step: 2; suffix: " px"; value: page.c?.height ?? 38; onMoved: v => page.set("qs.height", v) }
        }
        SRow {
            title: "Непрозорість острівців"
            SSlider {
                width: 300
                from: 0.3; to: 1; step: 0.02
                value: page.c?.opacity ?? 0.78
                // живий попередній перегляд: пишемо не частіше ніж раз на 120 мс
                onMoved: v => { opT.v = v; opT.restart() }
                onCommitted: v => { opT.stop(); page.set("qs.opacity", Math.round(v * 100) / 100) }
                Timer { id: opT; property real v; interval: 120; onTriggered: page.set("qs.opacity", Math.round(v * 100) / 100) }
            }
        }
    }

    SGroup {
        title: "Робочі столи"
        SRow {
            title: "Завжди показувати"
            subtitle: "навіть порожні"
            SStepper { from: 1; to: 10; value: page.c?.workspaces ?? 5; onMoved: v => page.set("qs.workspaces", v) }
        }
        SRow {
            title: "Вигляд"
            SSegmented { width: 240; model: [["Номери", "numbers", "looks_one"], ["Крапки", "dots", "more_horiz"]]
                         value: page.c?.workspaceStyle; onActivated: v => page.set("qs.workspaceStyle", v) }
        }
    }

    SGroup {
        title: "Годинник"
        description: "Формат 24/12 год — у «Користувач і час»"
        SRow { title: "Секунди"
               SSwitch { checked: page.c?.clockSeconds ?? false; onToggled: v => page.set("qs.clockSeconds", v) } }
        SRow { title: "Дата поруч із часом"; subtitle: "Напр. «пт, 4 груд  20:45»"
               SSwitch { checked: page.c?.clockDate ?? false; onToggled: v => page.set("qs.clockDate", v) } }
    }

    Repeater {
        model: page.st ? page.st.groups : []
        delegate: SGroup {
            id: mg
            required property var modelData
            title: modelData[0]
            Repeater {
                model: mg.modelData[1]
                delegate: SRow {
                    required property var modelData
                    title: modelData[1]
                    SSwitch { checked: modelData[2]; onToggled: v => page.set("mod." + modelData[0], v) }
                }
            }
            SRow {
                visible: mg.modelData[0] === "Ліворуч"
                title: "Ширина назви вікна"
                SStepper { from: 120; to: 700; step: 10; suffix: " px"; value: page.c?.titleWidth ?? 330; onMoved: v => page.set("qs.titleWidth", v) }
            }
        }
    }

    SGroup {
        SRow { icon: "restart_alt"; title: "Скинути панель до початкового стану"; clickable: true
               onClicked: SettingsBackend.call("panel", "reset", null, r => page.st = r) }
    }
}
