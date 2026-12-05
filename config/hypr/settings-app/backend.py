#!/usr/bin/env python3
"""Бекенд QML-налаштувань (quickshell/settings): постійний процес, JSON-рядки через stdin/stdout.

Запит:   {"id": 1, "op": "get", "page": "power"}
         {"id": 2, "op": "set", "page": "power", "key": "idle.dim", "value": 300}
         {"id": 3, "op": "call", "page": "notifications", "key": "clear"}
Відповідь: {"id": 1, "ok": true, "result": {...}}   або   {"id": 1, "ok": false, "error": "…"}
Подія (без запиту): {"event": "toast", "data": "Збережено"}

Логіка — у hslib.py (спільна зі старою GTK-програмою), тут лише «сторінки»: що читати й як застосовувати."""
import json, os, re, sys, threading, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hslib import *

_out = threading.Lock()
PAGES = {}


def send(obj):
    with _out:
        sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
        sys.stdout.flush()


def toast(text):
    send({"event": "toast", "data": text})


def page(name):
    """Клас сторінки: get() → стан, set_<ключ>(value), call_<дія>(value)."""
    def reg(cls):
        PAGES[name] = cls()
        return cls
    return reg


# ───────────────────────── Живлення ─────────────────────────
PROFILES = [["Енергозбереження", "power-saver"], ["Збалансований", "balanced"], ["Продуктивність", "performance"]]


@page("power")
class Power:
    def get(self):
        idle = read_idle()
        bat = {}
        dev = run("upower -e | grep -m1 BAT", shell=True)
        if dev:
            inf = run(["upower", "-i", dev])
            f = lambda k: (re.search(rf"{k}:\s+(.+)", inf) or [None, ""])[1].strip()
            bat = {"capacity": f("capacity")}
        steps = [[t, v] for t, v in IDLE_STEPS]
        return {"profile": run(["powerprofilesctl", "get"]), "profiles": PROFILES,
                "idle": idle, "idleSteps": steps, "suspendOnAc": suspend_on_ac(idle),
                "auto": read_power_auto(), "gameAuto": not os.path.exists(GAME_AUTO_OFF), "battery": bat}

    def set(self, key, value):
        if key == "profile":
            run([f"{SC}/power-profile.sh", "set", value])
        elif key.startswith("idle."):
            idle = read_idle(); idle[key[5:]] = int(value)
            write_idle(idle, suspend_on_ac(idle)); toast("Збережено")
        elif key == "suspendOnAc":
            write_idle(read_idle(), bool(value)); toast("Збережено")
        elif key.startswith("auto."):
            pa = read_power_auto(); k = key[5:]
            pa[k] = ("1" if value else "0") if isinstance(value, bool) else str(value)
            apply_power_auto(pa); toast("Збережено")
        elif key == "gameAuto":
            set_game_auto(bool(value))
        else:
            raise KeyError(key)
        return self.get()


# ───────────────────────── Сповіщення ─────────────────────────
NOTIF = f"{SC}/notif.sh"


@page("notifications")
class Notifications:
    def cfg(self):
        try:
            return json.load(open(SWAYNC))
        except Exception:
            return {}

    def get(self):
        c = self.cfg()
        return {"dnd": run([NOTIF, "dnd-get"]) == "true", "timeout": c.get("timeout", 6),
                "position": c.get("positionX", "right"),
                "positions": [["Праворуч угорі", "right"], ["Ліворуч угорі", "left"], ["По центру", "center"]]}

    def set(self, key, value):
        if key == "dnd":
            run([NOTIF, "dnd-on" if value else "dnd-off"])
        elif key in ("timeout", "position"):
            c = self.cfg(); c["timeout" if key == "timeout" else "positionX"] = value
            json.dump(c, open(SWAYNC, "w"), ensure_ascii=False, indent=2)
            if run(["pgrep", "-x", "swaync"]):
                run(["timeout", "3", "swaync-client", "-R"])   # Quickshell перечитує config.json сам
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        if key == "clear":
            run([NOTIF, "clear"]); toast("Очищено")
        elif key == "open":
            spawn([NOTIF, "toggle"])


