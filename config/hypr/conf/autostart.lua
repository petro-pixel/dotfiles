hl.on("hyprland.start", function()
    -- передати змінні сеансу в systemd/D-Bus (для polkit, порталів, демонстрації екрана)
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE DISPLAY && systemctl --user start hyprpolkitagent")
    hl.exec_cmd("waybar -c $HOME/.config/waybar/hyprland.jsonc -s $HOME/.config/waybar/hyprland.css")
    hl.exec_cmd("command -v swaync >/dev/null && swaync || mako")   -- сповіщення + швидкі налаштування
    hl.exec_cmd("command -v blueman-applet >/dev/null && blueman-applet")
    hl.exec_cmd("wl-paste --watch cliphist store")
    hl.exec_cmd("command -v swayosd-server >/dev/null && swayosd-server")  -- OSD гучності/яскравості (scripts/osd.sh)
    hl.exec_cmd("$HOME/.config/hypr/scripts/layout-osd.sh")              -- плашка мови при перемиканні (Caps Lock)
    hl.exec_cmd("$HOME/.config/hypr/scripts/gtk-theme.sh")               -- тема для GTK3/4 лише в цьому сеансі
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("$HOME/.config/hypr/scripts/wallpaper-auto.sh")         -- автозміна шпалер (wallpaper-auto.conf)                                -- шпалери (шлях задає matyou.py)
    hl.exec_cmd("hypridle")                                 -- простій / блокування
    hl.exec_cmd("$HOME/.config/hypr/scripts/gamepad-daemon.py")          -- геймпад: сповіщення + екран не гасне в грі
    hl.exec_cmd("$HOME/.config/hypr/scripts/gamemode-auto.py")           -- ігровий режим сам вмикається в іграх
    hl.exec_cmd("$HOME/.config/hypr/scripts/battery-monitor.sh")         -- попередження про батарею
    hl.exec_cmd("command -v udiskie >/dev/null && udiskie --automount --notify --no-tray")  -- флешки
    hl.exec_cmd("sleep 2; [ -x $HOME/.config/hypr/scripts/nightlight.sh ] && $HOME/.config/hypr/scripts/nightlight.sh auto")
    hl.exec_cmd("command -v kdeconnect-cli >/dev/null && kdeconnect-cli --refresh")  -- KDE Connect: запустити демон, щоб телефон бачив ПК
    hl.exec_cmd("hyprctl setcursor Adwaita 24")
end)
