#!/usr/bin/env python3
"""Ігровий центр — бічна панель зліва + фоновий демон.

  gamecenter.py            відкрити/закрити панель (повторний виклик закриває)
  gamecenter.py daemon     фон: пінг, Bluetooth-звук, здоров'я системи, MangoHud, стан для Waybar
  gamecenter.py bt-a2dp | bt-headset | mic <node.name> | wifi-ps-off | overlay off|gamemode|always

Демон пише стан у $XDG_RUNTIME_DIR/gamecenter.json (панель) і gamecenter-waybar.json (Waybar).
"""
import collections
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import threading
import time

H = os.path.expanduser("~")
DIR = f"{H}/.config/hypr/gamecenter"
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
STATE = f"{RUN}/gamecenter.json"
WAYBAR = f"{RUN}/gamecenter-waybar.json"
LOCK = f"{RUN}/gamecenter-daemon.lock"
HFP_OK = f"{RUN}/gamecenter-hfp-ok"
GAMEMODE = f"{RUN}/hypr-gamemode"
PANEL_ALIVE = f"{RUN}/gamecenter-panel.alive"
SETTINGS = f"{DIR}/settings.json"
COLORS = f"{H}/.config/waybar/colors.css"
MANGO = f"{H}/.config/MangoHud/MangoHud.conf"
SOUNDPAD = f"{H}/.config/hypr/soundpad/soundpad.py"
TYPELIBS = f"{H}/.local/lib/girepository-1.0"
LAYER_LIB = "/usr/lib/x86_64-linux-gnu/libgtk4-layer-shell.so.0"
APP_ID = "ua.pixel.GameCenter"
INTERNET = "1.1.1.1"

DEFAULTS = {"overlay": "gamemode", "overlay_pos": "top-left", "alerts": True, "wifi_ps_gamemode": True,
            "clips": "gamemode", "clips_len": 30, "clips_mic": False}
CLIPS = f"{DIR}/clips.sh"
CLIPS_PID = f"{RUN}/clips.pid"
CLIPS_DIR = f"{H}/Відео/Кліпи"


def clips_running():
    try:
        os.kill(int(open(CLIPS_PID).read()), 0)
        return True
    except Exception:
        return False


def load_settings():
    s = dict(DEFAULTS)
    try:
        s.update(json.load(open(SETTINGS)))
    except Exception:
        pass
    return s


def save_settings(s):
    os.makedirs(DIR, exist_ok=True)
    with open(SETTINGS + ".tmp", "w") as f:
        json.dump(s, f, ensure_ascii=False, indent=2)
    os.replace(SETTINGS + ".tmp", SETTINGS)


def write_atomic(path, text):
    with open(path + ".tmp", "w") as f:
        f.write(text)
    os.replace(path + ".tmp", path)


def palette():
    try:
        return dict(re.findall(r"@define-color\s+(\w+)\s+(#[0-9A-Fa-f]{6})", open(COLORS).read()))
    except Exception:
        return {}


def run(cmd, timeout=5):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def notify(title, body="", icon="input-gaming", urgency="normal"):
    subprocess.Popen(["notify-send", "-a", "Ігровий центр", "-u", urgency, "-i", icon, title, body])


# ═════════════════════════ PipeWire / Bluetooth ═════════════════════════
def pw():
    try:
        data = json.loads(run(["pw-dump"]) or "[]")
    except Exception:
        data = []
    nodes, links, devices, defaults = {}, [], {}, {}
    for o in data:
        t = o.get("type", "")
        info = o.get("info") or {}
        if t.endswith(":Node"):
            nodes[o["id"]] = info.get("props", {})
        elif t.endswith(":Link"):
            links.append((info.get("output-node-id"), info.get("input-node-id")))
        elif t.endswith(":Device"):
            p = info.get("props", {})
            prm = info.get("params") or {}
            cur = (prm.get("Profile") or [{}])[0]
            devices[o["id"]] = {"props": p, "profile": cur.get("name", ""),
                                "profiles": [(x.get("index"), x.get("name"), x.get("available"))
                                             for x in prm.get("EnumProfile") or []]}
        elif t.endswith(":Metadata") and o.get("props", {}).get("metadata.name") == "default":
            for m in o.get("metadata") or []:
                v = m.get("value")
                if isinstance(v, dict) and "name" in v:
                    defaults[m["key"]] = v["name"]
    return nodes, links, devices, defaults


def node_by_name(nodes, name):
    return next((i for i, p in nodes.items() if p.get("node.name") == name), None)


def bt_device(devices):
    for i, d in devices.items():
        if d["props"].get("device.api") == "bluez5":
            return i, d
    return None, None


def real_sources(nodes):
    out = []
    for i, p in nodes.items():
        n = p.get("node.name", "")
        if p.get("media.class") == "Audio/Source" and not n.startswith("soundpad"):
            out.append({"id": i, "name": n, "desc": p.get("node.description") or n, "bt": n.startswith("bluez")})
    return out


def audio_state(dump=None):
    nodes, links, devices, defaults = dump or pw()
    did, dev = bt_device(devices)
    st = {"bt": None, "sources": real_sources(nodes), "default_source": defaults.get("default.audio.source", ""),
          "soundpad_listeners": []}
    if dev:
        prof = dev["profile"]
        sink = next((p for p in nodes.values() if p.get("node.name", "").startswith("bluez_output")), {})
        bt_in = next((i for i, p in nodes.items() if p.get("node.name", "").startswith("bluez_input")
                      and p.get("media.class") == "Audio/Source"), None)
        users = sorted({nodes.get(i, {}).get("application.name") or nodes.get(i, {}).get("node.name", "?")
                        for o, i in links if o == bt_in and i in nodes
                        and not nodes[i].get("node.name", "").startswith(("soundpad", "bluez"))})
        st["bt"] = {"id": did, "name": dev["props"].get("device.description") or dev["props"].get("device.alias", "Bluetooth"),
                    "profile": prof, "hfp": prof.startswith("headset"), "codec": sink.get("api.bluez5.codec", ""),
                    "mic_users": users}
    mic = node_by_name(nodes, "soundpad_mic")
    if mic is not None:
        st["soundpad_listeners"] = sorted({nodes[i].get("application.name") or nodes[i].get("node.name", "")
                                           for o, i in links if o == mic and i in nodes
                                           and not nodes[i].get("node.name", "").startswith("soundpad")})
    return st


def wait_for(pred, tries=15, delay=0.2):
    for _ in range(tries):
        r = pred()
        if r:
            return r
        time.sleep(delay)
    return None


def bt_a2dp():
    """Якісний звук: мікрофон — ноутбука, навушники — A2DP, вихід — навушники."""
    nodes, links, devices, _ = pw()
    did, dev = bt_device(devices)
    srcs = [s for s in real_sources(nodes) if not s["bt"]]
    if srcs:
        laptop = srcs[0]
        run(["wpctl", "set-default", str(laptop["id"])])
        bt_in = {i for i, p in nodes.items() if p.get("node.name", "").startswith("bluez_input")}
        for o, i in links:      # перенести потоки, які явно прив'язані до мікрофона навушників
            if o in bt_in and i in nodes and nodes[i].get("media.class", "").startswith("Stream/Input"):
                run(["pw-metadata", str(i), "target.object", laptop["name"]])
    if dev:
        prof = [p for p in dev["profiles"] if p[1] and p[1].startswith("a2dp-sink") and p[2] != "no"]
        best = next((p for p in prof if p[1] == "a2dp-sink"), prof[0] if prof else None)
        if best:
            run(["wpctl", "set-profile", str(did), str(best[0])])
    try:
        os.remove(HFP_OK)
    except OSError:
        pass
    sink = wait_for(lambda: next((i for i, p in pw()[0].items() if p.get("node.name", "").startswith("bluez_output")
                                  and p.get("media.class") == "Audio/Sink"), None))
    if sink:
        run(["wpctl", "set-default", str(sink)])


