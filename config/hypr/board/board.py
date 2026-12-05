#!/usr/bin/env python3
"""Інтерактивна дошка (сенсорний екран через HDMI/USB) для Hyprland.

  board.py daemon          фон: помічає дошку (зовнішній монітор + сенсор) і налаштовує її   [99]
  board.py present [on|off|toggle]   режим презентації                                         [100]
  board.py draw            малювання поверх екрана (ручка, маркер, гумка, полотно)           [101]
  board.py keyboard        екранна клавіатура (wvkbd), вкл/викл                               [104]
  board.py calibrate       калібрування сенсора (4 точки → правило libinput)                 [105]
  board.py timer [хв]      великий таймер уроку                                               [106]
  board.py menu            плаваюча кнопка-меню (як Assistive Touch)                           [108]
  board.py display         вибір: розширити / дублювати / лише дошка
Жести дотиком [103]: прокрутка двома пальцями, масштаб і довге натискання (правий клік)
працюють у програмах GTK/Qt/браузерах самі; ця програма додає лише прив'язку сенсора до дошки.
"""
import fcntl
import json
import os
import re
import subprocess
import sys
import time

H = os.path.expanduser("~")
DIR = f"{H}/.config/hypr/board"
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
SETTINGS = f"{DIR}/settings.json"
STATE = f"{RUN}/board.json"
COLORS = f"{H}/.config/waybar/colors.css"
SELF = os.path.abspath(__file__)
SC = f"{H}/.config/hypr/scripts"
LAYER_LIB = "/usr/lib/x86_64-linux-gnu/libgtk4-layer-shell.so.0"
INTERNAL = ("eDP", "LVDS", "DSI")


# ═════════════════════════ спільне ═════════════════════════
def run(cmd, timeout=5):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def hj(*args):
    try:
        return json.loads(run(["hyprctl", *args, "-j"]) or "null")
    except Exception:
        return None


def hl_eval(code):
    return run(["hyprctl", "eval", code]).strip()


def load(path, default):
    try:
        return {**default, **json.load(open(path))}
    except Exception:
        return dict(default)


def save(path, d):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "w") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
    os.replace(path + ".tmp", path)


def notify(title, body="", icon="video-display", actions=(), wait=False):
    cmd = ["notify-send", "-a", "Дошка", "-i", icon, title, body]
    for k, v in actions:
        cmd += ["-A", f"{k}={v}"]
    if wait:
        return run(cmd, timeout=120).strip()
    subprocess.Popen(cmd)


def osd(text, icon="video-display-symbolic"):
    subprocess.Popen([f"{SC}/osd.sh", text, icon])


def monitors():
    return hj("monitors", "all") or []


def internal_name():
    return next((m["name"] for m in monitors() if m["name"].startswith(INTERNAL)), "eDP-1")


def board_output():
    """зовнішній монітор (дошка), інакше — монітор у фокусі"""
    ms = monitors()
    ext = [m for m in ms if not m["name"].startswith(INTERNAL) and not m.get("disabled")]
    if ext:
        return ext[0]["name"]
    return next((m["name"] for m in ms if m.get("focused")), ms[0]["name"] if ms else "")


def touch_devices():
    d = hj("devices") or {}
    return [t["name"] for t in d.get("touch", [])] + [t["name"] for t in d.get("tablets", [])]


def palette():
    try:
        return dict(re.findall(r"@define-color\s+(\w+)\s+#([0-9A-Fa-f]{6})", open(COLORS).read()))
    except Exception:
        return {}


def pidfile_alive(name):
    try:
        os.kill(int(open(f"{RUN}/{name}.pid").read()), 0)
        return True
    except Exception:
        return False


# ═════════════════════════ [99] дисплей і сенсор ═════════════════════════
MODES = {"extend": "Розширити", "mirror": "Дублювати", "only": "Лише дошка"}


def apply_display(out, mode):
    inner = internal_name()
    if mode == "mirror":
        hl_eval(f'hl.monitor({{ output = "{out}", mode = "preferred", position = "auto", scale = "auto", mirror = "{inner}" }})')
    elif mode == "only":
        hl_eval(f'hl.monitor({{ output = "{out}", mode = "preferred", position = "auto", scale = "auto" }})')
        time.sleep(1)
        if any(m["name"] == out and not m.get("disabled") for m in monitors()):   # вимикаємо ноутбук, лише якщо дошка точно працює
            hl_eval(f'hl.monitor({{ output = "{inner}", disabled = true }})')
    else:
        hl_eval(f'hl.monitor({{ output = "{out}", mode = "preferred", position = "auto-right", scale = "auto" }})')
    # дотик — на дошку (а не на екран ноутбука)
    hl_eval(f'hl.config({{ input = {{ touchdevice = {{ output = "{out}" }}, tablet = {{ output = "{out}" }} }} }})')