# ───────────────────────── Панель (Quickshell) ─────────────────────────
@page("panel")
class Panel:
    def cfg(self):
        try:
            c = json.load(open(QS_CFG))
        except Exception:
            c = {}
        return {**QS_DEFAULTS, **c, "modules": {**c.get("modules", {})}}

    def save(self, c):
        os.makedirs(os.path.dirname(QS_CFG), exist_ok=True)
        json.dump(c, open(QS_CFG, "w"), ensure_ascii=False, indent=2)   # панель стежить за файлом

    def get(self):
        c = self.cfg()
        groups = [[t, [[k, label, c["modules"].get(k, True)] for k, label in mods]] for t, mods in QS_MODULES]
        return {"cfg": c, "groups": groups, "shell": shell_mode(), "lockEngine": lock_engine()}

    def set(self, key, value):
        if key.startswith("qs."):
            c = self.cfg(); c[key[3:]] = value; self.save(c)
        elif key.startswith("mod."):
            c = self.cfg(); c["modules"][key[4:]] = bool(value); self.save(c)
        elif key == "lockEngine":
            open(f"{HY}/lock-engine", "w").write(value + "\n")
            toast("Екран блокування: " + ("Quickshell" if value == "quickshell" else "hyprlock"))
        elif key == "shell":
            if value != shell_mode():
                spawn([f"{SC}/shell.sh", value])      # waybar зупинить Quickshell разом із цим вікном
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        if key == "reset":
            try:
                os.remove(QS_CFG)
            except OSError:
                pass
            toast("Панель скинуто")
            return self.get()
        if key == "testLock":
            spawn([f"{H}/.local/bin/qs", "ipc", "call", "lock", "test"])


# ───────────────────────── Автозапуск ─────────────────────────
@page("startup")
class Startup:
    def get(self):
        return {"apps": tray_list(), "file": TRAY}

    def set(self, key, value):          # key = "app.<номер рядка>"
        tray_toggle(int(key.split(".")[1]), bool(value)); toast("Збережено")
        return self.get()

    def call(self, key, value=None):
        if key == "edit":
            spawn(["xdg-open", TRAY])


# ───────────────────────── Програми типово ─────────────────────────
@page("defaultapps")
class DefaultApps:
    def __init__(self):
        import gi
        from gi.repository import Gio      # лише Gio (без GTK/дисплея)
        self.Gio = Gio

    def apps_for(self, mimes):
        Gio, apps, seen = self.Gio, [], set()
        for a in Gio.AppInfo.get_all_for_type(mimes[0]):
            if a.get_id() not in seen and a.should_show():
                seen.add(a.get_id()); apps.append(a)
        cur = Gio.AppInfo.get_default_for_type(mimes[0], False)
        if cur and cur.get_id() not in seen:
            apps.insert(0, cur)
        return apps, cur

    def get(self):
        types = []
        for title, _icon, mimes in DEFAULT_TYPES:
            apps, cur = self.apps_for(mimes)
            if apps:
                types.append({"title": title, "current": cur.get_id() if cur else None,
                              "apps": [[a.get_display_name(), a.get_id(), a.get_icon().to_string() if a.get_icon() else ""] for a in apps]})
        terms = [t for t in TERMINALS if shutil.which(t)]
        cur = keybinds_var("terminal")
        if cur and cur not in terms: terms.insert(0, cur)
        return {"types": types, "terminals": [[t, t] for t in terms], "terminal": cur}

    def set(self, key, value):
        if key == "terminal":
            keybinds_var("terminal", value); toast(f"Термінал: {value}")
            return self.get()
        title = key.split(".", 1)[1]                      # "type.<назва>"
        mimes = next(m for t, _i, m in DEFAULT_TYPES if t == title)
        apps, _ = self.apps_for(mimes)
        app = next((a for a in apps if a.get_id() == value), None)
        if not app:
            raise ValueError("програму не знайдено")
        for m in mimes:
            app.set_as_default_for_type(m)
        if title == "Файли" and app.get_executable():     # Win+E
            keybinds_var("files", os.path.basename(app.get_executable()))
        toast(f"{title}: {app.get_display_name()}")
        return self.get()


