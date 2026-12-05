#!/bin/sh
# Єдині звуки системи (набір freedesktop): sound.sh <подія>
# Налаштування: ~/.config/hypr/sounds.conf (ENABLED=1, VOLUME=0.6) — змінюється в «Налаштування → Звук».
# В ігровому режимі й у «Не турбувати» звучать лише важливі (батарея, помилки).
C="$HOME/.config/hypr/sounds.conf"; ENABLED=1; VOLUME=0.6
[ -f "$C" ] && . "$C"
[ "$ENABLED" = 1 ] || exit 0
D=/usr/share/sounds/freedesktop/stereo
case "$1" in
  notify)    f=message-new-instant ;;
  usb-in)    f=device-added ;;
  usb-out)   f=device-removed ;;
  plug)      f=power-plug ;;
  unplug)    f=power-unplug ;;
  battery)   f=dialog-warning; important=1 ;;
  shot)      f=camera-shutter ;;
  volume)    f=audio-volume-change ;;
  done)      f=complete ;;
  error)     f=dialog-error; important=1 ;;
  net-up)    f=network-connectivity-established ;;
  net-down)  f=network-connectivity-lost ;;
  trash)     f=trash-empty ;;
  bt-in)     f=device-added ;;
  bt-out)    f=device-removed ;;
  *) echo "використання: $0 notify|usb-in|usb-out|plug|unplug|battery|shot|volume|done|error|net-up|net-down|trash"; exit 1 ;;
esac
if [ -z "$important" ]; then
  [ -f "${XDG_RUNTIME_DIR:-/tmp}/hypr-gamemode" ] && exit 0
  [ "$("$HOME/.config/hypr/scripts/notif.sh" dnd-get 2>/dev/null)" = true ] && exit 0
fi
# гучність кліку гучності — тихіша
[ "$1" = volume ] && VOLUME=$(awk "BEGIN{print $VOLUME*0.7}")
exec pw-play --volume "$VOLUME" "$D/$f.oga" >/dev/null 2>&1
