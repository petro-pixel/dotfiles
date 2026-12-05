#!/bin/sh
# Телефон через KDE Connect: phone.sh status (JSON для Waybar) | menu | mirror (екран через scrcpy)
command -v kdeconnect-cli >/dev/null || { [ "$1" = status ] && echo '{"text":""}' || notify-send -a Телефон "KDE Connect не встановлено" "sudo apt install kdeconnect"; exit 0; }

B=org.kde.kdeconnect; D=/modules/kdeconnect/devices
dev()  { kdeconnect-cli -a --id-only 2>/dev/null | head -1; }          # перший доступний спарений
prop() { busctl --user get-property $B "$D/$1$2" "$B.device$3" "$4" 2>/dev/null | cut -d' ' -f2- | sed 's/^"//; s/"$//'; }
ispaired() { [ "$(prop "$1" "" "" isPaired)" = true ]; }
paired_ids() { kdeconnect-cli -l --id-only 2>/dev/null | while read -r i; do ispaired "$i" && echo "$i"; done; }
nids() { busctl --user call $B "$D/$1/notifications" $B.device.notifications activeNotifications 2>/dev/null | cut -d' ' -f3- | tr -d '"'; }
note() { notify-send -a Телефон -i smartphone "$@"; }
esc()  { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/\\/\\\\/g; s/"/\\"/g'; }
# смужка 5 сегментів: bar <0..100>
bar()  { f=$(( ($1 + 10) / 20 )); i=0; s=""; while [ $i -lt 5 ]; do [ $i -lt $f ] && s="$s▰" || s="$s▱"; i=$((i+1)); done; printf '%s' "$s"; }
batt_icon() { set -- $1 $2; [ "$2" = true ] && { echo 󰂄; return; }; set -- 󰁺 󰁻 󰁼 󰁽 󰁾 󰁿 󰂀 󰂁 󰂂 󰁹 "$1"; eval "n=\${11}"; k=$(( n / 10 )); [ $k -gt 9 ] && k=9; [ $k -lt 0 ] && k=0; eval "echo \${$((k+1))}"; }
sig_icon()  { case "$1" in 0) echo 󰢿;; 1) echo 󰢼;; 2) echo 󰢽;; *) echo 󰢾;; esac; }

# Екран телефона на ПК (scrcpy через adb): USB, або Wi‑Fi (adb connect IP:5555 — IP бере з KDE Connect).
# Після першого підключення кабелем вмикаємо adb по Wi‑Fi (діє до перезавантаження телефона).
adb_serial() { # телефон для scrcpy: кабель або Wi‑Fi (adb tcpip 5555)
  command -v scrcpy >/dev/null || { note "scrcpy не встановлено" "sudo apt install scrcpy"; return 1; }
  adb start-server >/dev/null 2>&1
  serial=$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')
  if [ -z "$serial" ]; then
    id=$(dev); ip=""
    [ -n "$id" ] && ip=$(prop "$id" "" "" reachableAddresses | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | head -1)
    if [ -n "$ip" ] && timeout 6 adb connect "$ip:5555" 2>/dev/null | grep -q "connected to"; then serial="$ip:5555"; fi
  fi
  if [ -z "$serial" ]; then
    note -i dialog-information "Підключи телефон кабелем" "Один раз: на телефоні увімкни «Параметри розробника → Налагодження по USB», під'єднай кабель і дозволь доступ. Далі працюватиме й по Wi‑Fi."
    return 1
  fi
}
scrcpy_failed() {
  adb devices | grep -q "unauthorized" && note "Дозволь налагодження на телефоні" "Підтверди запит «Дозволити налагодження по USB?» і спробуй ще раз" \
    || note "Не вдалося підключитися до телефона" "${1:-Перевір, чи увімкнене налагодження по USB}"
}

mirror() {
  adb_serial || return
  scrcpy -s "$serial" --window-title "Телефон" --stay-awake --no-audio-playback --max-size 1000 >/dev/null 2>&1 &
  sp=$!
  sleep 4
  if ! kill -0 $sp 2>/dev/null; then scrcpy_failed; return; fi
  case "$serial" in *:*) ;; *) wait $sp; adb -s "$serial" tcpip 5555 >/dev/null 2>&1 ;; esac
}