# ───────────────────────── Клавіатура ─────────────────────────
@page("keyboard")
class Keyboard:
    def get(self):
        layouts = [x for x in (getopt("input:kb_layout") or "us").split(",") if x]
        names = dict((v, k) for k, v in LAYOUTS)
        opts = getopt("input:kb_options") or ""
        return {"layouts": [[names.get(l, l), l] for l in layouts], "available": [[n, v] for n, v in LAYOUTS if v not in layouts],
                "switchKeys": [[n, v] for n, v in SWITCH_KEYS], "switchKey": next((v for _, v in SWITCH_KEYS if v in opts), None),
                "repeatDelay": getopt("input:repeat_delay"), "repeatRate": getopt("input:repeat_rate")}

    def set(self, key, value):
        if key == "layouts":                       # список кодів у новому порядку
            ST.set_hypr("input:kb_layout", ",".join(value))
        elif key == "switchKey":
            opts = [o for o in (getopt("input:kb_options") or "").split(",") if o and not o.startswith("grp:")]
            opts.insert(0, value)
            if value == "grp:caps_toggle" and "grp_led:caps" not in opts: opts.append("grp_led:caps")
            if value != "grp:caps_toggle": opts = [o for o in opts if o != "grp_led:caps"]
            ST.set_hypr("input:kb_options", ",".join(opts))
        elif key in ("repeatDelay", "repeatRate"):
            ST.set_hypr("input:repeat_delay" if key == "repeatDelay" else "input:repeat_rate", int(value))
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        if key == "cheatsheet":
            spawn([f"{SC}/keybinds.sh"])


# ───────────────────────── Миша й тачпад ─────────────────────────
MOUSE_OPTS = ["input:natural_scroll", "input:follow_mouse", "input:touchpad:natural_scroll", "input:touchpad:tap_to_click",
              "input:touchpad:disable_while_typing", "input:touchpad:clickfinger_behavior", "input:touchpad:scroll_factor"]


@page("mouse")
class Mouse:
    def get(self):
        try:
            mice = [m["name"] for m in json.loads(run(["hyprctl", "devices", "-j"]))["mice"]]
        except Exception:
            mice = []
        devs = []
        for name in sorted(set(ST.d["devices"]) | set(mice)):
            if name.startswith("claude-vinput"):
                continue                      # віртуальний пристрій тестів
            pretty = ("Тачпад" if "touchpad" in name else "Тачпад (режим миші)" if name.startswith("elan")
                      else name.replace("-mouse", "").replace("-", " "))
            devs.append({"name": name, "title": pretty, "connected": name in mice, "touchpad": "touchpad" in name,
                         "sensitivity": ST.d["devices"].get(name, 0.0)})
        return {"devices": devs, "opts": {k: getopt(k) for k in MOUSE_OPTS}}

    def set(self, key, value):
        if key.startswith("sens."):
            name, v = key[5:], round(float(value), 2)
            ST.d["devices"][name] = v; ST.save()
            hypr_eval(f"hl.device({lua({'name': name, 'sensitivity': v})})")
        elif key.startswith("opt.") and key[4:] in MOUSE_OPTS:
            k = key[4:]
            v = round(float(value), 2) if k.endswith("scroll_factor") else int(value) if k.endswith("follow_mouse") else bool(value)
            ST.set_hypr(k, v)
        else:
            raise KeyError(key)
        return self.get()


