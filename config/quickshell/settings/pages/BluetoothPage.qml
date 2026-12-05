// Bluetooth: увімкнення, спарені пристрої (стан, заряд, підключити/відключити/забути), пошук і спарювання нових.
// Усе наживо через сервіс Bluetooth Quickshell (BlueZ); спарювання — через бекенд (bluetoothctl з агентом).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Bluetooth"
    readonly property var ad: Bluetooth.defaultAdapter
    readonly property bool on: ad?.enabled ?? false
    readonly property var all: ad ? ad.devices.values : []
    readonly property var paired: all.filter(d => d.paired || d.bonded)
                                     .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    // безіменні маячки (ім'я = MAC) — шум
    readonly property var found: all.filter(d => !d.paired && !d.bonded && d.name && d.name.replace(/-/g, ":") !== d.address)
    property var pairing: ({})          // MAC → іде спарювання
    property string forgetArmed: ""     // MAC, для якого «Забути» чекає підтвердження

    function sym(d) {
        const i = d.icon || ""
        return i.includes("headset") || i.includes("headphone") ? "headphones"
             : i.includes("audio") ? "speaker" : i.includes("mouse") ? "mouse" : i.includes("keyboard") ? "keyboard"
             : i.includes("phone") ? "smartphone" : i.includes("gaming") ? "sports_esports" : i.includes("computer") ? "computer"
             : "bluetooth"
    }
    function stateText(d) {
        if (d.state === BluetoothDeviceState.Connecting) return "Підключення…"
        if (d.state === BluetoothDeviceState.Disconnecting) return "Відключення…"
        return (d.connected ? "Підключено" : "Не підключено") + (d.batteryAvailable ? " · батарея " + Math.round(d.battery * 100) + "%" : "")
    }

    // пошук сам зупиняється за 30 с (і коли сторінку закрили)
    Timer { id: scanT; interval: 30000; onTriggered: if (page.ad) page.ad.discovering = false }
    Component.onDestruction: if (page.ad && page.ad.discovering) page.ad.discovering = false

    SGroup {
        SRow {
            icon: page.on ? "bluetooth" : "bluetooth_disabled"
            title: "Bluetooth"
            subtitle: !page.ad ? "Адаптер не знайдено" : page.on ? (page.ad.name || "Увімкнено") : "Вимкнено"
            SSwitch { enabled: !!page.ad; checked: page.on; onToggled: v => page.ad.enabled = v }
        }
    }

    SGroup {
        visible: page.on
        title: "Пристрої"
        Repeater {
            model: page.paired
            delegate: SRow {
                id: dr
                required property var modelData
                readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
                icon: page.sym(modelData)
                title: modelData.name
                subtitle: page.forgetArmed === modelData.address ? "Натисніть кошик ще раз, щоб забути пристрій" : page.stateText(modelData)
                highlighted: page.forgetArmed === modelData.address
                SButton {
                    anchors.verticalCenter: parent.verticalCenter
                    kind: modelData.connected ? "tonal" : "filled"
                    text: dr.busy ? "…" : modelData.connected ? "Відключити" : "Підключити"
                    onClicked: if (!dr.busy) { if (modelData.connected) modelData.disconnect(); else modelData.connect() }
                }
                SIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "delete"; tooltip: "Забути пристрій"
                    fg: page.forgetArmed === modelData.address ? Theme.error : Theme.surfaceVariantFg
                    onClicked: {
                        if (page.forgetArmed === modelData.address) { page.forgetArmed = ""; modelData.forget() }
                        else { page.forgetArmed = modelData.address; armT.restart() }
                    }
                }
            }
        }
        SRow { visible: page.paired.length === 0; icon: "bluetooth_searching"; title: "Немає спарених пристроїв" }
        Timer { id: armT; interval: 4000; onTriggered: page.forgetArmed = "" }
    }

    SGroup {
        visible: page.on
        title: "Нові пристрої"
        description: "Переведіть пристрій у режим спарювання (зазвичай — затиснути кнопку живлення)"
        SRow {
            icon: page.ad?.discovering ? "bluetooth_searching" : "search"
            title: page.ad?.discovering ? "Шукаю пристрої поруч…" : page.found.length ? "Знайдено: " + page.found.length : "Пошук пристроїв"
            SButton {
                anchors.verticalCenter: parent.verticalCenter
                kind: "tonal"
                text: page.ad?.discovering ? "Зупинити" : "Шукати"
                onClicked: { page.ad.discovering = !page.ad.discovering; if (page.ad.discovering) scanT.restart() }
            }
        }
        Repeater {
            model: page.found
            delegate: SRow {
                required property var modelData
                icon: page.sym(modelData)
                title: modelData.name
                subtitle: modelData.address
                SButton {
                    anchors.verticalCenter: parent.verticalCenter
                    kind: "filled"
                    text: page.pairing[modelData.address] ? "Спарювання…" : "Під'єднати"
                    onClicked: {
                        if (page.pairing[modelData.address]) return
                        const p = Object.assign({}, page.pairing); p[modelData.address] = true; page.pairing = p
                        const mac = modelData.address
                        SettingsBackend.call("bluetooth", "pair", { mac: mac, name: modelData.name },
                            () => { const q = Object.assign({}, page.pairing); delete q[mac]; page.pairing = q })
                    }
                }
            }
        }
    }
}
