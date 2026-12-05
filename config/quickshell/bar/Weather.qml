// Погода на панелі + попап із прогнозом (M3 Expressive).
// Чип: іконка Material Symbols + температура (weather.py, раз на 15 хв).
// Клік — попап: зараз, погодинно на добу, 3 дні з діапазоном температур. Правий клік — wttr.in у браузері.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import qs.widgets

Island {
    id: root
    padding: 4
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/weather.py"
    property var now: null          // короткі дані для чипа
    property var full: null         // повний прогноз для попапа
    visible: now !== null && Config.mod("weather")

    function tempStr(t) { return (t > 0 ? "+" : t < 0 ? "−" : "") + Math.abs(t) + "°" }

    Chip {
        symbol: root.now ? root.now.sym : "cloud"
        symbolFill: 1
        text: root.now ? root.tempStr(root.now.temp) : ""
        wght: pop.visible || hovered ? Theme.wHeavy : Theme.wEmphasized
        Behavior on wght { SpringDefault {} }
        fg: pop.visible ? Theme.tertiaryContainerFg : Theme.surfaceFg
        bg: pop.visible ? Theme.tertiaryContainer : "transparent"
        hPad: 10
        tooltip: pop.visible || !root.now ? "" : "Прогноз погоди"
        onClicked: pop.toggle()
        onRightClicked: Quickshell.execDetached([root.script, "open"])
    }

    // ── дані ──
    Process {
        id: shortP
        command: [root.script]
        stdout: StdioCollector {
            onStreamFinished: { try { const j = JSON.parse(text); root.now = j.sym ? j : null } catch (e) {} }
        }
    }
    Timer { interval: 900000; running: true; repeat: true; triggeredOnStart: true; onTriggered: shortP.running = true }
    Process {
        id: fullP
        command: [root.script, "full"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.full = JSON.parse(text) } catch (e) {} }
        }
    }

    // ── попап ──
    BarPopup {
        id: pop
        owner: root
        implicitWidth: 400
        implicitHeight: card.implicitHeight + 12
        onVisibleChanged: if (visible) { fullP.running = true; shortP.running = true }

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: col.implicitHeight + 36
            radius: Theme.rXl
            color: Theme.alpha(Theme.surfaceContainer, 0.97)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            // поява: пружинний масштаб від панелі
            transformOrigin: Config.bottom ? Item.Bottom : Item.Top
            scale: pop.visible ? 1 : 0.9
            opacity: pop.visible ? 1 : 0
            Behavior on scale { SpringDefault {} }
            Behavior on opacity { NumberAnimation { duration: Theme.effDefault } }

            readonly property var f: root.full

            ColumnLayout {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 14

                // місто + кнопки
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Symbol { name: "location_on"; fill: 1; size: 18; color: Theme.surfaceVariantFg }
                    Text {
                        Layout.fillWidth: true
                        text: card.f ? card.f.place : "Завантаження…"
                        color: Theme.surfaceVariantFg
                        font: Qt.font({ family: Theme.font, pixelSize: Theme.labelLg, weight: Font.Medium })
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: card.f && card.f.updated !== ""
                        text: card.f ? "о " + card.f.updated : ""
                        color: Theme.outline
                        font: Qt.font({ family: Theme.font, pixelSize: Theme.labelMd })
                    }
                    Chip { icon: "refresh"; iconSize: 16; hPad: 6; implicitHeight: 30; tooltip: "Оновити"
                           onClicked: fullP.running = true }
                    Chip { icon: "open_in_new"; iconSize: 16; hPad: 6; implicitHeight: 30; tooltip: "Докладно в браузері"
                           onClicked: { pop.visible = false; Quickshell.execDetached([root.script, "open"]) } }
                }

                // головне: велика іконка + велика температура
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    Rectangle {
                        implicitWidth: 84; implicitHeight: 84
                        radius: Theme.rXl
                        color: Theme.tertiaryContainer
                        Symbol {
                            anchors.centerIn: parent
                            name: card.f ? card.f.sym : "cloud"
                            fill: 1; size: 52; weight: 500
                            color: Theme.tertiaryContainerFg
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: card.f ? root.tempStr(card.f.temp) : "…"
                            color: Theme.surfaceFg
                            font: Qt.font({ family: Theme.font, pixelSize: 58, variableAxes: { "wght": 800, "wdth": 112 } })
                            renderType: Text.NativeRendering
                        }
                        Text {
                            Layout.fillWidth: true
                            text: card.f ? card.f.desc : ""
                            color: Theme.surfaceFg
                            font: Qt.font({ family: Theme.font, pixelSize: Theme.titleMd, weight: Font.DemiBold })
                            elide: Text.ElideRight
                        }
                        Text {
                            text: card.f ? "Відчувається як " + root.tempStr(card.f.feels) : ""
                            color: Theme.surfaceVariantFg
                            font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd })
                        }
                    }
                }

                // показники
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: card.f ? [["air", card.f.wind + " км/год", "Вітер"],
                                         ["humidity_percentage", card.f.humidity + "%", "Вологість"],
                                         ["wb_twilight", card.f.sunrise, "Схід сонця"],
                                         ["bedtime", card.f.sunset, "Захід сонця"]] : []
                        delegate: Rectangle {
                            required property var modelData
                            implicitHeight: 32
                            implicitWidth: statRow.implicitWidth + 22
                            radius: Theme.rLg
                            color: Theme.surfaceContainerHigh
                            RowLayout {
                                id: statRow
                                anchors.centerIn: parent
                                spacing: 5
                                Symbol { name: modelData[0]; fill: 1; size: 17; color: Theme.primary }
                                Text {
                                    text: modelData[1]
                                    color: Theme.surfaceFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.labelLg, weight: Font.DemiBold })
                                }
                            }
                            HoverHandler { id: sh }
                            Tooltip { target: parent; text: modelData[2]; show: sh.hovered }
                        }
                    }
                }

                // погодинно
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 112
                    radius: Theme.rLg + 4
                    color: Theme.surfaceContainerHigh
                    visible: card.f && card.f.hourly.length > 0
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 0
                        Repeater {
                            model: card.f ? card.f.hourly : []
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.rLg
                                color: index === 0 ? Theme.primaryContainer : "transparent"
                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData.time
                                        color: index === 0 ? Theme.primaryContainerFg : Theme.surfaceVariantFg
                                        font: Qt.font({ family: Theme.font, pixelSize: 11, weight: index === 0 ? Font.Bold : Font.Medium })
                                    }
                                    Symbol {
                                        Layout.alignment: Qt.AlignHCenter
                                        name: modelData.sym; fill: 1; size: 24
                                        color: index === 0 ? Theme.primaryContainerFg : Theme.surfaceFg
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: root.tempStr(modelData.temp)
                                        color: index === 0 ? Theme.primaryContainerFg : Theme.surfaceFg
                                        font: Qt.font({ family: Theme.font, pixelSize: 15, variableAxes: { "wght": 750 } })
                                        renderType: Text.NativeRendering
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData.rain >= 30 ? modelData.rain + "%" : " "
                                        color: index === 0 ? Theme.primaryContainerFg : Theme.primary
                                        font: Qt.font({ family: Theme.font, pixelSize: 10, weight: Font.Bold })
                                    }
                                }
                            }
                        }
                    }
                }

                // 3 дні: діапазон температур смугою на спільній шкалі
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    readonly property var ds: card.f ? card.f.days : []
                    readonly property int lo: ds.length ? Math.min(...ds.map(d => d.min)) : 0
                    readonly property int hi: ds.length ? Math.max(...ds.map(d => d.max)) : 1
                    Repeater {
                        id: daysRep
                        model: parent.ds
                        delegate: Rectangle {
                            id: dayRow
                            required property var modelData
                            required property int index
                            readonly property var scaleCol: parent
                            Layout.fillWidth: true
                            implicitHeight: 46
                            radius: Theme.rLg
                            color: dh.hovered ? Theme.surfaceContainerHigh : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.effFast } }
                            HoverHandler { id: dh }
                            Tooltip { target: dayRow; text: modelData.desc + (modelData.rain >= 30 ? " · опади " + modelData.rain + "%" : ""); show: dh.hovered }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 10
                                Text {
                                    Layout.preferredWidth: 86
                                    text: modelData.name
                                    color: Theme.surfaceFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd, weight: index === 0 ? Font.Bold : Font.Medium })
                                }
                                Symbol { name: modelData.sym; fill: 1; size: 22; color: Theme.surfaceFg }
                                Text {
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                    text: root.tempStr(modelData.min)
                                    color: Theme.surfaceVariantFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd, weight: Font.Medium })
                                }
                                Item {   // шкала
                                    Layout.fillWidth: true
                                    implicitHeight: 8
                                    readonly property real span: Math.max(1, dayRow.scaleCol.hi - dayRow.scaleCol.lo)
                                    Rectangle { anchors.fill: parent; radius: 4; color: Theme.surfaceContainerHighest }
                                    Rectangle {
                                        x: parent.width * (dayRow.modelData.min - dayRow.scaleCol.lo) / parent.span
                                        width: Math.max(8, parent.width * (dayRow.modelData.max - dayRow.modelData.min) / parent.span)
                                        height: parent.height; radius: 4
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: Theme.secondaryContainer }
                                            GradientStop { position: 1; color: Theme.primary }
                                        }
                                    }
                                }
                                Text {
                                    Layout.preferredWidth: 34
                                    text: root.tempStr(modelData.max)
                                    color: Theme.surfaceFg
                                    font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd, variableAxes: { "wght": 750 } })
                                    renderType: Text.NativeRendering
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
