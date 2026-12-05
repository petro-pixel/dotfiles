#!/usr/bin/env python3
# Налаштування Hyprland — аналог налаштувань GNOME для цього робочого столу.
# Зміни застосовуються одразу (hyprctl eval) і зберігаються:
#   ~/.config/hypr/settings.json  — що змінено в програмі
#   ~/.config/hypr/conf/user.lua  — згенерований Lua (підключений останнім у hyprland.lua)
import gi, inspect, json, os, re, shutil, subprocess, threading, platform, socket

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, GdkPixbuf, Gio, GLib, Gtk

H = os.path.expanduser("~")
HY = f"{H}/.config/hypr"
SC = f"{HY}/scripts"
STORE = f"{HY}/settings.json"
USERLUA = f"{HY}/conf/user.lua"
WAYBAR = f"{H}/.config/waybar/hyprland.jsonc"
SWAYNC = f"{H}/.config/swaync/config.json"
IDLE = f"{HY}/hypridle.conf"
TRAY = f"{HY}/conf/tray-apps.lua"
WALLS = f"{H}/Зображення/Шпалери"
APP_ID = "ua.pixel.HyprSettings"


# ───────────────────────── утиліти ─────────────────────────
def run(cmd, shell=False):
    try:
        return subprocess.run(cmd, shell=shell, capture_output=True, text=True, timeout=20).stdout.strip()
    except Exception:
        return ""


def spawn(cmd):
    subprocess.Popen(cmd if isinstance(cmd, list) else ["sh", "-c", cmd], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def bg(work, done=None):
    """work() у фоні, done(result) — у головному потоці."""
    def t():
        r = work()
        if done:
            GLib.idle_add(lambda: (done(r), False)[1])
    threading.Thread(target=t, daemon=True).start()


def getopt(key):
    try:
        d = json.loads(run(["hyprctl", "getoption", key, "-j"]))
    except Exception:
        return None
    for k in ("bool", "int", "float", "str"):
        if k in d:
            return d[k]
    if "css" in d:
        return int(str(d["css"])[0]) if d["css"] else 0
    return None


def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(round(v, 3)) if isinstance(v, float) else str(v)
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {lua(x)}" for k, x in v.items()) + " }"
    return json.dumps(str(v), ensure_ascii=False)


def nest(flat):
    out = {}
    for k, v in flat.items():
        cur = out
        parts = k.split(":")
        for p in parts[:-1]:
            cur = cur.setdefault(p, {})
        cur[parts[-1]] = v
    return out


def hypr_eval(code):
    run(["hyprctl", "eval", code])


def osd(text, icon="preferences-system"):
    spawn(["notify-send", "-a", "osd", "-u", "low", "-t", "1200",
           "-h", "string:x-canonical-private-synchronous:osd", "-i", icon, text])


# ───────────────────────── сховище ─────────────────────────
class Store:
    def __init__(self):
        try:
            self.d = json.load(open(STORE))
        except Exception:
            self.d = {}
        for k, dv in (("hypr", {}), ("devices", {}), ("monitors", {})):
            self.d.setdefault(k, dv)

    def save(self):
        json.dump(self.d, open(STORE, "w"), ensure_ascii=False, indent=2)
        self.write_lua()

    def write_lua(self):
        L = ["-- Згенеровано програмою «Налаштування» (hyprsettings.py). Не редагуй вручну —",
             "-- зміни перезапишуться. Скинути: видали цей файл і settings.json.", ""]
        if self.d["hypr"]:
            L.append(f"hl.config({lua(nest(self.d['hypr']))})")
        for name, sens in self.d["devices"].items():
            L.append(f"hl.device({lua({'name': name, 'sensitivity': sens})})")
        for name, m in self.d["monitors"].items():
            L.append(f"hl.monitor({lua(dict(output=name, **m))})")
        open(USERLUA, "w").write("\n".join(L) + "\n")

    def set_hypr(self, key, val):
        self.d["hypr"][key] = val
        self.save()
        hypr_eval(f"hl.config({lua(nest({key: val}))})")

    def reset(self, *prefixes):
        if not prefixes:
            self.d["hypr"].clear(); self.d["devices"].clear(); self.d["monitors"].clear()
        else:
            for k in [k for k in self.d["hypr"] if k.startswith(prefixes)]:
                del self.d["hypr"][k]
        self.save()
        run(["hyprctl", "reload"])


ST = Store()


# ───────────────────────── віджети-рядки ─────────────────────────
def group(title=None, desc=None):
    g = Adw.PreferencesGroup()
    if title:
        g.set_title(title)
    if desc:
        g.set_description(desc)
    return g


def switch(title, sub, get, setter):
    r = Adw.SwitchRow(title=title)
    if sub:
        r.set_subtitle(sub)
    r.set_active(bool(get()))
    r.connect("notify::active", lambda w, _: setter(w.get_active()))
    return r


def spin(title, sub, lo, hi, step, get, setter, digits=0):
    adj = Gtk.Adjustment(lower=lo, upper=hi, step_increment=step, page_increment=step * 5)
    r = Adw.SpinRow(title=title, adjustment=adj, digits=digits)
    if sub:
        r.set_subtitle(sub)
    v = get()
    r.set_value(v if v is not None else lo)
    pending = {"id": 0}

    def changed(w, _):
        if pending["id"]:
            GLib.source_remove(pending["id"])
        val = w.get_value()
        val = round(val, digits) if digits else int(val)
        pending["id"] = GLib.timeout_add(250, lambda: (setter(val), pending.update(id=0), False)[2])
    r.connect("notify::value", changed)
    return r


def combo(title, sub, options, get, setter):
    """options: [(label, value)]"""
    r = Adw.ComboRow(title=title, model=Gtk.StringList.new([o[0] for o in options]))
    if sub:
        r.set_subtitle(sub)
    cur = get()
    vals = [o[1] for o in options]
    if cur in vals:
        r.set_selected(vals.index(cur))
    r.connect("notify::selected", lambda w, _: setter(vals[w.get_selected()]) if w.get_selected() < len(vals) else None)
    return r


def slider(title, lo, hi, step, get, setter, icon=None, fmt=None):
    r = Adw.ActionRow(title=title)
    if icon:
        r.add_prefix(Gtk.Image.new_from_icon_name(icon))
    sc = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, lo, hi, step)
    sc.set_hexpand(True); sc.set_size_request(260, -1); sc.set_valign(Gtk.Align.CENTER)
    sc.set_draw_value(fmt is not None)
    if fmt:
        sc.set_format_value_func(lambda s, v: fmt(v))
        sc.set_value_pos(Gtk.PositionType.RIGHT)
    v = get()
    sc.set_value(v if v is not None else lo)
    pending = {"id": 0}

    def changed(s):
        if pending["id"]:
            GLib.source_remove(pending["id"])
        pending["id"] = GLib.timeout_add(120, lambda: (setter(s.get_value()), pending.update(id=0), False)[2])
    sc.connect("value-changed", changed)
    r.add_suffix(sc)
    r.scale = sc
    return r


def action(title, sub, cb, icon="go-next-symbolic", prefix=None):
    r = Adw.ActionRow(title=title, activatable=True)
    if sub:
        r.set_subtitle(sub)
    if prefix:
        r.add_prefix(Gtk.Image.new_from_icon_name(prefix))
    r.add_suffix(Gtk.Image.new_from_icon_name(icon))
    r.connect("activated", lambda *_: cb())
    return r


def info(title, value, copy=False):
    r = Adw.ActionRow(title=title)
    r.add_css_class("property")
    r.set_subtitle(str(value))
    r.set_subtitle_selectable(True)
    return r


def button(label, cb, css=None):
    b = Gtk.Button(label=label, valign=Gtk.Align.CENTER)
    if css:
        b.add_css_class(css)
    b.connect("clicked", lambda *_: cb())
    return b


def opt_switch(title, sub, key):
    return switch(title, sub, lambda: getopt(key), lambda v: ST.set_hypr(key, v))


def opt_spin(title, sub, key, lo, hi, step=1, digits=0):
    return spin(title, sub, lo, hi, step, lambda: getopt(key), lambda v: ST.set_hypr(key, v), digits)


# ───────────────────────── сторінки ─────────────────────────
class Page(Adw.PreferencesPage):
    title = ""
    icon = ""

    def __init__(self, win):
        super().__init__()
        self.win = win
        self.build()

    def build(self):
        pass

    def refresh(self):
        """перебудувати вміст (для сторінок зі станом системи)"""
        for g in list(self._groups()):
            self.remove(g)
        self.build()

    def _groups(self):
        # Adw.PreferencesPage не дає прямого списку груп — збираємо самі
        return getattr(self, "_g", [])

    def add(self, g):
        self.__dict__.setdefault("_g", []).append(g)
        super().add(g)

    def remove(self, g):
        self._g.remove(g)
        super().remove(g)

    def toast(self, text):
        self.win.toast(text)


# ── Мережа ──
class NetworkPage(Page):
    title, icon = "Wi‑Fi", "network-wireless-symbolic"

    def build(self):
        on = run(["nmcli", "radio", "wifi"]) == "enabled"
        g = group()
        g.add(switch("Wi‑Fi", None, lambda: on, self.toggle))
        self.add(g)
        self.nets = group("Доступні мережі")
        spinner = Adw.Spinner() if hasattr(Adw, "Spinner") else Gtk.Spinner(spinning=True)
        self.nets.set_header_suffix(button("Оновити", self.scan, "flat"))
        self.placeholder = Adw.ActionRow(title="Пошук мереж…")
        self.placeholder.add_prefix(spinner)
        self.nets.add(self.placeholder)
        self.add(self.nets)
        self.hogs = group("Хто використовує мережу", "Швидкість TCP-з'єднань кожної програми (ігри й відеодзвінки "
                          "через UDP рахуються лише в «Усього»)")
        self.add(self.hogs)
        self.hog_rows = []
        self.update_hogs()
        GLib.timeout_add_seconds(2, self.update_hogs)
        g2 = group()
        g2.add(action("Додаткові параметри мережі", "VPN, проксі, дротова мережа",
                      lambda: spawn([f"{SC}/settings.sh", "network"]), "adw-external-link-symbolic"))
        g2.add(action("Редактор з'єднань", None, lambda: spawn(["nm-connection-editor"]), "adw-external-link-symbolic"))
        self.add(g2)
        if on:
            self.scan()
        else:
            self.placeholder.set_title("Wi‑Fi вимкнено")

    def update_hogs(self):
        if not self.hogs.get_root():
            return False
        try:
            st = json.load(open(f"{os.environ.get('XDG_RUNTIME_DIR', '/tmp')}/gamecenter.json"))
            na = st.get("net_apps") or {}
        except Exception:
            na = {}

        def hr(b):
            return f"{b / 1e6:.1f} МБ/с" if b >= 1e6 else f"{b / 1e3:.0f} КБ/с" if b >= 1e3 else f"{b:.0f} Б/с"
        for r in self.hog_rows:
            self.hogs.remove(r)
        self.hog_rows = []
        rows = []
        if na.get("total"):
            rows.append(("network-transmit-receive-symbolic", "Усього", na["total"][0], na["total"][1]))
        for name, rx, tx in (na.get("apps") or [])[:8]:
            if rx + tx >= 200:
                rows.append(("application-x-executable-symbolic", name, rx, tx))
        if len(rows) <= 1:
            rows.append((None, "Зараз ніхто активно не качає", 0, 0))
        for icon, name, rx, tx in rows:
            r = Adw.ActionRow(title=GLib.markup_escape_text(name))
            if icon:
                th = Gtk.IconTheme.get_for_display(Gdk.Display.get_default())
                ic = name.lower() if th.has_icon(name.lower()) else icon
                r.add_prefix(Gtk.Image.new_from_icon_name(ic))
                lb = Gtk.Label(label=f"↓ {hr(rx)}   ↑ {hr(tx)}", css_classes=["dim-label", "numeric"])
                r.add_suffix(lb)
            else:
                r.add_css_class("dim-label")
            self.hogs.add(r); self.hog_rows.append(r)
        return True

    def toggle(self, v):
        run(["nmcli", "radio", "wifi", "on" if v else "off"])
        GLib.timeout_add(1500, lambda: (self.refresh(), False)[1])

    def scan(self):
        def work():
            out = run(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "auto"])
            known = set(run(["nmcli", "-t", "-f", "NAME", "con", "show"]).splitlines())
            seen, nets = set(), []
            for line in out.splitlines():
                p = re.split(r"(?<!\\):", line)
                if len(p) < 4 or not p[1] or p[1] in seen:
                    continue
                seen.add(p[1])
                nets.append((p[0] == "*", p[1].replace("\\:", ":"), int(p[2] or 0), p[3], p[1] in known))
            return sorted(nets, key=lambda n: (not n[0], -n[2]))
        bg(work, self.show_nets)

    def show_nets(self, nets):
        for r in getattr(self, "_rows", []):
            self.nets.remove(r)
        self._rows = []
        if self.placeholder.get_parent():
            self.nets.remove(self.placeholder)
        for active, ssid, sig, sec, known in nets[:15]:
            lvl = "excellent" if sig > 75 else "good" if sig > 50 else "ok" if sig > 25 else "weak"
            r = Adw.ActionRow(title=GLib.markup_escape_text(ssid), activatable=not active)
            r.add_prefix(Gtk.Image.new_from_icon_name(f"network-wireless-signal-{lvl}-symbolic"))
            sub = []
            if active: sub.append("Підключено")
            elif known: sub.append("Збережена")
            if sec and sec != "--": r.add_suffix(Gtk.Image.new_from_icon_name("system-lock-screen-symbolic"))
            if sub: r.set_subtitle(" · ".join(sub))
            if active:
                r.add_suffix(button("Відключити", lambda s=ssid: self.disconnect(s), "flat"))
            r.connect("activated", lambda _r, s=ssid, k=known, sc=sec: self.connect(s, k, sc))
            self.nets.add(r); self._rows.append(r)

    def disconnect(self, ssid):
        run(["nmcli", "con", "down", "id", ssid]); self.scan()

    def connect(self, ssid, known, sec):
        if known or not sec or sec == "--":
            self.toast(f"Підключення до {ssid}…")
            bg(lambda: subprocess.run(["nmcli", "dev", "wifi", "connect", ssid], capture_output=True, text=True),
               lambda r: (self.toast("Підключено" if r.returncode == 0 else "Не вдалося підключитися"), self.scan()))
            return
        d = Adw.AlertDialog(heading=f"Пароль для «{ssid}»")
        e = Gtk.PasswordEntry(show_peek_icon=True, activates_default=True)
        d.set_extra_child(e)
        d.add_response("cancel", "Скасувати"); d.add_response("ok", "Підключитися")
        d.set_response_appearance("ok", Adw.ResponseAppearance.SUGGESTED); d.set_default_response("ok")

        def resp(_d, rid):
            if rid != "ok": return
            pw = e.get_text()
            self.toast(f"Підключення до {ssid}…")
            bg(lambda: subprocess.run(["nmcli", "dev", "wifi", "connect", ssid, "password", pw], capture_output=True, text=True),
               lambda r: (self.toast("Підключено" if r.returncode == 0 else "Невірний пароль або помилка"), self.scan()))
        d.connect("response", resp)
        d.present(self.win)


