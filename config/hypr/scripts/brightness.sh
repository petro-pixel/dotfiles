#!/bin/sh
# Яскравість через logind (без root) + індикатор. brightness.sh up|down [крок%]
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
notify-send -a osd -u low -t 1200 -h string:x-canonical-private-synchronous:osd \
  -h int:value:$pct -i display-brightness-symbolic "Яскравість" "$pct%"