# ───────────────────────── Про систему ─────────────────────────
@page("about")
class About:
    def get(self):
        import platform, socket
        osr = dict(re.findall(r'^(\w+)="?(.*?)"?$', open("/etc/os-release").read(), re.M))
        cpu = (re.search(r"model name\s*:\s*(.+)", open("/proc/cpuinfo").read()) or [None, "?"])[1]
        mem = int(re.search(r"MemTotal:\s+(\d+)", open("/proc/meminfo").read()).group(1)) / 1024 / 1024
        gpu = [re.sub(r".*: ", "", l) for l in run("lspci | grep -E 'VGA|3D|Display'", shell=True).splitlines()]
        du = shutil.disk_usage(H)
        try:
            model = open("/sys/class/dmi/id/product_version").read().strip()
        except Exception:
            model = ""
        hv = run(["hyprctl", "version"]).split("\n")[0].split(" built")[0]
        return {"host": socket.gethostname(), "model": model or osr.get("PRETTY_NAME", ""),
                "rows": [["Операційна система", osr.get("PRETTY_NAME", "Linux"), "deployed_code"], ["Робоче середовище", hv, "desktop_windows"],
                         ["Ядро", platform.release(), "terminal"], ["Процесор", cpu, "memory"], ["Пам'ять", f"{mem:.1f} ГБ", "memory_alt"],
                         ["Графіка", ", ".join(gpu) or "?", "developer_board"]],
                "disk": [round((du.total - du.free) / 1e9), round(du.total / 1e9)]}

    def call(self, key, value=None):
        if key == "gnome":
            spawn([f"{SC}/settings.sh"])
        elif key == "resetAll":
            ST.reset(); toast("Усі зміни скинуто")


# ───────────────────────── Звук (те, чого немає в Pipewire-сервісі Quickshell) ─────────────────────────
BT_NAMES = {"a2dp-sink": "Якісний звук (A2DP)", "a2dp-sink-sbc": "Якісний звук (SBC)",
            "a2dp-sink-sbc_xq": "Якісний звук (SBC-XQ)", "a2dp-sink-aac": "Якісний звук (AAC)",
            "a2dp-sink-aptx": "Якісний звук (aptX)", "a2dp-sink-ldac": "Якісний звук (LDAC)",
            "headset-head-unit": "Гарнітура з мікрофоном (mSBC)",
            "headset-head-unit-cvsd": "Гарнітура з мікрофоном (CVSD, гірше)", "off": "Вимкнено"}
SOUNDS = f"{HY}/sounds.conf"


@page("sound")
class Sound:
    def bt(self):
        try:
            data = json.loads(run(["pw-dump"]) or "[]")
        except Exception:
            return []
        out = []
        for o in data:
            info = o.get("info") or {}
            props = info.get("props") or {}
            if not o.get("type", "").endswith(":Device") or props.get("device.api") != "bluez5":
                continue
            prm = info.get("params") or {}
            cur = ((prm.get("Profile") or [{}])[0]).get("name", "")
            profs = [[BT_NAMES.get(x.get("name"), x.get("name")), x.get("index")] for x in prm.get("EnumProfile") or []
                     if x.get("available") != "no"]
            out.append({"id": o["id"], "name": props.get("device.description") or "Bluetooth-навушники",
                        "current": next((i for n, i in [(x.get("name"), x.get("index")) for x in prm.get("EnumProfile") or []] if n == cur), None),
                        "profiles": profs})
        return out

    def get(self):
        snd = read_kv(SOUNDS, {"ENABLED": "1", "VOLUME": "0.6"})
        return {"bt": self.bt(), "sounds": snd["ENABLED"] == "1", "soundsVolume": float(snd["VOLUME"])}

    def set(self, key, value):
        if key.startswith("btProfile."):
            run(["wpctl", "set-profile", key.split(".")[1], str(value)])
            import time; time.sleep(1.0)           # профіль застосовується не миттєво
        elif key in ("sounds", "soundsVolume"):
            snd = read_kv(SOUNDS, {"ENABLED": "1", "VOLUME": "0.6"})
            if key == "sounds": snd["ENABLED"] = "1" if value else "0"
            else: snd["VOLUME"] = f"{float(value):.2f}"
            write_kv(SOUNDS, snd, "# Звуки системи (scripts/sound.sh) — змінюється в «Налаштування → Звук»\n")
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        if key == "test":
            spawn([f"{SC}/sound.sh", "notify"])


