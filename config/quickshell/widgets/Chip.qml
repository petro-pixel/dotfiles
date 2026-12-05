// Кнопка-чіп: іконка + текст, клік/правий клік/прокрутка, підказка.
// M3 Expressive: натискання «сплющує» форму (таблетка → заокруглений квадрат) і трохи розширює кнопку
// на пружині; шар стану (hover/pressed) поверх тла; активні іконки залиті (symbolFill).
import QtQuick
import QtQuick.Layouts
import qs.services

Rectangle {
    id: root
    property string icon: ""            // гліф Nerd Font (старий спосіб)
    property string symbol: ""          // назва Material Symbols — має перевагу над icon
    property real symbolFill: 0
    property string text: ""
    property string tooltip: ""
    property color fg: Theme.surfaceFg
    property color bg: "transparent"
    property color hoverBg: Theme.alpha(Theme.surfaceContainerHighest, 0.95)
    property int iconSize: 15
    property int fontSize: 14
    property int fontWeight: Font.Medium
    property real wght: 0               // > 0 — вага змінного шрифту напряму (плавна анімація ваги)
    property real wdth: 100             // ширина змінного шрифту (Roboto Flex: 25–151)
    property int hPad: 8
    property bool hoverable: true
    property bool morph: true           // морфінг форми при натисканні
    // icon довший за 2 символи — це назва Material Symbols, а не гліф Nerd Font
    readonly property string symName: symbol !== "" ? symbol : icon.length > 2 ? icon : ""
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal scrolled(int delta)     // +1 вгору, -1 вниз

    Layout.alignment: Qt.AlignVCenter
    implicitHeight: Math.max(24, Config.barHeight - 6)
    implicitWidth: row.implicitWidth + hPad * 2 + (morph && pressed ? 6 : 0)
    radius: morph && pressed ? Math.min(height / 2, Theme.rSm + 2) : height / 2
    color: hoverable && hovered && !pressed ? hoverBg : bg
    Behavior on color { ColorAnimation { duration: Theme.effDefault } }
    Behavior on implicitWidth { SpringDefault {} }
    Behavior on radius { SpringFast {} }

    // шар стану: натискання — 12 % кольору тексту поверх будь-якого тла
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: root.fg
        opacity: root.hoverable && root.pressed ? 0.12 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.effFast } }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 5
        Symbol {
            visible: root.symName !== ""
            name: root.symName
            fill: root.symbolFill
            size: root.iconSize + 3
            color: root.fg
        }
        Text {
            visible: root.symName === "" && root.icon !== ""
            text: root.icon
            color: root.fg
            font.family: Theme.iconFont
            font.pixelSize: root.iconSize
            Behavior on color { ColorAnimation { duration: Theme.effDefault } }
        }
        Text {
            visible: root.text !== ""
            text: root.text
            color: root.fg
            // новий Qt.font() на кожну зміну — інакше Qt не застосовує нові осі змінного шрифту
            // (wdth діє лише разом із wght)
            font: root.wght > 0
                ? Qt.font({ family: Theme.font, pixelSize: root.fontSize, variableAxes: { "wght": root.wght, "wdth": root.wdth } })
                : Qt.font({ family: Theme.font, pixelSize: root.fontSize, weight: root.fontWeight })
            renderType: root.wght > 0 ? Text.NativeRendering : Text.QtRendering   // осі видно лише в нативному
            elide: Text.ElideRight
            Layout.maximumWidth: 320
            Behavior on color { ColorAnimation { duration: Theme.effDefault } }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: e => {
            if (e.button === Qt.RightButton) root.rightClicked()
            else if (e.button === Qt.MiddleButton) root.middleClicked()
            else root.clicked()
        }
        onWheel: w => root.scrolled(w.angleDelta.y > 0 ? 1 : -1)
    }

    Tooltip { target: root; text: root.tooltip; show: root.hovered }
}
