// Хвиляста смуга M3 Expressive: заповнена частина — синусоїда, решта — рівна доріжка з крапкою на кінці.
// moving: хвиля «біжить» (лише коли треба — анімація коштує кадрів), інакше статична.
import QtQuick
import qs.services

Canvas {
    id: root
    property real value: 0              // 0..1
    property color color: Theme.primary
    property color trackColor: Theme.surfaceContainerHighest
    property real thickness: 4
    property real amplitude: 3
    property real wavelength: 26
    property real gap: 6
    property bool moving: false
    property bool wavy: true            // false — рівна (напр. на 0 % або в ігровому режимі)
    property real phase: 0

    implicitHeight: thickness + amplitude * 2 + 4
    renderStrategy: Canvas.Cooperative
    onValueChanged: requestPaint()
    onColorChanged: requestPaint()
    onTrackColorChanged: requestPaint()
    onPhaseChanged: requestPaint()
    onWidthChanged: requestPaint()
    onWavyChanged: requestPaint()

    FrameAnimation {
        running: root.moving && root.visible
        onTriggered: root.phase = (root.phase + frameTime * 6) % (Math.PI * 2)
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const w = width, h = height, mid = h / 2, t = thickness
        const end = Math.max(t / 2, Math.min(w - t / 2, w * Math.max(0, Math.min(1, value))))
        ctx.lineCap = "round"
        ctx.lineWidth = t
        // доріжка після заповненої частини
        if (end + gap < w - t / 2) {
            ctx.strokeStyle = trackColor
            ctx.beginPath(); ctx.moveTo(end + gap, mid); ctx.lineTo(w - t / 2, mid); ctx.stroke()
        }
        // крапка-упор у кінці доріжки
        ctx.fillStyle = color
        ctx.beginPath(); ctx.arc(w - t / 2, mid, t / 2, 0, Math.PI * 2); ctx.fill()
        // заповнена частина: хвиля (амплітуда згасає біля країв — без різких обривів)
        ctx.strokeStyle = color
        ctx.beginPath()
        const amp = wavy && value > 0.02 ? amplitude : 0
        for (let x = t / 2; x <= end; x += 1.5) {
            const fade = Math.min(1, (x - t / 2) / 10, (end - x) / 10)
            const y = mid + amp * Math.max(0, fade) * Math.sin((x / wavelength) * Math.PI * 2 - phase)
            if (x === t / 2) ctx.moveTo(x, y); else ctx.lineTo(x, y)
        }
        ctx.lineTo(end, mid)
        ctx.stroke()
    }
}
