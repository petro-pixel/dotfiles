#!/bin/sh
# Режими живлення: power-profile.sh [status|cycle|menu|set <профіль>]
osd() { notify-send -a osd -u low -t 1500 -h string:x-canonical-private-synchronous:osd -i "$2" "$1"; }
name() { case "$1" in performance) echo "Продуктивність";; balanced) echo "Баланс";; power-saver) echo "Економія";; esac; }
icon() { case "$1" in performance) echo "󰓅";; balanced) echo "󰾅";; power-saver) echo "󰾆";; esac; }
cur=$(powerprofilesctl get)
case "$1" in
  status|"")   # JSON для Waybar
    printf '{"text":"%s","alt":"%s","class":"%s","tooltip":"Режим живлення: %s\\nКлік — змінити, ПКМ — меню"}\n' "$(icon $cur)" "$cur" "$cur" "$(name $cur)" ;;
  cycle)
    case "$cur" in power-saver) n=balanced;; balanced) n=performance;; *) n=power-saver;; esac
    powerprofilesctl set $n && osd "Режим: $(name $n)" power-profile-$n-symbolic
    pkill -RTMIN+8 -x waybar ;;
  set) powerprofilesctl set "$2" && osd "Режим: $(name $2)" power-profile-$2-symbolic; pkill -RTMIN+8 -x waybar ;;
  menu)
    c=$(cat /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode 2>/dev/null)
    [ "$c" = 1 ] && cons="󰂃  Збереження батареї: УВІМК (заряд до ~80%)" || cons="󰂄  Збереження батареї: вимк (повний заряд)"
    pick=$(printf '󰓅  Продуктивність\n󰾅  Баланс\n󰾆  Економія\n%s' "$cons" | fuzzel --dmenu --prompt '󱐋  ' --lines 4 --width 44) || exit 0
    case "$pick" in
      *Продуктивність*) "$0" set performance ;;
      *Баланс*)         "$0" set balanced ;;
      *Економія*)       "$0" set power-saver ;;
      *батареї*)        f=$(ls /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode | head -1)
                        v=$([ "$c" = 1 ] && echo 0 || echo 1)
                        pkexec sh -c "echo $v > $f" && osd "Збереження батареї: $([ $v = 1 ] && echo увімкнено || echo вимкнено)" battery-symbolic ;;
    esac ;;
esac
