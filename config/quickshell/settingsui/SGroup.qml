// Група налаштувань — «сегментований» список M3 Expressive: кожен рядок окремою карткою з проміжком 2 px,
// великі заокруглення лише на краях групи (SRow отримує segFirst/segLast автоматично).
import QtQuick
import QtQuick.Layouts
import qs.services

ColumnLayout {
    id: root
    property string title: ""
    property string description: ""
    default property alias rows: list.data
    Layout.fillWidth: true
    spacing: 8

    function relayout() {
        const vis = []
        for (let i = 0; i < list.children.length; i++) {
            const c = list.children[i]
            if (c.visible && c.segFirst !== undefined) vis.push(c)
        }
        vis.forEach((c, i) => { c.segFirst = i === 0; c.segLast = i === vis.length - 1 })
    }
    Timer { id: relay; interval: 0; onTriggered: root.relayout() }

    ColumnLayout {
        visible: root.title !== "" || root.description !== ""
        spacing: 2
        Layout.leftMargin: 4
        Text {
            visible: root.title !== ""
            text: root.title
            color: Theme.primary
            font: Qt.font({ family: Theme.font, pixelSize: Theme.titleMd, weight: Font.ExtraBold })
        }
        Text {
            visible: root.description !== ""
            Layout.fillWidth: true
            text: root.description
            wrapMode: Text.WordWrap
            color: Theme.surfaceVariantFg
            font: Qt.font({ family: Theme.font, pixelSize: 13 })
        }
    }
    ColumnLayout {
        id: list
        Layout.fillWidth: true
        spacing: 2
        onChildrenChanged: relay.restart()
        Component.onCompleted: relay.restart()
    }
    // видимість рядків змінюється — перерахувати краї
    Connections {
        target: root
        function onVisibleChanged() { relay.restart() }
    }
    Repeater {
        model: list.children.length
        delegate: Item {
            required property int index
            visible: false
            Connections {
                target: list.children[index] ?? null
                ignoreUnknownSignals: true
                function onVisibleChanged() { relay.restart() }
            }
        }
    }
}
