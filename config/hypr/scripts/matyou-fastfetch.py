#!/usr/bin/env python3
"""fastfetch у палітрі Material You: config.template.jsonc + hypr/colors.json → config.jsonc"""
import json, os, re

CONF = os.path.expanduser("~/.config")
P = json.load(open(f"{CONF}/hypr/colors.json"))
rgb = lambda h: [int(h[i:i + 2], 16) for i in (0, 2, 4)]
# основні ролі теми на тьмяних шпалерах сірі, тому беремо кольорові term_* тієї ж палітри Material You
T = {k: v for k, v in P.items() if k.startswith("term_")}
P.update({
    "primary": T["term_bright_yellow"],              # глазур, заголовок, «Система»
    "tertiary": T["term_bright_cyan"],               # «Залізо»
    "dough": T["term_yellow"],                       # тісто
    "on_surface": "FFFFFF",                          # значення і біла посипка
    "on_primary_container": T["term_bright_green"],
    "primary_container": T["term_red"],
    "secondary": T["term_green"],
    "tertiary_container": T["term_blue"],
    "outline": T["term_bright_blue"],                # лінії
    "error": T["term_red"],
})

# трохи пастельніше: домішуємо білий до кольорів fastfetch
PASTEL = 0.3
for k in ("primary", "tertiary", "dough", "on_primary_container", "primary_container",
          "secondary", "tertiary_container", "outline", "error"):
    P[k] = "".join(f"{round(c + (255 - c) * PASTEL):02X}" for c in rgb(P[k]))

text = open(f"{CONF}/fastfetch/config.template.jsonc").read()
text = re.sub(r"\{\{(\w+)\}\}", lambda m: "38;2;%d;%d;%d" % tuple(rgb(P[m[1]])), text)
text = text.replace(text.split("\n", 1)[0], "// генерується matyou-fastfetch.py — не редагуй, редагуй config.template.jsonc", 1)
open(f"{CONF}/fastfetch/config.jsonc", "w").write(text)
