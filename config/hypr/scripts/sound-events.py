#!/usr/bin/env python3
"""Звуки для подій системи: USB-пристрій під'єднано/від'єднано, інтернет зник/з'явився.
Слухає `udevadm monitor` (без root) і `nmcli monitor`; грає через sound.sh (там же вимикач і гучність)."""
import fcntl, os, subprocess, threading, time

H = os.path.expanduser("~")
SOUND = f"{H}/.config/hypr/scripts/sound.sh"
LOCK = f"{os.environ.get('XDG_RUNTIME_DIR', '/tmp')}/sound-events.lock"
last = {}


def play(ev, gap=1.5):
    if time.time() - last.get(ev, 0) > gap:      # один пристрій = кілька udev-подій → один звук
        last[ev] = time.time()
        subprocess.Popen([SOUND, ev], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def usb():
    p = subprocess.Popen(["udevadm", "monitor", "--udev", "--subsystem-match=usb/usb_device", "--property"],
                         stdout=subprocess.PIPE, text=True)
    ev = {}
    for line in p.stdout:
        line = line.strip()
        if not line:
            if ev.get("DEVTYPE") == "usb_device" and ev.get("ACTION") in ("add", "remove"):
                play("usb-in" if ev["ACTION"] == "add" else "usb-out")
            ev = {}
        elif "=" in line:
            k, v = line.split("=", 1); ev[k] = v


def net():
    p = subprocess.Popen(["nmcli", "monitor"], stdout=subprocess.PIPE, text=True, env={**os.environ, "LC_ALL": "C"})
    state = None
    for line in p.stdout:
        if "Connectivity is now" in line:
            full = "'full'" in line
            if state is not None and full != state:
                play("net-up" if full else "net-down", 10)
            state = full


def main():
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return
    threading.Thread(target=usb, daemon=True).start()
    net()


if __name__ == "__main__":
    main()
