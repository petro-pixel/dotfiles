#!/bin/sh
# Клавіша Copilot: швидке меню дій. Повторне натискання закриває меню.
pkill -x fuzzel && exit 0
S="$HOME/.config/hypr/scripts"
shots="$(xdg-user-dir PICTURES)/Скріншоти"; mkdir -p "$shots"
note() { notify-send -a "Швидкі дії" "$@"; }

rec='󰑋   Записати область екрана'
"$S/record.sh" active 2>/dev/null | grep -q true && rec='󰓛   Зупинити запис'
games=''; [ -f "${XDG_RUNTIME_DIR:-/tmp}/hypr-gamemode" ] && games='
󰊗   Ігровий центр'   # лише в ігровому режимі

items="󰹑   Скріншот області → буфер
󰄀   Скріншот усього екрана → файл
$rec
󰊄   Розпізнати текст з екрана
󰈊   Піпетка кольору
󰅍   Історія буфера обміну
󰄜   Надіслати буфер на телефон
󰎈   Soundpad — звуки в мікрофон$games
󰏫   Дошка: малювання, таймер, презентація
󰸉   Шпалери й тема
󰒓   Налаштування"

pick=$(printf '%s\n' "$items" | fuzzel --dmenu --prompt '󰘳  ' --placeholder 'Швидкі дії…' --lines 12 --width 40) || exit 0
sleep 0.15   # дати fuzzel сховатися, щоб не потрапив на знімок
case "$pick" in
  *"області → буфер"*) grim -g "$(slurp -d)" - | wl-copy && { "$S/sound.sh" shot & } && note -i image-x-generic "Скріншот" "Скопійовано в буфер" ;;
  *"усього екрана"*)   f="$shots/$(date +%F_%H-%M-%S).png"; grim "$f" && wl-copy < "$f" && { "$S/sound.sh" shot & } && note -i image-x-generic "Скріншот" "$f" ;;
  *"Зупинити запис"*)  "$S/record.sh" stop ;;
  *"Записати"*)        "$S/record.sh" region ;;
  *"Розпізнати"*)
    if ! command -v tesseract >/dev/null; then
      note -i dialog-warning "Немає tesseract" "sudo apt install tesseract-ocr tesseract-ocr-ukr"; exit 0
    fi
    langs=eng; tesseract --list-langs 2>/dev/null | grep -qx ukr && langs=ukr+eng
    t=$(grim -g "$(slurp -d)" - | tesseract - - -l "$langs" 2>/dev/null | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')
    [ -n "$t" ] && printf '%s' "$t" | wl-copy && note -i edit-copy "Текст скопійовано" "$(printf '%s' "$t" | head -c 200)" \
      || note -i dialog-warning "Текст не знайдено" ;;
  *"Піпетка"*)  c=$(hyprpicker -a -n) && [ -n "$c" ] && note -i color-select "Колір скопійовано" "$c" ;;
  *"Історія"*)  "$HOME/.config/hypr/scripts/clipboard.sh" ;;
  *"телефон"*)
    id=$(kdeconnect-cli -a --id-only 2>/dev/null | head -1)
    [ -z "$id" ] && { note -i phone "Телефон не підключено"; exit 0; }
    t=$(wl-paste --no-newline 2>/dev/null); [ -z "$t" ] && { note "Буфер обміну порожній"; exit 0; }
    kdeconnect-cli -d "$id" --share-text "$t" && note -i phone "Надіслано на телефон" ;;
  *"Ігровий центр"*) "$HOME/.config/hypr/gamecenter/gamecenter.py" ;;
  *"Дошка"*)         "$HOME/.config/hypr/board/board.py" menu ;;
  *"Soundpad"*)      "$HOME/.config/hypr/soundpad/soundpad.py" ;;
  *"Шпалери"*)       "$S/wallpaper.sh" ;;
  *"Налаштування"*)  "$HOME/.config/hypr/settings-app/hyprsettings.py" ;;
esac
