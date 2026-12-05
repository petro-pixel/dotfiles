#!/usr/bin/env python3
"""Soundpad — дошка звуків, яку чують співрозмовники (Discord, Telegram, ігри).

Як працює:
  * `soundpad.py mic-daemon` (фоновий процес) створює в PipeWire два віртуальні пристрої:
      «Soundpad (мікшер)»  — sink, у який грають звуки;
      «Soundpad мікрофон» — source, який обирають у Discord/грі як мікрофон.
    Поки хтось слухає «Soundpad мікрофон», демон додає туди ще й справжній мікрофон
    (тобто ваш голос + звуки). Коли ніхто не слухає — справжній мікрофон не чіпаємо
    (Bluetooth-навушники не перемикаються в поганий режим гарнітури).
  * `soundpad.py` — вікно з кнопками звуків (GTK4/libadwaita, тема Material You).
  * `soundpad.py play <назва>` / `stop` — для гарячих клавіш.

Звуки лежать у ~/Музика/Soundpad (будь-які формати, що розуміє GStreamer).
"""
import fcntl
import json
import re
import os
import shutil
import signal
import subprocess
import sys
import time

H = os.path.expanduser("~")
CONF_DIR = f"{H}/.config/hypr/soundpad"
SETTINGS = f"{CONF_DIR}/settings.json"
LOCK = f"{os.environ.get('XDG_RUNTIME_DIR', '/tmp')}/soundpad-mic.lock"
MIX, MIC = "soundpad_mix", "soundpad_mic"
APP_ID = "ua.pixel.Soundpad"
AUDIO_EXT = (".mp3", ".wav", ".ogg", ".oga", ".opus", ".flac", ".m4a", ".aac", ".webm", ".mp4", ".wma")

DEFAULTS = {
    "volume": 0.8,          # гучність звуків у мікрофоні
    "monitor": True,        # чути звуки самому
    "monitor_volume": 0.5,
    "voice": True,          # додавати свій голос у віртуальний мікрофон
    "single": True,         # новий звук зупиняє попередній
    "default_mic": False,   # зробити «Soundpad мікрофон» мікрофоном за замовчуванням
    "real_mic": "",         # останній справжній мікрофон (щоб повернути)
    "loop": False,
    "mic": "",              # обраний мікрофон (node.name); "" — системний за замовчуванням
    "noise": False,         # шумоподавлення WebRTC (окремий процес PipeWire, лише коли мікрофон слухають)
}
NS = "soundpad_ns"
NS_CONF = f"{os.environ.get('XDG_RUNTIME_DIR', '/tmp')}/soundpad-noise.conf"


def noise_conf(mic):
    """Окремий екземпляр PipeWire з модулем echo-cancel (WebRTC): шумо- та ехоподавлення, автогучність."""
    return f"""context.properties = {{ log.level = 0 }}
context.spa-libs = {{ audio.convert.* = audioconvert/libspa-audioconvert  support.* = support/libspa-support }}
context.modules = [
  {{ name = libpipewire-module-rt flags = [ ifexists nofail ] }}
  {{ name = libpipewire-module-protocol-native }}
  {{ name = libpipewire-module-client-node }}
  {{ name = libpipewire-module-adapter }}
  {{ name = libpipewire-module-echo-cancel
    args = {{
      library.name = aec/libspa-aec-webrtc
      monitor.mode = true
      audio.channels = 1
      aec.args = {{ webrtc.noise_suppression = true webrtc.gain_control = true webrtc.high_pass_filter = true
                   webrtc.voice_detection = true webrtc.extended_filter = true webrtc.delay_agnostic = true }}
      capture.props = {{ node.name = "soundpad_ns_capture" target.object = "{mic}" node.dont-reconnect = true
                        node.passive = false }}
      source.props = {{ node.name = "{NS}" node.description = "Soundpad (шумоподавлення)" priority.session = 0
                       priority.driver = 0 }}
      playback.props = {{ node.name = "soundpad_ns_playback" }}
    }}
  }}
]
"""


def sounds_dir():
    try:
        music = subprocess.run(["xdg-user-dir", "MUSIC"], capture_output=True, text=True).stdout.strip()
    except Exception:
        music = ""
    d = os.path.join(music or f"{H}/Music", "Soundpad")
    os.makedirs(d, exist_ok=True)
    return d


def load_settings():
    s = dict(DEFAULTS)
    try:
        with open(SETTINGS) as f:
            s.update(json.load(f))
    except Exception:
        pass
    return s


def save_settings(s):
    os.makedirs(CONF_DIR, exist_ok=True)
    tmp = SETTINGS + ".tmp"
    with open(tmp, "w") as f:
        json.dump(s, f, ensure_ascii=False, indent=2)
    os.replace(tmp, SETTINGS)


# ───────────────────────── PipeWire ─────────────────────────
def pw_state():
    """Вузли, з'єднання і пристрої за замовчуванням з pw-dump."""
    try:
        data = json.loads(subprocess.run(["pw-dump"], capture_output=True, text=True, timeout=5).stdout or "[]")
    except Exception:
        return {}, [], {}
    nodes, links, defaults = {}, [], {}
    for o in data:
        t = o.get("type", "")
        if t.endswith(":Node"):
            p = o.get("info", {}).get("props", {})
            nodes[o["id"]] = p
        elif t.endswith(":Link"):
            i = o.get("info", {})
            links.append((i.get("output-node-id"), i.get("input-node-id")))
        elif t.endswith(":Metadata") and o.get("props", {}).get("metadata.name") == "default":
            for m in o.get("metadata") or []:
                v = m.get("value")
                if isinstance(v, dict) and "name" in v:
                    defaults[m["key"]] = v["name"]
    return nodes, links, defaults


