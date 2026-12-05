#!/bin/sh
# Команди для телефона (KDE Connect → «Запуск команд»): phone-remote.sh <дія>
S="$HOME/.config/hypr/scripts"
case "$1" in
  vol-up)    "$S/volume.sh" up ;;
  vol-down)  "$S/volume.sh" down ;;
  mute)      "$S/volume.sh" mute 2>/dev/null || wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle ;;
  play)      playerctl play-pause ;;
  next)      playerctl next ;;
  prev)      playerctl previous ;;
  shot)      d="$(xdg-user-dir PICTURES)/Скріншоти"; mkdir -p "$d"; f="$d/$(date +%F_%H-%M-%S).png"
             grim "$f" && { "$S/sound.sh" shot & } && notify-send -a Скріншот -i "$f" "Скріншот з телефона" "$f" ;;
  clip)      "$HOME/.config/hypr/gamecenter/clips.sh" save ;;
  meme)      d="$(xdg-user-dir MUSIC)/Soundpad"
             f=$(ls "$d" | shuf -n1); [ -n "$f" ] && "$HOME/.config/hypr/soundpad/soundpad.py" play "${f%.*}" ;;
  meme-stop) "$HOME/.config/hypr/soundpad/soundpad.py" stop ;;
  gamemode)  "$S/gamemode.sh" toggle ;;
  lock)      pidof hyprlock || hyprlock ;;
  suspend)   systemctl suspend ;;
esac
