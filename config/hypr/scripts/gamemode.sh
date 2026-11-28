#!/bin/sh
# Ігровий режим: без анімацій/розмиття/тіней/відступів, профіль «Продуктивність», «Не турбувати».
# gamemode.sh [toggle|status]
F="${XDG_RUNTIME_DIR:-/tmp}/hypr-gamemode"
osd() { notify-send -a osd -u low -t 1500 -h string:x-canonical-private-synchronous:osd -i "$2" "$1"; }
case "$1" in
  active) [ -f "$F" ] && echo true || echo false ;;   # для кнопки SwayNC
  status)
    if [ -f "$F" ]; then echo '{"text":"󰊗","class":"on","tooltip":"Ігровий режим: УВІМК"}'
    else echo '{"text":"󰊗","class":"off","tooltip":"Ігровий режим: вимк (клік — увімкнути)"}'; fi ;;
  toggle|"")
    if [ -f "$F" ]; then
      prof=$(cat "$F"); rm -f "$F"
      hyprctl reload >/dev/null                      # повертає всі ефекти з конфігу
      powerprofilesctl set "${prof:-balanced}"
      swaync-client -df >/dev/null 2>&1
      osd "Ігровий режим вимкнено" input-gaming-symbolic
    else
      powerprofilesctl get > "$F"
      hyprctl eval 'hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false }, rounding = 0, dim_inactive = false, inactive_opacity = 1.0 }, general = { gaps_in = 0, gaps_out = 0, border_size = 1 } })' >/dev/null
      powerprofilesctl set performance
      osd "Ігровий режим увімкнено" input-gaming-symbolic
      swaync-client -dn >/dev/null 2>&1
    fi
    pkill -RTMIN+9 -x waybar; pkill -RTMIN+8 -x waybar ;;
esac
