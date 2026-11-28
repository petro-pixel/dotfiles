-- Програми, що запускаються при вході одразу в трей.
-- Щоб увімкнути — прибери "--" на початку рядка й натисни Win+Shift+R (або перезайди).
local tray_apps = {
    -- "flatpak run org.telegram.desktop -startintray",   -- Telegram
    -- "flatpak run com.ayugram.desktop -startintray",    -- AyuGram
    -- "steam -silent",                                   -- Steam (лише значок у треї)
    -- "flatpak run so.libdb.dissent",                    -- Dissent (Discord)
    -- "obs --minimize-to-tray",                          -- OBS
}
hl.on("hyprland.start", function()
    for _, cmd in ipairs(tray_apps) do
        hl.exec_cmd("sleep 3; " .. cmd)   -- пауза, щоб трей у Waybar встиг запуститися
    end
end)
