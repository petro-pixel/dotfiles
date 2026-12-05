#!/usr/bin/env bash
# Перемикач оболонки: waybar+swaync+swayosd ↔ quickshell (панель, сповіщення, OSD, меню, блокування) (тест переходу, див. ~/.config/quickshell/PLAN.md)
#   shell.sh start              — запустити те, що записано в shell.conf (з autostart.lua)
#   shell.sh quickshell|waybar  — перемкнутися й запам'ятати
#   shell.sh toggle | status
# Страховка: якщо quickshell падає 3 рази за хвилину — повертається waybar.
CONF="$HOME/.config/hypr/shell.conf"
QS="$HOME/.local/bin/qs"
RT="${XDG_RUNTIME_DIR:-/tmp}"
SUP_PID="$RT/shell-supervisor.pid"

current() { cat "$CONF" 2>/dev/null || echo waybar; }
FLAG="$HOME/.config/hypr/.quickshell-active"   # для systemd: swaync.service не стартує, поки він є

# старий набір: waybar + swaync (або mako) + swayosd
stop_waybar() {
  pkill -x waybar 2>/dev/null
  systemctl --user stop swaync.service 2>/dev/null; pkill -x mako 2>/dev/null
  pkill -x swayosd-server 2>/dev/null
}
start_waybar() {
  rm -f "$FLAG"
  systemctl --user start swaync.service 2>/dev/null || { pgrep -x mako >/dev/null || setsid -f mako; }
  command -v swayosd-server >/dev/null && { pgrep -x swayosd-server >/dev/null || setsid -f swayosd-server >/dev/null 2>&1; }
  pgrep -x waybar >/dev/null || setsid -f waybar -c "$HOME/.config/waybar/hyprland.jsonc" \
    -s "$HOME/.config/waybar/hyprland.css" >/dev/null 2>&1
}
stop_qs() {
  [ -f "$SUP_PID" ] && kill "$(cat "$SUP_PID")" 2>/dev/null; rm -f "$SUP_PID"
  "$QS" kill >/dev/null 2>&1
}
supervise() {   # тримає quickshell живим; 3 падіння за 60 с → waybar
  echo $$ > "$SUP_PID"
  trap 'exit 0' TERM
  local fails=() t
  while :; do
    "$QS" -n >/dev/null 2>&1   # -n: без власного перезапуску, перезапускаємо самі
    [ "$(current)" = quickshell ] || exit 0
    t=$(date +%s); fails+=("$t")
    fails=($(for f in "${fails[@]}"; do [ $((t - f)) -lt 60 ] && echo "$f"; done))
    if [ ${#fails[@]} -ge 3 ]; then
      echo waybar > "$CONF"; rm -f "$SUP_PID"; start_waybar
      notify-send -a "Оболонка" -u critical -i dialog-warning "Quickshell падає" \
        "Повернено waybar. Журнал: qs log  (або ~/.cache/quickshell/crashes)"
      exit 1
    fi
    sleep 1
  done
}
start_qs() {
  touch "$FLAG"
  [ -f "$SUP_PID" ] && kill -0 "$(cat "$SUP_PID")" 2>/dev/null && return
  setsid -f "$0" supervise >/dev/null 2>&1
}

case "${1:-status}" in
  start)      if [ "$(current)" = quickshell ]; then stop_waybar; start_qs; else start_waybar; fi ;;
  quickshell) echo quickshell > "$CONF"; stop_waybar; start_qs ;;
  waybar)     echo waybar > "$CONF"; stop_qs; start_waybar ;;
  toggle)     [ "$(current)" = quickshell ] && "$0" waybar || "$0" quickshell ;;
  status)     current ;;
  supervise)  supervise ;;
  *) echo "Використання: $0 start|quickshell|waybar|toggle|status" >&2; exit 1 ;;
esac
