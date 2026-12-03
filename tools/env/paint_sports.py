"""Paints the sports convertible's atlas (layout SPORTS in layout.py).

    python3 tools/env/paint_sports.py <repo_root>

Writes models/env/sports_atlas.png. Alpha 0 = body paint (recoloured per car
in game), alpha 255 = fixed colour (chrome, glass, leather, canvas).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from layout import SPORTS, SPORTS_SIZE  # noqa: E402
from make_textures import Canvas, shade, mix, PAINT, PAINT_HI, PAINT_LO  # noqa: E402

CHROME = (178, 180, 184)
CHROME_LO = (92, 94, 98)
LEATHER = (112, 40, 34)       # ox-blood
LEATHER_LO = (64, 22, 20)
WALNUT = (96, 58, 30)
CANVAS = (34, 32, 32)


def paint_sports():
    cv = Canvas(SPORTS_SIZE)
    rnd = random.Random(11)
    T = SPORTS

    # side: 128 px = 4.3 m (front at x=0), 32 px = 0.2 .. 1.0 m high (top row = 1.0 m)
    x0, y0, w, h = T["side"]
    zpx = lambda z: int(round((1.0 - z) / 0.8 * h))   # noqa: E731
    for y in range(h):
        for x in range(w):
            c = PAINT
            if y < zpx(0.80):
                c = PAINT_HI                     # catch-light along the shoulder
            elif y > zpx(0.36):
                c = shade(PAINT, 0.78)           # lower flank in shadow
            cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.05), 0)
    # chrome spear along the flank, kicking up over the rear wheel
    for x in range(6, w - 6):
        yy = zpx(0.58) - (1 if x > 92 else 0)
        cv.put(x0 + x, y0 + yy, CHROME)
        cv.put(x0 + x, y0 + yy + 1, CHROME_LO)
    # door shut lines (door from y -0.6 to 0.6 -> px 50..86) and a chrome pull
    for sx in (50, 86):
        for y in range(zpx(0.84), zpx(0.29)):
            cv.put(x0 + sx, y0 + y, PAINT_LO, 0)
    cv.rect(x0 + 80, y0 + zpx(0.76), 4, 1, CHROME)
    # bonnet louvres just ahead of the door (three dark slots)
    for i in range(3):
        for y in range(zpx(0.74), zpx(0.66)):
            cv.put(x0 + 38 + i * 3, y0 + y, PAINT_LO, 0)
    # wheel arches (axles 0.84 m from each end -> px 25 / 103)
    for ax in (25, 103):
        for y in range(h):
            for x in range(w):
                d = math.hypot((x - ax) / 12.5, (y - zpx(0.32)) / 15)
                if d < 1:
                    cv.put(x0 + x, y0 + y, (14, 14, 16))
                elif d < 1.1:
                    cv.put(x0 + x, y0 + y, PAINT_LO, 0)
    cv.rect(x0 + 2, y0 + zpx(0.5), 3, 2, (214, 150, 58))   # front marker
    cv.rect(x0 + w - 5, y0 + zpx(0.52), 3, 2, (150, 30, 26))

    # windscreen: chrome frame round greenish glass with a reflection streak
    x0, y0, w, h = T["glass_f"]
    for y in range(h):
        for x in range(w):
            c = mix((96, 112, 116), (40, 48, 54), y / h)
            if (x - y * 1.6) % 29 < 3:
                c = mix(c, (160, 170, 174), 0.5)
            if x < 2 or x >= w - 2 or y < 1 or y >= h - 2:
                c = CHROME if (y > 0 and x > 0) else CHROME_LO
            cv.put(x0 + x, y0 + y, c)

    # folded canvas top: black, creased in rolls
    x0, y0, w, h = T["hood"]
    for y in range(h):
        for x in range(w):
            c = shade(CANVAS, 1.0 + (rnd.random() - 0.5) * 0.15)
            if y % 5 == 0:
                c = shade(CANVAS, 0.6)
            elif y % 5 == 1:
                c = shade(CANVAS, 1.35)
            cv.put(x0 + x, y0 + y, c)

    # leather roll / rim, and body-colour deck
    x0, y0, w, h = T["rim"]
    for y in range(h):
        for x in range(w):
            c = shade(LEATHER, 0.8 + 0.3 * math.sin(y / h * math.pi) + (rnd.random() - 0.5) * 0.05)
            if x % 8 == 0:
                c = LEATHER_LO                # stitching
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["deck"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(PAINT, 1.02 + (rnd.random() - 0.5) * 0.04), 0)

    # front: 64 x 24 = 1.8 m x 0.62 m: oval grille mouth, round lamps
    x0, y0, w, h = T["front"]
    cv.rect(x0, y0, w, h, shade(PAINT, 0.9), 0)
    for y in range(h):
        for x in range(w):
            d = math.hypot((x - 31.5) / 13, (y - 13) / 6)
            if d < 1:
                c = (20, 20, 22) if (x % 3) else (110, 112, 116)   # vertical grille bars
                if d > 0.86:
                    c = CHROME
                cv.put(x0 + x, y0 + y, c)
    for hx in (8.5, 54.5):                       # round headlamps in chrome rings
        for y in range(h):
            for x in range(w):
                d = math.hypot(x - hx, y - 7.5)
                if d < 5.2:
                    c = (230, 226, 200) if d < 3 else ((200, 200, 186) if d < 4.2 else CHROME)
                    cv.put(x0 + x, y0 + y, c)
    for hx in (5, 56):
        cv.rect(x0 + hx, y0 + 15, 4, 2, (214, 150, 58))   # indicators
    cv.rect(x0, y0 + 20, w, 3, CHROME)                    # blade bumper
    cv.rect(x0, y0 + 23, w, 1, CHROME_LO)

    x0, y0, w, h = T["rear"]
    cv.rect(x0, y0, w, h, shade(PAINT, 0.88), 0)
    for hx in (8.5, 55.5):                       # twin round tail lamps each side
        for dx in (-4, 4):
            for y in range(h):
                for x in range(w):
                    d = math.hypot(x - hx - dx * (1 if hx < 32 else -1), y - 9)
                    if d < 3.6:
                        c = (200, 50, 40) if d < 2.4 else CHROME
                        if dx * (1 if hx < 32 else -1) > 0 and d < 2.4:
                            c = (210, 150, 60)    # amber inner lamp
                        cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 24, y0 + 11, 16, 6, (210, 206, 190))   # plate
    for i in range(5):
        cv.put(x0 + 26 + i * 3, y0 + 14, (40, 40, 44))
    cv.rect(x0, y0 + 20, w, 3, CHROME)
    cv.rect(x0, y0 + 23, w, 1, CHROME_LO)
    cv.rect(x0 + 6, y0 + 22, 3, 2, (30, 30, 30))        # twin exhausts
    cv.rect(x0 + 11, y0 + 22, 3, 2, (30, 30, 30))

    x0, y0, w, h = T["paint"]
    for y in range(h):
        for x in range(w):
            c = shade(PAINT, 1.0 + 0.08 * (1 - y / h) + (rnd.random() - 0.5) * 0.04)
            cv.put(x0 + x, y0 + y, c, 0)

    # wire wheel: chrome rim, laced spokes, hub; black tyre round it
    x0, y0, w, h = T["tyre"]
    for y in range(h):
        for x in range(w):
            dx, dy = x - 15.5, y - 15.5
            d = math.hypot(dx, dy) / 16
            a = math.atan2(dy, dx)
            if d > 1:
                c = (20, 20, 20)
            elif d > 0.70:
                c = (32, 32, 34) if (d * 40) % 4 > 1 else (22, 22, 24)
            elif d > 0.62:
                c = CHROME                                  # rim
            elif d < 0.16:
                c = mix(CHROME, CHROME_LO, (x + y) / 32)    # hub
            else:
                sp = (a * 24 / (2 * math.pi) + d * 6) % 1.0  # crossed spokes
                sp2 = (a * 24 / (2 * math.pi) - d * 6) % 1.0
                c = (176, 178, 182) if sp < 0.28 or sp2 < 0.28 else (36, 36, 40)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["tread"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (36, 36, 38) if (y + (x // 4) * 2) % 4 < 2 else (20, 20, 22))
    cv.noise_rect(*T["under"], (22, 22, 24), 0.3, rnd)
    cv.noise_rect(*T["chrome"], CHROME, 0.1, rnd)
    x0, y0, w, h = T["bumper"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, mix((214, 216, 220), (70, 70, 74), y / h))

    # --- cockpit
    cv.noise_rect(*T["carpet"], (40, 30, 26), 0.25, rnd)
    x0, y0, w, h = T["cabin"]
    for y in range(h):
        for x in range(w):
            c = shade(LEATHER, 0.85 + (rnd.random() - 0.5) * 0.06)
            if y % 8 == 0:
                c = LEATHER_LO
            cv.put(x0 + x, y0 + y, c)
    # bucket seat: fluted centre panel between bolsters
    x0, y0, w, h = T["seat"]
    for y in range(h):
        for x in range(w):
            c = shade(LEATHER, 0.92 + (rnd.random() - 0.5) * 0.05)
            if 6 <= x < w - 6:
                c = shade(LEATHER, 1.08 if (x - 6) % 4 else 0.72)   # flutes
            elif x in (5, w - 6):
                c = LEATHER_LO
            if y < 1 or y >= h - 1:
                c = LEATHER_LO
            cv.put(x0 + x, y0 + y, c)
    # walnut dash with a row of chrome-ringed dials
    x0, y0, w, h = T["dash"]
    for y in range(h):
        for x in range(w):
            g = math.sin(x * 0.7 + math.sin(y * 0.5) * 2.0)
            cv.put(x0 + x, y0 + y, shade(WALNUT, 1.0 + g * 0.12))
    cv.rect(x0, y0, w, 3, LEATHER_LO)                     # leather top roll edge
    for dx, r in ((3, 4), (12, 4), (21, 3), (27, 3)):
        for y in range(10):
            for x in range(10):
                d = math.hypot(x - 4.5, y - 4.5)
                if d < r + 0.6:
                    cv.put(x0 + dx + x - (4 - r), y0 + 6 + y - (4 - r), CHROME if d > r - 0.6 else (16, 18, 18))
        cv.put(x0 + dx + r, y0 + 7 + r, (230, 230, 220))
    cv.rect(x0 + 4, y0 + 18, w - 8, 1, CHROME_LO)          # switch rail
    for i in range(5):
        cv.put(x0 + 6 + i * 5, y0 + 20, CHROME)
    # door card: body-colour top rail, leather panel, map pocket, chrome pull
    x0, y0, w, h = T["door_in"]
    for y in range(h):
        for x in range(w):
            if y < 3:
                cv.put(x0 + x, y0 + y, shade(PAINT, 0.8), 0)
            else:
                c = shade(LEATHER, 0.95 + (rnd.random() - 0.5) * 0.06)
                if y in (3, h - 1):
                    c = LEATHER_LO
                cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 8, y0 + 14, 30, 7, LEATHER_LO)            # map pocket
    cv.rect(x0 + 8, y0 + 14, 30, 1, shade(LEATHER, 1.2))
    cv.rect(x0 + 4, y0 + 7, 5, 2, CHROME)                  # door pull
    # steering wheel: wood rim, three chrome spokes, horn push
    x0, y0, w, h = T["steering"]
    for y in range(h):
        for x in range(w):
            dx, dy = x - 7.5, y - 7.5
            d = math.hypot(dx, dy) / 8
            if d > 0.72:
                c = shade(WALNUT, 1.0 + 0.15 * math.sin(x + y))
            else:
                c = (30, 30, 32)
                a = math.degrees(math.atan2(dy, dx)) % 360
                if any(abs((a - s + 180) % 360 - 180) < 14 for s in (0, 180, 90)):
                    c = CHROME
            if d < 0.22:
                c = (20, 20, 22)
            cv.put(x0 + x, y0 + y, c)
    return cv


if __name__ == "__main__":
    root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
    out = os.path.join(root, "models", "env", "sports_atlas.png")
    paint_sports().img.save(out)
    print("wrote", out)
