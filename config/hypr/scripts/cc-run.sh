#!/bin/sh
# Закрити панель SwayNC і запустити команду
swaync-client -cp >/dev/null 2>&1
exec "$@"
