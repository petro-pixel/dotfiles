#!/usr/bin/env python3
"""Material You з шпалер: matyou.py <картинка>
Бере головний колір картинки, будує темну палітру Material 3 (через OKLCH)
і записує файли кольорів для Hyprland, Waybar, SwayNC, foot, fuzzel, mako, hyprlock, hyprpaper."""
import sys, os, math, json, subprocess, shutil
from PIL import Image

HOME = os.path.expanduser("~")
C = lambda *p: os.path.join(HOME, ".config", *p)

# ---------- OKLCH <-> sRGB ----------
def _lin(c): return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def _gam(c): return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
def srgb_to_oklch(r, g, b):
    r, g, b = (_lin(x / 255) for x in (r, g, b))
    l = (0.4122214708*r + 0.5363325363*g + 0.0514459929*b) ** (1/3)
    m = (0.2119034982*r + 0.6806995451*g + 0.1073969566*b) ** (1/3)
    s = (0.0883024619*r + 0.2817188376*g + 0.6299787005*b) ** (1/3)
    L = 0.2104542553*l + 0.7936177850*m - 0.0040720468*s
    A = 1.9779984951*l - 2.4285922050*m + 0.4505937099*s
    B = 0.0259040371*l + 0.7827717662*m - 0.8086757660*s
    return L, math.hypot(A, B), math.degrees(math.atan2(B, A)) % 360
def _oklch_rgb(L, Cc, h):
    a, b = Cc * math.cos(math.radians(h)), Cc * math.sin(math.radians(h))
    l = (L + 0.3963377774*a + 0.2158037573*b) ** 3
    m = (L - 0.1055613458*a - 0.0638541728*b) ** 3
    s = (L - 0.0894841775*a - 1.2914855480*b) ** 3
    return (4.0767416621*l - 3.3077115913*m + 0.2309699292*s,
            -1.2684380046*l + 2.6097574011*m - 0.3413193965*s,
            -0.0041960863*l - 0.7034186147*m + 1.7076147010*s)
def oklch(L, Cc, h):
    lo, hi = 0.0, Cc                       # зменшуємо chroma, доки колір не влізе в sRGB
    for _ in range(25):
        rgb = _oklch_rgb(L, hi, h)
        if all(-1e-4 <= x <= 1 + 1e-4 for x in rgb): break
        mid = (lo + hi) / 2
        if all(-1e-4 <= x <= 1 + 1e-4 for x in _oklch_rgb(L, mid, h)): lo = mid
        else: hi = mid
        if hi - lo < 1e-4: hi = lo; break
    rgb = _oklch_rgb(L, hi, h)
    return "".join(f"{round(max(0, min(1, _gam(max(0, x)))) * 255):02X}" for x in rgb)

# ---------- схема ----------
# ~/.config/hypr/scheme.conf: "expressive" (за замовчуванням, M3 Expressive — насичені акценти навіть
# на сірих шпалерах) або "calm" (стара, стримана палітра: насиченість = як у картинки)
SCHEME_FILE = os.path.expanduser("~/.config/hypr/scheme.conf")
def scheme():
    try:
        return open(SCHEME_FILE).read().strip() or "expressive"
    except OSError:
        return "expressive"

# ---------- головний колір ----------
def seed(path):
    im = Image.open(path).convert("RGB"); im.thumbnail((200, 200))
    q = im.quantize(colors=24, method=Image.Quantize.MEDIANCUT).convert("RGB")
    best, bs, maxc = None, -1, 0
    for cnt, rgb in q.getcolors(200 * 200):
        L, Cc, h = srgb_to_oklch(*rgb)
        if L < 0.15 or L > 0.95: continue
        score = cnt * min(Cc, 0.2) ** 1.5
        maxc = max(maxc, Cc)
        if score > bs: bs, best = score, (L, Cc, h)
    expressive = scheme() == "expressive"
    if not best or maxc < 0.03:                      # сіра картинка
        return (300.0, 0.10) if expressive else (300.0, 0.03)   # expressive: фіолетовий акцент, як Android
    if expressive:
        return best[2], max(0.11, min(best[1] * 1.25, 0.17))
    return best[2], max(0.07, min(best[1], 0.14))

