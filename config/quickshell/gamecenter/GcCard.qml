// Картка розділу ігрового центру: іконка, заголовок, необов'язкова кнопка праворуч.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

Rectangle {
    id: card
    default property alias content: body.data
    property string icon: ""
    property string title: ""
    property string action: ""
    signal activated()
    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 28
    radius: 16
    color: Theme.surfaceContainerHigh

    ColumnLayout {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Symbol { name: card.icon; fill: 1; color: Theme.primary; size: 20 }
            Text { Layout.fillWidth: true; text: card.title; color: Theme.surfaceFg; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold }
            Chip { visible: card.action !== ""; text: card.action; fontSize: 12; bg: Theme.surfaceContainerHighest; onClicked: card.activated() }
        }
    }
}
