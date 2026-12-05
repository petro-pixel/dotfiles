// Кнопка M3 Expressive: filled (primary) | tonal (secondaryContainer) | text; натискання — квадратніша.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets

Rectangle {
    id: root
    property string text: ""
    property string icon: ""
    property string kind: "tonal"
    signal clicked()
    readonly property color fg: kind === "filled" ? Theme.primaryFg : kind === "tonal" ? Theme.secondaryContainerFg : Theme.primary
    implicitWidth: r.implicitWidth + 32
    implicitHeight: 40
    radius: m.pressed ? Theme.rMd : height / 2
    Behavior on radius { SpringFast {} }
    color: kind === "filled" ? Theme.primary : kind === "tonal" ? Theme.secondaryContainer : "transparent"
    Rectangle { anchors.fill: parent; radius: parent.radius; color: root.fg; opacity: m.pressed ? 0.12 : m.containsMouse ? 0.08 : 0 }
    RowLayout {
        id: r
        anchors.centerIn: parent
        spacing: 8
        Symbol { visible: root.icon !== ""; name: root.icon; size: 18; color: root.fg }
        Text { text: root.text; color: root.fg; font: Qt.font({ family: Theme.font, pixelSize: 14, weight: Font.Bold }) }
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