def bt_headset():
    """Мікрофон навушників (режим гарнітури, звук моно)."""
    open(HFP_OK, "w").close()
    nodes, _, devices, _ = pw()
    did, dev = bt_device(devices)
    if dev:
        prof = next((p for p in dev["profiles"] if p[1] == "headset-head-unit"), None) or \
            next((p for p in dev["profiles"] if p[1] and p[1].startswith("headset")), None)
        if prof:
            run(["wpctl", "set-profile", str(did), str(prof[0])])
    src = wait_for(lambda: next((i for i, p in pw()[0].items() if p.get("node.name", "").startswith("bluez_input")
                                 and p.get("media.class") == "Audio/Source"), None))
    if src:
        run(["wpctl", "set-default", str(src)])


def set_mic(name):
    nodes = pw()[0]
    i = node_by_name(nodes, name)
    if i is not None:
        run(["wpctl", "set-default", str(i)])


# ═════════════════════════ Мережа ═════════════════════════
def gateway():
    m = re.search(r"default via (\S+) dev (\S+)", run(["ip", "route"]))
    return (m.group(1), m.group(2)) if m else (None, None)


def wifi_iface():
    m = re.search(r"Interface (\S+)", run(["iw", "dev"]))
    return m.group(1) if m else None


def wifi_info():
    iface = wifi_iface()
    if not iface:
        return None
    link = run(["iw", "dev", iface, "link"])
    sig = re.search(r"signal: (-?\d+)", link)
    rate = re.search(r"tx bitrate: ([\d.]+)", link)
    freq = re.search(r"freq: ([\d.]+)", link)
    ssid = re.search(r"SSID: (.+)", link)
    ps = "on" in run(["iw", "dev", iface, "get", "power_save"]).lower()
    return {"iface": iface, "signal": int(sig.group(1)) if sig else None, "rate": float(rate.group(1)) if rate else None,
            "freq": float(freq.group(1)) if freq else None, "ssid": ssid.group(1).strip() if ssid else "",
            "power_save": ps}


def wifi_ps_off(interactive=True):
    iface = wifi_iface()
    if not iface:
        return False
    cmd = ["/usr/sbin/iw", "dev", iface, "set", "power_save", "off"]
    if subprocess.run(["sudo", "-n"] + cmd, capture_output=True).returncode == 0:
        return True
    if interactive:
        return subprocess.run(["pkexec"] + cmd, capture_output=True).returncode == 0
    return False


class Pinger(threading.Thread):
    """Безперервний `ping -i 1` до цілі; зберігає останні 60 значень (None = втрата)."""
    def __init__(self, target_fn):
        super().__init__(daemon=True)
        self.target_fn = target_fn
        self.samples = collections.deque(maxlen=60)
        self.target = None

    def run(self):
        while True:
            self.target = self.target_fn()
            if not self.target:
                time.sleep(3)
                continue
            p = subprocess.Popen(["ping", "-n", "-O", "-i", "1", "-W", "1", self.target], stdout=subprocess.PIPE,
                                 stderr=subprocess.DEVNULL, text=True, env={**os.environ, "LC_ALL": "C"})
            started = time.time()
            for line in p.stdout:
                m = re.search(r"time=([\d.]+)", line)
                if m:
                    self.samples.append(float(m.group(1)))
                elif "no answer" in line:
                    self.samples.append(None)
                if time.time() - started > 60 and self.target_fn() != self.target:
                    break   # змінився шлюз (інша мережа)
            p.kill()
            time.sleep(1)

    def stats(self, n=30):
        s = list(self.samples)[-n:]
        ok = [x for x in s if x is not None]
        if not s:
            return None
        cur = next((x for x in reversed(s[-3:]) if x is not None), None)
        jit = sum(abs(a - b) for a, b in zip(ok, ok[1:])) / (len(ok) - 1) if len(ok) > 1 else 0
        return {"cur": cur, "avg": sum(ok) / len(ok) if ok else None, "max": max(ok) if ok else None,
                "loss": round(100 * (len(s) - len(ok)) / len(s)), "jitter": jit, "target": self.target,
                "history": list(self.samples)}


# ═════════════════════════ Приватність (53) ═════════════════════════
PRIVACY = f"{RUN}/privacy-waybar.json"
NICE = {"steamwebhelper": "Steam", "steam": "Steam", "chrome": "Chrome", "chromium": "Chromium",
        "firefox": "Firefox", "firefox-bin": "Firefox", "Telegram": "Telegram", "telegram-desktop": "Telegram",
        "Discord": "Discord", "discord": "Discord", "vesktop": "Discord", "cs2": "CS2", "java": "Minecraft",
        "sober": "Roblox", "obs": "OBS", "gpu-screen-recorder": "Кліпи", "wf-recorder": "Запис екрана",
        "kdeconnectd": "KDE Connect", "flatpak": "Flatpak", "apt": "apt", "http": "apt"}


def nice(name):
    return NICE.get(name, NICE.get(name.lower(), name))


def direct_cam_users():
    """Програми, що відкрили камеру напряму (дорого: fuser сканує всі /proc/*/fd)."""
    cam = set()
    devs = [f"/dev/{d}" for d in os.listdir("/dev") if d.startswith("video")]
    for pid in (run(["fuser"] + devs).split() if devs else []):   # один прохід /proc на всі камери
        comm = read(f"/proc/{pid.strip('m')}/comm") or ""
        if comm and comm not in ("pipewire", "wireplumber"):
            cam.add(nice(comm))
    return cam


def privacy_state(nodes, links, direct_cam=()):
    mic, cam, screen = set(), set(direct_cam), set()
    srcs = {i for i, p in nodes.items() if p.get("media.class") == "Audio/Source"}
    vsrc = {i: p for i, p in nodes.items() if p.get("media.class") == "Video/Source"}
    for o, i in links:
        p = nodes.get(i) or {}
        nm = p.get("node.name", "")
        app = p.get("application.name") or p.get("application.process.binary") or nm
        if o in srcs and p.get("media.class", "").startswith("Stream/Input/Audio") \
                and not nm.startswith(("soundpad", "input.soundpad")):
            mic.add(nice(app))
        elif o in vsrc and p.get("media.class", "").startswith("Stream/Input/Video"):
            if any(k in vsrc[o].get("node.name", "") for k in ("xdph", "screencast", "portal")):
                screen.add(nice(app))
            else:
                cam.add(nice(app))
    for pidf, label in ((f"{RUN}/record.pid", "Запис екрана"),):
        try:
            os.kill(int(open(pidf).read()), 0); screen.add(label)
        except Exception:
            pass
    clips = clips_running()
    return {"mic": sorted(mic), "cam": sorted(cam), "screen": sorted(screen), "clips": clips}


