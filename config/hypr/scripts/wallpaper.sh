#!/bin/sh
# Вибір шпалер (Win+W) → тема Material You перефарбовується під них
dir="$HOME/Зображення/Шпалери"
pick=$(find "$dir" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -printf '%f\n' \
  | sort | fuzzel --dmenu --prompt '󰸉  ' --placeholder 'Шпалери…' --lines 10) || exit 0
[ -n "$pick" ] || exit 0
"$HOME/.config/hypr/scripts/matyou.py" "$dir/$pick" && \
  notify-send -a Тема -i preferences-desktop-wallpaper "Тема оновлена" "$pick"
