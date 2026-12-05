// Іконка Material Symbols Rounded (лігатура за назвою: "wifi", "bluetooth"…).
// fill 0→1 — контурна → залита (M3: активні стани залиті), плавно.
import QtQuick
import qs.services

Text {
    id: root
    property string name: ""
    property real fill: 0
    property int size: 18
    property real weight: 500
    property real grade: 0
    text: name
    textFormat: Text.PlainText
    // distance-field рендеринг Qt на малих розмірах ігнорує осі змінного шрифту (FILL, wdth) → нативний
    renderType: Text.NativeRendering
    // Qt кешує шрифт: зміна лише font.variableAxes не перемальовує текст → щоразу новий Qt.font()
    font: Qt.font({ family: Theme.symbols, pixelSize: size,
                    variableAxes: { "FILL": fill, "wght": weight, "GRAD": grade, "opsz": Math.max(20, Math.min(48, size)) } })
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    Behavior on fill { NumberAnimation { duration: Theme.effDefault; easing.type: Easing.OutCubic } }
    Behavior on weight { NumberAnimation { duration: Theme.effDefault; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Theme.effDefault } }
}
