// Телефон (KDE Connect): спарені телефони, мережа й заряд, знайти телефон, буфер обміну, файли, SMS.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Телефон"
    subtitle: "KDE Connect: телефон і ПК мають бути в одній Wi‑Fi"
    property var st: null
    property bool refreshing: false
    Component.onCompleted: SettingsBackend.get("phone", r => page.st = r)
    function refresh() { page.refreshing = true; SettingsBackend.call("phone", "refresh", null, r => { page.st = r; page.refreshing = false }) }

    SGroup {
        visible: page.st && !page.st.installed
        SRow { icon: "error"; title: "KDE Connect не встановлено"; subtitle: "sudo apt install kdeconnect" }
    }

    Repeater {
        model: page.st ? page.st.devices : []
        delegate: SGroup {
            id: dg
            required property var modelData
            readonly property bool on: modelData.reachable
            SRow {
                icon: "smartphone"
                title: dg.modelData.name
                subtitle: !dg.on ? "Не в мережі" : "У мережі" + (dg.modelData.battery >= 0 ? " · батарея " + dg.modelData.battery + "%" + (dg.modelData.charging ? " (заряджається)" : "") : "")
                WavyBar {
                    visible: dg.on && dg.modelData.battery >= 0
                    width: 140
                    anchors.verticalCenter: parent.verticalCenter
                    value: dg.modelData.battery / 100
                    thickness: 6; amplitude: 3
                    moving: dg.modelData.charging
                }
            }
            Repeater {
                model: dg.on ? [["ring", "Знайти телефон", "Телефон задзвонить, навіть у беззвучному", "ring_volume"],
                                ["clip", "Надіслати буфер обміну", "", "content_paste_go"],
                                ["files", "Надіслати файли", "", "upload_file"],
                                ["sms", "Повідомлення SMS", "", "sms"]] : []
                delegate: SRow {
                    required property var modelData
                    icon: modelData[3]
                    title: modelData[1]
                    subtitle: modelData[2]
                    clickable: true
                    onClicked: SettingsBackend.call("phone", modelData[0], dg.modelData.id)
                }
            }
        }
    }

    SGroup {
        visible: page.st?.installed ?? false
        SRow {
            visible: (page.st?.devices.length ?? 0) === 0
            icon: "phonelink_off"
            title: "Немає спарених телефонів"
            subtitle: "Встанови KDE Connect на телефон і спаруй через «Відкрити KDE Connect»"
        }
        SRow { icon: "refresh"; title: page.refreshing ? "Шукаю телефон…" : "Оновити"; clickable: !page.refreshing; onClicked: page.refresh() }
        SRow { icon: "open_in_new"; title: "Відкрити KDE Connect"; subtitle: "Спарювання, плагіни, дозволи"; clickable: true
               onClicked: SettingsBackend.call("phone", "app") }
    }
}
