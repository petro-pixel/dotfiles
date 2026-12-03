-- ~/.config/hypr/hyprland.lua — Hyprland 0.56 (Lua) для Lenovo IdeaPad Slim 3
-- Ідеї взято з end-4/dots-hyprland (Material You) + власні налаштування.
-- Довідка: https://wiki.hypr.land

require("conf.colors")    -- палітра Material You
require("conf.overview")  -- огляд робочих столів (лише з плагіном hyprtasking)
require("conf.env")       -- змінні середовища
require("conf.general")   -- монітор, введення, вигляд, жести
require("conf.animations")-- анімації Material 3 (expressive)
require("conf.rules")     -- правила вікон і шарів
require("conf.binds-desc")  -- описи клавіш для шпаргалки
require("conf.keybinds")  -- клавіші (як у Sway)
require("conf.alttab")    -- Alt+Tab
require("conf.autostart") -- автозапуск
require("conf.tray-apps")  -- програми в треї
require("conf.power")     -- від батареї: без розмиття (power-auto.conf)
require("conf.user")      -- зміни з програми «Налаштування» (генерується, підключати останнім)