def privacy_waybar(pv):
    icons, cls, tip = [], [], []
    if pv["cam"]:
        icons.append("󰄀"); cls.append("cam"); tip.append("󰄀 Камера: " + ", ".join(pv["cam"]))
    if pv["mic"]:
        icons.append("󰍬"); cls.append("mic"); tip.append("󰍬 Мікрофон: " + ", ".join(pv["mic"]))
    if pv["screen"]:
        icons.append("󰹑"); cls.append("screen"); tip.append("󰹑 Екран: " + ", ".join(pv["screen"]))
    if pv["clips"]:
        tip.append("󰻃 Буфер кліпів записує екран (зберігається лише за Alt+F10)")
        if not icons:
            icons.append("󰻃"); cls.append("soft")
    return {"text": "  ".join(icons), "class": " ".join(cls) or "none", "tooltip": "\n".join(tip)}


# ═════════════════════════ Хто використовує мережу (71) ═════════════════════════
class NetApps:
    """TCP-трафік кожної програми (ss бачить лічильники байтів своїх сокетів без root)."""
    def __init__(self):
        self.prev, self.t, self.dev_prev = {}, None, None

    def iface_bytes(self):
        _gw, dev = gateway()
        for line in open("/proc/net/dev"):
            if dev and line.strip().startswith(dev + ":"):
                v = line.split(":", 1)[1].split()
                return int(v[0]), int(v[8])
        return None

    def sample(self):
        cur, key, proc = {}, None, None
        for line in run(["ss", "-tinpH"]).splitlines():
            if not line[:1].isspace():
                parts = line.split()
                m = re.search(r'users:\(\("([^"]+)"', line)
                key = (parts[3], parts[4]) if len(parts) > 4 else None
                proc = m.group(1) if m else None
            elif key and proc:
                r = re.search(r"bytes_received:(\d+)", line)
                t = re.search(r"bytes_sent:(\d+)", line)
                cur[key] = (nice(proc), int(r.group(1)) if r else 0, int(t.group(1)) if t else 0)
        now = time.time()
        dev = self.iface_bytes()
        apps, total = {}, None
        if self.t:
            dt = max(0.5, now - self.t)
            for k, (name, rx, tx) in cur.items():
                prx, ptx = self.prev.get(k, (name, 0, 0))[1:]
                drx, dtx = max(0, rx - prx), max(0, tx - ptx)
                if drx or dtx:
                    a = apps.setdefault(name, [0, 0])
                    a[0] += drx / dt; a[1] += dtx / dt
            if dev and self.dev_prev:
                total = [max(0, dev[0] - self.dev_prev[0]) / dt, max(0, dev[1] - self.dev_prev[1]) / dt]
        self.prev, self.t, self.dev_prev = cur, now, dev
        top = sorted(([n, round(v[0]), round(v[1])] for n, v in apps.items()), key=lambda x: -(x[1] + x[2]))
        return {"apps": top[:10], "total": [round(x) for x in total] if total else None}


def human_rate(b):
    for unit, k in (("МБ/с", 1e6), ("КБ/с", 1e3)):
        if b >= k:
            return f"{b / k:.1f} {unit}" if b < 10 * k else f"{b / k:.0f} {unit}"
    return f"{b:.0f} Б/с"


# ═════════════════════════ Здоров'я системи ═════════════════════════
def hwmon(name, sensor="temp1_input"):
    for h in os.listdir("/sys/class/hwmon"):
        try:
            if open(f"/sys/class/hwmon/{h}/name").read().strip() == name:
                return int(open(f"/sys/class/hwmon/{h}/{sensor}").read()) / 1000
        except Exception:
            pass
    return None


def read(path, cast=str):
    try:
        return cast(open(path).read().strip())
    except Exception:
        return None


class Health:
    def __init__(self):
        self.prev_cpu = None
        self.smart, self.smart_t = {}, 0

    def cpu_load(self):
        v = list(map(int, open("/proc/stat").readline().split()[1:]))
        idle, total = v[3] + v[4], sum(v)
        r = None
        if self.prev_cpu:
            di, dt = idle - self.prev_cpu[0], total - self.prev_cpu[1]
            r = round(100 * (1 - di / dt)) if dt else 0
        self.prev_cpu = (idle, total)
        return r

    def nvme_smart(self):
        if time.time() - self.smart_t < 300:
            return self.smart
        self.smart_t = time.time()
        tree = run(["busctl", "--system", "tree", "--list", "org.freedesktop.UDisks2"])
        for path in re.findall(r"(/org/freedesktop/UDisks2/drives/\S+)", tree):
            out = run(["gdbus", "call", "--system", "-d", "org.freedesktop.UDisks2", "-o", path, "-m",
                       "org.freedesktop.UDisks2.NVMe.Controller.SmartGetAttributes", "{}"])
            if "percent_used" in out:
                g = lambda k: (re.search(rf"'{k}': <(?:byte|uint\d+) (0x[0-9a-f]+|\d+)>", out) or [None, None])[1]
                num = lambda v: int(v, 16) if v and v.startswith("0x") else int(v) if v else None
                self.smart = {"used": num(g("percent_used")), "spare": num(g("avail_spare")),
                              "errors": num(g("media_errors")), "unsafe": num(g("unsafe_shutdowns")),
                              "written_tb": round((num(g("total_data_written")) or 0) / 1e12, 1)}
                break
        return self.smart

    def read(self):
        mem = dict(re.findall(r"(\w+):\s+(\d+)", open("/proc/meminfo").read()))
        bat = "/sys/class/power_supply/BAT0"
        full = read(f"{bat}/energy_full", int) or read(f"{bat}/charge_full", int)
        design = read(f"{bat}/energy_full_design", int) or read(f"{bat}/charge_full_design", int)
        disks = []
        for mnt, label in (("/", "Система"), (H, "Домашня")):
            try:
                u = shutil.disk_usage(mnt)
                if not any(d["total"] == u.total and d["free"] == u.free for d in disks):
                    disks.append({"label": label, "total": u.total, "free": u.free})
            except OSError:
                pass
        gpu_busy = None
        for c in sorted(os.listdir("/sys/class/drm")):
            gpu_busy = gpu_busy if gpu_busy is not None else read(f"/sys/class/drm/{c}/device/gpu_busy_percent", int)
        return {
            "cpu_temp": hwmon("k10temp") or hwmon("coretemp"), "cpu_load": self.cpu_load(),
            "gpu_temp": hwmon("amdgpu"), "gpu_busy": gpu_busy,
            "nvme_temp": hwmon("nvme"), "smart": self.nvme_smart(),
            "ram_used": 1 - int(mem.get("MemAvailable", 0)) / max(1, int(mem.get("MemTotal", 1))),
            "ram_total": int(mem.get("MemTotal", 0)) * 1024,
            "battery_health": round(100 * full / design) if full and design else None,
            "battery_cycles": read(f"{bat}/cycle_count", int),
            "disks": disks,
        }


# ═════════════════════════ MangoHud ═════════════════════════
def mangohud_conf(visible, pos):
    p = palette()
    h = lambda k, d: p.get(k, d).lstrip("#")
    return f"""# Генерує gamecenter.py (кольори з теми Material You) — не редагуй вручну
{'' if visible else 'no_display'}
legacy_layout=false
position={pos}
round_corners=12
background_alpha=0.55
background_color={h('surface', '#101014')}
text_color={h('on_surface', '#e6e3ec')}
gpu_color={h('primary', '#c7c0d5')}
cpu_color={h('tertiary', '#d2bec3')}
vram_color={h('primary', '#c7c0d5')}
ram_color={h('tertiary', '#d2bec3')}
engine_color={h('primary', '#c7c0d5')}
frametime_color={h('primary', '#c7c0d5')}
font_size=18
fps
frametime=0
frame_timing
cpu_stats
cpu_temp
gpu_stats
gpu_temp
ram
vram
toggle_hud=Shift_R+F12
blacklist=steamwebhelper,steam,python3,nautilus,foot,hyprsettings,soundpad,gamecenter
"""


