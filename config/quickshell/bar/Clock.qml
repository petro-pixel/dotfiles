// Годинник + календар (клік). Правий клік — повна дата.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.widgets

Island {
    id: root
    padding: 4
    property bool long: false
    readonly property var loc: Qt.locale("uk_UA")

    SystemClock { id: clock; precision: Config.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes }
    readonly property string timeFmt: (Config.clock24 ? "HH:mm" : "h:mm") + (Config.clockSeconds ? ":ss" : "") + (Config.clock24 ? "" : " AP")

    Chip {
        text: root.long ? root.loc.toString(clock.date, "dddd, d MMMM yyyy  ") + Qt.formatTime(clock.date, root.timeFmt)
            : (Config.clockDate ? root.loc.toString(clock.date, "ddd, d MMM  ") : "") + Qt.formatTime(clock.date, root.timeFmt)
        // M3 Expressive: «emphasized» цифри змінного шрифту; наведення — вага й ширина ростуть на пружині
        fontSize: 17
        wght: hovered || cal.visible ? 1000 : 650
        wdth: hovered || cal.visible ? 151 : 100
        Behavior on wght { SpringDefault {} }
        Behavior on wdth { SpringDefault {} }
        fg: cal.visible ? Theme.primaryContainerFg : Theme.surfaceFg
        bg: cal.visible ? Theme.primaryContainer : "transparent"
        hPad: 14
        tooltip: cal.visible ? "" : root.loc.toString(clock.date, "dddd, d MMMM yyyy")
        // клік по годиннику, коли календар щойно закрився кліком поза ним — не відкривати знову
        onClicked: cal.toggle()
        onRightClicked: root.long = !root.long
    }

    BarPopup {
        id: cal
        owner: root
        implicitWidth: 340
        implicitHeight: box.implicitHeight
        property date month: new Date(clock.date.getFullYear(), clock.date.getMonth(), 1)
        property date sel: clock.date        // вибраний день — його події показуються під календарем
        onVisibleChanged: if (visible) { month = new Date(clock.date.getFullYear(), clock.date.getMonth(), 1); sel = clock.date; Google.refresh() }
        readonly property var selEvents: Google.eventsOn(sel)

        Rectangle {
            id: box
            width: parent.width
            implicitHeight: col.implicitHeight + 32
            radius: 24
            color: Theme.alpha(Theme.surfaceContainer, 0.96)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)

            WheelHandler {
                onWheel: e => cal.month = new Date(cal.month.getFullYear(), cal.month.getMonth() + (e.angleDelta.y > 0 ? -1 : 1), 1)
            }

            ColumnLayout {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: { const s = root.loc.standaloneMonthName(cal.month.getMonth()); return s[0].toUpperCase() + s.slice(1) + " " + cal.month.getFullYear() }
                        color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold
                    }
                    Chip { icon: "chevron_left"; hPad: 8; onClicked: cal.month = new Date(cal.month.getFullYear(), cal.month.getMonth() - 1, 1) }
                    Chip { icon: "chevron_right"; hPad: 8; onClicked: cal.month = new Date(cal.month.getFullYear(), cal.month.getMonth() + 1, 1) }
                }

                GridLayout {
                    columns: 7
                    rowSpacing: 2
                    columnSpacing: 2
                    Layout.fillWidth: true
                    Repeater {
                        model: ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"]
                        Text {
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: index >= 5 ? Theme.primary : Theme.surfaceVariantFg
                            font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Bold
                        }
                    }
                    Repeater {
                        model: 42
                        Rectangle {
                            id: dcell
                            required property int index
                            readonly property int offset: (cal.month.getDay() + 6) % 7
                            readonly property date day: new Date(cal.month.getFullYear(), cal.month.getMonth(), index - offset + 1)
                            readonly property bool inMonth: day.getMonth() === cal.month.getMonth()
                            readonly property bool today: day.toDateString() === clock.date.toDateString()
                            readonly property bool selected: day.toDateString() === cal.sel.toDateString()
                            readonly property bool hasEvents: Google.eventsOn(day).length > 0
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: dma.pressed ? Theme.rSm : height / 2
                            Behavior on radius { SpringFast {} }
                            color: today ? Theme.primary : selected ? Theme.secondaryContainer
                                 : dma.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.08) : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.effFast } }
                            MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cal.sel = dcell.day }
                            Rectangle {   // крапка: цього дня є події
                                visible: dcell.hasEvents
                                width: 4; height: 4; radius: 2
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                                color: dcell.today ? Theme.primaryFg : Theme.tertiary
                            }
                            Text {
                                anchors.centerIn: parent
                                text: parent.day.getDate()
                                font.family: Theme.font; font.pixelSize: 13
                                font.weight: parent.today ? Font.Bold : Font.Medium
                                color: parent.today ? Theme.primaryFg
                                     : parent.inMonth ? Theme.surfaceFg : Theme.alpha(Theme.surfaceVariantFg, 0.4)
                            }
                        }
                    }
                }

                // ── події вибраного дня (Google Calendar) ──
                ColumnLayout {
                    visible: Google.ready
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        Symbol { name: "event"; fill: 1; size: 18; color: Theme.primary }
                        Text {
                            Layout.fillWidth: true
                            text: cal.sel.toDateString() === clock.date.toDateString() ? "Сьогодні"
                                : (s => s[0].toUpperCase() + s.slice(1))(root.loc.toString(cal.sel, "dddd, d MMMM"))
                            color: Theme.surfaceFg
                            font: Qt.font({ family: Theme.font, pixelSize: Theme.titleMd, weight: Font.Bold })
                        }
                        Chip { icon: "add"; iconSize: 16; hPad: 6; implicitHeight: 30; tooltip: "Нова подія в Google Календарі"
                               onClicked: { cal.visible = false; Google.open("https://calendar.google.com/calendar/r/eventedit?dates="
                                   + Qt.formatDate(cal.sel, "yyyyMMdd") + "/" + Qt.formatDate(new Date(cal.sel.getTime() + 86400000), "yyyyMMdd")) } }
                    }
                    Text {
                        visible: cal.selEvents.length === 0
                        text: "Подій немає"
                        color: Theme.outline
                        font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd })
                        Layout.leftMargin: 26
                    }
                    Repeater {
                        model: cal.selEvents
                        delegate: Rectangle {
                            id: ev
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: evCol.implicitHeight + 14
                            radius: Theme.rMd
                            color: evh.hovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                            Behavior on color { ColorAnimation { duration: Theme.effFast } }
                            HoverHandler { id: evh; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { cal.visible = false; Google.open(ev.modelData.link) } }
                            Rectangle {   // колір календаря
                                width: 4; radius: 2
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 7 }
                                color: ev.modelData.color || Theme.primary
                            }
                            ColumnLayout {
                                id: evCol
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 20; rightMargin: 10 }
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: ev.modelData.title
                                    color: Theme.surfaceFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd, weight: Font.DemiBold })
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: (ev.modelData.allDay ? "Весь день"
                                          : Qt.formatTime(new Date(ev.modelData.start), "HH:mm") + "–" + Qt.formatTime(new Date(ev.modelData.end), "HH:mm"))
                                          + (ev.modelData.location ? " · " + ev.modelData.location : "")
                                    color: Theme.surfaceVariantFg
                                    font: Qt.font({ family: Theme.font, pixelSize: 12 })
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // ── завдання (Google Tasks) ──
                ColumnLayout {
                    visible: Google.ready && Google.tasks.length > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Symbol { name: "task_alt"; fill: 1; size: 18; color: Theme.primary }
                        Text {
                            Layout.fillWidth: true
                            text: "Завдання · " + Google.tasks.length
                            color: Theme.surfaceFg
                            font: Qt.font({ family: Theme.font, pixelSize: Theme.titleMd, weight: Font.Bold })
                        }
                    }
                    Repeater {
                        model: Google.tasks.slice(0, 6)
                        delegate: RowLayout {
                            id: tk
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8
                            Rectangle {   // галочка: позначити виконаним
                                implicitWidth: 30; implicitHeight: 30; radius: 15
                                color: tkm.containsMouse ? Theme.alpha(Theme.primary, 0.15) : "transparent"
                                Symbol { anchors.centerIn: parent; name: tkm.containsMouse ? "check_circle" : "radio_button_unchecked"
                                         fill: tkm.containsMouse ? 1 : 0; size: 22; color: Theme.primary }
                                MouseArea { id: tkm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: Google.complete(tk.modelData) }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: tk.modelData.title
                                color: Theme.surfaceFg
                                font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd })
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: tk.modelData.due !== ""
                                text: tk.modelData.due ? root.loc.toString(new Date(tk.modelData.due + "T12:00:00"), "d MMM") : ""
                                color: tk.modelData.due && tk.modelData.due < Google.dayKey(clock.date) ? Theme.error : Theme.surfaceVariantFg
                                font: Qt.font({ family: Theme.font, pixelSize: 12, weight: Font.Medium })
                            }
                        }
                    }
                }
            }
        }
    }
}
