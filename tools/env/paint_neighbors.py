"""Paints models/env/neighbors_atlas.png (layout NEIGHBORS in layout.py).
Called from make_textures.py. Fixed colours: these props are not re-tinted."""
import math
import random

from layout import NEIGHBORS, NEIGHBORS_SIZE
from make_textures import Canvas, shade, mix, glyph_text, GLYPHS

GLYPHS.update({
    "B": ["110", "101", "110", "101", "110"], "R": ["110", "101", "110", "101", "101"],
})


def paint_neighbors():
    cv = Canvas(NEIGHBORS_SIZE)
    rnd = random.Random(1203)
    T = NEIGHBORS

    def tile(name):
        return T[name]

    def fill(name, base, amt=0.10):
        x0, y0, w, h = tile(name)
        cv.noise_rect(x0, y0, w, h, base, amt, rnd)
        return x0, y0, w, h

    def chips(name, col, n, size=2):
        x0, y0, w, h = tile(name)
        for _ in range(n):
            cx, cy = x0 + rnd.randrange(w), y0 + rnd.randrange(h)
            for _ in range(size * 2):
                cv.put(cx + rnd.randrange(size), cy + rnd.randrange(size), shade(col, 0.9 + rnd.random() * 0.2))

    # kiosk counter front: vertical planks, teal paint worn to grey wood
    x0, y0, w, h = fill("kiosk_front", (52, 110, 108), 0.08)
    for x in range(0, w, 8):
        cv.rect(x0 + x, y0, 1, h, (30, 64, 62))
    cv.rect(x0, y0, w, 2, (36, 76, 74)); cv.rect(x0, y0 + h - 3, w, 3, (40, 46, 44))
    chips("kiosk_front", (118, 106, 88), 26)
    for _ in range(6):                                          # scuffs from shoes at the foot
        cv.rect(x0 + rnd.randrange(w - 6), y0 + h - 8 + rnd.randrange(4), 5, 1, (70, 66, 60))

    # sign: white letters on a red board with a yellow rule
    x0, y0, w, h = fill("sign", (150, 34, 30), 0.06)
    cv.rect(x0, y0, w, 1, (60, 20, 18)); cv.rect(x0, y0 + h - 1, w, 1, (60, 20, 18))
    cv.rect(x0 + 2, y0 + 12, w - 4, 1, (206, 170, 60))
    glyph_text(cv, "BAR DA RITA", x0 + 5, y0 + 4, (236, 228, 210))

    # awning: red and cream stripes, scalloped bottom edge (alpha cut-out)
    x0, y0, w, h = tile("awning")
    for y in range(h):
        for x in range(w):
            c = (156, 40, 34) if (x // 8) % 2 == 0 else (214, 204, 180)
            f = 0.86 + 0.14 * (y / h) + (rnd.random() - 0.5) * 0.05
            a = 255
            if y >= h - 4:                                      # scallops
                dx = (x % 8) - 3.5
                if (y - (h - 4)) > 3.6 - abs(dx) * 0.9:
                    a = 0
            cv.put(x0 + x, y0 + y, shade(c, f), a)

    # roll-down shutter: horizontal corrugations, rust, a tag
    x0, y0, w, h = tile("shutter")
    for y in range(h):
        f = 0.80 + 0.25 * (0.5 + 0.5 * math.sin(y * math.pi / 2))
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((128, 130, 128), f + (rnd.random() - 0.5) * 0.06))
    chips("shutter", (120, 70, 40), 14, 3)
    for i in range(10):
        cv.put(x0 + 8 + i * 2, y0 + 14 + int(3 * math.sin(i)), (40, 40, 44))
        cv.put(x0 + 9 + i * 2, y0 + 15 + int(3 * math.sin(i)), (40, 40, 44))

    # shelves with bottles and tins
    x0, y0, w, h = fill("shelves", (70, 52, 36), 0.08)
    for sy in (9, 20, 31):
        cv.rect(x0, y0 + sy, w, 1, (110, 84, 56))
        x = x0 + 1
        while x < x0 + w - 2:
            kind = rnd.random()
            if kind < 0.6:                                      # bottle
                col = rnd.choice([(70, 96, 50), (90, 60, 30), (190, 190, 180), (110, 40, 30)])
                cv.rect(x, y0 + sy - 7, 2, 7, col); cv.put(x, y0 + sy - 8, shade(col, 0.7))
                cv.rect(x, y0 + sy - 4, 2, 2, (220, 210, 180))
                x += 3
            else:                                               # tin
                col = rnd.choice([(170, 40, 40), (200, 170, 50), (60, 90, 150)])
                cv.rect(x, y0 + sy - 4, 3, 4, col); x += 4

    # kiosk walls: painted sheet metal with seams
    x0, y0, w, h = fill("kiosk_wall", (54, 112, 110), 0.07)
    for x in range(0, w, 16):
        cv.rect(x0 + x, y0, 1, h, (34, 70, 68))
    chips("kiosk_wall", (120, 110, 96), 10)

    # zinc counter top
    fill("zinc", (150, 152, 150), 0.10)
    chips("zinc", (110, 112, 110), 12)

    # beer crate: yellow plastic with hand holes, brown bottle necks on top
    x0, y0, w, h = fill("crate", (196, 156, 40), 0.06)
    cv.rect(x0, y0, w, 3, (60, 40, 20))
    for x in range(1, w, 4):
        cv.rect(x0 + x, y0, 2, 3, (92, 58, 26))
    cv.rect(x0 + 10, y0 + 7, 12, 3, (120, 90, 20))
    cv.rect(x0, y0 + h - 1, w, 1, (130, 100, 26))

    # bench slats: green paint over grey wood, dark gaps
    x0, y0, w, h = fill("bench_wood", (58, 92, 58), 0.08)
    for y in (0, 5, 10, 15):
        cv.rect(x0, y0 + y, w, 1, (28, 36, 28))
    chips("bench_wood", (124, 116, 96), 14)

    # shopping trolley tartan
    x0, y0, w, h = tile("trolley")
    for y in range(h):
        for x in range(w):
            c = (120, 36, 40)
            if x % 8 in (0, 1):
                c = mix(c, (40, 70, 50), 0.6)
            if y % 8 in (0, 1):
                c = mix(c, (40, 70, 50), 0.5)
            if x % 8 == 4 or y % 8 == 4:
                c = mix(c, (200, 190, 150), 0.4)
            cv.put(x0 + x, y0 + y, shade(c, 0.95 + (rnd.random() - 0.5) * 0.08))

    fill("iron", (40, 62, 48), 0.10)
    fill("concrete", (138, 134, 126), 0.14)
    fill("bike", (28, 30, 32), 0.15); chips("bike", (90, 84, 76), 4, 1)
    x0, y0, w, h = fill("chrome", (168, 172, 172), 0.12)
    cv.rect(x0, y0 + 5, w, 2, (220, 224, 224))
    x0, y0, w, h = fill("rubber", (30, 30, 30), 0.10)
    for x in range(0, w, 3):
        cv.rect(x0 + x, y0 + 6, 1, 4, (46, 46, 44))
    fill("plastic_red", (176, 40, 36), 0.05)
    fill("plastic_wht", (210, 206, 196), 0.05)
    x0, y0, w, h = fill("thermos", (164, 34, 32), 0.06)
    cv.rect(x0, y0 + 2, w, 2, (200, 196, 186)); cv.rect(x0, y0 + 12, w, 1, (90, 20, 20))
    cv.rect(x0 + 4, y0, 2, h, (198, 70, 60))
    x0, y0, w, h = fill("rod", (46, 56, 40), 0.08)
    for y in (3, 10):
        cv.rect(x0, y0 + y, w, 2, (150, 30, 30))
    fill("cork", (172, 130, 84), 0.25)
    x0, y0, w, h = fill("bucket", (50, 98, 160), 0.06)
    cv.rect(x0, y0, w, 2, (70, 120, 180))
    x0, y0, w, h = fill("canvas", (66, 88, 58), 0.10)
    for x in range(0, w, 2):
        cv.rect(x0 + x, y0, 1, h, shade((66, 88, 58), 0.9))
    x0, y0, w, h = fill("cane", (60, 38, 22), 0.12)
    for x in range(0, w, 5):
        cv.rect(x0 + x, y0, 1, h, (46, 28, 16))
    x0, y0, w, h = fill("bottle", (86, 50, 22), 0.08)
    cv.rect(x0, y0 + 6, w, 6, (214, 200, 150)); cv.rect(x0 + 3, y0 + 8, w - 6, 2, (150, 34, 30))
    cv.rect(x0, y0 + 1, w, 1, (140, 100, 60))
    x0, y0, w, h = tile("fish")
    for y in range(h):
        for x in range(w):
            c = mix((70, 80, 84), (190, 194, 190), y / h)
            cv.put(x0 + x, y0 + y, shade(c, 0.95 + (rnd.random() - 0.5) * 0.1))
    x0, y0, w, h = fill("bollard", (34, 36, 36), 0.12)
    cv.rect(x0, y0 + 2, w, 3, (168, 140, 40))
    fill("rust", (110, 62, 36), 0.25)
    x0, y0, w, h = fill("crate_or", (200, 100, 30), 0.06)
    for x in range(1, w, 4):
        cv.rect(x0 + x, y0 + 3, 2, h - 6, (120, 60, 20))
    x0, y0, w, h = fill("cooler", (214, 214, 206), 0.05)
    cv.rect(x0, y0, w, 2, (60, 90, 150))
    fill("saddle", (82, 52, 30), 0.12)
    x0, y0, w, h = fill("table_top", (180, 42, 38), 0.04)
    cv.rect(x0, y0, w, 1, (130, 30, 28)); cv.rect(x0, y0 + h - 1, w, 1, (130, 30, 28))
    x0, y0, w, h = fill("floor", (96, 80, 60), 0.10)
    for y in range(0, h, 4):
        cv.rect(x0, y0 + y, w, 1, (60, 48, 36))
    return cv
