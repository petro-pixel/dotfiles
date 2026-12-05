#!/bin/sh
# Керування сповіщеннями незалежно від оболонки (Quickshell або swaync/mako).
#   notif.sh toggle|open|close|close-popups|clear|dnd-on|dnd-off|dnd-toggle|dnd-get
QS="$HOME/.local/bin/qs"
qs_on() { [ "$(cat "$HOME/.config/hypr/shell.conf" 2>/dev/null)" = quickshell ]; }
q() { timeout 2 "$QS" ipc call notifs "$@"; }
sw() { pgrep -x swaync >/dev/null && timeout 2 swaync-client "$@"; }
case "$1" in
  toggle)       qs_on && q toggle      || sw -t -sw ;;
  open)         qs_on && q open        || sw -op -sw ;;
  close)        qs_on && q close       || sw -cp ;;
  close-popups) qs_on && q closePopups || sw -C ;;
  clear)        qs_on && q clear       || sw -C ;;
  dnd-on)       qs_on && q dndOn       || sw -dn >/dev/null || makoctl mode -a do-not-disturb ;;
  dnd-off)      qs_on && q dndOff      || sw -df >/dev/null || makoctl mode -r do-not-disturb ;;
  dnd-toggle)   qs_on && q dndToggle   || sw -d >/dev/null ;;
  dnd-get)      if qs_on; then q dndGet; else sw -D || echo false; fi ;;
  *) echo "Використання: $0 toggle|open|close|close-popups|clear|dnd-on|dnd-off|dnd-toggle|dnd-get" >&2; exit 1 ;;
esac
