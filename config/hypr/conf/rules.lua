-- ===== Вікна =====
-- Ігнорувати запити «розгорнути» (щоб не ламати тайлінг)
hl.window_rule({ name = "no-maximize", match = { class = ".*" }, suppress_event = "maximize" })

-- Плаваючі діалоги й утиліти (по центру, 45% екрана)
local floaters = {
    "^(pavucontrol)$", "^(org.pulseaudio.pavucontrol)$", "^(nm-connection-editor)$",
    "^(blueman-manager)$", "^(org.gnome.Calculator)$", "^(xdg-desktop-portal-gtk)$",
    "^(org.kde.kdeconnect.app)$", "^(org.kde.kdeconnect.sms)$", "^(org.kde.kdeconnect.daemon)$", "^(zenity)$",
}
for i, c in ipairs(floaters) do
    hl.window_rule({ name = "float-" .. i, match = { class = c },
        float = true, center = true, opaque = true, size = { "(monitor_w*0.45)", "(monitor_h*0.5)" } })
end
local float_titles = {
    "^(Open File)(.*)$", "^(Select a File)(.*)$", "^(Open Folder)(.*)$",
    "^(Save As)(.*)$", "^(File Upload)(.*)$", "^(Відкрити файл)(.*)$", "^(Зберегти як)(.*)$",
}
for i, t in ipairs(float_titles) do
    hl.window_rule({ name = "float-title-" .. i, match = { title = t }, float = true, center = true })
end


-- Картинка в картинці: в куток, поверх усього
hl.window_rule({ name = "pip", match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float = true, pin = true, keep_aspect_ratio = true,
    size = { "(monitor_w*0.25)", "(monitor_h*0.25)" },
    move = { "(monitor_w*0.73)", "(monitor_h*0.72)" } })

-- Швидкий перегляд (gnome-sushi, Пробіл у Nautilus): плаваюче вікно по центру, як у GNOME
hl.window_rule({ name = "sushi", match = { class = "^(org.gnome.NautilusPreviewer)$" }, float = true, center = true,
    size = { "(monitor_w*0.6)", "(monitor_h*0.75)" } })

-- Екран телефона (scrcpy): плаваюче вікно справа, власний розмір вікна телефона
hl.window_rule({ name = "scrcpy", match = { class = "^(scrcpy)$" }, float = true, keep_aspect_ratio = true,
    move = { "(monitor_w*0.72)", "(monitor_h*0.08)" } })

-- ===== Ігри =====
local games = {
    { class = "^(steam_app_.*)$" },            -- ігри Steam / Proton
    { class = "^(gamescope)$" },
    { class = "^(Minecraft.*)$" },             -- Minecraft через Prism Launcher
    { title = "^(Minecraft.*)$" },
    { class = "^(org.vinegarhq.Sober)$" },     -- Roblox (Sober)
    { class = "^(.*\\.exe)$" },               -- Wine / Lutris
}
for i, m in ipairs(games) do
    hl.window_rule({ name = "game-" .. i, match = m,
        immediate = true,        -- без vsync-затримки (tearing)
        idle_inhibit = "always", -- екран не гасне під час гри
        no_blur = true, no_shadow = true, no_dim = true, opaque = true })
end
-- Будь-яке повноекранне вікно: не блокувати екран і не гасити
hl.window_rule({ name = "fullscreen-idle", match = { class = ".*" }, idle_inhibit = "fullscreen" })
-- Steam: друзі/налаштування плаваючі
hl.window_rule({ name = "steam-friends", match = { class = "^(steam)$", title = "^(Friends List|Список друзів|Steam Settings|Налаштування Steam)$" },
    float = true, center = true })

-- Плитки без тіні (тінь лише в плаваючих — чистіше)
hl.window_rule({ name = "tiled-no-shadow", match = { float = false }, no_shadow = true })

-- Фікс перетягування в XWayland
hl.window_rule({ name = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true })

-- ===== Шари (панель, меню, сповіщення) — розмиття під Material You =====
hl.layer_rule({ name = "blur-waybar",   match = { namespace = "waybar" },        blur = true, ignore_alpha = 0.5 })
hl.layer_rule({ name = "blur-qs-bar",   match = { namespace = "quickshell-bar" }, blur = true, ignore_alpha = 0.5 })
-- панелі Quickshell: розмиття під напівпрозорими картками; анімує сам QML (без подвійного popin Hyprland)
hl.layer_rule({ name = "qs-panels", match = { namespace = "^(quickshell-(center|notifications|osd|launcher|session)|gamecenter)$" },
    blur = true, ignore_alpha = 0.5, no_anim = true })
hl.layer_rule({ name = "blur-launcher", match = { namespace = "launcher" },      blur = true, ignore_alpha = 0.5 })
hl.layer_rule({ name = "blur-notify",   match = { namespace = "notifications" }, blur = true, ignore_alpha = 0.6 })
hl.layer_rule({ name = "anim-notify",   match = { namespace = "notifications" }, animation = "slide right" })
hl.layer_rule({ name = "noanim-slurp",  match = { namespace = "selection" },     no_anim = true })
hl.layer_rule({ name = "noanim-picker", match = { namespace = "hyprpicker" },    no_anim = true })

-- Робочий стіл-«чернетка»: більші відступи
hl.workspace_rule({ workspace = "special:magic", gaps_out = 40 })

-- SwayNC (центр сповіщень) та індикатори гучності/яскравості
hl.layer_rule({ name = "blur-swaync-cc",    match = { namespace = "swaync-control-center" },       blur = true, ignore_alpha = 0.5 })
hl.layer_rule({ name = "blur-swaync-notif", match = { namespace = "swaync-notification-window" },  blur = true, ignore_alpha = 0.5 })
hl.layer_rule({ name = "anim-swaync-cc",    match = { namespace = "swaync-control-center" },       animation = "slide right" })
hl.layer_rule({ name = "blur-wlogout", match = { namespace = "logout_dialog" }, blur = true })

-- Програма «Налаштування» — плаваюче вікно по центру
hl.window_rule({ name = "hyprsettings", match = { class = "^(ua.pixel.HyprSettings)$" },
    float = true, center = true, size = { 980, 700 } })

-- Soundpad — плаваюче вікно по центру
hl.window_rule({ name = "soundpad", match = { class = "^(ua.pixel.Soundpad)$" },
    float = true, center = true, size = { 780, 560 } })

-- Ігровий центр (gamecenter.py) — бічна панель зліва
hl.layer_rule({ name = "blur-gamecenter", match = { namespace = "gamecenter" }, blur = true, ignore_alpha = 0.5 })
hl.layer_rule({ name = "anim-gamecenter", match = { namespace = "gamecenter" }, animation = "slide left" })

-- Налаштування на QML (Quickshell FloatingWindow): плаваюче вікно по центру
hl.window_rule({ name = "qs-settings", match = { class = "^(org.quickshell)$", title = "^(Налаштування)$" },
    float = true, center = true, size = { "1040", "720" } })
