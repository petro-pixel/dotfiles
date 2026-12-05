// Програми типово: чим відкривати посилання й файли (xdg-mime через Gio) і термінал для Win+Enter.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.widgets
import qs.settingsui

SPage {
    id: page
    title: "Програми типово"
    property var st: null
    Component.onCompleted: SettingsBackend.get("defaultapps", r => page.st = r)
    readonly property var typeIcons: ({ "Браузер": "language", "Пошта": "mail", "Файли": "folder", "Фото": "image",
                                        "Відео": "movie", "Музика": "music_note", "Текст": "description", "PDF": "picture_as_pdf" })

    SGroup {
        title: "Чим відкривати"
        description: "Програма, яка відкриває посилання й файли цього типу"
        Repeater {
            model: page.st ? page.st.types : []
            delegate: SRow {
                required property var modelData
                readonly property var curApp: modelData.apps.find(a => a[1] === modelData.current)
                image: curApp ? curApp[2] : ""
                icon: image === "" ? (page.typeIcons[modelData.title] ?? "apps") : ""
                title: modelData.title
                SDropdown {
                    model: modelData.apps.map(a => [a[0], a[1]])
                    value: modelData.current
                    onActivated: v => SettingsBackend.set("defaultapps", "type." + modelData.title, v, r => page.st = r)
                }
            }
        }
    }
    SGroup {
        title: "Термінал"
        description: "Відкривається на Win+Enter"
        SRow {
            icon: "terminal"
            title: "Термінал"
            SDropdown { model: page.st?.terminals ?? []; value: page.st?.terminal
                        onActivated: v => SettingsBackend.set("defaultapps", "terminal", v, r => page.st = r) }
        }
    }
}