# ───────────────────────── Bluetooth: спарювання (bluetoothctl сам реєструє агента підтвердження) ─────────────────────────
@page("bluetooth")
class BluetoothPair:
    def get(self):
        return {}

    def call(self, key, value=None):
        if key == "pair":
            mac, name = value["mac"], value.get("name", value["mac"])
            toast(f"Під'єднання до {name}…")
            run(["bluetoothctl", "scan", "off"])
            ok = "successful" in run(["bluetoothctl", "--timeout", "20", "pair", mac]).lower() or \
                "Paired: yes" in run(["bluetoothctl", "info", mac])
            if ok:
                run(["bluetoothctl", "trust", mac])
                run(["bluetoothctl", "--timeout", "15", "connect", mac])
            toast(f"{name} під'єднано" if ok else f"Не вдалося спарити {name}")
            return {"ok": ok}


# ───────────────────────── Телефон (KDE Connect) ─────────────────────────
@page("phone")
class Phone:
    def prop(self, did, path, iface, name):
        return run(["busctl", "--user", "get-property", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{did}{path}",
                    f"org.kde.kdeconnect.device{iface}", name]).partition(" ")[2]

    def get(self):
        if not shutil.which("kdeconnect-cli"):
            return {"installed": False, "devices": []}
        devs = []
        reach = set(run(["kdeconnect-cli", "-a", "--id-only"]).splitlines())
        for line in run(["kdeconnect-cli", "-l", "--id-name-only"]).splitlines():
            did, _, name = line.partition(" ")
            if self.prop(did, "", "", "isPaired") != "true":
                continue
            on = did in reach
            bat = self.prop(did, "/battery", ".battery", "charge") if on else ""
            devs.append({"id": did, "name": name, "reachable": on, "battery": int(bat) if bat.lstrip("-").isdigit() else -1,
                         "charging": on and self.prop(did, "/battery", ".battery", "isCharging") == "true"})
        return {"installed": True, "devices": devs}

    def call(self, key, value=None):
        did = value
        if key == "refresh":
            run(["kdeconnect-cli", "--refresh"])
            import time; time.sleep(1.5)
            return self.get()
        if key == "ring":
            run(["kdeconnect-cli", "-d", did, "--ring"]); toast("Телефон дзвонить")
        elif key == "clip":
            t = run(["wl-paste", "--no-newline"])
            if t: run(["kdeconnect-cli", "-d", did, "--share-text", t]); toast("Буфер обміну надіслано")
            else: toast("Буфер обміну порожній")
        elif key == "files":
            out = run(["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Надіслати на телефон"])
            files = [f for f in out.splitlines() if f]
            for f in files:
                run(["kdeconnect-cli", "-d", did, "--share", f])
            if files: toast(f"Надіслано файлів: {len(files)}")
        elif key == "sms":
            spawn(["kdeconnect-sms"])
        elif key == "app":
            spawn(["kdeconnect-app"])


# ───────────────────────── Вигляд ─────────────────────────
LOOK_OPTS = ["general:gaps_in", "general:gaps_out", "general:border_size", "decoration:rounding",
             "decoration:inactive_opacity", "decoration:dim_inactive", "animations:enabled",
             "decoration:blur:enabled", "decoration:blur:size", "decoration:blur:passes", "decoration:shadow:enabled"]


