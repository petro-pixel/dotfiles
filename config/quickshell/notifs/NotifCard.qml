// Картка сповіщення: іконка/зображення, програма, час, заголовок, текст, кнопки дій.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.services
import qs.widgets

Rectangle {
    id: card
    required property var notif
    property bool popup: false
    signal closed()

    readonly property bool critical: notif?.urgency === NotificationUrgency.Critical
    readonly property string iconSrc: {
        const i = notif?.image || ""
        if (i) return i
        const a = notif?.appIcon || ""
        if (a.startsWith("/") ) return "file://" + a
        if (a.includes("://")) return a
        return a ? Quickshell.iconPath(a, true) : ""
    }

    implicitHeight: col.implicitHeight + 24
    radius: 16
    color: critical ? Theme.errorContainer
         : popup ? Theme.alpha(Theme.surfaceContainer, 0.96) : Theme.surfaceContainerHigh
    border.width: popup ? 1 : 0
    border.color: Theme.alpha(Theme.outlineVariant, 0.6)
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    readonly property color fg: critical ? Theme.errorContainerFg : Theme.surfaceFg
    readonly property color fg2: critical ? Theme.errorContainerFg : Theme.surfaceVariantFg

    HoverHandler { id: hover }
    TapHandler {   // клік по картці — дія за замовчуванням (або просто закрити)
        onTapped: {
            const def = card.notif?.actions.find(a => a.identifier === "default")
            if (def) def.invoke()
            card.closed()
        }
    }

    RowLayout {
        id: row
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 12

        ClippingRectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 48; implicitHeight: 48
            radius: 12
            color: Theme.alpha(Theme.primary, 0.16)
            visible: true
            IconImage {
                anchors.fill: parent
                anchors.margins: card.notif?.image ? 0 : 6
                source: card.iconSrc
                visible: card.iconSrc !== ""
                asynchronous: true
            }
            Text {
                anchors.centerIn: parent
                visible: card.iconSrc === ""
                text: "notifications"; color: Theme.primary; font.family: Theme.symbols; font.pixelSize: 24; renderType: Text.NativeRendering
            }
        }

        ColumnLayout {
            id: col
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: card.notif?.appName || "Сповіщення"
                    color: card.fg2; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    property real born: Date.now()
                    text: card.popup ? "зараз" : Qt.formatTime(new Date(born), "HH:mm")
                    color: card.fg2; font.family: Theme.font; font.pixelSize: 11
                }
                Rectangle {   // закрити
                    implicitWidth: 22; implicitHeight: 22; radius: 11
                    color: xma.containsMouse ? Theme.alpha(card.fg, 0.14) : "transparent"
                    opacity: hover.hovered || !card.popup ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Symbol { anchors.centerIn: parent; name: "close"; color: card.fg; size: 16; weight: 600 }
                    MouseArea { id: xma; anchors.fill: parent; hoverEnabled: true; onClicked: { card.notif?.dismiss(); card.closed() } }
                }
            }
            Text {
                Layout.fillWidth: true
                text: card.notif?.summary ?? ""
                visible: text !== ""
                color: card.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: card.notif?.body ?? ""
                visible: text !== ""
                textFormat: Text.StyledText
                color: card.fg2; font.family: Theme.font; font.pixelSize: 13
                wrapMode: Text.Wrap; maximumLineCount: card.popup ? 4 : 6; elide: Text.ElideRight
                linkColor: Theme.primary
                onLinkActivated: l => Qt.openUrlExternally(l)
            }
            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 6
                visible: (card.notif?.actions ?? []).filter(a => a.identifier !== "default").length > 0
                Repeater {
                    model: (card.notif?.actions ?? []).filter(a => a.identifier !== "default")
                    Chip {
                        required property var modelData
                        text: modelData.text
                        fontSize: 13
                        hPad: 12
                        bg: Theme.alpha(Theme.primary, 0.16)
                        hoverBg: Theme.alpha(Theme.primary, 0.28)
                        fg: card.critical ? Theme.errorContainerFg : Theme.primary
                        onClicked: { modelData.invoke(); card.closed() }
                    }
                }
            }
        }
    }
}