def palette(h, pc):
    t = (h + 60) % 360
    ex = scheme() == "expressive"
    sc = .55 if ex else .35                 # expressive: secondary насиченіший
    tc = .95 if ex else .8                  # і tertiary теж
    sf = 1.6 if ex else 1.0                 # поверхні трохи підфарбовані головним кольором
    P = {
        "primary": oklch(.82, pc, h), "on_primary": oklch(.30, pc*.8, h),
        "primary_container": oklch(.40, pc*.9, h), "on_primary_container": oklch(.93, pc*.35, h),
        "secondary": oklch(.82, pc*sc, h), "on_secondary": oklch(.30, pc*sc*.85, h),
        "secondary_container": oklch(.34, pc*sc, h), "on_secondary_container": oklch(.92, pc*sc*.55, h),
        "tertiary": oklch(.82, pc*tc, t), "on_tertiary": oklch(.30, pc*tc*.85, t),
        "tertiary_container": oklch(.38, pc*tc*.85, t), "on_tertiary_container": oklch(.93, .04, t),
        "surface": oklch(.16, .014*sf, h), "surface_dim": oklch(.13, .012*sf, h),
        "surface_container_low": oklch(.19, .016*sf, h), "surface_container": oklch(.215, .018*sf, h),
        "surface_container_high": oklch(.26, .02*sf, h), "surface_container_highest": oklch(.30, .022*sf, h),
        "on_surface": oklch(.92, .012, h), "on_surface_variant": oklch(.80, .025, h),
        "outline": oklch(.62, .025, h), "outline_variant": oklch(.38, .025, h),
        "error": "F2B8B5", "on_error": "601410", "error_container": "8C1D18", "on_error_container": "F9DEDC",
    }
    def harm(hue):                          # гармонізація ANSI-кольорів з головним
        d = ((h - hue + 180) % 360) - 180
        return (hue + max(-15, min(15, d * .2))) % 360
    ansi = {"red": 25, "green": 145, "yellow": 85, "blue": 255, "magenta": 330, "cyan": 200}
    for n, hue in ansi.items():
        P["term_" + n] = oklch(.74, .13, harm(hue))
        P["term_bright_" + n] = oklch(.84, .11, harm(hue))
    return P

def mix(a, b, t):
    """змішати два hex-кольори в OKLCH (відтінок — найкоротшим шляхом)"""
    if a == b: return a
    la = srgb_to_oklch(*(int(a[i:i+2], 16) for i in (0, 2, 4)))
    lb = srgb_to_oklch(*(int(b[i:i+2], 16) for i in (0, 2, 4)))
    dh = (lb[2] - la[2] + 180) % 360 - 180
    return oklch(la[0] + (lb[0] - la[0]) * t, la[1] + (lb[1] - la[1]) * t, (la[2] + dh * t) % 360)

