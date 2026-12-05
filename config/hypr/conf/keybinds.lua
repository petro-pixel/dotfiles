-- Клавіші — максимально як у твоєму Sway
local mod      = "SUPER"
local terminal = "foot"
local menu     = "$HOME/.config/hypr/scripts/launcher.py"   -- програми + калькулятор + пошук
local files    = "nautilus"
local lock     = "loginctl lock-session"
local shots    = "$HOME/Зображення/Скріншоти"

-- Перепризначення з програми «Налаштування → Гарячі клавіші» (conf/keyremap.lua, генерується)
pcall(require, "conf.keyremap")

local function b(keys, d, o)
    local desc = KEYDESC and KEYDESC[keys]
    if desc then
        local opts = {}
        for k, v in pairs(o or {}) do opts[k] = v end
        opts.description = desc
        o = opts
    end
    hl.bind((KEYREMAP and KEYREMAP[keys]) or keys, d, o)
end

-- Запис нової комбінації в «Налаштуваннях»: Hyprland тимчасово не перехоплює клавіші
-- (програма сама повертає reset; аварійний вихід — Win+Esc)
hl.define_submap("keycapture", function()
    hl.bind("SUPER + escape", hl.dsp.submap("reset"))
end)
local exec = hl.dsp.exec_cmd
local HOME_SETTINGS = "$HOME/.config/hypr/scripts/settings-open.sh"   -- Quickshell (QML) або стара програма

-- Програми
b(mod .. " + Return", exec(terminal))
b(mod .. " + D",      exec(menu))
b(mod .. " + E",      exec(files))
b(mod .. " + Escape", exec(lock))
b(mod .. " + V",      exec("$HOME/.config/hypr/scripts/clipboard.sh"))   -- історія буфера з картинками
b(mod .. " + SHIFT + F23", exec("$HOME/.config/hypr/scripts/quick-menu.sh")) -- клавіша Copilot: швидкі дії

