// Клавіатура: розкладки (порядок, додати, прибрати), клавіша зміни мови, повтор клавіш.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Клавіатура"
    property var st: null
    Component.onCompleted: SettingsBackend.get("keyboard", r => page.st = r)
    function set(k, v) { SettingsBackend.set("keyboard", k, v, r => page.st = r) }
    readonly property var codes: st ? st.layouts.map(l => l[1]) : []
    function move(i) { const l = codes.slice(); [l[i - 1], l[i]] = [l[i], l[i - 1]]; set("layouts", l) }

    SGroup {
        title: "Розкладки"
        description: "Перша — типова"
        Repeater {
            model: page.st ? page.st.layouts : []
            delegate: SRow {
                required property var modelData
                required property int index
                icon: index === 0 ? "keyboard" : "language"
                title: modelData[0]
                subtitle: modelData[1] + (index === 0 ? " · типова" : "")
                SIconButton { visible: index > 0; icon: "arrow_upward"; tooltip: "Вище"; onClicked: page.move(index) }
                SIconButton { visible: page.codes.length > 1; icon: "delete"; tooltip: "Прибрати"
                              onClicked: page.set("layouts", page.codes.filter(c => c !== modelData[1])) }
            }
        }
        SRow {
            visible: (page.st?.available.length ?? 0) > 0
            icon: "add"
            title: "Додати розкладку"
            SDropdown { model: page.st?.available ?? []; value: null; placeholder: "Обрати"
                        onActivated: v => page.set("layouts", page.codes.concat([v])) }
        }
    }
    SGroup {
        title: "Перемикання"
        SRow {
            icon: "swap_horiz"
            title: "Клавіша зміни мови"
            SDropdown { model: page.st?.switchKeys ?? []; value: page.st?.switchKey; onActivated: v => page.set("switchKey", v) }
        }
    }
    SGroup {
        title: "Повтор клавіш"
        description: "Коли клавішу тримають натиснутою"
        SRow {
            title: "Затримка перед повтором"
            SStepper { from: 150; to: 1000; step: 25; suffix: " мс"; value: page.st?.repeatDelay ?? 600; onMoved: v => page.set("repeatDelay", v) }
        }
        SRow {
            title: "Швидкість повтору"
            subtitle: "символів за секунду"
            SStepper { from: 10; to: 80; value: page.st?.repeatRate ?? 25; onMoved: v => page.set("repeatRate", v) }
        }
    }
    SGroup {
        SRow { icon: "keyboard_command_key"; title: "Шпаргалка гарячих клавіш"; subtitle: "Win + /"; clickable: true
               onClicked: SettingsBackend.call("keyboard", "cheatsheet") }
    }
}
