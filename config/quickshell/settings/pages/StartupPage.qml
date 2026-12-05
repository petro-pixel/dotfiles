// Автозапуск: програми, що стартують згорнутими в трей після входу (conf/tray-apps.lua).
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Автозапуск"
    subtitle: "Програми, що запускаються згорнутими в трей після входу в систему"
    property var st: null
    Component.onCompleted: SettingsBackend.get("startup", r => page.st = r)

    SGroup {
        title: "Програми в треї"
        Repeater {
            model: page.st ? page.st.apps : []
            delegate: SRow {
                required property var modelData
                image: modelData.cmd.split(" ").find(w => w.includes(".")) ?? ""   // flatpak-id → іконка програми
                icon: image === "" ? "rocket_launch" : ""
                title: modelData.name
                subtitle: modelData.cmd
                SSwitch { checked: modelData.on; onToggled: v => SettingsBackend.set("startup", "app." + modelData.index, v, r => page.st = r) }
            }
        }
        SRow { visible: page.st && page.st.apps.length === 0; title: "Список порожній" }
    }
    SGroup {
        SRow { icon: "edit"; title: "Редагувати список"; subtitle: "conf/tray-apps.lua"; clickable: true
               onClicked: SettingsBackend.call("startup", "edit") }
    }
}
