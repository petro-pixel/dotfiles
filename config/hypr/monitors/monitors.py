#!/usr/bin/env python3
"""Другий монітор для Hyprland.

  monitors.py daemon               фон: профілі моніторів [109], свої робочі столи [111],
                                   програми на другому екрані [113], шпалери [115]
  monitors.py project [laptop|mirror|extend|left|external]   меню проєктора, як Win+P [117]
  monitors.py findcursor           підсвітити курсор [116]
  monitors.py walls                застосувати шпалери на кожен монітор [115]
  monitors.py brightness <вихід> <+N|-N|N>   яскравість зовнішнього монітора (DDC/CI) [118]
Вікно на інший монітор [112] — клавіші Super+Ctrl+Shift+←/→ (диспетчер Hyprland).
Схема розташування [110] — «Налаштування → Екран».
"""
import fcntl
import json
import os
import re
import socket
import subprocess
import sys
import time

H = os.path.expanduser("~")
DIR = f"{H}/.config/hypr/monitors"
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
SETTINGS = f"{DIR}/settings.json"
COLORS = f"{H}/.config/hypr/colors.json"
SELF = os.path.abspath(__file__)
SC = f"{H}/.config/hypr/scripts"
LAYER_LIB = "/usr/lib/x86_64-linux-gnu/libgtk4-layer-shell.so.0"
INTERNAL = ("eDP", "LVDS", "DSI")
EXT_WS = range(6, 11)                 # робочі столи 6–10 — на другому моніторі
DEFAULTS = {
    "profiles": {},                   # опис монітора → {"mode": extend|left|above|mirror|external|laptop|custom}
    "split_workspaces": True,
    "apps_external": ["discord", "vesktop", "org.telegram.desktop", "telegramdesktop", "telegram-desktop",
                      "spotify", "com.spotify.client", "org.kde.kdeconnect.sms"],
    "walls": "same",                  # same | own | panorama
    "wall_ext": "",
}
MODES = {"extend": "Розширити праворуч", "left": "Розширити ліворуч", "above": "Розширити вгору",
         "mirror": "Дублювати", "external": "Лише другий екран", "laptop": "Лише ноутбук"}


def run(cmd, timeout=8):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def hj(*a):
    try:
        return json.loads(run(["hyprctl", *a, "-j"]) or "null")
    except Exception:
        return None


def hl_eval(code):
    return run(["hyprctl", "eval", code]).strip()


def dispatch(code):
    return run(["hyprctl", "dispatch", code]).strip()


def load():
    try:
        return {**DEFAULTS, **json.load(open(SETTINGS))}
    except Exception:
        return json.loads(json.dumps(DEFAULTS))


def save(s):
    os.makedirs(DIR, exist_ok=True)
    with open(SETTINGS + ".tmp", "w") as f:
        json.dump(s, f, ensure_ascii=False, indent=2)
    os.replace(SETTINGS + ".tmp", SETTINGS)


def notify(title, body="", icon="video-display", actions=(), wait=False):
    cmd = ["notify-send", "-a", "Монітори", "-i", icon, title, body]
    for k, v in actions:
        cmd += ["-A", f"{k}={v}"]
    if wait:
        return run(cmd, timeout=120).strip()
    subprocess.Popen(cmd)


def osd(text):
    subprocess.Popen([f"{SC}/osd.sh", text, "video-display-symbolic"])


def monitors(all_=True):
    return hj("monitors", "all") if all_ else (hj("monitors") or [])


def internal():
    ms = monitors() or []
    return next((m for m in ms if m["name"].startswith(INTERNAL)), None)


def externals(enabled_only=False):
    return [m for m in (monitors() or []) if not m["name"].startswith(INTERNAL)
            and not (enabled_only and m.get("disabled"))]


def has_touch():
    d = hj("devices") or {}
    return bool(d.get("touch") or d.get("tablets"))


