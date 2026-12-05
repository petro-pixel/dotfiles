// Статуси: мережа, Bluetooth, гучність, яскравість, батарея — усе нативно, без скриптів.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.services
import qs.widgets

Island {
    id: root
    visible: ["network", "bluetooth", "volume", "brightness", "battery"].some(k => Config.mod(k))
    padding: 3
    readonly property string hypr: Quickshell.env("HOME") + "/.config/hypr"
    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }

    // ── мережа ──
    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wiredDev: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var wifiNet: wifiDev ? wifiDev.networks.values.find(n => n.connected) ?? null : null
    Chip {
        visible: Config.mod("network")
        readonly property real sig: root.wifiNet ? root.wifiNet.signalStrength : 0
        symbol: root.wiredDev ? "lan"
              : root.wifiNet ? ["network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "signal_wifi_4_bar"][Math.min(3, Math.floor(sig * 4))]
              : "wifi_off"
        symbolFill: 1
        fg: root.wiredDev || root.wifiNet ? Theme.surfaceFg : Theme.outline
        tooltip: root.wiredDev ? "Дротова мережа"
               : root.wifiNet ? `${root.wifiNet.name} (${Math.round(sig * 100)}%)` : "Немає мережі"
        onClicked: root.run(`${root.hypr}/settings-app/hyprsettings.py network`)
        onRightClicked: root.run(`${root.hypr}/scripts/settings.sh wifi`)   // правий клік — GNOME, як у кнопки ⚙
    }

    // ── Bluetooth ──
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btConnected: Bluetooth.devices.values.filter(d => d.connected)
    Chip {
        visible: Config.mod("bluetooth")
        symbol: !root.bt || !root.bt.enabled ? "bluetooth_disabled" : root.btConnected.length ? "bluetooth_connected" : "bluetooth"
        symbolFill: root.btConnected.length ? 1 : 0
        text: root.btConnected.length ? root.btConnected.length : ""
        fg: !root.bt || !root.bt.enabled ? Theme.outline
          : root.btConnected.length ? Theme.primaryContainerFg : Theme.primary
        bg: root.btConnected.length ? Theme.primaryContainer : "transparent"
        tooltip: !root.bt || !root.bt.enabled ? "Bluetooth вимкнено"
               : root.btConnected.length ? "Bluetooth:\n" + root.btConnected.map(d => d.name + (d.batteryAvailable ? `  ${Math.round(d.battery * 100)}%` : "")).join("\n")
               : "Bluetooth увімкнено"
        onClicked: root.run(`${root.hypr}/settings-app/hyprsettings.py bluetooth`)
        onRightClicked: if (root.bt) root.bt.enabled = !root.bt.enabled
    }

    // ── гучність ──
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    Chip {
        visible: Config.mod("volume")
        readonly property real vol: root.sink?.audio?.volume ?? 0
        readonly property bool muted: root.sink?.audio?.muted ?? false
        symbol: muted ? "volume_off" : vol === 0 ? "volume_mute" : vol < 0.5 ? "volume_down" : "volume_up"
        symbolFill: 1
        text: muted ? "вимк." : Math.round(vol * 100) + "%"
        fg: muted ? Theme.outline : Theme.surfaceFg
        tooltip: (root.sink?.description ?? "") + "\nГучність: " + Math.round(vol * 100) + "%"
        onClicked: root.run(`${root.hypr}/settings-app/hyprsettings.py sound`)
        onRightClicked: if (root.sink) root.sink.audio.muted = !muted
        onScrolled: d => root.run(`${root.hypr}/scripts/volume.sh ${d > 0 ? "up" : "down"}`)
    }

    // ── яскравість (sysfs не шле inotify → читаємо файл раз на 2 с, це не процес) ──
    property real bright: 0
    FileView { id: brCur; path: "/sys/class/backlight/amdgpu_bl1/brightness"; blockLoading: true }
    FileView { id: brMax; path: "/sys/class/backlight/amdgpu_bl1/max_brightness"; blockLoading: true }
    function readBright() { brCur.reload(); root.bright = parseInt(brCur.text()) / Math.max(1, parseInt(brMax.text())) }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.readBright() }
    Chip {
        visible: Config.mod("brightness")
        symbol: root.bright < 0.34 ? "brightness_low" : root.bright < 0.67 ? "brightness_medium" : "brightness_high"
        symbolFill: 1
        text: Math.round(root.bright * 100) + "%"
        tooltip: "Яскравість: " + Math.round(root.bright * 100) + "%"
        onScrolled: d => { root.run(`${root.hypr}/scripts/brightness.sh ${d > 0 ? "up" : "down"}`); briefRead.restart() }
        Timer { id: briefRead; interval: 150; onTriggered: root.readBright() }
    }

    // ── батарея ──
    readonly property var bat: UPower.displayDevice
    Chip {
        id: batChip
        readonly property real pct: (root.bat?.percentage ?? 0) * 100
        readonly property bool charging: root.bat?.state === UPowerDeviceState.Charging || root.bat?.state === UPowerDeviceState.FullyCharged
        readonly property bool plugged: !UPower.onBattery
        readonly property bool critical: !plugged && pct <= 10
        readonly property bool warning: !plugged && pct <= 25
        visible: (root.bat?.isLaptopBattery ?? false) && Config.mod("battery")
        symbol: charging ? "battery_charging_full" : plugged ? "power" : critical ? "battery_alert"
              : ["battery_0_bar", "battery_1_bar", "battery_2_bar", "battery_3_bar", "battery_4_bar", "battery_5_bar", "battery_6_bar", "battery_full"][Math.min(7, Math.floor(pct / 12.5))]
        symbolFill: 1
        text: Math.round(pct) + "%"
        fg: critical ? Theme.errorContainerFg : warning ? Theme.tertiaryContainerFg : plugged ? Theme.tertiary : Theme.surfaceFg
        bg: critical ? (blink.on ? Theme.error : Theme.errorContainer) : warning ? Theme.tertiaryContainer : "transparent"
        tooltip: {
            const t = charging ? root.bat.timeToFull : root.bat?.timeToEmpty ?? 0
            const hm = t > 0 ? `${Math.floor(t / 3600)} год ${Math.floor(t % 3600 / 60)} хв ${charging ? "до повного" : "залишилось"}\n` : ""
            return hm + "Заряд: " + Math.round(pct) + "%" + (root.bat?.healthSupported ? `  Знос: ${Math.round(100 - root.bat.healthPercentage)}%` : "")
        }
        Timer { id: blink; property bool on: false; interval: 1000; repeat: true; running: batChip.critical; onTriggered: on = !on }
    }
}
