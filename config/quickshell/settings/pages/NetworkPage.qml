// Wi‑Fi: увімкнення, дротова мережа, доступні мережі (сила сигналу, захист, збережені), підключення
// з паролем прямо в рядку, відключення, «забути»; хто використовує мережу (дані демона ігрового центру).
// Усе наживо через сервіс Networking Quickshell (NetworkManager).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Wi‑Fi"
    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wired: Networking.devices.values.filter(d => d.type === DeviceType.Wired)
    readonly property bool on: Networking.wifiEnabled
    // Сортування стабільне: смужки сигналу (а не точне значення), потім назва; поки курсор над списком —
    // порядок заморожено, щоб рядок не «втік» з-під кліку (інакше легко підключитися не до тієї мережі).
    readonly property var all: (wifiDev ? wifiDev.networks.values : []).filter(n => n.name)
    function bars(n) { return Math.min(3, Math.floor(n.signalStrength * 4)) }
    readonly property var sorted: all.slice().sort((a, b) => (b.connected - a.connected) || (b.known - a.known)
                                                   || (page.bars(b) - page.bars(a)) || a.name.localeCompare(b.name))
    property var frozen: []
    readonly property bool hoverList: listHover.hovered
    onHoverListChanged: if (hoverList) frozen = sorted.map(n => n.name)
    readonly property var nets: (hoverList && frozen.length
        ? frozen.map(nm => all.find(n => n.name === nm)).filter(n => n).concat(all.filter(n => !frozen.includes(n.name)))
        : sorted).slice(0, 15)
    property string askPsk: ""          // мережа, для якої розкрито поле пароля
    property string forgetArmed: ""
    property string pending: ""         // мережа, до якої щойно підключаємося (для повідомлення про результат)

    function open(n) { return n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe }
    function psk(n) { return [WifiSecurityType.Sae, WifiSecurityType.Wpa2Psk, WifiSecurityType.WpaPsk, WifiSecurityType.StaticWep].includes(n.security) }
    function sigIcon(s) { return ["network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "signal_wifi_4_bar"][Math.min(3, Math.floor(s * 4))] }
    function rate(b) { return b >= 1e6 ? (b / 1e6).toFixed(1) + " МБ/с" : b >= 1e3 ? Math.round(b / 1e3) + " КБ/с" : Math.round(b) + " Б/с" }
    function activate(n) {
        if (n.connected) return
        if (n.known || page.open(n)) { page.pending = n.name; n.connect(); return }
        if (page.psk(n)) { page.askPsk = page.askPsk === n.name ? "" : n.name; return }
        Quickshell.execDetached(["nm-connection-editor"])      // корпоративні (EAP) мережі
    }

    // сканування лише поки сторінка відкрита
    Binding { target: page.wifiDev; property: "scannerEnabled"; value: true; when: page.wifiDev !== null && page.on }

    SGroup {
        SRow {
            icon: page.on ? "wifi" : "wifi_off"
            title: "Wi‑Fi"
            subtitle: !Networking.wifiHardwareEnabled ? "Вимкнено апаратно (режим «у літаку»?)" : page.on ? "Увімкнено" : "Вимкнено"
            SSwitch { enabled: Networking.wifiHardwareEnabled; checked: page.on; onToggled: v => Networking.wifiEnabled = v }
        }
        Repeater {
            model: page.wired
            delegate: SRow {
                required property var modelData
                icon: "lan"
                title: "Дротова мережа"
                subtitle: modelData.connected ? "Підключено" + (modelData.linkSpeed ? " · " + modelData.linkSpeed + " Мбіт/с" : "")
                        : modelData.hasLink ? "Кабель підключено" : "Кабель не підключено"
            }
        }
    }

    SGroup {
        visible: page.on
        title: "Доступні мережі"
        HoverHandler { id: listHover }
        Repeater {
            model: page.nets
            delegate: ColumnLayout {
                id: nd
                required property var modelData
                Layout.fillWidth: true
                spacing: 2
                // SGroup рахує краї за дітьми з segFirst/segLast — пробрасываємо до рядків
                property bool segFirst: true
                property bool segLast: true
                SRow {
                    segFirst: nd.segFirst
                    segLast: nd.segLast && page.askPsk !== nd.modelData.name
                    icon: page.sigIcon(nd.modelData.signalStrength)
                    title: nd.modelData.name
                    subtitle: nd.modelData.stateChanging ? "Підключення…"
                            : nd.modelData.connected ? "Підключено"
                            : page.forgetArmed === nd.modelData.name ? "Натисніть кошик ще раз, щоб забути мережу"
                            : nd.modelData.known ? "Збережена" : page.open(nd.modelData) ? "Відкрита мережа" : ""
                    highlighted: page.forgetArmed === nd.modelData.name
                    clickable: !nd.modelData.connected
                    onClicked: page.activate(nd.modelData)
                    Symbol { visible: !page.open(nd.modelData); anchors.verticalCenter: parent.verticalCenter
                             name: "lock"; size: 18; fill: 1; color: Theme.surfaceVariantFg }
                    SButton { visible: nd.modelData.connected; anchors.verticalCenter: parent.verticalCenter
                              kind: "tonal"; text: "Відключити"; onClicked: nd.modelData.disconnect() }
                    SIconButton {
                        visible: nd.modelData.known
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "delete"; tooltip: "Забути мережу"
                        fg: page.forgetArmed === nd.modelData.name ? Theme.error : Theme.surfaceVariantFg
                        onClicked: {
                            if (page.forgetArmed === nd.modelData.name) { page.forgetArmed = ""; nd.modelData.forget() }
                            else { page.forgetArmed = nd.modelData.name; armT.restart() }
                        }
                    }
                }
                SRow {   // пароль — прямо під мережею
                    visible: page.askPsk === nd.modelData.name
                    segFirst: false
                    segLast: nd.segLast
                    title: ""
                    onVisibleChanged: if (visible) pw.focusField()
                    STextField {
                        id: pw
                        width: 300
                        anchors.verticalCenter: parent.verticalCenter
                        placeholder: "Пароль"
                        password: true
                        onAccepted: t => connectBtn.clicked()
                    }
                    SButton {
                        id: connectBtn
                        anchors.verticalCenter: parent.verticalCenter
                        kind: "filled"; text: "Підключитися"
                        onClicked: if (pw.text.length >= 8 || nd.modelData.security === WifiSecurityType.StaticWep) {
                            page.pending = nd.modelData.name
                            nd.modelData.connectWithPsk(pw.text); pw.text = ""; page.askPsk = ""
                        } else SettingsBackend.toast("Пароль Wi‑Fi — щонайменше 8 символів")
                    }
                }
                Connections {   // результат підключення
                    target: nd.modelData
                    function onConnectedChanged() {
                        if (nd.modelData.connected && page.pending === nd.modelData.name) { page.pending = ""; SettingsBackend.toast("Підключено до " + nd.modelData.name) }
                    }
                    function onStateChangingChanged() {
                        if (!nd.modelData.stateChanging && !nd.modelData.connected && page.pending === nd.modelData.name) {
                            page.pending = ""; SettingsBackend.toast("Не вдалося підключитися — невірний пароль?")
                        }
                    }
                }
            }
        }
        SRow { visible: page.nets.length === 0; icon: "wifi_find"; title: "Пошук мереж…" }
        Timer { id: armT; interval: 4000; onTriggered: page.forgetArmed = "" }
    }

    SGroup {
        id: hg
        title: "Хто використовує мережу"
        description: "Швидкість TCP-з'єднань кожної програми (ігри й відеодзвінки через UDP рахуються лише в «Усього»)"
        readonly property var na: gcState.data.net_apps ?? ({})
        readonly property var apps: (na.apps ?? []).filter(a => a[1] + a[2] >= 200).slice(0, 8)
        JsonFile { id: gcState; path: Quickshell.env("XDG_RUNTIME_DIR") + "/gamecenter.json"; fallbackMs: 2000 }
        SRow {
            visible: !!hg.na.total
            icon: "swap_vert"
            title: "Усього"
            Text { anchors.verticalCenter: parent.verticalCenter
                   text: hg.na.total ? "↓ " + page.rate(hg.na.total[0]) + "   ↑ " + page.rate(hg.na.total[1]) : ""
                   color: Theme.surfaceVariantFg; font: Qt.font({ family: Theme.font, pixelSize: 13, weight: Font.Medium }) }
        }
        Repeater {
            model: hg.apps
            delegate: SRow {
                required property var modelData
                image: modelData[0].toLowerCase()
                title: modelData[0]
                Text { anchors.verticalCenter: parent.verticalCenter
                       text: "↓ " + page.rate(modelData[1]) + "   ↑ " + page.rate(modelData[2])
                       color: Theme.surfaceVariantFg; font: Qt.font({ family: Theme.font, pixelSize: 13, weight: Font.Medium }) }
            }
        }
        SRow { visible: hg.apps.length === 0; icon: "cloud_done"; title: "Зараз ніхто активно не качає" }
    }

    SGroup {
        SRow { icon: "open_in_new"; title: "Додаткові параметри мережі"; subtitle: "VPN, проксі, дротова мережа"; clickable: true
               onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/settings.sh", "network"]) }
        SRow { icon: "tune"; title: "Редактор з'єднань"; clickable: true; onClicked: Quickshell.execDetached(["nm-connection-editor"]) }
    }
}