def restore_display():
    run(["hyprctl", "reload"])          # повертає монітори й сенсор як у конфігу (ноутбук знову ввімкнено)


def choose_display(out, desc):
    act = notify("Підключено дошку", f"{desc or out}: як показувати екран?", "video-display",
                 [("extend", "Розширити"), ("mirror", "Дублювати"), ("only", "Лише дошка")], wait=True)
    if act in MODES:
        s = load(SETTINGS, {}); s.setdefault("modes", {})[desc or out] = act; save(SETTINGS, s)
        apply_display(out, act)
        osd(f"Дошка: {MODES[act].lower()}")
    return act


def daemon(adopt=False):
    """adopt=True: запущено з monitors.py — уже підключені зовнішні монітори вважаються новими,
    а після від'єднання дошки демон завершується (не висить у фоні без потреби)."""
    lock = open(f"{RUN}/board-daemon.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return
    known, active = None, None
    while True:
        ms = monitors()
        ext = {m["name"]: m.get("description", "") for m in ms if not m["name"].startswith(INTERNAL)}
        touch = touch_devices()
        if known is None:
            known = set() if adopt else set(ext)
        new = [n for n in ext if n not in known]
        known = set(ext)
        # дошка = новий зовнішній монітор + сенсор (сенсор по USB може з'явитися на кілька секунд пізніше)
        if new and active is None:
            for _ in range(5):
                if touch:
                    break
                time.sleep(2); touch = touch_devices()
            out = new[0]
            if touch:
                active = out
                s = load(SETTINGS, {"modes": {}})
                mode = s["modes"].get(ext[out]) or s["modes"].get(out)
                save(STATE, {"output": out, "touch": touch})
                if mode:
                    apply_display(out, mode)
                    notify("Дошку підключено", f"{MODES[mode]} · дотик прив'язано до дошки. Змінити — у меню дошки.")
                else:
                    choose_display(out, ext[out])
                subprocess.Popen([SELF, "menu"], start_new_session=True)
        if active and active not in ext:      # дошку від'єднали
            active = None
            for p in ("board-menu", "board-keyboard"):
                try:
                    os.kill(int(open(f"{RUN}/{p}.pid").read()), 15)
                except Exception:
                    pass
            present("off", quiet=True)
            restore_display()
            try:
                os.remove(STATE)
            except OSError:
                pass
            notify("Дошку від'єднано", "Екран ноутбука повернуто")
            if adopt:
                return
        if adopt and active is None and not new:
            return                                  # сенсор не знайшовся — це не дошка
        time.sleep(2)


# ═════════════════════════ [100] режим презентації ═════════════════════════
def present(arg="toggle", quiet=False):
    on_file = f"{RUN}/board-present"
    on = os.path.exists(on_file)
    want = (not on) if arg == "toggle" else arg == "on"
    if want == on:
        return
    q = dict(stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if want:
        open(on_file, "w").close()
        subprocess.run([f"{H}/.config/hypr/scripts/notif.sh", "dnd-on"], **q)          # «Не турбувати»
        subprocess.run(["pkill", "-SIGUSR1", "-x", "waybar"], **q)            # сховати панель
        subprocess.run([f"{H}/.local/bin/qs", "ipc", "call", "bar", "hide"], **q)   # quickshell
        inh = subprocess.Popen(["systemd-inhibit", "--what=idle:sleep", "--who=Дошка", "--why=Презентація",
                                "sleep", "infinity"], start_new_session=True, **q)
        open(f"{RUN}/board-inhibit.pid", "w").write(str(inh.pid))
        run(["hyprctl", "setcursor", "Adwaita", "48"])
        if not quiet:
            osd("Режим презентації увімкнено", "x-office-presentation-symbolic")
    else:
        os.remove(on_file)
        subprocess.run([f"{H}/.config/hypr/scripts/notif.sh", "dnd-off"], **q)
        subprocess.run(["pkill", "-SIGUSR1", "-x", "waybar"], **q)            # показати панель
        subprocess.run([f"{H}/.local/bin/qs", "ipc", "call", "bar", "show"], **q)   # quickshell
        try:
            os.kill(int(open(f"{RUN}/board-inhibit.pid").read()), 15)
        except Exception:
            pass
        run(["hyprctl", "setcursor", "Adwaita", "24"])
        if not quiet:
            osd("Режим презентації вимкнено", "x-office-presentation-symbolic")


# ═════════════════════════ [104] екранна клавіатура ═════════════════════════
def keyboard():
    pf = f"{RUN}/board-keyboard.pid"
    if pidfile_alive("board-keyboard"):
        os.kill(int(open(pf).read()), 15); os.remove(pf)
        return
    exe = next((e for e in ("wvkbd-mobintl", "wvkbd") if subprocess.run(["which", e], capture_output=True).returncode == 0), None)
    if not exe:
        notify("Немає екранної клавіатури", "Встановіть: sudo apt install wvkbd", "input-keyboard")
        return
    P = palette()
    c = lambda k, d, a="ff": (P.get(k, d) + a).lower()
    p = subprocess.Popen([exe, "-L", "320", "--bg", c("surface_container", "211615", "f0"),
                          "--fg", c("surface_container_highest", "382a28"), "--fg-sp", c("secondary_container", "4e2e29"),
                          "--press", c("primary", "ffab9f"), "--press-sp", c("primary", "ffab9f"),
                          "--text", c("on_surface", "ece2e0"), "--text-sp", c("on_surface", "ece2e0"),
                          "-l", "full,special,cyrillic", "--fn", "Roboto 20"],
                         start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    open(pf, "w").write(str(p.pid))


# ═════════════════════════ GTK: шар поверх усього ═════════════════════════
def gtk_setup():
    if os.path.exists(LAYER_LIB) and "layer-shell" not in os.environ.get("LD_PRELOAD", ""):
        os.environ["LD_PRELOAD"] = (LAYER_LIB + " " + os.environ.get("LD_PRELOAD", "")).strip()
        os.execv(sys.executable, [sys.executable] + sys.argv)
    import gi
    gi.require_version("Gtk", "4.0")
    gi.require_version("Gdk", "4.0")
    gi.require_version("Gtk4LayerShell", "1.0")
    from gi.repository import Gdk, Gtk, Gtk4LayerShell as LS
    return Gdk, Gtk, LS


def gdk_monitor(Gdk, name):
    ms = Gdk.Display.get_default().get_monitors()
    for i in range(ms.get_n_items()):
        m = ms.get_item(i)
        if m.get_connector() == name:
            return m
    return None


BASE_CSS = """
* { font-family: "Roboto", "JetBrainsMono Nerd Font Propo", sans-serif; }
.nf { font-family: "JetBrainsMono Nerd Font Propo"; font-size: 20px; color: @primary; }
button.nfbig { font-family: "JetBrainsMono Nerd Font Propo"; font-size: 26px; }
window.board { background: transparent; }
.card { background: alpha(@surface_container, 0.94); color: @on_surface; border-radius: 24px;
  border: 1px solid alpha(@outline_variant, .6); box-shadow: 0 4px 16px rgba(0,0,0,.35); padding: 10px; }
button.tool { min-width: 52px; min-height: 52px; border-radius: 999px; background: @surface_container_high;
  color: @on_surface; font-family: "JetBrainsMono Nerd Font Propo"; font-size: 22px; padding: 0; }
button.tool:hover { background: @surface_container_highest; }
button.tool.on { background: @primary; color: @on_primary; }
button.swatch { min-width: 40px; min-height: 40px; border-radius: 999px; padding: 0; border: 3px solid transparent; }
button.swatch.on { border-color: @on_surface; }
button.big { min-height: 56px; border-radius: 999px; padding: 0 22px; font-size: 18px; font-weight: 700;
  background: @surface_container_high; color: @on_surface; }
button.big.primary { background: @primary; color: @on_primary; }
.digits { font-size: 120px; font-weight: 800; color: @on_surface; font-feature-settings: "tnum"; }
.digits.warn { color: @tertiary; } .digits.done { color: @error; }
.timer-card.done { background: alpha(@error_container, 0.96); }
.label { color: @on_surface_variant; font-size: 16px; font-weight: 500; }
.title { font-size: 22px; font-weight: 700; color: @on_surface; }
button.fab { min-width: 64px; min-height: 64px; border-radius: 999px; background: @primary; color: @on_primary;
  font-family: "JetBrainsMono Nerd Font Propo"; font-size: 28px; padding: 0; box-shadow: 0 4px 12px rgba(0,0,0,.4); }
button.item { min-height: 56px; border-radius: 999px; padding: 0 18px; background: @surface_container_high;
  color: @on_surface; font-size: 17px; font-weight: 500; }
button.item:hover { background: @surface_container_highest; }
"""


def make_app(app_id, build, extra_css=""):
    Gdk, Gtk, LS = gtk_setup()
    from gi.repository import Gio
    app = Gtk.Application(application_id=app_id, flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)

    def on_cmd(a, cl):
        if a.get_windows():           # повторний запуск — закрити (як перемикач)
            a.quit(); return 0
        css = Gtk.CssProvider()
        try:
            pal = open(COLORS).read()
        except Exception:
            pal = ""
        css.load_from_string(pal + BASE_CSS + extra_css)
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        build(a, Gdk, Gtk, LS, cl.get_arguments()[2:])
        return 0
    app.connect("command-line", on_cmd)
    app.run(sys.argv)


# ═════════════════════════ [101] малювання поверх екрана ═════════════════════════
def draw_app():
    def build(app, Gdk, Gtk, LS, _args):
        import cairo
        from gi.repository import GLib
        P = palette()
        rgb = lambda hx: tuple(int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4))
        colors = [rgb(P.get("primary", "ffab9f")), (0.95, 0.26, 0.21), (0.13, 0.59, 0.95), (0.30, 0.69, 0.31),
                  (1.0, 0.76, 0.03), (1, 1, 1), (0.08, 0.08, 0.08)]
        st = {"tool": "pen", "color": colors[1], "strokes": [], "cur": None, "bg": "none", "pass": False}
        win = Gtk.ApplicationWindow(application=app, css_classes=["board"])
        LS.init_for_window(win); LS.set_namespace(win, "board-draw"); LS.set_layer(win, LS.Layer.OVERLAY)
        for e in (LS.Edge.TOP, LS.Edge.BOTTOM, LS.Edge.LEFT, LS.Edge.RIGHT):
            LS.set_anchor(win, e, True)
        LS.set_exclusive_zone(win, -1)
        LS.set_keyboard_mode(win, LS.KeyboardMode.EXCLUSIVE)
        mon = gdk_monitor(Gdk, board_output())
        if mon:
            LS.set_monitor(win, mon)
        ov = Gtk.Overlay()
        area = Gtk.DrawingArea(hexpand=True, vexpand=True)
        ov.set_child(area)

        def paint(_a, cr, w, h):
            if st["bg"] != "none":
                bgc = {"white": (1, 1, 1), "dark": rgb(P.get("surface", "130b0a")), "grid": (1, 1, 1)}[st["bg"]]
                cr.set_source_rgb(*bgc); cr.paint()
                if st["bg"] == "grid":
                    cr.set_source_rgba(0.2, 0.4, 0.8, 0.18); cr.set_line_width(1)
                    for x in range(0, w, 40):
                        cr.move_to(x + .5, 0); cr.line_to(x + .5, h)
                    for y in range(0, h, 40):
                        cr.move_to(0, y + .5); cr.line_to(w, y + .5)
                    cr.stroke()
            cr.set_line_cap(cairo.LINE_CAP_ROUND); cr.set_line_join(cairo.LINE_JOIN_ROUND)
            for s in st["strokes"] + ([st["cur"]] if st["cur"] else []):
                if len(s["pts"]) < 1:
                    continue
                if s["tool"] == "marker":
                    cr.set_source_rgba(*s["color"], 0.35); cr.set_line_width(28)
                else:
                    cr.set_source_rgba(*s["color"], 1); cr.set_line_width(5)
                x0, y0 = s["pts"][0]
                cr.move_to(x0, y0)
                if len(s["pts"]) == 1:
                    cr.line_to(x0 + .1, y0)
                for x, y in s["pts"][1:]:
                    cr.line_to(x, y)
                cr.stroke()
        area.set_draw_func(paint)

        def erase_at(x, y):
            r2 = 24 ** 2
            st["strokes"] = [s for s in st["strokes"] if not any((px - x) ** 2 + (py - y) ** 2 < r2 for px, py in s["pts"])]

        drag = Gtk.GestureDrag()          # мишка, перо й дотик
        start = {}

        def d_begin(_g, x, y):
            start["xy"] = (x, y)
            if st["tool"] == "eraser":
                erase_at(x, y)
            else:
                st["cur"] = {"tool": st["tool"], "color": st["color"], "pts": [(x, y)]}
            area.queue_draw()

        def d_update(_g, dx, dy):
            x, y = start["xy"][0] + dx, start["xy"][1] + dy
            if st["tool"] == "eraser":
                erase_at(x, y)
            elif st["cur"]:
                st["cur"]["pts"].append((x, y))
            area.queue_draw()

        def d_end(_g, _dx, _dy):
            if st["cur"]:
                st["strokes"].append(st["cur"]); st["cur"] = None
            area.queue_draw()
        drag.connect("drag-begin", d_begin); drag.connect("drag-update", d_update); drag.connect("drag-end", d_end)
        area.add_controller(drag)

        bar = Gtk.Box(spacing=8, css_classes=["card"], halign=Gtk.Align.CENTER, valign=Gtk.Align.END, margin_bottom=24)
        tools = {}

        def set_tool(t):
            st["tool"] = t
            for k, b in tools.items():
                (b.add_css_class if k == t else b.remove_css_class)("on")
        for key, icon, tip in (("pen", "󰏪", "Ручка"), ("marker", "󰸱", "Маркер"), ("eraser", "󰇾", "Гумка")):
            b = Gtk.Button(label=icon, css_classes=["tool"], tooltip_text=tip)
            b.connect("clicked", lambda _b, k=key: set_tool(k)); bar.append(b); tools[key] = b
        set_tool("pen")
        bar.append(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))
        sw = []
        prov = Gtk.CssProvider()
        prov.load_from_string("".join(f"button.sw{i} {{ background: rgb({int(c[0]*255)},{int(c[1]*255)},{int(c[2]*255)}); }}"
                                      for i, c in enumerate(colors)))
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1)
        for i, c in enumerate(colors):
            b = Gtk.Button(css_classes=["swatch", f"sw{i}"])

            def pick(_b, col=c, me=b):
                st["color"] = col
                for x in sw:
                    x.remove_css_class("on")
                me.add_css_class("on")
                if st["tool"] == "eraser":
                    set_tool("pen")
            b.connect("clicked", pick); bar.append(b); sw.append(b)
        sw[1].add_css_class("on")
        bar.append(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))

        def undo():
            if st["strokes"]:
                st["strokes"].pop(); area.queue_draw()

        def clear():
            st["strokes"].clear(); area.queue_draw()
        bgs = ["none", "white", "grid", "dark"]
        bg_icons = {"none": "󰋩", "white": "󰝤", "grid": "󰝘", "dark": "󰝥"}
        bgb = Gtk.Button(label=bg_icons["none"], css_classes=["tool"], tooltip_text="Тло: прозоре / біле / клітинка / темне")

        def cycle_bg(_b):
            st["bg"] = bgs[(bgs.index(st["bg"]) + 1) % len(bgs)]
            bgb.set_label(bg_icons[st["bg"]]); area.queue_draw()
        bgb.connect("clicked", cycle_bg)

        passb = Gtk.Button(label="󰆽", css_classes=["tool"], tooltip_text="Працювати з програмами під малюнком")

        def set_input_region():
            surf = win.get_surface()
            if not surf:
                return
            if st["pass"]:
                ok, r = bar.compute_bounds(win)
                if ok:
                    rect = cairo.RectangleInt(int(r.get_x()), int(r.get_y()), int(r.get_width()), int(r.get_height()))
                    surf.set_input_region(cairo.Region(rect))
            else:
                surf.set_input_region(None)

        def toggle_pass(_b):
            st["pass"] = not st["pass"]
            (passb.add_css_class if st["pass"] else passb.remove_css_class)("on")
            LS.set_keyboard_mode(win, LS.KeyboardMode.NONE if st["pass"] else LS.KeyboardMode.EXCLUSIVE)
            set_input_region()
        passb.connect("clicked", toggle_pass)

        def snapshot(_b):
            d = f"{subprocess.run(['xdg-user-dir', 'PICTURES'], capture_output=True, text=True).stdout.strip()}/Дошка"
            os.makedirs(d, exist_ok=True)
            f = f"{d}/{time.strftime('%F_%H-%M-%S')}.png"
            bar.set_visible(False)

            def shoot():
                subprocess.run(["grim", "-o", board_output(), f])
                bar.set_visible(True)
                notify("Знімок дошки збережено", f, "image-x-generic")
                return False
            GLib.timeout_add(250, shoot)
        for icon, tip, cb in (("󰕌", "Відмінити", lambda _b: undo()), ("󰆴", "Очистити", lambda _b: clear()),
                              (None, None, None), ("󰄀", "Зберегти знімок", snapshot), ("󰅖", "Закрити (Esc)", lambda _b: app.quit())):
            if icon is None:
                bar.append(bgb); bar.append(passb); continue
            b = Gtk.Button(label=icon, css_classes=["tool"], tooltip_text=tip)
            b.connect("clicked", cb); bar.append(b)
        ov.add_overlay(bar)
        win.set_child(ov)
        keys = Gtk.EventControllerKey()

        def on_key(_c, kv, _code, state):
            ctrl = state & Gdk.ModifierType.CONTROL_MASK
            if kv == Gdk.KEY_Escape:
                app.quit()
            elif ctrl and kv in (Gdk.KEY_z, Gdk.KEY_Cyrillic_ya):
                undo()
            elif kv == Gdk.KEY_Delete:
                clear()
            else:
                return False
            return True
        keys.connect("key-pressed", on_key)
        win.add_controller(keys)
        win.present()
    make_app("ua.pixel.BoardDraw", build)


