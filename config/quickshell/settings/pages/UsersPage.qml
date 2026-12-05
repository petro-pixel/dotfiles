// Користувач і час: фото (AccountsService), ім'я для привітання на екрані блокування, автоматичний час,
// часовий пояс (пошук серед ~500), формат 24/12 год (панель, екран блокування, hyprlock).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Користувач і час"
    property var st: null
    property bool tzOpen: false
    Component.onCompleted: SettingsBackend.get("users", r => { page.st = r; nameField.text = r.name })
    function set(k, v) { SettingsBackend.set("users", k, v, r => page.st = r) }

    // ── фото й ім'я ──
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 200
        radius: 28
        color: Theme.surfaceContainer
        RowLayout {
            anchors.fill: parent; anchors.margins: 24
            spacing: 26
            Item {   // фото на фігурі «печиво»
                implicitWidth: 148; implicitHeight: 148
                Cookie { anchors.fill: parent; color: Theme.primaryContainer; lobes: 10; depth: 0.06
                         rotation: am.containsMouse ? 18 : 0; Behavior on rotation { SpringDefault {} } }
                ClippingRectangle {
                    anchors.centerIn: parent
                    width: 116; height: 116; radius: 58
                    color: Theme.secondaryContainer
                    Image {
                        anchors.fill: parent
                        visible: (page.st?.avatar ?? "") !== ""
                        source: page.st?.avatar ? "file://" + page.st.avatar + "?" + page.st.avatarStamp : ""
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !(page.st?.avatar)
                        text: (page.st?.name || page.st?.user || "?").charAt(0).toUpperCase()
                        color: Theme.secondaryContainerFg
                        font: Qt.font({ family: Theme.font, pixelSize: 48, weight: Font.Black })
                    }
                }
                Rectangle {   // кнопка «змінити» на фото
                    anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                    width: 40; height: 40; radius: am.pressed ? Theme.rMd : 20
                    Behavior on radius { SpringFast {} }
                    color: Theme.primary
                    Symbol { anchors.centerIn: parent; name: "photo_camera"; fill: 1; size: 20; color: Theme.primaryFg }
                }
                MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: SettingsBackend.call("users", "avatar", null, r => page.st = r) }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    text: page.st?.name || page.st?.user || ""
                    color: Theme.surfaceFg
                    font: Qt.font({ family: Theme.font, pixelSize: 30, variableAxes: { "wght": 800 } })
                    renderType: Text.NativeRendering
                }
                Text { text: "Користувач " + (page.st?.user ?? ""); color: Theme.surfaceVariantFg; font: Qt.font({ family: Theme.font, pixelSize: 14 }) }
            }
        }
    }

    SGroup {
        title: "Обліковий запис"
        SRow {
            icon: "badge"
            title: "Ім'я"
            subtitle: "У привітанні на екрані блокування"
            STextField { id: nameField; width: 240; anchors.verticalCenter: parent.verticalCenter; placeholder: "Ім'я"
                         onAccepted: t => page.set("name", t) }
            SButton { anchors.verticalCenter: parent.verticalCenter; kind: "tonal"; text: "Зберегти"
                      opacity: nameField.text !== (page.st?.name ?? "") && nameField.text.trim() !== "" ? 1 : 0.38
                      onClicked: if (nameField.text !== page.st?.name && nameField.text.trim() !== "") page.set("name", nameField.text.trim()) }
        }
    }

    SGroup {
        title: "Дата й час"
        SRow {
            icon: "update"
            title: "Автоматичний час"
            subtitle: "Синхронізація з інтернетом (NTP)"
            SSwitch { checked: page.st?.ntp ?? true; onToggled: v => page.set("ntp", v) }
        }
        SRow {
            icon: "public"
            title: "Часовий пояс"
            subtitle: page.st?.timezone ?? ""
            clickable: true
            onClicked: { page.tzOpen = !page.tzOpen; if (page.tzOpen) { tzFilter.text = ""; tzFilter.focusField() } }
            Symbol { anchors.verticalCenter: parent.verticalCenter; name: "expand_more"; size: 22; color: Theme.surfaceVariantFg
                     rotation: page.tzOpen ? 180 : 0; Behavior on rotation { SpringDefault {} } }
        }
        Rectangle {   // пошук поясу — розкривається під рядком
            visible: page.tzOpen
            property bool segFirst: false
            property bool segLast: false
            Layout.fillWidth: true
            implicitHeight: 320
            radius: 5
            color: Theme.surfaceContainer
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 12
                spacing: 8
                STextField { id: tzFilter; Layout.fillWidth: true; placeholder: "Пошук: Kyiv, Warsaw, London…" }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: (page.st?.zones ?? []).filter(z => z.toLowerCase().includes(tzFilter.text.toLowerCase().replace(/\s+/g, "_")))
                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool sel: modelData === page.st?.timezone
                        width: ListView.view.width; height: 42
                        radius: zm.pressed ? Theme.rSm : Theme.rMd
                        Behavior on radius { SpringFast {} }
                        color: sel ? Theme.secondaryContainer : zm.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.07) : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12
                            Text { Layout.fillWidth: true; text: modelData.replace(/_/g, " ")
                                   color: sel ? Theme.secondaryContainerFg : Theme.surfaceFg
                                   font: Qt.font({ family: Theme.font, pixelSize: 14, weight: sel ? Font.Bold : Font.Normal }) }
                            Symbol { visible: sel; name: "check"; size: 18; color: Theme.secondaryContainerFg }
                        }
                        MouseArea { id: zm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { page.tzOpen = false; if (!parent.sel) page.set("timezone", modelData) } }
                    }
                }
            }
        }
        SRow {
            icon: "schedule"
            title: "Формат часу"
            subtitle: "На панелі й екрані блокування"
            SSegmented { width: 260; model: [["24 год · 14:30", true], ["12 год · 2:30 PM", false]]
                         value: page.st?.clock24 ?? true; onActivated: v => page.set("clock", v ? "24" : "12") }
        }
        SRow {
            icon: "calendar_today"
            title: "Зараз"
            SystemClock { id: clk; precision: SystemClock.Minutes }
            subtitle: Qt.locale("uk_UA").toString(clk.date, "dddd, d MMMM yyyy  ") + Qt.formatTime(clk.date, (page.st?.clock24 ?? true) ? "HH:mm" : "h:mm AP")
        }
    }
}
