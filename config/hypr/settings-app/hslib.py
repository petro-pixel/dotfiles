"""Спільна логіка «Налаштувань» без GTK: шляхи, hyprctl, сховище settings.json → conf/user.lua,
простій (hypridle), живлення. Використовують і стара GTK-програма (hyprsettings.py), і бекенд QML-версії (backend.py)."""
import json, os, re, shutil, subprocess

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


def run(cmd, shell=False):
    try:
        return subprocess.run(cmd, shell=shell, capture_output=True, text=True, timeout=20).stdout.strip()
    except Exception:
        return ""


def spawn(cmd):
    subprocess.Popen(cmd if isinstance(cmd, list) else ["sh", "-c", cmd], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def getopt(key):
    try:
        d = json.loads(run(["hyprctl", "getoption", key, "-j"]))
    except Exception:
        return None
    for k in ("bool", "int", "float", "str"):
        if k in d:
            return d[k]
    if "css" in d:
        return int(str(d["css"]).split()[0]) if d["css"] else 0     # «10 10 10 10» → 10 (раніше брався лише перший символ)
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


QS_CFG = f"{H}/.config/quickshell/settings.json"


QS_DEFAULTS = {"position": "top", "height": 38, "opacity": 0.78, "workspaces": 5, "workspaceStyle": "numbers",
               "clock24": True, "clockSeconds": False, "clockDate": False, "titleWidth": 330, "modules": {}}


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


def apply_power_auto(pa):
    """Зберегти power-auto.conf і одразу застосувати профіль (як робить battery-monitor.sh)."""
    write_power_auto(pa)
    if pa["AUTO"] == "1" and not os.path.exists(os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr-gamemode")):
        ac = (open(ADP).read().strip() if os.path.exists(ADP) else "1") == "1"
        run(["powerprofilesctl", "set", pa["AC_PROFILE" if ac else "BAT_PROFILE"]])
        run(["pkill", "-RTMIN+8", "-x", "waybar"])
    run(["hyprctl", "reload"])


def suspend_on_ac(idle=None):
    """Чи засинати й на зарядці: у hypridle.conf сон без перевірки ADP0/online."""
    idle = idle or read_idle()
    return "ADP0/online" not in (open(IDLE).read() if os.path.exists(IDLE) else "") and idle["suspend"] > 0


def set_game_auto(on):
    if on:
        if os.path.exists(GAME_AUTO_OFF): os.remove(GAME_AUTO_OFF)
    else:
        open(GAME_AUTO_OFF, "w").close()


# модулі панелі Quickshell (вмикаються в «Панель»): (заголовок групи, [(ключ, назва)])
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


# ── Автозапуск: conf/tray-apps.lua, рядок «"команда", -- Назва»; вимкнено = закоментовано ──
def tray_list():
    try:
        lines = open(TRAY).read().splitlines()
    except Exception:
        return []
    out = []
    for i, line in enumerate(lines):
        m = re.match(r'^(\s*)(--\s*)?(".*?"),\s*(?:--\s*(.*))?$', line)
        if m:
            out.append({"index": i, "name": (m.group(4) or m.group(3)).strip(), "cmd": m.group(3).strip('"'), "on": not m.group(2)})
    return out


def tray_toggle(i, on):
    lines = open(TRAY).read().splitlines()
    m = re.match(r'^(\s*)(--\s*)?(.*)$', lines[i])
    lines[i] = m.group(1) + ("" if on else "-- ") + m.group(3)
    open(TRAY, "w").write("\n".join(lines) + "\n")
    if on:
        cmd = re.match(r'\s*"(.*?)"', m.group(3))
        if cmd: spawn(cmd.group(1))


# ── Клавіатура ──
LAYOUTS = [("Англійська (США)", "us"), ("Українська", "ua"), ("Англійська (Британія)", "gb"), ("Польська", "pl"),
           ("Німецька", "de"), ("Французька", "fr"), ("Іспанська", "es"), ("Чеська", "cz"), ("Італійська", "it"),
           ("Португальська", "pt"), ("Японська", "jp"), ("Російська", "ru")]
SWITCH_KEYS = [("Caps Lock", "grp:caps_toggle"), ("Alt + Shift", "grp:alt_shift_toggle"),
               ("Win + Пробіл", "grp:win_space_toggle"), ("Ctrl + Shift", "grp:ctrl_shift_toggle"),
               ("Правий Alt", "grp:toggle")]


# ── Екран: монітори (monitors.py і його settings.json) ──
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


# ── Гарячі клавіші: перепризначення (conf/keyremap.lua) ──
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


# ── Користувач і час ──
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


def set_clock_format(v):
    """24/12 год: Waybar, панель і екран блокування Quickshell (clock24), hyprlock."""
    f, alt = CLOCK_12 if v == "12" else CLOCK_24
    if os.path.exists(WAYBAR):
        c = json.load(open(WAYBAR))
        c.setdefault("clock", {}).update({"format": f, "format-alt": alt})
        if not os.path.exists(WAYBAR + ".orig"):
            shutil.copy(WAYBAR, WAYBAR + ".orig")
        json.dump(c, open(WAYBAR, "w"), ensure_ascii=False, indent=2)
        run(["pkill", "-SIGUSR2", "-x", "waybar"])
    q = json.load(open(QS_CFG)) if os.path.exists(QS_CFG) else {}
    q["clock24"] = v != "12"
    os.makedirs(os.path.dirname(QS_CFG), exist_ok=True)
    json.dump(q, open(QS_CFG, "w"), ensure_ascii=False, indent=2)
    lock = f"{HY}/hyprlock.conf"
    if os.path.exists(lock):
        s = open(lock).read()
        s = re.sub(r"(text = cmd\[update:1000\] date \+)%[HI]", r"\g<1>" + ("%I" if v == "12" else "%H"), s)
        open(lock, "w").write(s)