# ═════════════════════════ [106] таймер уроку ═════════════════════════
def timer_app():
    def build(app, Gdk, Gtk, LS, args):
        from gi.repository import GLib
        win = Gtk.ApplicationWindow(application=app, css_classes=["board"])
        LS.init_for_window(win); LS.set_namespace(win, "board-timer"); LS.set_layer(win, LS.Layer.OVERLAY)
        LS.set_keyboard_mode(win, LS.KeyboardMode.ON_DEMAND)
        mon = gdk_monitor(Gdk, board_output())
        if mon:
            LS.set_monitor(win, mon)
        corners = [(LS.Edge.TOP, LS.Edge.RIGHT), (LS.Edge.TOP, LS.Edge.LEFT), (LS.Edge.BOTTOM, LS.Edge.LEFT),
                   (LS.Edge.BOTTOM, LS.Edge.RIGHT)]
        st = {"left": 0, "total": 0, "run": False, "corner": 0, "done": False}

        def place():
            for e in (LS.Edge.TOP, LS.Edge.BOTTOM, LS.Edge.LEFT, LS.Edge.RIGHT):
                LS.set_anchor(win, e, False)
            for e in corners[st["corner"]]:
                LS.set_anchor(win, e, True); LS.set_margin(win, e, 24)
        place()
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["card", "timer-card"])
        head = Gtk.Box(spacing=8)
        head.append(Gtk.Label(label="Таймер уроку", css_classes=["label"], hexpand=True, xalign=0))
        mv = Gtk.Button(label="󰆾", css_classes=["tool"], tooltip_text="Перемістити в інший кут")
        mv.connect("clicked", lambda *_: (st.update(corner=(st["corner"] + 1) % 4), place()))
        cl = Gtk.Button(label="󰅖", css_classes=["tool"], tooltip_text="Закрити")
        cl.connect("clicked", lambda *_: app.quit())
        head.append(mv); head.append(cl)
        card.append(head)
        digits = Gtk.Label(label="00:00", css_classes=["digits"])
        card.append(digits)
        presets = Gtk.Box(spacing=8, homogeneous=True)
        for m in (5, 10, 15, 20, 30, 45):
            b = Gtk.Button(label=f"{m}", css_classes=["big"], tooltip_text=f"{m} хвилин")
            b.connect("clicked", lambda _b, mm=m: start(mm * 60))
            presets.append(b)
        card.append(presets)
        ctl = Gtk.Box(spacing=8, homogeneous=True)
        minus = Gtk.Button(label="−1 хв", css_classes=["big"])
        playb = Gtk.Button(label="󰐊", css_classes=["big", "primary", "nfbig"])
        plus = Gtk.Button(label="+1 хв", css_classes=["big"])
        reset = Gtk.Button(label="↺", css_classes=["big"])
        for b in (minus, playb, plus, reset):
            ctl.append(b)
        card.append(ctl)
        win.set_child(card)

        def show():
            m, s = divmod(max(0, st["left"]), 60)
            digits.set_label(f"{m:02d}:{s:02d}")
            for c in ("warn", "done"):
                digits.remove_css_class(c)
            card.remove_css_class("done")
            if st["done"]:
                digits.add_css_class("done"); card.add_css_class("done")
            elif st["run"] and st["left"] <= 60:
                digits.add_css_class("warn")
            playb.set_label("󰏤" if st["run"] else "󰐊")

        def tick():
            if st["run"]:
                st["left"] -= 1
                if st["left"] <= 0:
                    st["run"] = False; st["done"] = True; st["left"] = 0
                    for _ in range(3):
                        subprocess.Popen(["pw-play", "/usr/share/sounds/freedesktop/stereo/complete.oga"])
                    osd("Час вийшов!", "alarm-symbolic")
            show()
            return True

        def start(sec):
            st.update(left=sec, total=sec, run=True, done=False); show()
        minus.connect("clicked", lambda *_: (st.update(left=max(0, st["left"] - 60)), show()))
        plus.connect("clicked", lambda *_: (st.update(left=st["left"] + 60, done=False), show()))
        playb.connect("clicked", lambda *_: (st.update(run=not st["run"] and st["left"] > 0), show()))
        reset.connect("clicked", lambda *_: (st.update(left=st["total"], run=False, done=False), show()))
        if args and args[0].isdigit():
            start(int(args[0]) * 60)
        show()
        GLib.timeout_add(1000, tick)
        win.present()
    make_app("ua.pixel.BoardTimer", build)