# Телефон як вебкамера: scrcpy → віртуальна камера v4l2loopback («Камера телефона»)
CAMPID="${XDG_RUNTIME_DIR:-/tmp}/phonecam.pid"
cam_dev() {
  for d in /sys/devices/virtual/video4linux/video*; do
    [ -e "$d/name" ] && grep -q "Камера телефона\|Phone Camera\|Dummy video device" "$d/name" && { echo "/dev/$(basename "$d")"; return; }
  done
}
webcam() {
  if [ -f "$CAMPID" ] && kill -0 "$(cat "$CAMPID")" 2>/dev/null; then
    kill "$(cat "$CAMPID")"; rm -f "$CAMPID"; note -i camera-web "Вебкамеру з телефона вимкнено"; return
  fi
  dev=$(cam_dev)
  if [ -z "$dev" ]; then   # завантажити модуль віртуальної камери (запитає пароль)
    pkexec /usr/sbin/modprobe v4l2loopback video_nr=10 card_label="Камера телефона" exclusive_caps=1 || {
      note "Немає віртуальної камери" "Модуль v4l2loopback не завантажився"; return; }
    sleep 1; dev=$(cam_dev)
    [ -z "$dev" ] && { note "Немає віртуальної камери" "Не знайдено пристрій v4l2loopback"; return; }
  fi
  facing=$(printf '󰄀   Задня камера\n󰄄   Передня камера (селфі)' | fuzzel --dmenu --prompt '󰄀  ' --lines 2 --width 36) || return
  case "$facing" in *Передня*) f=front ;; *) f=back ;; esac
  adb_serial || return
  scrcpy -s "$serial" --video-source=camera --camera-facing=$f --camera-ar=16:9 --max-size=1280 --camera-fps=30 \
    --v4l2-sink="$dev" --no-window --no-audio --stay-awake >/dev/null 2>&1 &
  echo $! > "$CAMPID"
  sleep 4
  if ! kill -0 "$(cat "$CAMPID")" 2>/dev/null; then rm -f "$CAMPID"; scrcpy_failed "Камера телефона не запустилася (потрібен Android 12+)"; return; fi
  note -i camera-web "Телефон працює як вебкамера" "У Discord/Telegram оберіть камеру «Камера телефона». Вимкнути — у меню телефона."
}

