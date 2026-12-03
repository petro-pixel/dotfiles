#!/usr/bin/env python3
"""Погода для Waybar (custom/weather): wttr.in, кеш 20 хв.
Місто: CITY у ~/.config/hypr/weather.conf (порожньо — визначається за IP).
weather.py        — JSON для Waybar
weather.py open   — відкрити прогноз у браузері"""
import json, os, subprocess, sys, time, urllib.parse, urllib.request

HOME = os.path.expanduser("~")
CONF = f"{HOME}/.config/hypr/weather.conf"
CACHE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "weather.json")

city = ""
try:
    for line in open(CONF):
        if line.startswith("CITY="):
            city = line.split("=", 1)[1].strip().strip('"')
except OSError:
    pass
q = urllib.parse.quote(city)

if sys.argv[1:] == ["open"]:
    subprocess.Popen(["xdg-open", f"https://wttr.in/{q}?lang=uk"], start_new_session=True)
    sys.exit()

# коди WWO → іконки Nerd Font (день/ніч)
ICONS = {113: ("󰖙", "󰖔"), 116: ("󰖕", "󰼱"), 119: ("󰖐", "󰖐"), 122: ("󰖐", "󰖐"), 143: ("󰖑", "󰖑"),
         176: ("󰼳", "󰼳"), 179: ("󰼴", "󰼴"), 182: ("󰙿", "󰙿"), 185: ("󰙿", "󰙿"), 200: ("󰙾", "󰙾"),
         227: ("󰼶", "󰼶"), 230: ("󰼶", "󰼶"), 248: ("󰖑", "󰖑"), 260: ("󰖑", "󰖑")}
def icon(code, night):
    if code in ICONS: return ICONS[code][night]
    if code in (386, 389, 392, 395): return "󰙾"
    if code in (179, 323, 326, 329, 332, 335, 338, 368, 371, 350, 374, 377): return "󰼶"
    if code in (281, 284, 311, 314, 317, 320, 362, 365): return "󰙿"
    return "󰖗"   # дощ

data = None
try:
    if time.time() - os.path.getmtime(CACHE) < 1200:
        data = json.load(open(CACHE))
except (OSError, ValueError):
    pass
if data is None:
    try:
        req = urllib.request.Request(f"https://wttr.in/{q}?format=j1&lang=uk", headers={"User-Agent": "curl/8"})
        data = json.load(urllib.request.urlopen(req, timeout=10))
        json.dump(data, open(CACHE, "w"))
    except Exception:
        try: data = json.load(open(CACHE))   # старий кеш краще, ніж нічого
        except Exception:
            print(json.dumps({"text": "", "tooltip": "Погода недоступна", "class": "off"})); sys.exit()

c = data["current_condition"][0]
area = data.get("nearest_area", [{}])[0]
place = city or (area.get("areaName", [{}])[0].get("value", ""))
desc = (c.get("lang_uk") or c.get("weatherDesc") or [{}])[0].get("value", "")
hour = time.localtime().tm_hour
astro = data["weather"][0].get("astronomy", [{}])[0]
def h24(s):
    try: t = time.strptime(s.strip(), "%I:%M %p"); return t.tm_hour + t.tm_min / 60
    except ValueError: return None
rise, sset = h24(astro.get("sunrise", "")), h24(astro.get("sunset", ""))
night = int(not (rise and sset and rise <= hour + time.localtime().tm_min / 60 < sset))
code = int(c.get("weatherCode", 0))
t = int(c["temp_C"])

days = ["Сьогодні", "Завтра", "Післязавтра"]
lines = [f"<b>{place}</b>", f"{icon(code, night)}  {desc}, {t:+d}°",
         f"<span alpha='70%'>Відчувається {int(c['FeelsLikeC']):+d}° · вітер {c['windspeedKmph']} км/год · вологість {c['humidity']}%</span>", ""]
for i, d in enumerate(data["weather"][:3]):
    mid = d["hourly"][len(d["hourly"]) // 2]
    dd = (mid.get("lang_uk") or mid.get("weatherDesc") or [{}])[0].get("value", "")
    rain = max(max(int(h.get("chanceofrain", 0)), int(h.get("chanceofsnow", 0))) for h in d["hourly"])
    lines.append(f"<tt>{days[i]:<12}</tt>{icon(int(mid['weatherCode']), 0)}  {int(d['mintempC']):+d}…{int(d['maxtempC']):+d}°  "
                 f"<span alpha='70%'>{dd}{f' · опади {rain}%' if rain >= 30 else ''}</span>")
lines.append("\n<span alpha='60%'>Клік — докладний прогноз</span>")
print(json.dumps({"text": f"<span font='JetBrainsMono Nerd Font Propo 15'>{icon(code, night)}</span> {t:+d}°",
                  "tooltip": "\n".join(lines), "class": "night" if night else "day"}, ensure_ascii=False))
