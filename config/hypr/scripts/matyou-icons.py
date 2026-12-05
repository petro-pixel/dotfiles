#!/usr/bin/env python3
"""Іконки тек у кольорі теми Material You (лише в сеансі Hyprland).

Бере поточну тему іконок (gsettings лише ЧИТАЄТЬСЯ, напр. Yaru-purple-dark), перефарбовує
іконки «places» (теки, домашня, робочий стіл…) у відтінок зі шпалер і кладе їх у
~/.cache/matyou-icons/<тема>. Під час сеансу Hyprland scripts/gtk-theme.sh робить посилання
~/.local/share/icons/<тема> → цю теку: GTK, Qt і fuzzel шукають іконки спершу там, тож бачать
перефарбовані теки, а решта іконок береться з системної теми. При виході посилання прибирається —
GNOME не зачіпається.
  matyou-icons.py            — згенерувати з ~/.config/hypr/colors.json
"""
import json
import os
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

H = os.path.expanduser("~")
CACHE = f"{H}/.cache/matyou-icons"
COLORS = f"{H}/.config/hypr/colors.json"
SYS = ["/usr/share/icons", f"{H}/.local/share/icons"]


def theme_name():
    out = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "icon-theme"],
                         capture_output=True, text=True).stdout.strip().strip("'")
    return out or "Yaru-dark"


def theme_dir(name):
    d = f"/usr/share/icons/{name}"
    return d if os.path.isdir(d) else None


def chain(name, seen=None):
    """тема + усі батьківські (Inherits), лише системні теки"""
    seen = seen or []
    d = theme_dir(name)
    if not d or name in seen:
        return seen
    seen.append(name)
    try:
        m = re.search(r"^Inherits=(.+)$", open(f"{d}/index.theme").read(), re.M)
    except OSError:
        m = None
    for parent in (m.group(1).split(",") if m else []):
        if parent.strip() != "hicolor":
            chain(parent.strip(), seen)
    return seen


def rgb_to_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx, mn = a.max(-1), a.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rm = m & (mx == r); gm = m & (mx == g) & ~rm; bm = m & ~rm & ~gm
    h[rm] = ((g - b)[rm] / d[rm]) % 6
    h[gm] = (b - r)[gm] / d[gm] + 2
    h[bm] = (r - g)[bm] / d[bm] + 4
    h /= 6
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0)
    return h, s, mx


def hsv_to_rgb(h, s, v):
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    out = np.stack([np.choose(i, [v, q, p, p, t, v]), np.choose(i, [t, v, v, q, p, p]),
                    np.choose(i, [p, p, t, v, v, q])], -1)
    return out


def hex_hsv(hx):
    c = np.array([[int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4)]])
    h, s, v = rgb_to_hsv(c)
    return float(h[0]), float(s[0]), float(v[0])


def recolor(src, dst, hue, sat_k):
    im = Image.open(src).convert("RGBA")
    a = np.asarray(im).astype(np.float32) / 255
    h, s, v = rgb_to_hsv(a[..., :3])
    colorful = s > 0.12                      # перефарбовуємо лише кольорові пікселі (не білі символи й тіні)
    h = np.where(colorful, hue, h)
    s = np.where(colorful, np.clip(s * sat_k, 0, 1), s)
    rgb = hsv_to_rgb(h, s, v)
    out = np.concatenate([rgb, a[..., 3:]], -1)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(dst, optimize=False)


def main():
    import fcntl
    os.makedirs(CACHE, exist_ok=True)
    lock = open(f"{CACHE}/.lock", "w")
    fcntl.flock(lock, fcntl.LOCK_EX)          # кілька змін теми поспіль — по черзі, остання перемагає
    name = theme_name()
    themes = chain(name)
    if not themes:
        sys.exit(f"тему {name} не знайдено")
    try:
        P = json.load(open(COLORS))
    except Exception:
        sys.exit("немає ~/.config/hypr/colors.json (спершу matyou.py)")
    # відтінок — з головного кольору теми; насиченість теки — як у Yaru, але тьмяніша для сірих шпалер
    hue, ps, _pv = hex_hsv(P.get("primary", "7764D8"))
    sat_k = 0.55 + 0.6 * min(1.0, ps / 0.35)
    out = f"{CACHE}/{name}.new-{os.getpid()}"
    shutil.rmtree(out, ignore_errors=True)
    done = set()
    for t in themes:                         # тема першою — її іконки важливіші за батьківські
        base = theme_dir(t)
        for size in sorted(os.listdir(base)):
            pl = f"{base}/{size}/places"
            if not os.path.isdir(pl):
                continue
            for f in os.listdir(pl):
                rel = f"{size}/places/{f}"
                if rel in done or not f.endswith(".png"):
                    continue
                src = os.path.realpath(f"{pl}/{f}")
                if not src.endswith(".png"):
                    continue
                recolor(src, f"{out}/{rel}", hue, sat_k)
                done.add(rel)
    # index.theme: як у системній теми (ті самі каталоги й успадкування)
    shutil.copy(f"{theme_dir(name)}/index.theme", f"{out}/index.theme")
    final = f"{CACHE}/{name}"
    shutil.rmtree(final, ignore_errors=True)
    os.rename(out, final)
    os.utime(final)                          # GTK перечитує тему, коли змінюється час теки
    link = f"{H}/.local/share/icons/{name}"
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and (not os.path.exists(link) or os.path.islink(link)):
        os.makedirs(os.path.dirname(link), exist_ok=True)
        if os.path.islink(link):
            os.remove(link)
        os.symlink(final, link)
    print(f"іконки: {len(done)} файлів, тема {name}, відтінок {hue * 360:.0f}°")


if __name__ == "__main__":
    main()
