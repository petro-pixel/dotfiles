-- Alt+Tab як у Windows:
--   швидке Alt+Tab        → попереднє вікно
--   тримай Alt, тисни Tab → далі по списку (від недавніх до давніх), Alt+Shift+Tab — назад
--   відпустив Alt          → вибір зафіксовано
-- Працює між усіма робочими столами; плаваючі вікна піднімаються наверх.

local S = { list = nil, idx = 1, timer = nil }

local function windows_by_recent()
    local t = {}
    for _, w in ipairs(hl.get_windows()) do
        local ws = w.workspace
        if w.mapped and ws and not ws.special then
            t[#t + 1] = w
        end
    end
    table.sort(t, function(a, b) return a.focus_history_id < b.focus_history_id end)
    return t
end

local function osd(w, i, n)
    local title = (w.title or ""):gsub("'", "’"):sub(1, 60)
    hl.exec_cmd(string.format(
        "notify-send -a osd -u low -t 900 -h string:x-canonical-private-synchronous:alttab -i '%s' '%s  (%d/%d)' '%s'",
        (w.class or "window"):lower(), w.class or "", i, n, title))
end

local function finish()
    S.list = nil
    if S.timer then S.timer:set_enabled(false) end
end

local function alt_down()
    return hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R")
end

local function step(dir)
    if not S.list then
        S.list = windows_by_recent()
        S.idx = 1                                  -- 1 = поточне вікно
    end
    local n = #S.list
    if n < 2 then finish(); return end
    S.idx = ((S.idx - 1 + dir) % n) + 1
    local w = S.list[S.idx]
    hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
    if w.floating then hl.dispatch(hl.dsp.window.bring_to_top()) end
    osd(w, S.idx, n)

    -- стежимо, коли відпустять Alt
    if not S.timer then
        S.timer = hl.timer(function()
            if not alt_down() then finish() end
        end, { timeout = 60, type = "repeat" })
    else
        S.timer:set_enabled(true)
    end
end

hl.bind("ALT + Tab",         function() step(1) end,  { description = KEYDESC and KEYDESC["ALT + Tab"] })
hl.bind("ALT + SHIFT + Tab", function() step(-1) end, { description = KEYDESC and KEYDESC["ALT + SHIFT + Tab"] })
