// Сторінка налаштувань: великий виразний заголовок + вміст по центру (до 720 px), прокрутка.
import QtQuick
import QtQuick.Layouts
import qs.services

Flickable {
    id: root
    property string title: ""
    property string subtitle: ""
    default property alias content: col.data

    // Пошук: знайти видимий рядок (або групу) за назвою/підписом, прокрутити до нього й підсвітити
    function reveal(text) {
        const hit = find(col, text)
        if (!hit) return false
        const y = hit.mapToItem(col, 0, 0).y
        root.contentY = Math.max(0, Math.min(root.contentHeight - root.height, y + col.y - root.height / 3))
        const row = hit.segFirst !== undefined ? hit : find(hit, null)       // група → її перший рядок
        if (row && row.highlighted !== undefined) { row.highlighted = true; unmark.target = row; unmark.restart() }
        return true
    }
    function find(item, text) {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i]
            if (!c.visible) continue
            const isRow = c.highlighted !== undefined && c.segFirst !== undefined
            if ((text === null && isRow) || (text !== null && (c.title === text || c.subtitle === text || c.description === text))) return c
            const deep = find(c, text)
            if (deep) return deep
        }
        return null
    }
    Timer { id: unmark; property var target: null; interval: 2600; onTriggered: if (target) target.highlighted = false }
    contentHeight: col.implicitHeight + 64
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick

    // коліщатко: нормальний крок (типовий у Flickable надто повільний), тачпад — плавно як є
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse
        onWheel: e => root.contentY = Math.max(0, Math.min(root.contentHeight - root.height, root.contentY - e.angleDelta.y * 1.4))
    }

    ColumnLayout {
        id: col
        width: Math.min(root.width - 56, 720)
        x: (root.width - width) / 2
        y: 28
        spacing: 22
        ColumnLayout {
            spacing: 2
            Layout.bottomMargin: 2
            Text {
                text: root.title
                color: Theme.surfaceFg
                font: Qt.font({ family: Theme.font, pixelSize: 34, variableAxes: { "wght": 800, "wdth": 108 } })
                renderType: Text.NativeRendering
            }
            Text {
                visible: root.subtitle !== ""
                text: root.subtitle
                color: Theme.surfaceVariantFg
                font: Qt.font({ family: Theme.font, pixelSize: Theme.bodyMd })
            }
        }
    }

    // тонкий індикатор прокрутки
    Rectangle {
        visible: root.contentHeight > root.height
        x: root.width - 7; width: 4; radius: 2
        y: root.visibleArea.yPosition * root.height + 4
        height: Math.max(30, root.visibleArea.heightRatio * root.height - 8)
        color: Theme.alpha(Theme.surfaceVariantFg, root.moving ? 0.6 : 0.25)
        Behavior on color { ColorAnimation { duration: Theme.effDefault } }
    }
}
