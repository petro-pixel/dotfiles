#!/bin/sh
# Гучність + індикатор. volume.sh up|down|mute|mic
S=@DEFAULT_AUDIO_SINK@; M=@DEFAULT_AUDIO_SOURCE@
case "$1" in
  up)   wpctl set-mute $S 0; wpctl set-volume -l 1.0 $S 5%+ ;;
  down) wpctl set-volume $S 5%- ;;
  mute) wpctl set-mute $S toggle ;;
  mic)  wpctl set-mute $M toggle
        if wpctl get-volume $M | grep -q MUTED; then t="Мікрофон вимкнено"; i=microphone-sensitivity-muted-symbolic
        else t="Мікрофон увімкнено"; i=audio-input-microphone-symbolic; fi
        exec "$(dirname "$0")/osd.sh" "$t" $i ;;
  *) echo "використання: $0 up|down|mute|mic"; exit 1 ;;
esac
"$(dirname "$0")/sound.sh" volume &
v=$(wpctl get-volume $S); pct=$(echo "$v" | awk '{printf "%d", $2*100}')
if echo "$v" | grep -q MUTED; then t="Звук вимкнено"; i=audio-volume-muted-symbolic
elif [ $pct -lt 34 ]; then t="Гучність"; i=audio-volume-low-symbolic
elif [ $pct -lt 67 ]; then t="Гучність"; i=audio-volume-medium-symbolic
else t="Гучність"; i=audio-volume-high-symbolic; fi
if echo "$v" | grep -q MUTED; then exec "$(dirname "$0")/osd.sh" "$t" $i $pct muted; fi
exec "$(dirname "$0")/osd.sh" "$t" $i $pct
