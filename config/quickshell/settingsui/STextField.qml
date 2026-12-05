// Поле введення M3 Expressive: таблетка, рамка primary у фокусі, режим пароля з кнопкою «показати».
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

Rectangle {
    id: root
    property alias text: input.text
    property string placeholder: ""
    property bool password: false
    property bool peek: false
    signal accepted(string text)
    function focusField() { input.forceActiveFocus() }
    implicitWidth: 300
    implicitHeight: 48
    radius: height / 2
    color: Theme.surfaceContainerHighest
    border.width: input.activeFocus ? 2 : 1
    border.color: input.activeFocus ? Theme.primary : Theme.outlineVariant
    Behavior on border.color { ColorAnimation { duration: Theme.effFast } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18; anchors.rightMargin: 6
        spacing: 6
        Item {
            Layout.fillWidth: true
            implicitHeight: input.implicitHeight
            TextInput {
                id: input
                anchors.left: parent.left; anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.surfaceFg
                selectionColor: Theme.alpha(Theme.primary, 0.4)
                font: Qt.font({ family: Theme.font, pixelSize: 15 })
                echoMode: root.password && !root.peek ? TextInput.Password : TextInput.Normal
                passwordCharacter: "•"
                clip: true
                onAccepted: root.accepted(text)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === ""
                text: root.placeholder
                color: Theme.surfaceVariantFg
                font: Qt.font({ family: Theme.font, pixelSize: 15 })
            }
        }
        SIconButton {
            visible: root.password
            icon: root.peek ? "visibility_off" : "visibility"
            tooltip: root.peek ? "Сховати" : "Показати"
            onClicked: root.peek = !root.peek
        }
    }
}
