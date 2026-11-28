#!/bin/sh
# Меню сесії (Win+Shift+E): wlogout, а за його відсутності — fuzzel
if command -v wlogout >/dev/null 2>&1; then
  pkill -x wlogout && exit 0
  exec wlogout -p layer-shell -b 6 -c 12 -r 12 -T 450 -B 450 -L 200 -R 200
fi

choice=$(printf '🔒  Заблокувати\n🚪  Вийти\n🌙  Сон\n⚡  Режим живлення\n🔄  Перезавантажити\n⏻  Вимкнути' \
  | fuzzel --dmenu --prompt '› ' --lines 6 --width 26)
case "$choice" in
  *Заблокувати*)     loginctl lock-session ;;
  *Вийти*)           hyprctl dispatch 'hl.dsp.exit()' ;;
  *Сон*)             systemctl suspend ;;
  *"Режим живлення"*) @HOME@/.config/hypr/scripts/power-profile.sh menu ;;
  *Перезавантажити*) systemctl reboot ;;
  *Вимкнути*)        systemctl poweroff ;;
esac
