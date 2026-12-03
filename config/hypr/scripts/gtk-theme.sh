#!/bin/sh
# Тема Material You для GTK3/GTK4 лише на час сеансу Hyprland: посилання
# ~/.config/gtk-{3,4}.0/gtk.css → ~/.config/hypr/gtk/, при виході з сеансу прибираються.
# Свій gtk.css (не посилання) не чіпає. Вимкнути: прибери рядок з autostart.lua.
C="${XDG_CONFIG_HOME:-$HOME/.config}"; T="$C/hypr/gtk"
link() { mkdir -p "$C/gtk-$1.0"; f="$C/gtk-$1.0/gtk.css"
         if [ ! -e "$f" ] || [ -L "$f" ]; then ln -sfn "$T/gtk$1.css" "$f"; fi; }
unlink_ours() { for v in 3 4; do f="$C/gtk-$v.0/gtk.css"
                  [ -L "$f" ] && case "$(readlink "$f")" in "$T"/*) rm -f "$f" ;; esac; done; }
trap 'unlink_ours; exit 0' EXIT HUP INT TERM
link 3; link 4
# чекати, поки живий Hyprland
while [ -S "${XDG_RUNTIME_DIR}/hypr/${HYPRLAND_INSTANCE_SIGNATURE}/.socket.sock" ]; do sleep 30; done
