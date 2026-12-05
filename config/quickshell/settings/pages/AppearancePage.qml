// Вигляд: палітра теми, шпалери (тема Material You генерується з вибраних), схема кольорів,
// автозміна шпалер, вікна (відступи, рамка, кути, прозорість), ефекти (анімації, розмиття, тіні).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Вигляд"
    property var st: null
    property string applying: ""            // шпалери, для яких зараз генерується тема
    readonly property var o: st ? st.opts : ({})
    Component.onCompleted: SettingsBackend.get("appearance", r => page.st = r)
    function set(k, v) { SettingsBackend.set("appearance", k, v, r => { page.st = r; page.applying = "" }) }

    // ── палітра поточної теми ──
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 112
        radius: 28
        color: Theme.surfaceContainer
        RowLayout {
            anchors.fill: parent; anchors.margins: 20
            spacing: 14
            Repeater {
                model: [[Theme.primary, "Основний"], [Theme.secondaryContainer, "Другорядний"], [Theme.tertiary, "Акцент"],
                        [Theme.primaryContainer, "Контейнер"], [Theme.surfaceContainerHighest, "Поверхня"]]
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 48; implicitHeight: 48; radius: 24
                        color: modelData[0]
                        border.width: 1; border.color: Theme.alpha(Theme.outlineVariant, 0.6)
                        Behavior on color { ColorAnimation { duration: Theme.recolor } }
                    }
                    Text { Layout.alignment: Qt.AlignHCenter; text: modelData[1]; color: Theme.surfaceVariantFg
                           font: Qt.font({ family: Theme.font, pixelSize: 12, weight: Font.Medium }) }
                }
            }
        }
    }

    SGroup {
        title: "Кольори"
        SRow {
            icon: "palette"
            title: "Схема"
            subtitle: "Expressive — насичені акценти навіть на темних і сірих шпалерах"
            SSegmented { width: 260; model: [["Expressive", "expressive", "auto_awesome"], ["Спокійна", "calm", "contrast"]]
                         value: page.st?.scheme; onActivated: v => page.set("scheme", v) }
        }
    }

    // ── шпалери ──
    SGroup {
        title: "Шпалери"
        description: "Клік — нові шпалери й тема Material You з них"
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: flow.implicitHeight + 24
            radius: 22
            color: Theme.surfaceContainer
            property bool segFirst: true      // поводиться як рядок групи
            property bool segLast: true
            Flow {
                id: flow
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 10
                readonly property int cols: Math.max(2, Math.floor((width + spacing) / 170))
                readonly property real cell: (width - spacing * (cols - 1)) / cols
                Repeater {
                    model: page.st ? page.st.walls : []
                    delegate: Item {
                        id: th
                        required property string modelData
                        readonly property bool cur: Theme.c.wallpaper === modelData
                        readonly property bool busy: page.applying === modelData
                        width: flow.cell; height: Math.round(flow.cell * 0.62)
                        scale: tma.pressed ? 0.95 : tma.containsMouse ? 1.04 : 1
                        Behavior on scale { SpringFast {} }
                        ClippingRectangle {
                            anchors.fill: parent
                            radius: th.cur ? 22 : 16
                            Behavior on radius { SpringFast {} }
                            color: Theme.surfaceContainerHigh
                            Image {
                                anchors.fill: parent
                                source: "file://" + th.modelData
                                sourceSize: Qt.size(320, 200)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                            }
                            Rectangle { anchors.fill: parent; color: "black"; opacity: th.busy ? 0.45 : 0
                                        Behavior on opacity { NumberAnimation { duration: Theme.effDefault } } }
                        }
                        Rectangle {   // рамка поточних
                            anchors.fill: parent; anchors.margins: -4
                            radius: 26; color: "transparent"
                            border.width: 3; border.color: Theme.primary
                            opacity: th.cur ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.effDefault } }
                        }
                        Rectangle {   // галочка
                            visible: th.cur && !th.busy
                            anchors { right: parent.right; top: parent.top; margins: 8 }
                            width: 28; height: 28; radius: 14; color: Theme.primary
                            Symbol { anchors.centerIn: parent; name: "check"; size: 18; weight: 700; color: Theme.primaryFg }
                        }
                        Symbol {      // генерується тема
                            visible: th.busy
                            anchors.centerIn: parent
                            name: "progress_activity"; size: 36; color: "white"
                            RotationAnimation on rotation { running: th.busy; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
                        }
                        MouseArea {
                            id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (!th.cur && page.applying === "") { page.applying = th.modelData; page.set("wall", th.modelData) }
                        }
                    }
                }
            }
        }
        SRow { icon: "folder_open"; title: "Відкрити теку шпалер"; subtitle: page.st?.folder ?? ""; clickable: true
               onClicked: SettingsBackend.call("appearance", "folder") }
    }

    SGroup {
        title: "Автозміна шпалер"
        description: "Нові шпалери з теки разом із темою (не під час гри)"
        SRow {
            icon: "autorenew"
            title: "Режим"
            SDropdown { model: [["Вимкнено", "off"], ["Через проміжок часу", "interval"], ["За часом доби", "daytime"]]
                        value: page.st?.auto.MODE; onActivated: v => page.set("auto.MODE", v) }
        }
        SRow {
            visible: page.st?.auto.MODE === "interval"
            title: "Як часто"
            SDropdown { model: [["Кожні 15 хв", "15"], ["Кожні 30 хв", "30"], ["Щогодини", "60"], ["Кожні 2 год", "120"], ["Кожні 4 год", "240"]]
                        value: page.st?.auto.INTERVAL; onActivated: v => page.set("auto.INTERVAL", v) }
        }
        SRow {
            visible: page.st?.auto.MODE === "daytime"
            title: "Світлі шпалери вдень (7–19), темні ввечері"
        }
        SRow { icon: "shuffle"; title: "Змінити зараз"; clickable: true
               onClicked: SettingsBackend.call("appearance", "changeNow", null, r => page.st = r) }
    }

    SGroup {
        title: "Вікна"
        SRow { title: "Відступ між вікнами"
               SStepper { from: 0; to: 40; suffix: " px"; value: page.o["general:gaps_in"] ?? 5; onMoved: v => page.set("opt.general:gaps_in", v) } }
        SRow { title: "Відступ від країв екрана"
               SStepper { from: 0; to: 60; suffix: " px"; value: page.o["general:gaps_out"] ?? 10; onMoved: v => page.set("opt.general:gaps_out", v) } }
        SRow { title: "Товщина рамки"
               SStepper { from: 0; to: 8; suffix: " px"; value: page.o["general:border_size"] ?? 2; onMoved: v => page.set("opt.general:border_size", v) } }
        SRow { title: "Заокруглення кутів"
               SStepper { from: 0; to: 40; suffix: " px"; value: page.o["decoration:rounding"] ?? 16; onMoved: v => page.set("opt.decoration:rounding", v) } }
        SRow {
            title: "Прозорість неактивних вікон"
            SSlider { width: 280; from: 0.5; to: 1; step: 0.02; value: page.o["decoration:inactive_opacity"] ?? 1
                      onCommitted: v => page.set("opt.decoration:inactive_opacity", v) }
        }
        SRow { title: "Притіняти неактивні вікна"
               SSwitch { checked: !!page.o["decoration:dim_inactive"]; onToggled: v => page.set("opt.decoration:dim_inactive", v) } }
    }

    SGroup {
        title: "Ефекти"
        SRow { icon: "animation"; title: "Анімації"
               SSwitch { checked: !!page.o["animations:enabled"]; onToggled: v => page.set("opt.animations:enabled", v) } }
        SRow { icon: "blur_on"; title: "Розмиття"; subtitle: "Під панелями й прозорими вікнами; вимкни, щоб зекономити батарею"
               SSwitch { checked: !!page.o["decoration:blur:enabled"]; onToggled: v => page.set("opt.decoration:blur:enabled", v) } }
        SRow { visible: !!page.o["decoration:blur:enabled"]; title: "Сила розмиття"
               SStepper { from: 1; to: 20; value: page.o["decoration:blur:size"] ?? 8; onMoved: v => page.set("opt.decoration:blur:size", v) } }
        SRow { visible: !!page.o["decoration:blur:enabled"]; title: "Проходи розмиття"; subtitle: "Більше — плавніше, але важче для відеокарти"
               SStepper { from: 1; to: 6; value: page.o["decoration:blur:passes"] ?? 2; onMoved: v => page.set("opt.decoration:blur:passes", v) } }
        SRow { icon: "shadow"; title: "Тіні"
               SSwitch { checked: !!page.o["decoration:shadow:enabled"]; onToggled: v => page.set("opt.decoration:shadow:enabled", v) } }
    }

    SGroup {
        SRow { icon: "restart_alt"; title: "Скинути вигляд до типового"; clickable: true
               onClicked: SettingsBackend.call("appearance", "reset", null, r => page.st = r) }
    }
}
