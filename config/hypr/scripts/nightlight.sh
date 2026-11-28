#!/usr/bin/env bash
# Нічний режим через hyprsunset. toggle | status | active | auto | on | off
TEMP=4000
STATE="${XDG_RUNTIME_DIR:-/tmp}/nightlight"

is_on() { [ "$(cat "$STATE" 2>/dev/null)" = "on" ] && pgrep -x hyprsunset >/dev/null; }

ensure_daemon() {
  pgrep -x hyprsunset >/dev/null && return 0
  command -v hyprsunset >/dev/null || return 1
  setsid hyprsunset </dev/null >/dev/null 2>&1 &
  for _ in $(seq 1 20); do
    sleep 0.15
    pgrep -x hyprsunset >/dev/null && { sleep 0.3; return 0; }
  done
  return 1
}

osd() {
  notify-send -a osd -u low -t 1500 -h string:x-canonical-private-synchronous:osd \
    -i night-light-symbolic "$1" 2>/dev/null
}
refresh() { pkill -RTMIN+10 -x waybar 2>/dev/null; }

turn_on() {
  ensure_daemon || { osd "hyprsunset недоступний"; return 1; }
  hyprctl hyprsunset temperature "$TEMP" >/dev/null 2>&1
  echo on > "$STATE"
}
turn_off() {
  if pgrep -x hyprsunset >/dev/null; then
    hyprctl hyprsunset identity >/dev/null 2>&1
    pkill -x hyprsunset        # при виході hyprsunset повертає звичайні кольори
  fi
  echo off > "$STATE"
}

case "${1:-status}" in
  toggle)
    if is_on; then turn_off && osd "Нічний режим вимкнено"
    else turn_on && osd "Нічний режим увімкнено"; fi
    refresh ;;
  on)  turn_on && osd "Нічний режим увімкнено"; refresh ;;
  off) turn_off && osd "Нічний режим вимкнено"; refresh ;;
  auto)
    h=$((10#$(date +%H)))
    if [ "$h" -ge 20 ] || [ "$h" -lt 7 ]; then turn_on; else ensure_daemon; echo off > "$STATE"; fi
    refresh ;;
  active) is_on && echo true || echo false ;;
  status)
    if is_on; then
      printf '{"text":"󰖔","class":"on","tooltip":"Нічний режим: увімкнено (%sK)"}\n' "$TEMP"
    else
      printf '{"text":"󰖨","class":"off","tooltip":"Нічний режим: вимкнено"}\n'
    fi ;;
  *) echo "Використання: $0 toggle|on|off|auto|active|status" >&2; exit 1 ;;
esac
