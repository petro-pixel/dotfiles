#!/bin/sh
# Історія буфера обміну (Win+V): текст і картинки з мініатюрами (cliphist + fuzzel).
# Вибране копіюється знову; картинки показуються як іконки рядків.
T="${XDG_RUNTIME_DIR:-/tmp}/cliphist-thumbs"; mkdir -p "$T"
sel=$(cliphist list | head -n 300 | while IFS= read -r line; do
  case "$line" in
    *"[[ binary data "*" png "*|*"[[ binary data "*" jpg "*|*"[[ binary data "*" jpeg "*|*"[[ binary data "*" webp "*|*"[[ binary data "*" bmp "*)
      id=${line%%	*}; img="$T/$id.png"
      [ -s "$img" ] || printf '%s\n' "$line" | cliphist decode | magick - -thumbnail 96x96 "$img" 2>/dev/null
      info=$(printf '%s' "$line" | sed -E 's/.*binary data ([0-9.]+ [KMG]?i?B) ([a-z]+) ([0-9]+x[0-9]+).*/Зображення \3 · \2 · \1/')
      if [ -s "$img" ]; then printf '%s\t%s\0icon\037%s\n' "$id" "$info" "$img"
      else printf '%s\t%s\n' "$id" "$info"; fi ;;
    *) printf '%s\n' "$line" ;;
  esac
done | fuzzel --dmenu --prompt '󰅍  ' --with-nth 2 --accept-nth 1 --width 60 --lines 12) || exit 0
[ -n "$sel" ] && printf '%s\t\n' "$sel" | cliphist decode | wl-copy
