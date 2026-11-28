#!/bin/sh
# Стежить за батареєю: 15% — попередження, 5% — критично, 3% — сон (лише коли не на зарядці)
B=/sys/class/power_supply/BAT0; A=/sys/class/power_supply/ADP0
warned=100; prev_ac=$(cat $A/online 2>/dev/null)
while :; do
  c=$(cat $B/capacity 2>/dev/null || echo 100); ac=$(cat $A/online 2>/dev/null || echo 1)
  if [ "$ac" != "$prev_ac" ]; then            # підключили/відключили зарядку
    if [ "$ac" = 1 ]; then notify-send -a osd -u low -t 1500 -h string:x-canonical-private-synchronous:osd -i battery-full-charging-symbolic "Зарядка підключена" "$c%"
    else notify-send -a osd -u low -t 1500 -h string:x-canonical-private-synchronous:osd -i battery-symbolic "Від батареї" "$c%"; fi
    prev_ac=$ac; warned=100
  fi
  if [ "$ac" = 0 ]; then
    if   [ "$c" -le 3 ]; then notify-send -a Батарея -u critical -i battery-empty-symbolic "Батарея розряджена" "Перехід у сон…"; sleep 5
                              [ "$(cat $A/online)" = 0 ] && systemctl suspend
    elif [ "$c" -le 5 ]  && [ "$warned" -gt 5 ];  then notify-send -a Батарея -u critical -i battery-caution-symbolic "Критичний заряд: $c%" "Терміново підключи зарядку"; warned=5
    elif [ "$c" -le 15 ] && [ "$warned" -gt 15 ]; then notify-send -a Батарея -u normal -i battery-low-symbolic "Низький заряд: $c%" "Підключи зарядку"; warned=15
    fi
  fi
  sleep 30
done
