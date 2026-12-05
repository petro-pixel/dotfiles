// Gmail на панелі: свіжі непрочитані з «Основних» + попап з останніми листами (дані — services/Google.qml).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.widgets

Island {
    id: root
    padding: 4
    visible: Google.ready && Config.mod("mail")

    function ago(ts) {
        if (!ts) return ""
        const m = Math.round((Date.now() / 1000 - ts) / 60)
        if (m < 60) return m + " хв"
        if (m < 1440) return Math.round(m / 60) + " год"
        return Qt.locale("uk_UA").toString(new Date(ts * 1000), "d MMM")
    }

    Chip {
        symbol: Google.unread > 0 ? "mark_email_unread" : "mail"
        symbolFill: Google.unread > 0 || pop.visible ? 1 : 0
        text: Google.unread > 0 ? String(Google.unread) : ""
        wght: Theme.wEmphasized
        fg: pop.visible ? Theme.primaryContainerFg : Google.unread > 0 ? Theme.secondaryContainerFg : Theme.surfaceFg
        bg: pop.visible ? Theme.primaryContainer : Google.unread > 0 ? Theme.secondaryContainer : "transparent"
        hoverBg: Google.unread > 0 || pop.visible ? bg : Theme.alpha(Theme.surfaceContainerHighest, 0.95)
        tooltip: pop.visible ? "" : Google.unread > 0 ? `Gmail: ${Google.unread} нових за тиждень` : "Gmail"
        onClicked: pop.toggle()
        onRightClicked: Google.open("https://mail.google.com/")
    }

    BarPopup {
        id: pop
        owner: root
        implicitWidth: 380
        implicitHeight: card.implicitHeight + 12
        onVisibleChanged: if (visible) Google.refresh()

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: col.implicitHeight + 32
            radius: Theme.rXl
            color: Theme.alpha(Theme.surfaceContainer, 0.97)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            transformOrigin: Config.bottom ? Item.Bottom : Item.Top
            scale: pop.visible ? 1 : 0.9
            opacity: pop.visible ? 1 : 0
            Behavior on scale { SpringDefault {} }
            Behavior on opacity { NumberAnimation { duration: Theme.effDefault } }

            ColumnLayout {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle {
                        implicitWidth: 44; implicitHeight: 44; radius: Theme.rLg
                        color: Theme.primaryContainer
                        Symbol { anchors.centerIn: parent; name: "mail"; fill: 1; size: 26; color: Theme.primaryContainerFg }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: Google.unread > 0 ? Google.unread + " нових" : "Нових листів немає"
                            color: Theme.surfaceFg
                            font: Qt.font({ family: Theme.font, pixelSize: Theme.titleLg, variableAxes: { "wght": 800, "wdth": 105 } })
                            renderType: Text.NativeRendering
                        }
                        Text {
                            Layout.fillWidth: true
                            text: (Google.data.account ?? "") + (Google.unreadAll ? ` · усього непрочитаних ${Google.unreadAll}` : "")
                            color: Theme.surfaceVariantFg
                            font: Qt.font({ family: Theme.font, pixelSize: Theme.labelMd })
                            elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap
                        }
                    }
                    Chip { icon: Google.busy ? "sync" : "refresh"; iconSize: 16; hPad: 6; implicitHeight: 30
                           tooltip: Google.busy ? "Оновлюю…" : "Оновити"; onClicked: Google.refresh() }
                }

                Text {
                    visible: !Google.ok && (Google.data.error ?? "") !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Не вдалося оновити: " + (Google.data.error ?? "")
                    color: Theme.error
                    font: Qt.font({ family: Theme.font, pixelSize: Theme.labelMd })
                }

                // останні непрочитані
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Repeater {
                        model: Google.mails
                        delegate: Rectangle {
                            id: mrow
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 54
                            radius: Theme.rLg
                            color: mh.hovered ? Theme.surfaceContainerHigh : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.effFast } }
                            HoverHandler { id: mh; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { pop.visible = false; Google.open(mrow.modelData.link) } }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 10
                                Rectangle {   // аватар-літера
                                    implicitWidth: 34; implicitHeight: 34; radius: 17
                                    color: Theme.tertiaryContainer
                                    Text {
                                        anchors.centerIn: parent
                                        text: (mrow.modelData.from || "?").charAt(0).toUpperCase()
                                        color: Theme.tertiaryContainerFg
                                        font: Qt.font({ family: Theme.font, pixelSize: 15, weight: Font.Bold })
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1     // інакше довга тема розтягує рядок за край картки
                                    spacing: 1
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            Layout.fillWidth: true
                                            text: mrow.modelData.from
                                            color: Theme.surfaceFg
                                            font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd, weight: Font.Bold })
                                            elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap
                                        }
                                        Text {
                                            text: root.ago(mrow.modelData.ts)
                                            color: Theme.outline
                                            font: Qt.font({ family: Theme.font, pixelSize: 11 })
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: mrow.modelData.subject
                                        color: Theme.surfaceVariantFg
                                        font: Qt.font({ family: Theme.font, pixelSize: 13 })
                                        elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {   // відкрити Gmail
                    Layout.fillWidth: true
                    implicitHeight: 42
                    radius: oma.pressed ? Theme.rMd : height / 2
                    Behavior on radius { SpringFast {} }
                    color: Theme.primary
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        Symbol { name: "open_in_new"; size: 18; color: Theme.primaryFg }
                        Text { text: "Відкрити Gmail"; color: Theme.primaryFg; font: Qt.font({ family: Theme.font, pixelSize: Theme.labelLg, weight: Font.Bold }) }
                    }
                    MouseArea { id: oma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { pop.visible = false; Google.open("https://mail.google.com/mail/u/0/#inbox") } }
                }
            }
        }
    }
}