# ═════════════════════════ [108] плаваюча кнопка-меню ═════════════════════════
def menu_app():
    open(f"{RUN}/board-menu.pid", "w").write(str(os.getpid()))

    def build(app, Gdk, Gtk, LS, _args):
        win = Gtk.ApplicationWindow(application=app, css_classes=["board"])
        LS.init_for_window(win); LS.set_namespace(win, "board-menu"); LS.set_layer(win, LS.Layer.OVERLAY)
        LS.set_keyboard_mode(win, LS.KeyboardMode.NONE)
        mon = gdk_monitor(Gdk, board_output())
        if mon:
            LS.set_monitor(win, mon)
        s = load(SETTINGS, {"menu_top": 300})
        LS.set_anchor(win, LS.Edge.RIGHT, True); LS.set_anchor(win, LS.Edge.TOP, True)
        LS.set_margin(win, LS.Edge.RIGHT, 16); LS.set_margin(win, LS.Edge.TOP, s["menu_top"])
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, halign=Gtk.Align.END)
        items = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, css_classes=["card"], visible=False)

        def expand(on):
            items.set_visible(on)
            win.set_default_size(1, 1)        # згорнуте меню = лише кнопка (не перекриває кліки)

        def act(cmd):
            expand(False)
            subprocess.Popen([SELF] + cmd, start_new_session=True)
        for icon, label, cmd in (("󰏪", "Малювати", ["draw"]), ("󰔛", "Таймер", ["timer"]),
                                 ("󰌌", "Клавіатура", ["keyboard"]), ("󰐯", "Презентація", ["present", "toggle"]),
                                 ("󰍹", "Екран: дублювати / розширити", ["display"]), ("󰄀", "Скріншот", ["shot"]),
                                 ("󰆿", "Калібрування дотику", ["calibrate"]), ("󰅖", "Сховати кнопку", None)):
            b = Gtk.Button(css_classes=["item"])
            row = Gtk.Box(spacing=12)
            row.append(Gtk.Label(label=icon, css_classes=["nf"]))
            row.append(Gtk.Label(label=label, xalign=0))
            b.set_child(row)
            b.connect("clicked", (lambda _b, c=cmd: act(c)) if cmd else (lambda _b: app.quit()))
            items.append(b)
        fab = Gtk.Button(label="󰏫", css_classes=["fab"], halign=Gtk.Align.END, tooltip_text="Меню дошки (тягніть, щоб пересунути)")
        moved = {"v": False, "top": s["menu_top"]}
        drag = Gtk.GestureDrag()

        def d_up(_g, _dx, dy):
            if abs(dy) > 8:
                moved["v"] = True
                LS.set_margin(win, LS.Edge.TOP, max(0, int(moved["top"] + dy)))

        def d_end(_g, _dx, dy):
            if moved["v"]:
                moved["top"] = max(0, int(moved["top"] + dy))
                s2 = load(SETTINGS, {}); s2["menu_top"] = moved["top"]; save(SETTINGS, s2)
        drag.connect("drag-update", d_up); drag.connect("drag-end", d_end)
        fab.add_controller(drag)

        def click(_b):
            if moved["v"]:
                moved["v"] = False; return
            expand(not items.get_visible())
        fab.connect("clicked", click)
        box.append(fab); box.append(items)
        win.set_child(box)
        win.present()
    make_app("ua.pixel.BoardMenu", build)


