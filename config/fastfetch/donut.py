#!/usr/bin/env python3
"""Генерує donut.txt — 3D-пончик для fastfetch ($1 тісто, $2 глазур, $3-$6 посипка)."""
import math, random
from pathlib import Path

W, H = 36, 18
R, r = 2.0, 1.0                       # радіус кільця і «труби»
TILT = math.radians(-38)              # нахил уперед
SHADES = ".,-~:;=!*#$@"
ct, st = math.cos(TILT), math.sin(TILT)
lx, ly, lz = -0.45, 0.6, 0.66         # світло зверху зліва
random.seed(7)

zbuf = [[-1e9] * W for _ in range(H)]
pix = [[None] * W for _ in range(H)]
for i in range(900):
    u = 2 * math.pi * i / 900         # навколо дірки
    for j in range(400):
        v = 2 * math.pi * j / 400     # навколо труби
        cu, su, cv, sv = math.cos(u), math.sin(u), math.cos(v), math.sin(v)
        # тор лежить у площині XY, вісь Z дивиться на глядача
        x, y, z = (R + r * cv) * cu, (R + r * cv) * su, r * sv
        nx, ny, nz = cv * cu, cv * su, sv
        y, z = y * ct - z * st, y * st + z * ct
        ny, nz = ny * ct - nz * st, ny * st + nz * ct
        col = int(W / 2 + x * W / 6.3)
        row = int(H / 2 - y * W / 12.6)
        if 0 <= col < W and 0 <= row < H and z > zbuf[row][col]:
            zbuf[row][col] = z
            light = max(0.0, nx * lx + ny * ly + nz * lz)
            glaze = sv > 0.05 + 0.22 * math.sin(7 * u)   # хвилястий край глазурі
            pix[row][col] = (SHADES[min(11, int(light * 12))], 2 if glaze else 1)

glazed = [(a, b) for a in range(H) for b in range(W) if pix[a][b] and pix[a][b][1] == 2]
for n, (a, b) in enumerate(random.sample(glazed, len(glazed) // 9)):
    pix[a][b] = ("'=\"~"[n % 4], 3 + n % 4)

lines = []
for row in pix:
    out, cur = "", None
    for p in row:
        if p is None:
            out += " "
            continue
        if p[1] != cur:
            cur = p[1]
            out += f"${cur}"
        out += p[0].replace("$", "$$")
    lines.append(out.rstrip())
while lines and not lines[0]: lines.pop(0)
while lines and not lines[-1]: lines.pop()
Path(__file__).with_name("donut.txt").write_text("\n".join(lines) + "\n")
