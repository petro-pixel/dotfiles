-- Огляд робочих столів (плагін hyprtasking, зібраний у ~/.local/src/hyprtasking).
-- Діє лише коли плагін завантажено (hyprctl plugin load …); інакше лишаються
-- старі дії: 4 пальці вгору / Win+Tab — список вікон (scripts/windows.sh).
local P = hl.plugin and hl.plugin.hyprtasking
OVERVIEW = P ~= nil
if not P then return end

local function c(hex, alpha) return tonumber((alpha or "ff") .. hex, 16) end   -- 0xAARRGGBB з палітри M3

hl.config({ plugin = { hyprtasking = {
    layout = "grid",
    gap_size = 12,
    bg_color = c(M3.surface_dim),
    border_size = 2,
    exit_on_hovered = false,
    close_overview_on_reload = false,
    gestures = { enabled = true, move_fingers = 5, open_fingers = 4,   -- 3 пальці лишаються за Hyprland (general.lua)
                  open_distance = 250, open_positive = true },
    grid = { rows = 2, cols = 3, layers = 1, loop = false, gaps_use_aspect_ratio = true },
    jump = { enabled = true, label_color = c(M3.on_primary_container), label_background = c(M3.primary_container, "dd"),
             label_size = 28 },
} } })

hl.bind("SUPER + Tab", function() P.toggle("cursor") end, { description = "Вікна|Огляд робочих столів" })
hl.bind("escape", function() if P.is_active() then P.toggle("all") end end, { non_consuming = true })