# ═════════════════════ [117] режими екрана ═════════════════════
def apply_mode(ext, mode):
    inn = internal()
    iname = inn["name"] if inn else "eDP-1"
    # Hyprland 0.56.2 падає (damageMirrorsWith, hyprwm/Hyprland#16115), якщо вимкнути/прибрати
    # екран, поки він у парі дублювання. Тому спершу розриваємо дублювання і чекаємо кадр-два.
    cur = next((m for m in (monitors() or []) if m["name"] == ext), None)
    if mode != "mirror" and cur and cur.get("mirrorOf", "none") not in ("none", "", None):
        hl_eval(f'hl.monitor({{ output = "{ext}", mode = "preferred", position = "auto", scale = "auto" }})')
        time.sleep(1)
    if inn and inn.get("disabled") and mode != "external":
        hl_eval(f'hl.monitor({{ output = "{iname}", mode = "preferred", position = "0x0", scale = "auto" }})')
    pos = {"extend": "auto-center-right", "left": "auto-center-left", "above": "auto-center-up"}.get(mode)
    if pos:          # центри екранів на одній лінії — курсор не застрягає на межі [116]
        hl_eval(f'hl.monitor({{ output = "{ext}", mode = "preferred", position = "{pos}", scale = "auto" }})')
    elif mode == "mirror":
        hl_eval(f'hl.monitor({{ output = "{ext}", mode = "preferred", position = "auto", scale = "auto", mirror = "{iname}" }})')
    elif mode == "external":
        hl_eval(f'hl.monitor({{ output = "{ext}", mode = "preferred", position = "auto", scale = "auto" }})')
        time.sleep(1)
        if any(m["name"] == ext and not m.get("disabled") for m in monitors()):   # ноутбук гасимо, лише якщо другий точно працює
            hl_eval(f'hl.monitor({{ output = "{iname}", disabled = true }})')
    elif mode == "laptop":
        hl_eval(f'hl.monitor({{ output = "{ext}", disabled = true }})')
    if mode in ("extend", "left", "above"):
        time.sleep(0.5)
        split_workspaces(ext)
        apply_walls()


def project(mode=None):
    exts = externals()
    if not exts:
        osd("Другий екран не підключено")
        return
    ext = exts[0]
    if not mode:
        items = [("laptop", "󰌢   Лише ноутбук"), ("mirror", "󰍺   Дублювати"), ("extend", "󰍹   Розширити праворуч"),
                 ("left", "󰍹   Розширити ліворуч"), ("external", "󰶐   Лише другий екран")]
        pick = subprocess.run(["fuzzel", "--dmenu", "--prompt", "󰍹  ", "--placeholder", f"{ext.get('description') or ext['name']}",
                               "--lines", "5", "--width", "40"], input="\n".join(t for _, t in items),
                              capture_output=True, text=True).stdout.strip()
        mode = next((k for k, t in items if t == pick), None)
        if not mode:
            return
    apply_mode(ext["name"], mode)
    s = load(); s["profiles"][ext.get("description") or ext["name"]] = {"mode": mode}; save(s)
    osd(MODES[mode])


# ═════════════════════ [111] свої робочі столи ═════════════════════
def split_workspaces(ext):
    if not load()["split_workspaces"]:
        return
    focused = next((m["name"] for m in (monitors(False) or []) if m.get("focused")), None)
    for n in EXT_WS:
        hl_eval(f'hl.workspace_rule({{ workspace = "{n}", monitor = "{ext}", default = {"true" if n == EXT_WS[0] else "false"} }})')
        dispatch(f"hl.dsp.workspace.move({{ workspace = {n}, monitor = \"{ext}\" }})")
    mon = next((m for m in monitors(False) or [] if m["name"] == ext), None)
    if mon and mon["activeWorkspace"]["id"] not in EXT_WS:       # на другому екрані одразу стіл 6
        dispatch(f'hl.dsp.focus({{ monitor = "{ext}" }})')
        dispatch(f"hl.dsp.focus({{ workspace = {EXT_WS[0]} }})")
        if focused:
            dispatch(f'hl.dsp.focus({{ monitor = "{focused}" }})')


# ═════════════════════ [115] шпалери на кожен монітор ═════════════════════
def apply_walls():
    s = load()
    try:
        wp = json.load(open(COLORS))["wallpaper"]
    except Exception:
        return
    exts = externals(True)
    inn = internal()
    if not exts:
        return
    if s["walls"] == "own" and s["wall_ext"] and os.path.exists(s["wall_ext"]):
        for m in exts:
            run(["hyprctl", "hyprpaper", "wallpaper", f"{m['name']},{s['wall_ext']},cover"])
    elif s["walls"] == "panorama" and inn and not inn.get("disabled"):
        from PIL import Image
        ms = [inn] + exts
        rect = lambda m: (m["x"], m["y"], m["x"] + m["width"] / m["scale"], m["y"] + m["height"] / m["scale"])
        rs = [rect(m) for m in ms]
        x0, y0 = min(r[0] for r in rs), min(r[1] for r in rs)
        x1, y1 = max(r[2] for r in rs), max(r[3] for r in rs)
        im = Image.open(wp).convert("RGB")
        k = max((x1 - x0) / im.width, (y1 - y0) / im.height)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        ox, oy = (im.width - (x1 - x0)) / 2, (im.height - (y1 - y0)) / 2
        for m, r in zip(ms, rs):
            part = im.crop((round(r[0] - x0 + ox), round(r[1] - y0 + oy), round(r[2] - x0 + ox), round(r[3] - y0 + oy)))
            f = f"{RUN}/pano-{m['name']}.jpg"
            part.resize((m["width"], m["height"]), Image.LANCZOS).save(f, quality=92)
            run(["hyprctl", "hyprpaper", "wallpaper", f"{m['name']},{f},cover"])
    else:
        for m in exts:
            run(["hyprctl", "hyprpaper", "wallpaper", f"{m['name']},{wp},cover"])


