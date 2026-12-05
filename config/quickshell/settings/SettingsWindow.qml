// Вікно налаштувань: навігаційна панель (розділи) + сторінка з пружинним переходом + тост.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.widgets

FloatingWindow {
    id: win
    required property var shell
    title: "Налаштування"
    implicitWidth: 1040
    implicitHeight: 720
    color: Theme.surface
    visible: true
    onVisibleChanged: if (!visible) shell.open = false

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
                    Repeater {
                        model: win.shell.sections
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
                onLoaded: { slide.y = 24; item.opacity = 0; slide.y = 0; item.opacity = 1 }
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
