#!/usr/bin/env python3
"""Google для Quickshell через акаунт GNOME Online Accounts (окремий вхід і ключі не потрібні).
Токен береться з GOA по D-Bus при кожному запуску й нікуди, крім Google, не передається.

google.py                 — оновити кеш $XDG_RUNTIME_DIR/google.json (пошта, події, завдання) і вивести його
google.py complete L ID   — позначити завдання ID у списку L виконаним
google.py addtask ТЕКСТ   — нове завдання в основному списку
google.py quickadd ТЕКСТ  — нова подія з фрази («Зустріч завтра о 15:00»), Google сам розбирає дату
Що доступно токену GOA: пошта — IMAP (Gmail API у проєкті GNOME вимкнений), Calendar API, Tasks API."""
import email.header, email.utils, imaplib, json, os, re, subprocess, sys, time, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone

RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
CACHE = os.path.join(RUN, "google.json")
GOA = ["gdbus", "call", "--session", "--dest", "org.gnome.OnlineAccounts"]


def goa_account():
    out = subprocess.run(GOA + ["--object-path", "/org/gnome/OnlineAccounts", "--method",
                                "org.freedesktop.DBus.ObjectManager.GetManagedObjects"],
                         capture_output=True, text=True, timeout=10).stdout
    # gdbus друкує тип «objectpath» лише перед першим ключем → шукаємо шляхи акаунтів і ділимо вивід по них
    paths = list(re.finditer(r"'(/org/gnome/OnlineAccounts/Accounts/[^']+)'", out))
    for i, m in enumerate(paths):
        chunk = out[m.end():paths[i + 1].start() if i + 1 < len(paths) else len(out)]
        if "'ProviderType': <'google'>" in chunk:
            ident = re.search(r"'Identity': <'([^']+)'>", chunk)
            return m.group(1), ident.group(1) if ident else ""
    return None, ""


def token(path):
    out = subprocess.run(GOA + ["--object-path", path, "--method",
                                "org.gnome.OnlineAccounts.OAuth2Based.GetAccessToken"],
                         capture_output=True, text=True, timeout=15).stdout
    m = re.match(r"\('([^']+)'", out)
    if not m:
        raise RuntimeError("GOA не видав токен (акаунт потребує повторного входу?)")
    return m.group(1)


def api(tok, url, method="GET", body=None):
    req = urllib.request.Request(url, method=method, headers={"Authorization": "Bearer " + tok})
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, data=data, timeout=15) as r:
        raw = r.read()
        return json.loads(raw) if raw else {}


def dec(s):
    try:
        s = str(email.header.make_header(email.header.decode_header(s or "")))
    except Exception:
        s = s or ""
    return " ".join(s.split())          # згорнуті заголовки містять переноси рядків


def mail(tok, user):
    m = imaplib.IMAP4_SSL("imap.gmail.com", timeout=15)
    m.authenticate("XOAUTH2", lambda _: f"user={user}\x01auth=Bearer {tok}\x01\x01".encode())
    m.select("INBOX", readonly=True)
    # лише свіжі (7 днів) з «Основних»: усіх непрочитаних зазвичай тисячі — така цифра нічого не каже
    _, d = m.search(None, "X-GM-RAW", '"category:primary is:unread newer_than:7d"')
    ids = d[0].split()
    _, dall = m.search(None, "UNSEEN")
    total = len(dall[0].split())
    mails = []
    for i in reversed(ids[-6:]):
        _, r = m.fetch(i, "(BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE MESSAGE-ID)])")
        msg = email.message_from_bytes(r[0][1])
        name, addr = email.utils.parseaddr(dec(msg.get("From")))
        mid = (msg.get("Message-ID") or "").strip().strip("<>")
        ts = 0
        try:
            ts = email.utils.parsedate_to_datetime(msg.get("Date")).timestamp()
        except Exception:
            pass
        mails.append({"from": name or addr, "subject": dec(msg.get("Subject")) or "(без теми)", "ts": ts,
                      "link": "https://mail.google.com/mail/u/0/#search/rfc822msgid:" + urllib.parse.quote(mid) if mid
                              else "https://mail.google.com/mail/u/0/#inbox"})
    m.logout()
    return len(ids), mails, total


