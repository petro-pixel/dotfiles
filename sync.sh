#!/usr/bin/env bash
# Оновити репозиторій з ~/.config: ./sync.sh [-n]
#   -n  лише показати, що зміниться (нічого не копіювати)
# Копіює всі файли з тек, що є в config/, замінюючи домашню теку, UID і ім'я
# користувача на @HOME@/@UID@/@USER@ (install.sh підставляє їх назад).
# Згенеровані й особисті файли пропускаються (список EXCLUDE нижче).
set -euo pipefail
cd "$(dirname "$0")"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
DRY=0; [ "${1:-}" = -n ] && DRY=1

# Шаблони шляхів (відносно ~/.config), які НЕ потрапляють у репозиторій
EXCLUDE=(
  '*/colors.css' '*/colors.ini' 'hypr/colors.json' 'hypr/conf/colors.lua'   # тема зі шпалер (matyou.py)
  'hypr/hyprlock-colors.conf' 'hypr/hyprpaper.conf' 'fastfetch/config.jsonc'
  'hypr/conf/user.lua' 'hypr/settings.json' 'hypr/gamemode-auto.off'       # особисті налаштування з програми
  'hypr/conf/keyremap.lua' 'hypr/IDEAS.md' 'fish/fish_variables' 'fish/conf.d/fish_frozen_*'
  'waybar/*.orig' '*.bak' '*.orig' '*/__pycache__/*' '*.pyc' 'nvim/.git/*'
  'hypr/weather.conf' 'hypr/monitors/settings.json' 'hypr/soundpad/settings.json'   # місто, обладнання, особисте
  'hypr/.quickshell-active' 'quickshell/settings.json'                                # службовий прапорець, налаштування панелі
)
skip() { local p; for p in "${EXCLUDE[@]}"; do [[ $1 == $p ]] && return 0; done; return 1; }

placeholders() {
  sed -e "s#$HOME#@HOME@#g" -e "s#/run/user/$(id -u)#/run/user/@UID@#g" \
      -e "s#AccountsService/icons/$USER\b#AccountsService/icons/@USER@#g" "$1"
}

new=0; changed=0
for d in $(cd config && find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort); do
  [ -d "$CFG/$d" ] || continue
  while IFS= read -r f; do
    rel="${f#"$CFG"/}"
    skip "$rel" && continue
    dst="config/$rel"
    if [ ! -e "$dst" ]; then st="+"; new=$((new+1))
    elif ! placeholders "$f" | cmp -s - "$dst"; then st="~"; changed=$((changed+1))
    else continue; fi
    printf '  %s %s\n' "$st" "$rel"
    if [ $DRY = 0 ]; then
      mkdir -p "$(dirname "$dst")"; placeholders "$f" > "$dst"; chmod --reference="$f" "$dst"
    fi
  done < <(find "$CFG/$d" -type f | sort)
done

# Файли, яких уже немає в ~/.config
gone=0
while IFS= read -r f; do
  rel="${f#config/}"
  if [ ! -e "$CFG/$rel" ]; then printf '  - %s (немає в ~/.config)\n' "$rel"; gone=$((gone+1)); fi
done < <(find config -type f | sort)

echo "Нових: $new, змінених: $changed, зниклих: $gone$([ $DRY = 1 ] && echo ' (пробний запуск)')"
[ $DRY = 0 ] && [ -d .git ] && { echo; git status --short; }
# Перевірка, що в репозиторій не потрапили особисті шляхи
if grep -rIl --exclude-dir=.git -e "$HOME" -e "/run/user/$(id -u)" config 2>/dev/null; then
  echo "⚠ У файлах вище лишився шлях $HOME — перевір вручну"
fi
