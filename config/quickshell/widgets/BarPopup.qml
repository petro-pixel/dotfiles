// Попап під елементом панелі (календар, погода, пошта): відкривається toggle(), закривається кліком поза ним.
// Це шар-панель (layer-shell), а не xdg-popup: HyprlandFocusGrab визнає лише такі вікна своїми,
// тож кліки всередині попапа працюють, а клік назовні його закриває (як у центрі сповіщень).
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services

PanelWindow {
    id: pop
    required property Item owner
    property real closedAt: 0
    property real ox: 10
    default property alias content: holder.data

    visible: false
    screen: owner.QsWindow.window ? owner.QsWindow.window.screen : null
    anchors { top: !Config.bottom; bottom: Config.bottom; left: true }
    margins { top: Config.bottom ? 0 : Config.panelTop; bottom: Config.bottom ? Config.panelBottom : 0; left: pop.ox }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "quickshell-popup"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // по центру під кнопкою, але не за краями екрана
    function place() {
        const w = owner.QsWindow.window
        const p = owner.mapToItem(null, 0, 0)
        const sx = (w ? w.margins.left : 0) + p.x + owner.width / 2 - implicitWidth / 2
        ox = Math.max(10, Math.min(sx, (screen ? screen.width : 1920) - implicitWidth - 10))
    }
    // клік по кнопці, що щойно закрила попап кліком «назовні», не повинен одразу відкривати його знову
    function toggle() { if (Date.now() - closedAt > 300) { if (!visible) place(); visible = !visible } }
    function close() { closedAt = Date.now(); visible = false }
    onImplicitWidthChanged: if (visible) place()

    HyprlandFocusGrab {
        active: pop.visible
        windows: [pop, pop.owner.QsWindow.window]
        onCleared: pop.close()
    }

    Item {
        id: holder
        anchors.fill: parent
    }
}
