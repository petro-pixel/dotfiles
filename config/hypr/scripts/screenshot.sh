#!/bin/sh
# Скріншот області в буфер (після закриття панелі SwayNC)
$HOME/.config/hypr/scripts/notif.sh close >/dev/null 2>&1; sleep 0.4
grim -g "$(slurp -d)" - | wl-copy && { "$HOME/.config/hypr/scripts/sound.sh" shot & } && notify-send -a Скріншот -i image-x-generic "Скріншот" "Скопійовано в буфер"
