#!/usr/bin/env python3
"""Погода для Waybar (custom/weather): wttr.in, кеш 20 хв.
Місто: CITY у ~/.config/hypr/weather.conf (порожньо — визначається за IP).
weather.py        — JSON для Waybar
weather.py open   — відкрити прогноз у браузері
weather.py full   — повний прогноз JSON для попапа Quickshell (зараз, погодинно, 3 дні)"""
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
# коди WWO → Material Symbols (Quickshell)
def sym(code, night=0):
    if code == 113: return "clear_night" if night else "sunny"
    if code == 116: return "partly_cloudy_night" if night else "partly_cloudy_day"
    if code in (119, 122): return "cloud"
    if code in (143, 248, 260): return "foggy"
    if code in (200, 386, 389, 392, 395): return "thunderstorm"
    if code in (227, 230, 323, 326, 329, 332, 335, 338, 368, 371): return "weather_snowy"
    if code in (179, 182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377): return "weather_mix"
    if code in (176, 263, 266, 293, 296, 353): return "rainy_light"
    if code in (302, 308, 359): return "rainy_heavy"
    return "rainy"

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

if sys.argv[1:] == ["full"]:
    def desc_of(x): return (x.get("lang_uk") or x.get("weatherDesc") or [{}])[0].get("value", "")
    def hm(v): return f"{int(v) // 100:02d}:00"
    now_h = hour + time.localtime().tm_min / 60
    slots = []                                   # найближчі 24 год кроком 3 год
    for di, d in enumerate(data["weather"][:3]):
        a = d.get("astronomy", [{}])[0]
        r, ss = h24(a.get("sunrise", "")), h24(a.get("sunset", ""))
        for hr in d["hourly"]:
            hh = int(hr["time"]) / 100 + di * 24
            if hh + 3 <= now_h: continue
            n = int(not (r and ss and r <= hh % 24 < ss))
            slots.append({"time": "Зараз" if not slots else hm(hr["time"]), "temp": int(hr["tempC"]),
                          "sym": sym(int(hr["weatherCode"]), n),
                          "rain": max(int(hr.get("chanceofrain", 0)), int(hr.get("chanceofsnow", 0)))})
    out_days = []
    wd = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"]
    for i, d in enumerate(data["weather"][:3]):
        mid = d["hourly"][len(d["hourly"]) // 2]
        t_ = time.strptime(d["date"], "%Y-%m-%d")
        out_days.append({"name": days[i], "wd": wd[t_.tm_wday], "min": int(d["mintempC"]), "max": int(d["maxtempC"]),
                         "sym": sym(int(mid["weatherCode"])), "desc": desc_of(mid),
                         "rain": max(max(int(h.get("chanceofrain", 0)), int(h.get("chanceofsnow", 0))) for h in d["hourly"])})
    try: upd = time.strftime("%H:%M", time.localtime(os.path.getmtime(CACHE)))
    except OSError: upd = ""
    fmt = lambda v: f"{int(v):02d}:{round((v % 1) * 60):02d}" if v is not None else ""
    print(json.dumps({"place": place, "temp": t, "feels": int(c["FeelsLikeC"]), "desc": desc,
                      "sym": sym(code, night), "wind": int(c["windspeedKmph"]), "humidity": int(c["humidity"]),
                      "sunrise": fmt(rise), "sunset": fmt(sset), "updated": upd,
                      "hourly": slots[:8], "days": out_days}, ensure_ascii=False))
    sys.exit()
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
                  "sym": sym(code, night), "temp": t,
                  "tooltip": "\n".join(lines), "class": "night" if night else "day"}, ensure_ascii=False))
