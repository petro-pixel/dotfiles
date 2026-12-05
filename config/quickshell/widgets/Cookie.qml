// Фігура «печиво» з бібліотеки форм M3 Expressive: коло з хвилястим краєм (lobes «пелюсток»).
import QtQuick
import QtQuick.Shapes
import qs.services

Shape {
    id: root
    property int lobes: 9
    property real depth: 0.07          // глибина хвиль відносно радіуса
    property color color: Theme.primaryContainer
    preferredRendererType: Shape.CurveRenderer
    antialiasing: true

    ShapePath {
        fillColor: root.color
        strokeColor: "transparent"
        PathPolyline {
            path: {
                const pts = [], n = 180, cx = root.width / 2, cy = root.height / 2
                const R = Math.min(cx, cy) / (1 + root.depth)
                for (let i = 0; i <= n; i++) {
                    const a = i / n * Math.PI * 2
                    const r = R * (1 + root.depth * Math.cos(root.lobes * a))
                    pts.push(Qt.point(cx + r * Math.cos(a), cy + r * Math.sin(a)))
                }
                return pts
            }
        }
    }
}
