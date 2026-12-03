#!/bin/sh
# Плашка OSD (swayosd у кольорах теми), запасний варіант — сповіщення.
#   osd.sh "Текст" іконка            — повідомлення
#   osd.sh "Назва" іконка 45 [вимк]  — смужка 45% (вимк — притушена, напр. звук вимкнено)
t=$1; i=$2; p=$3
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