# ── Bluetooth ──
class BluetoothPage(Page):
    title, icon = "Bluetooth", "bluetooth-active-symbolic"

    def build(self):
        on = "Powered: yes" in run(["bluetoothctl", "show"])
        g = group()
        g.add(switch("Bluetooth", None, lambda: on, self.toggle))
        self.add(g)
        devs = group("Пристрої")
        devs.set_header_suffix(button("Оновити", self.refresh, "flat"))
        paired = []
        for line in run(["bluetoothctl", "devices", "Paired"]).splitlines():
            p = line.split(" ", 2)
            if len(p) == 3:
                paired.append((p[1], p[2]))
        if not paired:
            devs.add(Adw.ActionRow(title="Немає спарених пристроїв"))
        for mac, name in paired:
            inf = run(["bluetoothctl", "info", mac])
            con = "Connected: yes" in inf
            icon = re.search(r"Icon: (\S+)", inf)
            bat = re.search(r"Battery Percentage: \S+ \((\d+)\)", inf)
            r = Adw.ActionRow(title=GLib.markup_escape_text(name))
            r.add_prefix(Gtk.Image.new_from_icon_name((icon.group(1) if icon else "bluetooth") + "-symbolic"))
            sub = ["Підключено" if con else "Не підключено"]
            if bat: sub.append(f"батарея {bat.group(1)}%")
            r.set_subtitle(" · ".join(sub))
            r.add_suffix(button("Відключити" if con else "Підключити",
                                lambda m=mac, c=con: self.conn(m, c), None if con else "suggested-action"))
            devs.add(r)
        self.add(devs)
        self.paired = {m for m, _ in paired}
        self.newg = group("Нові пристрої", "Переведіть пристрій у режим спарювання (зазвичай — затиснути кнопку живлення)")
        self.scan_btn = button("Шукати", self.scan, "flat")
        self.newg.set_header_suffix(self.scan_btn)
        self.new_rows = {}
        self.new_hint = Adw.ActionRow(title="Натисніть «Шукати», щоб знайти пристрої поруч")
        self.newg.add(self.new_hint)
        self.add(self.newg)

    def scan(self):
        if getattr(self, "scanning", False):
            return
        self.scanning = True
        self.scan_btn.set_label("Пошук…"); self.scan_btn.set_sensitive(False)
        self.new_hint.set_title("Шукаю пристрої поруч…")
        proc = subprocess.Popen(["bluetoothctl", "--timeout", "25", "scan", "on"],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        def poll():
            if not self.newg.get_root():          # сторінку закрили/перебудували
                proc.terminate(); self.scanning = False
                return False
            bg(lambda: run(["bluetoothctl", "devices"]), self.show_new)
            if proc.poll() is not None:
                self.scanning = False
                self.scan_btn.set_label("Шукати ще"); self.scan_btn.set_sensitive(True)
                if not self.new_rows:
                    self.new_hint.set_title("Нічого не знайдено — пристрій у режимі спарювання?")
                return False
            return True
        GLib.timeout_add(1500, poll)

    def show_new(self, out):
        for line in out.splitlines():
            p = line.split(" ", 2)
            if len(p) < 3 or p[1] in self.paired or p[1] in self.new_rows:
                continue
            mac, name = p[1], p[2]
            if name.replace("-", ":") == mac:      # безіменні маячки — шум
                continue
            inf = run(["bluetoothctl", "info", mac])
            icon = re.search(r"Icon: (\S+)", inf)
            r = Adw.ActionRow(title=GLib.markup_escape_text(name), subtitle=mac)
            r.add_prefix(Gtk.Image.new_from_icon_name((icon.group(1) if icon else "bluetooth") + "-symbolic"))
            b = button("Під'єднати", lambda m=mac, n=name: self.pair(m, n), "suggested-action")
            r.add_suffix(b)
            r.btn = b
            self.newg.add(r)
            self.new_rows[mac] = r
        if self.new_rows and self.new_hint.get_parent():
            self.newg.remove(self.new_hint)

    def pair(self, mac, name):
        r = self.new_rows.get(mac)
        if r:
            r.btn.set_sensitive(False); r.btn.set_label("Спарювання…")
        self.toast(f"Під'єднання до {name}…")

        def work():
            run(["bluetoothctl", "scan", "off"])
            ok = "successful" in run(["bluetoothctl", "--timeout", "20", "pair", mac]).lower() or \
                "Paired: yes" in run(["bluetoothctl", "info", mac])
            if ok:
                run(["bluetoothctl", "trust", mac])
                run(["bluetoothctl", "--timeout", "15", "connect", mac])
            return ok
        bg(work, lambda ok: (self.toast(f"{name} під'єднано" if ok else f"Не вдалося спарити {name}"), self.refresh()))

    def toggle(self, v):
        run(["bluetoothctl", "power", "on" if v else "off"])
        GLib.timeout_add(800, lambda: (self.refresh(), False)[1])

    def conn(self, mac, connected):
        self.toast("Відключення…" if connected else "Підключення…")
        bg(lambda: run(["bluetoothctl", "disconnect" if connected else "connect", mac]), lambda _: self.refresh())


# ── Звук ──
def wp_nodes(section):
    out, sec, res = run(["wpctl", "status"]), None, []
    in_audio = False
    for line in out.splitlines():
        s = line.strip("│ ├└─").strip()
        if line.startswith("Audio"): in_audio = True; continue
        if line.startswith("Video"): in_audio = False
        if not in_audio: continue
        if s.endswith(":"): sec = s[:-1]; continue
        if sec == section:
            m = re.match(r"(\*)?\s*(\d+)\.\s+(.+?)(?:\s+\[vol:.*\])?$", s)
            if m: res.append((m.group(2), m.group(3).strip(), bool(m.group(1))))
    return res


def wp_vol(dev):
    m = re.search(r"Volume: ([\d.]+)( \[MUTED\])?", run(["wpctl", "get-volume", dev]))
    return (float(m.group(1)) * 100, bool(m.group(2))) if m else (0, False)


class SoundPage(Page):
    title, icon = "Звук", "audio-speakers-symbolic"

    def build(self):
        for kind, sec, dev, icon in (("Вихід", "Sinks", "@DEFAULT_AUDIO_SINK@", "audio-volume-high-symbolic"),
                                     ("Вхід", "Sources", "@DEFAULT_AUDIO_SOURCE@", "audio-input-microphone-symbolic")):
            g = group(kind)
            nodes = wp_nodes(sec)
            if nodes:
                g.add(combo("Пристрій", None, [(n[1], n[0]) for n in nodes],
                            lambda n=nodes: next((x[0] for x in n if x[2]), None),
                            lambda v: (run(["wpctl", "set-default", v]), GLib.timeout_add(400, lambda: (self.refresh(), False)[1]))))
            vol, muted = wp_vol(dev)
            g.add(slider("Гучність", 0, 150 if kind == "Вихід" else 100, 1, lambda v=vol: v,
                         lambda v, d=dev: run(["wpctl", "set-volume", d, f"{v/100:.2f}"]), icon, lambda v: f"{int(v)}%"))
            g.add(switch("Вимкнути звук" if kind == "Вихід" else "Вимкнути мікрофон", None, lambda m=muted: m,
                         lambda v, d=dev: run(["wpctl", "set-mute", d, "1" if v else "0"])))
            self.add(g)
        self.build_bt()
        snd = read_kv(f"{HY}/sounds.conf", {"ENABLED": "1", "VOLUME": "0.6"})

        def save_snd(k, v):
            snd[k] = v
            write_kv(f"{HY}/sounds.conf", snd, "# Звуки системи (scripts/sound.sh) — змінюється в «Налаштування → Звук»\n")
        g = group("Звуки системи", "Сповіщення, USB, зарядка, скріншот, гучність — в одному стилі. "
                                   "В ігровому режимі й «Не турбувати» звучать лише важливі")
        g.add(switch("Звуки системи", None, lambda: snd["ENABLED"] == "1", lambda v: save_snd("ENABLED", "1" if v else "0")))
        g.add(slider("Гучність звуків", 10, 100, 5, lambda: float(snd["VOLUME"]) * 100,
                     lambda v: save_snd("VOLUME", f"{v / 100:.2f}"), "audio-volume-medium-symbolic", lambda v: f"{int(v)}%"))
        g.add(action("Перевірити", None, lambda: spawn([f"{SC}/sound.sh", "notify"]), "media-playback-start-symbolic"))
        self.add(g)
        self.apps = group("Програми", "Гучність кожної програми окремо")
        self.add(self.apps)
        self.recs = group("Мікрофон використовують")
        self.add(self.recs)
        self.app_rows, self.app_ids = [], None
        self.update_apps()
        GLib.timeout_add_seconds(2, self.update_apps)

    BT_NAMES = {"a2dp-sink": "Якісний звук (A2DP)", "a2dp-sink-sbc": "Якісний звук (SBC)",
                "a2dp-sink-sbc_xq": "Якісний звук (SBC-XQ)", "a2dp-sink-aac": "Якісний звук (AAC)",
                "a2dp-sink-aptx": "Якісний звук (aptX)", "a2dp-sink-ldac": "Якісний звук (LDAC)",
                "headset-head-unit": "Гарнітура з мікрофоном (mSBC)",
                "headset-head-unit-cvsd": "Гарнітура з мікрофоном (CVSD, гірше)", "off": "Вимкнено"}

    def build_bt(self):
        try:
            data = json.loads(run(["pw-dump"]) or "[]")
        except Exception:
            return
        for o in data:
            info = o.get("info") or {}
            props = info.get("props") or {}
            if not o.get("type", "").endswith(":Device") or props.get("device.api") != "bluez5":
                continue
            prm = info.get("params") or {}
            cur = ((prm.get("Profile") or [{}])[0]).get("name", "")
            profs = [(x.get("name"), x.get("index")) for x in prm.get("EnumProfile") or []
                     if x.get("available") != "no"]
            g = group(props.get("device.description") or "Bluetooth-навушники",
                      "У режимі гарнітури працює мікрофон навушників, але звук стає моно й глухим")
            opts = [(self.BT_NAMES.get(n, n), str(i)) for n, i in profs]
            cur_i = next((str(i) for n, i in profs if n == cur), None)
            g.add(combo("Режим", None, opts, lambda c=cur_i: c,
                        lambda v, d=o["id"]: (run(["wpctl", "set-profile", str(d), v]),
                                              GLib.timeout_add(1200, lambda: (self.refresh(), False)[1]))))
            self.add(g)

    def streams(self):
        try:
            data = json.loads(run(["pw-dump"]) or "[]")
        except Exception:
            return [], []
        play, rec = [], []
        for o in data:
            if not o.get("type", "").endswith(":Node"):
                continue
            p = (o.get("info") or {}).get("props") or {}
            cls, nm = p.get("media.class", ""), p.get("node.name", "")
            if nm.startswith(("soundpad", "output.soundpad", "input.soundpad")) or "loopback" in nm:
                continue
            app = p.get("application.name") or p.get("node.description") or nm
            item = (o["id"], app, p.get("media.name", ""), p.get("application.icon-name") or
                    (p.get("application.process.binary") or "").lower())
            if cls == "Stream/Output/Audio":
                play.append(item)
            elif cls == "Stream/Input/Audio" and not nm.startswith(("bluez", "alsa")):
                rec.append(item)
        return play, rec

    def update_apps(self):
        if not self.apps.get_root():
            return False                 # сторінку перебудовано — цей таймер більше не потрібен
        play, rec = self.streams()
        ids = ([x[0] for x in play], [x[0] for x in rec])
        if ids == self.app_ids:
            return True                  # не чіпаємо повзунки, поки набір програм той самий
        self.app_ids = ids
        for g, r in self.app_rows:
            g.remove(r)
        self.app_rows = []

        def icon_for(name):
            th = Gtk.IconTheme.get_for_display(Gdk.Display.get_default())
            return name if name and th.has_icon(name) else "application-x-executable-symbolic"

        for grp, items, empty, mx in ((self.apps, play, "Зараз жодна програма не відтворює звук", 150),
                                      (self.recs, rec, "Мікрофон ніхто не використовує", 100)):
            if not items:
                r = Adw.ActionRow(title=empty); r.add_css_class("dim-label")
                grp.add(r); self.app_rows.append((grp, r))
                continue
            for nid, app, media, ic in items:
                vol, muted = wp_vol(str(nid))
                r = slider(GLib.markup_escape_text(app), 0, mx, 1, lambda v=vol: v,
                           lambda v, d=str(nid): run(["wpctl", "set-volume", d, f"{v/100:.2f}"]),
                           None, lambda v: f"{int(v)}%")
                r.add_prefix(Gtk.Image.new_from_icon_name(icon_for(ic)))
                if media and media != app:
                    r.set_subtitle(GLib.markup_escape_text(media[:60]))
                mb = Gtk.ToggleButton(icon_name="audio-volume-muted-symbolic" if muted else "audio-volume-high-symbolic",
                                      active=muted, valign=Gtk.Align.CENTER, tooltip_text="Вимкнути звук програми")
                mb.add_css_class("flat")
                mb.connect("toggled", lambda b, d=str(nid): (run(["wpctl", "set-mute", d, "1" if b.get_active() else "0"]),
                           b.set_icon_name("audio-volume-muted-symbolic" if b.get_active() else "audio-volume-high-symbolic")))
                r.add_suffix(mb)
                grp.add(r); self.app_rows.append((grp, r))
        return True


# ── Вигляд ──
class AppearancePage(Page):
    title, icon = "Вигляд", "applications-graphics-symbolic"

    def build(self):
        g = group("Шпалери", "Колірна тема Material You генерується з вибраних шпалер")
        cur = ""
        try:
            cur = re.search(r"path\s*=\s*(.+)", open(f"{HY}/hyprpaper.conf").read()).group(1).strip()
        except Exception:
            pass
        fb = Gtk.FlowBox(selection_mode=Gtk.SelectionMode.NONE, max_children_per_line=4, min_children_per_line=2,
                         column_spacing=10, row_spacing=10, homogeneous=True)
        files = sorted(f for f in os.listdir(WALLS) if f.lower().endswith((".jpg", ".jpeg", ".png", ".webp"))) \
            if os.path.isdir(WALLS) else []
        for f in files:
            path = f"{WALLS}/{f}"
            pic = Gtk.Picture(content_fit=Gtk.ContentFit.COVER, can_shrink=True)
            pic.set_size_request(150, 94)
            fr = Gtk.Button(child=pic, tooltip_text=f)
            fr.add_css_class("wall")
            if os.path.realpath(path) == os.path.realpath(cur) if cur else False:
                fr.add_css_class("current")
            fr.connect("clicked", lambda _b, p=path: self.set_wall(p))
            fb.append(fr)
            bg(lambda p=path: GdkPixbuf.Pixbuf.new_from_file_at_scale(p, 300, 188, True),
               lambda pb, pic=pic: pic.set_pixbuf(pb) if pb else None)
        if not files:
            g.add(Adw.ActionRow(title=f"Немає зображень у {WALLS}"))
        else:
            g.add(fb)
        g.set_header_suffix(button("Відкрити теку", lambda: spawn(["xdg-open", WALLS]), "flat"))
        self.add(g)

        g = group("Кольори", "Material 3 Expressive — насичені акценти навіть на темних і сірих шпалерах")
        g.add(combo("Схема", None, [("Expressive — яскрава", "expressive"), ("Спокійна — як у шпалер", "calm")],
                    lambda: (open(SCHEME).read().strip() if os.path.exists(SCHEME) else "") or "expressive",
                    self.set_scheme))
        self.add(g)

        wa = read_kv(WALL_AUTO, {"MODE": "off", "INTERVAL": "60"})
        g = group("Автозміна шпалер", "Нові шпалери з теки разом із темою (не під час гри)")
        g.add(combo("Режим", None, [("Вимкнено", "off"), ("Через проміжок часу", "interval"),
                                    ("За часом доби — світлі вдень, темні ввечері", "daytime")],
                    lambda: wa["MODE"], lambda v: self.set_wa(wa, "MODE", v)))
        g.add(combo("Як часто", None, [("Кожні 15 хв", "15"), ("Кожні 30 хв", "30"), ("Щогодини", "60"),
                                       ("Кожні 2 год", "120"), ("Кожні 4 год", "240")],
                    lambda: wa["INTERVAL"], lambda v: self.set_wa(wa, "INTERVAL", v)))
        g.add(action("Змінити зараз", None, lambda: (self.toast("Генерую тему…"),
              bg(lambda: subprocess.run([f"{SC}/wallpaper-auto.sh", "now"]),
                 lambda r: (self.win.load_theme(), self.refresh()))), "media-playlist-shuffle-symbolic"))
        self.add(g)

        g = group("Вікна")
        g.add(opt_spin("Відступ між вікнами", None, "general:gaps_in", 0, 40))
        g.add(opt_spin("Відступ від країв екрана", None, "general:gaps_out", 0, 60))
        g.add(opt_spin("Товщина рамки", None, "general:border_size", 0, 8))
        g.add(opt_spin("Заокруглення кутів", None, "decoration:rounding", 0, 40))
        g.add(spin("Прозорість неактивних вікон", "1.0 — непрозорі", 0.5, 1.0, 0.02,
                   lambda: getopt("decoration:inactive_opacity"), lambda v: ST.set_hypr("decoration:inactive_opacity", v), 2))
        g.add(opt_switch("Притіняти неактивні вікна", None, "decoration:dim_inactive"))
        self.add(g)

        g = group("Ефекти")
        g.add(opt_switch("Анімації", None, "animations:enabled"))
        g.add(opt_switch("Розмиття під панелями й прозорими вікнами", "Вимкни, щоб зекономити батарею", "decoration:blur:enabled"))
        g.add(opt_spin("Сила розмиття", None, "decoration:blur:size", 1, 20))
        g.add(opt_spin("Проходи розмиття", "Більше — плавніше, але важче для відеокарти", "decoration:blur:passes", 1, 6))
        g.add(opt_switch("Тіні", None, "decoration:shadow:enabled"))
        self.add(g)

        g = group()
        g.add(action("Скинути вигляд до типового", None, lambda: (ST.reset("general:", "decoration:", "animations:"), self.refresh(), self.toast("Вигляд скинуто")), "edit-undo-symbolic"))
        self.add(g)

    def set_wa(self, wa, k, v):
        wa[k] = v
        write_kv(WALL_AUTO, wa, "# Автозміна шпалер (scripts/wallpaper-auto.sh; змінюється в «Налаштування → Вигляд»)\n"
                                "# MODE: off | interval (кожні INTERVAL хв) | daytime (світлі вдень 7–19, темні ввечері)\n")
        self.toast("Збережено")

    def set_scheme(self, v):
        open(SCHEME, "w").write(v + "\n")
        try:
            wp = json.load(open(f"{HY}/colors.json"))["wallpaper"]
        except Exception:
            self.toast("Не знайдено поточних шпалер"); return
        self.set_wall(wp)

    def set_wall(self, path):
        self.toast("Генерую тему…")
        bg(lambda: subprocess.run([f"{SC}/matyou.py", path], capture_output=True),
           lambda r: (self.win.load_theme(), self.refresh(),
                      self.toast("Тема оновлена" if r.returncode == 0 else "Помилка генерації теми")))


WALL_AUTO = f"{HY}/wallpaper-auto.conf"
SCHEME = f"{HY}/scheme.conf"          # matyou.py: expressive | calm


def read_kv(path, d):
    d = dict(d)
    try:
        for line in open(path):
            m = re.match(r"^([A-Z_]+)=(\S*)", line)
            if m: d[m[1]] = m[2]
    except OSError:
        pass
    return d


def write_kv(path, d, header=""):
    with open(path, "w") as f:
        f.write(header + "".join(f"{k}={v}\n" for k, v in d.items()))


# ── Екран ──
MONPY = f"{HY}/monitors/monitors.py"
MONSET = f"{HY}/monitors/settings.json"


def mon_settings():
    try:
        return json.load(open(MONSET))
    except Exception:
        return {}


def mon_settings_set(k, v):
    d = mon_settings(); d[k] = v
    os.makedirs(os.path.dirname(MONSET), exist_ok=True)
    json.dump(d, open(MONSET, "w"), ensure_ascii=False, indent=2)


class LayoutArea(Gtk.DrawingArea):
    """Схема моніторів: перетягнути прямокутник мишею, при відпусканні прилипає до сусіда."""
    def __init__(self, mons, on_change):
        super().__init__(content_height=240, hexpand=True)
        self.r = {m["name"]: [m["x"], m["y"], m["width"] / m["scale"], m["height"] / m["scale"]] for m in mons}
        self.desc = {m["name"]: f"{m['width']}×{m['height']}" for m in mons}
        self.on_change, self.drag, self.k = on_change, None, 1
        self.set_draw_func(self.paint)
        g = Gtk.GestureDrag()
        g.connect("drag-begin", self.begin); g.connect("drag-update", self.update); g.connect("drag-end", self.end)
        self.add_controller(g)

    def view(self, w, h):
        xs = [v for r in self.r.values() for v in (r[0], r[0] + r[2])]
        ys = [v for r in self.r.values() for v in (r[1], r[1] + r[3])]
        bw, bh = (max(xs) - min(xs)) or 1, (max(ys) - min(ys)) or 1
        self.k = min((w - 40) / bw, (h - 40) / bh)
        self.ox = (w - bw * self.k) / 2 - min(xs) * self.k
        self.oy = (h - bh * self.k) / 2 - min(ys) * self.k

    def paint(self, _a, cr, w, h):
        self.view(w, h)
        try:
            hx = json.load(open(f"{HY}/colors.json"))["primary"]
        except Exception:
            hx = "C7C0D5"
        fg = Gdk.RGBA(); fg.parse("#" + hx)
        for name, (x, y, rw, rh) in self.r.items():
            X, Y, W, Hh = self.ox + x * self.k, self.oy + y * self.k, rw * self.k, rh * self.k
            cr.set_source_rgba(fg.red, fg.green, fg.blue, 0.85 if name == self.drag else 0.55)
            r = 10
            cr.new_sub_path()
            for cx, cy, a in ((X + W - r, Y + r, -1.57), (X + W - r, Y + Hh - r, 0), (X + r, Y + Hh - r, 1.57), (X + r, Y + r, 3.14)):
                cr.arc(cx, cy, r, a, a + 1.57)
            cr.close_path(); cr.fill()
            cr.set_source_rgb(1, 1, 1)
            cr.select_font_face("Roboto"); cr.set_font_size(15)
            ext = cr.text_extents(name)
            cr.move_to(X + (W - ext.width) / 2, Y + Hh / 2 - 2); cr.show_text(name)
            cr.set_font_size(12)
            ext = cr.text_extents(self.desc[name])
            cr.move_to(X + (W - ext.width) / 2, Y + Hh / 2 + 16); cr.show_text(self.desc[name])

    def hit(self, px, py):
        for name, (x, y, rw, rh) in self.r.items():
            if self.ox + x * self.k <= px <= self.ox + (x + rw) * self.k and self.oy + y * self.k <= py <= self.oy + (y + rh) * self.k:
                return name

    def begin(self, _g, x, y):
        self.drag = self.hit(x, y) if len(self.r) > 1 else None
        if self.drag:
            self.start = list(self.r[self.drag])

    def update(self, _g, dx, dy):
        if self.drag:
            self.r[self.drag][0] = self.start[0] + dx / self.k
            self.r[self.drag][1] = self.start[1] + dy / self.k
            self.queue_draw()

    def end(self, _g, _dx, _dy):
        if not self.drag:
            return
        x, y, w, h = self.r[self.drag]
        best = None
        for name, (ox, oy, ow, oh) in self.r.items():      # найближча сторона сусіда
            if name == self.drag:
                continue
            for nx, ny in ((ox + ow, None), (ox - w, None), (None, oy - h), (None, oy + oh)):
                if nx is not None:
                    cy = min(max(y, oy - h + 1), oy + oh - 1)
                    if abs((cy + h / 2) - (oy + oh / 2)) < 60: cy = oy + (oh - h) / 2   # по центру — курсор не застрягає
                    cand = (abs(nx - x) + abs(cy - y), nx, cy)
                else:
                    cx = min(max(x, ox - w + 1), ox + ow - 1)
                    if abs((cx + w / 2) - (ox + ow / 2)) < 60: cx = ox + (ow - w) / 2
                    cand = (abs(ny - y) + abs(cx - x), cx, ny)
                if not best or cand[0] < best[0]:
                    best = cand
        if best:
            self.r[self.drag][0], self.r[self.drag][1] = round(best[1]), round(best[2])
        # нормалізація: лівий верхній кут схеми = 0,0
        mx = min(r[0] for r in self.r.values()); my = min(r[1] for r in self.r.values())
        for r in self.r.values():
            r[0] -= mx; r[1] -= my
        self.drag = None
        self.queue_draw()
        self.on_change({n: (int(r[0]), int(r[1])) for n, r in self.r.items()})


class DisplayPage(Page):
    title, icon = "Екран", "video-display-symbolic"

    def build(self):
        try:
            mons = json.loads(run(["hyprctl", "monitors", "-j"]))
        except Exception:
            mons = []
        g = group("Розташування", "Перетягніть монітор мишею — він прилипне до сусіда. Super+Alt+M — швидке меню "
                                  "(дублювати / розширити / лише один)." if len(mons) > 1 else
                  "Підключіть другий монітор — тут з'явиться схема для перетягування. Super+Alt+M — швидке меню.")
        self.pending = None
        apply_btn = button("Застосувати", lambda: self.apply_layout(mons), "suggested-action")
        apply_btn.set_sensitive(False)
        g.set_header_suffix(apply_btn)

        def changed(pos):
            self.pending = pos; apply_btn.set_sensitive(True)
        fr = Gtk.Frame(child=LayoutArea(mons, changed))
        fr.add_css_class("card")
        g.add(fr)
        self.add(g)
        for m in mons:
            g = group(f"{m['name']} — {m.get('make', '')} {m.get('model', '')}".strip())
            modes = list(dict.fromkeys(m.get("availableModes", [])))
            curmode = f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}Hz"
            if curmode not in modes: modes.insert(0, curmode)
            g.add(combo("Роздільність і частота", None, [(x.replace("@", "  ·  ").replace("Hz", " Гц"), x) for x in modes],
                        lambda c=curmode: c, lambda v, mm=m: self.set_mon(mm, mode=v.replace("Hz", ""))))
            scales = [1.0, 1.25, 1.5, 1.75, 2.0]
            cs = round(m["scale"], 2)
            if cs not in scales: scales.append(cs); scales.sort()
            g.add(combo("Масштаб", None, [(f"{int(s*100)} %", s) for s in scales], lambda c=cs: c,
                        lambda v, mm=m: self.set_mon(mm, scale=v)))
            g.add(combo("Поворот", None, [("Звичайний", 0), ("90° (портрет)", 1), ("180°", 2), ("270° (портрет)", 3)],
                        lambda c=m.get("transform", 0): c, lambda v, mm=m: self.set_mon(mm, transform=v)))
            if not m["name"].startswith(("eDP", "LVDS", "DSI")):
                ms = mon_settings()
                g.add(combo("Шпалери на цьому екрані", None,
                            [("Такі самі, як на ноутбуці", "same"), ("Свої", "own"), ("Панорама на обидва екрани", "panorama")],
                            lambda: ms.get("walls", "same"), lambda v: self.set_walls(v)))
                g.add(switch("Робочі столи 6–10 на цьому екрані", "Super+6…0 відкривають столи саме тут",
                             lambda: ms.get("split_workspaces", True),
                             lambda v: (mon_settings_set("split_workspaces", v), v and spawn([MONPY, "split"]))))
                g.add(info("Програми, що відкриваються тут", "Discord, Telegram, Spotify (список — у monitors/settings.json)"))
                ddc_f = f"{HY}/monitors/ddc-{m['name']}"
                g.add(slider("Яскравість (DDC/CI)", 0, 100, 5,
                             lambda f=ddc_f: float(open(f).read()) if os.path.exists(f) else 50,
                             lambda v, o=m["name"]: spawn([MONPY, "brightness", o, str(int(v))]),
                             "display-brightness-symbolic", lambda v: f"{int(v)}%"))
            self.add(g)

        g = group("Яскравість і колір")
        try:
            cur, mx = int(run(["brightnessctl", "g"])), int(run(["brightnessctl", "m"]))
            g.add(slider("Яскравість", 1, 100, 1, lambda: cur * 100 / mx,
                         lambda v: run(["brightnessctl", "-q", "set", f"{int(v)}%"]), "display-brightness-symbolic",
                         lambda v: f"{int(v)}%"))
        except ValueError:
            pass
        g.add(switch("Нічне світло", "Тепліші кольори ввечері", lambda: run([f"{SC}/nightlight.sh", "active"]) == "true",
                     lambda v: run([f"{SC}/nightlight.sh", "on" if v else "off"])))
        self.add(g)

    def set_walls(self, v):
        mon_settings_set("walls", v)
        if v != "own":
            spawn([MONPY, "walls"]); return
        d = Gtk.FileDialog(title="Шпалери для другого екрана")
        d.set_initial_folder(Gio.File.new_for_path(WALLS))

        def done(dd, res):
            try:
                f = dd.open_finish(res).get_path()
            except GLib.Error:
                return
            mon_settings_set("wall_ext", f); spawn([MONPY, "walls"]); self.toast("Шпалери другого екрана змінено")
        d.open(self.win, None, done)

    def apply_layout(self, mons):
        if not self.pending:
            return
        olds, news = [], []
        for m in mons:
            old = dict(output=m["name"], mode=f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}",
                       position=f"{m['x']}x{m['y']}", scale=m["scale"], transform=m.get("transform", 0))
            x, y = self.pending.get(m["name"], (m["x"], m["y"]))
            olds.append(old); news.append(dict(old, position=f"{x}x{y}"))
        for n in news:
            hypr_eval(f"hl.monitor({lua(n)})")
        self.confirm(olds, news, mons)

    def confirm(self, olds, news, mons):
        left = {"n": 15}
        d = Adw.AlertDialog(heading="Залишити це розташування?", body="Повернення до попереднього через 15 с")
        d.add_response("revert", "Повернути"); d.add_response("keep", "Залишити")
        d.set_response_appearance("keep", Adw.ResponseAppearance.SUGGESTED); d.set_close_response("revert")

        def tick():
            left["n"] -= 1
            if left["n"] <= 0:
                d.close(); return False
            d.set_body(f"Повернення до попереднього через {left['n']} с"); return True
        tid = GLib.timeout_add(1000, tick)

        def resp(_d, rid):
            GLib.source_remove(tid) if left["n"] > 0 else None
            if rid == "keep":
                prof = mon_settings().get("profiles", {})
                for n, m in zip(news, mons):
                    ST.d["monitors"][n["output"]] = {k: v for k, v in n.items() if k != "output"}
                    if not n["output"].startswith(("eDP", "LVDS", "DSI")):
                        prof[m.get("description") or n["output"]] = {"mode": "custom"}   # демон не перезаписує
                mon_settings_set("profiles", prof)
                ST.save(); spawn([MONPY, "walls"])
            else:
                for o in olds:
                    hypr_eval(f"hl.monitor({lua(o)})")
            GLib.timeout_add(500, lambda: (self.refresh(), False)[1])
        d.connect("response", resp)
        d.present(self.win)

    def set_mon(self, m, mode=None, scale=None, transform=None):
        old = dict(output=m["name"], mode=f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}",
                   position=f"{m['x']}x{m['y']}", scale=m["scale"], transform=m.get("transform", 0))
        new = dict(old)
        if mode: new["mode"] = mode
        if scale: new["scale"] = scale
        if transform is not None: new["transform"] = transform
        hypr_eval(f"hl.monitor({lua(new)})")
        left = {"n": 15}
        d = Adw.AlertDialog(heading="Залишити ці параметри екрана?",
                            body="Повернення до попередніх через 15 с")
        d.add_response("revert", "Повернути"); d.add_response("keep", "Залишити")
        d.set_response_appearance("keep", Adw.ResponseAppearance.SUGGESTED)
        d.set_close_response("revert")

        def tick():
            left["n"] -= 1
            if left["n"] <= 0:
                d.close(); return False
            d.set_body(f"Повернення до попередніх через {left['n']} с")
            return True
        tid = GLib.timeout_add(1000, tick)

        def resp(_d, rid):
            GLib.source_remove(tid) if left["n"] > 0 else None
            if rid == "keep":
                ST.d["monitors"][m["name"]] = {k: v for k, v in new.items() if k != "output"}
                ST.save()
            else:
                hypr_eval(f"hl.monitor({lua(old)})")
            GLib.timeout_add(500, lambda: (self.refresh(), False)[1])
        d.connect("response", resp)
        d.present(self.win)


