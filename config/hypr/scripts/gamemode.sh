#!/bin/sh
# Ігровий режим: без анімацій/розмиття/тіней/відступів, профіль «Продуктивність», «Не турбувати».
# gamemode.sh [toggle|on|off|status|active]   (on auto — увімкнено демоном gamemode-auto.py)
F="${XDG_RUNTIME_DIR:-/tmp}/hypr-gamemode"
# «Не турбувати» — через notif.sh (Quickshell, swaync або mako)
dnd() { "$HOME/.config/hypr/scripts/notif.sh" "dnd-$([ "$1" = n ] && echo on || echo off)" >/dev/null 2>&1; }
osd() { "$HOME/.config/hypr/scripts/osd.sh" "$1" "$2"; }

on() {
  [ -f "$F" ] && return
  powerprofilesctl get > "$F"
  [ "$1" = auto ] && touch "$F.auto" || rm -f "$F.auto"
  hyprctl eval 'hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false }, rounding = 0, dim_inactive = false, inactive_opacity = 1.0 }, general = { gaps_in = 0, gaps_out = 0, border_size = 1 } })' >/dev/null
  powerprofilesctl set performance
  if [ "$1" = auto ]; then osd "Гра запущена — ігровий режим увімкнено" input-gaming-symbolic
  else osd "Ігровий режим увімкнено" input-gaming-symbolic; fi
  dnd n
}

off() {
  [ -f "$F" ] || return
  prof=$(cat "$F"); rm -f "$F" "$F.auto"
  hyprctl reload >/dev/null                      # повертає всі ефекти з конфігу
  powerprofilesctl set "${prof:-balanced}"
  dnd f
  osd "Ігровий режим вимкнено" input-gaming-symbolic
}

case "$1" in
  active) [ -f "$F" ] && echo true || echo false; exit ;;   # для кнопки SwayNC
  status)
    if [ -f "$F.auto" ]; then echo '{"text":"󰊗","class":"on","tooltip":"Ігровий режим: УВІМК (автоматично, гра запущена)"}'
    elif [ -f "$F" ]; then echo '{"text":"󰊗","class":"on","tooltip":"Ігровий режим: УВІМК"}'
    else echo '{"text":"󰊗","class":"off","tooltip":"Ігровий режим: вимк (клік — увімкнути)"}'; fi
    exit ;;
  on)  on "$2" ;;
  off) off ;;
  toggle|"") if [ -f "$F" ]; then off; else on; fi ;;
  *) echo "використання: $0 toggle|on|off|status|active"; exit 1 ;;
esac
pkill -RTMIN+9 -x waybar; pkill -RTMIN+8 -x waybar
