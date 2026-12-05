#!/bin/sh
# Плашка OSD: Quickshell (osd/Osd.qml), або swayosd у кольорах теми, запасний варіант — сповіщення.
#   osd.sh "Текст" іконка            — повідомлення
#   osd.sh "Назва" іконка 45 [вимк]  — смужка 45% (вимк — притушена, напр. звук вимкнено)
t=$1; i=$2; p=$3
if [ "$(cat "$HOME/.config/hypr/shell.conf" 2>/dev/null)" = quickshell ] &&
   timeout 1 "$HOME/.local/bin/qs" ipc call -- osd show "$t" "$i" "$p" "$4" >/dev/null 2>&1; then exit 0; fi
if pgrep -x swayosd-server >/dev/null; then
  if [ -n "$p" ]; then
    txt="$p%"; [ -n "$4" ] && txt="$t"
    exec swayosd-client --custom-icon "$i" --custom-progress "$(awk "BEGIN{v=$p/100; if(v>1)v=1; print v}")" \
      --custom-progress-text "$txt"
  else
    exec swayosd-client --custom-icon "$i" --custom-message "$t"
  fi
fi
exec notify-send -a osd -u low -t 1200 -h string:x-canonical-private-synchronous:osd \
  ${p:+-h int:value:$p} -i "$i" "$t" ${p:+"$p%"}
