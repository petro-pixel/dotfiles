// Гарячі клавіші: усі описані дії за категоріями (conf/binds-desc.lua), зміна комбінації записом
// (Hyprland на час запису в submap «keycapture»), перевірка конфліктів, «як було», скинути все.
// Назви клавіш — за апаратним кодом із першої (англійської) розкладки, щоб українська не давала кирилицю.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Гарячі клавіші"
    subtitle: "Клікни на дію, щоб змінити клавіші. Змінені позначені крапкою"
    property var st: null
    property var cap: null              // {key, text, changed, combo, shown, conflict}
    Component.onCompleted: SettingsBackend.get("keys", r => page.st = r)
    Component.onDestruction: if (page.cap) SettingsBackend.call("keys", "capture", false)

    // evdev-код → назва клавіші xkb (розкладка us)
    readonly property var codeNames: (() => {
        const m = { 1: "Escape", 12: "minus", 13: "equal", 14: "BackSpace", 15: "Tab", 26: "bracketleft", 27: "bracketright",
                    28: "Return", 39: "semicolon", 40: "apostrophe", 41: "grave", 43: "backslash", 51: "comma", 52: "period",
                    53: "slash", 57: "space", 87: "F11", 88: "F12", 99: "Print", 102: "Home", 103: "up", 104: "Prior", 105: "left",
                    106: "right", 107: "End", 108: "down", 109: "Next", 110: "Insert", 111: "Delete", 119: "Pause" }
        "1234567890".split("").forEach((c, i) => m[2 + i] = c)
        "QWERTYUIOP".split("").forEach((c, i) => m[16 + i] = c)
        "ASDFGHJKL".split("").forEach((c, i) => m[30 + i] = c)
        "ZXCVBNM".split("").forEach((c, i) => m[44 + i] = c)
        for (let i = 0; i < 10; i++) m[59 + i] = "F" + (i + 1)
        return m })()
    readonly property var modCodes: [29, 97, 42, 54, 56, 100, 125, 126, 58]

    function startCapture(item) {
        page.cap = { key: item.key, text: item.text, changed: item.changed, combo: "", shown: [], conflict: null }
        SettingsBackend.call("keys", "capture", true)
        catcher.forceActiveFocus()
    }
    function stopCapture() { SettingsBackend.call("keys", "capture", false); page.cap = null }
    function finish(value) {
        const k = page.cap.key
        page.stopCapture()
        SettingsBackend.set("keys", k, value, r => page.st = r)
    }

    component Keycap: Rectangle {
        property string label
        property bool accent: false
        implicitWidth: Math.max(30, t.implicitWidth + 18); implicitHeight: 30
        radius: 9
        color: accent ? Theme.primaryContainer : Theme.surfaceContainerHighest
        border.width: 1; border.color: Theme.alpha(Theme.outlineVariant, 0.8)
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 3; radius: 9
                    color: Theme.alpha(Theme.outlineVariant, 0.9) }
        Text { id: t; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: parent.label
               color: accent ? Theme.primaryContainerFg : Theme.surfaceFg
               font: Qt.font({ family: Theme.font, pixelSize: 13, weight: Font.Bold }) }
    }

    // ── запис нової комбінації ──
    Rectangle {
        visible: page.cap !== null
        Layout.fillWidth: true
        implicitHeight: capCol.implicitHeight + 36
        radius: 28
        color: Theme.primaryContainer
        Item {
            id: catcher
            focus: page.cap !== null
            Keys.onPressed: e => {
                e.accepted = true
                const code = e.nativeScanCode - 8
                if (page.modCodes.includes(code)) return
                const mods = []
                if (e.modifiers & Qt.MetaModifier) mods.push("SUPER")
                if (e.modifiers & Qt.ControlModifier) mods.push("CTRL")
                if (e.modifiers & Qt.AltModifier) mods.push("ALT")
                if (e.modifiers & Qt.ShiftModifier) mods.push("SHIFT")
                const name = page.codeNames[code]
                if (name === "Escape" && !mods.length) { page.stopCapture(); return }
                if (!name) return
                const combo = mods.concat([name]).join(" + ")
                const k = page.cap.key
                SettingsBackend.call("keys", "check", { combo: combo, key: k }, r => {
                    if (page.cap && page.cap.key === k) page.cap = Object.assign({}, page.cap, { combo: combo, shown: r.shown, conflict: r.conflict })
                })
            }
        }
        ColumnLayout {
            id: capCol
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 22; rightMargin: 16 }
            spacing: 12
            RowLayout {
                spacing: 12
                Symbol { name: "keyboard"; fill: 1; size: 26; color: Theme.primaryContainerFg }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text { text: "Нова комбінація для «" + (page.cap?.text ?? "") + "»"; color: Theme.primaryContainerFg
                           font: Qt.font({ family: Theme.font, pixelSize: 16, weight: Font.Bold }) }
                    Text {
                        text: !page.cap?.combo ? "Натисніть клавіші… (Esc — скасувати)"
                            : page.cap.conflict ? "Уже зайнято: " + page.cap.conflict + ". Натисніть іншу"
                            : "Зберегти цю комбінацію?"
                        color: page.cap?.conflict ? Theme.error : Theme.primaryContainerFg
                        font: Qt.font({ family: Theme.font, pixelSize: 13, weight: page.cap?.conflict ? Font.Bold : Font.Normal })
                    }
                }
            }
            RowLayout {
                spacing: 6
                Repeater { model: page.cap?.shown ?? []; delegate: Keycap { required property string modelData; label: modelData } }
                Item { Layout.fillWidth: true; implicitHeight: 1 }
                SButton { kind: "text"; text: "Скасувати"; onClicked: page.stopCapture() }
                SButton { visible: page.cap?.changed ?? false; kind: "tonal"; text: "Як було"; onClicked: page.finish(null) }
                SButton {
                    kind: "filled"; text: "Зберегти"
                    opacity: page.cap?.combo && !page.cap?.conflict ? 1 : 0.38
                    onClicked: if (page.cap?.combo && !page.cap.conflict) page.finish(page.cap.combo)
                }
            }
        }
    }

    Repeater {
        model: page.st ? page.st.cats : []
        delegate: SGroup {
            id: cg
            required property var modelData
            title: modelData[0]
            Repeater {
                model: cg.modelData[1]
                delegate: SRow {
                    required property var modelData
                    title: modelData.text
                    clickable: modelData.editable && page.cap === null
                    onClicked: page.startCapture(modelData)
                    Rectangle { visible: modelData.changed; anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8; radius: 4; color: Theme.primary }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Repeater { model: modelData.shown; delegate: Keycap { required property string modelData; label: modelData } }
                    }
                }
            }
        }
    }

    SGroup {
        SRow { visible: (page.st?.changed ?? 0) > 0; icon: "restart_alt"; title: "Скинути всі зміни клавіш"; clickable: true
               onClicked: SettingsBackend.call("keys", "resetAll", null, r => page.st = r) }
        SRow { icon: "edit"; title: "Редагувати клавіші вручну"; subtitle: "conf/keybinds.lua"; clickable: true
               onClicked: SettingsBackend.call("keys", "editFile") }
    }
}
