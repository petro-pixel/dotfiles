// MPRIS: назва треку; клік — пауза, правий — далі, прокрутка — попередній/наступний.
// Наведення — картка з обкладинкою і кнопками.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.services
import qs.widgets

Island {
    id: root
    readonly property var players: Mpris.players.values
    readonly property var player: players.find(p => p.isPlaying) ?? players[0] ?? null
    property bool show: true
    visible: show && player !== null && (player.trackTitle ?? "") !== ""
    padding: 3
    color: Theme.alpha(Theme.secondaryContainer, 0.85)
    opacity: player?.isPlaying ? 1 : 0.75
    Behavior on opacity { NumberAnimation { duration: Theme.anim } }

    readonly property var icons: ({ spotify: "music_note", firefox: "music_note", chromium: "music_note", "google-chrome": "music_note", mpv: "movie", kdeconnect: "smartphone" })

    Chip {
        id: chip
        icon: root.player?.isPlaying ? (root.icons[(root.player.desktopEntry || root.player.identity || "").toLowerCase()] ?? "music_note") : "pause"
        text: root.player?.trackTitle ?? ""
        fg: Theme.secondaryContainerFg
        hoverBg: Theme.secondaryContainer
        hPad: 11
        Layout.maximumWidth: 300
        onClicked: root.player?.togglePlaying()
        onRightClicked: root.player?.next()
        onScrolled: d => d > 0 ? root.player?.previous() : root.player?.next()
        onHoveredChanged: hovered ? openT.restart() : (openT.stop(), closeT.restart())
    }
    Timer { id: openT; interval: 600; onTriggered: card.visible = true }
    Timer { id: closeT; interval: 400; onTriggered: if (!cardMouse.containsMouse && !chip.hovered) card.visible = false }

    PopupWindow {
        id: card
        visible: false
        anchor.item: root
        anchor.edges: Config.bottom ? Edges.Top : Edges.Bottom
        anchor.gravity: Config.bottom ? Edges.Top : Edges.Bottom
        anchor.margins.top: Config.bottom ? 0 : 8
        anchor.margins.bottom: Config.bottom ? 8 : 0
        implicitWidth: 340
        implicitHeight: 128
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: 24
            color: Theme.alpha(Theme.surfaceContainer, 0.96)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            MouseArea { id: cardMouse; anchors.fill: parent; hoverEnabled: true; onExited: closeT.restart() }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 14
                ClippingRectangle {
                    implicitWidth: 100; implicitHeight: 100
                    radius: 16
                    color: Theme.surfaceContainerHigh
                    Image {
                        anchors.fill: parent
                        source: root.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !(root.player?.trackArtUrl)
                        text: "music_note"; font.family: Theme.symbols; font.pixelSize: 40; color: Theme.surfaceVariantFg; renderType: Text.NativeRendering
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: root.player?.trackTitle ?? ""
                        color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold
                    }
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: root.player?.trackArtist ?? ""
                        color: Theme.surfaceVariantFg; font.family: Theme.font; font.pixelSize: 13
                    }
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: root.player?.identity ?? ""
                        color: Theme.outline; font.family: Theme.font; font.pixelSize: 12
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        spacing: 4
                        Chip { icon: "skip_previous"; iconSize: 18; onClicked: root.player?.previous() }
                        Chip {
                            icon: root.player?.isPlaying ? "pause" : "play_arrow"; iconSize: 18
                            bg: Theme.primary; fg: Theme.primaryFg; hoverBg: Theme.alpha(Theme.primary, 0.85); hPad: 12
                            onClicked: root.player?.togglePlaying()
                        }
                        Chip { icon: "skip_next"; iconSize: 18; onClicked: root.player?.next() }
                    }
                }
            }
        }
    }
}
