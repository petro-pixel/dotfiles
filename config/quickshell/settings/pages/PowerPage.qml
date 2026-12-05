// Живлення: батарея (живо з UPower), режим, простій (hypridle), автоперемикання від зарядки, ігровий режим.
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Живлення"
    property var st: null
    Component.onCompleted: SettingsBackend.get("power", r => page.st = r)
    function set(k, v) { SettingsBackend.set("power", k, v, r => page.st = r) }

    readonly property var bat: UPower.displayDevice
    readonly property bool charging: bat?.state === UPowerDeviceState.Charging
    readonly property bool full: bat?.state === UPowerDeviceState.FullyCharged
    function dur(s) {
        if (!s || s <= 0) return ""
        const h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60)
        return (h ? h + " год " : "") + m + " хв"
    }
    readonly property var profiles: [["Економія", "power-saver", "eco"], ["Баланс", "balanced", "balance"], ["Швидкодія", "performance", "bolt"]]

    SGroup {
        title: "Батарея"
        visible: page.bat?.isLaptopBattery ?? false
        SRow {
            icon: page.charging ? "battery_charging_full" : "battery_full"
            title: Math.round((page.bat?.percentage ?? 0) * 100) + "%"
            subtitle: page.full ? "Повністю заряджено" : page.charging ? "Заряджається" : "Від батареї"
            WavyBar {
                width: 200
                anchors.verticalCenter: parent.verticalCenter
                value: page.bat?.percentage ?? 0
                thickness: 6; amplitude: 3.5
                moving: page.charging
            }
        }
        SRow {
            visible: text !== ""
            readonly property string text: page.charging ? page.dur(page.bat?.timeToFull) : page.dur(page.bat?.timeToEmpty)
            title: page.charging ? "До повного заряду" : "Залишилось часу"
            subtitle: text
        }
        SRow {
            visible: page.bat?.healthSupported ?? false
            title: "Стан батареї"
            subtitle: "Ємність " + Math.round(page.bat?.healthPercentage ?? 0) + "% від початкової"
        }
    }

    SGroup {
        title: "Режим живлення"
        SSegmented {
            Layout.fillWidth: true
            model: page.profiles
            value: page.st?.profile
            onActivated: v => page.set("profile", v)
        }
    }

    SGroup {
        title: "Простій"
        description: "Що робити, коли комп'ютером не користуються"
        Repeater {
            model: [["dim", "Притушити екран", "brightness_low"], ["lock", "Заблокувати", "lock"],
                    ["off", "Вимкнути екран", "desktop_windows"], ["suspend", "Сон", "bedtime"]]
            delegate: SRow {
                required property var modelData
                icon: modelData[2]
                title: modelData[1]
                SDropdown {
                    readonly property int cur: page.st ? page.st.idle[modelData[0]] : 0
                    model: page.st ? (page.st.idleSteps.some(s => s[1] === cur) ? page.st.idleSteps
                                      : page.st.idleSteps.concat([[Math.floor(cur / 60) + " хв " + (cur % 60 ? cur % 60 + " с" : ""), cur]])) : []
                    value: cur
                    onActivated: v => page.set("idle." + modelData[0], v)
                }
            }
        }
        SRow {
            title: "Засинати й на зарядці"
            subtitle: "Інакше сон лише від батареї"
            SSwitch { checked: page.st?.suspendOnAc ?? false; onToggled: v => page.set("suspendOnAc", v) }
        }
    }

    SGroup {
        title: "Автоматично від зарядки"
        description: "Режим живлення сам змінюється, коли підключаєш або відключаєш зарядку"
        SRow {
            title: "Перемикати автоматично"
            SSwitch { checked: page.st?.auto.AUTO === "1"; onToggled: v => page.set("auto.AUTO", v) }
        }
        SRow {
            visible: page.st?.auto.AUTO === "1"
            title: "Від батареї"
            SDropdown { model: page.profiles; value: page.st?.auto.BAT_PROFILE; onActivated: v => page.set("auto.BAT_PROFILE", v) }
        }
        SRow {
            visible: page.st?.auto.AUTO === "1"
            title: "На зарядці"
            SDropdown { model: page.profiles; value: page.st?.auto.AC_PROFILE; onActivated: v => page.set("auto.AC_PROFILE", v) }
        }
        SRow {
            title: "Без розмиття й тіней від батареї"
            subtitle: "Економить заряд"
            SSwitch { checked: page.st?.auto.BAT_LITE === "1"; onToggled: v => page.set("auto.BAT_LITE", v) }
        }
    }

    SGroup {
        title: "Ігровий режим"
        description: "Без анімацій і розмиття, «Швидкодія» і «Не турбувати» (Win+G)"
        SRow {
            icon: "sports_esports"
            title: "Вмикати автоматично в іграх"
            subtitle: "Steam, Minecraft, Sober — після виходу все повертається"
            SSwitch { checked: page.st?.gameAuto ?? false; onToggled: v => page.set("gameAuto", v) }
        }
    }
}
