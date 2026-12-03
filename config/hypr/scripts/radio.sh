#!/bin/sh
# radio.sh wifi|bt status|toggle  — для кнопок SwayNC
osd() { "$HOME/.config/hypr/scripts/osd.sh" "$1" "$2"; }
case "$1 $2" in
  "wifi status") [ "$(nmcli radio wifi)" = enabled ] && echo true || echo false ;;
  "wifi toggle") if [ "$(nmcli radio wifi)" = enabled ]; then nmcli radio wifi off; osd "Wi‑Fi вимкнено" network-wireless-disabled-symbolic
                 else nmcli radio wifi on; osd "Wi‑Fi увімкнено" network-wireless-symbolic; fi ;;
  "bt status")   bluetoothctl show | grep -q 'Powered: yes' && echo true || echo false ;;
  "bt toggle")   exec "$HOME/.config/hypr/scripts/bluetooth-toggle.sh" ;;
  *) echo "використання: $0 wifi|bt status|toggle"; exit 1 ;;
esac
