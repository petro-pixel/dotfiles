#!/bin/sh
# Рядки для hyprlock: status.sh date|greeting|battery|phone|title|artist|controls|art
case "$1" in
  date)   # «Субота, 28 листопада»
    set -- січня лютого березня квітня травня червня липня серпня вересня жовтня листопада грудня
    eval m=\${$(date +%-m)}
    d=$(LC_TIME=uk_UA.UTF-8 date +%A | sed 's/^./\U&/'); echo "$d, $(date +%-d) $m" ;;
  greeting)
    h=$(date +%H)
    if   [ $h -lt 6 ];  then g="Доброї ночі"
    elif [ $h -lt 12 ]; then g="Доброго ранку"
    elif [ $h -lt 18 ]; then g="Доброго дня"
    else                     g="Доброго вечора"; fi
    n=$(getent passwd "$USER" | cut -d: -f5 | cut -d, -f1); echo "$g, ${n:-$USER}" ;;
  battery)
    b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1); [ -n "$b" ] || exit 0
    c=$(cat $b/capacity); s=$(cat $b/status)
    if [ "$s" = Charging ]; then i="󰂄"
    elif [ $c -ge 90 ]; then i="󰁹"; elif [ $c -ge 60 ]; then i="󰂀"
    elif [ $c -ge 30 ]; then i="󰁾"; elif [ $c -ge 15 ]; then i="󰁻"; else i="󰂃"; fi
    echo "$i  $c%" ;;
  phone)   # «󰄜 87%   󰂚 3» — телефон через KDE Connect (лише кількість сповіщень, без тексту)
    command -v kdeconnect-cli >/dev/null || exit 0
    id=$(kdeconnect-cli -a --id-only 2>/dev/null | head -1); [ -n "$id" ] || exit 0
    B=org.kde.kdeconnect; D=/modules/kdeconnect/devices/$id
    pct=$(busctl --user get-property $B $D/battery $B.device.battery charge 2>/dev/null | cut -d' ' -f2)
    chg=$(busctl --user get-property $B $D/battery $B.device.battery isCharging 2>/dev/null | cut -d' ' -f2)
    n=$(busctl --user call $B $D/notifications $B.device.notifications activeNotifications 2>/dev/null | cut -d' ' -f2)
    out="󰄜"; [ -n "$pct" ] && [ "$pct" -ge 0 ] 2>/dev/null && out="$out  $pct%"; [ "$chg" = true ] && out="$out 󱐋"
    [ -n "$n" ] && [ "$n" -gt 0 ] 2>/dev/null && out="$out     󰂚  $n"
    echo "$out" ;;
  media|title)   # назва (без « - YouTube» та номерів на кшталт «(7618)»)
    command -v playerctl >/dev/null || exit 0
    st=$(playerctl status 2>/dev/null); [ "$st" = Playing ] || [ "$st" = Paused ] || exit 0
    playerctl metadata --format '{{title}}' 2>/dev/null | sed -E 's/ - YouTube$//; s/^\([0-9]+\) //' | cut -c1-55 ;;
  artist)
    st=$(playerctl status 2>/dev/null); [ "$st" = Playing ] || [ "$st" = Paused ] || exit 0
    a=$(playerctl metadata --format '{{artist}}' 2>/dev/null)
    [ -n "$a" ] && echo "$a" | cut -c1-50 || playerctl -l 2>/dev/null | head -1 | sed -E 's/\.instance.*//; s/^chromium$/Браузер/; s/^firefox$/Firefox/; s/^spotify$/Spotify/' ;;
  controls)   # підказка клавіш з поточним станом
    st=$(playerctl status 2>/dev/null)
    case "$st" in Playing) pp="󰏤";; Paused) pp="󰐊";; *) exit 0;; esac
    echo "󰒮   $pp   󰒭      Win+Alt + ←  Пробіл  →" ;;
  art)        # шлях до квадратної обкладинки (або прозорої заглушки)
    D="${XDG_RUNTIME_DIR:-/tmp}/hyprlock-media"; mkdir -p "$D"
    [ -f "$D/none.png" ] || magick -size 2x2 xc:none "$D/none.png"
    st=$(playerctl status 2>/dev/null)
    if [ "$st" != Playing ] && [ "$st" != Paused ]; then echo "$D/none.png"; exit 0; fi
    url=$(playerctl metadata mpris:artUrl 2>/dev/null)
    [ -n "$url" ] || { echo "$D/none.png"; exit 0; }
    key=$(printf %s "$url" | md5sum | cut -c1-12); out="$D/$key.png"
    if [ ! -f "$out" ]; then
      case "$url" in
        file://*) src=$(printf %s "${url#file://}" | sed 's/%20/ /g') ;;
        http*)    src="$D/dl"; curl -fsSL --max-time 4 -o "$src" "$url" || src="" ;;
        *)        src="" ;;
      esac
      if [ -n "$src" ] && magick "$src" -resize 256x256^ -gravity center -extent 256x256 "$out" 2>/dev/null; then :; else out="$D/none.png"; fi
    fi
    echo "$out" ;;
esac
