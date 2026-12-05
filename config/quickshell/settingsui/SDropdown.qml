// Випадний список: кнопка з поточним значенням → меню-картка з пружинною появою.
// model: [[підпис, значення], …]
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.widgets

Item {
    id: root
    property var model: []
    property var value
    property string placeholder: ""          // коли значення не вибране (напр. «Додати розкладку»)
    signal activated(var value)
    readonly property string label: { const m = model.find(x => x[1] === value); return m ? m[0] : (value === undefined || value === null ? placeholder : String(value)) }
    implicitWidth: btn.implicitWidth
    implicitHeight: 40

    Rectangle {
        id: btn
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: btnRow.implicitWidth + 30
        height: 40
        radius: bma.pressed ? Theme.rMd : height / 2
        Behavior on radius { SpringFast {} }
        color: menu.visible ? Theme.secondaryContainer : bma.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
        Behavior on color { ColorAnimation { duration: Theme.effFast } }
        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: 6
            Text {
                text: root.label
                color: menu.visible ? Theme.secondaryContainerFg : Theme.surfaceFg
                font: Qt.font({ family: Theme.font, pixelSize: 14, weight: Font.DemiBold })
            }
            Symbol {
                name: "expand_more"; size: 20
                color: menu.visible ? Theme.secondaryContainerFg : Theme.surfaceVariantFg
                rotation: menu.visible ? 180 : 0
                Behavior on rotation { SpringDefault {} }
            }
        }
        MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.open() }
    }

    Popup {
        id: menu
        y: btn.y + btn.height + 6
        x: Math.min(0, root.width - width)
        width: Math.max(btn.width, 220)
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.effFast } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.effFast } }
        background: Rectangle {
            radius: 20
            color: Theme.surfaceContainerHigh
            border.width: 1; border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            transformOrigin: Item.Top
            scale: menu.visible ? 1 : 0.9
            Behavior on scale { SpringDefault {} }
        }
        contentItem: Column {
            spacing: 2
            Repeater {
                model: root.model
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: modelData[1] === root.value
                    width: menu.width - 12
                    height: 44
                    radius: ima.pressed ? Theme.rSm : Theme.rMd + 2
                    Behavior on radius { SpringFast {} }
                    color: sel ? Theme.secondaryContainer : ima.containsMouse ? Theme.alpha(Theme.surfaceFg, 0.08) : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12
                        Text {
                            Layout.fillWidth: true
                            text: modelData[0]
                            color: sel ? Theme.secondaryContainerFg : Theme.surfaceFg
                            font: Qt.font({ family: Theme.font, pixelSize: 14, weight: sel ? Font.Bold : Font.Medium })
                        }
                        Symbol { visible: sel; name: "check"; size: 18; color: Theme.secondaryContainerFg }
                    }
                    MouseArea {
                        id: ima; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { menu.close(); if (modelData[1] !== root.value) { root.value = modelData[1]; root.activated(modelData[1]) } }
                    }
                }
            }
        }
    }
}
