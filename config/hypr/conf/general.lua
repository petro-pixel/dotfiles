-- Монітор ноутбука (1920x1200@60)
hl.monitor({ output = "eDP-1", mode = "1920x1200@60", position = "0x0", scale = 1 })
-- Будь-який інший монітор: найкращий режим, праворуч
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.config({
    input = {
        kb_layout  = "us,ua",
        kb_options = "grp:caps_toggle,grp_led:caps", -- Caps Lock = мова
        repeat_delay = 300,
        repeat_rate  = 40,
        follow_mouse = 1,
        sensitivity  = 0,     -- базове значення; для кожного пристрою нижче окремо
        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            disable_while_typing = true,
            clickfinger_behavior = true,
            scroll_factor        = 0.6,
        },
    },

    general = {
        gaps_in  = 5,
        gaps_out = 10,
        border_size = 2,
        col = {
            active_border   = { colors = { rgba(M3.primary), rgba(M3.tertiary) }, angle = 45 },
            inactive_border = rgba(M3.outline_variant, "aa"),
        },
        resize_on_border = true,
        layout = "dwindle",
        allow_tearing = true,   -- потрібно для правила immediate (ігри без затримки)
        snap = { enabled = true, window_gap = 5, monitor_gap = 10, respect_gaps = true },
    },

    decoration = {
        rounding       = 16,     -- Material 3: великі заокруглення
        rounding_power = 2.5,    -- м'який «squircle», як у end-4
        active_opacity   = 1.0,
        inactive_opacity = 0.96,
        dim_inactive = true,
        dim_strength = 0.04,
        shadow = {
            enabled = true,
            range = 20,
            offset = { 0, 3 },
            render_power = 4,
            color = "rgba(00000055)",
        },
        blur = {
            enabled = true,
            size = 8,
            passes = 2,             -- 3→2: майже те саме на вигляд, менше навантаження на GPU
            noise = 0.03,
            contrast = 0.9,
            vibrancy = 0.4,
            new_optimizations = true,
            xray = false,
        },
    },

    animations = { enabled = true },

    dwindle = { preserve_split = true },

    gestures = {
        workspace_swipe_distance = 600,
        workspace_swipe_cancel_ratio = 0.2,
        workspace_swipe_create_new = true,
    },

    misc = {
        disable_hyprland_logo    = true,
        allow_session_lock_restore = true,   -- якщо екран блокування Quickshell впаде, після перезапуску він блокує знову
        disable_splash_rendering = true,
        force_default_wallpaper  = 0,
        background_color         = tonumber("0xff" .. M3.surface),
        font_family              = "Roboto",
        mouse_move_enables_dpms  = true,
        key_press_enables_dpms   = true,
        focus_on_activate        = true,
        vrr = 2,                 -- VRR лише в повноекранних іграх/відео (без мерехтіння на робочому столі)
    },

    binds = { hide_special_on_workspace_change = true },

    xwayland = { force_zero_scaling = true },

    render = { direct_scanout = 2 },   -- пряме виведення для повноекранних ігор (менша затримка)
})

-- Чутливість окремо для тачпада і мишки (від -1.0 до 1.0)
hl.device({ name = "elan06fa:00-04f3:327e-touchpad", sensitivity = 0.0 })   -- тачпад
hl.device({ name = "r1mouse1-mouse",                 sensitivity = -0.6 })   -- мишка

-- Жести тачпада
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })   -- 3 пальці ←→: робочі столи
hl.gesture({ fingers = 3, direction = "up",   action = function() hl.dispatch(hl.dsp.workspace.toggle_special("magic")) end })
hl.gesture({ fingers = 4, direction = "pinch", action = "fullscreen" })
if not OVERVIEW then   -- з плагіном hyprtasking 4 пальці вгору = огляд робочих столів (conf/overview.lua)
    hl.gesture({ fingers = 4, direction = "up", action = function() hl.exec_cmd("$HOME/.config/hypr/scripts/windows.sh") end })   -- огляд вікон
end