@page("appearance")
class Appearance:
    def get(self):
        walls = sorted(f for f in os.listdir(WALLS) if f.lower().endswith((".jpg", ".jpeg", ".png", ".webp"))) if os.path.isdir(WALLS) else []
        try:
            cur = json.load(open(f"{HY}/colors.json")).get("wallpaper", "")
        except Exception:
            cur = ""
        return {"folder": WALLS, "walls": [f"{WALLS}/{f}" for f in walls], "current": cur,
                "scheme": (open(SCHEME).read().strip() if os.path.exists(SCHEME) else "") or "expressive",
                "auto": read_kv(WALL_AUTO, {"MODE": "off", "INTERVAL": "60"}),
                "opts": {k: getopt(k) for k in LOOK_OPTS}}

    def theme(self, wall):
        r = subprocess.run([f"{SC}/matyou.py", wall], capture_output=True)
        toast("Тема оновлена" if r.returncode == 0 else "Помилка генерації теми")

    def set(self, key, value):
        if key == "wall":
            toast("Генерую тему…"); self.theme(value)
        elif key == "scheme":
            open(SCHEME, "w").write(value + "\n")
            cur = self.get()["current"]
            if cur: toast("Генерую тему…"); self.theme(cur)
        elif key.startswith("auto."):
            wa = read_kv(WALL_AUTO, {"MODE": "off", "INTERVAL": "60"}); wa[key[5:]] = str(value)
            write_kv(WALL_AUTO, wa, "# Автозміна шпалер (scripts/wallpaper-auto.sh; змінюється в «Налаштування → Вигляд»)\n"
                                    "# MODE: off | interval (кожні INTERVAL хв) | daytime (світлі вдень 7–19, темні ввечері)\n")
            toast("Збережено")
        elif key.startswith("opt.") and key[4:] in LOOK_OPTS:
            k = key[4:]
            v = bool(value) if isinstance(value, bool) else (round(float(value), 2) if k.endswith("opacity") else int(value))
            ST.set_hypr(k, v)
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        if key == "changeNow":
            toast("Генерую тему…"); subprocess.run([f"{SC}/wallpaper-auto.sh", "now"]); return self.get()
        if key == "reset":
            ST.reset("general:", "decoration:", "animations:"); toast("Вигляд скинуто"); return self.get()
        if key == "folder":
            spawn(["xdg-open", WALLS])


# ───────────────────────── Екран ─────────────────────────
INTERNAL = ("eDP", "LVDS", "DSI")


def mon_spec(m):
    return {"output": m["name"], "mode": f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}",
            "position": f"{m['x']}x{m['y']}", "scale": m["scale"], "transform": m.get("transform", 0)}


@page("display")
class Display:
    def get(self):
        try:
            mons = json.loads(run(["hyprctl", "monitors", "-j"]))
        except Exception:
            mons = []
        out = []
        for m in mons:
            modes = list(dict.fromkeys(x.replace("Hz", "") for x in m.get("availableModes", [])))
            spec = mon_spec(m)
            if spec["mode"] not in modes: modes.insert(0, spec["mode"])
            ddc = f"{HY}/monitors/ddc-{m['name']}"
            out.append({**spec, "title": f"{m.get('make', '')} {m.get('model', '')}".strip() or m["name"],
                        "description": m.get("description", ""), "internal": m["name"].startswith(INTERNAL),
                        "width": m["width"], "height": m["height"], "x": m["x"], "y": m["y"],
                        "modes": modes, "ddc": float(open(ddc).read()) if os.path.exists(ddc) else -1})
        ms = mon_settings()
        try:
            br = int(run(["brightnessctl", "g"])) * 100 / int(run(["brightnessctl", "m"]))
        except ValueError:
            br = -1
        return {"monitors": out, "walls": ms.get("walls", "same"), "split": ms.get("split_workspaces", True),
                "brightness": round(br), "nightlight": run([f"{SC}/nightlight.sh", "active"]) == "true"}

    def set(self, key, value):
        if key == "brightness":
            run(["brightnessctl", "-q", "set", f"{int(value)}%"])
        elif key == "nightlight":
            run([f"{SC}/nightlight.sh", "on" if value else "off"])
        elif key == "split":
            mon_settings_set("split_workspaces", bool(value))
            if value: spawn([MONPY, "split"])
        elif key == "walls":
            if value == "own":
                f = run(["zenity", "--file-selection", f"--filename={WALLS}/", "--title=Шпалери для другого екрана",
                         "--file-filter=Зображення | *.jpg *.jpeg *.png *.webp"])
                if not f:
                    return self.get()
                mon_settings_set("wall_ext", f)
            mon_settings_set("walls", value); spawn([MONPY, "walls"])
        elif key.startswith("ddc."):
            spawn([MONPY, "brightness", key[4:], str(int(value))])
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        # пробне застосування / залишити / повернути (QML показує картку з відліком 15 с)
        if key == "preview":
            for n in value:
                hypr_eval(f"hl.monitor({lua(n)})")
        elif key == "revert":
            for o in value:
                hypr_eval(f"hl.monitor({lua(o)})")
        elif key == "keep":
            prof = mon_settings().get("profiles", {})
            for n in value["specs"]:
                ST.d["monitors"][n["output"]] = {k: v for k, v in n.items() if k != "output"}
                if value.get("layout") and not n["output"].startswith(INTERNAL):
                    prof[value["desc"].get(n["output"]) or n["output"]] = {"mode": "custom"}   # демон не перезаписує
            if value.get("layout"):
                mon_settings_set("profiles", prof)
            ST.save(); spawn([MONPY, "walls"]); toast("Збережено")
        import time; time.sleep(0.6)
        return self.get()


