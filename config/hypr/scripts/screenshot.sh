#!/bin/sh
# Скріншот області в буфер (після закриття панелі SwayNC)
swaync-client -cp >/dev/null 2>&1; sleep 0.4
grim -g "$(slurp -d)" - | wl-copy && notify-send -a Скріншот -i image-x-generic "Скріншот" "Скопійовано в буфер"
