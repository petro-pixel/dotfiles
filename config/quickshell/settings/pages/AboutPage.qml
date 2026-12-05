// Про систему: картка комп'ютера (фігура «печиво»), характеристики, диск, GNOME-налаштування, скидання.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Про систему"
    property var st: null
    property bool confirmReset: false
    Component.onCompleted: SettingsBackend.get("about", r => page.st = r)

    Rectangle {   // героїчна картка
        Layout.fillWidth: true
        implicitHeight: 190
        radius: 28
        color: Theme.surfaceContainer
        RowLayout {
            anchors.fill: parent; anchors.margins: 24
            spacing: 24
            Item {
                implicitWidth: 132; implicitHeight: 132
                Cookie { anchors.fill: parent; color: Theme.primaryContainer; lobes: 12; depth: 0.06 }
                Symbol { anchors.centerIn: parent; name: "laptop_chromebook"; fill: 1; size: 64; color: Theme.primaryContainerFg }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    text: page.st?.host ?? ""
                    elide: Text.ElideRight
                    color: Theme.surfaceFg
                    font: Qt.font({ family: Theme.font, pixelSize: 30, variableAxes: { "wght": 800, "wdth": 100 } })
                    renderType: Text.NativeRendering
                }
                Text { text: page.st?.model ?? ""; color: Theme.surfaceVariantFg; font: Qt.font({ family: Theme.font, pixelSize: 15 }) }
            }
        }
    }

    SGroup {
        title: "Система"
        Repeater {
            model: page.st ? page.st.rows : []
            delegate: SRow { required property var modelData; icon: modelData[2]; title: modelData[0]; subtitle: modelData[1] }
        }
        SRow {
            icon: "hard_drive"
            title: "Диск (домашня тека)"
            subtitle: page.st ? page.st.disk[0] + " з " + page.st.disk[1] + " ГБ зайнято" : ""
            WavyBar {
                width: 200
                anchors.verticalCenter: parent.verticalCenter
                value: page.st ? page.st.disk[0] / page.st.disk[1] : 0
                wavy: false; thickness: 8
            }
        }
    }
    SGroup {
        title: "Інше"
        SRow { icon: "open_in_new"; title: "Більше налаштувань (GNOME)"; subtitle: "Принтери, облікові записи, доступність…"; clickable: true
               onClicked: SettingsBackend.call("about", "gnome") }
        SRow {
            icon: "restart_alt"
            title: page.confirmReset ? "Натисніть ще раз, щоб скинути" : "Скинути всі зміни цієї програми"
            subtitle: "Вигляд, введення, екрани й чутливість повернуться до значень із conf/*.lua"
            highlighted: page.confirmReset
            clickable: true
            onClicked: {
                if (!page.confirmReset) { page.confirmReset = true; confirmT.restart() }
                else { page.confirmReset = false; SettingsBackend.call("about", "resetAll") }
            }
            Timer { id: confirmT; interval: 4000; onTriggered: page.confirmReset = false }
        }
    }
}
