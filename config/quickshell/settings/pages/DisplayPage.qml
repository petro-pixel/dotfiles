// Екран: розташування (перетягування з прилипанням), роздільність/масштаб/поворот кожного монітора,
// зовнішній екран (шпалери, столи 6–10, DDC), яскравість і нічне світло.
// Будь-яка зміна екрана — спершу на пробу: картка «Залишити / Повернути» з відліком 15 с (сама повертає).
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Екран"
    property var st: null
    readonly property var mons: st ? st.monitors : []
    property var pos: ({})              // перетягнуті позиції (логічні px) до «Застосувати»
    property var pending: null          // {olds, news, layout} — чекає підтвердження
    property int secsLeft: 0
    Component.onCompleted: SettingsBackend.get("display", r => page.st = r)
    function set(k, v) { SettingsBackend.set("display", k, v, r => page.st = r) }

    function lsize(m) {                 // логічний розмір з урахуванням масштабу й повороту
        const w = m.width / m.scale, h = m.height / m.scale
        return m.transform % 2 ? [h, w] : [w, h]
    }
    function strip(m) { return { output: m.output, mode: m.mode, position: m.position, scale: m.scale, transform: m.transform } }
    function tryApply(news, layout) {
        const olds = page.mons.map(page.strip)
        page.pending = { olds: olds, news: news, layout: layout }
        page.secsLeft = 15; countdown.restart()
        SettingsBackend.call("display", "preview", news)
    }
    function changeMon(m, field, value) {
        const news = page.mons.map(x => { const s = page.strip(x); if (x.output === m.output) s[field] = value; return s })
        page.tryApply(news, false)
    }
    function keep() {
        countdown.stop()
        const desc = {}; page.mons.forEach(m => desc[m.output] = m.description)
        SettingsBackend.call("display", "keep", { specs: page.pending.news, layout: page.pending.layout, desc: desc }, r => page.st = r)
        page.pending = null; page.pos = ({})
    }
    function revert() {
        countdown.stop()
        SettingsBackend.call("display", "revert", page.pending.olds, r => page.st = r)
        page.pending = null; page.pos = ({})
    }
    Timer { id: countdown; interval: 1000; repeat: true; onTriggered: { page.secsLeft--; if (page.secsLeft <= 0) page.revert() } }

    // ── картка підтвердження ──
    Rectangle {
        visible: page.pending !== null
        Layout.fillWidth: true
        implicitHeight: 84
        radius: 28
        color: Theme.tertiaryContainer
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 22; anchors.rightMargin: 14
            spacing: 12
            Symbol { name: "timer"; fill: 1; size: 26; color: Theme.tertiaryContainerFg }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text { text: "Залишити ці параметри екрана?"; color: Theme.tertiaryContainerFg
                       font: Qt.font({ family: Theme.font, pixelSize: 16, weight: Font.Bold }) }
                Text { text: "Повернення до попередніх через " + page.secsLeft + " с"; color: Theme.tertiaryContainerFg
                       font: Qt.font({ family: Theme.font, pixelSize: 13 }) }
            }
            SButton { kind: "text"; text: "Повернути"; onClicked: page.revert() }
            SButton { kind: "filled"; text: "Залишити"; onClicked: page.keep() }
        }
    }

    // ── розташування ──
    SGroup {
        title: "Розташування"
        description: page.mons.length > 1 ? "Перетягніть монітор — він прилипне до сусіда. Super+Alt+M — швидке меню"
                                          : "Підключіть другий монітор — тут з'явиться схема для перетягування. Super+Alt+M — швидке меню"
        Rectangle {
            id: area
            property bool segFirst: true
            property bool segLast: true
            Layout.fillWidth: true
            implicitHeight: 260
            radius: 22
            color: Theme.surfaceContainer
            // межі всіх моніторів → масштаб схеми
            readonly property var rects: page.mons.map(m => {
                const p = page.pos[m.output] ?? [m.x, m.y], s = page.lsize(m)
                return { m: m, x: p[0], y: p[1], w: s[0], h: s[1] } })
            readonly property real minX: rects.length ? Math.min(...rects.map(r => r.x)) : 0
            readonly property real minY: rects.length ? Math.min(...rects.map(r => r.y)) : 0
            readonly property real spanW: rects.length ? Math.max(...rects.map(r => r.x + r.w)) - minX : 1
            readonly property real spanH: rects.length ? Math.max(...rects.map(r => r.y + r.h)) - minY : 1
            readonly property real k: Math.min((width - 80) / spanW, (height - 60) / spanH)
            readonly property real ox: (width - spanW * k) / 2
            readonly property real oy: (height - spanH * k) / 2

            function snap(name, x, y) {      // прилипання до найближчого боку сусіда + вирівнювання країв
                const me = rects.find(r => r.m.output === name), others = rects.filter(r => r.m.output !== name)
                if (!others.length) return [0, 0]
                let best = null
                for (const o of others) {
                    const cands = [[o.x + o.w, y], [o.x - me.w, y], [x, o.y + o.h], [x, o.y - me.h]]
                    cands.forEach((c, i) => {
                        let [cx, cy] = c
                        if (i < 2) { cy = Math.max(o.y - me.h + 40, Math.min(o.y + o.h - 40, cy)); if (Math.abs(cy - o.y) < 120) cy = o.y }
                        else { cx = Math.max(o.x - me.w + 40, Math.min(o.x + o.w - 40, cx)); if (Math.abs(cx - o.x) < 120) cx = o.x }
                        const d = Math.hypot(cx - x, cy - y)
                        if (!best || d < best.d) best = { d: d, p: [Math.round(cx), Math.round(cy)] }
                    })
                }
                return best.p
            }

            Repeater {
                model: area.rects
                delegate: Rectangle {
                    id: mr
                    required property var modelData
                    readonly property var m: modelData.m
                    x: area.ox + (modelData.x - area.minX) * area.k
                    y: area.oy + (modelData.y - area.minY) * area.k
                    width: modelData.w * area.k; height: modelData.h * area.k
                    radius: dm.drag.active ? 10 : 14
                    Behavior on radius { SpringFast {} }
                    color: m.internal ? Theme.primaryContainer : Theme.secondaryContainer
                    border.width: dm.containsMouse || dm.drag.active ? 3 : 0
                    border.color: Theme.primary
                    scale: dm.drag.active ? 1.04 : 1
                    Behavior on scale { SpringFast {} }
                    z: dm.drag.active ? 2 : 1
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 2
                        Symbol { Layout.alignment: Qt.AlignHCenter; name: mr.m.internal ? "laptop_chromebook" : "desktop_windows"; fill: 1; size: 26
                                 color: mr.m.internal ? Theme.primaryContainerFg : Theme.secondaryContainerFg }
                        Text { Layout.alignment: Qt.AlignHCenter; text: mr.m.output
                               color: mr.m.internal ? Theme.primaryContainerFg : Theme.secondaryContainerFg
                               font: Qt.font({ family: Theme.font, pixelSize: 13, weight: Font.Bold }) }
                        Text { Layout.alignment: Qt.AlignHCenter; text: mr.m.mode.split("@")[0]
                               color: mr.m.internal ? Theme.primaryContainerFg : Theme.secondaryContainerFg
                               font: Qt.font({ family: Theme.font, pixelSize: 11 }) }
                    }
                    MouseArea {
                        id: dm
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: page.mons.length > 1 && page.pending === null
                        cursorShape: enabled ? (drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                        drag.target: mr
                        onReleased: {
                            const lx = (mr.x - area.ox) / area.k + area.minX, ly = (mr.y - area.oy) / area.k + area.minY
                            const p = Object.assign({}, page.pos); p[mr.m.output] = area.snap(mr.m.output, lx, ly); page.pos = p
                        }
                    }
                }
            }
        }
        SRow {
            visible: Object.keys(page.pos).length > 0 && page.pending === null
            icon: "open_with"
            title: "Нове розташування ще не застосовано"
            SButton { anchors.verticalCenter: parent.verticalCenter; kind: "text"; text: "Скасувати"; onClicked: page.pos = ({}) }
            SButton {
                anchors.verticalCenter: parent.verticalCenter; kind: "filled"; text: "Застосувати"
                onClicked: {
                    // нормалізувати до (0,0) і застосувати на пробу
                    const r = area.rects, mx = Math.min(...r.map(x => x.x)), my = Math.min(...r.map(x => x.y))
                    page.tryApply(r.map(x => Object.assign(page.strip(x.m), { position: Math.round(x.x - mx) + "x" + Math.round(x.y - my) })), true)
                }
            }
        }
    }

    // ── кожен монітор ──
    Repeater {
        model: page.mons
        delegate: SGroup {
            id: mg
            required property var modelData
            title: modelData.output + " — " + modelData.title
            SRow {
                icon: "aspect_ratio"
                title: "Роздільність і частота"
                SDropdown { model: mg.modelData.modes.map(x => [x.replace("@", " · ").replace(/(\.\d\d)\d*$/, "$1") + " Гц", x])
                            value: mg.modelData.mode; onActivated: v => page.changeMon(mg.modelData, "mode", v) }
            }
            SRow {
                icon: "zoom_in"
                title: "Масштаб"
                SDropdown {
                    readonly property var base: [1, 1.25, 1.5, 1.75, 2]
                    model: (base.includes(Math.round(mg.modelData.scale * 100) / 100) ? base : base.concat([mg.modelData.scale]).sort())
                           .map(s => [Math.round(s * 100) + " %", s])
                    value: Math.round(mg.modelData.scale * 100) / 100
                    onActivated: v => page.changeMon(mg.modelData, "scale", v)
                }
            }
            SRow {
                icon: "screen_rotation"
                title: "Поворот"
                SDropdown { model: [["Звичайний", 0], ["90° (портрет)", 1], ["180°", 2], ["270° (портрет)", 3]]
                            value: mg.modelData.transform; onActivated: v => page.changeMon(mg.modelData, "transform", v) }
            }
            SRow {
                visible: !mg.modelData.internal
                icon: "wallpaper"
                title: "Шпалери на цьому екрані"
                SDropdown { model: [["Такі самі", "same"], ["Свої…", "own"], ["Панорама на обидва", "panorama"]]
                            value: page.st?.walls; onActivated: v => page.set("walls", v) }
            }
            SRow {
                visible: !mg.modelData.internal
                icon: "view_carousel"
                title: "Робочі столи 6–10 на цьому екрані"
                subtitle: "Super+6…0 відкривають столи саме тут"
                SSwitch { checked: page.st?.split ?? true; onToggled: v => page.set("split", v) }
            }
            SRow {
                visible: !mg.modelData.internal
                icon: "brightness_medium"
                title: "Яскравість (DDC/CI)"
                subtitle: mg.modelData.ddc < 0 ? "Потрібен ddcutil і підтримка монітора" : ""
                SSlider { width: 260; from: 0; to: 1; step: 0.05; value: mg.modelData.ddc < 0 ? 0.5 : mg.modelData.ddc / 100
                          onCommitted: v => page.set("ddc." + mg.modelData.output, Math.round(v * 100)) }
            }
        }
    }

    SGroup {
        title: "Яскравість і колір"
        SRow {
            visible: (page.st?.brightness ?? -1) >= 0
            icon: "brightness_high"
            title: "Яскравість"
            SSlider { width: 300; wavy: true; from: 0.01; to: 1; step: 0.01; value: (page.st?.brightness ?? 100) / 100
                      onMoved: v => { brT.v = v; brT.restart() }
                      onCommitted: v => { brT.stop(); page.set("brightness", Math.round(v * 100)) }
                      Timer { id: brT; property real v; interval: 60; onTriggered: page.set("brightness", Math.round(v * 100)) } }
        }
        SRow {
            icon: "bedtime"
            title: "Нічне світло"
            subtitle: "Тепліші кольори ввечері"
            SSwitch { checked: page.st?.nightlight ?? false; onToggled: v => page.set("nightlight", v) }
        }
    }
}
