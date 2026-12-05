// Рядок налаштування: іконка (необов'язково), назва, підпис, праворуч — елемент керування.
// clickable — весь рядок натискається (шар стану, морфінг кутів).
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: row
    property string title: ""
    property string subtitle: ""
    property string icon: ""               // Material Symbol у тональному колі
    property string image: ""              // або іконка програми (назва з теми чи шлях)
    property bool clickable: false
    property bool highlighted: false       // підсвітка з пошуку
    property bool segFirst: true
    property bool segLast: true
    default property alias trailing: trail.data
    signal clicked()

    readonly property int rBig: 22
    readonly property int rSmall: ma.pressed && clickable ? 12 : 5
    Layout.fillWidth: true
    implicitHeight: Math.max(icon !== "" || image !== "" ? 68 : 60, texts.implicitHeight + 26)
    topLeftRadius: segFirst ? rBig : rSmall
    topRightRadius: segFirst ? rBig : rSmall
    bottomLeftRadius: segLast ? rBig : rSmall
    bottomRightRadius: segLast ? rBig : rSmall
    Behavior on topLeftRadius { SpringFast {} }
    Behavior on bottomLeftRadius { SpringFast {} }
    Behavior on topRightRadius { SpringFast {} }
    Behavior on bottomRightRadius { SpringFast {} }
    color: highlighted ? Theme.alpha(Theme.primary, 0.18) : Theme.surfaceContainer
    Behavior on color { ColorAnimation { duration: Theme.effSlow } }

    Rectangle {   // шар стану
        anchors.fill: parent
        topLeftRadius: row.topLeftRadius; topRightRadius: row.topRightRadius
        bottomLeftRadius: row.bottomLeftRadius; bottomRightRadius: row.bottomRightRadius
        color: Theme.surfaceFg
        opacity: !row.clickable ? 0 : ma.pressed ? 0.10 : ma.containsMouse ? 0.06 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16; anchors.rightMargin: 14
        spacing: 14
        Rectangle {
            visible: row.icon !== ""
            implicitWidth: 40; implicitHeight: 40; radius: 20
            color: Theme.secondaryContainer
            Symbol { anchors.centerIn: parent; name: row.icon; fill: 1; size: 21; color: Theme.secondaryContainerFg }
        }
        IconImage {
            visible: row.image !== ""
            implicitSize: 36
            source: row.image === "" ? "" : row.image.startsWith("/") ? "file://" + row.image : Quickshell.iconPath(row.image, "application-x-executable")
            asynchronous: true
        }
        ColumnLayout {
            id: texts
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: row.title
                color: Theme.surfaceFg
                wrapMode: Text.WordWrap
                font: Qt.font({ family: Theme.font, pixelSize: 15, weight: Font.Medium })
            }
            Text {
                visible: row.subtitle !== ""
                Layout.fillWidth: true
                text: row.subtitle
                color: Theme.surfaceVariantFg
                wrapMode: Text.WordWrap
                font: Qt.font({ family: Theme.font, pixelSize: 13 })
            }
        }
        Row {
            id: trail
            spacing: 8
            Layout.alignment: Qt.AlignVCenter
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        z: -1                     // елементи керування праворуч отримують кліки першими
        enabled: row.clickable
        hoverEnabled: row.clickable
        cursorShape: row.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }
}
