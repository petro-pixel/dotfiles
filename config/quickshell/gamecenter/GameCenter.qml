// Ігровий центр — ліва бічна панель (лише в ігровому режимі). Дані: gamecenter.py daemon
// ($XDG_RUNTIME_DIR/gamecenter.json), дії — ті самі команди gamecenter.py / soundpad.py / clips.sh.
// qs ipc call gamecenter toggle   (Super+Alt+G, Copilot-меню, значок у панелі)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.widgets

Scope {
    id: root
    property bool open: false
    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: home + "/.config/hypr/gamecenter"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    readonly property string gcPy: dir + "/gamecenter.py"
    readonly property string soundpad: home + "/.config/hypr/soundpad/soundpad.py"
    readonly property var st: state.data
    readonly property bool gamemode: st.gamemode ?? false
    function run(args) { Quickshell.execDetached(args) }

    // ── дані ──
    JsonFile { id: state; path: root.runDir + "/gamecenter.json"; fallbackMs: root.open ? 1000 : 10000 }
    property var settings: { try { return JSON.parse(settingsFile.text() || "{}") } catch (e) { return {} } }
    FileView { id: settingsFile; path: root.dir + "/settings.json"; blockLoading: true; watchChanges: true; onFileChanged: reload(); printErrors: false }
    function setOpt(k, v) {
        const s = Object.assign({}, root.settings); s[k] = v
        settingsFile.setText(JSON.stringify(s, null, 2))
    }
    // панель відкрита → daemon оновлює все щосекунди
    FileView { id: alive; path: root.runDir + "/gamecenter-panel.alive"; printErrors: false }
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.open; onTriggered: alive.setText(String(Date.now())) }

    property var sounds: []
    Process {
        id: soundsP
        command: ["sh", "-c", 'd="$(xdg-user-dir MUSIC)/Soundpad"; ls -1 "$d" 2>/dev/null | grep -iE "\\.(mp3|wav|ogg|oga|opus|flac|m4a|aac|webm|mp4|wma)$" | sort -f | head -12']
        stdout: StdioCollector { onStreamFinished: root.sounds = text.split("\n").filter(x => x).map(f => f.replace(/\.[^.]+$/, "")) }
    }

    function toggle() {
        if (root.open) { root.open = false; return }
        if (!root.gamemode) {
            root.run([root.home + "/.config/hypr/scripts/osd.sh", "Ігровий центр працює в ігровому режимі — Super+G", "input-gaming-symbolic"])
            return
        }
        soundsP.running = true
        root.open = true
    }
    onGamemodeChanged: if (!gamemode) root.open = false

    IpcHandler {
        target: "gamecenter"
        function toggle(): void { root.toggle() }
        function close(): void { root.open = false }
        function preview(): void { soundsP.running = true; root.open = true }   // показати й поза ігровим режимом (перевірка вигляду)
    }

    function fmtRate(b) { return b > 1e6 ? (b / 1e6).toFixed(1) + " МБ/с" : Math.round(b / 1e3) + " КБ/с" }
    function pingColor(v, key) {
        if (v === null || v === undefined) return Theme.outline
        const lim = key === "internet" ? [40, 80] : [10, 50]
        return v < lim[0] ? Theme.primary : v < lim[1] ? Theme.tertiary : Theme.error
    }

    PanelWindow {
        id: win
        visible: root.open || slide.running
        anchors { top: true; left: true; bottom: true }
        margins { top: Config.panelTop; left: 10; bottom: Config.panelBottom }
        implicitWidth: 420
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "gamecenter"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        HyprlandFocusGrab { active: root.open; windows: [win]; onCleared: root.open = false }

        Rectangle {
            id: panel
            width: parent.width; height: parent.height
            radius: 24
            color: Theme.alpha(Theme.surfaceContainer, 0.94)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            focus: true
            Keys.onEscapePressed: root.open = false
            transform: Translate { id: tr; x: root.open ? 0 : -440 }
            NumberAnimation { id: slide; target: tr; property: "x"; duration: 260; easing.type: Easing.OutCubic }
            Connections { target: root; function onOpenChanged() { slide.from = tr.x; slide.to = root.open ? 0 : -440; slide.restart() } }

            Flickable {
                anchors.fill: parent
                anchors.margins: 16
                contentHeight: col.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: col
                    width: parent.width
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        Symbol { name: "sports_esports"; fill: 1; color: Theme.tertiary; size: 28 }
                        Text { Layout.fillWidth: true; text: "Ігровий центр"; color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold }
                        Chip {
                            icon: "sports_esports"; text: "Ігровий режим"; fontSize: 13
                            bg: Theme.tertiaryContainer; fg: Theme.tertiaryContainerFg; hoverBg: Theme.alpha(Theme.tertiaryContainer, 0.8)
                            tooltip: "Вимкнути ігровий режим"
                            onClicked: root.run([root.home + "/.config/hypr/scripts/gamemode.sh", "toggle"])
                        }
                    }

                    // ── мережа ──
                    GcCard {
                        icon: "wifi"; title: "Мережа"
                        RowLayout {
                            Layout.fillWidth: true
                            Repeater {
                                model: [["internet", "Інтернет"], ["router", "До роутера (Wi-Fi)"]]
                                ColumnLayout {
                                    required property var modelData
                                    readonly property var s: root.st[modelData[0]] ?? {}
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text { text: parent.modelData[1]; color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12 }
                                    RowLayout {
                                        spacing: 4
                                        Text {
                                            text: parent.parent.s.cur !== undefined && parent.parent.s.cur !== null ? Math.round(parent.parent.s.cur) : "—"
                                            color: root.pingColor(parent.parent.s.cur, parent.parent.modelData[0])
                                            font.family: Theme.font; font.pixelSize: 30; font.weight: Font.Bold
                                        }
                                        Text { Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 6; text: "мс"; color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12 }
                                    }
                                    Text {
                                        text: parent.s.avg !== undefined && parent.s.avg !== null
                                            ? `сер. ${Math.round(parent.s.avg)} · макс. ${Math.round(parent.s.max)} · втрати ${parent.s.loss}%` : "немає даних"
                                        color: Theme.outline; font.family: Theme.font; font.pixelSize: 11
                                    }
                                }
                            }
                        }
                        Canvas {   // графік пінгу за хвилину
                            id: graph
                            Layout.fillWidth: true
                            implicitHeight: 60
                            property var router: root.st.router?.history ?? []
                            property var inet: root.st.internet?.history ?? []
                            onRouterChanged: requestPaint()
                            onInetChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d"); ctx.reset()
                                const w = width, h = height
                                const vals = router.concat(inet).filter(v => v !== null)
                                const top = Math.max(60, vals.length ? Math.max(...vals) : 0) * 1.1
                                ctx.strokeStyle = Theme.alpha(Theme.outlineVariant, 0.5); ctx.lineWidth = 1
                                for (const ms of [50, 100, 200, 500]) if (ms < top) { const y = h - h * ms / top; ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke() }
                                const draw = (data, col) => {
                                    if (data.length < 2) return
                                    const step = w / 59, x0 = w - step * (data.length - 1)
                                    ctx.strokeStyle = col; ctx.lineWidth = 2; ctx.beginPath()
                                    let started = false
                                    data.forEach((v, i) => {
                                        const x = x0 + i * step
                                        if (v === null) { ctx.stroke(); started = false; ctx.fillStyle = Theme.alpha(Theme.error, 0.8); ctx.fillRect(x - 1, 0, 2, h); ctx.beginPath(); return }
                                        const y = h - h * Math.min(v, top) / top
                                        if (started) ctx.lineTo(x, y); else { ctx.moveTo(x, y); started = true }
                                    })
                                    ctx.stroke()
                                }
                                draw(router, Theme.tertiary); draw(inet, Theme.primary)
                            }
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            readonly property var w: root.st.wifi
                            text: w ? `${w.ssid} · ${w.freq > 4000 ? "5 ГГц" : "2,4 ГГц"} · ${w.signal} дБм (${w.signal > -55 ? "відмінний" : w.signal > -67 ? "добрий" : "слабкий"}) · ${Math.round(w.rate || 0)} Мбіт/с`
                                    : "Дротове підключення або Wi-Fi вимкнено"
                            color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12
                        }
                        GcWarn {
                            readonly property var hogs: ((root.st.net_apps ?? {}).apps ?? []).filter(a => a[1] > 300000).slice(0, 3)
                            visible: hogs.length > 0
                            text: "↓ Качають зараз: " + hogs.map(a => `${a[0]} ↓${root.fmtRate(a[1])}`).join(", ") + " — може підвищувати пінг"
                        }
                        GcWarn {
                            visible: root.st.wifi?.power_save ?? false
                            text: "Енергозбереження Wi-Fi увімкнене — через нього стрибає пінг."
                            action: "Вимкнути"
                            onActivated: root.run([root.gcPy, "wifi-ps-off"])
                        }
                    }

                    // ── звук ──
                    GcCard {
                        id: audioCard
                        icon: "headphones"; title: "Звук"
                        readonly property var a: root.st.audio ?? {}
                        readonly property var bt: a.bt ?? null
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: audioCard.bt ? `${audioCard.bt.name}: ${audioCard.bt.hfp ? "гарнітура (моно)" : "якісний звук"}${audioCard.bt.codec ? ", " + audioCard.bt.codec.toUpperCase() : ""}`
                                  + (audioCard.bt.hfp && audioCard.bt.mic_users.length ? `\nМікрофон навушників бере: ${audioCard.bt.mic_users.join(", ")}` : "")
                                  : "Bluetooth-навушники не підключено"
                            color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 13
                        }
                        GcSegment {
                            visible: audioCard.bt !== null
                            options: [["a2dp", "Якісний звук"], ["hfp", "Гарнітура"]]
                            current: audioCard.bt?.hfp ? "hfp" : "a2dp"
                            onPicked: k => root.run([root.gcPy, k === "hfp" ? "bt-headset" : "bt-a2dp"])
                        }
                        Text { text: "Мікрофон"; color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12 }
                        Flow {
                            Layout.fillWidth: true; spacing: 6
                            Repeater {
                                model: audioCard.a.sources ?? []
                                Chip {
                                    required property var modelData
                                    readonly property bool on: modelData.name === (root.st.audio?.default_source ?? "")
                                    icon: modelData.bt ? "bluetooth" : "mic"
                                    text: modelData.desc.length > 26 ? modelData.desc.slice(0, 25) + "…" : modelData.desc
                                    fontSize: 12
                                    bg: on ? Theme.primary : Theme.surfaceContainerHighest
                                    fg: on ? Theme.primaryFg : Theme.surfaceFg
                                    hoverBg: on ? Theme.alpha(Theme.primary, 0.85) : Theme.alpha(Theme.surfaceFg, 0.14)
                                    onClicked: root.run([root.gcPy, "mic", modelData.name])
                                }
                            }
                        }
                    }

                    // ── Soundpad ──
                    GcCard {
                        icon: "graphic_eq"; title: "Soundpad"
                        action: "Відкрити"
                        onActivated: { root.open = false; root.run([root.soundpad]) }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            readonly property var ls: root.st.audio?.soundpad_listeners ?? []
                            text: ls.length ? "Слухають: " + ls.join(", ") : "У Discord чи грі оберіть мікрофон «Soundpad мікрофон»."
                            color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 3; rowSpacing: 6; columnSpacing: 6
                            visible: root.sounds.length > 0
                            Repeater {
                                model: root.sounds
                                Rectangle {
                                    required property string modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    implicitHeight: 36; radius: 12
                                    color: sma.containsMouse ? Theme.surfaceContainerHighest : Theme.alpha(Theme.surfaceContainerHighest, 0.6)
                                    Text {
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8
                                        verticalAlignment: Text.AlignVCenter
                                        text: (parent.index < 9 ? (parent.index + 1) + "  " : "·  ") + parent.modelData
                                        elide: Text.ElideRight
                                        color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 12
                                    }
                                    MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run([root.soundpad, "play", parent.modelData]) }
                                    Tooltip { target: parent; show: sma.containsMouse; text: parent.index < 9 ? `Super+Ctrl+${parent.index + 1}` : "" }
                                }
                            }
                        }
                        Chip {
                            visible: root.sounds.length > 0
                            icon: "stop"; text: "Зупинити звуки  (Super+Ctrl+0)"; fontSize: 13
                            bg: Theme.surfaceContainerHighest
                            onClicked: root.run([root.soundpad, "stop"])
                        }
                    }

                    // ── кліпи ──
                    GcCard {
                        id: clipsCard
                        icon: "movie"; title: "Кліпи"
                        action: "Тека"
                        onActivated: { root.open = false; root.run(["sh", "-c", 'mkdir -p "$HOME/Відео/Кліпи" && xdg-open "$HOME/Відео/Кліпи"']) }
                        readonly property int len: root.settings.clips_len ?? 30
                        readonly property string lenT: len < 60 ? len + " с" : (len / 60) + " хв"
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: root.st.clips ? `● Буфер працює: Alt+F10 або Super+Alt+C зберігає останні ${clipsCard.lenT}`
                                                : "Буфер вимкнено. Зберігається в ~/Відео/Кліпи, на диск пише лише при збереженні."
                            color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 12
                        }
                        Chip {
                            enabled: root.st.clips ?? false
                            opacity: enabled ? 1 : 0.4
                            icon: "movie"; text: "Зберегти останні " + clipsCard.lenT; fontSize: 13
                            bg: Theme.primary; fg: Theme.primaryFg; hoverBg: Theme.alpha(Theme.primary, 0.85)
                            onClicked: { root.open = false; root.run([root.dir + "/clips.sh", "save"]) }
                        }
                        GcSegment {
                            options: [["off", "Вимк."], ["gamemode", "З ігр. режимом"], ["always", "Завжди"]]
                            current: root.settings.clips ?? "gamemode"
                            onPicked: k => root.setOpt("clips", k)
                        }
                        GcSegment {
                            options: [[15, "15 с"], [30, "30 с"], [60, "1 хв"], [120, "2 хв"]]
                            current: root.settings.clips_len ?? 30
                            onPicked: k => root.setOpt("clips_len", k)
                        }
                        GcSwitch {
                            text: "Мій мікрофон у кліпі"
                            checked: root.settings.clips_mic ?? false
                            onToggled: v => root.setOpt("clips_mic", v)
                        }
                    }

                    // ── оверлей ──
                    GcCard {
                        icon: "monitoring"; title: "Оверлей FPS (MangoHud)"
                        GcSegment {
                            options: [["off", "Вимк."], ["gamemode", "З ігр. режимом"], ["always", "Завжди"]]
                            current: root.settings.overlay ?? "gamemode"
                            onPicked: k => root.setOpt("overlay", k)
                        }
                        GcSegment {
                            options: [["top-left", "↖"], ["top-right", "↗"], ["bottom-left", "↙"], ["bottom-right", "↘"]]
                            current: root.settings.overlay_pos ?? "top-left"
                            onPicked: k => root.setOpt("overlay_pos", k)
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: "Права Shift+F12 — сховати/показати в грі. Працює в іграх Steam (Vulkan) після перезапуску Steam."
                            color: Theme.outline; font.family: Theme.font; font.pixelSize: 11
                        }
                    }

                    // ── система ──
                    GcCard {
                        id: sysCard
                        icon: "memory"; title: "Система"
                        readonly property var hl: root.st?.health ?? {}
                        readonly property var sm: hl?.smart ?? {}
                        function t(x) { return x !== undefined && x !== null ? Math.round(x) + " °C" : "—" }
                        GcLevel { label: "Процесор"; value: ((sysCard?.hl ?? {}).cpu_temp ?? 0) / 100; text: `${(sysCard?.hl ?? {}).cpu_load ?? 0}% · ${(sysCard ? sysCard.t : (x => "—"))((sysCard?.hl ?? {}).cpu_temp)}` }
                        GcLevel { label: "Відеокарта"; value: ((sysCard?.hl ?? {}).gpu_temp ?? 0) / 100; text: `${(sysCard?.hl ?? {}).gpu_busy ?? 0}% · ${(sysCard ? sysCard.t : (x => "—"))((sysCard?.hl ?? {}).gpu_temp)}` }
                        GcLevel { label: "Пам'ять"; value: (sysCard?.hl ?? {}).ram_used ?? 0; text: `${Math.round(((sysCard?.hl ?? {}).ram_used ?? 0) * 100)}% з ${Math.round(((sysCard?.hl ?? {}).ram_total ?? 0) / 2 ** 30)} ГБ` }
                        GcLevel { label: "SSD"; value: ((sysCard?.hl ?? {}).nvme_temp ?? 0) / 85; text: `${(sysCard ? sysCard.t : (x => "—"))((sysCard?.hl ?? {}).nvme_temp)} · знос ${(sysCard?.sm ?? {}).used ?? "?"}%` }
                        GcLevel { label: "Батарея"; good: true; value: ((sysCard?.hl ?? {}).battery_health ?? 0) / 100; text: (sysCard?.hl ?? {}).battery_health ? `здоров'я ${(sysCard?.hl ?? {}).battery_health}%${(sysCard?.hl ?? {}).battery_cycles ? " · " + (sysCard?.hl ?? {}).battery_cycles + " цикл." : ""}` : "—" }
                        Repeater {
                            model: (sysCard?.hl ?? {}).disks ?? []
                            GcLevel {
                                required property var modelData
                                label: modelData.label
                                value: modelData.total ? 1 - modelData.free / modelData.total : 0
                                text: `вільно ${Math.round(modelData.free / 1e9)} ГБ`
                            }
                        }
                        GcWarn {
                            readonly property var warns: {
                                const h = sysCard?.hl ?? {}, sm = sysCard?.sm ?? {}, w = []
                                ;[["cpu_temp", 90, "Процесор"], ["gpu_temp", 90, "Відеокарта"], ["nvme_temp", 70, "SSD"]].forEach(([k, lim, l]) => { if ((h[k] ?? 0) >= lim) w.push(`${l} гарячий: ${Math.round(h[k])} °C`) })
                                if ((sm.errors ?? 0) > 0) w.push(`SSD: помилок носія ${sm.errors}`)
                                return w
                            }
                            visible: warns.length > 0
                            bad: true
                            text: warns.join("\n")
                        }
                    }
                }
            }
        }
    }
}
