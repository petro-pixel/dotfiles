// Плашка попередження (tertiary) або проблеми (bad → error) з необов'язковою кнопкою.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

Rectangle {
    id: w
    property string text: ""
    property string action: ""
    property bool bad: false
    signal activated()
    Layout.fillWidth: true
    implicitHeight: row.implicitHeight + 16
    radius: 12
    color: bad ? Theme.errorContainer : Theme.tertiaryContainer
    RowLayout {
        id: row
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
        spacing: 8
        Text { Layout.fillWidth: true; text: w.text; wrapMode: Text.Wrap; color: w.bad ? Theme.errorContainerFg : Theme.tertiaryContainerFg; font.family: Theme.font; font.pixelSize: 12 }
        Chip {
            visible: w.action !== ""
            text: w.action; fontSize: 12
            bg: Theme.alpha(w.bad ? Theme.errorContainerFg : Theme.tertiaryContainerFg, 0.15)
            fg: w.bad ? Theme.errorContainerFg : Theme.tertiaryContainerFg
            onClicked: w.activated()
        }
    }
}
