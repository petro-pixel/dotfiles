#!/usr/bin/env bash
# Кліпи «останні N секунд» (gpu-screen-recorder, режим replay — пише в пам'ять, на диск лише при збереженні).
#   clips.sh start | stop | save | toggle | status
# Налаштування — у gamecenter/settings.json: clips_len (с), clips_mic (true/false).
# Буфер вмикає/вимикає демон ігрового центру (разом з ігровим режимом або завжди).
RT="${XDG_RUNTIME_DIR:-/tmp}"
PIDF="$RT/clips.pid"
DIR="$HOME/Відео/Кліпи"
SET="$HOME/.config/hypr/gamecenter/settings.json"
APP=com.dec05eba.gpu_screen_recorder
mkdir -p "$DIR"

opt() { python3 -c "import json,sys
try: print(json.load(open('$SET')).get('$1','$2'))
except Exception: print('$2')"; }
running() { [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; }
osd() { "$HOME/.config/hypr/scripts/osd.sh" "$1" "${2:-media-record-symbolic}"; }

start() {
  running && return 0
  flatpak info --system "$APP" >/dev/null 2>&1 || { osd "Немає GPU Screen Recorder (flatpak)" dialog-warning; return 1; }
  len=$(opt clips_len 30)
  audio="default_output"
  [ "$(opt clips_mic False)" = "True" ] && audio="default_output|default_input"
  output=$(hyprctl monitors -j | python3 -c "import json,sys;m=json.load(sys.stdin);print(next((x['name'] for x in m if x['focused']),m[0]['name']))")
  # 60 к/с, H.264 (відкривається скрізь: Telegram, Discord), якість «висока», постійна частота кадрів
  setsid flatpak run --system --command=gpu-screen-recorder "$APP" -w "$output" -f 60 -r "$len" -c mp4 -k h264 \
    -q high -fm cfr -ac aac -a "$audio" -o "$DIR" >"$RT/clips.log" 2>&1 &
  echo $! > "$PIDF"
  sleep 2
  if ! running; then
    rm -f "$PIDF"
    osd "Кліпи не запустилися — див. $RT/clips.log" dialog-warning
    return 1
  fi
}

gsr_pid() { # справжній процес усередині flatpak (йому шлемо сигнали)
  pgrep -f "^gpu-screen-recorder -w .* -r [0-9]+ .* -o $DIR" | head -1
}

stop() {
  running || { rm -f "$PIDF"; return 0; }
  p=$(gsr_pid); [ -n "$p" ] && kill -INT "$p"
  sleep 1; running && kill "$(cat "$PIDF")" 2>/dev/null
  rm -f "$PIDF"
}

save() {
  if ! running; then
    osd "Буфер кліпів вимкнено — увімкніть в ігровому центрі" dialog-information
    return 1
  fi
  p=$(gsr_pid); [ -z "$p" ] && { osd "Буфер кліпів не знайдено" dialog-warning; return 1; }
  # назва гри — з активного вікна
  game=$(hyprctl activewindow -j | python3 -c "import json,sys,re
try:
  w=json.load(sys.stdin); t=w.get('class') or 'Кліп'
  t={'cs2':'CS2','steam_app_730':'CS2'}.get(t, w.get('initialTitle') or t)
  print(re.sub(r'[^\w\- ]+','',t).strip()[:30] or 'Кліп')
except Exception: print('Кліп')")
  before=$(ls -1t "$DIR" 2>/dev/null | head -1)
  kill -USR1 "$p"
  osd "Зберігаю кліп…" media-record-symbolic
  for _ in $(seq 1 40); do          # чекаємо новий файл (до 10 с)
    sleep 0.25
    new=$(ls -1t "$DIR" 2>/dev/null | grep -i '\.mp4$' | head -1)
    [ -n "$new" ] && [ "$new" != "$before" ] && break
    new=""
  done
  [ -z "$new" ] && { osd "Не вдалося зберегти кліп" dialog-warning; return 1; }
  sleep 0.5
  dst="$DIR/${game} $(date +%F_%H-%M-%S).mp4"
  mv "$DIR/$new" "$dst"
  thumb="$RT/clip-thumb.jpg"
  ffmpeg -nostdin -loglevel error -y -sseof -1 -i "$dst" -frames:v 1 -vf scale=320:-1 "$thumb" 2>/dev/null
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$dst" 2>/dev/null | cut -d. -f1)
  ( act=$(notify-send -a "Кліпи" -i "$thumb" -A open="Переглянути" -A folder="Тека" -A copy="Копіювати" \
            "Кліп збережено" "$game · ${dur:-?} с" )
    case "$act" in
      open)   xdg-open "$dst" ;;
      folder) xdg-open "$DIR" ;;
      copy)   printf 'file://%s\n' "$dst" | wl-copy -t text/uri-list ;;
    esac ) >/dev/null 2>&1 &
}

case "$1" in
  start) start ;;
  stop)  stop ;;
  save)  save ;;
  toggle) if running; then stop; osd "Буфер кліпів вимкнено"; else start && osd "Буфер кліпів увімкнено"; fi ;;
  status) running && echo on || echo off ;;
  *) echo "використання: $0 start|stop|save|toggle|status"; exit 1 ;;
esac