case "$1" in
  mirror) mirror; exit 0 ;;
  webcam) webcam; exit 0 ;;
  status)
    id=$(dev)
    if [ -z "$id" ]; then
      if [ -n "$(paired_ids | head -1)" ]; then st="Не в мережі"; hint="Телефон і ПК мають бути в одній Wi-Fi"
      else st="Не спарено"; hint="Клік — спарувати телефон"; fi
      printf '{"text":"<span font='"'"'JetBrainsMono Nerd Font Propo 15'"'"'>󰥐</span>","class":"off","tooltip":"<b>󰄜  Телефон</b>\\n<span alpha=\\"70%%\\">%s · %s</span>"}\n' "$st" "$hint"
      exit 0
    fi
    name=$(esc "$(prop "$id" "" "" name)")
    pct=$(prop "$id" /battery .battery charge); chg=$(prop "$id" /battery .battery isCharging)
    net=$(prop "$id" /connectivity_report .connectivity_report cellularNetworkType)
    sig=$(prop "$id" /connectivity_report .connectivity_report cellularNetworkStrength)
    ip=$(prop "$id" "" "" reachableAddresses | awk '{print $2}' | tr -d '"')
    nn=$(nids "$id" | wc -w)

    ic() { printf "<span font='JetBrainsMono Nerd Font Propo 15'>%s</span>" "$1"; }
    text=$(ic 󰄜)
    [ "$chg" = true ] && text=$(ic 󰢟)
    [ -n "$pct" ] && text="$text $pct%"
    [ "$nn" -gt 0 ] && text="$text  $(ic 󰂚) $nn"

    cls=ok
    [ "$chg" = true ] && cls=charging
    [ -n "$pct" ] && [ "$chg" != true ] && { [ "$pct" -le 10 ] && cls=critical || { [ "$pct" -le 20 ] && cls=low; }; }

    tt="<b>󰄜  $name</b>"
    [ -n "$pct" ] && tt="$tt\\n$(batt_icon "$pct" "$chg")  $(bar "$pct")  <b>$pct%</b>$([ "$chg" = true ] && echo '  <span alpha=\"70%\">заряджається</span>')"
    [ -n "$net" ] && [ "$net" != Unknown ] && tt="$tt\\n$(sig_icon "$sig")  $(bar $(( ${sig:-0} * 25 )))  $net"
    [ "$nn" -gt 0 ] && tt="$tt\\n󰂚  Сповіщень: $nn"
    tt="$tt\\n<span alpha=\\\"60%\\\">󰖩  $ip · ЛКМ — меню · ПКМ — KDE Connect</span>"
    printf '{"text":"%s","class":"%s","tooltip":"%s"}\n' "$text" "$cls" "$tt" ;;

  menu|"")
    id=$(dev)
    if [ -z "$id" ]; then
      kdeconnect-cli --refresh >/dev/null 2>&1
      un=$(kdeconnect-cli -l --id-name-only 2>/dev/null | while read -r i n; do ispaired "$i" || printf '󰌷   Спарувати  ·  %s\\n' "$n"; done)
      pick=$(printf "${un}󰑐   Шукати пристрої знову\n󰒓   Відкрити KDE Connect" | fuzzel --dmenu --prompt '󰥐  Телефон не підключено   ' --lines 4 --width 48) || exit 0
      case "$pick" in
        *Спарувати*)
          n=${pick#*·  }; i=$(kdeconnect-cli -l --id-name-only | awk -v n="$n" '{id=$1; $1=""; sub(/^ /,""); if ($0==n) print id}')
          kdeconnect-cli -d "$i" --pair && note "Запит на спарювання надіслано" "Підтвердь на телефоні ($n)" ;;
        *Шукати*) kdeconnect-cli --refresh; sleep 3; note "KDE Connect" "$(kdeconnect-cli -l 2>&1 | head -5)" ;;
        *) kdeconnect-app & ;;
      esac
      exit 0
    fi
    name=$(prop "$id" "" "" name)
    pct=$(prop "$id" /battery .battery charge); chg=$(prop "$id" /battery .battery isCharging)
    ids=$(nids "$id"); nn=$(echo $ids | wc -w)
    head="󰄜  ${name:-Телефон}${pct:+  ·  $(batt_icon "$pct" "$chg") $pct%}   "

    items="󰂞   Знайти телефон\n󰈔   Надіслати файли\n󰅍   Надіслати буфер обміну"
    [ "$nn" -gt 0 ] && items="$items\n󰂚   Сповіщення  ($nn)"
    cam='󰖠   Телефон як вебкамера'
    [ -f "$CAMPID" ] && kill -0 "$(cat "$CAMPID")" 2>/dev/null && cam='󰖠   Вимкнути вебкамеру з телефона'
    items="$items\n󰍹   Екран телефона на ПК\n$cam\n󱂬   Телефон як пульт\n󰍦   Повідомлення SMS\n󰄀   Фото з камери телефона\n󰒓   Відкрити KDE Connect"
    pick=$(printf "$items" | fuzzel --dmenu --prompt "$head" --lines $(printf "$items" | wc -l | awk '{print $1+1}') --width 48) || exit 0
    case "$pick" in
      *Знайти*)  kdeconnect-cli -d "$id" --ring ;;
      *файли*)
        files=$(zenity --file-selection --multiple --separator='\n' --title='Надіслати на телефон' 2>/dev/null) || exit 0
        printf '%b\n' "$files" | while IFS= read -r f; do [ -n "$f" ] && kdeconnect-cli -d "$id" --share "$f"; done
        note "Надіслано на ${name:-телефон}" "$(printf '%b\n' "$files" | wc -l) файл(ів)" ;;
      *буфер*)
        t=$(wl-paste --no-newline 2>/dev/null)
        [ -z "$t" ] && { note "Буфер обміну порожній"; exit 0; }
        kdeconnect-cli -d "$id" --share-text "$t" && note "Буфер надіслано на ${name:-телефон}" ;;
      *Сповіщення*)
        list=""; for n in $ids; do
          o="$D/$id/notifications/$n"
          a=$(busctl --user get-property $B "$o" $B.device.notifications.notification appName 2>/dev/null | cut -d' ' -f2- | tr -d '"')
          t=$(busctl --user get-property $B "$o" $B.device.notifications.notification title 2>/dev/null | cut -d' ' -f2- | tr -d '"')
          x=$(busctl --user get-property $B "$o" $B.device.notifications.notification text 2>/dev/null | cut -d' ' -f2- | tr -d '"')
          list="$list${a:-?}  ·  ${t}${x:+ — $x}\n"
        done
        printf "$list" | fuzzel --dmenu --prompt "󰂚  Сповіщення телефону   " --lines 8 --width 60 >/dev/null ;;
      *Екран*)   mirror ;;
      *вебкамер*) webcam ;;
      *пульт*)
        note -i phone "Телефон як пульт" "У KDE Connect на телефоні: «Запуск команд» — кнопки керування ПК (гучність, пауза, скріншот, кліп, блокування…), «Мультимедіа» — плеєр, «Слайди» — презентації." ;;
      *SMS*)     kdeconnect-sms & ;;
      *Фото*)
        dir="$(xdg-user-dir PICTURES)/Телефон"; mkdir -p "$dir"; f="$dir/$(date +%F_%H-%M-%S).jpg"
        kdeconnect-cli -d "$id" --photo "$f" && note "Фото з телефона" "$f" ;;
      *)         kdeconnect-app & ;;
    esac ;;
esac