# ── Клавіатура ──
LAYOUTS = [("Англійська (США)", "us"), ("Українська", "ua"), ("Англійська (Британія)", "gb"), ("Польська", "pl"),
           ("Німецька", "de"), ("Французька", "fr"), ("Іспанська", "es"), ("Чеська", "cz"), ("Італійська", "it"),
           ("Португальська", "pt"), ("Японська", "jp"), ("Російська", "ru")]
SWITCH_KEYS = [("Caps Lock", "grp:caps_toggle"), ("Alt + Shift", "grp:alt_shift_toggle"),
               ("Win + Пробіл", "grp:win_space_toggle"), ("Ctrl + Shift", "grp:ctrl_shift_toggle"),
               ("Правий Alt", "grp:toggle")]


class KeyboardPage(Page):
    title, icon = "Клавіатура", "input-keyboard-symbolic"

    def build(self):
        layouts = [x for x in (getopt("input:kb_layout") or "us").split(",") if x]
        g = group("Розкладки", "Порядок: перша — типова")
        names = dict((v, k) for k, v in LAYOUTS)
        for i, lay in enumerate(layouts):
            r = Adw.ActionRow(title=names.get(lay, lay), subtitle=lay)
            if len(layouts) > 1:
                b = Gtk.Button(icon_name="user-trash-symbolic", valign=Gtk.Align.CENTER, tooltip_text="Прибрати")
                b.add_css_class("flat")
                b.connect("clicked", lambda _b, l=lay: self.set_layouts([x for x in layouts if x != l]))
                r.add_suffix(b)
            if i > 0:
                up = Gtk.Button(icon_name="go-up-symbolic", valign=Gtk.Align.CENTER, tooltip_text="Вище")
                up.add_css_class("flat")
                up.connect("clicked", lambda _b, i=i: self.move(layouts, i))
                r.add_suffix(up)
            g.add(r)
        avail = [l for l in LAYOUTS if l[1] not in layouts]
        if avail:
            add = Adw.ComboRow(title="Додати розкладку", model=Gtk.StringList.new(["—"] + [a[0] for a in avail]))
            add.connect("notify::selected", lambda w, _: self.set_layouts(layouts + [avail[w.get_selected() - 1][1]])
                        if w.get_selected() > 0 else None)
            g.add(add)
        self.add(g)

        opts = getopt("input:kb_options") or ""
        cur = next((v for _, v in SWITCH_KEYS if v in opts), None)
        g = group("Перемикання")
        g.add(combo("Клавіша зміни мови", None, SWITCH_KEYS, lambda: cur, self.set_switch))
        self.add(g)

        g = group("Повтор клавіш")
        g.add(opt_spin("Затримка перед повтором", "мс", "input:repeat_delay", 150, 1000, 25))
        g.add(opt_spin("Швидкість повтору", "символів за секунду", "input:repeat_rate", 10, 80, 1))
        self.add(g)

        g = group()
        g.add(action("Шпаргалка гарячих клавіш", "Win + /", lambda: spawn([f"{SC}/keybinds.sh"]), "adw-external-link-symbolic"))
        self.add(g)

    def move(self, layouts, i):
        l = list(layouts); l[i - 1], l[i] = l[i], l[i - 1]; self.set_layouts(l)

    def set_layouts(self, l):
        ST.set_hypr("input:kb_layout", ",".join(l))
        GLib.idle_add(lambda: (self.refresh(), False)[1])

    def set_switch(self, key):
        opts = [o for o in (getopt("input:kb_options") or "").split(",") if o and not o.startswith("grp:")]
        opts.insert(0, key)
        if key == "grp:caps_toggle" and "grp_led:caps" not in opts: opts.append("grp_led:caps")
        if key != "grp:caps_toggle": opts = [o for o in opts if o != "grp_led:caps"]
        ST.set_hypr("input:kb_options", ",".join(opts))


