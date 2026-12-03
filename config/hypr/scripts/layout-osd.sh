#!/bin/sh
# Плашка мови при перемиканні розкладки (Caps Lock = мова; справжній Caps — Shift+Caps).
# Слухає події Hyprland (activelayout) і показує назву через osd.sh.
SOCK="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
OSD="$HOME/.config/hypr/scripts/osd.sh"
last=$(hyprctl devices -j | python3 -c "import json,sys;k=[k for k in json.load(sys.stdin)['keyboards'] if k.get('main')];print(k[0]['active_keymap'] if k else '')")
socat -u "UNIX-CONNECT:$SOCK" - | while IFS= read -r line; do
  case "$line" in
    activelayout\>\>*)
      name=${line##*,}
      [ "$name" = "$last" ] && continue        # подія приходить від кожної клавіатури
      last=$name
      case "$name" in
        Ukrainian*) t="Українська" ;;
        English*)   t="English" ;;
        *)          t="$name" ;;
      esac
      "$OSD" "$t" input-keyboard-symbolic &
      ;;
  esac
done
