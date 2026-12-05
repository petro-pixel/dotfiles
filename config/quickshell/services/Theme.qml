pragma Singleton
// Material You кольори з ~/.config/hypr/colors.json (генерує matyou.py).
// Файл стежиться: нові шпалери → плавна зміна кольорів без перезапуску.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // text() у прив'язці оновлюється сам після кожного перечитування файлу
    property var c: { try { return JSON.parse(colorsFile.text() || "{}") } catch (e) { return {} } }
    function col(name, fallback) { return c[name] ? "#" + c[name] : fallback }
    function alpha(color, a) { return Qt.rgba(color.r, color.g, color.b, a) }

    readonly property int anim: 200          // DESIGN.md: переходи 150–200 мс

    // ── M3 Expressive: рух ──
    // просторові рухи (розмір, позиція, форма) — пружини widgets/Spring{Fast,Default,Slow}.qml
    // (у Singleton Behavior/анімації не можна — Qt 6.11 падає), ефекти (колір, прозорість) — без відскоку:
    readonly property int effFast: 150
    readonly property int effDefault: 200
    readonly property int effSlow: 300
    readonly property int recolor: 700       // перефарбування при зміні теми (Behavior — у віджетах: у Singleton Behavior валить Qt 6.11)

    property color primary:                 col("primary", "#FFAB9F")
    property color primaryFg:               col("on_primary", "#590906")
    property color primaryContainer:        col("primary_container", "#7E231C")
    property color primaryContainerFg:      col("on_primary_container", "#FFE0DB")
    property color secondaryContainer:      col("secondary_container", "#4E2E29")
    property color secondaryContainerFg:    col("on_secondary_container", "#F7DEDA")
    property color tertiary:                col("tertiary", "#E2C06B")
    property color tertiaryContainer:       col("tertiary_container", "#533F00")
    property color tertiaryContainerFg:     col("on_tertiary_container", "#F3E7CA")
    property color surface:                 col("surface", "#130B0A")
    property color surfaceContainerLow:     col("surface_container_low", "#1A1110")
    property color surfaceContainer:        col("surface_container", "#211615")
    property color surfaceContainerHigh:    col("surface_container_high", "#2D201E")
    property color surfaceContainerHighest: col("surface_container_highest", "#382A28")
    property color surfaceFg:               col("on_surface", "#ECE2E0")
    property color surfaceVariantFg:        col("on_surface_variant", "#CDB8B5")
    property color outline:                 col("outline", "#95817E")
    property color outlineVariant:          col("outline_variant", "#4F3E3B")
    property color error:                   col("error", "#F2B8B5")
    property color errorFg:                 col("on_error", "#601410")
    property color errorContainer:          col("error_container", "#8C1D18")
    property color errorContainerFg:        col("on_error_container", "#F9DEDC")


    // ── M3 Expressive: форми (шкала радіусів) ──
    readonly property int rXs: 4
    readonly property int rSm: 8
    readonly property int rMd: 12
    readonly property int rLg: 16
    readonly property int rXl: 28
    readonly property int rXxl: 48

    // ── M3 Expressive: типографіка (змінний Roboto Flex: вага й ширина плавно змінюються) ──
    readonly property int displaySm: 36
    readonly property int headlineSm: 24
    readonly property int titleLg: 22
    readonly property int titleMd: 16
    readonly property int bodyMd: 14
    readonly property int labelLg: 14
    readonly property int labelMd: 12
    readonly property int wRegular: 400
    readonly property int wMedium: 500
    readonly property int wEmphasized: 700     // «emphasized» стилі Expressive
    readonly property int wHeavy: 850

    // типографіка (DESIGN.md)
    readonly property string font: "Roboto Flex"
    readonly property string symbols: "Material Symbols Rounded"
    readonly property string iconFont: "JetBrainsMono Nerd Font Propo"

    FileView {
        id: colorsFile
        path: Quickshell.env("HOME") + "/.config/hypr/colors.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
    }
}
