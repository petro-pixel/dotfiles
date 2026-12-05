#!/usr/bin/env bash
# Встановлення dotfiles: ./install.sh [--packages] [--fonts]
#   --packages  встановити пакети з packages.txt (sudo apt)
#   --fonts     завантажити JetBrainsMono Nerd Font, Roboto Flex і Material Symbols (Quickshell) у ~/.local/share/fonts
set -euo pipefail
cd "$(dirname "$0")"
REPO=$(pwd); CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
c() { printf '\033[1;35m▸\033[0m %s\n' "$*"; }

for a in "$@"; do
  case "$a" in
    --packages) c "Встановлюю пакети…"; sudo apt install -y $(grep -v '^#' packages.txt | tr '\n' ' ') ;;
    --fonts)
      c "Завантажую JetBrainsMono Nerd Font…"
      tmp=$(mktemp -d); curl -fsSL -o "$tmp/f.zip" https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip
      mkdir -p ~/.local/share/fonts/JetBrainsMonoNF; unzip -oq "$tmp/f.zip" -d ~/.local/share/fonts/JetBrainsMonoNF '*.ttf'; rm -rf "$tmp"
      c "Завантажую Roboto Flex і Material Symbols Rounded (оболонка Quickshell, M3 Expressive)…"
      mkdir -p ~/.local/share/fonts/material3 ~/.local/share/icons/hicolor/scalable/apps
      curl -fsSL -o ~/.local/share/fonts/material3/RobotoFlex.ttf 'https://github.com/google/fonts/raw/main/ofl/robotoflex/RobotoFlex%5BGRAD,opsz,slnt,wdth,wght%5D.ttf'
      curl -fsSL -o ~/.local/share/fonts/material3/MaterialSymbolsRounded.ttf 'https://github.com/google/material-design-icons/raw/master/variablefont/MaterialSymbolsRounded%5BFILL,GRAD,opsz,wght%5D.ttf'
      curl -fsSL https://raw.githubusercontent.com/primer/octicons/main/icons/mark-github-24.svg \
        | sed 's/<path /<path fill="#ffffff" /' > ~/.local/share/icons/hicolor/scalable/apps/github-mark-light.svg
      fc-cache -f >/dev/null ;;
    *) echo "Невідомий параметр: $a"; exit 1 ;;
  esac
done

# Резервна копія того, що буде перезаписано
BK="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
for d in $(cd config && find . -mindepth 1 -maxdepth 1 -printf '%f\n'); do
  if [ -e "$CFG/$d" ]; then mkdir -p "$BK"; cp -a "$CFG/$d" "$BK/"; fi
done
[ -d "$BK" ] && c "Старі конфіги збережено в $BK"

# Копіювання з підстановкою шляхів
c "Копіюю конфіги в $CFG…"
(cd config && find . -type f) | while read -r f; do
  src="config/${f#./}"; dst="$CFG/${f#./}"
  mkdir -p "$(dirname "$dst")"
  sed -e "s#@HOME@#$HOME#g" -e "s#@UID@#$(id -u)#g" -e "s#@USER@#$USER#g" "$src" > "$dst"
  chmod --reference="$src" "$dst"
done

# Перше сповіщення запускає swaync, а не mako (інакше Win+N не працює; GNOME не зачіпає)
mkdir -p "$HOME/.local/share/dbus-1/services"
printf '[D-BUS Service]\nName=org.freedesktop.Notifications\nExec=/usr/bin/swaync\nSystemdService=swaync.service\n' \
  > "$HOME/.local/share/dbus-1/services/fr.emersion.mako.service"

# Порожній файл для програми «Налаштування» (hyprland.lua підключає його останнім)
[ -f "$CFG/hypr/conf/user.lua" ] || echo "-- зміни з програми «Налаштування» (Win+I)" > "$CFG/hypr/conf/user.lua"

# Тема Material You зі шпалер
WP_DIR="$HOME/Зображення/Шпалери"; mkdir -p "$WP_DIR" "$HOME/Зображення/Скріншоти"
WP=$(find "$WP_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.png' -o -iname '*.webp' \) | head -1)
if [ -z "$WP" ]; then
  for cand in /usr/share/backgrounds/manuej-Vor.jpg /usr/share/backgrounds/warty-final-ubuntu.png; do
    [ -f "$cand" ] && { cp "$cand" "$WP_DIR/"; WP="$WP_DIR/$(basename "$cand")"; break; }
  done
fi
if [ -n "$WP" ]; then c "Генерую тему зі шпалер: $(basename "$WP")"; "$CFG/hypr/scripts/matyou.py" "$WP" || true
else c "Поклади картинку в $WP_DIR і натисни Win+W, щоб згенерувати тему"; fi

c "Готово! Вийди з сеансу й вибери Hyprland на екрані входу. Шпаргалка клавіш: Win+/"
