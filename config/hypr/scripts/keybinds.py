#!/usr/bin/env python3
"""Шпаргалка клавіш: збирається наживо з `hyprctl binds -j` (описи — у conf/binds-desc.lua)."""
import json, subprocess

ORDER = ["Програми", "Вікна", "Робочі столи", "Знімки і запис", "Мультимедіа", "Монітори", "Дошка", "Вигляд і система"]
ICON = {"Програми": "󰀻", "Вікна": "󰖯", "Робочі столи": "󰕰", "Знімки і запис": "󰄀",
        "Мультимедіа": "󰝚", "Монітори": "󰍹", "Дошка": "󰃥", "Вигляд і система": "󰒓"}
MODS = [(64, "Win"), (4, "Ctrl"), (8, "Alt"), (1, "Shift")]
KEYS = {"Return": "Enter", "space": "Пробіл", "escape": "Esc", "Escape": "Esc", "grave": "`",
        "minus": "-", "slash": "/", "bracketleft": "[", "bracketright": "]", "Print": "PrtSc",
        "left": "←", "right": "→", "up": "↑", "down": "↓", "mouse:272": "ЛКМ", "mouse:273": "ПКМ"}

def key_name(k):
    if k.startswith("code:"):
        n = int(k[5:]) - 9
        return str(n % 10) if 1 <= n <= 10 else k
    return KEYS.get(k, k.upper() if len(k) == 1 else k)

def lines():
    binds = json.loads(subprocess.run(["hyprctl", "binds", "-j"], capture_output=True, text=True).stdout)
    rows = {}
    for b in binds:
        d = b.get("description") or ""
        if not d or b.get("submap"):
            continue
        parts = d.split("|")
        cat, text = parts[0], (parts[1] if len(parts) > 1 else "")
        combo = parts[2] if len(parts) > 2 else " + ".join(
            [n for bit, n in MODS if b["modmask"] & bit] + [key_name(b["key"])])
        rows.setdefault(cat, {})[combo] = text
    out = []
    for cat in ORDER + [c for c in rows if c not in ORDER]:
        if cat not in rows:
            continue
        if out:
            out.append(" ")
        out.append(f"{ICON.get(cat, '•')}  {cat.upper()}")
        for combo, text in sorted(rows[cat].items(), key=lambda x: x[1]):
            out.append(f"    {combo:<30} {text}")
    return out

if __name__ == "__main__":
    import sys
    if "--print" in sys.argv:
        print("\n".join(lines()))
    else:
        if subprocess.run(["pkill", "-x", "fuzzel"]).returncode == 0:
            sys.exit(0)
        subprocess.run(["fuzzel", "--dmenu", "--prompt", "󰌌  ", "--placeholder", "Пошук клавіші або дії…",
                        "--font", "JetBrainsMono Nerd Font:size=8.5", "--width", "84", "--lines", "26", "--line-height", "19",
                        "--no-icons"], input="\n".join(lines()), text=True, stdout=subprocess.DEVNULL)