# ═════════════════════════ [105] калібрування ═════════════════════════
def calibrate_app():
    def build(app, Gdk, Gtk, LS, _args):
        touch = touch_devices()
        win = Gtk.ApplicationWindow(application=app, css_classes=["board"])
        LS.init_for_window(win); LS.set_namespace(win, "board-calibrate"); LS.set_layer(win, LS.Layer.OVERLAY)
        for e in (LS.Edge.TOP, LS.Edge.BOTTOM, LS.Edge.LEFT, LS.Edge.RIGHT):
            LS.set_anchor(win, e, True)
        LS.set_exclusive_zone(win, -1)
        LS.set_keyboard_mode(win, LS.KeyboardMode.EXCLUSIVE)
        mon = gdk_monitor(Gdk, board_output())
        if mon:
            LS.set_monitor(win, mon)
        targets = [(0.1, 0.1), (0.9, 0.1), (0.9, 0.9), (0.1, 0.9)]
        st = {"i": 0, "taps": [], "w": 1, "h": 1}
        P = palette()
        prim = tuple(int(P.get("primary", "ffab9f")[i:i + 2], 16) / 255 for i in (0, 2, 4))
        area = Gtk.DrawingArea(hexpand=True, vexpand=True)

        def paint(_a, cr, w, h):
            st["w"], st["h"] = w, h
            cr.set_source_rgba(0.04, 0.03, 0.03, 0.92); cr.paint()
            cr.set_source_rgb(1, 1, 1)
            cr.select_font_face("Roboto"); cr.set_font_size(30)
            msg = (f"Торкніться центру хрестика ({st['i'] + 1} з 4)" if st["i"] < 4 else "Готово")
            if not touch:
                msg = "Сенсор дошки не знайдено — підключіть її кабелем USB (Esc — вийти)"
            ext = cr.text_extents(msg)
            cr.move_to((w - ext.width) / 2, h / 2); cr.show_text(msg)
            if st["i"] < 4 and touch:
                tx, ty = targets[st["i"]][0] * w, targets[st["i"]][1] * h
                cr.set_source_rgb(*prim); cr.set_line_width(4)
                cr.move_to(tx - 40, ty); cr.line_to(tx + 40, ty); cr.move_to(tx, ty - 40); cr.line_to(tx, ty + 40); cr.stroke()
                cr.arc(tx, ty, 18, 0, 6.3); cr.stroke()
        area.set_draw_func(paint)
        click = Gtk.GestureClick()

        def tap(_g, _n, x, y):
            if st["i"] >= 4 or not touch:
                return
            st["taps"].append((x / st["w"], y / st["h"])); st["i"] += 1
            area.queue_draw()
            if st["i"] == 4:
                finish()
        click.connect("pressed", tap)
        area.add_controller(click)

        def finish():
            import numpy as np
            # шукаємо афінну матрицю M: target = M · [tap_x, tap_y, 1]
            A = np.array([[tx, ty, 1] for tx, ty in st["taps"]])
            T = np.array(targets)
            Mx, *_ = np.linalg.lstsq(A, T[:, 0], rcond=None)
            My, *_ = np.linalg.lstsq(A, T[:, 1], rcond=None)
            m = " ".join(f"{v:.5f}" for v in (*Mx, *My))
            name = touch[0]
            rule = (f'# Калібрування дошки (board.py calibrate, {time.strftime("%F %H:%M")})\n'
                    f'ACTION=="add|change", KERNEL=="event[0-9]*", ATTRS{{name}}=="{name}", '
                    f'ENV{{LIBINPUT_CALIBRATION_MATRIX}}="{m}"\n')
            tmp = f"{RUN}/99-board-calibration.rules"
            open(tmp, "w").write(rule)
            ok = subprocess.run(["pkexec", "sh", "-c", f"install -m644 '{tmp}' /etc/udev/rules.d/99-board-calibration.rules"
                                 " && udevadm control --reload && udevadm trigger --subsystem-match=input"]).returncode == 0
            notify("Калібрування збережено" if ok else "Калібрування не збережено",
                   f"Матриця: {m}. Перепідключіть USB дошки, щоб застосувати." if ok else "Потрібен пароль адміністратора.",
                   "input-touchpad")
            app.quit()
        keys = Gtk.EventControllerKey()
        keys.connect("key-pressed", lambda _c, kv, *_: kv == Gdk.KEY_Escape and (app.quit() or True))
        win.add_controller(keys)
        win.set_child(area)
        win.present()
    make_app("ua.pixel.BoardCalibrate", build)


