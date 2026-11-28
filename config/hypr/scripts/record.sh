#!/usr/bin/env bash
# Запис екрана через wf-recorder.
# region | screen | region-audio | screen-audio | stop | toggle | status | active
RT="${XDG_RUNTIME_DIR:-/tmp}"
PIDF="$RT/record.pid"
STARTF="$RT/record.start"
FILEF="$RT/record.file"
OUTPUT="eDP-1"
DIR="$HOME/Відео/Записи екрана"

running() {
  [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null
}
refresh() { pkill -RTMIN+11 -x waybar 2>/dev/null; }
osd() {
  notify-send -a osd -u low -t 2000 -h string:x-canonical-private-synchronous:osd \
    -i media-record-symbolic "$1" 2>/dev/null
}

launch() { # $1 = codec-args-mode (vaapi|sw), решта — спільні аргументи
  local mode="$1"; shift
  if [ "$mode" = vaapi ]; then
    setsid wf-recorder -c h264_vaapi -d /dev/dri/renderD128 "$@" </dev/null >"$RT/record.log" 2>&1 &
  else
    setsid wf-recorder -c libx264 -p preset=veryfast -p crf=23 "$@" </dev/null >"$RT/record.log" 2>&1 &
  fi
  echo $! > "$PIDF"
}

start() { # $1 = region|screen, $2 = audio|noaudio
  running && return 0
  command -v wf-recorder >/dev/null || { notify-send -a osd "wf-recorder не встановлено"; return 1; }
  local args=()
  if [ "$1" = region ]; then
    local geom
    geom=$(slurp -d) || return 0
    [ -n "$geom" ] || return 0
    args+=(-g "$geom")
  else
    args+=(-o "$OUTPUT")
  fi
  if [ "$2" = audio ]; then
    local sink
    if command -v pactl >/dev/null; then sink=$(pactl get-default-sink 2>/dev/null)
    else sink=$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node.name = "\(.*\)".*/\1/p' | head -1); fi
    [ -n "$sink" ] && args+=("--audio=${sink}.monitor")
  fi
  mkdir -p "$DIR"
  local file="$DIR/запис_$(date +%Y-%m-%d_%H-%M-%S).mp4"
  args+=(-f "$file")
  local mode=sw
  [ -e /dev/dri/renderD128 ] && mode=vaapi
  launch "$mode" "${args[@]}"
  sleep 0.7
  if ! running && [ "$mode" = vaapi ]; then
    launch sw "${args[@]}"
    sleep 0.7
  fi
  if running; then
    date +%s > "$STARTF"
    echo "$file" > "$FILEF"
    osd "Запис розпочато"
  else
    rm -f "$PIDF"
    notify-send -a osd -u normal "Не вдалося почати запис" "$(tail -n 2 "$RT/record.log" 2>/dev/null)"
  fi
  refresh
}

stop() {
  running || { rm -f "$PIDF" "$STARTF"; refresh; return 0; }
  local pid file
  pid=$(cat "$PIDF"); file=$(cat "$FILEF" 2>/dev/null)
  kill -INT "$pid" 2>/dev/null
  for _ in $(seq 1 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  rm -f "$PIDF" "$STARTF"
  refresh
  if [ -s "$file" ]; then
    (
      act=$(notify-send -a osd -i video-x-generic -A "open=Відкрити теку" -t 8000 \
        "Запис збережено" "$file" 2>/dev/null)
      [ "$act" = "open" ] && xdg-open "$(dirname "$file")" >/dev/null 2>&1
    ) </dev/null >/dev/null 2>&1 &
    disown
  else
    notify-send -a osd -u normal "Запис не збережено"
  fi
}

case "${1:-toggle}" in
  region)       start region noaudio ;;
  screen)       start screen noaudio ;;
  region-audio) start region audio ;;
  screen-audio) start screen audio ;;
  stop)         stop ;;
  toggle)       if running; then stop; else start region noaudio; fi ;;
  active)       running && echo true || echo false ;;
  status)
    if running; then
      s=$(( $(date +%s) - $(cat "$STARTF" 2>/dev/null || date +%s) ))
      printf '{"text":"󰑋 %02d:%02d","class":"recording","tooltip":"Йде запис екрана. Натисніть, щоб зупинити"}\n' $((s/60)) $((s%60))
    else
      printf '{"text":"","class":"idle","tooltip":""}\n'
    fi ;;
  *) echo "Використання: $0 region|screen|region-audio|screen-audio|stop|toggle|status|active" >&2; exit 1 ;;
esac