def node_id(nodes, name):
    for i, p in nodes.items():
        if p.get("node.name") == name:
            return i
    return None


def real_sources(nodes):
    """Справжні мікрофони (без наших віртуальних і моніторів)."""
    out = []
    for i, p in nodes.items():
        n = p.get("node.name", "")
        if p.get("media.class") == "Audio/Source" and n != MIC and not n.startswith("soundpad"):
            out.append((n, p.get("node.description") or p.get("node.nick") or n))
    return out


def pick_real_mic(nodes, defaults, s):
    names = [n for n, _ in real_sources(nodes)]
    if s.get("mic") in names:
        return s["mic"]
    d = defaults.get("default.audio.source", "")
    if d in names:
        return d
    if s.get("real_mic") in names:
        return s["real_mic"]
    return names[0] if names else ""


def mic_daemon():
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return  # уже працює
    procs = {"mix": None, "feed": None, "ns": None}
    feed_mic = [""]
    ns_mic = [""]

    def kill(key):
        p = procs[key]
        if p and p.poll() is None:
            p.terminate()
            try:
                p.wait(2)
            except subprocess.TimeoutExpired:
                p.kill()
        procs[key] = None

    def bye(*_):
        kill("feed"); kill("ns"); kill("mix")
        sys.exit(0)
    signal.signal(signal.SIGTERM, bye)
    signal.signal(signal.SIGINT, bye)

    while True:
        if not procs["mix"] or procs["mix"].poll() is not None:
            procs["mix"] = subprocess.Popen([
                "pw-loopback", "-n", "soundpad", "-l", "20",
                "--capture-props", 'media.class=Audio/Sink node.name=soundpad_mix '
                                   'node.description="Soundpad (мікшер)" priority.session=0 priority.driver=0',
                "--playback-props", 'media.class=Audio/Source node.name=soundpad_mic '
                                    'node.description="Soundpad мікрофон" priority.session=0 priority.driver=0',
            ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(0.5)

        s = load_settings()
        nodes, links, defaults = pw_state()
        mic_id = node_id(nodes, MIC)
        mix_side = {i for i, p in nodes.items() if p.get("node.name", "").startswith("soundpad")}
        listeners = mic_id is not None and any(o == mic_id and i not in mix_side for o, i in links)
        real = pick_real_mic(nodes, defaults, s)
        if real and real != s.get("real_mic") and defaults.get("default.audio.source") == real:
            s2 = load_settings(); s2["real_mic"] = real; save_settings(s2)

        want = bool(s.get("voice") and listeners and real)
        # шумоподавлення: голос іде через soundpad_ns замість сирого мікрофона
        want_ns = want and s.get("noise")
        if want_ns and (not procs["ns"] or procs["ns"].poll() is not None or ns_mic[0] != real):
            kill("ns")
            with open(NS_CONF, "w") as f:
                f.write(noise_conf(real))
            procs["ns"] = subprocess.Popen(["pipewire", "-c", NS_CONF],
                                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            ns_mic[0] = real
            for _ in range(20):
                if node_id(pw_state()[0], NS) is not None:
                    break
                time.sleep(0.15)
        elif not want_ns and procs["ns"]:
            kill("ns")
        src = NS if want_ns and procs["ns"] and procs["ns"].poll() is None else real
        if want and (not procs["feed"] or procs["feed"].poll() is not None or feed_mic[0] != src):
            kill("feed")
            procs["feed"] = subprocess.Popen([
                "pw-loopback", "-n", "soundpad-voice", "-l", "20", "-C", src, "-P", MIX,
                "--capture-props", "node.dont-reconnect=true node.passive=false",
                "--playback-props", "node.dont-reconnect=true",
            ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            feed_mic[0] = src
        elif not want and procs["feed"]:
            kill("feed")
        time.sleep(1.5 if listeners else 3)   # ніхто не слухає → перевіряти вдвічі рідше


def ensure_daemon():
    try:
        with open(LOCK, "w") as f:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            fcntl.flock(f, fcntl.LOCK_UN)
    except OSError:
        return  # працює
    subprocess.Popen([sys.executable, os.path.abspath(__file__), "mic-daemon"],
                     start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def set_default_mic(on):
    """Перемкнути мікрофон за замовчуванням: Soundpad ↔ справжній."""
    s = load_settings()
    for _ in range(20):
        nodes, _, defaults = pw_state()
        if node_id(nodes, MIC) is not None:
            break
        time.sleep(0.25)
    if on:
        cur = defaults.get("default.audio.source", "")
        if cur and cur != MIC:
            s["real_mic"] = cur
        target = node_id(nodes, MIC)
    else:
        target = node_id(nodes, s.get("real_mic") or pick_real_mic(nodes, defaults, s))
    s["default_mic"] = on
    save_settings(s)
    if target is not None:
        subprocess.run(["wpctl", "set-default", str(target)])


def notify(title, body="", icon="audio-x-generic"):
    subprocess.Popen(["notify-send", "-a", "Soundpad", "-i", icon, title, body])


# ───────────────────────── GUI / відтворення ─────────────────────────
def gui(argv):
    import gi
    gi.require_version("Gtk", "4.0")
    gi.require_version("Adw", "1")
    gi.require_version("Gst", "1.0")
    from gi.repository import Adw, Gdk, Gio, GLib, Gst, Gtk, Pango

    Gst.init(None)
    SINK = "pulsesink" if Gst.ElementFactory.find("pulsesink") else "pipewiresink"

    def make_sink(device):
        e = Gst.ElementFactory.make(SINK)
        if SINK == "pulsesink":
            e.set_property("client-name", "Soundpad")
            if device:
                e.set_property("device", device)
        elif device:
            e.set_property("target-object", device)
        return e

    class Player:
        """Один звук: decodebin → tee → (віртуальний мікрофон, навушники)."""
        def __init__(self, app, path):
            self.app, self.path = app, path
            self.name = os.path.splitext(os.path.basename(path))[0]
            s = app.s
            p = self.pipe = Gst.Pipeline.new("sp")
            src = Gst.ElementFactory.make("uridecodebin")
            src.set_property("uri", Gst.filename_to_uri(path))
            conv = Gst.ElementFactory.make("audioconvert")
            res = Gst.ElementFactory.make("audioresample")
            tee = Gst.ElementFactory.make("tee")
            for e in (src, conv, res, tee):
                p.add(e)
            conv.link(res); res.link(tee)
            src.connect("pad-added", lambda _s, pad: pad.query_caps(None).to_string().startswith("audio")
                        and not conv.get_static_pad("sink").is_linked() and pad.link(conv.get_static_pad("sink")))
            self.vol_mic = self._branch(tee, MIX, s["volume"])
            self.vol_mon = self._branch(tee, None, s["monitor_volume"] if s["monitor"] else 0.0)
            bus = p.get_bus()
            bus.add_signal_watch()
            bus.connect("message", self._msg)
            p.set_state(Gst.State.PLAYING)

        def _branch(self, tee, device, vol):
            q = Gst.ElementFactory.make("queue")
            v = Gst.ElementFactory.make("volume")
            v.set_property("volume", vol)
            sink = make_sink(device)
            for e in (q, v, sink):
                self.pipe.add(e)
            q.link(v); v.link(sink)
            tee.link(q)
            return v

        def _msg(self, _bus, m):
            if m.type == Gst.MessageType.EOS:
                if self.app.s.get("loop"):
                    self.pipe.seek_simple(Gst.Format.TIME, Gst.SeekFlags.FLUSH, 0)
                else:
                    self.stop()
            elif m.type == Gst.MessageType.ERROR:
                err, _ = m.parse_error()
                notify("Не вдалося відтворити", f"{self.name}: {err.message}", "dialog-warning")
                self.stop()

        def stop(self):
            if self.pipe:
                self.pipe.get_bus().remove_signal_watch()
                self.pipe.set_state(Gst.State.NULL)
                self.pipe = None
                self.app.player_done(self)

        def position(self):
            if not self.pipe:
                return 0, 0
            ok1, pos = self.pipe.query_position(Gst.Format.TIME)
            ok2, dur = self.pipe.query_duration(Gst.Format.TIME)
            return (pos if ok1 else 0), (dur if ok2 else 0)

    CSS = """
@define-color accent_color @primary; @define-color accent_bg_color @primary; @define-color accent_fg_color @on_primary;
@define-color window_bg_color @surface; @define-color window_fg_color @on_surface;
@define-color headerbar_bg_color @surface; @define-color headerbar_fg_color @on_surface;
@define-color view_bg_color @surface_container_low; @define-color card_bg_color @surface_container;
@define-color popover_bg_color @surface_container_high; @define-color popover_fg_color @on_surface;
@define-color dialog_bg_color @surface_container_high; @define-color dialog_fg_color @on_surface;
@define-color destructive_bg_color @error; @define-color destructive_fg_color @on_error;
:root { --accent-color: @primary; --accent-bg-color: @primary; --accent-fg-color: @on_primary;
  --window-bg-color: @surface; --window-fg-color: @on_surface; --headerbar-bg-color: @surface;
  --headerbar-fg-color: @on_surface; --view-bg-color: @surface_container_low; --card-bg-color: @surface_container;
  --popover-bg-color: @surface_container_high; --popover-fg-color: @on_surface;
  --dialog-bg-color: @surface_container_high; --dialog-fg-color: @on_surface; }
* { font-family: "Roboto", sans-serif; }
button.pad { background: @surface_container_high; color: @on_surface; border-radius: 16px; padding: 10px;
  min-height: 72px; transition: all 150ms ease-out; border: 1px solid alpha(@outline_variant, .5); }
button.pad:hover { background: @surface_container_highest; border-radius: 20px; }
button.pad.playing { background: @primary_container; color: @on_primary_container; border-color: @primary; }
button.pad .ico { font-family: "JetBrainsMono Nerd Font Propo"; font-size: 20px; color: @primary; }
button.pad.playing .ico { color: @on_primary_container; }
button.pad .name { font-weight: 500; font-size: 13px; }
button.pad .key { font-size: 11px; font-weight: 700; color: @on_surface_variant; background: @surface_container_highest;
  border-radius: 6px; padding: 0 6px; }
.nowbar { background: @surface_container; border-radius: 999px; padding: 6px 8px 6px 18px; margin: 0 12px 12px 12px;
  border: 1px solid alpha(@outline_variant, .6); }
.nowbar progressbar trough { min-height: 4px; border-radius: 999px; background: @surface_container_highest; }
.nowbar progressbar progress { min-height: 4px; border-radius: 999px; background: @primary; }
.chip { border-radius: 999px; padding: 2px 12px; background: @secondary_container; color: @on_secondary_container;
  font-size: 12px; font-weight: 500; }
.chip.on { background: @primary_container; color: @on_primary_container; }
.empty .title { font-size: 18px; font-weight: 700; }
scale highlight { background: @primary; }
switch:checked { background: @primary; }
switch:checked slider { background: @on_primary; }
.pill { border-radius: 999px; }
.accent { color: @primary; font-family: "JetBrainsMono Nerd Font Propo"; }
"""

    class Win(Adw.ApplicationWindow):
        def __init__(self, app):
            super().__init__(application=app, title="Soundpad")
            self.app = app
            self.set_default_size(780, 560)
            self.buttons = {}

            tv = Adw.ToolbarView()
            hb = Adw.HeaderBar()
            add = Gtk.Button(icon_name="list-add-symbolic", tooltip_text="Додати звуки")
            add.connect("clicked", lambda *_: self.add_files())
            hb.pack_start(add)
            folder = Gtk.Button(icon_name="folder-open-symbolic", tooltip_text="Відкрити теку зі звуками")
            folder.connect("clicked", lambda *_: Gio.AppInfo.launch_default_for_uri(
                Gst.filename_to_uri(sounds_dir()), None))
            hb.pack_start(folder)
            link = Gtk.Button(icon_name="insert-link-symbolic", tooltip_text="Додати звук з YouTube за посиланням")
            link.connect("clicked", lambda *_: self.add_url())
            hb.pack_start(link)
            self.search = Gtk.SearchEntry(placeholder_text="Пошук звуку…", hexpand=True)
            self.search.connect("search-changed", lambda *_: self.flow.invalidate_filter())
            self.search.connect("activate", lambda *_: self.play_first_visible())
            clamp = Adw.Clamp(maximum_size=360, child=self.search)
            hb.set_title_widget(clamp)
            micb = Gtk.Button(icon_name="audio-input-microphone-symbolic", tooltip_text="Налаштування мікрофона")
            micb.connect("clicked", lambda *_: self.open_mic_dialog())
            hb.pack_end(micb)
            menu = Gtk.MenuButton(icon_name="emblem-system-symbolic", tooltip_text="Налаштування")
            menu.set_popover(self.build_settings())
            hb.pack_end(menu)
            tv.add_top_bar(hb)

            self.status = Gtk.Label(xalign=0, css_classes=["chip"], margin_start=14, margin_top=4, margin_bottom=4)
            top = Gtk.Box(spacing=8)
            top.append(self.status)
            hint = Gtk.Label(label="1–9 — грати · Esc — стоп · ПКМ — меню звуку", css_classes=["dim-label"],
                             hexpand=True, xalign=1, margin_end=14)
            top.append(hint)

            self.flow = Gtk.FlowBox(selection_mode=Gtk.SelectionMode.NONE, homogeneous=True,
                                    min_children_per_line=2, max_children_per_line=6,
                                    row_spacing=8, column_spacing=8, valign=Gtk.Align.START,
                                    margin_start=12, margin_end=12, margin_top=8, margin_bottom=12)
            self.flow.set_filter_func(self.filter)
            sc = Gtk.ScrolledWindow(vexpand=True, child=self.flow)
            self.empty = Adw.StatusPage(icon_name="audio-x-generic-symbolic", title="Тут поки тихо",
                                        description="Перетягніть сюди аудіофайли або натисніть «+».\n"
                                                    f"Звуки зберігаються в {sounds_dir()}")
            self.stack = Gtk.Stack()
            self.stack.add_named(sc, "grid")
            self.stack.add_named(self.empty, "empty")

            # нижня панель «зараз грає»
            self.now_name = Gtk.Label(xalign=0, ellipsize=Pango.EllipsizeMode.END, width_chars=18)
            self.now_prog = Gtk.ProgressBar(hexpand=True, valign=Gtk.Align.CENTER)
            stop = Gtk.Button(icon_name="media-playback-stop-symbolic", tooltip_text="Зупинити все (Esc)",
                              css_classes=["circular", "suggested-action"])
            stop.connect("clicked", lambda *_: app.stop_all())
            nb = Gtk.Box(spacing=12, css_classes=["nowbar"])
            nb.append(Gtk.Label(label="󰎈", css_classes=["accent"]))
            nb.append(self.now_name); nb.append(self.now_prog); nb.append(stop)
            self.nowbar = Gtk.Revealer(child=nb, transition_type=Gtk.RevealerTransitionType.SLIDE_UP)

            body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
            body.append(top); body.append(self.stack); body.append(self.nowbar)
            tv.set_content(body)
            self.toast = Adw.ToastOverlay(child=tv)
            self.set_content(self.toast)

            drop = Gtk.DropTarget.new(Gdk.FileList, Gdk.DragAction.COPY)
            drop.connect("drop", lambda _t, val, *_: self.import_files([f.get_path() for f in val.get_files()]))
            self.add_controller(drop)
            keys = Gtk.EventControllerKey()
            keys.connect("key-pressed", self.on_key)
            self.add_controller(keys)

            self.reload()
            self.update_status()
            GLib.timeout_add(250, self.tick)
            GLib.timeout_add_seconds(2, lambda: (self.update_status(), True)[1])
            mon = Gio.File.new_for_path(sounds_dir()).monitor_directory(Gio.FileMonitorFlags.NONE, None)
            mon.connect("changed", lambda *_: GLib.timeout_add(300, lambda: (self.reload(), False)[1]))
            self._mon = mon

        # ── налаштування
        def build_settings(self):
            s = self.app.s
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, margin_start=6, margin_end=6,
                          margin_top=6, margin_bottom=6, width_request=330)

            def scale(title, key, sub=None):
                row = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
                row.append(Gtk.Label(label=title, xalign=0, css_classes=["heading"]))
                sc = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 150, 5)
                sc.set_value(s[key] * 100)
                sc.set_draw_value(True)
                sc.set_format_value_func(lambda _s, v: f"{v:.0f}%")
                sc.connect("value-changed", lambda w: self.app.set_opt(key, w.get_value() / 100))
                row.append(sc)
                box.append(row)

            def switch(title, sub, key, cb=None):
                r = Gtk.Box(spacing=12)
                lb = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True)
                lb.append(Gtk.Label(label=title, xalign=0))
                lb.append(Gtk.Label(label=sub, xalign=0, wrap=True, max_width_chars=34,
                                    css_classes=["dim-label", "caption"]))
                sw = Gtk.Switch(active=s[key], valign=Gtk.Align.CENTER)
                sw.connect("notify::active", lambda w, _p: (cb or (lambda v: self.app.set_opt(key, v)))(w.get_active()))
                r.append(lb); r.append(sw)
                box.append(r)

            scale("Гучність у мікрофоні", "volume")
            scale("Гучність для себе", "monitor_volume")
            switch("Чути звуки самому", "Грати також у ваші навушники", "monitor")
            switch("Один звук за раз", "Новий звук зупиняє попередній", "single")
            switch("Повтор", "Зациклювати звук до зупинки", "loop")
            switch("Мікрофон за замовчуванням", "Програми без вибору мікрофона (браузер, Discord з «Default») "
                   "чутимуть Soundpad. Вимкніть, щоб повернути звичайний.", "default_mic",
                   lambda v: (self.app.s.update(default_mic=v),
                              GLib.idle_add(lambda: (set_default_mic(v), self.update_status(), False)[2])))
            box.append(Gtk.Label(label="У Discord/грі оберіть мікрофон «Soundpad мікрофон».", wrap=True,
                                 xalign=0, max_width_chars=40, css_classes=["dim-label", "caption"], margin_top=6))
            return Gtk.Popover(child=box)

        # ── мікрофон
        def open_mic_dialog(self):
            app = self.app
            nodes, _l, defaults = pw_state()
            srcs = real_sources(nodes)
            dlg = Adw.PreferencesDialog(title="Мікрофон", search_enabled=False)
            dlg.set_content_width(520)
            page = Adw.PreferencesPage()
            dlg.add(page)

            def cur_mic():
                n, _x, d = pw_state()
                name = pick_real_mic(n, d, load_settings())
                return name, node_id(n, name)

            # пристрій
            g = Adw.PreferencesGroup(title="Пристрій",
                                     description="Що змішується зі звуками у «Soundpad мікрофон».")
            page.add(g)
            names = [""] + [n for n, _ in srcs]
            labels = ["Системний (за замовчуванням)"] + [("󰂯  " if n.startswith("bluez") else "") + d for n, d in srcs]
            dev = Adw.ComboRow(title="Мікрофон", model=Gtk.StringList.new(labels))
            dev.set_selected(names.index(app.s.get("mic", "")) if app.s.get("mic", "") in names else 0)
            def bt_hint():
                n = names[dev.get_selected()] or pick_real_mic(*pw_state()[::2], load_settings())
                dev.set_subtitle("Bluetooth: поки мікрофон працює, звук у навушниках буде моно"
                                 if n.startswith("bluez") else "")
            def on_dev(*_):
                app.set_opt("mic", names[dev.get_selected()])
                bt_hint()
                GLib.timeout_add(400, lambda: (load_vol(), False)[1])
            dev.connect("notify::selected", on_dev)
            bt_hint()
            g.add(dev)

            vol_row = Adw.ActionRow(title="Гучність мікрофона")
            vol = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 150, 1)
            vol.set_hexpand(True); vol.set_size_request(220, -1); vol.set_valign(Gtk.Align.CENTER)
            vol.set_draw_value(True); vol.set_value_pos(Gtk.PositionType.RIGHT)
            vol.set_format_value_func(lambda _s, v: f"{v:.0f}%")
            vol.add_mark(100, Gtk.PositionType.BOTTOM, None)
            vol_row.add_suffix(vol)
            g.add(vol_row)
            mute = Adw.SwitchRow(title="Вимкнути мікрофон", subtitle="Співрозмовники чутимуть лише звуки")
            g.add(mute)
            busy = [False]

            def load_vol():
                _n, i = cur_mic()
                if i is None:
                    return
                out = subprocess.run(["wpctl", "get-volume", str(i)], capture_output=True, text=True).stdout
                m = re.search(r"([\d.]+)", out)
                busy[0] = True
                if m:
                    vol.set_value(float(m.group(1)) * 100)
                mute.set_active("MUTED" in out)
                busy[0] = False

            def set_vol(*_):
                if busy[0]:
                    return
                _n, i = cur_mic()
                if i is not None:
                    subprocess.run(["wpctl", "set-volume", str(i), f"{vol.get_value() / 100:.2f}"])
            def set_mute(*_):
                if busy[0]:
                    return
                _n, i = cur_mic()
                if i is not None:
                    subprocess.run(["wpctl", "set-mute", str(i), "1" if mute.get_active() else "0"])
            vol.connect("value-changed", set_vol)
            mute.connect("notify::active", set_mute)
            load_vol()

            # обробка
            g2 = Adw.PreferencesGroup(title="Обробка голосу")
            page.add(g2)
            voice = Adw.SwitchRow(title="Мій голос у мікрофоні", subtitle="Вимкніть, щоб у «Soundpad мікрофон» ішли лише звуки",
                                  active=app.s.get("voice", True))
            voice.connect("notify::active", lambda w, _p: app.set_opt("voice", w.get_active()))
            g2.add(voice)
            ns = Adw.SwitchRow(title="Шумоподавлення",
                               subtitle="Прибирає гул вентилятора, клавіатуру й фон, вирівнює гучність (WebRTC)",
                               active=app.s.get("noise", False))
            ns.connect("notify::active", lambda w, _p: app.set_opt("noise", w.get_active()))
            g2.add(ns)

            # перевірка
            g3 = Adw.PreferencesGroup(title="Перевірка",
                                      description="Так вас чують у Discord: голос + звуки Soundpad.")
            page.add(g3)
            test = Adw.SwitchRow(title="Перевірити мікрофон", subtitle="Показати рівень сигналу")
            g3.add(test)
            meter_row = Adw.ActionRow(title="Рівень")
            meter = Gtk.LevelBar(min_value=0, max_value=1, hexpand=True, valign=Gtk.Align.CENTER)
            meter.set_size_request(240, 8)
            meter.add_offset_value("low", 0.6); meter.add_offset_value("high", 0.85); meter.add_offset_value("full", 1)
            meter_row.add_suffix(meter)
            g3.add(meter_row)
            hear = Adw.SwitchRow(title="Чути себе", subtitle="Слухати свій мікрофон у навушниках")
            g3.add(hear)
            meter_row.set_sensitive(False); hear.set_sensitive(False)
            pipe = [None]

            def stop_test():
                if pipe[0]:
                    pipe[0].get_bus().remove_signal_watch()
                    pipe[0].set_state(Gst.State.NULL)
                    pipe[0] = None
                meter.set_value(0)

            def on_msg(_b, m):
                st = m.get_structure()
                if st and st.get_name() == "level":
                    rms = st.get_value("rms")
                    if rms:
                        meter.set_value(max(0, min(1, (max(rms) + 60) / 60)))

            def on_test(*_):
                on = test.get_active()
                meter_row.set_sensitive(on); hear.set_sensitive(on)
                if not on:
                    hear.set_active(False)
                    stop_test()
                    return
                src = "pulsesrc" if SINK == "pulsesink" else "pipewiresrc"
                dev_prop = "device" if src == "pulsesrc" else "target-object"
                p = Gst.parse_launch(f"{src} name=src ! audioconvert ! level interval=60000000 post-messages=true ! "
                                     f"volume name=hv volume=0 ! {SINK} name=out")
                p.get_by_name("src").set_property(dev_prop, MIC)
                if SINK == "pulsesink":
                    p.get_by_name("src").set_property("client-name", "Soundpad (перевірка)")
                bus = p.get_bus(); bus.add_signal_watch(); bus.connect("message::element", on_msg)
                p.set_state(Gst.State.PLAYING)
                pipe[0] = p
            test.connect("notify::active", on_test)
            hear.connect("notify::active", lambda w, _p: pipe[0] and pipe[0].get_by_name("hv").set_property(
                "volume", 1.0 if w.get_active() else 0.0))
            dlg.connect("closed", lambda *_: stop_test())
            dlg.present(self)

        def update_status(self):
            nodes, links, defaults = pw_state()
            mic = node_id(nodes, MIC)
            if mic is None:
                self.status.set_label("󰍭  Віртуальний мікрофон запускається…")
                self.status.remove_css_class("on")
                ensure_daemon()
                return
            users = [nodes.get(i, {}).get("application.name") or nodes.get(i, {}).get("node.name", "")
                     for o, i in links if o == mic and not nodes.get(i, {}).get("node.name", "").startswith("soundpad")]
            users = sorted({u for u in users if u})
            if users:
                self.status.set_label("󰍬  Слухають: " + ", ".join(users))
                self.status.add_css_class("on")
            else:
                d = " · за замовчуванням" if defaults.get("default.audio.source") == MIC else ""
                self.status.set_label(f"󰍬  «Soundpad мікрофон» готовий{d}")
                self.status.remove_css_class("on")

        # ── звуки
        def reload(self):
            d = sounds_dir()
            files = sorted((f for f in os.listdir(d) if f.lower().endswith(AUDIO_EXT)), key=str.lower)
            while (c := self.flow.get_first_child()):
                self.flow.remove(c)
            self.buttons = {}
            self.order = []
            for n, f in enumerate(files):
                path = os.path.join(d, f)
                b = Gtk.Button(css_classes=["pad"])
                inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
                head = Gtk.Box()
                head.append(Gtk.Label(label="󰐹", css_classes=["ico"], hexpand=True, xalign=0))
                if n < 9:
                    head.append(Gtk.Label(label=str(n + 1), css_classes=["key"], valign=Gtk.Align.START))
                inner.append(head)
                inner.append(Gtk.Label(label=os.path.splitext(f)[0], css_classes=["name"], xalign=0,
                                       ellipsize=Pango.EllipsizeMode.END, lines=2, wrap=True,
                                       wrap_mode=Pango.WrapMode.WORD_CHAR))
                b.set_child(inner)
                b.connect("clicked", lambda _b, p=path: self.app.toggle(p))
                g = Gtk.GestureClick(button=3)
                g.connect("pressed", lambda *_a, p=path, w=b: self.sound_menu(w, p))
                b.add_controller(g)
                b.path = path
                self.flow.append(b)
                self.buttons[path] = b
                self.order.append(path)
            self.stack.set_visible_child_name("grid" if files else "empty")
            self.refresh_playing()

        def filter(self, child):
            q = self.search.get_text().strip().lower()
            return not q or q in os.path.basename(child.get_child().path).lower()

        def visible_paths(self):
            out = []
            c = self.flow.get_first_child()
            while c:
                if self.filter(c):
                    out.append(c.get_child().path)
                c = c.get_next_sibling()
            return out

        def play_first_visible(self):
            v = self.visible_paths()
            if v:
                self.app.play(v[0])

        def sound_menu(self, widget, path):
            pop = Gtk.Popover()
            pop.set_parent(widget)
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)

            def item(label, cb):
                b = Gtk.Button(label=label, css_classes=["flat"])
                b.get_child().set_xalign(0)
                b.connect("clicked", lambda *_: (pop.popdown(), cb()))
                box.append(b)
            item("Перейменувати", lambda: self.rename(path))
            item("Видалити", lambda: self.delete(path))
            pop.set_child(box)
            pop.connect("closed", lambda p: GLib.idle_add(p.unparent))
            pop.popup()

        def rename(self, path):
            base, ext = os.path.splitext(os.path.basename(path))
            dlg = Adw.AlertDialog(heading="Перейменувати звук")
            entry = Gtk.Entry(text=base, activates_default=True)
            dlg.set_extra_child(entry)
            dlg.add_response("cancel", "Скасувати")
            dlg.add_response("ok", "Зберегти")
            dlg.set_response_appearance("ok", Adw.ResponseAppearance.SUGGESTED)
            dlg.set_default_response("ok")

            def done(_d, r):
                new = entry.get_text().strip().replace("/", "-")
                if r == "ok" and new and new != base:
                    dst = os.path.join(os.path.dirname(path), new + ext)
                    if not os.path.exists(dst):
                        os.rename(path, dst)
                        self.reload()
            dlg.connect("response", done)
            dlg.present(self)

        def delete(self, path):
            name = os.path.basename(path)
            Gio.File.new_for_path(path).trash(None)
            self.reload()
            t = Adw.Toast(title=f"«{name}» у кошику")
            self.toast.add_toast(t)

        def add_files(self):
            dlg = Gtk.FileDialog(title="Додати звуки")
            f = Gtk.FileFilter(name="Аудіо")
            f.add_mime_type("audio/*")
            f.add_mime_type("video/mp4"); f.add_mime_type("video/webm")
            store = Gio.ListStore.new(Gtk.FileFilter); store.append(f)
            dlg.set_filters(store)

            def done(d, res):
                try:
                    files = d.open_multiple_finish(res)
                except GLib.Error:
                    return
                self.import_files([files.get_item(i).get_path() for i in range(files.get_n_items())])
            dlg.open_multiple(self, None, done)

        def add_url(self):
            """Звук із YouTube / TikTok / будь-чого, що вміє yt-dlp; можна вирізати шматок."""
            dlg = Adw.AlertDialog(heading="Звук за посиланням",
                                  body="YouTube, TikTok, SoundCloud… Можна взяти лише шматок (секунди або хв:сек).")
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
            url = Gtk.Entry(placeholder_text="https://youtu.be/…", activates_default=True)
            clip = Gdk.Display.get_default().get_clipboard()

            def got_clip(c, r):
                try:
                    t = c.read_text_finish(r)
                except GLib.Error:
                    t = None
                if t and t.strip().startswith("http"):
                    url.set_text(t.strip())
            clip.read_text_async(None, got_clip)
            row = Gtk.Box(spacing=8, homogeneous=True)
            start = Gtk.Entry(placeholder_text="Початок (0:00)")
            end = Gtk.Entry(placeholder_text="Кінець (необов.)")
            row.append(start); row.append(end)
            name = Gtk.Entry(placeholder_text="Назва (необов.)")
            box.append(url); box.append(row); box.append(name)
            dlg.set_extra_child(box)
            dlg.add_response("cancel", "Скасувати")
            dlg.add_response("ok", "Завантажити")
            dlg.set_response_appearance("ok", Adw.ResponseAppearance.SUGGESTED)
            dlg.set_default_response("ok")

            def secs(t):
                t = t.strip()
                if not t:
                    return None
                v = 0
                for part in t.split(":"):
                    v = v * 60 + float(part)
                return v

            def done(_d, r):
                u = url.get_text().strip()
                if r != "ok" or not u:
                    return
                if not shutil.which("yt-dlp"):
                    self.toast.add_toast(Adw.Toast(title="Немає yt-dlp"))
                    return
                try:
                    a, b = secs(start.get_text()), secs(end.get_text())
                except ValueError:
                    self.toast.add_toast(Adw.Toast(title="Час має бути у форматі 12 або 1:05"))
                    return
                nm = name.get_text().strip().replace("/", "-")
                out = os.path.join(sounds_dir(), (nm or "%(title).60s") + ".%(ext)s")
                cmd = ["yt-dlp", "-x", "--audio-format", "opus", "--no-playlist", "--no-progress",
                       "--no-mtime", "-o", out]
                if a is not None or b is not None:
                    cmd += ["--download-sections", f"*{a or 0}-{b if b is not None else 'inf'}",
                            "--force-keyframes-at-cuts"]
                cmd.append(u)
                self.toast.add_toast(Adw.Toast(title="Завантажую звук…", timeout=3))
                proc = Gio.Subprocess.new(cmd, Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_PIPE)

                def fin(p, res):
                    try:
                        _o, err = p.communicate_utf8_finish(res)
                    except GLib.Error:
                        err = ""
                    if p.get_successful():
                        self.toast.add_toast(Adw.Toast(title="Звук додано"))
                        self.reload()
                    else:
                        msg = (err or "").strip().splitlines()[-1:] or ["невідома помилка"]
                        self.toast.add_toast(Adw.Toast(title="Не вдалося: " + msg[0][:80], timeout=6))
                proc.communicate_utf8_async(None, None, fin)
            dlg.connect("response", done)
            dlg.present(self)

        def import_files(self, paths):
            d = sounds_dir(); n = 0
            for p in paths:
                if p and os.path.isfile(p) and p.lower().endswith(AUDIO_EXT) and os.path.dirname(p) != d:
                    dst = os.path.join(d, os.path.basename(p))
                    base, ext = os.path.splitext(dst); k = 2
                    while os.path.exists(dst):
                        dst = f"{base} {k}{ext}"; k += 1
                    shutil.copy2(p, dst); n += 1
            self.reload()
            if n:
                self.toast.add_toast(Adw.Toast(title=f"Додано звуків: {n}"))
            return True

        def on_key(self, _c, keyval, _code, state):
            if self.search.has_focus() and keyval != Gdk.KEY_Escape:
                return False
            if keyval == Gdk.KEY_Escape:
                if self.search.get_text():
                    self.search.set_text("")
                else:
                    self.app.stop_all()
                return True
            ch = Gdk.keyval_to_unicode(keyval)
            if ch and chr(ch) in "123456789" and not state & Gdk.ModifierType.CONTROL_MASK:
                v = self.visible_paths()
                i = int(chr(ch)) - 1
                if i < len(v):
                    self.app.toggle(v[i])
                return True
            if keyval == Gdk.KEY_f and state & Gdk.ModifierType.CONTROL_MASK:
                self.search.grab_focus()
                return True
            if ch and chr(ch).isprintable() and not state & Gdk.ModifierType.CONTROL_MASK:
                self.search.grab_focus()
                self.search.set_text(self.search.get_text() + chr(ch))
                self.search.set_position(-1)
                return True
            return False

        def refresh_playing(self):
            playing = {p.path for p in self.app.players}
            for path, b in self.buttons.items():
                (b.add_css_class if path in playing else b.remove_css_class)("playing")
            self.nowbar.set_reveal_child(bool(playing))

        def tick(self):
            if self.app.players:
                p = self.app.players[-1]
                pos, dur = p.position()
                extra = f"  +{len(self.app.players) - 1}" if len(self.app.players) > 1 else ""
                self.now_name.set_label(p.name + extra)
                self.now_prog.set_fraction(min(1, pos / dur) if dur else 0)
            return True

    class App(Adw.Application):
        def __init__(self):
            super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
            self.s = load_settings()
            self.players = []
            self.win = None
            self.held = False

        def do_startup(self):
            Adw.Application.do_startup(self)
            Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)
            try:
                pal = open(f"{H}/.config/waybar/colors.css").read()
            except Exception:
                pal = ""
            css = Gtk.CssProvider()
            css.load_from_string(pal + CSS)
            Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css,
                                                      Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
            ensure_daemon()

        def do_command_line(self, cl):
            args = cl.get_arguments()[1:]
            cmd = args[0] if args else ""
            if cmd == "stop":
                self.stop_all()
            elif cmd == "play" and len(args) > 1:
                q = " ".join(args[1:]).lower()
                files = sorted(f for f in os.listdir(sounds_dir()) if f.lower().endswith(AUDIO_EXT))
                hit = next((f for f in files if os.path.splitext(f)[0].lower() == q), None) \
                    or next((f for f in files if q in f.lower()), None)
                if q.isdigit() and 0 < int(q) <= len(files):
                    hit = sorted(files, key=str.lower)[int(q) - 1]
                if hit:
                    self.play(os.path.join(sounds_dir(), hit))
                else:
                    notify("Звук не знайдено", q, "dialog-warning")
            else:
                if not self.win:
                    self.win = Win(self)
                    self.win.connect("close-request", self.on_close)
                self.win.present()
                if cmd == "mic":
                    GLib.idle_add(lambda: (self.win.open_mic_dialog(), False)[1])
            self._release_if_idle()
            return 0

        def on_close(self, *_):
            self.win = None
            if self.players and not self.held:
                self.hold(); self.held = True  # дограти звуки після закриття вікна
            return False

        def _release_if_idle(self):
            if not self.players and self.held:
                self.release(); self.held = False
            elif self.players and not self.win and not self.held:
                self.hold(); self.held = True

        def set_opt(self, key, val):
            self.s[key] = val
            s = load_settings(); s[key] = val; save_settings(s)
            for p in self.players:
                if key == "volume":
                    p.vol_mic.set_property("volume", val)
                elif key in ("monitor", "monitor_volume"):
                    p.vol_mon.set_property("volume", self.s["monitor_volume"] if self.s["monitor"] else 0.0)

        def play(self, path):
            if self.s.get("single"):
                self.stop_all()
            self.players.append(Player(self, path))
            self._changed()

        def toggle(self, path):
            mine = [p for p in self.players if p.path == path]
            if mine:
                for p in mine:
                    p.stop()
            else:
                self.play(path)

        def stop_all(self):
            for p in list(self.players):
                p.stop()

        def player_done(self, p):
            if p in self.players:
                self.players.remove(p)
            self._changed()

        def _changed(self):
            if self.win:
                self.win.refresh_playing()
            self._release_if_idle()

    App().run(argv)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "mic-daemon":
        mic_daemon()
    elif cmd == "mic-off":
        subprocess.run(["pkill", "-f", "soundpad.py mic-daemon"])
    else:
        ensure_daemon()
        gui(sys.argv)


if __name__ == "__main__":
    main()
