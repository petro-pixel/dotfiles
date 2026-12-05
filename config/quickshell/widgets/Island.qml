// Острівець панелі: пігулка alpha(surface_container) з тонкою рамкою (DESIGN.md).
import QtQuick
import QtQuick.Layouts
import qs.services

Rectangle {
    id: root
    default property alias content: row.data
    property int padding: 14
    property alias spacing: row.spacing

    implicitHeight: Config.barHeight
    implicitWidth: row.implicitWidth + padding * 2
    radius: height / 2
    color: Theme.alpha(Theme.surfaceContainer, Config.islandOpacity)
    border.width: 1
    border.color: Theme.alpha(Theme.outlineVariant, 0.6)

    Behavior on implicitWidth { SpringDefault {} }     // M3 Expressive: розмір змінюється на пружині
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 2
    }
}
