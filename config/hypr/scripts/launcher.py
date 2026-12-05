#!/usr/bin/env python3
"""Лаунчер на fuzzel: програми + калькулятор + вебпошук.

  назва програми      → запуск (часто вживані — вгорі)
  =2+2*3  або  2+2    → калькулятор (результат копіюється в буфер)
  ?запит              → пошук Google
  ?yt / ?w / ?gh / ?tr / ?m / ?ddg запит → YouTube / Вікіпедія / GitHub / Перекладач / Карти / DuckDuckGo
  будь-який інший текст, що не збігся з програмою → пошук в інтернеті
"""
import ast, configparser, json, math, operator, os, re, shlex, subprocess, sys, urllib.parse

HOME = os.path.expanduser("~")
CACHE = os.path.join(HOME, ".cache", "hypr-launcher.json")
LANGS = ("uk_UA", "uk")

ENGINES = {
    "":    ("Google",      "https://www.google.com/search?q={}"),
    "g":   ("Google",      "https://www.google.com/search?q={}"),
    "ddg": ("DuckDuckGo",  "https://duckduckgo.com/?q={}"),
    "yt":  ("YouTube",     "https://www.youtube.com/results?search_query={}"),
    "w":   ("Вікіпедія",   "https://uk.wikipedia.org/w/index.php?search={}"),
    "gh":  ("GitHub",      "https://github.com/search?q={}"),
    "tr":  ("Перекладач",  "https://translate.google.com/?sl=auto&tl=uk&text={}"),
    "m":   ("Карти",       "https://www.google.com/maps/search/{}"),
}

# ---------------- програми ----------------
def app_dirs():
    dirs = [os.environ.get("XDG_DATA_HOME", os.path.join(HOME, ".local/share")),
            os.path.join(HOME, ".local/share/flatpak/exports/share"), "/var/lib/flatpak/exports/share"]
    dirs += os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    seen, out = set(), []
    for d in dirs:
        p = os.path.join(d, "applications")
        if p not in seen and os.path.isdir(p):
            seen.add(p); out.append(p)
    return out

def localized(sec, key):
    for l in LANGS:
        if f"{key}[{l}]" in sec: return sec[f"{key}[{l}]"]
    val = sec.get(key, "")
    dom = sec.get("X-Ubuntu-Gettext-Domain") or sec.get("X-GNOME-Gettext-Domain")
    if val and dom:                                   # переклади Ubuntu лежать у gettext
        import gettext
        try: val = gettext.translation(dom, languages=["uk"]).gettext(val)
        except Exception: pass
    return val

def load_apps():
    desktops = set(os.environ.get("XDG_CURRENT_DESKTOP", "Hyprland").split(":"))
    apps, seen = [], set()
    for d in app_dirs():
        for root, _, files in os.walk(d):
            for f in files:
                if not f.endswith(".desktop"): continue
                did = os.path.relpath(os.path.join(root, f), d).replace("/", "-")
                if did in seen: continue
                seen.add(did)
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                cp.optionxform = str
                try: cp.read(os.path.join(root, f), encoding="utf-8")
                except Exception: continue
                if "Desktop Entry" not in cp: continue
                s = cp["Desktop Entry"]
                if s.get("Type") != "Application" or s.get("NoDisplay") == "true" or s.get("Hidden") == "true":
                    continue
                only = set(filter(None, s.get("OnlyShowIn", "").split(";")))
                notin = set(filter(None, s.get("NotShowIn", "").split(";")))
                if (only and not only & desktops) or notin & desktops: continue
                name = localized(s, "Name")
                if not name or not s.get("Exec"): continue
                apps.append({"id": did, "path": os.path.join(root, f), "name": name,
                             "icon": s.get("Icon", "application-x-executable"),
                             "generic": localized(s, "GenericName"),
                             "terminal": s.get("Terminal") == "true", "exec": s.get("Exec")})
    return apps

def launch(app):
    q = dict(stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    if app["terminal"]:
        cmd = re.sub(r"%[a-zA-Z]", "", app["exec"]).strip()
        subprocess.Popen(["foot", "-e", "sh", "-c", cmd], **q)
    else:
        subprocess.Popen(["gio", "launch", app["path"]], **q)

# ---------------- калькулятор ----------------
OPS = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv,
       ast.FloorDiv: operator.floordiv, ast.Mod: operator.mod, ast.Pow: operator.pow,
       ast.USub: operator.neg, ast.UAdd: operator.pos}
FUNCS = {k: getattr(math, k) for k in ("sqrt", "sin", "cos", "tan", "asin", "acos", "atan", "log", "log10",
                                       "log2", "exp", "floor", "ceil", "factorial", "radians", "degrees")}
FUNCS.update(abs=abs, round=round, ln=math.log, корінь=math.sqrt)
CONSTS = {"pi": math.pi, "e": math.e, "tau": math.tau, "пі": math.pi}

