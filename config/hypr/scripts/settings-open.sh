#!/bin/sh
# Відкрити «Налаштування» (на сторінці $1: network, sound, bluetooth, panel…).
# Оболонка Quickshell працює → нове QML-вікно (миттєво, через IPC); інакше (Waybar, qs упав) — стара GTK-програма.
P="${1:-}"
QS="$HOME/.local/bin/qs"
if [ "$(cat "$HOME/.config/hypr/shell.conf" 2>/dev/null)" = quickshell ] &&
   timeout 2 "$QS" ipc call settings open "$P" >/dev/null 2>&1; then
  exit 0
fi
exec "$HOME/.config/hypr/settings-app/hyprsettings.py" $P