def events(tok):
    now = datetime.now(timezone.utc).astimezone()
    start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    t_min, t_max = start.isoformat(), (start + timedelta(days=35)).isoformat()   # місяць уперед — для крапок у календарі
    cals = api(tok, "https://www.googleapis.com/calendar/v3/users/me/calendarList?minAccessRole=reader").get("items", [])
    out = []
    for c in cals:
        if not c.get("selected", False) and not c.get("primary", False):
            continue
        q = urllib.parse.urlencode({"timeMin": t_min, "timeMax": t_max, "singleEvents": "true",
                                    "orderBy": "startTime", "maxResults": 100})
        try:
            items = api(tok, f"https://www.googleapis.com/calendar/v3/calendars/{urllib.parse.quote(c['id'])}/events?{q}").get("items", [])
        except Exception:
            continue
        for e in items:
            if e.get("status") == "cancelled":
                continue
            s, en = e.get("start", {}), e.get("end", {})
            all_day = "date" in s
            st = s.get("dateTime") or s.get("date")
            out.append({"title": e.get("summary") or "(без назви)", "start": st, "end": en.get("dateTime") or en.get("date"),
                        "allDay": all_day, "day": st[:10], "location": e.get("location", ""),
                        "cal": c.get("summaryOverride") or c.get("summary", ""), "color": c.get("backgroundColor", ""),
                        "link": e.get("htmlLink", ""), "id": e.get("id", "")})
    out.sort(key=lambda e: (e["start"] if not e["allDay"] else e["start"] + "T00:00:00"))
    return out


def tasks(tok):
    out = []
    for tl in api(tok, "https://tasks.googleapis.com/tasks/v1/users/@me/lists?maxResults=20").get("items", []):
        q = urllib.parse.urlencode({"showCompleted": "false", "maxResults": 50})
        for t in api(tok, f"https://tasks.googleapis.com/tasks/v1/lists/{tl['id']}/tasks?{q}").get("items", []):
            if not t.get("title"):
                continue
            out.append({"id": t["id"], "list": tl["id"], "listName": tl.get("title", ""), "title": t["title"],
                        "due": (t.get("due") or "")[:10]})
    out.sort(key=lambda t: (t["due"] or "9999", t["title"].lower()))
    return out


def refresh():
    # одночасно — лише одне оновлення (панель, календар і пошта можуть запитати разом); інші чекають і віддають свіжий кеш
    import fcntl
    lock = open(CACHE + ".lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            return json.load(open(CACHE))
        except Exception:
            pass
    path, user = goa_account()
    if not path:
        res = {"ok": False, "error": "Немає Google-акаунта в «Онлайн-акаунтах» GNOME"}
    else:
        res = {"ok": True, "account": user, "updated": int(time.time()), "errors": []}
        try:
            tok = token(path)
        except Exception as e:
            res = {"ok": False, "error": str(e)}
        else:
            for key, fn in (("mail", lambda: mail(tok, user)), ("events", lambda: events(tok)), ("tasks", lambda: tasks(tok))):
                try:
                    v = fn()
                    if key == "mail":
                        res["unread"], res["mails"], res["unreadAll"] = v
                    else:
                        res[key] = v
                except Exception as e:
                    res["errors"].append(f"{key}: {str(e)[:120]}")
    if not res.get("ok"):          # помилка — лишити старі дані, лише позначити
        try:
            old = json.load(open(CACHE)); old.update({"ok": False, "error": res["error"]}); res = old
        except Exception:
            pass
    tmp = f"{CACHE}.{os.getpid()}.tmp"
    json.dump(res, open(tmp, "w"), ensure_ascii=False)
    os.replace(tmp, CACHE)
    return res


def with_token():
    path, _ = goa_account()
    if not path:
        sys.exit("Немає Google-акаунта в GOA")
    return token(path)


def notify(title, body, icon="goa-account-google"):
    subprocess.Popen(["notify-send", "-a", "Google", "-i", icon, title, body],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        print(json.dumps(refresh(), ensure_ascii=False))
    elif a[0] == "complete" and len(a) == 3:
        api(with_token(), f"https://tasks.googleapis.com/tasks/v1/lists/{a[1]}/tasks/{a[2]}", "PATCH", {"status": "completed"})
        refresh()
    elif a[0] == "addtask" and len(a) > 1:
        t = " ".join(a[1:])
        api(with_token(), "https://tasks.googleapis.com/tasks/v1/lists/@default/tasks", "POST", {"title": t})
        notify("Завдання додано", t, "checkbox-checked-symbolic"); refresh()
    elif a[0] == "quickadd" and len(a) > 1:
        t = " ".join(a[1:])
        e = api(with_token(), "https://www.googleapis.com/calendar/v3/calendars/primary/events/quickAdd?"
                + urllib.parse.urlencode({"text": t}), "POST")
        s = e.get("start", {}); when = s.get("dateTime") or s.get("date") or ""
        try:
            when = datetime.fromisoformat(when).strftime("%d.%m %H:%M") if "T" in when else when
        except ValueError:
            pass
        notify("Подію додано", f"{e.get('summary', t)} · {when}", "x-office-calendar"); refresh()
    else:
        print(__doc__)
