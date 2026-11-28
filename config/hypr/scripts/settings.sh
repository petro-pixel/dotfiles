#!/bin/sh
# Налаштування GNOME під Hyprland. Приклади: settings.sh | settings.sh bluetooth | settings.sh wifi | settings.sh sound
exec env XDG_CURRENT_DESKTOP=GNOME gnome-control-center "$@"
