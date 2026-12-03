-- Від батареї: без розмиття й тіней (якщо BAT_LITE=1 у ~/.config/hypr/power-auto.conf).
-- battery-monitor.sh робить hyprctl reload, коли підключають/відключають зарядку.
local function read(path)
    local f = io.open(path, "r"); if not f then return nil end
    local s = f:read("*a"); f:close(); return s
end
local conf = read(os.getenv("HOME") .. "/.config/hypr/power-auto.conf") or ""
local on_ac = (read("/sys/class/power_supply/ADP0/online") or "1"):match("^%s*1") ~= nil
if not on_ac and conf:match("\nAUTO=1") and conf:match("\nBAT_LITE=1") then
    hl.config({ decoration = { blur = { enabled = false }, shadow = { enabled = false } } })
end
