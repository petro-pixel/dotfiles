// Список із пошуком (основа для меню й лаунчера). Повноекранне вікно-підкладка:
// клік повз картку або Esc — скасувати; ↑/↓, PgUp/PgDn, Enter, Tab — як у fuzzel.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services

PanelWindow {
    id: win
    property bool open: false
    property string prompt: ""
    property string placeholder: "Пошук…"
    property int lines: 10
    property int cardWidth: 560
    property var items: []            // [{text, sub, icon (гліф або назва іконки), ...}]
    property bool filterItems: true   // false — фільтрує сам власник (лаунчер)
    property alias query: field.text
    property var extraTop: null       // елемент над списком (калькулятор тощо)
    signal accepted(var item, string query)
    signal canceled()

    readonly property var shown: {
        if (!filterItems) return items
        const q = field.text.trim().toLowerCase()
        if (!q) return items
        const words = q.split(/\s+/)
        return items.map((it, i) => {
            const t = (it.text + " " + (it.sub || "")).toLowerCase()
            if (!words.every(w => t.includes(w))) return null
            const s = it.text.toLowerCase().startsWith(q) ? 0 : t.indexOf(words[0]) === 0 ? 1 : 2
            return { it: it, s: s, i: i }
        }).filter(x => x).sort((a, b) => a.s - b.s || a.i - b.i).map(x => x.it)
    }

    function accept() {
        const it = list.currentIndex >= 0 && list.currentIndex < shown.length ? shown[list.currentIndex] : null
        win.accepted(it, field.text)
    }

    visible: open || fadeAnim.running
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) { field.text = ""; list.currentIndex = 0; field.forceActiveFocus() }
    onShownChanged: list.currentIndex = 0

    Rectangle {   // підкладка
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, win.open ? 0.22 : 0)
        Behavior on color { ColorAnimation { duration: 180 } }
        MouseArea { anchors.fill: parent; onClicked: win.canceled() }
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.22
        width: win.cardWidth
        height: col.implicitHeight + 24
        radius: 24
        color: Theme.alpha(Theme.surfaceContainer, 0.96)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.6)
        opacity: win.open ? 1 : 0
        scale: win.open ? 1 : 0.9
        Behavior on opacity { NumberAnimation { id: fadeAnim; duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale { SpringDefault {} }     // M3 Expressive: поява на пружині
        MouseArea { anchors.fill: parent }   // кліки по картці не закривають

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 8

            Rectangle {   // поле пошуку
                Layout.fillWidth: true
                implicitHeight: 48
                radius: 24
                color: Theme.surfaceContainerHigh
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16; anchors.rightMargin: 16
                    spacing: 10
                    Symbol {   // назва Material Symbols замість підказки (apps, search…)
                        visible: /^[a-z_]+$/.test(win.prompt.trim() || "search")
                        name: win.prompt.trim() || "search"
                        size: 22; fill: 1
                        color: Theme.primary
                    }
                    Text {
                        visible: !/^[a-z_]+$/.test(win.prompt.trim() || "search")
                        text: win.prompt.trim()
                        color: Theme.primary
                        font.family: Theme.iconFont; font.pixelSize: 18
                        Layout.maximumWidth: 300
                        elide: Text.ElideRight
                    }
                    TextInput {
                        id: field
                        Layout.fillWidth: true
                        color: Theme.surfaceFg
                        selectionColor: Theme.primaryContainer
                        selectedTextColor: Theme.primaryContainerFg
                        font.family: Theme.font; font.pixelSize: 15
                        clip: true
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !field.text
                            text: win.placeholder
                            color: Theme.outline
                            font: field.font
                        }
                        Keys.onPressed: e => {
                            const n = win.shown.length
                            if (e.key === Qt.Key_Escape) { win.canceled(); e.accepted = true }
                            else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab) || (e.key === Qt.Key_J && e.modifiers & Qt.ControlModifier)) { list.currentIndex = Math.min(n - 1, list.currentIndex + 1); e.accepted = true }
                            else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (e.key === Qt.Key_K && e.modifiers & Qt.ControlModifier)) { list.currentIndex = Math.max(0, list.currentIndex - 1); e.accepted = true }
                            else if (e.key === Qt.Key_PageDown) { list.currentIndex = Math.min(n - 1, list.currentIndex + win.lines); e.accepted = true }
                            else if (e.key === Qt.Key_PageUp) { list.currentIndex = Math.max(0, list.currentIndex - win.lines); e.accepted = true }
                            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { win.accept(); e.accepted = true }
                        }
                    }
                }
            }

            Loader {
                Layout.fillWidth: true
                active: win.extraTop !== null
                visible: active && item && item.visible
                sourceComponent: win.extraTop
            }

            ListView {
                id: list
                Layout.fillWidth: true
                implicitHeight: Math.min(win.shown.length, win.lines) * 46 + Math.max(0, Math.min(win.shown.length, win.lines) - 1) * 2
                visible: win.shown.length > 0
                clip: true
                spacing: 2
                model: win.shown
                highlightMoveDuration: 120
                highlight: Rectangle { radius: 16; color: Theme.alpha(Theme.primary, 0.16) }
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    width: list.width
                    height: 46
                    readonly property string ic: modelData.icon || ""
                    readonly property bool isSym: ic.startsWith("sym:")
                    readonly property bool isGlyph: isSym || (ic.length > 0 && ic.length <= 2)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14; anchors.rightMargin: 14
                        spacing: 12
                        Item {
                            implicitWidth: 26; implicitHeight: 26
                            visible: row.ic !== ""
                            Symbol {
                                anchors.centerIn: parent
                                visible: row.isSym
                                name: row.isSym ? row.ic.slice(4) : ""
                                size: 22; fill: row.index === list.currentIndex ? 1 : 0
                                color: row.index === list.currentIndex ? Theme.primary : Theme.surfaceVariantFg
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: row.isGlyph && !row.isSym
                                text: row.ic
                                color: row.index === list.currentIndex ? Theme.primary : Theme.surfaceVariantFg
                                font.family: Theme.iconFont; font.pixelSize: 19
                            }
                            IconImage {
                                anchors.fill: parent
                                visible: !row.isGlyph
                                source: row.isGlyph ? "" : (row.ic.startsWith("/") ? "file://" + row.ic : Quickshell.iconPath(row.ic, "application-x-executable"))
                                asynchronous: true
                            }
                        }
                        Text {
                            Layout.fillWidth: !sub.visible
                            text: row.modelData.text
                            color: Theme.surfaceFg
                            font.family: Theme.font; font.pixelSize: 14
                            font.weight: row.index === list.currentIndex ? Font.Bold : Font.Medium
                            elide: Text.ElideRight
                            Layout.maximumWidth: list.width * 0.7
                        }
                        Text {
                            id: sub
                            Layout.fillWidth: true
                            visible: (row.modelData.sub || "") !== ""
                            text: row.modelData.sub || ""
                            color: Theme.outline
                            font.family: Theme.font; font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: list.currentIndex = row.index
                        onClicked: { list.currentIndex = row.index; win.accept() }
                    }
                }
            }
        }
    }
}