def apply_mangohud(gamemode_on, s, last=[None]):
    visible = s["overlay"] == "always" or (s["overlay"] == "gamemode" and gamemode_on)
    try:
        cmt = os.path.getmtime(COLORS)
    except OSError:
        cmt = 0
    key = (visible, s["overlay_pos"], cmt)
    if key == last[0] and os.path.exists(MANGO):
        return
    last[0] = key
    os.makedirs(os.path.dirname(MANGO), exist_ok=True)
    write_atomic(MANGO, mangohud_conf(visible, s["overlay_pos"]))


# ═════════════════════════ Демон ═════════════════════════
def daemon():
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    router = Pinger(lambda: gateway()[0])
    inet = Pinger(lambda: INTERNET if gateway()[0] else None)
    router.start(); inet.start()
    health = Health()
    netapps = NetApps()
    prev_hfp = None
    hot = collections.Counter()
    alerted = {}
    ps_tried_for = None
    clips_state = {}

    def alert(key, every, *args, **kw):
        if time.time() - alerted.get(key, 0) > every:
            alerted[key] = time.time()
            notify(*args, **kw)

    def ask_hfp(app):
        out = run(["notify-send", "-a", "Ігровий центр", "-i", "audio-headset", "-A", "laptop=Мікрофон ноутбука",
                   "-A", "keep=Залишити", "Навушники перейшли в режим гарнітури",
                   f"Звук став моно й глухим, бо {app or 'програма'} бере мікрофон навушників."], timeout=120)
        if out.strip() == "laptop":
            bt_a2dp()

    tick = 0
    slow = {"wifi": None, "net_apps": {}, "health": {}, "cam": set()}
    while True:
        s = load_settings()
        gm = os.path.exists(GAMEMODE)
        try:   # панель відкрита (вона торкається файла щосекунди) → усе оновлювати швидко
            active = gm or time.time() - os.path.getmtime(PANEL_ALIVE) < 5
        except OSError:
            active = gm
        # у спокої: Wi-Fi і мережа — раз на 10 с
        if active or tick % 5 == 0:
            try:
                slow["wifi"] = wifi_info()
            except Exception:
                slow["wifi"] = None
            try:
                slow["net_apps"] = netapps.sample()
            except Exception:
                slow["net_apps"] = {}
        if active or tick % 15 == 0:   # камера напряму (не через PipeWire) і здоров'я — раз на 30 с
            try:
                slow["cam"] = direct_cam_users()
            except Exception:
                slow["cam"] = set()
            try:
                slow["health"] = health.read()
            except Exception as e:
                slow["health"] = {"error": str(e)}
        st = {"time": time.time(), "gamemode": gm, "router": router.stats(), "internet": inet.stats(),
              "wifi": slow["wifi"], "net_apps": slow["net_apps"], "health": slow["health"]}
        dump = pw()   # один pw-dump на цикл (раніше — два)
        try:
            st["audio"] = audio_state(dump)
        except Exception:
            st["audio"] = {}
        try:
            pv = privacy_state(dump[0], dump[1], slow["cam"])
            st["privacy"] = pv
            write_atomic(PRIVACY, json.dumps(privacy_waybar(pv)) + "\n")
        except Exception:
            pass

        # 20: навушники перейшли в гарнітуру не з нашої волі → запитати
        bt = (st["audio"] or {}).get("bt")
        hfp = bt["hfp"] if bt else None
        if hfp and prev_hfp is False and not os.path.exists(HFP_OK):
            threading.Thread(target=ask_hfp, args=(", ".join(bt["mic_users"]),), daemon=True).start()
        prev_hfp = hfp

        # 19: ігровий режим → вимкнути енергозбереження Wi-Fi (тихо, якщо є sudoers-правило)
        w = st["wifi"]
        if gm and s["wifi_ps_gamemode"] and w and w["power_save"] and ps_tried_for != "gm":
            ps_tried_for = "gm"
            wifi_ps_off(interactive=False)
        if not gm:
            ps_tried_for = None

        # 22: буфер кліпів (разом з ігровим режимом або завжди)
        want_clips = s["clips"] == "always" or (s["clips"] == "gamemode" and gm)
        clip_key = (want_clips, s["clips_len"], s["clips_mic"])
        if clip_key != clips_state.get("key") or (want_clips and not clips_running()
                                                  and time.time() - clips_state.get("t", 0) > 60):
            if clips_running() and (not want_clips or clip_key != clips_state.get("key")):
                subprocess.run([CLIPS, "stop"])
            if want_clips and not clips_running():
                subprocess.Popen([CLIPS, "start"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            clips_state.update(key=clip_key, t=time.time())
        st["clips"] = clips_running()

        # 23
        try:
            apply_mangohud(gm, s)
        except Exception:
            pass

        # 28: попередження
        hl = st["health"]
        if s["alerts"] and "error" not in hl:
            for k, lim, label in (("cpu_temp", 95, "Процесор"), ("gpu_temp", 95, "Відеокарта"), ("nvme_temp", 75, "SSD")):
                v = hl.get(k)
                hot[k] = hot[k] + 1 if v and v >= lim else 0
                if hot[k] >= 5:
                    alert(k, 900, f"{label} перегрівається: {v:.0f} °C",
                          "Перевірте, чи не закриті вентиляційні отвори.", "dialog-warning", "critical")
            for d in hl.get("disks", []):
                if d["total"] and d["free"] / d["total"] < 0.07:
                    alert("disk" + d["label"], 6 * 3600, f"Закінчується місце: {d['label'].lower()} тека",
                          f"Вільно лише {d['free'] / 1e9:.1f} ГБ", "drive-harddisk", "critical")
            sm = hl.get("smart") or {}
            if (sm.get("errors") or 0) > 0 or (sm.get("used") or 0) >= 90 or (sm.get("spare") or 100) < 15:
                alert("smart", 86400, "SSD зношується або має помилки",
                      f"Зношено {sm.get('used')}%, помилок {sm.get('errors')}. Зробіть резервну копію.",
                      "drive-harddisk", "critical")

        write_atomic(STATE, json.dumps(st, ensure_ascii=False))
        write_atomic(WAYBAR, json.dumps(waybar_json(st)) + "\n")
        tick += 1
        time.sleep(2)


def waybar_json(st):
    if not st.get("gamemode"):
        return {"text": "", "class": "hidden"}   # лише в ігровому режимі
    inet, router, w = st.get("internet") or {}, st.get("router") or {}, st.get("wifi") or {}
    cur = inet.get("cur")
    loss = inet.get("loss") or 0
    rmax = max([x for x in (router.get("history") or [])[-10:] if x is not None] or [0])
    cls = "off"
    if cur is not None:
        cls = "good" if cur < 40 else "warn" if cur < 80 else "bad"
        if loss >= 5 or rmax > 150:
            cls = "bad" if loss >= 5 else ("warn" if cls == "good" else cls)
    listeners = (st.get("audio") or {}).get("soundpad_listeners") or []
    text = f"󰊗  {cur:.0f} мс" if cur is not None else "󰊗  —"
    if listeners:
        text = "󰍬  " + text
    if st.get("clips"):
        text = "󰻃 " + text
    tip = [f"Інтернет: {cur:.0f} мс, втрати {loss}%, джитер {inet.get('jitter', 0):.0f} мс" if cur is not None
           else "Інтернет: немає відповіді"]
    if router.get("avg") is not None:
        tip.append(f"Wi-Fi до роутера: сер. {router['avg']:.0f} мс, макс. {router['max']:.0f} мс")
    if w.get("power_save"):
        tip.append("⚠ Енергозбереження Wi-Fi увімкнене — можливі стрибки пінгу")
    if listeners:
        tip.append("Soundpad-мікрофон слухають: " + ", ".join(listeners))
    if st.get("gamemode"):
        tip.append("Ігровий режим: увімкнено")
    if st.get("clips"):
        tip.append("󰻃 Буфер кліпів працює — Alt+F10 зберегти")
    tip.append("Клік — ігровий центр · ПКМ — ігровий режим")
    return {"text": text, "class": cls + (" gm" if st.get("gamemode") else ""), "tooltip": "\n".join(tip)}


def ensure_daemon():
    try:
        with open(LOCK, "a") as f:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            fcntl.flock(f, fcntl.LOCK_UN)
    except OSError:
        return
    subprocess.Popen([sys.executable, os.path.abspath(__file__), "daemon"], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


# ═════════════════════════ Панель ═════════════════════════
def panel(argv):
    # gtk4-layer-shell треба завантажити раніше за libwayland — перезапуск із LD_PRELOAD
    have_typelib = os.path.exists(f"{TYPELIBS}/Gtk4LayerShell-1.0.typelib") or \
        os.path.exists("/usr/lib/x86_64-linux-gnu/girepository-1.0/Gtk4LayerShell-1.0.typelib")
    if have_typelib and os.path.exists(LAYER_LIB) and "layer-shell" not in os.environ.get("LD_PRELOAD", ""):
        os.environ["LD_PRELOAD"] = (LAYER_LIB + " " + os.environ.get("LD_PRELOAD", "")).strip()
        os.environ["GI_TYPELIB_PATH"] = ":".join(filter(None, [TYPELIBS, os.environ.get("GI_TYPELIB_PATH")]))
        os.execv(sys.executable, [sys.executable] + argv)

    import gi
    gi.require_version("Gtk", "4.0")
    gi.require_version("Adw", "1")
    from gi.repository import Adw, Gdk, Gio, GLib, Gtk, Pango
    try:
        gi.require_version("Gtk4LayerShell", "1.0")
        from gi.repository import Gtk4LayerShell as LS
    except (ValueError, ImportError):
        LS = None

    sys.path.insert(0, os.path.dirname(SOUNDPAD))
    try:
        import soundpad as sp
    except Exception:
        sp = None

    CSS = """
window.gc { background: transparent; }
.gc-panel { background: alpha(@surface_container, 0.96); color: @on_surface; border-radius: 24px;
  border: 1px solid alpha(@outline_variant, 0.6); padding: 14px; }
* { font-family: "Roboto", "JetBrainsMono Nerd Font Propo", sans-serif; }
.nf { font-family: "JetBrainsMono Nerd Font Propo"; }
.title { font-size: 18px; font-weight: 700; }
.card { background: @surface_container_high; border-radius: 16px; padding: 12px 14px; }
.card-title { font-weight: 700; font-size: 14px; }
.card-icon { font-family: "JetBrainsMono Nerd Font Propo"; font-size: 18px; color: @primary; }
.big { font-size: 26px; font-weight: 700; }
.unit { color: @on_surface_variant; font-size: 12px; }
.dim { color: @on_surface_variant; font-size: 12px; }
.good { color: @primary; } .warn { color: @tertiary; } .bad { color: @error; }
.warnbox { background: @tertiary_container; color: @on_tertiary_container; border-radius: 12px; padding: 8px 10px; }
.badbox { background: @error_container; color: @on_error_container; border-radius: 12px; padding: 8px 10px; }
button.pill { border-radius: 999px; padding: 4px 14px; background: @surface_container_highest; color: @on_surface;
  font-weight: 500; }
button.pill:hover { background: alpha(@primary, .18); }
button.pill.on { background: @primary; color: @on_primary; }
button.gm { border-radius: 999px; padding: 6px 16px; background: @surface_container_high; font-weight: 700; }
button.gm.on { background: @tertiary_container; color: @on_tertiary_container; }
button.close { border-radius: 999px; min-width: 32px; min-height: 32px; padding: 0; background: @surface_container_high; }
button.snd { border-radius: 12px; padding: 8px; background: @surface_container_highest; color: @on_surface; font-size: 12px; }
button.snd:hover { background: alpha(@primary, .22); }
levelbar block.filled { background: @primary; border-radius: 999px; }
levelbar block.filled.high { background: @tertiary; }
levelbar block.filled.full { background: @error; }
levelbar block.empty { background: @surface_container_highest; border-radius: 999px; }
levelbar trough { min-height: 6px; }
dropdown > button { border-radius: 999px; background: @surface_container_highest; }
switch:checked { background: @primary; } switch:checked slider { background: @on_primary; }
"""

    def lbl(text="", css=(), x=0, **kw):
        return Gtk.Label(label=text, xalign=x, css_classes=list(css), **kw)

    def card(icon, title, extra=None):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, css_classes=["card"])
        head = Gtk.Box(spacing=8)
        head.append(lbl(icon, ["card-icon"]))
        head.append(lbl(title, ["card-title"], hexpand=True))
        if extra:
            head.append(extra)
        box.append(head)
        return box

    def level(frac):
        lb = Gtk.LevelBar(min_value=0, max_value=1, hexpand=True, valign=Gtk.Align.CENTER)
        lb.add_offset_value("low", 0.7); lb.add_offset_value("high", 0.85); lb.add_offset_value("full", 1.0)
        lb.set_value(min(1, max(0, frac or 0)))
        return lb

    class Panel(Gtk.ApplicationWindow):
        def __init__(self, app):
            super().__init__(application=app, title="Ігровий центр", css_classes=["gc"])
            self.app = app
            self.pal = palette()
            self.set_default_size(420, -1)
            if LS:
                LS.init_for_window(self)
                LS.set_namespace(self, "gamecenter")
                LS.set_layer(self, LS.Layer.OVERLAY)
                for e, m in ((LS.Edge.TOP, 10), (LS.Edge.BOTTOM, 10), (LS.Edge.LEFT, 10)):
                    LS.set_anchor(self, e, True); LS.set_margin(self, e, m)
                LS.set_keyboard_mode(self, LS.KeyboardMode.ON_DEMAND)
            else:
                self.set_size_request(420, 700)

            root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["gc-panel"],
                           width_request=420)
            # шапка
            head = Gtk.Box(spacing=8)
            head.append(lbl("󰊗", ["card-icon"]))
            head.append(lbl("Ігровий центр", ["title"], hexpand=True))
            self.gm_btn = Gtk.Button(css_classes=["gm"])
            self.gm_btn.connect("clicked", lambda *_: (subprocess.Popen([f"{H}/.config/hypr/scripts/gamemode.sh", "toggle"]),
                                                       GLib.timeout_add(600, lambda: (self.refresh(), False)[1])))
            head.append(self.gm_btn)
            cl = Gtk.Button(label="󰅖", css_classes=["close", "nf"], tooltip_text="Закрити (Esc)")
            cl.connect("clicked", lambda *_: app.quit())
            head.append(cl)
            root.append(head)

            body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
            sc = Gtk.ScrolledWindow(child=body, vexpand=True, hscrollbar_policy=Gtk.PolicyType.NEVER)
            sc.set_propagate_natural_height(True)
            root.append(sc)
            self.set_child(root)

            body.append(self.build_net())
            body.append(self.build_audio())
            body.append(self.build_soundpad())
            body.append(self.build_clips())
            body.append(self.build_overlay())
            body.append(self.build_health())

            keys = Gtk.EventControllerKey()
            keys.connect("key-pressed", lambda _c, k, *_: k == Gdk.KEY_Escape and (app.quit() or True))
            self.add_controller(keys)
            self.touched = False
            tap = Gtk.GestureClick(propagation_phase=Gtk.PropagationPhase.CAPTURE)
            tap.connect("pressed", lambda *_: setattr(self, "touched", True))
            self.add_controller(tap)
            self.connect("notify::is-active", self.on_active)
            self.refresh()
            GLib.timeout_add(1000, lambda: (self.refresh(), True)[1])

        def on_active(self, *_):
            # закривати при втраті фокусу лише після того, як у панелі вже клацали
            # (інакше Hyprland, повертаючи фокус вікну під курсором, закрив би її одразу)
            if not self.is_active() and self.touched and not getattr(self.app, "dialog_open", False):
                GLib.timeout_add(200, lambda: (not self.is_active() and self.app.quit(), False)[1])

        # ── мережа (19)
        def build_net(self):
            c = card("󰖩", "Мережа")
            row = Gtk.Box(spacing=12, homogeneous=True)
            self.net = {}
            for key, title in (("internet", "Інтернет"), ("router", "До роутера (Wi-Fi)")):
                b = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
                v = Gtk.Box(spacing=4)
                big = lbl("—", ["big"]); v.append(big); v.append(lbl("мс", ["unit"], valign=Gtk.Align.END, margin_bottom=5))
                b.append(lbl(title, ["dim"])); b.append(v)
                sub = lbl("", ["dim"]); b.append(sub)
                row.append(b)
                self.net[key] = (big, sub)
            c.append(row)
            self.graph = Gtk.DrawingArea(content_height=56, hexpand=True)
            self.graph.set_draw_func(self.draw_graph)
            c.append(self.graph)
            self.wifi_lbl = lbl("", ["dim"], wrap=True)
            c.append(self.wifi_lbl)
            self.hogs_lbl = lbl("", ["warnbox"], wrap=True)
            c.append(self.hogs_lbl)
            self.ps_box = Gtk.Box(spacing=8, css_classes=["warnbox"])
            self.ps_box.append(lbl("Енергозбереження Wi-Fi увімкнене — через нього стрибає пінг.", wrap=True,
                                   hexpand=True, max_width_chars=30))
            b = Gtk.Button(label="Вимкнути", css_classes=["pill"], valign=Gtk.Align.CENTER)
            b.connect("clicked", lambda *_: self.bg(lambda: wifi_ps_off(True)))
            self.ps_box.append(b)
            c.append(self.ps_box)
            return c

        def draw_graph(self, _a, cr, w, h):
            st = getattr(self, "st", {}) or {}

            def rgb(name, dflt):
                hx = self.pal.get(name, dflt).lstrip("#")
                return tuple(int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4))
            series = [((st.get("router") or {}).get("history") or [], rgb("tertiary", "#d2bec3")),
                      ((st.get("internet") or {}).get("history") or [], rgb("primary", "#c7c0d5"))]
            vals = [x for s, _ in series for x in s if x is not None]
            top = max(60, max(vals) if vals else 0) * 1.1
            cr.set_source_rgba(*rgb("outline_variant", "#49454f"), 0.5)
            cr.set_line_width(1)
            for ms in (50, 100, 200, 500):
                if ms < top:
                    y = h - h * ms / top
                    cr.move_to(0, y); cr.line_to(w, y)
            cr.stroke()
            for data, col in series:
                if len(data) < 2:
                    continue
                step = w / 59
                x0 = w - step * (len(data) - 1)
                cr.set_source_rgb(*col); cr.set_line_width(2)
                started = False
                for i, v in enumerate(data):
                    x = x0 + i * step
                    if v is None:
                        cr.stroke(); started = False
                        cr.set_source_rgba(*rgb("error", "#ffb4ab"), 0.8)
                        cr.rectangle(x - 1, 0, 2, h); cr.fill(); cr.set_source_rgb(*col)
                        continue
                    y = h - h * min(v, top) / top
                    (cr.line_to if started else cr.move_to)(x, y); started = True
                cr.stroke()

        # ── звук (20)
        def build_audio(self):
            c = card("󰋋", "Звук")
            self.bt_lbl = lbl("", wrap=True)
            c.append(self.bt_lbl)
            seg = Gtk.Box(spacing=6, homogeneous=True)
            self.a2dp_btn = Gtk.Button(label="Якісний звук", css_classes=["pill"],
                                       tooltip_text="A2DP: стерео, мікрофон — ноутбука")
            self.a2dp_btn.connect("clicked", lambda *_: self.bg(bt_a2dp))
            self.hfp_btn = Gtk.Button(label="Гарнітура", css_classes=["pill"],
                                      tooltip_text="Мікрофон навушників, але звук моно")
            self.hfp_btn.connect("clicked", lambda *_: self.bg(bt_headset))
            seg.append(self.a2dp_btn); seg.append(self.hfp_btn)
            self.seg = seg
            c.append(seg)
            r = Gtk.Box(spacing=8)
            r.append(lbl("Мікрофон", hexpand=True))
            self.mic_model = Gtk.StringList()
            self.mic_dd = Gtk.DropDown(model=self.mic_model)
            self.mic_dd.connect("notify::selected", self.on_mic)
            self.mic_names = []
            self._mic_lock = False
            r.append(self.mic_dd)
            c.append(r)
            return c

        def on_mic(self, *_):
            if self._mic_lock:
                return
            i = self.mic_dd.get_selected()
            if 0 <= i < len(self.mic_names):
                self.bg(lambda n=self.mic_names[i]: set_mic(n))

        # ── Soundpad (21)
        def build_soundpad(self):
            open_btn = Gtk.Button(label="Відкрити", css_classes=["pill"])
            open_btn.connect("clicked", lambda *_: (subprocess.Popen([SOUNDPAD]), self.app.quit()))
            c = card("󰎈", "Soundpad", open_btn)
            self.sp_lbl = lbl("", ["dim"], wrap=True)
            c.append(self.sp_lbl)
            grid = Gtk.FlowBox(selection_mode=Gtk.SelectionMode.NONE, homogeneous=True, max_children_per_line=3,
                               min_children_per_line=3, row_spacing=6, column_spacing=6)
            files = []
            if sp:
                d = sp.sounds_dir()
                files = sorted((f for f in os.listdir(d) if f.lower().endswith(sp.AUDIO_EXT)), key=str.lower)
            for n, f in enumerate(files[:12]):
                name = os.path.splitext(f)[0]
                b = Gtk.Button(css_classes=["snd"], tooltip_text=f"Super+Ctrl+{n + 1}" if n < 9 else None)
                b.set_child(lbl(f"{n + 1 if n < 9 else '·'}  {name}", ellipsize=Pango.EllipsizeMode.END))
                b.connect("clicked", lambda *_a, nm=name: subprocess.Popen([SOUNDPAD, "play", nm]))
                grid.append(b)
            if files:
                c.append(grid)
                stop = Gtk.Button(label="󰓛  Зупинити звуки  (Super+Ctrl+0)", css_classes=["pill"])
                stop.connect("clicked", lambda *_: subprocess.Popen([SOUNDPAD, "stop"]))
                c.append(stop)
            else:
                c.append(lbl("Звуків ще немає — додайте їх у Soundpad.", ["dim"]))
            return c

        # ── кліпи (22)
        def build_clips(self):
            folder = Gtk.Button(label="Тека", css_classes=["pill"])
            folder.connect("clicked", lambda *_: (os.makedirs(CLIPS_DIR, exist_ok=True),
                                                  subprocess.Popen(["xdg-open", CLIPS_DIR]), self.app.quit()))
            c = card("󰻃", "Кліпи", folder)
            self.clip_lbl = lbl("", ["dim"], wrap=True, max_width_chars=40)
            c.append(self.clip_lbl)
            self.clip_save = Gtk.Button(label="󰻃  Зберегти останні 30 с  (Alt+F10)", css_classes=["pill", "on"])
            self.clip_save.connect("clicked", lambda *_: (self.app.quit(), subprocess.Popen([CLIPS, "save"])))
            c.append(self.clip_save)
            s = load_settings()
            seg = Gtk.Box(spacing=6, homogeneous=True)
            self.clip_btns = {}
            for key, label in (("off", "Вимк."), ("gamemode", "З ігр. режимом"), ("always", "Завжди")):
                b = Gtk.Button(label=label, css_classes=["pill"])
                b.connect("clicked", lambda *_a, k=key: (self.save_opt("clips", k), self.update_clip_btns()))
                seg.append(b); self.clip_btns[key] = b
            c.append(seg)
            r = Gtk.Box(spacing=8)
            r.append(lbl("Тривалість", hexpand=True))
            self.lens = [15, 30, 60, 120]
            dd = Gtk.DropDown(model=Gtk.StringList.new(["15 с", "30 с", "1 хв", "2 хв"]))
            dd.set_selected(self.lens.index(s["clips_len"]) if s["clips_len"] in self.lens else 1)
            dd.connect("notify::selected", lambda w, _p: self.save_opt("clips_len", self.lens[w.get_selected()]))
            r.append(dd)
            c.append(r)
            r = Gtk.Box(spacing=8)
            r.append(lbl("Мій мікрофон у кліпі", hexpand=True))
            sw = Gtk.Switch(active=bool(s["clips_mic"]), valign=Gtk.Align.CENTER)
            sw.connect("notify::active", lambda w, _p: self.save_opt("clips_mic", w.get_active()))
            r.append(sw)
            c.append(r)
            self.update_clip_btns()
            return c

        def update_clip_btns(self):
            cur = load_settings()["clips"]
            for k, b in self.clip_btns.items():
                (b.add_css_class if k == cur else b.remove_css_class)("on")

        # ── оверлей (23)
        def build_overlay(self):
            c = card("󰄨", "Оверлей FPS (MangoHud)")
            s = load_settings()
            seg = Gtk.Box(spacing=6, homogeneous=True)
            self.ov_btns = {}
            for key, label in (("off", "Вимк."), ("gamemode", "З ігр. режимом"), ("always", "Завжди")):
                b = Gtk.Button(label=label, css_classes=["pill"])
                b.connect("clicked", lambda *_a, k=key: self.set_overlay(k))
                seg.append(b); self.ov_btns[key] = b
            c.append(seg)
            r = Gtk.Box(spacing=8)
            r.append(lbl("Кут екрана", hexpand=True))
            self.pos_keys = ["top-left", "top-right", "bottom-left", "bottom-right"]
            dd = Gtk.DropDown(model=Gtk.StringList.new(["Зліва вгорі", "Справа вгорі", "Зліва внизу", "Справа внизу"]))
            dd.set_selected(self.pos_keys.index(s["overlay_pos"]) if s["overlay_pos"] in self.pos_keys else 0)
            dd.connect("notify::selected", lambda w, _p: self.save_opt("overlay_pos", self.pos_keys[w.get_selected()]))
            r.append(dd)
            c.append(r)
            c.append(lbl("Права Shift+F12 — сховати/показати в грі. Працює в іграх Steam (Vulkan) після "
                         "перезапуску Steam.", ["dim"], wrap=True, max_width_chars=36))
            self.update_overlay_btns()
            return c

        def set_overlay(self, k):
            self.save_opt("overlay", k)
            self.update_overlay_btns()

        def update_overlay_btns(self):
            cur = load_settings()["overlay"]
            for k, b in self.ov_btns.items():
                (b.add_css_class if k == cur else b.remove_css_class)("on")

        def save_opt(self, k, v):
            s = load_settings(); s[k] = v; save_settings(s)

        # ── система (28)
        def build_health(self):
            c = card("󰍛", "Система")
            self.hgrid = Gtk.Grid(column_spacing=10, row_spacing=6)
            c.append(self.hgrid)
            self.hrows = {}
            for n, (key, title) in enumerate((("cpu", "Процесор"), ("gpu", "Відеокарта"), ("ram", "Пам'ять"),
                                              ("ssd", "SSD"), ("bat", "Батарея"))):
                t = lbl(title, ["dim"], width_chars=10)
                lv = level(0)
                v = lbl("", x=1, width_chars=14)
                self.hgrid.attach(t, 0, n, 1, 1); self.hgrid.attach(lv, 1, n, 1, 1); self.hgrid.attach(v, 2, n, 1, 1)
                self.hrows[key] = (lv, v)
            self.disk_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
            c.append(self.disk_box)
            self.health_warn = lbl("", ["badbox"], wrap=True)
            c.append(self.health_warn)
            return c

        def bg(self, fn):
            threading.Thread(target=lambda: (fn(), GLib.idle_add(self.refresh)), daemon=True).start()

        # ── оновлення
        def refresh(self):
            try:
                open(PANEL_ALIVE, "a").close(); os.utime(PANEL_ALIVE)
            except OSError:
                pass
            try:
                self.st = st = json.load(open(STATE))
                if time.time() - st.get("time", 0) > 10:
                    raise ValueError
            except Exception:
                ensure_daemon()
                self.st = st = {}
            gm = st.get("gamemode")
            if st and not gm:
                self.app.quit()
                return False
            self.gm_btn.set_label("󰊗  Ігровий режим" + (" увімк." if gm else ""))
            (self.gm_btn.add_css_class if gm else self.gm_btn.remove_css_class)("on")

            for key in ("internet", "router"):
                s = st.get(key) or {}
                big, sub = self.net[key]
                cur = s.get("cur")
                big.set_label(f"{cur:.0f}" if cur is not None else "—")
                for k in ("good", "warn", "bad"):
                    big.remove_css_class(k)
                if cur is not None:
                    lim = (40, 80) if key == "internet" else (10, 50)
                    big.add_css_class("good" if cur < lim[0] else "warn" if cur < lim[1] else "bad")
                if s.get("avg") is not None:
                    sub.set_label(f"сер. {s['avg']:.0f} · макс. {s['max']:.0f} · втрати {s['loss']}%")
                else:
                    sub.set_label("немає даних")
            self.graph.queue_draw()
            na = (st.get("net_apps") or {}).get("apps") or []
            hogs = [f"{n} ↓{human_rate(rx)}" for n, rx, tx in na if rx > 300_000][:3]
            self.hogs_lbl.set_label("󰇚  Качають зараз: " + ", ".join(hogs) + " — може підвищувати пінг" if hogs else "")
            self.hogs_lbl.set_visible(bool(hogs))
            w = st.get("wifi")
            if w:
                q = "відмінний" if (w["signal"] or -100) > -55 else "добрий" if (w["signal"] or -100) > -67 else "слабкий"
                band = "5 ГГц" if (w["freq"] or 0) > 4000 else "2,4 ГГц"
                self.wifi_lbl.set_label(f"{w['ssid']} · {band} · сигнал {w['signal']} дБм ({q}) · {w['rate'] or 0:.0f} Мбіт/с")
                self.ps_box.set_visible(bool(w["power_save"]))
            else:
                self.wifi_lbl.set_label("Дротове підключення або Wi-Fi вимкнено")
                self.ps_box.set_visible(False)

            a = st.get("audio") or {}
            bt = a.get("bt")
            if bt:
                mode = "гарнітура (моно)" if bt["hfp"] else "якісний звук"
                codec = f", {bt['codec'].upper()}" if bt.get("codec") else ""
                users = f"\nМікрофон навушників бере: {', '.join(bt['mic_users'])}" if bt["hfp"] and bt["mic_users"] else ""
                self.bt_lbl.set_label(f"{bt['name']}: {mode}{codec}{users}")
                (self.hfp_btn.add_css_class if bt["hfp"] else self.hfp_btn.remove_css_class)("on")
                (self.a2dp_btn.remove_css_class if bt["hfp"] else self.a2dp_btn.add_css_class)("on")
                self.seg.set_visible(True)
            else:
                self.bt_lbl.set_label("Bluetooth-навушники не підключено")
                self.seg.set_visible(False)
            srcs = a.get("sources") or []
            names = [s["name"] for s in srcs]
            if names != self.mic_names:
                self._mic_lock = True
                self.mic_names = names
                self.mic_model.splice(0, self.mic_model.get_n_items(),
                                      [("󰂯 " if s["bt"] else "") + (s["desc"][:20] + "…" if len(s["desc"]) > 21 else s["desc"]) for s in srcs])
                self._mic_lock = False
            if a.get("default_source") in names:
                i = names.index(a["default_source"])
                if self.mic_dd.get_selected() != i:
                    self._mic_lock = True; self.mic_dd.set_selected(i); self._mic_lock = False

            on = st.get("clips")
            ln = load_settings()["clips_len"]
            ln_t = f"{ln} с" if ln < 60 else f"{ln // 60} хв"
            self.clip_lbl.set_label(f"󰑊  Буфер працює: Alt+F10 або Super+Alt+C зберігає останні {ln_t}" if on else
                                    "Буфер вимкнено. Зберігається в ~/Відео/Кліпи, на диск пише лише при збереженні.")
            self.clip_save.set_label(f"󰻃  Зберегти останні {ln_t}")
            self.clip_save.set_sensitive(bool(on))

            ls = a.get("soundpad_listeners") or []
            self.sp_lbl.set_label("󰍬  Слухають: " + ", ".join(ls) if ls else
                                  "У Discord чи грі оберіть мікрофон «Soundpad мікрофон».")

            hl = st.get("health") or {}
            def setrow(k, frac, text):
                lv, v = self.hrows[k]; lv.set_value(min(1, max(0, frac or 0))); v.set_label(text)
            t = lambda x: f"{x:.0f} °C" if x is not None else "—"
            setrow("cpu", (hl.get("cpu_temp") or 0) / 100, f"{hl.get('cpu_load') or 0}% · {t(hl.get('cpu_temp'))}")
            setrow("gpu", (hl.get("gpu_temp") or 0) / 100, f"{hl.get('gpu_busy') or 0}% · {t(hl.get('gpu_temp'))}")
            setrow("ram", hl.get("ram_used"), f"{(hl.get('ram_used') or 0) * 100:.0f}% з {(hl.get('ram_total') or 0) / 2**30:.0f} ГБ")
            sm = hl.get("smart") or {}
            setrow("ssd", (hl.get("nvme_temp") or 0) / 85,
                   f"{t(hl.get('nvme_temp'))} · знос {sm.get('used', '?')}%")
            bh = hl.get("battery_health")
            cyc = f" · {hl['battery_cycles']} цикл." if hl.get("battery_cycles") else ""
            lv, v = self.hrows["bat"]; lv.set_value((bh or 0) / 100)
            v.set_label(f"здоров'я {bh}%{cyc}" if bh else "—")
            for k in ("bat",):   # для батареї «повна» шкала — добре, а не погано
                lv.remove_offset_value("low"); lv.remove_offset_value("high"); lv.remove_offset_value("full")
            while (ch := self.disk_box.get_first_child()):
                self.disk_box.remove(ch)
            for d in hl.get("disks", []):
                r = Gtk.Box(spacing=10)
                used = 1 - d["free"] / d["total"] if d["total"] else 0
                r.append(lbl(d["label"], ["dim"], width_chars=10))
                r.append(level(used))
                r.append(lbl(f"вільно {d['free'] / 1e9:.0f} ГБ", x=1, width_chars=14))
                self.disk_box.append(r)
            warns = []
            for k, lim, label in (("cpu_temp", 90, "Процесор"), ("gpu_temp", 90, "Відеокарта"), ("nvme_temp", 70, "SSD")):
                if (hl.get(k) or 0) >= lim:
                    warns.append(f"{label} гарячий: {hl[k]:.0f} °C")
            if (sm.get("errors") or 0) > 0:
                warns.append(f"SSD: помилок носія {sm['errors']}")
            self.health_warn.set_label("\n".join(warns))
            self.health_warn.set_visible(bool(warns))
            return False

    class App(Adw.Application):
        def __init__(self):
            super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
            self.win = None

        def do_startup(self):
            Adw.Application.do_startup(self)
            Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)
            try:
                pal = open(COLORS).read()
            except Exception:
                pal = ""
            css = Gtk.CssProvider()
            css.load_from_string(pal + CSS)
            Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css,
                                                      Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        def do_command_line(self, cl):
            if self.win:          # повторний виклик — закрити, як центр сповіщень
                self.win.set_visible(False)
                self.quit()
                return 0
            ensure_daemon()
            self.win = Panel(self)
            self.win.present()
            return 0

    App().run(argv[:1])


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "daemon":
        daemon()
    elif cmd == "bt-a2dp":
        bt_a2dp()
    elif cmd == "bt-headset":
        bt_headset()
    elif cmd == "mic" and len(sys.argv) > 2:
        set_mic(sys.argv[2])
    elif cmd == "wifi-ps-off":
        sys.exit(0 if wifi_ps_off(True) else 1)
    elif cmd == "overlay" and len(sys.argv) > 2:
        s = load_settings(); s["overlay"] = sys.argv[2]; save_settings(s)
    elif cmd in ("", "toggle"):
        # у режимі Quickshell панель — gamecenter/GameCenter.qml (цей файл лишається daemon-ом і для waybar)
        try:
            if open(f"{H}/.config/hypr/shell.conf").read().strip() == "quickshell" and subprocess.run(
                    ["timeout", "1", f"{H}/.local/bin/qs", "ipc", "call", "gamecenter", "toggle"],
                    capture_output=True).returncode == 0:
                return
        except OSError:
            pass
        if not os.path.exists(GAMEMODE):
            subprocess.Popen([f"{H}/.config/hypr/scripts/osd.sh",
                              "Ігровий центр працює в ігровому режимі — Super+G", "input-gaming-symbolic"])
            return
        panel(sys.argv[:1])
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
