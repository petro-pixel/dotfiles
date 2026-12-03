#!/bin/sh
# Автозміна шпалер разом із темою Material You (налаштування — ~/.config/hypr/wallpaper-auto.conf).
#   interval — випадкові інші шпалери кожні INTERVAL хв
#   daytime  — вдень (7:00–19:00) світліша половина шпалер, увечері темніша; зміна на межі та кожні INTERVAL хв
DIR="$HOME/Зображення/Шпалери"; CONF="$HOME/.config/hypr/wallpaper-auto.conf"
LUMA="${XDG_CACHE_HOME:-$HOME/.cache}/wallpaper-luma.txt"
GM="${XDG_RUNTIME_DIR:-/tmp}/hypr-gamemode"
list() { find "$DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | sort; }
current() { sed -n 's/^ *path *= *//p' "$HOME/.config/hypr/hyprpaper.conf" 2>/dev/null | head -1; }
luma() {   # «яскравість ім'я», кешується
  mkdir -p "$(dirname "$LUMA")"; touch "$LUMA"
  list | while IFS= read -r f; do
    l=$(grep -F "	$f" "$LUMA" | cut -f1)
    [ -n "$l" ] || { l=$(magick "$f" -resize 64x64! -colorspace Gray -format '%[fx:mean*100]' info: 2>/dev/null | cut -d. -f1)
                     printf '%s\t%s\n' "${l:-50}" "$f" >> "$LUMA"; }
    printf '%s\t%s\n' "${l:-50}" "$f"
  done | sort -n
}
pick() {   # pick [day|night]
  cur=$(current)
  case "$1" in
    day)   set=$(luma | awk -F'\t' '{a[NR]=$2} END{for(i=int(NR/2)+1;i<=NR;i++) print a[i]}') ;;
    night) set=$(luma | awk -F'\t' '{a[NR]=$2} END{for(i=1;i<=int((NR+1)/2);i++) print a[i]}') ;;
    *)     set=$(list) ;;
  esac
  printf '%s\n' "$set" | grep -vxF "$cur" | shuf -n1
}
apply() { [ -f "$GM" ] && return 1; [ -n "$1" ] && "$HOME/.config/hypr/scripts/matyou.py" "$1" >/dev/null 2>&1; }

[ "$1" = now ] && { . "$CONF"; h=$(date +%-H); p=""; [ "$MODE" = daytime ] && { [ $h -ge 7 ] && [ $h -lt 19 ] && p=day || p=night; }; apply "$(pick $p)"; exit; }

last=$(date +%s); lastp=""
while :; do
  MODE=off; INTERVAL=60; . "$CONF" 2>/dev/null
  now=$(date +%s); h=$(date +%-H)
  if [ "$MODE" = daytime ]; then
    [ $h -ge 7 ] && [ $h -lt 19 ] && p=day || p=night
    if [ "$p" != "$lastp" ] && [ -n "$lastp" ] || [ $((now - last)) -ge $((INTERVAL * 60)) ]; then
      apply "$(pick $p)" && last=$now
    fi
    lastp=$p
  elif [ "$MODE" = interval ] && [ $((now - last)) -ge $((INTERVAL * 60)) ]; then
    apply "$(pick)" && last=$now
  fi
  [ "$MODE" = off ] && last=$now
  sleep 60
done
