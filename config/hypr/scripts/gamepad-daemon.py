#!/usr/bin/env python3
"""Служба геймпада (без залежностей):
  • сповіщення, коли контролер підключився / відключився;
  • поки геймпадом користуються, тримає блокування простою systemd,
    тож hypridle не гасить і не блокує екран посеред гри
    (hypridle сам натискань геймпада не бачить).
Читає /dev/input/js* напряму (формат linux/joystick.h)."""
import glob, os, select, struct, subprocess, time

IDLE_HOLD = 90          # секунд після останньої дії геймпада, поки екран не гасне
AXIS_DEADZONE = 6000    # ігнорувати дрібне тремтіння стіків
SCAN_EVERY = 2.0        # як часто шукати нові пристрої
EVENT = struct.Struct("IhBB")   # time, value, type, number
JS_BUTTON, JS_AXIS, JS_INIT = 0x01, 0x02, 0x80


def notify(title, body, icon):
    subprocess.Popen(["notify-send", "-a", "Контролер", "-u", "low", "-i", icon, title, body],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def dev_name(path):
    try:
        with open(f"/sys/class/input/{os.path.basename(path)}/device/name") as f:
            return f.read().strip()
    except OSError:
        return "Контролер"


def is_joystick(path):
    """Ядро дає js* будь-якому пристрою з абсолютними осями (графічні планшети, VM-миші, віртуальні
    пристрої). Справжній контролер udev позначає ID_INPUT_JOYSTICK=1."""
    try:
        r = subprocess.run(["udevadm", "info", "-q", "property", "-n", path],
                           capture_output=True, text=True, timeout=2)
        return "ID_INPUT_JOYSTICK=1" in r.stdout.split()
    except Exception:
        return True


def waybar_refresh():
    # модуль custom/gamepad оновлюється за інтервалом; просимо оновити одразу (сигнал 12, якщо налаштований)
    subprocess.run(["pkill", "-RTMIN+12", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class Inhibitor:
    def __init__(self):
        self.proc = None

    def hold(self):
        if self.proc and self.proc.poll() is None:
            return
        self.proc = subprocess.Popen(
            ["systemd-inhibit", "--what=idle", "--who=Геймпад", "--why=Гра з геймпадом", "--mode=block",
             "sleep", "infinity"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def release(self):
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(2)
            except subprocess.TimeoutExpired:
                self.proc.kill()
        self.proc = None

    @property
    def active(self):
        return bool(self.proc and self.proc.poll() is None)


def main():
    devices = {}             # path -> (fd, name)
    ignored = set()          # js*, які не є контролерами
    inhibit = Inhibitor()
    last_activity = 0.0
    next_scan = 0.0
    first_scan = True
    try:
        while True:
            now = time.monotonic()
            if now >= next_scan:
                next_scan = now + SCAN_EVERY
                present = set(glob.glob("/dev/input/js*"))
                ignored &= present           # js-номер може дістатися іншому пристрою
                for path in present - devices.keys() - ignored:
                    if not is_joystick(path):
                        ignored.add(path)
                        continue
                    try:
                        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
                    except OSError:
                        continue
                    name = dev_name(path)
                    devices[path] = (fd, name)
                    if not first_scan:
                        notify("Контролер підключено", name, "input-gaming")
                        waybar_refresh()
                first_scan = False

            fds = {fd: path for path, (fd, _) in devices.items()}
            ready = select.select(list(fds), [], [], 1.0)[0] if fds else (time.sleep(1.0) or [])
            for fd in ready:
                path = fds[fd]
                try:
                    data = os.read(fd, EVENT.size * 64)
                except OSError:            # пристрій зник
                    data = None
                if not data:
                    os.close(fd)
                    name = devices.pop(path)[1]
                    notify("Контролер відключено", name, "input-gaming")
                    waybar_refresh()
                    continue
                for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
                    _, value, etype, _ = EVENT.unpack_from(data, i)
                    if etype & JS_INIT:
                        continue
                    if etype & JS_BUTTON or (etype & JS_AXIS and abs(value) > AXIS_DEADZONE):
                        last_activity = time.monotonic()

            if time.monotonic() - last_activity < IDLE_HOLD:
                inhibit.hold()
            elif inhibit.active:
                inhibit.release()
    finally:
        inhibit.release()


if __name__ == "__main__":
    main()
