// Вікно налаштувань: навігаційна панель (розділи) + сторінка з пружинним переходом + тост.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.widgets
import qs.settingsui

FloatingWindow {
    id: win
    required property var shell
    title: "Налаштування"
    implicitWidth: 1040
    implicitHeight: 720
    color: Theme.surface
    visible: true
    onVisibleChanged: if (!visible) shell.open = false

    // ── пошук по всіх налаштуваннях ──
    property var index: []
    property string pendingReveal: ""
    Component.onCompleted: SettingsBackend.get("search", r => win.index = r.index)
    readonly property string en: "qwertyuiop[]asdfghjkl;'zxcvbnm,.`"
    readonly property string ua: "йцукенгшщзхїфівапролджєячсмитьбю'"
    function conv(t, from, to) { return t.split("").map(c => { const i = from.indexOf(c); return i < 0 ? c : to[i] }).join("") }
    function find(q) {
        const words = q.split(/\s+/).filter(w => w)
        return win.index.filter(e => { const t = e[1].toLowerCase(); return words.every(w => t.includes(w)) })
            .sort((a, b) => (!a[1].toLowerCase().startsWith(q)) - (!b[1].toLowerCase().startsWith(q)) || a[1].length - b[1].length)
    }
    readonly property var results: {
        const q = searchField.text.trim().toLowerCase()
        if (!q) return { list: [], shown: "" }
        for (const c of [q, conv(q, en, ua), conv(q, ua, en)]) {   // набрано не в тій розкладці
            const r = find(c)
            if (r.length) return { list: r.slice(0, 60), shown: c === q ? "" : c }
        }
        return { list: [], shown: "" }
    }
    function go(pid, text) {
        searchField.text = ""
        win.pendingReveal = text
        if (win.shell.page === pid) revealT.restart(); else win.shell.show(pid)
    }
    Timer { id: revealT; interval: 180; onTriggered: if (pageLoader.item && pageLoader.item.reveal) pageLoader.item.reveal(win.pendingReveal) }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.shell.open = false

        // ── навігація ──
        Rectangle {
            id: rail
            width: 268
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            color: Theme.surfaceContainerLow
            Flickable {
                anchors.fill: parent
                contentHeight: navCol.implicitHeight + 24
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: navCol
                    x: 12; width: parent.width - 24; y: 18
                    spacing: 2
                    Text {
                        Layout.leftMargin: 12; Layout.bottomMargin: 12
                        text: "Налаштування"
                        color: Theme.surfaceFg
                        font: Qt.font({ family: Theme.font, pixelSize: Theme.titleLg, variableAxes: { "wght": 800 } })
                        renderType: Text.NativeRendering
                    }
                    STextField {
                        id: searchField
                        Layout.fillWidth: true
                        Layout.bottomMargin: 8
                        placeholder: "Пошук налаштувань"
                        onAccepted: if (win.results.list.length) win.go(win.results.list[0][0], win.results.list[0][1])
                    }
                    Text {
                        visible: win.results.shown !== ""
                        Layout.fillWidth: true; Layout.leftMargin: 14; Layout.bottomMargin: 4
                        wrapMode: Text.WordWrap
                        text: "Шукаю «" + win.results.shown + "» — набрано в іншій розкладці"
                        color: Theme.surfaceVariantFg
                        font: Qt.font({ family: Theme.font, pixelSize: 12 })
                    }
                    Text {
                        visible: searchField.text.trim() !== "" && win.results.list.length === 0
                        Layout.leftMargin: 14
                        text: "Нічого не знайдено"
                        color: Theme.surfaceVariantFg
                        font: Qt.font({ family: Theme.font, pixelSize: 14 })
                    }
                    Repeater {   // результати пошуку
                        model: win.results.list
                        delegate: Rectangle {
                            id: res
                            required property var modelData
                            readonly property var e: win.shell.entry(modelData[0])
                            Layout.fillWidth: true
                            implicitHeight: resCol.implicitHeight + 18
                            radius: rma.pressed ? Theme.rMd : 20
                            Behavior on radius { SpringFast {} }
                            color: rma.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.07) : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 10
                                spacing: 12
                                Symbol { name: res.e ? res.e[2] : "settings"; size: 20; color: Theme.surfaceVariantFg }
                                ColumnLayout {
                                    id: resCol
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    spacing: 0
                                    Text { Layout.fillWidth: true; text: res.modelData[1]; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                                           color: Theme.surfaceFg; font: Qt.font({ family: Theme.font, pixelSize: 14, weight: Font.Medium }) }
                                    Text { text: res.e ? res.e[1] : ""; color: Theme.surfaceVariantFg; font: Qt.font({ family: Theme.font, pixelSize: 12 }) }
                                }
                            }
                            MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: win.go(res.modelData[0], res.modelData[1]) }
                        }
                    }
                    Repeater {
                        model: searchField.text.trim() === "" ? win.shell.sections : []
                        delegate: ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.leftMargin: 14; Layout.topMargin: index ? 12 : 0; Layout.bottomMargin: 2
                                text: modelData[0]
                                color: Theme.surfaceVariantFg
                                font: Qt.font({ family: Theme.font, pixelSize: 12, weight: Font.Bold })
                            }
                            Repeater {
                                model: modelData[1]
                                delegate: Rectangle {
                                    id: item
                                    required property var modelData
                                    readonly property bool sel: win.shell.page === modelData[0]
                                    readonly property bool ported: modelData[3] !== ""
                                    Layout.fillWidth: true
                                    implicitHeight: 48
                                    radius: nma.pressed ? Theme.rMd : height / 2
                                    Behavior on radius { SpringFast {} }
                                    color: sel ? Theme.secondaryContainer : nma.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.07) : "transparent"
                                    Behavior on color { ColorAnimation { duration: Theme.effFast } }
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 12
                                        spacing: 14
                                        Symbol { name: item.modelData[2]; size: 22; fill: item.sel ? 1 : 0
                                                 color: item.sel ? Theme.secondaryContainerFg : Theme.surfaceVariantFg }
                                        Text {
                                            Layout.fillWidth: true
                                            text: item.modelData[1]
                                            color: item.sel ? Theme.secondaryContainerFg : Theme.surfaceFg
                                            font: Qt.font({ family: Theme.font, pixelSize: 14, weight: item.sel ? Font.Bold : Font.Medium })
                                        }
                                        Symbol {   // ще в старій програмі — відкриється окремим вікном
                                            visible: !item.ported
                                            name: "open_in_new"; size: 15
                                            color: Theme.alpha(Theme.surfaceVariantFg, 0.6)
                                        }
                                    }
                                    MouseArea { id: nma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: win.shell.show(item.modelData[0]) }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── сторінка ──
        Item {
            id: content
            anchors { left: rail.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            Loader {
                id: pageLoader
                anchors.fill: parent
                readonly property var e: win.shell.entry(win.shell.page)
                source: e && e[3] ? "pages/" + e[3] + ".qml" : ""
                // перехід між сторінками: легкий підйом і проявлення на пружині
                onLoaded: { slide.y = 24; item.opacity = 0; slide.y = 0; item.opacity = 1; if (win.pendingReveal) revealT.restart() }
                transform: Translate { id: slide; Behavior on y { SpringDefault {} } }
            }
        }

        // ── тост ──
        Rectangle {
            id: toast
            property string text: ""
            anchors.horizontalCenter: content.horizontalCenter
            y: parent.height - (shown ? height + 24 : -10)
            property bool shown: false
            Behavior on y { SpringDefault {} }
            height: 48; radius: 24
            width: toastText.implicitWidth + 44
            color: Theme.surfaceFg
            Text { id: toastText; anchors.centerIn: parent; text: toast.text; color: Theme.surface
                   font: Qt.font({ family: Theme.font, pixelSize: 14, weight: Font.DemiBold }) }
            Timer { id: toastT; interval: 2200; onTriggered: toast.shown = false }
            Connections {
                target: SettingsBackend
                function onToast(t) { toast.text = t; toast.shown = true; toastT.restart() }
            }
        }
    }
}