# ── Миша й тачпад ──
class MousePage(Page):
    title, icon = "Миша й тачпад", "input-mouse-symbolic"

    def build(self):
        try:
            mice = [m["name"] for m in json.loads(run(["hyprctl", "devices", "-j"]))["mice"]]
        except Exception:
            mice = []
        known = set(ST.d["devices"]) | set(mice)
        g = group("Чутливість", "Окремо для кожного пристрою (від −1 до 1)")
        for name in sorted(known):
            pretty = ("Тачпад" if "touchpad" in name else "Тачпад (режим миші)" if name.startswith("elan")
                      else name.replace("-mouse", "").replace("-", " "))
            if name not in mice: pretty += " (не підключено)"
            sens = ST.d["devices"].get(name, 0.0)
            r = slider(pretty, -1, 1, 0.05, lambda s=sens: s, lambda v, n=name: self.set_sens(n, v),
                       "input-touchpad-symbolic" if "touchpad" in name else "input-mouse-symbolic", lambda v: f"{v:+.2f}")
            g.add(r)
        self.add(g)

        g = group("Миша")
        g.add(opt_switch("Природне прокручування", "Вміст рухається за пальцем", "input:natural_scroll"))
        g.add(combo("Фокус за курсором", None, [("Вимкнено", 0), ("Завжди", 1), ("Лише клавіатура", 2)],
                    lambda: getopt("input:follow_mouse"), lambda v: ST.set_hypr("input:follow_mouse", v)))
        self.add(g)

        g = group("Тачпад")
        g.add(opt_switch("Природне прокручування", None, "input:touchpad:natural_scroll"))
        g.add(opt_switch("Дотик — клік", None, "input:touchpad:tap_to_click"))
        g.add(opt_switch("Вимикати під час набору", None, "input:touchpad:disable_while_typing"))
        g.add(opt_switch("Клік двома пальцями — правий", None, "input:touchpad:clickfinger_behavior"))
        g.add(spin("Швидкість прокручування", None, 0.1, 2.0, 0.05,
                   lambda: getopt("input:touchpad:scroll_factor"), lambda v: ST.set_hypr("input:touchpad:scroll_factor", v), 2))
        self.add(g)

    def set_sens(self, name, v):
        v = round(v, 2)
        ST.d["devices"][name] = v; ST.save()
        hypr_eval(f"hl.device({lua({'name': name, 'sensitivity': v})})")


# ── Живлення ──
IDLE_STEPS = [("Ніколи", 0), ("1 хв", 60), ("2 хв", 120), ("2.5 хв", 150), ("5 хв", 300), ("10 хв", 600),
              ("15 хв", 900), ("20 хв", 1200), ("30 хв", 1800), ("1 год", 3600)]


def read_idle():
    d = {"dim": 0, "lock": 0, "off": 0, "suspend": 0}
    try:
        txt = open(IDLE).read()
    except Exception:
        return d
    for block in re.findall(r"listener\s*\{(.*?)\}", txt, re.S):
        t = re.search(r"timeout\s*=\s*(\d+)", block)
        if not t: continue
        t = int(t.group(1))
        if "brightnessctl -s" in block: d["dim"] = t
        elif "lock-session" in block: d["lock"] = t
        elif "dpms" in block: d["off"] = t
        elif "suspend" in block: d["suspend"] = t
    return d


def write_idle(d, suspend_on_ac):
    L = ["# Простій — генерує програма «Налаштування» (розділ «Живлення»)", "general {",
         "    lock_cmd = pidof hyprlock || hyprlock", "    before_sleep_cmd = loginctl lock-session",
         "    after_sleep_cmd = hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'", "    inhibit_sleep = 3", "}"]
    if d["dim"]:
        L += ["listener {                       # притушити екран", f"    timeout = {d['dim']}",
              "    on-timeout = brightnessctl -s set 10%", "    on-resume = brightnessctl -r", "}"]
    if d["lock"]:
        L += ["listener {                       # заблокувати", f"    timeout = {d['lock']}",
              "    on-timeout = loginctl lock-session", "}"]
    if d["off"]:
        L += ["listener {                       # вимкнути екран", f"    timeout = {d['off']}",
              "    on-timeout = hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'",
              "    on-resume = hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'", "}"]
    if d["suspend"]:
        cmd = "systemctl suspend" if suspend_on_ac else '[ "$(cat /sys/class/power_supply/ADP0/online)" = 0 ] && systemctl suspend'
        L += ["listener {                       # сон", f"    timeout = {d['suspend']}", f"    on-timeout = {cmd}", "}"]
    shutil.copy(IDLE, IDLE + ".bak") if os.path.exists(IDLE) and not os.path.exists(IDLE + ".bak") else None
    open(IDLE, "w").write("\n".join(L) + "\n")
    run("pkill -x hypridle; sleep 0.3", shell=True)
    spawn(["hypridle"])


GAME_AUTO_OFF = os.path.expanduser("~/.config/hypr/gamemode-auto.off")
POWER_AUTO = os.path.expanduser("~/.config/hypr/power-auto.conf")
ADP = "/sys/class/power_supply/ADP0/online"


def read_power_auto():
    d = {"AUTO": "1", "BAT_PROFILE": "power-saver", "AC_PROFILE": "performance", "BAT_LITE": "1"}
    if os.path.exists(POWER_AUTO):
        for line in open(POWER_AUTO):
            m = re.match(r"^([A-Z_]+)=(\S*)", line)
            if m and m[1] in d: d[m[1]] = m[2]
    return d


def write_power_auto(d):
    with open(POWER_AUTO, "w") as f:
        f.write("# Профілі живлення від зарядки (читають scripts/battery-monitor.sh і conf/power.lua;\n"
                "# змінюється в «Налаштування → Живлення»)\n")
        for k, v in d.items(): f.write(f"{k}={v}\n")