def animate(old, new, wp_old, wp_new, steps=8, dur=0.8):
    """Плавний перехід: кольори Waybar і рамок вікон перетікають, шпалери проявляються поверх старих."""
    import time
    q = dict(stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    hypr = bool(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"))
    frames = []
    rt = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    if hypr and wp_old and os.path.exists(wp_old) and wp_old != wp_new:
        try:
            mons = json.loads(subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True).stdout)
            W, Hh = mons[0]["width"], mons[0]["height"]
            def cover(path):
                im = Image.open(path).convert("RGB")
                k = max(W / im.width, Hh / im.height)
                im = im.resize((round(im.width * k), round(im.height * k)), Image.BILINEAR)
                l, t = (im.width - W) // 2, (im.height - Hh) // 2
                return im.crop((l, t, l + W, t + Hh))
            a, b = cover(wp_old), cover(wp_new)
            for i in range(1, steps):
                f = f"{rt}/matyou-fade-{i}.jpg"
                Image.blend(a, b, i / steps).save(f, quality=88)
                frames.append(f)
        except Exception:
            frames = []
    keys = [k for k in new if k in old]
    for i in range(1, steps):
        t0 = time.time()
        t = i / steps
        t = 1 - (1 - t) ** 3                  # ease-out
        P = {k: mix(old[k], new[k], t) for k in keys}
        write(C("waybar", "colors.css"), "".join(f"@define-color {k} #{v};\n" for k, v in P.items()))
        if hypr:
            subprocess.run(["hyprctl", "eval", "hl.config({ general = { col = { active_border = { colors = { "
                            f"\"rgba({P['primary']}ff)\", \"rgba({P['tertiary']}ff)\" }}, angle = 45 }}, "
                            f"inactive_border = \"rgba({P['outline_variant']}aa)\" }} }} }})"], **q)
            if frames:
                subprocess.run(["hyprctl", "hyprpaper", "wallpaper", f",{frames[i - 1]},cover"], **q)
        time.sleep(max(0, dur / steps - (time.time() - t0)))
    for f in frames:
        try: os.remove(f)
        except OSError: pass

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f: f.write(text)

def main():
    if len(sys.argv) < 2: sys.exit("використання: matyou.py <картинка>")
    wp = os.path.abspath(os.path.expanduser(sys.argv[1]))
    h, pc = seed(wp); P = palette(h, pc)
    hdr = f"генерується matyou.py з {os.path.basename(wp)} — не редагуй вручну"
    try:                                      # попередня тема — для плавного переходу
        prev = json.load(open(C("hypr", "colors.json")))
        if "--no-anim" not in sys.argv and not os.path.exists(os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr-gamemode")):
            animate({k: v for k, v in prev.items() if isinstance(v, str) and len(v) == 6}, P, prev.get("wallpaper"), wp)
    except Exception:
        pass

    write(C("hypr", "colors.json"), json.dumps({"wallpaper": wp, "hue": round(h, 1), **P}, indent=2))
    write(C("hypr", "conf", "colors.lua"), f"-- {hdr}\nM3 = {{\n" +
          "".join(f'    {k} = "{v}",\n' for k, v in P.items()) +
          "}\nfunction rgba(hex, a) return \"rgba(\" .. hex .. (a or \"ff\") .. \")\" end\n")
    css = f"/* {hdr} */\n" + "".join(f"@define-color {k} #{v};\n" for k, v in P.items())
    write(C("waybar", "colors.css"), css)
    write(C("swaync", "colors.css"), css)
    write(C("wlogout", "colors.css"), css)
    write(C("hypr", "hyprlock-colors.conf"), f"# {hdr}\n" + "".join(f"${k} = rgba({v}ff)\n" for k, v in P.items()) +
          f"$wallpaper = {wp}\n")
    T = lambda k: P["term_" + k]
    write(C("foot", "colors.ini"), f"""# {hdr}
[colors-dark]
alpha=0.88
background={P['surface']}
foreground={P['on_surface']}
selection-background={P['primary_container']}
selection-foreground={P['on_primary_container']}
cursor={P['surface']} {P['primary']}
urls={P['tertiary']}
regular0={P['surface_container_high']}
regular1={T('red')}
regular2={T('green')}
regular3={T('yellow')}
regular4={T('blue')}
regular5={T('magenta')}
regular6={T('cyan')}
regular7={P['on_surface_variant']}
bright0={P['outline']}
bright1={T('bright_red')}
bright2={T('bright_green')}
bright3={T('bright_yellow')}
bright4={T('bright_blue')}
bright5={T('bright_magenta')}
bright6={T('bright_cyan')}
bright7={P['on_surface']}
""")
    write(C("fuzzel", "colors.ini"), f"""# {hdr}
[colors]
background={P['surface_container']}e6
text={P['on_surface']}ff
prompt={P['primary']}ff
placeholder={P['outline']}ff
input={P['on_surface']}ff
match={P['primary']}ff
selection={P['primary_container']}ff
selection-text={P['on_primary_container']}ff
selection-match={P['primary']}ff
counter={P['outline']}ff
border={P['primary']}ff
""")
    write(C("mako", "config"), f"""# {hdr} (запасний варіант, якщо нема swaync)
font=Roboto 11
background-color=#{P['surface_container_high']}
text-color=#{P['on_surface']}
border-color=#{P['outline_variant']}
progress-color=over #{P['primary_container']}
border-size=1
border-radius=16
padding=14
margin=12
width=360
icons=1
max-icon-size=48
default-timeout=5000

[urgency=critical]
background-color=#{P['error_container']}
text-color=#{P['on_error_container']}
border-color=#{P['error']}
default-timeout=0

[mode=do-not-disturb]
invisible=1
""")
    write(C("hypr", "hyprpaper.conf"), f"# {hdr}\nsplash = false\nipc = true\n\nwallpaper {{\n    monitor =\n    path = {wp}\n    fit_mode = cover\n}}\n")

    qt = os.path.join(HOME, ".config/hypr/scripts/matyou-qt.py")
    if os.path.exists(qt): subprocess.run([sys.executable, qt], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    ic = os.path.join(HOME, ".config/hypr/scripts/matyou-icons.py")   # теки в кольорі теми (у фоні, ~5 с)
    if os.path.exists(ic): subprocess.Popen([sys.executable, ic], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                            start_new_session=True)

    ff = os.path.join(HOME, ".config/hypr/scripts/matyou-fastfetch.py")
    if os.path.exists(ff): subprocess.run([sys.executable, ff])

    # застосувати наживо (тихо, якщо щось не запущено)
    q = dict(stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "hyprpaper", "wallpaper", f",{wp},cover"], **q)
        subprocess.run(["hyprctl", "reload"], **q)
        mp = os.path.join(HOME, ".config/hypr/monitors/monitors.py")      # свої шпалери / панорама на другому екрані
        if os.path.exists(mp): subprocess.run([sys.executable, mp, "walls"], **q)
        subprocess.run(["hyprctl", "hyprpaper", "unload", "unused"], **q)   # прибрати кадри переходу з пам'яті
    # Waybar сам перечитує стиль (reload_style_on_change) — без SIGUSR2, щоб не блимав
    # swaync-client без запущеного swaync зависає назавжди (режим Quickshell) → лише якщо він працює, і з тайм-аутом
    if subprocess.run(["pgrep", "-x", "swaync"], **q).returncode == 0:
        subprocess.run(["timeout", "3", "swaync-client", "-rs"], **q)
    if subprocess.run(["pgrep", "-x", "mako"], **q).returncode == 0: subprocess.run(["timeout", "3", "makoctl", "reload"], **q)
    # swayosd бере кольори з waybar/colors.css лише під час запуску — перезапустити
    if subprocess.run(["pkill", "-x", "swayosd-server"], **q).returncode == 0:
        subprocess.Popen(["swayosd-server"], start_new_session=True, **q)
    print(f"seed hue {h:.0f}°, chroma {pc:.3f}, primary #{P['primary']}")

if __name__ == "__main__":
    main()
