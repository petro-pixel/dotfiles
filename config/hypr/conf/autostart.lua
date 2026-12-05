hl.on("hyprland.start", function()
    -- передати змінні сеансу в systemd/D-Bus (для polkit, порталів, демонстрації екрана)
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE DISPLAY && systemctl --user start hyprpolkitagent")
    hl.exec_cmd("sleep 0.5; $HOME/.config/hypr/scripts/shell.sh start")  -- оболонка: quickshell або waybar+swaync+swayosd (shell.conf); після змінних сеансу
    -- blueman-applet прибрано: Bluetooth є в Налаштуваннях (Win+I → Bluetooth), applet їв ~160 МБ
    hl.exec_cmd("wl-paste --watch cliphist store")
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
    hl.exec_cmd("$HOME/.config/hypr/soundpad/soundpad.py mic-daemon")    -- віртуальний «Soundpad мікрофон»
    hl.exec_cmd("$HOME/.config/hypr/gamecenter/gamecenter.py daemon")  -- ігровий центр: пінг, BT-звук, здоров'я, MangoHud
    hl.exec_cmd("$HOME/.config/hypr/scripts/phone-calls.py")             -- дзвінки з телефона: сповіщення + «Показати телефон»
    hl.exec_cmd("$HOME/.config/hypr/scripts/sound-events.py")            -- звуки: USB, інтернет зник/з'явився
    -- board.py daemon: запускає monitors.py, коли підключено монітор із сенсором (дошку)
    hl.exec_cmd("$HOME/.config/hypr/monitors/monitors.py daemon")  -- другий монітор: профілі, свої робочі столи, програми, шпалери
    hl.exec_cmd("hyprctl setcursor Adwaita 24")
end)
