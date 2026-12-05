// Звук: пристрої, гучність і мікрофон (живий рівень) — напряму з PipeWire (Quickshell), без опитування;
// режими Bluetooth-гарнітури й звуки системи — через бекенд; гучність кожної програми й хто слухає мікрофон.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Звук"
    property var st: null
    Component.onCompleted: SettingsBackend.get("sound", r => page.st = r)
    function set(k, v) { SettingsBackend.set("sound", k, v, r => page.st = r) }

    function cls(n) { return n?.properties?.["media.class"] ?? "" }
    function hidden(n) { return /^(soundpad_ns|output\.soundpad|input\.soundpad)|loopback/.test(n.name) }
    function label(n) { return n.description || n.nickname || n.name }
    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: nodes.filter(n => cls(n) === "Audio/Sink" && !hidden(n))
    readonly property var sources: nodes.filter(n => cls(n).startsWith("Audio/Source") && !hidden(n))
    readonly property var playing: nodes.filter(n => cls(n) === "Stream/Output/Audio" && !hidden(n) && !/^soundpad/.test(n.name))
    readonly property var recording: nodes.filter(n => cls(n) === "Stream/Input/Audio" && !hidden(n) && !/^(bluez|alsa)/.test(n.name))
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [page.sink, page.source].concat(page.playing).filter(x => x) }

    function appName(n) { return n.properties["application.name"] || n.description || n.name }
    function appIcon(n) { return n.properties["application.icon-name"] || (n.properties["application.process.binary"] || "").toLowerCase() }

    SGroup {
        title: "Вихід"
        SRow {
            icon: "speaker"
            title: "Пристрій"
            SDropdown {
                model: page.sinks.map(n => [page.label(n), n.id])
                value: page.sink?.id
                onActivated: v => Pipewire.preferredDefaultAudioSink = page.sinks.find(n => n.id === v)
            }
        }
        SRow {
            icon: page.sink?.audio?.muted ? "volume_off" : "volume_up"
            title: "Гучність"
            SSlider {
                width: 320; wavy: true
                from: 0; to: 1.5; step: 0.01
                value: page.sink?.audio?.volume ?? 0
                onMoved: v => { if (page.sink) { page.sink.audio.muted = false; page.sink.audio.volume = v } }
            }
        }
        SRow {
            title: "Вимкнути звук"
            SSwitch { checked: page.sink?.audio?.muted ?? false; onToggled: v => { if (page.sink) page.sink.audio.muted = v } }
        }
    }

    SGroup {
        title: "Вхід"
        SRow {
            icon: "mic"
            title: "Мікрофон"
            SDropdown {
                model: page.sources.map(n => [page.label(n), n.id])
                value: page.source?.id
                onActivated: v => Pipewire.preferredDefaultAudioSource = page.sources.find(n => n.id === v)
            }
        }
        SRow {
            icon: page.source?.audio?.muted ? "mic_off" : "mic"
            title: "Гучність"
            SSlider {
                width: 320
                from: 0; to: 1; step: 0.01
                value: page.source?.audio?.volume ?? 0
                onMoved: v => { if (page.source) page.source.audio.volume = v }
            }
        }
        SRow {
            title: "Рівень"
            subtitle: page.source?.audio?.muted ? "мікрофон вимкнено" : "скажіть щось"
            WavyBar {   // живий рівень сигналу мікрофона
                width: 320
                anchors.verticalCenter: parent.verticalCenter
                PwNodePeakMonitor { id: peak; node: page.source; enabled: page.visible && !(page.source?.audio?.muted ?? true) }
                property real lvl: Math.min(1, Math.sqrt(peak.peak) * 1.2)
                Behavior on lvl { NumberAnimation { duration: 80 } }
                value: lvl
                thickness: 8; amplitude: 2 + lvl * 4
                moving: lvl > 0.05
                color: Theme.tertiary
            }
        }
        SRow {
            title: "Вимкнути мікрофон"
            SSwitch { checked: page.source?.audio?.muted ?? false; onToggled: v => { if (page.source) page.source.audio.muted = v } }
        }
    }

    Repeater {   // Bluetooth-навушники: режим (якісний звук / гарнітура з мікрофоном)
        model: page.st ? page.st.bt : []
        delegate: SGroup {
            required property var modelData
            title: modelData.name
            description: "У режимі гарнітури працює мікрофон навушників, але звук стає моно й глухим"
            SRow {
                icon: "headphones"
                title: "Режим"
                SDropdown { model: modelData.profiles; value: modelData.current
                            onActivated: v => page.set("btProfile." + modelData.id, v) }
            }
        }
    }

    SGroup {
        title: "Програми"
        description: "Гучність кожної програми окремо"
        Repeater {
            model: page.playing
            delegate: SRow {
                required property var modelData
                image: page.appIcon(modelData)
                icon: image === "" ? "music_note" : ""
                title: page.appName(modelData)
                subtitle: (modelData.properties["media.name"] ?? "") !== page.appName(modelData) ? (modelData.properties["media.name"] ?? "").slice(0, 60) : ""
                SSlider {
                    width: 240; from: 0; to: 1.5; step: 0.01
                    value: modelData.audio?.volume ?? 0
                    onMoved: v => modelData.audio.volume = v
                }
                SIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: modelData.audio?.muted ? "volume_off" : "volume_up"
                    fg: modelData.audio?.muted ? Theme.error : Theme.surfaceVariantFg
                    tooltip: modelData.audio?.muted ? "Увімкнути звук програми" : "Вимкнути звук програми"
                    onClicked: modelData.audio.muted = !modelData.audio.muted
                }
            }
        }
        SRow { visible: page.playing.length === 0; icon: "music_off"; title: "Зараз жодна програма не відтворює звук" }
    }

    SGroup {
        title: "Мікрофон використовують"
        Repeater {
            model: page.recording
            delegate: SRow {
                required property var modelData
                image: page.appIcon(modelData)
                icon: image === "" ? "mic" : ""
                title: page.appName(modelData)
            }
        }
        SRow { visible: page.recording.length === 0; icon: "mic_none"; title: "Мікрофон ніхто не використовує" }
    }

    SGroup {
        title: "Звуки системи"
        description: "Сповіщення, USB, зарядка, скріншот, гучність — в одному стилі. В ігровому режимі й «Не турбувати» звучать лише важливі"
        SRow { icon: "notifications_active"; title: "Звуки системи"
               SSwitch { checked: page.st?.sounds ?? true; onToggled: v => page.set("sounds", v) } }
        SRow {
            title: "Гучність звуків"
            SSlider { width: 280; from: 0.1; to: 1; step: 0.05; value: page.st?.soundsVolume ?? 0.6
                      onCommitted: v => page.set("soundsVolume", v) }
        }
        SRow { icon: "play_arrow"; title: "Перевірити"; clickable: true; onClicked: SettingsBackend.call("sound", "test") }
    }
}