# ═════════════════════════ точка входу ═════════════════════════
def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "menu"
    if cmd == "daemon":
        daemon(adopt="--adopt" in sys.argv)
    elif cmd == "present":
        present(sys.argv[2] if len(sys.argv) > 2 else "toggle")
    elif cmd == "keyboard":
        keyboard()
    elif cmd == "draw":
        draw_app()
    elif cmd == "timer":
        timer_app()
    elif cmd == "menu":
        menu_app()
    elif cmd == "calibrate":
        calibrate_app()
    elif cmd == "shot":
        d = f"{run(['xdg-user-dir', 'PICTURES']).strip()}/Дошка"; os.makedirs(d, exist_ok=True)
        f = f"{d}/{time.strftime('%F_%H-%M-%S')}.png"
        time.sleep(0.3)
        if subprocess.run(["grim", "-o", board_output(), f]).returncode == 0:
            subprocess.Popen([f"{SC}/sound.sh", "shot"]); notify("Знімок екрана дошки", f, "image-x-generic")
    elif cmd == "display":
        out = board_output()
        if out.startswith(INTERNAL):
            notify("Дошку не підключено", "Під'єднайте дошку кабелем HDMI і USB")
        else:
            desc = next((m.get("description", "") for m in monitors() if m["name"] == out), "")
            choose_display(out, desc)
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
