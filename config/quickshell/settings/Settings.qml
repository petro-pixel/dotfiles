// Налаштування (QML, M3 Expressive). qs ipc call settings open [сторінка] | toggle | close
// Відкривається скриптом hypr/scripts/settings-open.sh (Win+I, шестерня, значки панелі). Стара GTK-програма
// (hypr/settings-app/hyprsettings.py) лишається запасною для режиму Waybar; порожній файл сторінки нижче — відкрити її.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.settingsui   // модуль компонентів має бути в статичному графі імпортів, інакше сторінки (Loader) його не бачать

Scope {
    id: root
    property bool open: false
    property string page: "power"
    readonly property string legacy: Quickshell.env("HOME") + "/.config/hypr/settings-app/hyprsettings.py"

    // [id, назва, іконка, файл сторінки або "" — ще у старій програмі]
    readonly property var sections: [
        ["Підключення", [["network", "Wi‑Fi", "wifi", "NetworkPage"], ["bluetooth", "Bluetooth", "bluetooth", "BluetoothPage"], ["phone", "Телефон", "smartphone", "PhonePage"]]],
        ["Пристрої", [["sound", "Звук", "volume_up", "SoundPage"], ["display", "Екран", "desktop_windows", "DisplayPage"], ["keyboard", "Клавіатура", "keyboard", "KeyboardPage"],
                      ["mouse", "Миша й тачпад", "mouse", "MousePage"], ["power", "Живлення", "battery_full", "PowerPage"]]],
        ["Робочий стіл", [["appearance", "Вигляд", "palette", "AppearancePage"], ["panel", "Панель", "dock_to_bottom", "PanelPage"],
                          ["notifications", "Сповіщення", "notifications", "NotificationsPage"], ["startup", "Автозапуск", "rocket_launch", "StartupPage"],
                          ["keys", "Гарячі клавіші", "keyboard_command_key", "KeysPage"], ["defaultapps", "Програми типово", "apps", "DefaultAppsPage"]]],
        ["Система", [["users", "Користувач і час", "person", "UsersPage"], ["about", "Про систему", "info", "AboutPage"]]]
    ]
    function entry(id) { for (const s of sections) for (const e of s[1]) if (e[0] === id) return e; return null }
    function show(id) {
        const e = entry(id)
        if (e && e[3] === "") { Quickshell.execDetached([root.legacy, id]); return }   // ще не перенесено
        if (e) root.page = id
        root.open = true
    }

    IpcHandler {
        target: "settings"
        function open(page: string): void { root.show(page || root.page) }
        function toggle(): void { if (root.open) root.open = false; else root.show(root.page) }
        function close(): void { root.open = false }
    }

    onOpenChanged: if (!open) SettingsBackend.release()

    LazyLoader {
        id: winLoader
        active: root.open
        SettingsWindow { shell: root }
    }
}
