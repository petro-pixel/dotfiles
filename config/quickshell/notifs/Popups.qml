// Спливаючі сповіщення вгорі праворуч; наведення зупиняє таймер.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services

PanelWindow {
    id: win
    anchors { top: true; right: Notifs.position === "right"; left: Notifs.position === "left" }
    margins { top: Config.bottom ? 8 : Config.barHeight + 16; right: 10; left: 10 }
    implicitWidth: 390
    implicitHeight: Math.max(1, list.contentHeight)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: Notifs.popups.length > 0 && !Notifs.centerOpen
    WlrLayershell.namespace: "quickshell-notifications"
    WlrLayershell.layer: WlrLayer.Overlay

    ListView {
        id: list
        anchors.fill: parent
        spacing: 8
        interactive: false
        model: ScriptModel { values: Notifs.popups }

        add: Transition {
            NumberAnimation { property: "x"; from: 400; duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
        }
        remove: Transition {
            NumberAnimation { property: "x"; to: 400; duration: 220; easing.type: Easing.InCubic }
            NumberAnimation { property: "opacity"; to: 0; duration: 200 }
        }
        displaced: Transition { NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic } }

        delegate: NotifCard {
            id: d
            required property var modelData
            notif: modelData
            popup: true
            width: list.width
            onClosed: Notifs.removePopup(modelData)

            HoverHandler { id: hh }
            Timer {
                interval: Notifs.timeoutFor(d.modelData) || 1
                running: interval > 1 && !hh.hovered
                onTriggered: Notifs.removePopup(d.modelData)
            }
        }
    }
}
