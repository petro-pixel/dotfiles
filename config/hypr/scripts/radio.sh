#!/bin/sh
# radio.sh wifi|bt status|toggle  — для кнопок SwayNC
osd() { notify-send -a osd -u low -t 1200 -h string:x-canonical-private-synchronous:osd -i "$2" "$1"; }
case "$1 $2" in
  "wifi status") [ "$(nmcli radio wifi)" = enabled ] && echo true || echo false ;;
  "wifi toggle") if [ "$(nmcli radio wifi)" = enabled ]; then nmcli radio wifi off; osd "Wi‑Fi вимкнено" network-wireless-disabled-symbolic
                 else nmcli radio wifi on; osd "Wi‑Fi увімкнено" network-wireless-symbolic; fi ;;
  "bt status")   bluetoothctl show | grep -q 'Powered: yes' && echo true || echo false ;;
  "bt toggle")   exec "$HOME/.config/hypr/scripts/bluetooth-toggle.sh" ;;
  *) echo "використання: $0 wifi|bt status|toggle"; exit 1 ;;
esac
