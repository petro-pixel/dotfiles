// Підказка під елементом панелі; створюється лише після 500 мс наведення.
import QtQuick
import Quickshell
import qs.services

Item {
    id: root
    required property Item target
    property string text: ""
    property bool show: false

    Timer { id: delay; interval: 500; onTriggered: loader.active = true }
    onShowChanged: {
        if (show && text !== "") delay.restart()
        else { delay.stop(); loader.active = false }
    }
    // текст став порожнім (напр. відкрили попап кліком) — сховати, а не лишати порожню бульбашку
    onTextChanged: if (text === "") { delay.stop(); loader.active = false }

    Loader {
        id: loader
        active: false
        sourceComponent: PopupWindow {
            anchor.item: root.target
            anchor.edges: Config.bottom ? Edges.Top : Edges.Bottom
            anchor.gravity: Config.bottom ? Edges.Top : Edges.Bottom
            anchor.margins.top: Config.bottom ? 0 : 8
            anchor.margins.bottom: Config.bottom ? 8 : 0
            implicitWidth: label.implicitWidth + 20
            implicitHeight: label.implicitHeight + 12
            color: "transparent"
            visible: true
            Rectangle {
                anchors.fill: parent
                radius: 12
                color: Theme.alpha(Theme.surfaceContainerHigh, 0.97)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.6)
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: root.text
                    color: Theme.surfaceFg
                    font.family: Theme.font
                    font.pixelSize: 13
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
