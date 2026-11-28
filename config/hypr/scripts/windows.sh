#!/bin/sh
# Огляд вікон (Win+Tab): усі вікна з усіх робочих столів, з іконками → перейти до вибраного
pkill -x fuzzel && exit 0
list=$(hyprctl clients -j | python3 -c '
import json,sys
ws_names={}
for c in sorted(json.load(sys.stdin), key=lambda c:(c["workspace"]["id"], c["focusHistoryID"])):
    if c["workspace"]["id"] < 0 or not c["mapped"]: continue
    icon=(c["class"] or "application-x-executable").lower()
    if icon.startswith("chrome-"): icon="google-chrome"
    t=c["title"].replace("\n"," ")[:70]
    print(f"{c[\"address\"]}\t{c[\"workspace\"][\"id\"]}  ·  {t}  —  {c[\"class\"]}\0icon\x1f{icon}")
')
[ -n "$list" ] || { notify-send -a osd -u low -t 1200 "Немає відкритих вікон"; exit 0; }
pick=$(printf '%s\n' "$list" | fuzzel --dmenu --with-nth=2 --prompt '󰖯  ' --placeholder 'Вікна…' --lines 10 --width 60) || exit 0
addr=$(printf '%s' "$pick" | cut -f1)
[ -n "$addr" ] && hyprctl dispatch "hl.dsp.focus({ window = 'address:$addr' })" >/dev/null
