// Меню значка трею в стилі панелі (замість квадратного меню Qt): пункти, прапорці, підменю з кнопкою «назад».
// Пункти читаються з DBusMenu програми (QsMenuOpener), клік — entry.triggered().
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.widgets

BarPopup {
    id: menu
    property var trayItem: null
    property var stack: []                  // відкриті підменю (QsMenuEntry), останнє — поточне
    implicitWidth: 270
    implicitHeight: card.implicitHeight + 12

    function openFor(anchorItem, item) {
        if (visible && trayItem === item) { close(); return }
        visible = false
        owner = anchorItem; trayItem = item; stack = []
        place(); visible = true
    }
    function clean(t) { return (t || "").replace(/_(.)/g, "$1") }   // мнемоніки «_Вийти» → «Вийти»
    onVisibleChanged: if (!visible) stack = []

    QsMenuOpener {
        id: opener
        menu: menu.stack.length ? menu.stack[menu.stack.length - 1] : (menu.trayItem ? menu.trayItem.menu : null)
    }

    Rectangle {
        id: card
        width: parent.width
        implicitHeight: col.implicitHeight + 16
        radius: Theme.rXl - 6
        color: Theme.alpha(Theme.surfaceContainer, 0.97)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.6)
        transformOrigin: Config.bottom ? Item.Bottom : Item.Top
        scale: menu.visible ? 1 : 0.9
        opacity: menu.visible ? 1 : 0
        Behavior on scale { SpringDefault {} }
        Behavior on opacity { NumberAnimation { duration: Theme.effDefault } }

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 1

            // заголовок: назва програми або «назад» у підменю
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: Theme.rMd
                color: menu.stack.length && bma.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.08) : "transparent"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 8
                    Symbol { visible: menu.stack.length > 0; name: "arrow_back"; size: 18; color: Theme.primary }
                    Text {
                        Layout.fillWidth: true
                        text: menu.stack.length ? menu.clean(menu.stack[menu.stack.length - 1].text)
                            : (menu.trayItem ? (menu.trayItem.tooltipTitle || menu.trayItem.title || menu.trayItem.id) : "")
                        color: Theme.primary
                        font: Qt.font({ family: Theme.font, pixelSize: Theme.labelLg, weight: Font.Bold })
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    id: bma; anchors.fill: parent; hoverEnabled: true
                    enabled: menu.stack.length > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: menu.stack = menu.stack.slice(0, -1)
                }
            }

            Repeater {
                model: opener.children
                delegate: Item {
                    id: row
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: modelData.isSeparator ? 9 : 38

                    Rectangle {   // роздільник
                        visible: row.modelData.isSeparator
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 }
                        height: 1
                        color: Theme.alpha(Theme.outlineVariant, 0.8)
                    }

                    Rectangle {
                        visible: !row.modelData.isSeparator
                        anchors.fill: parent
                        radius: ema.pressed ? Theme.rSm : Theme.rMd
                        Behavior on radius { SpringFast {} }
                        color: ema.containsMouse && row.modelData.enabled ? Theme.alpha(Theme.surfaceFg, ema.pressed ? 0.12 : 0.08) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.effFast } }
                        opacity: row.modelData.enabled ? 1 : 0.45

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 8
                            spacing: 10
                            Item {
                                implicitWidth: 20; implicitHeight: 20
                                // прапорець / перемикач
                                Symbol {
                                    anchors.centerIn: parent
                                    visible: row.modelData.buttonType !== 0
                                    name: row.modelData.buttonType === 2
                                        ? (row.modelData.checkState === Qt.Checked ? "radio_button_checked" : "radio_button_unchecked")
                                        : (row.modelData.checkState === Qt.Checked ? "check_box" : "check_box_outline_blank")
                                    fill: row.modelData.checkState === Qt.Checked ? 1 : 0
                                    size: 20
                                    color: Theme.primary
                                }
                                IconImage {
                                    anchors.fill: parent
                                    visible: row.modelData.buttonType === 0 && row.modelData.icon !== ""
                                    source: row.modelData.icon
                                    asynchronous: true
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: menu.clean(row.modelData.text)
                                color: Theme.surfaceFg
                                font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd, weight: Font.Medium })
                                elide: Text.ElideRight
                            }
                            Symbol { visible: row.modelData.hasChildren; name: "chevron_right"; size: 18; color: Theme.surfaceVariantFg }
                        }
                        MouseArea {
                            id: ema
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: row.modelData.enabled
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (row.modelData.hasChildren) menu.stack = menu.stack.concat([row.modelData])
                                else { row.modelData.triggered(); menu.close() }
                            }
                        }
                    }
                }
            }
        }
    }
}
