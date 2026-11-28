#!/bin/sh
# Контролер: gamepad.sh status (JSON для Waybar) | menu
dev() { upower -e | grep -iE 'gaming_input|gamepad|controller|joystick' | head -1; }
case "$1" in
  status)
    d=$(dev)
    if [ -z "$d" ]; then
      js=$(ls /dev/input/js* 2>/dev/null | head -1)
      if [ -n "$js" ]; then
        n=$(ls /dev/input/js* | wc -l)
        name=$(cat /sys/class/input/$(basename $js)/device/name 2>/dev/null | sed 's/"//g')
        extra=""; [ "$n" -gt 1 ] && extra=" (+$((n-1)))"
        printf '{"text":"󰊴%s","class":"wired","tooltip":"%s\\nБез даних про батарею (дротовий або 2.4G-приймач)\\nКлік — налаштування контролера"}\n' "$extra" "${name:-Контролер}"
      else echo '{"text":""}'; fi
      exit 0
    fi
    info=$(upower -i "$d"); model=$(echo "$info" | awk -F': *' '/model:/{print $2; exit}')
    pct=$(echo "$info" | awk -F': *' '/percentage:/{print $2; exit}' | tr -d '%' | cut -d. -f1)
    cls=ok; [ -n "$pct" ] && [ "$pct" -le 20 ] && cls=low
    printf '{"text":"󰊴 %s","class":"%s","tooltip":"%s\\nБатарея: %s%%\\nКлік — налаштування контролера"}\n' "${pct:+$pct%}" "$cls" "${model:-Контролер}" "${pct:-?}" ;;
  menu|"")
    items='󰂯  Підключити по Bluetooth\n󰊴  Перевірити кнопки й стіки (jstest-gtk)\n󰓓  Steam Big Picture\n󰌌  Налаштування Steam Input'
    command -v dualsensectl >/dev/null && items="$items\n󰊴  DualSense: батарея / підсвітка / вимкнути"
    pick=$(printf "$items" | fuzzel --dmenu --prompt '󰊴  ' --lines 5 --width 46) || exit 0
    case "$pick" in
      *Bluetooth*)  blueman-manager || "$HOME/.config/hypr/scripts/settings.sh" bluetooth ;;
      *jstest*)     command -v jstest-gtk >/dev/null && jstest-gtk || notify-send -a Контролер "Встанови jstest-gtk" "sudo apt install jstest-gtk" ;;
      *Big*)        steam steam://open/bigpicture ;;
      *Input*)      steam steam://open/settings/controller ;;
      *DualSense*)
        a=$(printf 'Батарея\nПідсвітка: фіолетова\nПідсвітка: вимкнути\nВимкнути контролер' | fuzzel --dmenu --prompt 'DualSense  ' --lines 4) || exit 0
        case "$a" in
          Батарея)       notify-send -a Контролер "DualSense" "$(dualsensectl battery 2>&1)" ;;
          *фіолетова*)   dualsensectl lightbar 160 80 255 255 ;;
          *вимкнути)     dualsensectl lightbar off ;;
          Вимкнути*)     dualsensectl power-off ;;
        esac ;;
    esac ;;
esac