-- Вікна
b(mod .. " + Q",               hl.dsp.window.close())
b(mod .. " + SHIFT + Q",       exec("hyprctl kill"))
b(mod .. " + F",               hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
b(mod .. " + M",               hl.dsp.window.fullscreen({ mode = "maximized",  action = "toggle" }))
b(mod .. " + SHIFT + space",   hl.dsp.window.float({ action = "toggle" }))
b(mod .. " + C",               hl.dsp.window.center())
b(mod .. " + P",               hl.dsp.window.pin())
b(mod .. " + T",               hl.dsp.layout("togglesplit"))   -- змінити напрям поділу
b(mod .. " + mouse:272",       hl.dsp.window.drag(),   { mouse = true })
b(mod .. " + mouse:273",       hl.dsp.window.resize(), { mouse = true })

-- Фокус / переміщення / обмін: стрілки і h j k l (як у Sway)
local dirs = { left = { "left", "H" }, right = { "right", "L" }, up = { "up", "K" }, down = { "down", "J" } }
for dir, keys in pairs(dirs) do
    for _, key in ipairs(keys) do
        b(mod .. " + " .. key,          hl.dsp.focus({ direction = dir }))
        b(mod .. " + SHIFT + " .. key,  hl.dsp.window.move({ direction = dir }))
        b(mod .. " + CTRL + " .. key,   hl.dsp.window.swap({ direction = dir }))
    end
end

-- Робочі столи 1–10 (за кодом клавіші — працює і на українській розкладці)
for i = 1, 10 do
    local code = "code:" .. (9 + i)      -- 1 → code:10 … 0 → code:19
    b(mod .. " + " .. code,           hl.dsp.focus({ workspace = i }))
    b(mod .. " + SHIFT + " .. code,   hl.dsp.window.move({ workspace = i }))
    b(mod .. " + ALT + " .. code,     hl.dsp.window.move({ workspace = i, follow = false }))
end
if not OVERVIEW then b(mod .. " + Tab", exec("$HOME/.config/hypr/scripts/windows.sh")) end  -- огляд вікон (з плагіном — conf/overview.lua)
b(mod .. " + grave",      hl.dsp.focus({ workspace = "previous" }))          -- попередній робочий стіл (Win+`)
b(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
b(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))
b(mod .. " + bracketright", hl.dsp.focus({ workspace = "e+1" }))
b(mod .. " + bracketleft",  hl.dsp.focus({ workspace = "e-1" }))

-- Чернетка (scratchpad), як Win+minus у Sway
b(mod .. " + minus",         hl.dsp.workspace.toggle_special("magic"))
b(mod .. " + SHIFT + minus", hl.dsp.window.move({ workspace = "special:magic" }))

-- Режим зміни розміру: Win+R, далі стрілки / hjkl, вихід Esc або Enter
b(mod .. " + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    local r = { repeating = true }
    b("right", hl.dsp.window.resize({ x =  30, y =   0, relative = true }), r)
    b("left",  hl.dsp.window.resize({ x = -30, y =   0, relative = true }), r)
    b("down",  hl.dsp.window.resize({ x =   0, y =  30, relative = true }), r)
    b("up",    hl.dsp.window.resize({ x =   0, y = -30, relative = true }), r)
    b("L",     hl.dsp.window.resize({ x =  30, y =   0, relative = true }), r)
    b("H",     hl.dsp.window.resize({ x = -30, y =   0, relative = true }), r)
    b("J",     hl.dsp.window.resize({ x =   0, y =  30, relative = true }), r)
    b("K",     hl.dsp.window.resize({ x =   0, y = -30, relative = true }), r)
    b("escape", hl.dsp.submap("reset"))
    b("Return", hl.dsp.submap("reset"))
end)

-- Скріншоти (як у Sway)
b("Print",         exec("grim - | tee " .. shots .. "/$(date +%F_%H-%M-%S).png | wl-copy && notify-send -a Скріншот 'Знімок екрана' 'Збережено й скопійовано'"), { locked = true })
b("SHIFT + Print", exec("grim -g \"$(slurp -d)\" - | tee " .. shots .. "/$(date +%F_%H-%M-%S).png | wl-copy && notify-send -a Скріншот 'Знімок області' 'Збережено й скопійовано'"))
b(mod .. " + SHIFT + S", exec("grim -g \"$(slurp -d)\" - | wl-copy"))
b(mod .. " + SHIFT + C", exec("hyprpicker -a"))  -- піпетка кольору (якщо встановлено)

-- Клавіші Fn (працюють і на заблокованому екрані), з індикатором на екрані
local sc = "$HOME/.config/hypr/scripts/"
local L, LR = { locked = true }, { locked = true, repeating = true }
b("XF86AudioRaiseVolume",  exec(sc .. "volume.sh up"),   LR)
b("XF86AudioLowerVolume",  exec(sc .. "volume.sh down"), LR)
b("XF86AudioMute",         exec(sc .. "volume.sh mute"), L)
b("XF86AudioMicMute",      exec(sc .. "volume.sh mic"),  L)
b("XF86MonBrightnessUp",   exec(sc .. "brightness.sh up"),   LR)
b("XF86MonBrightnessDown", exec(sc .. "brightness.sh down"), LR)
b("XF86AudioPlay",  exec("playerctl play-pause"), L)
b("XF86AudioPause", exec("playerctl play-pause"), L)
b("XF86AudioNext",  exec("playerctl next"),       L)
b("XF86AudioPrev",  exec("playerctl previous"),   L)
b("XF86AudioStop",  exec("playerctl stop"),       L)
-- Мультимедіа з клавіатури без медіаклавіш (працює і на екрані блокування)
b(mod .. " + ALT + space", exec("playerctl play-pause"), L)
b(mod .. " + ALT + right", exec("playerctl next"),       L)
b(mod .. " + ALT + left",  exec("playerctl previous"),   L)
b(mod .. " + ALT + up",    exec(sc .. "volume.sh up"),   LR)
b(mod .. " + ALT + down",  exec(sc .. "volume.sh down"), LR)
b("XF86Bluetooth",  exec(sc .. "bluetooth-toggle.sh"), L)
b("XF86Calculator", exec("gnome-calculator"))
b("XF86Search",     exec(menu))
b("XF86Tools",      exec(HOME_SETTINGS))
b("XF86Display",    exec("$HOME/.config/hypr/monitors/monitors.py project"))   -- клавіша проєктора на ноутбуці
b("XF86Favorites",  exec(sc .. "wallpaper.sh"))
b("XF86ScreenSaver", exec(lock))
b("XF86PowerOff",   exec(sc .. "power-menu.sh"))

-- Запис екрана / редагування скріншота / нічний режим
b(mod .. " + ALT + R",   exec(sc .. "record.sh toggle"))      -- запис області (повторно — стоп)
b(mod .. " + CTRL + R",  exec(sc .. "record.sh screen"))      -- запис усього екрана
b(mod .. " + SHIFT + A", exec("grim -g \"$(slurp -d)\" - | swappy -f -"))   -- скріншот + стрілки/підписи
b(mod .. " + SHIFT + N", exec(sc .. "nightlight.sh toggle"))  -- нічний режим

-- Панелі
b(mod .. " + slash", exec(sc .. "keybinds.sh"))       -- шпаргалка клавіш
b(mod .. " + F1",    exec(sc .. "keybinds.sh"))
b(mod .. " + N", exec("$HOME/.config/hypr/scripts/notif.sh toggle"))           -- центр сповіщень / швидкі налаштування
b(mod .. " + I", exec(HOME_SETTINGS))                     -- налаштування
b(mod .. " + B", exec("$HOME/.config/hypr/scripts/settings-open.sh bluetooth"))
b(mod .. " + W", exec(sc .. "wallpaper.sh"))               -- шпалери + тема
b(mod .. " + G",         exec(sc .. "gamemode.sh toggle"))   -- ігровий режим
b(mod .. " + SHIFT + G", exec(sc .. "gamepad.sh menu"))      -- контролер
b(mod .. " + ALT + C",   exec("$HOME/.config/hypr/gamecenter/clips.sh save"))  -- кліп: останні N секунд
b("ALT + F10",          exec("$HOME/.config/hypr/gamecenter/clips.sh save"))  -- те саме, як у ShadowPlay
b(mod .. " + ALT + D",   exec("$HOME/.config/hypr/board/board.py draw"))     -- малювати поверх екрана (дошка)
b(mod .. " + ALT + T",   exec("$HOME/.config/hypr/board/board.py timer"))    -- таймер уроку
b(mod .. " + ALT + M",   exec("$HOME/.config/hypr/monitors/monitors.py project"))  -- меню проєктора: ноутбук / дублювати / розширити / другий
b(mod .. " + CTRL + M",  exec("$HOME/.config/hypr/monitors/monitors.py findcursor"))  -- знайти курсор
b(mod .. " + CTRL + SHIFT + left",  hl.dsp.window.move({ monitor = "-1" }))  -- вікно на інший монітор
b(mod .. " + CTRL + SHIFT + right", hl.dsp.window.move({ monitor = "+1" }))
b(mod .. " + ALT + G",   exec("$HOME/.config/hypr/gamecenter/gamecenter.py"))  -- ігровий центр (панель справа)
-- Soundpad: Super+Ctrl+1…9 — звук №, Super+Ctrl+0 — стоп (за кодом клавіші — працює на будь-якій розкладці)
for i = 1, 9 do b(mod .. " + CTRL + code:" .. (9 + i), exec("$HOME/.config/hypr/soundpad/soundpad.py play " .. i)) end
b(mod .. " + CTRL + code:19", exec("$HOME/.config/hypr/soundpad/soundpad.py stop"))
b(mod .. " + SHIFT + P", exec(sc .. "power-profile.sh menu"))-- режими живлення
b(mod .. " + ALT + P",   exec(sc .. "phone.sh menu"))        -- телефон (KDE Connect)
b("XF86Launch4",         exec(sc .. "power-profile.sh cycle"), L)  -- Fn+Q на IdeaPad

-- Сесія
b(mod .. " + SHIFT + R", exec("hyprctl reload && notify-send -a Hyprland 'Конфіг перезавантажено'"))
b(mod .. " + SHIFT + E", exec("$HOME/.config/hypr/scripts/power-menu.sh"))
