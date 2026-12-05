#!/usr/bin/env python3
"""Дзвінки з телефона на ПК (KDE Connect).

Слухає D-Bus-сигнал telephony.callReceived і показує власне сповіщення:
  дзвонить   → «📞 Дзвонить: Ім'я» з кнопкою «Показати телефон» (scrcpy — можна відповісти мишею)
  розмова    → сповіщення ховається
  пропущений → «Пропущений дзвінок»
Пауза/відновлення музики — вбудований плагін KDE Connect «pausemusic» (увімкнено в конфігу пристрою).
Дублікати сповіщень самого KDE Connect приховує правило в ~/.config/swaync/config.json.
"""
import fcntl
import os
import subprocess

from gi.repository import Gio, GLib

H = os.path.expanduser("~")
PHONE = f"{H}/.config/hypr/scripts/phone.sh"
LOCK = f"{os.environ.get('XDG_RUNTIME_DIR', '/tmp')}/phone-calls.lock"

bus = Gio.bus_get_sync(Gio.BusType.SESSION)
current = {"id": 0}
ours = set()          # id наших сповіщень — реагуємо лише на їхні кнопки


def notify(summary, body, icon, actions=(), urgency=1, timeout=-1, replace=0):
    hints = {"urgency": GLib.Variant("y", urgency), "category": GLib.Variant("s", "call.incoming"),
             "desktop-entry": GLib.Variant("s", "org.kde.kdeconnect.app")}
    r = bus.call_sync("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                      "org.freedesktop.Notifications", "Notify",
                      GLib.Variant("(susssasa{sv}i)", ("Телефон", replace, icon, summary, body, list(actions),
                                                       hints, timeout)),
                      GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, -1, None)
    nid = r.unpack()[0]
    ours.add(nid)
    return nid


def close(nid):
    if nid:
        try:
            bus.call_sync("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                          "org.freedesktop.Notifications", "CloseNotification", GLib.Variant("(u)", (nid,)),
                          None, Gio.DBusCallFlags.NONE, -1, None)
        except GLib.Error:
            pass


def on_call(_c, _s, _p, _i, _m, params):
    event, number, contact = params.unpack()
    number = (number or "").replace(" ", "").replace("-", "")
    who = contact or number or "Невідомий номер"
    sub = number if contact and number else ""
    if event == "ringing":
        current["id"] = notify(f"📞 Дзвонить: {who}", sub or "Вхідний дзвінок", "call-start",
                               ["screen", "Показати телефон", "default", "Показати телефон"], urgency=2, timeout=0,
                               replace=current["id"])
    elif event == "talking":
        close(current["id"]); current["id"] = 0
    elif event == "missedCall":
        close(current["id"]); current["id"] = 0
        notify(f"Пропущений дзвінок: {who}", sub, "call-missed", ["screen", "Відкрити телефон"], timeout=0)


def on_action(_c, _s, _p, _i, _m, params):
    nid, key = params.unpack()
    if nid in ours and key in ("screen", "default"):
        subprocess.Popen([PHONE, "mirror"], start_new_session=True)


def main():
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return
    bus.signal_subscribe(None, "org.kde.kdeconnect.device.telephony", "callReceived", None, None,
                         Gio.DBusSignalFlags.NONE, on_call)
    bus.signal_subscribe("org.freedesktop.Notifications", "org.freedesktop.Notifications", "ActionInvoked",
                         "/org/freedesktop/Notifications", None, Gio.DBusSignalFlags.NONE, on_action)
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
