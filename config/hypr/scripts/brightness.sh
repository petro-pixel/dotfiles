#!/bin/sh
# Яскравість через logind (без root) + індикатор. brightness.sh up|down [крок%]
# фокус на зовнішньому моніторі й є ddcutil → яскравість самого монітора (DDC/CI)
fm=$(hyprctl monitors -j | python3 -c "import json,sys;print(next((m['name'] for m in json.load(sys.stdin) if m['focused']),''))")
case "$fm" in eDP*|LVDS*|DSI*|"") ;; *)
  if command -v ddcutil >/dev/null; then
    case "$1" in up) v="+${2:-10}" ;; down) v="-${2:-10}" ;; esac
    exec "$HOME/.config/hypr/monitors/monitors.py" brightness "$fm" "$v"
  fi ;;
esac
dev=$(ls /sys/class/backlight | head -1); d=/sys/class/backlight/$dev
max=$(cat $d/max_brightness); cur=$(cat $d/brightness); step=$(( max * ${2:-5} / 100 ))
case "$1" in
  up)   new=$(( cur + step )) ;;
  down) new=$(( cur - step )) ;;
  *)    echo "використання: $0 up|down [крок%]"; exit 1 ;;
esac
min=$(( max / 100 )); [ $new -lt $min ] && new=$min; [ $new -gt $max ] && new=$max
busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
  org.freedesktop.login1.Session SetBrightness ssu backlight "$dev" "$new"
pct=$(( new * 100 / max ))
exec "$(dirname "$0")/osd.sh" "Яскравість" display-brightness-symbolic $pct
