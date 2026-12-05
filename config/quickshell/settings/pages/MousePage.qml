// Миша й тачпад: чутливість кожного пристрою, прокручування, фокус за курсором, жести тачпада.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Миша й тачпад"
    property var st: null
    readonly property var o: st ? st.opts : ({})
    Component.onCompleted: SettingsBackend.get("mouse", r => page.st = r)
    function set(k, v) { SettingsBackend.set("mouse", k, v, r => page.st = r) }

    SGroup {
        title: "Чутливість"
        description: "Окремо для кожного пристрою"
        Repeater {
            model: page.st ? page.st.devices : []
            delegate: SRow {
                required property var modelData
                icon: modelData.touchpad ? "touchpad_mouse" : "mouse"
                title: modelData.title
                subtitle: modelData.connected ? "" : "не підключено"
                SSlider {
                    width: 280
                    from: -1; to: 1; step: 0.05
                    value: modelData.sensitivity
                    format: v => (v > 0 ? "+" : "") + v.toFixed(2)
                    onCommitted: v => page.set("sens." + modelData.name, v)
                }
            }
        }
    }
    SGroup {
        title: "Миша"
        SRow { icon: "swipe_vertical"; title: "Природне прокручування"; subtitle: "Вміст рухається за пальцем"
               SSwitch { checked: !!page.o["input:natural_scroll"]; onToggled: v => page.set("opt.input:natural_scroll", v) } }
        SRow {
            icon: "ads_click"
            title: "Фокус за курсором"
            SDropdown { model: [["Вимкнено", 0], ["Завжди", 1], ["Лише клавіатура", 2]]; value: page.o["input:follow_mouse"]
                        onActivated: v => page.set("opt.input:follow_mouse", v) }
        }
    }
    SGroup {
        title: "Тачпад"
        SRow { title: "Природне прокручування"
               SSwitch { checked: !!page.o["input:touchpad:natural_scroll"]; onToggled: v => page.set("opt.input:touchpad:natural_scroll", v) } }
        SRow { title: "Дотик — клік"
               SSwitch { checked: !!page.o["input:touchpad:tap_to_click"]; onToggled: v => page.set("opt.input:touchpad:tap_to_click", v) } }
        SRow { title: "Вимикати під час набору"
               SSwitch { checked: !!page.o["input:touchpad:disable_while_typing"]; onToggled: v => page.set("opt.input:touchpad:disable_while_typing", v) } }
        SRow { title: "Клік двома пальцями — правий"
               SSwitch { checked: !!page.o["input:touchpad:clickfinger_behavior"]; onToggled: v => page.set("opt.input:touchpad:clickfinger_behavior", v) } }
        SRow {
            title: "Швидкість прокручування"
            SSlider { width: 280; from: 0.1; to: 2; step: 0.05; value: page.o["input:touchpad:scroll_factor"] ?? 1
                      format: v => "×" + v.toFixed(2); onCommitted: v => page.set("opt.input:touchpad:scroll_factor", v) }
        }
    }
}