# ───────────────────────── Гарячі клавіші ─────────────────────────
@page("keys")
class Keys:
    def get(self):
        remap = read_remap()
        cats = {}
        try:
            for m in re.finditer(r'\["(.+?)"\]\s*=\s*"(.+?)"', open(f"{HY}/conf/binds-desc.lua").read()):
                key, desc = m.group(1), m.group(2).split("|")
                cur = remap.get(key, key)
                cats.setdefault(desc[0], []).append({
                    "key": key, "text": desc[1] if len(desc) > 1 else desc[0],
                    # третє поле — «як показати» (напр. «Клавіша Copilot»); порожнє = звичайна комбінація
                    "editable": (len(desc) <= 2 or not desc[2]) and "mouse" not in key and not any(c in key for c in "…←/"), "changed": key in remap,
                    "shown": (desc[2] if len(desc) > 2 and desc[2] else show_keys(cur)).split(" + ")})
        except Exception:
            pass
        return {"cats": [[c, items] for c, items in cats.items()], "changed": len(remap)}

    def conflict(self, combo, key):
        mask, k = combo_mask(combo)
        if (mask, k) == combo_mask(read_remap().get(key, key)):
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

    def set(self, key, value):          # key = комбінація з keybinds.lua, value = нова | None (як було)
        remap = read_remap()
        if value is None or value == key: remap.pop(key, None)
        else: remap[key] = value
        write_remap(remap); run(["hyprctl", "reload"]); toast("Клавіші змінено")
        return self.get()

    def call(self, key, value=None):
        if key == "capture":            # Hyprland не перехоплює клавіші, поки йде запис (+ запобіжник 30 с)
            if value:
                run(["hyprctl", "dispatch", 'hl.dsp.submap("keycapture")'])
                spawn("sleep 30; hyprctl submap | grep -q keycapture && hyprctl dispatch 'hl.dsp.submap(\"reset\")'")
            else:
                run(["hyprctl", "dispatch", 'hl.dsp.submap("reset")'])
            return None
        if key == "check":
            return {"conflict": self.conflict(value["combo"], value["key"]), "shown": show_keys(value["combo"]).split(" + ")}
        if key == "resetAll":
            write_remap({}); run(["hyprctl", "reload"]); toast("Клавіші скинуто"); return self.get()
        if key == "editFile":
            spawn(["xdg-open", f"{HY}/conf/keybinds.lua"])


