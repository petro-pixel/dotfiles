#!/bin/sh
# Блокування екрана (hypridle lock_cmd, loginctl lock-session).
# ~/.config/hypr/lock-engine: "quickshell" — екран блокування Quickshell (lock/Lock.qml), інакше hyprlock.
# Перш ніж вмикати quickshell: перевірте пароль у тесті  →  qs ipc call lock test  (сам розблокується за 20 с)
QS="$HOME/.local/bin/qs"
if [ "$(cat "$HOME/.config/hypr/lock-engine" 2>/dev/null)" = quickshell ] &&
   [ "$(cat "$HOME/.config/hypr/shell.conf" 2>/dev/null)" = quickshell ]; then
  [ "$(timeout 1 "$QS" ipc call lock isLocked 2>/dev/null)" = true ] && exit 0
  timeout 2 "$QS" ipc call lock lock >/dev/null 2>&1 && exit 0
fi
pidof hyprlock >/dev/null || exec hyprlock
