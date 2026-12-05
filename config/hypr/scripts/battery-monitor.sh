#!/bin/sh
# Стежить за батареєю: 15% — попередження, 5% — критично, 3% — сон (лише коли не на зарядці)
B=/sys/class/power_supply/BAT0; A=/sys/class/power_supply/ADP0
warned=100; prev_ac=$(cat $A/online 2>/dev/null)
GM="${XDG_RUNTIME_DIR:-/tmp}/hypr-gamemode"

# Профіль живлення від зарядки (power-auto.conf). Під час ігрового режиму лише запам'ятовує
# профіль, який gamemode.sh поверне після виходу з гри.
apply() {
  AUTO=0; BAT_PROFILE=power-saver; AC_PROFILE=performance
  . "$HOME/.config/hypr/power-auto.conf" 2>/dev/null
  [ "$AUTO" = 1 ] || return 0
  [ "$1" = 1 ] && p=$AC_PROFILE || p=$BAT_PROFILE
  if [ -f "$GM" ]; then echo "$p" > "$GM"
  else
    powerprofilesctl set "$p" 2>/dev/null
    [ "$2" = start ] || hyprctl reload >/dev/null     # conf/power.lua: розмиття від батареї
    pkill -RTMIN+8 -x waybar
  fi
}
apply "$prev_ac" start
while :; do
  c=$(cat $B/capacity 2>/dev/null || echo 100); ac=$(cat $A/online 2>/dev/null || echo 1)
  if [ "$ac" != "$prev_ac" ]; then            # підключили/відключили зарядку
    if [ "$ac" = 1 ]; then "$HOME/.config/hypr/scripts/sound.sh" plug & "$HOME/.config/hypr/scripts/osd.sh" "Зарядка підключена · $c%" battery-full-charging-symbolic
    else "$HOME/.config/hypr/scripts/sound.sh" unplug & "$HOME/.config/hypr/scripts/osd.sh" "Від батареї · $c%" battery-symbolic; fi
    apply "$ac"
    prev_ac=$ac; warned=100
  fi
  if [ "$ac" = 0 ]; then
    if   [ "$c" -le 3 ]; then notify-send -a Батарея -u critical -i battery-empty-symbolic "Батарея розряджена" "Перехід у сон…"; sleep 5
                              [ "$(cat $A/online)" = 0 ] && systemctl suspend
    elif [ "$c" -le 5 ]  && [ "$warned" -gt 5 ];  then "$HOME/.config/hypr/scripts/sound.sh" battery \& notify-send -a Батарея -u critical -i battery-caution-symbolic "Критичний заряд: $c%" "Терміново підключи зарядку"; warned=5
    elif [ "$c" -le 15 ] && [ "$warned" -gt 15 ]; then "$HOME/.config/hypr/scripts/sound.sh" battery \& notify-send -a Батарея -u normal -i battery-low-symbolic "Низький заряд: $c%" "Підключи зарядку"; warned=15
    fi
  fi
  sleep 30
done