def _ev(n):
    if isinstance(n, ast.Expression): return _ev(n.body)
    if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)): return n.value
    if isinstance(n, ast.BinOp) and type(n.op) in OPS:
        l, r = _ev(n.left), _ev(n.right)
        if isinstance(n.op, ast.Pow) and abs(r) > 1000: raise ValueError("завеликий степінь")
        return OPS[type(n.op)](l, r)
    if isinstance(n, ast.UnaryOp) and type(n.op) in OPS: return OPS[type(n.op)](_ev(n.operand))
    if isinstance(n, ast.Name) and n.id in CONSTS: return CONSTS[n.id]
    if isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id in FUNCS and not n.keywords:
        return FUNCS[n.func.id](*[_ev(a) for a in n.args])
    raise ValueError("непідтримуваний вираз")

def calc(expr):
    e = expr.strip().lstrip("=").strip()
    e = e.replace("×", "*").replace("÷", "/").replace("^", "**").replace(",", ".")
    e = re.sub(r"√\s*(\d+(?:\.\d+)?)", r"sqrt(\1)", e).replace("√", "sqrt")
    e = re.sub(r"(\d+(?:\.\d+)?)\s*%", r"(\1/100)", e)          # 15% → 0.15
    v = _ev(ast.parse(e, mode="eval"))
    if isinstance(v, float):
        if v.is_integer() and abs(v) < 1e15: v = int(v)
        else: v = float(f"{v:.12g}")
    return str(v)

def looks_like_math(t):
    t = t.strip()
    if t.startswith("="): return True
    return bool(re.fullmatch(r"[\d\s.,+\-*/^%()×÷√]+", t)) and bool(re.search(r"\d\s*[-+*/^%×÷]\s*[\d(√]|√", t))

# ---------------- допоміжне ----------------
def fuzzel(lines, *args):
    p = subprocess.run(["fuzzel", "--dmenu", *args], input="\n".join(lines), capture_output=True, text=True)
    return p.stdout.rstrip("\n") if p.returncode == 0 else None

def notify(title, body="", icon="dialog-information"):
    subprocess.run(["notify-send", "-a", "Лаунчер", "-i", icon, title, body])

def load_counts():
    try: return json.load(open(CACHE))
    except Exception: return {}

def bump(did):
    c = load_counts(); c[did] = c.get(did, 0) + 1
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    json.dump(c, open(CACHE, "w"))

def web_search(text):
    m = re.match(r"^\?(\w+)?\s+(.*)$", text) if text.startswith("?") else None
    key, query = (m.group(1) or "", m.group(2)) if m else ("", text.lstrip("?").strip())
    if key not in ENGINES: key, query = "", text.lstrip("?").strip()
    if not query: return
    name, url = ENGINES[key]
    subprocess.Popen(["xdg-open", url.format(urllib.parse.quote_plus(query))], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def show_calc(expr):
    try:
        res = calc(expr)
    except Exception as ex:
        fuzzel([f"Помилка: {ex}\0icon\x1fdialog-error"], "--prompt", "󰃬  ", "--search", "")
        return
    pick = fuzzel([f"= {res}\0icon\x1faccessories-calculator", f"Копіювати: {res}\0icon\x1fedit-copy"],
                  "--prompt", f"󰃬  {expr.lstrip('=').strip()}  ", "--lines", "2")
    if pick is None: return
    if pick.startswith("= ") or pick.startswith("Копіювати"):
        subprocess.run(["wl-copy", res]); notify("Скопійовано", res, "accessories-calculator")
    elif pick.strip():                                    # ввели новий вираз прямо у вікні результату
        (show_calc if looks_like_math(pick) else web_search)(pick)

# ---------------- головне ----------------
def main():
    # у режимі Quickshell — його лаунчер (menu/Launcher.qml); цей скрипт лишається для waybar і --calc
    try:
        if open(os.path.join(HOME, ".config/hypr/shell.conf")).read().strip() == "quickshell" and subprocess.run(
                ["timeout", "1", os.path.join(HOME, ".local/bin/qs"), "ipc", "call", "launcher", "toggle"],
                capture_output=True).returncode == 0:
            return
    except OSError:
        pass
    if subprocess.run(["pkill", "-x", "fuzzel"]).returncode == 0: return   # повторне натискання = закрити
    apps = load_apps(); counts = load_counts()
    apps.sort(key=lambda a: (-counts.get(a["id"], 0), a["name"].lower()))
    by_line = {}
    lines = []
    for a in apps:
        label = a["name"] + (f"  —  {a['generic']}" if a["generic"] and a["generic"] != a["name"] else "")
        line = f"{a['id']}\t{label}\0icon\x1f{a['icon']}"
        lines.append(line); by_line[f"{a['id']}\t{label}"] = a
    pick = fuzzel(lines, "--with-nth=2", "--prompt", "  ",
                  "--placeholder", "Програма, =2+2 або ?пошук…", "--lines=9")
    if not pick: return
    if pick in by_line:
        a = by_line[pick]; bump(a["id"]); launch(a); return
    text = pick.strip()
    if looks_like_math(text): show_calc(text)
    else: web_search(text)

if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--calc":
        print(calc(" ".join(sys.argv[2:])))
    else:
        main()