# ───────────────────────── Користувач і час ─────────────────────────
@page("users")
class Users:
    def td(self, p):
        return run(["timedatectl", "show", "-p", p, "--value"])

    def get(self):
        user = os.environ.get("USER", "")
        name = (run(["getent", "passwd", user]).split(":") + [""] * 5)[4].split(",")[0]
        icon = f"/var/lib/AccountsService/icons/{user}"
        q = json.load(open(QS_CFG)) if os.path.exists(QS_CFG) else {}
        return {"user": user, "name": name, "avatar": icon if os.path.exists(icon) else "",
                "avatarStamp": int(os.path.getmtime(icon)) if os.path.exists(icon) else 0,
                "ntp": self.td("NTP") == "yes", "timezone": self.td("Timezone"),
                "zones": run(["timedatectl", "list-timezones"]).split("\n"), "clock24": q.get("clock24", True)}

    def set(self, key, value):
        if key == "name":
            toast("Ім'я змінено" if accounts_call("SetRealName", value) else "Не вдалося змінити ім'я")
        elif key in ("ntp", "timezone"):
            args = ["set-ntp", "true" if value else "false"] if key == "ntp" else ["set-timezone", value]
            r = subprocess.run(["timedatectl"] + args, capture_output=True, text=True)
            toast("Збережено" if r.returncode == 0 else "Не вдалося (потрібен пароль?)")
        elif key == "clock":
            set_clock_format(value); toast("Збережено")
        else:
            raise KeyError(key)
        return self.get()

    def call(self, key, value=None):
        if key == "avatar":
            f = run(["zenity", "--file-selection", "--title=Фото користувача", "--file-filter=Зображення | *.jpg *.jpeg *.png *.webp"])
            if not f:
                return self.get()
            face = f"{H}/.face"
            r = subprocess.run(["magick", f, "-auto-orient", "-resize", "512x512^", "-gravity", "center",
                                "-extent", "512x512", f"png:{face}"], capture_output=True)
            if r.returncode != 0:
                toast("Не вдалося відкрити зображення")
            elif accounts_call("SetIconFile", face):
                toast("Фото змінено")
            else:
                toast("Збережено в ~/.face (AccountsService не прийняв)")
            import time; time.sleep(0.5)
            return self.get()


# ───────────────────────── Пошук: індекс із самих сторінок QML + динамічні назви ─────────────────────────
QS_SETTINGS = f"{H}/.config/quickshell/settings"


@page("search")
class Search:
    def get(self):
        sections = open(f"{QS_SETTINGS}/Settings.qml").read()
        pages = re.findall(r'\["(\w+)", "([^"]+)", "(\w+)", "(\w+Page)"\]', sections)
        cyr = re.compile("[а-яіїєґА-ЯІЇЄҐ]")
        idx, seen = [], set()

        def add(pid, text):
            text = text.strip()
            if 3 <= len(text) <= 80 and cyr.search(text) and (pid, text) not in seen and not text.endswith((":", "…")):
                seen.add((pid, text)); idx.append([pid, text])
        for pid, title, _icon, fname in pages:
            add(pid, title)
            try:
                src = open(f"{QS_SETTINGS}/pages/{fname}.qml").read()
            except OSError:
                continue
            src = re.sub(r"//.*", "", src)                                      # коментарі
            src = re.sub(r"SettingsBackend\.toast\([^)]*\)", "", src)          # повідомлення — не налаштування
            for t in re.findall(r'"([^"\\{}\n]{3,80})"', src):
                if "+ " not in t and not t.startswith(("Пароль", "Натисніть", "Помилка", "Не вдалося")):
                    add(pid, t)
        for _t, mods in QS_MODULES:                                          # модулі панелі
            for _k, label in mods: add("panel", label)
        try:                                                                 # описи гарячих клавіш
            for d in re.findall(r'=\s*"(.+?)"', open(f"{HY}/conf/binds-desc.lua").read()):
                if "|" in d: add("keys", d.split("|")[1])
        except OSError:
            pass
        return {"index": idx}


# ───────────────────────── цикл ─────────────────────────
def handle(req):
    rid = req.get("id")
    try:
        pg = PAGES[req["page"]]
        op = req.get("op", "get")
        if op == "get":
            res = pg.get()
        elif op == "set":
            res = pg.set(req["key"], req.get("value"))
        elif op == "call":
            res = pg.call(req["key"], req.get("value"))
        else:
            raise ValueError("невідома операція " + op)
        send({"id": rid, "ok": True, "result": res})
    except Exception as e:
        traceback.print_exc(file=sys.stderr)
        send({"id": rid, "ok": False, "error": f"{type(e).__name__}: {e}"})


def main():
    send({"event": "ready", "data": sorted(PAGES)})
    workers = []
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except ValueError:
            continue
        # кожен запит — у своєму потоці: повільні дії (nmcli, upower) не блокують інші
        t = threading.Thread(target=handle, args=(req,))
        t.start(); workers.append(t)
        workers[:] = [w for w in workers if w.is_alive()]
    for w in workers:      # stdin закрито — дочекатися незавершених відповідей
        w.join()


if __name__ == "__main__":
    main()
