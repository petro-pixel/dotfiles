#!/usr/bin/env python3
"""Автоматичний ігровий режим: стежить за вікнами Hyprland і вмикає gamemode.sh,
коли відкрита гра (Steam/Proton, Minecraft, Sober), та вимикає після її закриття.

- Вимикає лише те, що сам увімкнув: ручний режим (Win+G) не чіпає.
- Якщо під час гри вимкнути режим вручну — до закриття всіх ігор він сам не повернеться.
- Файл ~/.config/hypr/gamemode-auto.off вимикає автоматику (перемикач у «Налаштування → Живлення»).
"""
import json
import os
import re
import socket
import subprocess
import time

HOME = os.path.expanduser("~")
GM = f"{HOME}/.config/hypr/scripts/gamemode.sh"
DISABLED = f"{HOME}/.config/hypr/gamemode-auto.off"
RT = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
STATE = f"{RT}/hypr-gamemode"

# ті самі ігри, що й у conf/rules.lua (там їм вмикається tearing)
GAME_CLASS = re.compile(r"^(steam_app_\d+|gamescope|Minecraft.*|org\.vinegarhq\.Sober)$")
GAME_TITLE = re.compile(r"^Minecraft\*? ?\d")          # «Minecraft* 1.21.1 - Singleplayer», не вкладки браузера
NOT_GAME_CLASS = re.compile(r"(firefox|chrom|brave|zen|code|codium|org\.prismlauncher)", re.I)
EVENTS = ("openwindow", "closewindow", "windowtitlev2")


def games():
    try:
        clients = json.loads(subprocess.run(["hyprctl", "clients", "-j"], capture_output=True,
                                            text=True, timeout=3).stdout or "[]")
    except Exception:
        return None
    found = []
    for c in clients:
        cls, title = c.get("class", ""), c.get("title", "")
        if GAME_CLASS.match(cls) or (GAME_TITLE.match(title) and not NOT_GAME_CLASS.search(cls)):
            found.append(c.get("address"))
    return found


class Auto:
    def __init__(self):
        self.mine = os.path.exists(STATE + ".auto")   # перезапуск демона посеред гри
        self.suppressed = False

    def check(self):
        g = games()
        if g is None:
            return
        on = os.path.exists(STATE)
        if self.mine and not on:              # користувач вимкнув вручну під час гри
            self.mine = False
            self.suppressed = bool(g)
        if not g:
            self.suppressed = False
            if self.mine and on:
                subprocess.run([GM, "off"])
            self.mine = False
        elif not on and not self.suppressed and not os.path.exists(DISABLED):
            subprocess.run([GM, "on", "auto"])
            self.mine = True


def main():
    sock_path = f"{RT}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket2.sock"
    auto = Auto()
    while True:
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(sock_path)
            auto.check()
            buf = b""
            s.settimeout(None)
            pending = None
            while True:
                if pending is not None:
                    s.settimeout(max(0.0, pending - time.monotonic()))
                try:
                    data = s.recv(4096)
                except socket.timeout:
                    pending = None
                    s.settimeout(None)
                    auto.check()
                    continue
                if not data:
                    break
                buf += data
                *lines, buf = buf.split(b"\n")
                if pending is None and any(l.split(b">>")[0].decode(errors="ignore") in EVENTS for l in lines):
                    pending = time.monotonic() + 1.5   # дати вікну отримати клас/назву
        except (OSError, KeyError):
            pass
        time.sleep(2)
        if not os.path.exists(sock_path):         # Hyprland завершився
            return


if __name__ == "__main__":
    main()