class PowerPage(Page):
    title, icon = "Живлення", "battery-good-symbolic"

    def build(self):
        bat = run("upower -e | grep -m1 BAT", shell=True)
        if bat:
            inf = run(["upower", "-i", bat])
            f = lambda k: (re.search(rf"{k}:\s+(.+)", inf) or [None, "—"])[1]
            g = group("Батарея")
            pct = f("percentage")
            lvl = Gtk.LevelBar(min_value=0, max_value=100, valign=Gtk.Align.CENTER, hexpand=True)
            try: lvl.set_value(float(pct.rstrip("%").replace(",", ".")))
            except ValueError: pass
            lvl.set_size_request(200, -1)
            r = Adw.ActionRow(title=pct, subtitle={"charging": "Заряджається", "discharging": "Розряджається",
                                                   "fully-charged": "Повністю заряджено"}.get(f("state"), f("state")))
            r.add_suffix(lvl); g.add(r)
            tt = f("time to empty") if "time to empty" in inf else f("time to full") if "time to full" in inf else None
            if tt: g.add(info("Залишилось часу", tt))
            g.add(info("Знос батареї", f("capacity")))
            self.add(g)

        g = group("Режим живлення")
        cur = run(["powerprofilesctl", "get"])
        g.add(combo("Режим", None, [("Енергозбереження", "power-saver"), ("Збалансований", "balanced"),
                                    ("Продуктивність", "performance")], lambda: cur,
                    lambda v: run([f"{SC}/power-profile.sh", "set", v])))
        self.add(g)

        idle = read_idle()
        self.idle = idle
        self.ac = "ADP0/online" not in (open(IDLE).read() if os.path.exists(IDLE) else "") and idle["suspend"] > 0
        g = group("Простій", "Що робити, коли комп'ютером не користуються")
        for key, title in (("dim", "Притушити екран"), ("lock", "Заблокувати"), ("off", "Вимкнути екран"),
                           ("suspend", "Сон")):
            opts = list(IDLE_STEPS)
            if idle[key] not in [o[1] for o in opts]:
                opts.append((f"{idle[key] // 60} хв {idle[key] % 60} с".replace(" 0 с", ""), idle[key]))
            g.add(combo(title, None, opts, lambda k=key: idle[k], lambda v, k=key: self.set_idle(k, v)))
        g.add(switch("Засинати й на зарядці", "Інакше сон лише від батареї", lambda: self.ac, self.set_ac))
        self.add(g)

        pa = read_power_auto()
        self.pa = pa
        profs = [("Енергозбереження", "power-saver"), ("Збалансований", "balanced"), ("Продуктивність", "performance")]
        g = group("Автоматично від зарядки", "Режим живлення сам змінюється, коли підключаєш або відключаєш зарядку")
        g.add(switch("Перемикати автоматично", None, lambda: pa["AUTO"] == "1", lambda v: self.set_pa("AUTO", "1" if v else "0")))
        g.add(combo("Від батареї", None, profs, lambda: pa["BAT_PROFILE"], lambda v: self.set_pa("BAT_PROFILE", v)))
        g.add(combo("На зарядці", None, profs, lambda: pa["AC_PROFILE"], lambda v: self.set_pa("AC_PROFILE", v)))
        g.add(switch("Без розмиття й тіней від батареї", "Економить заряд", lambda: pa["BAT_LITE"] == "1",
                     lambda v: self.set_pa("BAT_LITE", "1" if v else "0")))
        self.add(g)

        g = group("Ігровий режим", "Без анімацій і розмиття, «Продуктивність» і «Не турбувати» (Win+G)")
        g.add(switch("Вмикати автоматично в іграх", "Steam, Minecraft, Sober — після виходу все повертається",
                     lambda: not os.path.exists(GAME_AUTO_OFF), self.set_game_auto))
        self.add(g)

    def set_pa(self, k, v):
        self.pa[k] = v; write_power_auto(self.pa)
        if self.pa["AUTO"] == "1" and not os.path.exists(os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr-gamemode")):
            ac = (open(ADP).read().strip() if os.path.exists(ADP) else "1") == "1"
            run(["powerprofilesctl", "set", self.pa["AC_PROFILE" if ac else "BAT_PROFILE"]])
            run(["pkill", "-RTMIN+8", "-x", "waybar"])
        run(["hyprctl", "reload"])
        self.toast("Збережено")

    def set_game_auto(self, v):
        if v:
            if os.path.exists(GAME_AUTO_OFF): os.remove(GAME_AUTO_OFF)
        else:
            open(GAME_AUTO_OFF, "w").close()

    def set_idle(self, k, v):
        self.idle[k] = v; write_idle(self.idle, self.ac); self.toast("Збережено")

    def set_ac(self, v):
        self.ac = v; write_idle(self.idle, v)


# ── Панель (Waybar) ──
STATUS_MODULES = [("custom/phone", "Телефон (KDE Connect)"), ("custom/gamepad", "Контролер"),
                  ("custom/gamemode", "Ігровий режим"), ("custom/nightlight", "Нічне світло"),
                  ("custom/power-profile", "Режим живлення"), ("network", "Wi‑Fi / мережа"),
                  ("bluetooth", "Bluetooth"), ("pulseaudio", "Гучність"), ("backlight", "Яскравість"),
                  ("battery", "Батарея")]
OTHER_MODULES = [("modules-center", "custom/weather", "Погода"), ("modules-center", "mpris", "Плеєр (що грає)"), ("modules-left", "hyprland/window", "Назва вікна"),
                 ("modules-right", "hyprland/language", "Розкладка"), ("modules-right", "tray", "Трей"),
                 ("modules-right", "custom/notifications", "Кнопка сповіщень")]
DEFAULT_POS = {"mpris": ("modules-center", 1), "hyprland/window": ("modules-left", 3),
               "hyprland/language": ("modules-right", 1), "tray": ("modules-right", 3),
               "custom/notifications": ("modules-right", 4)}


QS_CFG = f"{H}/.config/quickshell/settings.json"
QS_DEFAULTS = {"position": "top", "height": 38, "opacity": 0.78, "workspaces": 5, "workspaceStyle": "numbers",
               "clock24": True, "clockSeconds": False, "clockDate": False, "titleWidth": 330, "modules": {}}
QS_MODULES = [
    ("Ліворуч", [("launcher", "Кнопка програм"), ("workspaces", "Робочі столи"), ("title", "Назва активного вікна")]),
    ("По центру", [("clock", "Годинник"), ("weather", "Погода"), ("media", "Що грає (музика, відео)")]),
    ("Значки стану", [("network", "Мережа"), ("bluetooth", "Bluetooth"), ("volume", "Гучність"),
                      ("brightness", "Яскравість"), ("battery", "Батарея")]),
    ("Праворуч", [("privacy", "Мікрофон / камера / екран у роботі"), ("recording", "Запис екрана"),
                  ("language", "Розкладка клавіатури"), ("tray", "Трей (значки програм)"),
                  ("games", "Ігровий центр (в ігровому режимі)"), ("mail", "Gmail (нові листи)"), ("notifications", "Сповіщення"),
                  ("settings", "Кнопка налаштувань"), ("power", "Кнопка живлення")]),
]


def shell_mode():
    try:
        return open(f"{HY}/shell.conf").read().strip() or "waybar"
    except OSError:
        return "waybar"


def lock_engine():
    try:
        return open(f"{HY}/lock-engine").read().strip() or "hyprlock"
    except OSError:
        return "hyprlock"


class PanelPage(Page):
    title, icon = "Панель", "view-app-grid-symbolic"

    # ── Quickshell (~/.config/quickshell/settings.json; бар стежить за файлом і змінюється одразу) ──
    def qs_load(self):
        try:
            c = json.load(open(QS_CFG))
        except Exception:
            c = {}
        return {**QS_DEFAULTS, **c, "modules": {**c.get("modules", {})}}

    def qs_set(self, k, v):
        c = self.qs_load(); c[k] = v
        os.makedirs(os.path.dirname(QS_CFG), exist_ok=True)
        json.dump(c, open(QS_CFG, "w"), ensure_ascii=False, indent=2)

    def qs_mod(self, k, v):
        c = self.qs_load(); c["modules"][k] = bool(v)
        json.dump(c, open(QS_CFG, "w"), ensure_ascii=False, indent=2)

    def set_shell(self, v):
        if v == shell_mode():
            return
        self.toast("Перемикаю оболонку…")
        threading.Thread(target=lambda: (subprocess.run([f"{SC}/shell.sh", v], capture_output=True),
                                         GLib.idle_add(self.refresh)), daemon=True).start()

    def set_lock(self, v):
        open(f"{HY}/lock-engine", "w").write(v + "\n")
        self.toast("Екран блокування: " + ("Quickshell" if v == "quickshell" else "hyprlock"))

    def build_shell_group(self):
        g = group("Оболонка", "Панель, сповіщення, OSD і меню")
        g.add(combo("Оболонка", None, [("Quickshell", "quickshell"), ("Waybar + SwayNC (стара)", "waybar")],
                    shell_mode, self.set_shell))
        if shell_mode() == "quickshell":
            g.add(combo("Екран блокування", "Перш ніж обрати Quickshell, перевірте пароль кнопкою нижче",
                        [("Quickshell", "quickshell"), ("hyprlock", "hyprlock")], lock_engine, self.set_lock))
            g.add(action("Перевірити екран блокування", "Заблокує й сам розблокує через 20 с — лише перевірка пароля",
                         lambda: spawn([f"{H}/.local/bin/qs", "ipc", "call", "lock", "test"]), "system-lock-screen-symbolic"))
        self.add(g)

    def build_qs(self):
        c = self.qs_load()
        g = group("Розміщення")
        g.add(combo("Положення панелі", None, [("Згори", "top"), ("Знизу", "bottom")],
                    lambda: c["position"], lambda v: self.qs_set("position", v)))
        g.add(spin("Висота", "пікселів", 28, 56, 2, lambda: c["height"], lambda v: self.qs_set("height", v)))
        g.add(slider("Непрозорість острівців", 0.3, 1.0, 0.02, lambda: c["opacity"],
                     lambda v: self.qs_set("opacity", round(v, 2)), fmt=lambda v: f"{v * 100:.0f}%"))
        self.add(g)

        g = group("Робочі столи")
        g.add(spin("Завжди показувати", "навіть порожні", 1, 10, 1, lambda: c["workspaces"],
                   lambda v: self.qs_set("workspaces", v)))
        g.add(combo("Вигляд", None, [("Номери", "numbers"), ("Крапки", "dots")],
                    lambda: c["workspaceStyle"], lambda v: self.qs_set("workspaceStyle", v)))
        self.add(g)

        g = group("Годинник", "Формат 24/12 год — у «Користувачі → Дата й час»")
        g.add(switch("Секунди", None, lambda: c["clockSeconds"], lambda v: self.qs_set("clockSeconds", v)))
        g.add(switch("Дата поруч із часом", "Напр. «пт, 4 груд  20:45»", lambda: c["clockDate"],
                     lambda v: self.qs_set("clockDate", v)))
        self.add(g)

        for title, mods in QS_MODULES:
            g = group(title)
            for k, label in mods:
                g.add(switch(label, None, lambda k=k: c["modules"].get(k, True), lambda v, k=k: self.qs_mod(k, v)))
            if title == "Ліворуч":
                g.add(spin("Ширина назви вікна", "пікселів", 120, 700, 10, lambda: c["titleWidth"],
                           lambda v: self.qs_set("titleWidth", v)))
            self.add(g)

        g = group()
        g.add(action("Скинути панель до початкового стану", None, self.qs_reset, "edit-undo-symbolic"))
        self.add(g)

    def qs_reset(self):
        try:
            os.remove(QS_CFG)
        except OSError:
            pass
        self.refresh(); self.toast("Панель скинуто")

    # ── Waybar (стара оболонка) ──
    def load(self):
        return json.load(open(WAYBAR))

    def save(self, c):
        if not os.path.exists(WAYBAR + ".orig"):
            shutil.copy(WAYBAR, WAYBAR + ".orig")
        json.dump(c, open(WAYBAR, "w"), ensure_ascii=False, indent=2)
        run(["pkill", "-SIGUSR2", "-x", "waybar"])

    def build(self):
        self.build_shell_group()
        if shell_mode() == "quickshell":
            self.build_qs()
        else:
            self.build_waybar()

    def build_waybar(self):
        c = self.load()
        st = c.get("group/status", {}).get("modules", [])
        g = group("Значки стану", "Що показувати в правому острівці")
        for key, title in STATUS_MODULES:
            if key in c or key in st:
                g.add(switch(title, None, lambda k=key: k in st, lambda v, k=key: self.toggle_status(k, v)))
        self.add(g)
        g = group("Інші елементи")
        for side, key, title in OTHER_MODULES:
            g.add(switch(title, None, lambda k=key, s=side: k in c.get(s, []),
                         lambda v, k=key, s=side: self.toggle_other(s, k, v)))
        self.add(g)
        g = group("Розміщення")
        g.add(combo("Положення панелі", None, [("Згори", "top"), ("Знизу", "bottom")],
                    lambda: c.get("position", "top"), self.set_pos))
        g.add(spin("Висота", "пікселів", 28, 56, 2, lambda: c.get("height", 38), lambda v: self.set_key("height", v)))
        self.add(g)
        g = group()
        g.add(action("Скинути панель до початкового стану", None, self.reset, "edit-undo-symbolic"))
        self.add(g)

    def toggle_status(self, key, on):
        c = self.load(); st = c["group/status"]["modules"]
        if on and key not in st:
            order = [k for k, _ in STATUS_MODULES]
            st.append(key); st.sort(key=lambda k: order.index(k) if k in order else 99)
        elif not on and key in st:
            st.remove(key)
        self.save(c)

    def toggle_other(self, side, key, on):
        c = self.load(); arr = c.setdefault(side, [])
        if on and key not in arr:
            arr.insert(min(DEFAULT_POS.get(key, (side, len(arr)))[1], len(arr)), key)
        elif not on and key in arr:
            arr.remove(key)
        self.save(c)

    def set_pos(self, v):
        c = self.load(); c["position"] = v
        if v == "bottom": c["margin-top"], c["margin-bottom"] = 0, 8
        else: c["margin-top"], c["margin-bottom"] = 8, 0
        self.save(c)

    def set_key(self, k, v):
        c = self.load(); c[k] = v; self.save(c)

    def reset(self):
        if os.path.exists(WAYBAR + ".orig"):
            shutil.copy(WAYBAR + ".orig", WAYBAR); run(["pkill", "-SIGUSR2", "-x", "waybar"])
            self.refresh(); self.toast("Панель скинуто")
        else:
            self.toast("Панель ще не змінювалась")


# ── Сповіщення ──
class NotificationsPage(Page):
    title, icon = "Сповіщення", "preferences-system-notifications-symbolic"

    def build(self):
        g = group()
        g.add(switch("Не турбувати", "Сповіщення не спливають, але зберігаються в центрі",
                     lambda: run([f"{H}/.config/hypr/scripts/notif.sh", "dnd-get"]) == "true",
                     lambda v: run([f"{H}/.config/hypr/scripts/notif.sh", "dnd-on" if v else "dnd-off"])))
        self.add(g)
        try:
            c = json.load(open(SWAYNC))
        except Exception:
            c = {}
        g = group("Спливаючі сповіщення")
        g.add(spin("Час показу", "секунд", 2, 30, 1, lambda: c.get("timeout", 6), lambda v: self.set("timeout", v)))
        g.add(combo("Положення", None, [("Праворуч угорі", "right"), ("Ліворуч угорі", "left"), ("По центру", "center")],
                    lambda: c.get("positionX", "right"), lambda v: self.set("positionX", v)))
        self.add(g)
        g = group()
        g.add(action("Відкрити центр сповіщень", "Win + N", lambda: spawn([f"{H}/.config/hypr/scripts/notif.sh", "toggle"]),
                     "adw-external-link-symbolic"))
        g.add(action("Очистити всі сповіщення", None, lambda: (run([f"{H}/.config/hypr/scripts/notif.sh", "clear"]), self.toast("Очищено")),
                     "edit-clear-all-symbolic"))
        self.add(g)

    def set(self, k, v):
        c = json.load(open(SWAYNC)); c[k] = v
        json.dump(c, open(SWAYNC, "w"), ensure_ascii=False, indent=2)
        if run(["pgrep", "-x", "swaync"]): run(["timeout", "3", "swaync-client", "-R"])   # Quickshell перечитує config.json сам


# ── Телефон ──
class PhonePage(Page):
    title, icon = "Телефон", "phone-symbolic"

    def build(self):
        if not shutil.which("kdeconnect-cli"):
            g = group(); g.add(Adw.ActionRow(title="KDE Connect не встановлено", subtitle="sudo apt install kdeconnect"))
            self.add(g); return
        isp = lambda d: run(["busctl", "--user", "get-property", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{d}",
                             "org.kde.kdeconnect.device", "isPaired"]) == "b true"
        paired = [l for l in run(["kdeconnect-cli", "-l", "--id-name-only"]).splitlines() if isp(l.split(" ")[0])]
        reach = set(run(["kdeconnect-cli", "-a", "--id-only"]).splitlines())
        g = group("Пристрої")
        g.set_header_suffix(button("Оновити", lambda: (run(["kdeconnect-cli", "--refresh"]), self.refresh()), "flat"))
        if not paired:
            g.add(Adw.ActionRow(title="Немає спарених телефонів",
                                subtitle="Встанови KDE Connect на телефон і спаруй через «Відкрити KDE Connect»"))
        for line in paired:
            did, _, name = line.partition(" ")
            on = did in reach
            p = lambda path, iface, prop: run(["busctl", "--user", "get-property", "org.kde.kdeconnect",
                                               f"/modules/kdeconnect/devices/{did}{path}",
                                               f"org.kde.kdeconnect.device{iface}", prop]).partition(" ")[2]
            sub = "У мережі" if on else "Не в мережі"
            if on:
                b = p("/battery", ".battery", "charge")
                if b: sub += f" · батарея {b}%" + (" (заряджається)" if p("/battery", ".battery", "isCharging") == "true" else "")
            r = Adw.ExpanderRow(title=GLib.markup_escape_text(name), subtitle=sub)
            r.add_prefix(Gtk.Image.new_from_icon_name("phone-symbolic"))
            if on:
                for t, cb in (("Знайти телефон (дзвінок)", lambda d=did: run(["kdeconnect-cli", "-d", d, "--ring"])),
                              ("Надіслати буфер обміну", lambda d=did: self.clip(d)),
                              ("Надіслати файли", lambda d=did: self.files(d)),
                              ("Повідомлення SMS", lambda: spawn(["kdeconnect-sms"]))):
                    r.add_row(action(t, None, cb))
            g.add(r)
        self.add(g)
        g = group()
        g.add(action("Відкрити KDE Connect", "Спарювання, плагіни, дозволи", lambda: spawn(["kdeconnect-app"]),
                     "adw-external-link-symbolic"))
        self.add(g)

    def clip(self, did):
        t = run(["wl-paste", "--no-newline"])
        if t: run(["kdeconnect-cli", "-d", did, "--share-text", t]); self.toast("Надіслано")
        else: self.toast("Буфер обміну порожній")

    def files(self, did):
        dlg = Gtk.FileDialog(title="Надіслати на телефон")

        def done(d, res):
            try:
                fl = d.open_multiple_finish(res)
            except GLib.Error:
                return
            for i in range(fl.get_n_items()):
                run(["kdeconnect-cli", "-d", did, "--share", fl.get_item(i).get_path()])
            self.toast(f"Надіслано файлів: {fl.get_n_items()}")
        dlg.open_multiple(self.win, None, done)


# ── Автозапуск ──
class StartupPage(Page):
    title, icon = "Автозапуск", "system-run-symbolic"

    def build(self):
        g = group("Програми в треї при вході", "Запускаються згорнутими після входу в систему")
        try:
            lines = open(TRAY).read().splitlines()
        except Exception:
            lines = []
        found = False
        for i, line in enumerate(lines):
            m = re.match(r'^(\s*)(--\s*)?(".*?"),\s*(?:--\s*(.*))?$', line)
            if not m: continue
            found = True
            name = (m.group(4) or m.group(3)).strip()
            g.add(switch(name, m.group(3).strip('"'), lambda e=not m.group(2): e, lambda v, i=i: self.toggle(i, v)))
        if not found:
            g.add(Adw.ActionRow(title="Список порожній"))
        self.add(g)
        g = group()
        g.add(action("Редагувати список", "conf/tray-apps.lua", lambda: spawn(["xdg-open", TRAY]), "document-edit-symbolic"))
        self.add(g)

    def toggle(self, i, on):
        lines = open(TRAY).read().splitlines()
        m = re.match(r'^(\s*)(--\s*)?(.*)$', lines[i])
        lines[i] = m.group(1) + ("" if on else "-- ") + m.group(3)
        open(TRAY, "w").write("\n".join(lines) + "\n")
        if on:
            cmd = re.match(r'\s*"(.*?)"', m.group(3))
            if cmd: spawn(cmd.group(1))
        self.toast("Збережено")


# ── Клавіші ──
KEYNAMES = {"SUPER": "Win", "SHIFT": "Shift", "CTRL": "Ctrl", "ALT": "Alt", "Return": "Enter", "slash": "/",
            "Escape": "Esc", "space": "Пробіл", "Tab": "Tab", "left": "←", "right": "→", "up": "↑", "down": "↓",
            "Print": "PrtSc", "comma": ",", "period": ".", "minus": "−", "equal": "=", "grave": "`"}
KEYREMAP_FILE = f"{HY}/conf/keyremap.lua"
MODS = {"SUPER": 64, "CTRL": 4, "ALT": 8, "SHIFT": 1}
MOD_KEYS = {"Super_L", "Super_R", "Shift_L", "Shift_R", "Control_L", "Control_R", "Alt_L", "Alt_R",
            "Meta_L", "Meta_R", "ISO_Level3_Shift", "Hyper_L", "Hyper_R", "Caps_Lock", "ISO_Next_Group"}


def read_remap():
    try:
        return dict(re.findall(r'\["(.+?)"\]\s*=\s*"(.*?)"', open(KEYREMAP_FILE).read()))
    except OSError:
        return {}


def write_remap(d):
    lines = ["-- Згенеровано програмою «Налаштування → Гарячі клавіші». Скинути: видали цей файл.",
             "KEYREMAP = {"]
    lines += [f'    ["{k}"] = "{v}",' for k, v in sorted(d.items())]
    lines.append("}")
    open(KEYREMAP_FILE, "w").write("\n".join(lines) + "\n")


def show_keys(key):
    return " + ".join(KEYNAMES.get(k, k) for k in key.split(" + "))


def combo_mask(key):
    parts = key.split(" + ")
    return sum(MODS.get(p.upper(), 0) for p in parts[:-1]), parts[-1].lower()


class KeysPage(Page):
    title, icon = "Гарячі клавіші", "preferences-desktop-keyboard-shortcuts-symbolic"

    def build(self):
        cats = {}
        self.remap = read_remap()
        try:
            for m in re.finditer(r'\["(.+?)"\]\s*=\s*"(.+?)"', open(f"{HY}/conf/binds-desc.lua").read()):
                key, desc = m.group(1), m.group(2).split("|")
                cats.setdefault(desc[0], []).append((key, desc))
        except Exception:
            pass
        g = group(None, "Клікни на дію, щоб змінити клавіші. Змінені позначені крапкою.")
        self.add(g)
        for cat, items in cats.items():
            g = group(cat)
            for key, desc in items:
                text = desc[1] if len(desc) > 1 else desc[0]
                editable = len(desc) <= 2 and "mouse" not in key
                cur = self.remap.get(key, key)
                shown = desc[2] if len(desc) > 2 else show_keys(cur)
                r = Adw.ActionRow(title=GLib.markup_escape_text(text), activatable=editable)
                box = Gtk.Box(spacing=4, valign=Gtk.Align.CENTER)
                if key in self.remap:
                    dot = Gtk.Label(label="●"); dot.add_css_class("accent"); box.append(dot)
                for k in shown.split(" + "):
                    l = Gtk.Label(label=k); l.add_css_class("keycap"); box.append(l)
                r.add_suffix(box)
                if editable:
                    r.connect("activated", lambda _r, k=key, t=text: self.edit(k, t))
                g.add(r)
            self.add(g)
        g = group()
        if self.remap:
            g.add(action("Скинути всі зміни клавіш", None, self.reset_all, "edit-undo-symbolic"))
        g.add(action("Редагувати клавіші вручну", "conf/keybinds.lua", lambda: spawn(["xdg-open", f"{HY}/conf/keybinds.lua"]),
                     "document-edit-symbolic"))
        self.add(g)

    def reset_all(self):
        write_remap({}); run(["hyprctl", "reload"]); self.refresh(); self.toast("Клавіші скинуто")

    # ── запис нової комбінації ──
    def edit(self, key, text):
        self.cap = None
        dlg = Adw.AlertDialog(heading="Нова комбінація",
                              body=f"Натисни нові клавіші для «{text}».\nEsc — скасувати.")
        dlg.add_response("cancel", "Скасувати")
        if key in self.remap:
            dlg.add_response("default", f"Як було ({show_keys(key)})")
        dlg.add_response("save", "Зберегти")
        dlg.set_response_appearance("save", Adw.ResponseAppearance.SUGGESTED)
        dlg.set_response_enabled("save", False)
        dlg.set_close_response("cancel")
        lbl = Gtk.Label(label="…"); lbl.add_css_class("title-2"); lbl.set_margin_top(6)
        dlg.set_extra_child(lbl)
        ctl = Gtk.EventControllerKey(); ctl.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        ctl.connect("key-pressed", self.on_key, dlg, lbl, key)
        dlg.add_controller(ctl)
        # Hyprland не перехоплює клавіші, поки відкрите вікно (+ запобіжник на 30 с)
        run(["hyprctl", "dispatch", 'hl.dsp.submap("keycapture")'])
        spawn("sleep 30; hyprctl submap | grep -q keycapture && hyprctl dispatch 'hl.dsp.submap(\"reset\")'")
        dlg.connect("response", self.on_response, key)
        dlg.present(self.win)

    def on_key(self, ctl, keyval, keycode, state, dlg, lbl, key):
        name = Gdk.keyval_name(keyval) or ""
        if name in MOD_KEYS:
            return True
        mods = []
        if state & Gdk.ModifierType.SUPER_MASK: mods.append("SUPER")
        if state & Gdk.ModifierType.CONTROL_MASK: mods.append("CTRL")
        if state & Gdk.ModifierType.ALT_MASK: mods.append("ALT")
        if state & Gdk.ModifierType.SHIFT_MASK: mods.append("SHIFT")
        if name == "Escape" and not mods:
            dlg.close(); return True
        # клавіша з першої розкладки без Shift (щоб не було «exclam» чи кирилиці)
        base = keyval
        ok, keys, vals = self.win.get_display().map_keycode(keycode)
        if ok:
            for k, v in zip(keys, vals):
                if k.group == 0 and k.level == 0:
                    base = v; break
        kn = Gdk.keyval_name(Gdk.keyval_to_lower(base)) or name
        kn = kn.upper() if len(kn) == 1 else {"Left": "left", "Right": "right", "Up": "up", "Down": "down"}.get(kn, kn)
        combo = " + ".join(mods + [kn])
        lbl.set_label(show_keys(combo))
        clash = self.conflict(combo, key)
        if clash:
            dlg.set_body(f"Ця комбінація вже зайнята: {clash}.\nНатисни іншу або Esc.")
            dlg.set_response_enabled("save", False); self.cap = None
        else:
            dlg.set_body("Зберегти цю комбінацію?")
            dlg.set_response_enabled("save", True); self.cap = combo
        return True

    def conflict(self, combo, key):
        mask, k = combo_mask(combo)
        own = combo_mask(self.remap.get(key, key))
        if (mask, k) == own:
            return None
        try:
            binds = json.loads(run(["hyprctl", "binds", "-j"]) or "[]")
        except ValueError:
            binds = []
        for bd in binds:
            if bd.get("submap") not in ("", None): continue
            if bd.get("modmask") == mask and str(bd.get("key", "")).lower() == k:
                d = bd.get("description") or ""
                return d.split("|")[1] if "|" in d else (d or bd.get("arg") or "інша дія")
        return None

    def on_response(self, dlg, resp, key):
        run(["hyprctl", "dispatch", 'hl.dsp.submap("reset")'])
        if resp == "save" and self.cap:
            if self.cap == key: self.remap.pop(key, None)
            else: self.remap[key] = self.cap
        elif resp == "default":
            self.remap.pop(key, None)
        else:
            return
        write_remap(self.remap)
        run(["hyprctl", "reload"])
        self.refresh(); self.toast("Клавіші змінено")


# ── Програми типово ──
DEFAULT_TYPES = [
    ("Браузер", "web-browser-symbolic", ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"]),
    ("Пошта", "mail-unread-symbolic", ["x-scheme-handler/mailto"]),
    ("Файли", "folder-symbolic", ["inode/directory"]),
    ("Фото", "image-x-generic-symbolic", ["image/jpeg", "image/png", "image/webp", "image/gif", "image/bmp"]),
    ("Відео", "video-x-generic-symbolic", ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime"]),
    ("Музика", "audio-x-generic-symbolic", ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4"]),
    ("Текст", "text-x-generic-symbolic", ["text/plain"]),
    ("PDF", "x-office-document-symbolic", ["application/pdf"]),
]
TERMINALS = ["foot", "kitty", "alacritty", "wezterm", "ghostty", "ptyxis", "gnome-terminal", "konsole", "xterm"]
KEYBINDS = f"{HY}/conf/keybinds.lua"


def keybinds_var(name, value=None):
    s = open(KEYBINDS).read()
    m = re.search(rf'^local {name}\s*=\s*"(.*?)"', s, re.M)
    if value is None:
        return m.group(1) if m else ""
    if m:
        s = s[:m.start(1)] + value + s[m.end(1):]
        open(KEYBINDS, "w").write(s)
        run(["hyprctl", "reload"])


class DefaultAppsPage(Page):
    title, icon = "Програми типово", "starred-symbolic"

    def build(self):
        g = group("Чим відкривати", "Програма, яка відкриває посилання й файли цього типу")
        for title, icon, mimes in DEFAULT_TYPES:
            apps, seen = [], set()
            for m in mimes[:1]:
                for a in Gio.AppInfo.get_all_for_type(m):
                    if a.get_id() not in seen and a.should_show():
                        seen.add(a.get_id()); apps.append(a)
            if not apps:
                continue
            cur = Gio.AppInfo.get_default_for_type(mimes[0], False)
            if cur and cur.get_id() not in seen:
                apps.insert(0, cur)
            r = combo(title, None, [(a.get_display_name(), a.get_id()) for a in apps],
                      lambda c=cur: c.get_id() if c else None,
                      lambda v, ms=mimes, t=title, al=apps: self.set_default(v, ms, t, al))
            r.add_prefix(Gtk.Image.new_from_icon_name(icon))
            g.add(r)
        self.add(g)

        g = group("Термінал", "Відкривається на Win+Enter")
        terms = [t for t in TERMINALS if shutil.which(t)]
        cur = keybinds_var("terminal")
        if cur and cur not in terms: terms.insert(0, cur)
        r = combo("Термінал", None, [(t, t) for t in terms], lambda: cur, self.set_terminal)
        r.add_prefix(Gtk.Image.new_from_icon_name("utilities-terminal-symbolic"))
        g.add(r)
        self.add(g)

    def set_default(self, app_id, mimes, title, apps):
        app = next((a for a in apps if a.get_id() == app_id), None)
        if not app: return
        try:
            for m in mimes:
                app.set_as_default_for_type(m)
        except GLib.Error as e:
            self.toast(f"Не вдалося: {e.message}"); return
        if title == "Файли" and app.get_executable():   # Win+E
            keybinds_var("files", os.path.basename(app.get_executable()))
        self.toast(f"{title}: {app.get_display_name()}")

    def set_terminal(self, t):
        keybinds_var("terminal", t); self.toast(f"Термінал: {t}")


# ── Користувач і час ──
# пошук, набраний не в тій розкладці: qwerty ↔ ЙЦУКЕН
_EN = "qwertyuiop[]asdfghjkl;'zxcvbnm,.`"
_UA = "йцукенгшщзхїфівапролджєячсмитьбю'"
EN2UA = str.maketrans(_EN, _UA)
UA2EN = str.maketrans(_UA, _EN)
CLOCK_24 = ("{:%H:%M}", "{:%A, %d %B %Y  %H:%M}")
CLOCK_12 = ("{:%I:%M %p}", "{:%A, %d %B %Y  %I:%M %p}")


def accounts_user():
    out = run(["gdbus", "call", "--system", "--dest", "org.freedesktop.Accounts", "--object-path",
               "/org/freedesktop/Accounts", "--method", "org.freedesktop.Accounts.FindUserByName", os.environ.get("USER", "")])
    m = re.search(r"'(/org/freedesktop/Accounts/User\d+)'", out)
    return m.group(1) if m else None


def accounts_call(method, arg):
    u = accounts_user()
    if not u: return False
    r = subprocess.run(["gdbus", "call", "--system", "--dest", "org.freedesktop.Accounts", "--object-path", u,
                        "--method", f"org.freedesktop.Accounts.User.{method}", arg], capture_output=True, text=True)
    return r.returncode == 0


class UsersPage(Page):
    title, icon = "Користувач і час", "avatar-default-symbolic"

    def build(self):
        user = os.environ.get("USER", "")
        name = (run(["getent", "passwd", user]).split(":") + [""] * 5)[4].split(",")[0]
        icon = f"/var/lib/AccountsService/icons/{user}"
        g = group()
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, halign=Gtk.Align.CENTER, margin_bottom=6)
        av = Adw.Avatar(size=112, text=name or user, show_initials=True)
        if os.path.exists(icon):
            try: av.set_custom_image(Gdk.Texture.new_from_filename(icon))
            except GLib.Error: pass
        box.append(av)
        box.append(button("Змінити фото", self.pick_avatar, "pill"))
        g.add(box)
        self.add(g)

        g = group("Обліковий запис")
        e = Adw.EntryRow(title="Ім'я (у привітанні на екрані блокування)", text=name, show_apply_button=True)
        e.connect("apply", lambda w: self.set_name(w.get_text()))
        g.add(e)
        g.add(info("Користувач", user))
        self.add(g)

        g = group("Дата й час")
        td = lambda p: run(["timedatectl", "show", "-p", p, "--value"])
        g.add(switch("Автоматичний час", "Синхронізація з інтернетом (NTP)", lambda: td("NTP") == "yes",
                     lambda v: self.td(["set-ntp", "true" if v else "false"])))
        zones = run(["timedatectl", "list-timezones"]).split("\n") or ["UTC"]
        cur = td("Timezone")
        r = Adw.ComboRow(title="Часовий пояс", model=Gtk.StringList.new(zones), enable_search=True,
                         expression=Gtk.PropertyExpression.new(Gtk.StringObject, None, "string"))
        if cur in zones: r.set_selected(zones.index(cur))
        r.connect("notify::selected", lambda w, _: self.td(["set-timezone", zones[w.get_selected()]])
                  if zones[w.get_selected()] != td("Timezone") else None)
        g.add(r)
        try:
            if shell_mode() == "quickshell":   # у Quickshell формат береться з його settings.json
                q = json.load(open(QS_CFG)) if os.path.exists(QS_CFG) else {}
                fmt = CLOCK_24[0] if q.get("clock24", True) else CLOCK_12[0]
            else:
                fmt = json.load(open(WAYBAR)).get("clock", {}).get("format", CLOCK_24[0])
        except Exception:
            fmt = CLOCK_24[0]
        g.add(combo("Формат часу", "На панелі й екрані блокування", [("24-годинний (14:30)", "24"), ("12-годинний (2:30 PM)", "12")],
                    lambda: "12" if "%I" in fmt else "24", self.set_clock))
        g.add(info("Зараз", GLib.DateTime.new_now_local().format("%d.%m.%Y  %H:%M")))
        self.add(g)

    def td(self, args):
        def done(r):
            self.toast("Збережено" if r.returncode == 0 else "Не вдалося (потрібен пароль?)")
        threading.Thread(target=lambda: (lambda r: GLib.idle_add(done, r))(
            subprocess.run(["timedatectl"] + args, capture_output=True, text=True)), daemon=True).start()

    def set_name(self, name):
        self.toast("Ім'я змінено" if accounts_call("SetRealName", name) else "Не вдалося змінити ім'я")

    def set_clock(self, v):
        f, alt = CLOCK_12 if v == "12" else CLOCK_24
        try:
            c = json.load(open(WAYBAR))
            c.setdefault("clock", {}).update({"format": f, "format-alt": alt})
            if not os.path.exists(WAYBAR + ".orig"):
                shutil.copy(WAYBAR, WAYBAR + ".orig")
            json.dump(c, open(WAYBAR, "w"), ensure_ascii=False, indent=2)
            run(["pkill", "-SIGUSR2", "-x", "waybar"])
            try:   # Quickshell: панель і його екран блокування
                q = json.load(open(QS_CFG)) if os.path.exists(QS_CFG) else {}
                q["clock24"] = v != "12"
                os.makedirs(os.path.dirname(QS_CFG), exist_ok=True)
                json.dump(q, open(QS_CFG, "w"), ensure_ascii=False, indent=2)
            except Exception:
                pass
            lock = f"{HY}/hyprlock.conf"
            s = open(lock).read()
            s = re.sub(r"(text = cmd\[update:1000\] date \+)%[HI]", r"\g<1>" + ("%I" if v == "12" else "%H"), s)
            open(lock, "w").write(s)
            self.toast("Збережено")
        except Exception as e:
            self.toast(f"Помилка: {e}")

    def pick_avatar(self):
        dlg = Gtk.FileDialog(title="Фото користувача")
        flt = Gtk.FileFilter(); flt.set_name("Зображення"); flt.add_mime_type("image/*")
        store = Gio.ListStore.new(Gtk.FileFilter); store.append(flt); dlg.set_filters(store)

        def done(d, res):
            try: f = d.open_finish(res)
            except GLib.Error: return
            face = f"{H}/.face"
            r = subprocess.run(["magick", f.get_path(), "-auto-orient", "-resize", "512x512^", "-gravity", "center",
                                "-extent", "512x512", f"png:{face}"], capture_output=True)
            if r.returncode != 0:
                self.toast("Не вдалося відкрити зображення"); return
            if accounts_call("SetIconFile", face):
                self.toast("Фото змінено"); GLib.timeout_add(500, lambda: (self.refresh(), False)[1])
            else:
                self.toast("Збережено в ~/.face (AccountsService не прийняв)")
        dlg.open(self.win, None, done)


# ── Про систему ──
class AboutPage(Page):
    title, icon = "Про систему", "computer-symbolic"

    def build(self):
        osr = dict(re.findall(r'^(\w+)="?(.*?)"?$', open("/etc/os-release").read(), re.M))
        cpu = (re.search(r"model name\s*:\s*(.+)", open("/proc/cpuinfo").read()) or [None, "?"])[1]
        mem = int(re.search(r"MemTotal:\s+(\d+)", open("/proc/meminfo").read()).group(1)) / 1024 / 1024
        gpu = [re.sub(r".*: ", "", l) for l in run("lspci | grep -E 'VGA|3D|Display'", shell=True).splitlines()]
        du = shutil.disk_usage(H)
        try: model = open("/sys/class/dmi/id/product_version").read().strip()
        except Exception: model = ""
        hv = run(["hyprctl", "version"]).split("\n")[0].split(" built")[0]
        g = group()
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, margin_top=6, margin_bottom=12)
        img = Gtk.Image.new_from_icon_name("computer-symbolic"); img.set_pixel_size(72); img.add_css_class("hero")
        t = Gtk.Label(label=socket.gethostname()); t.add_css_class("title-1")
        st = Gtk.Label(label=model or osr.get("PRETTY_NAME", "")); st.add_css_class("dim-label")
        for w in (img, t, st): box.append(w)
        g.add(box)
        self.add(g)
        g = group("Система")
        for t, v in (("Операційна система", osr.get("PRETTY_NAME", "Linux")), ("Робоче середовище", hv),
                     ("Ядро", platform.release()), ("Процесор", cpu), ("Пам'ять", f"{mem:.1f} ГБ"),
                     ("Графіка", ", ".join(gpu) or "?"),
                     ("Диск (домашня тека)", f"{(du.total - du.free) / 1e9:.0f} з {du.total / 1e9:.0f} ГБ зайнято")):
            g.add(info(t, v))
        self.add(g)
        g = group("Інше")
        g.add(action("Більше налаштувань (GNOME)", "Користувачі, дата й час, принтери, програми типово…",
                     lambda: spawn([f"{SC}/settings.sh"]), "adw-external-link-symbolic"))
        g.add(action("Скинути всі зміни цієї програми", "Повертає конфіг Hyprland до вмісту файлів conf/*.lua",
                     self.reset_all, "edit-undo-symbolic"))
        self.add(g)

    def reset_all(self):
        d = Adw.AlertDialog(heading="Скинути всі налаштування?",
                            body="Вигляд, введення, екрани й чутливість повернуться до значень із конфігу.")
        d.add_response("cancel", "Скасувати"); d.add_response("reset", "Скинути")
        d.set_response_appearance("reset", Adw.ResponseAppearance.DESTRUCTIVE)
        d.connect("response", lambda _d, r: (ST.reset(), self.toast("Скинуто")) if r == "reset" else None)
        d.present(self.win)


PAGES = [("Підключення", [NetworkPage, BluetoothPage, PhonePage]),
         ("Пристрої", [SoundPage, DisplayPage, KeyboardPage, MousePage, PowerPage]),
         ("Робочий стіл", [AppearancePage, PanelPage, NotificationsPage, StartupPage, KeysPage, DefaultAppsPage]),
         ("", [UsersPage, AboutPage])]


# ───────────────────────── вікно ─────────────────────────
class Window(Adw.ApplicationWindow):
    def __init__(self, app, start=None):
        super().__init__(application=app, title="Налаштування", default_width=980, default_height=700)
        self.set_size_request(360, 400)
        self.css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), self.css,
                                                  Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        self.load_theme()

        self.toasts = Adw.ToastOverlay()
        split = Adw.NavigationSplitView(min_sidebar_width=230, max_sidebar_width=280)
        self.split = split

        # бічна панель
        lb = Gtk.ListBox(selection_mode=Gtk.SelectionMode.SINGLE)
        lb.add_css_class("navigation-sidebar")
        lb.set_header_func(self.header)
        self.classes = []
        for sec, classes in PAGES:
            for cls in classes:
                row = Gtk.ListBoxRow()
                row.section = sec
                box = Gtk.Box(spacing=12, margin_top=8, margin_bottom=8, margin_start=6)
                box.append(Gtk.Image.new_from_icon_name(cls.icon))
                box.append(Gtk.Label(label=cls.title, xalign=0))
                row.set_child(box)
                lb.append(row)
                self.classes.append(cls)
        sv = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, child=lb, vexpand=True)
        stv = Adw.ToolbarView()
        sh = Adw.HeaderBar()
        sh.set_title_widget(Adw.WindowTitle(title="Налаштування"))
        stv.add_top_bar(sh)
        # пошук по налаштуваннях (Ctrl+F)
        self.search = Gtk.SearchEntry(placeholder_text="Пошук налаштувань", margin_start=10, margin_end=10,
                                      margin_bottom=6)
        self.search.connect("search-changed", self.on_search)
        self.search.connect("activate", lambda *_: self.open_result(None, self.results.get_row_at_index(0)))
        self.search.connect("stop-search", lambda *_: self.search.set_text(""))
        stv.add_top_bar(self.search)
        self.results = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
        self.results.add_css_class("navigation-sidebar")
        self.results.connect("row-activated", self.open_result)
        self.results.set_placeholder(Gtk.Label(label="Нічого не знайдено", margin_top=24, css_classes=["dim-label"]))
        self.sstack = Gtk.Stack(transition_type=Gtk.StackTransitionType.CROSSFADE)
        self.sstack.add_named(sv, "nav")
        self.sstack.add_named(Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, child=self.results,
                                                 vexpand=True), "res")
        stv.set_content(self.sstack)
        sc = Gtk.ShortcutController(scope=Gtk.ShortcutScope.GLOBAL)
        sc.add_shortcut(Gtk.Shortcut.new(Gtk.ShortcutTrigger.parse_string("<Control>f"),
                                         Gtk.CallbackAction.new(lambda *_: self.search.grab_focus() or True)))
        self.add_controller(sc)
        self.index = None
        split.set_sidebar(Adw.NavigationPage(title="Налаштування", child=stv))

        # вміст
        self.ctv = Adw.ToolbarView()
        self.chead = Adw.HeaderBar()
        self.ctitle = Adw.WindowTitle()
        self.chead.set_title_widget(self.ctitle)
        self.ctv.add_top_bar(self.chead)
        self.content = Adw.NavigationPage(title="", child=self.ctv)
        split.set_content(self.content)
        self.pages = {}

        self.toasts.set_child(split)
        self.set_content(self.toasts)

        bp = Adw.Breakpoint.new(Adw.BreakpointCondition.parse("max-width: 640sp"))
        bp.add_setter(split, "collapsed", True)
        self.add_breakpoint(bp)

        lb.connect("row-selected", self.select)
        self.lb = lb
        self.goto(start)

    def goto(self, name):
        names = [c.__name__.lower().replace("page", "") for c in self.classes]
        self.lb.select_row(self.lb.get_row_at_index(names.index(name) if name in names else 0))

    def header(self, row, before):
        if before is None or before.section != row.section:
            if before is not None:
                row.set_header(Gtk.Separator(margin_top=6, margin_bottom=6))
                return
        row.set_header(None)

    def select(self, lb, row):
        if not row: return
        cls = self.classes[row.get_index()]
        if cls not in self.pages:
            self.pages[cls] = cls(self)
        else:
            self.pages[cls].refresh() if cls in (NetworkPage, BluetoothPage, SoundPage, PhonePage, PowerPage,
                                                 DisplayPage, NotificationsPage) else None
        self.ctv.set_content(self.pages[cls])
        self.ctitle.set_title(cls.title)
        self.content.set_title(cls.title)
        self.split.set_show_content(True)

    def toast(self, text):
        self.toasts.add_toast(Adw.Toast(title=text, timeout=2))

    # ── пошук ──
    def build_index(self):
        """Назви налаштувань беремо прямо з коду сторінок (рядки з кирилицею) + описи клавіш."""
        idx, seen = [], set()
        cyr = re.compile("[а-яіїєґА-ЯІЇЄҐ]")
        for cls in self.classes:
            items = [cls.title]
            try:
                src = inspect.getsource(cls)
                src = re.sub(r"(toast|note)\((?:[^()]|\([^()]*\))*\)", "", src)
                items += re.findall(r'"([^"\\{}\n%]{3,70})"', src)
            except (OSError, TypeError):
                pass
            if cls is DefaultAppsPage:
                items += [t for t, _, _ in DEFAULT_TYPES]
            if cls is PanelPage:
                items += [t for _, t in STATUS_MODULES] + [t for _, _, t in OTHER_MODULES]
            if cls is KeysPage:
                try:
                    items += [d.split("|")[1] for d in re.findall(r'=\s*"(.+?)"', open(f"{HY}/conf/binds-desc.lua").read())
                              if "|" in d]
                except OSError:
                    pass
            for t in items:
                t = t.strip()
                if cyr.search(t) and (t, cls) not in seen and not t.endswith(("…", ":")):
                    seen.add((t, cls)); idx.append((t, cls))
        return idx

    def on_search(self, e):
        q = e.get_text().strip().lower()
        if not q:
            self.sstack.set_visible_child_name("nav"); return
        if self.index is None:
            self.index = self.build_index()
        hits, shown = [], q
        for cand in dict.fromkeys([q, q.translate(EN2UA), q.translate(UA2EN)]):   # набрано не в тій розкладці
            hits = self.find(cand)
            if hits:
                shown = cand; break
        while (r := self.results.get_row_at_index(0)):
            self.results.remove(r)
        if shown != q:
            self.results.append(Adw.ActionRow(title=f"Шукаю «{GLib.markup_escape_text(shown)}» — набрано в іншій розкладці",
                                              activatable=False, css_classes=["dim-label"]))
        for t, cls in hits[:40]:
            row = Adw.ActionRow(title=GLib.markup_escape_text(t), subtitle=cls.title, activatable=True)
            row.add_prefix(Gtk.Image.new_from_icon_name(cls.icon))
            row.target = (cls, t)
            self.results.append(row)
        self.sstack.set_visible_child_name("res")

    def find(self, q):
        """Усі слова — у назві налаштування або сторінки, але хоча б одне — у самій назві налаштування
        (інакше «час» показував усе зі сторінки «Користувач і час»)."""
        words = q.split()
        hits = []
        for t, c in self.index:
            tl = t.lower()
            if all(w in tl + " " + c.title.lower() for w in words) and any(w in tl for w in words):
                hits.append((t, c))
        hits.sort(key=lambda h: (not h[0].lower().startswith(q),                       # починається з запиту
                                 not any(x.startswith(words[0]) for x in h[0].lower().split()),   # з початку слова
                                 h[0] != h[1].title, len(h[0])))
        return hits

    def open_result(self, lb, row):
        if not row or not hasattr(row, "target"): return
        cls, t = row.target
        self.lb.select_row(self.lb.get_row_at_index(self.classes.index(cls)))
        GLib.timeout_add(150, self.highlight, self.pages.get(cls), t)

    def highlight(self, page, t):
        if not page: return False
        esc = GLib.markup_escape_text(t)

        def walk(w):
            yield w
            c = w.get_first_child()
            while c:
                yield from walk(c)
                c = c.get_next_sibling()
        target = None
        for w in walk(page):
            if isinstance(w, Adw.PreferencesRow) and w.get_title() in (t, esc):
                target = w; break
            if isinstance(w, Adw.PreferencesGroup) and w.get_title() in (t, esc):
                target = next((x for x in walk(w) if isinstance(x, Adw.PreferencesRow)), None); break
        if target:
            target.grab_focus()
            target.add_css_class("search-hit")
            GLib.timeout_add(1600, lambda: (target.remove_css_class("search-hit"), False)[1])
        return False

    def load_theme(self):
        """Кольори Material You з теми Waybar → змінні libadwaita."""
        try:
            pal = open(f"{H}/.config/waybar/colors.css").read()
        except Exception:
            pal = ""
        css = pal + """
@define-color accent_color @primary;
@define-color accent_bg_color @primary;
@define-color accent_fg_color @on_primary;
@define-color window_bg_color @surface;
@define-color window_fg_color @on_surface;
@define-color view_bg_color @surface_container_low;
@define-color view_fg_color @on_surface;
@define-color headerbar_bg_color @surface;
@define-color headerbar_fg_color @on_surface;
@define-color sidebar_bg_color @surface_container_low;
@define-color sidebar_fg_color @on_surface;
@define-color secondary_sidebar_bg_color @surface_container_low;
@define-color card_bg_color @surface_container;
@define-color card_fg_color @on_surface;
@define-color dialog_bg_color @surface_container_high;
@define-color dialog_fg_color @on_surface;
@define-color popover_bg_color @surface_container_high;
@define-color popover_fg_color @on_surface;
@define-color destructive_bg_color @error;
@define-color destructive_fg_color @on_error;
@define-color destructive_color @error;
@define-color success_color @tertiary;
@define-color warning_color @tertiary;
@define-color error_color @error;
:root {
  --accent-color: @primary; --accent-bg-color: @primary; --accent-fg-color: @on_primary;
  --window-bg-color: @surface; --window-fg-color: @on_surface;
  --view-bg-color: @surface_container_low; --view-fg-color: @on_surface;
  --headerbar-bg-color: @surface; --headerbar-fg-color: @on_surface;
  --sidebar-bg-color: @surface_container_low; --sidebar-fg-color: @on_surface;
  --card-bg-color: @surface_container; --card-fg-color: @on_surface;
  --dialog-bg-color: @surface_container_high; --dialog-fg-color: @on_surface;
  --popover-bg-color: @surface_container_high; --popover-fg-color: @on_surface;
  --destructive-bg-color: @error; --destructive-fg-color: @on_error; --destructive-color: @error;
}
* { font-family: "Roboto", sans-serif; }
.navigation-sidebar row { border-radius: 999px; margin: 1px 6px; }
.navigation-sidebar row:selected { background: @secondary_container; color: @on_secondary_container; }
.boxed-list, list.boxed-list, preferencesgroup .card { border-radius: 16px; }
button.wall { padding: 0; border-radius: 12px; border: 3px solid transparent; background: none; }
button.wall:hover { border-color: alpha(@primary, .5); }
button.wall.current { border-color: @primary; }
button.wall picture { border-radius: 9px; }
.keycap { background: @surface_container_highest; color: @on_surface; border-radius: 8px; padding: 2px 8px;
          font-size: 12px; font-weight: 700; border-bottom: 2px solid @outline_variant; }
scale highlight { background: @primary; }
switch:checked { background: @primary; }
switch:checked slider { background: @on_primary; }
levelbar block.filled { background: @primary; border-radius: 999px; }
levelbar block { border-radius: 999px; }
image.hero { color: @primary; }
row.search-hit { background: alpha(@primary, .22); transition: background 300ms ease-out; }
.accent { color: @primary; }

/* ── M3 Expressive (той самий стиль, що й оболонка Quickshell) ──
   «Пружину» імітує крива з перельотом: cubic-bezier(.34, 1.56, .64, 1). */
* { font-family: "Roboto Flex", "Roboto", sans-serif; }
headerbar { box-shadow: none; }
headerbar .title { font-weight: 800; font-size: 15px; }
preferencesgroup > box > box > label.title, preferencesgroup .heading { font-weight: 800; font-size: 15px; color: @primary; }
.title-1 { font-weight: 900; } .title-2, .title-3, .title-4 { font-weight: 800; }

/* картки й рядки */
.boxed-list, list.boxed-list, preferencesgroup .card { border-radius: 24px; }
.boxed-list > row:first-child, list.boxed-list > row:first-child { border-top-left-radius: 24px; border-top-right-radius: 24px; }
.boxed-list > row:last-child, list.boxed-list > row:last-child { border-bottom-left-radius: 24px; border-bottom-right-radius: 24px; }
list.boxed-list > row.activatable:hover { background: alpha(@on_surface, .06); }
list.boxed-list > row.activatable:active { background: alpha(@on_surface, .10); }

/* кнопки: таблетки, натискання — квадратніше */
button { border-radius: 999px; transition: border-radius 260ms cubic-bezier(.34, 1.56, .64, 1), background 150ms ease-out; }
button:active, button:checked:active { border-radius: 12px; }
button.suggested-action { background: @primary; color: @on_primary; font-weight: 700; }
button.suggested-action:hover { background: mix(@primary, @on_primary, .08); }
button.destructive-action { background: @error_container; color: @on_error_container; }
button.flat:hover { background: alpha(@on_surface, .08); }
.navigation-sidebar row { transition: border-radius 260ms cubic-bezier(.34, 1.56, .64, 1), background 150ms ease-out; }
.navigation-sidebar row:active { border-radius: 14px; }
.navigation-sidebar row:selected label { font-weight: 700; }

/* перемикач M3: товща доріжка, кружечок росте, коли увімкнено */
switch { border-radius: 999px; min-width: 50px; min-height: 30px; padding: 0; border: 2px solid @outline; background: @surface_container_highest; }
switch:checked { border-color: @primary; background: @primary; }
switch slider { min-width: 16px; min-height: 16px; margin: 5px; border-radius: 999px; background: @outline; box-shadow: none;
                transition: all 280ms cubic-bezier(.34, 1.56, .64, 1); }
switch:checked slider { min-width: 24px; min-height: 24px; margin: 1px; background: @on_primary; }
switch:active slider { min-width: 26px; min-height: 26px; margin: 0; }

/* повзунок: товста доріжка + ручка-риска (як у Quickshell) */
scale trough { min-height: 14px; border-radius: 999px; background: @surface_container_highest; }
scale highlight { min-height: 14px; border-radius: 999px; background: @primary; }
scale slider { min-width: 5px; min-height: 36px; margin: -12px 0; border-radius: 3px; background: @primary; box-shadow: none; border: none;
               transition: min-width 200ms cubic-bezier(.34, 1.56, .64, 1); }
scale slider:active { min-width: 3px; }

/* поля, пошук, лічильники, випадні списки */
entry, searchentry, spinbutton { border-radius: 999px; }
entry:focus-within, searchentry:focus-within { outline: 2px solid @primary; outline-offset: -2px; }
spinbutton button { border-radius: 999px; }
popover > contents, popover.menu > contents { border-radius: 20px; padding: 6px; }
popover modelbutton, popover row { border-radius: 12px; }
dropdown > button, combobox > box > button { border-radius: 999px; }
"""
        self.css.load_from_string(css)


class App(Adw.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)

    def do_command_line(self, cl):
        args = cl.get_arguments()[1:]
        start = args[0] if args else None
        win = self.props.active_window
        if not win:
            Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)
            win = Window(self, start)
        elif start:
            win.goto(start)
        win.present()
        return 0


if __name__ == "__main__":
    import sys
    App().run(sys.argv)