# ═════════════════════ [113] програми на другому екрані ═════════════════════
def place_window(addr, cls):
    s = load()
    if cls.lower() not in [a.lower() for a in s["apps_external"]]:
        return
    exts = externals(True)
    if not exts or any(m.get("mirrorOf", "none") != "none" for m in exts):
        return
    mon = next((m for m in monitors(False) or [] if m["name"] == exts[0]["name"]), None)
    if mon:
        ws = mon["activeWorkspace"]["id"]
        dispatch(f'hl.dsp.window.move({{ workspace = {ws}, follow = false, window = "address:0x{addr}" }})')


# ═════════════════════ [109] демон ═════════════════════
def on_added(name, desc):
    if name.startswith(INTERNAL):
        return
    time.sleep(3)                          # дошка (сенсор) — справа board.py
    if has_touch():                        # це дошка — передаємо board.py (він більше не в автозапуску)
        subprocess.Popen([os.path.expanduser("~/.config/hypr/board/board.py"), "daemon", "--adopt"],
                         start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return
    s = load()
    prof = s["profiles"].get(desc) or s["profiles"].get(name)
    if prof:
        if prof["mode"] != "custom":
            apply_mode(name, prof["mode"])
        notify("Монітор підключено", f"{desc or name}: {MODES.get(prof['mode'], 'свої налаштування')}. "
               "Змінити — Super+Alt+M")
        return
    act = notify("Підключено другий монітор", f"{desc or name}: як показувати?", "video-display",
                 [("extend", "Розширити"), ("mirror", "Дублювати"), ("external", "Лише він")], wait=True)
    mode = act if act in MODES else "extend"
    apply_mode(name, mode)
    s = load(); s["profiles"][desc or name] = {"mode": mode}; save(s)
    osd(MODES[mode])


def daemon():
    lock = open(f"{RUN}/monitors-daemon.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return
    for m in externals():                  # уже підключені при старті сеансу
        prof = load()["profiles"].get(m.get("description")) or {}
        if prof.get("mode") in ("extend", "left", "above"):
            split_workspaces(m["name"]); apply_walls()
    sock_path = f"{RUN}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket2.sock"
    while True:
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(sock_path)
            buf = b""
            while True:
                data = s.recv(4096)
                if not data:
                    break
                buf += data
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    ev, _, arg = line.decode(errors="ignore").partition(">>")
                    if ev == "monitoraddedv2":
                        _id, name, desc = (arg.split(",", 2) + ["", ""])[:3]
                        subprocess.Popen([SELF, "_added", name, desc], start_new_session=True)
                    elif ev == "monitorremovedv2" or ev == "monitorremoved":
                        subprocess.Popen(["hyprctl", "hyprpaper", "unload", "unused"],
                                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    elif ev == "configreloaded":     # hyprctl reload скидає монітори до конфігу — повернути профіль
                        subprocess.Popen([SELF, "_reapply"], start_new_session=True)
                    elif ev == "openwindow":
                        p = arg.split(",", 3)
                        if len(p) >= 3:
                            place_window(p[0], p[2])
        except OSError:
            time.sleep(3)


# ═════════════════════ [116] знайти курсор ═════════════════════
def findcursor():
    if os.path.exists(LAYER_LIB) and "layer-shell" not in os.environ.get("LD_PRELOAD", ""):
        os.environ["LD_PRELOAD"] = (LAYER_LIB + " " + os.environ.get("LD_PRELOAD", "")).strip()
        os.execv(sys.executable, [sys.executable] + sys.argv)
    import math
    import gi
    gi.require_version("Gtk", "4.0"); gi.require_version("Gdk", "4.0"); gi.require_version("Gtk4LayerShell", "1.0")
    import cairo
    from gi.repository import Gdk, GLib, Gtk, Gtk4LayerShell as LS
    cx, cy = (float(v) for v in run(["hyprctl", "cursorpos"]).split(","))
    ms = monitors(False) or []
    mon = next((m for m in ms if m["x"] <= cx < m["x"] + m["width"] / m["scale"]
                and m["y"] <= cy < m["y"] + m["height"] / m["scale"]), ms[0])
    lx, ly = cx - mon["x"], cy - mon["y"]
    try:
        prim = json.load(open(COLORS))["primary"]
    except Exception:
        prim = "FFAB9F"
    col = tuple(int(prim[i:i + 2], 16) / 255 for i in (0, 2, 4))
    app = Gtk.Application(application_id="ua.pixel.FindCursor")

    def act(a):
        win = Gtk.ApplicationWindow(application=a)
        css = Gtk.CssProvider(); css.load_from_string("window { background: transparent; }")
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css, 800)
        LS.init_for_window(win); LS.set_namespace(win, "findcursor"); LS.set_layer(win, LS.Layer.OVERLAY)
        for e in (LS.Edge.TOP, LS.Edge.BOTTOM, LS.Edge.LEFT, LS.Edge.RIGHT):
            LS.set_anchor(win, e, True)
        LS.set_exclusive_zone(win, -1); LS.set_keyboard_mode(win, LS.KeyboardMode.NONE)
        dm = Gdk.Display.get_default().get_monitors()
        for i in range(dm.get_n_items()):
            if dm.get_item(i).get_connector() == mon["name"]:
                LS.set_monitor(win, dm.get_item(i))
        area = Gtk.DrawingArea()
        t0 = time.time()
        dur = 1.1

        def paint(_a, cr, w, h):
            t = min(1, (time.time() - t0) / dur)
            fade = 1 - t
            cr.set_source_rgba(0, 0, 0, 0.45 * fade)          # притемнити все, крім кола навколо курсора
            cr.rectangle(0, 0, w, h)
            cr.arc_negative(lx, ly, 70, 0, -2 * math.pi)
            cr.set_fill_rule(cairo.FILL_RULE_EVEN_ODD); cr.fill()
            for k in range(2):                                 # два кільця сходяться до курсора
                r = 70 + (1 - ((t * 1.6 + k * 0.5) % 1)) * 160
                cr.set_source_rgba(*col, 0.9 * fade)
                cr.set_line_width(5); cr.arc(lx, ly, r, 0, 2 * math.pi); cr.stroke()
            cr.set_source_rgba(*col, fade); cr.set_line_width(4); cr.arc(lx, ly, 70, 0, 2 * math.pi); cr.stroke()
        area.set_draw_func(paint)
        win.set_child(area)
        win.present()
        win.get_surface().set_input_region(cairo.Region())   # кліки проходять крізь

        def tick():
            area.queue_draw()
            if time.time() - t0 > dur:
                a.quit(); return False
            return True
        GLib.timeout_add(16, tick)
    app.connect("activate", act)
    app.run([sys.argv[0]])


# ═════════════════════ [118] яскравість зовнішнього монітора ═════════════════════
def ddc_display(output):
    """номер дисплея ddcutil для виходу Hyprland (напр. HDMI-A-1)"""
    out = run(["ddcutil", "detect", "--brief"], timeout=15)
    num = None
    for line in out.splitlines():
        m = re.match(r"Display (\d+)", line.strip())
        if m:
            num = m.group(1)
        if "DRM connector" in line and line.strip().endswith(output) and num:
            return num
    return None


def brightness(output, val):
    if not subprocess.run(["which", "ddcutil"], capture_output=True).returncode == 0:
        notify("Немає ddcutil", "sudo apt install ddcutil && sudo usermod -aG i2c $USER (потім перезайти)")
        return None
    n = ddc_display(output)
    if not n:
        notify("Монітор не підтримує DDC/CI", f"{output}: увімкніть DDC/CI в меню самого монітора")
        return None
    if val.startswith(("+", "-")):
        subprocess.run(["ddcutil", "--display", n, "setvcp", "10", val[0], val[1:]], capture_output=True)
    else:
        subprocess.run(["ddcutil", "--display", n, "setvcp", "10", val], capture_output=True)
    cur = re.search(r"current value =\s*(\d+)", run(["ddcutil", "--display", n, "getvcp", "10"], timeout=10))
    if cur:
        open(f"{DIR}/ddc-{output}", "w").write(cur.group(1))      # для повзунка в «Налаштуваннях»
        subprocess.Popen([f"{SC}/osd.sh", f"Яскравість {output}", "display-brightness-symbolic", cur.group(1)])
        return int(cur.group(1))
    return None


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "daemon":
        daemon()
    elif cmd == "_added":
        on_added(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "")
    elif cmd == "_reapply":
        time.sleep(0.5)
        for m in externals():
            prof = load()["profiles"].get(m.get("description")) or load()["profiles"].get(m["name"]) or {}
            if prof.get("mode") and prof["mode"] != "custom":
                apply_mode(m["name"], prof["mode"])
    elif cmd == "project":
        project(sys.argv[2] if len(sys.argv) > 2 else None)
    elif cmd == "findcursor":
        findcursor()
    elif cmd == "walls":
        apply_walls()
    elif cmd == "brightness" and len(sys.argv) > 3:
        brightness(sys.argv[2], sys.argv[3])
    elif cmd == "split":
        for m in externals(True):
            split_workspaces(m["name"])
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
