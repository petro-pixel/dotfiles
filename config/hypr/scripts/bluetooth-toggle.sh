#!/bin/sh
if bluetoothctl show | grep -q 'Powered: yes'; then bluetoothctl power off >/dev/null; t="Bluetooth вимкнено"; i=bluetooth-disabled-symbolic
else rfkill unblock bluetooth; bluetoothctl power on >/dev/null; t="Bluetooth увімкнено"; i=bluetooth-active-symbolic; fi
notify-send -a osd -u low -t 1200 -h string:x-canonical-private-synchronous:osd -i $i "$t"
