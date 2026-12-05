#!/bin/sh
# Закрити центр сповіщень (Quickshell або SwayNC) і запустити команду
"$HOME/.config/hypr/scripts/notif.sh" close >/dev/null 2>&1
exec "$@"
