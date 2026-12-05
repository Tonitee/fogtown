"""Paints models/env/clothes_atlas.png (layout CLOTHES in layout.py).
Called from make_textures.py. A small old-fashioned outfitter on the ground
floor of a tenement: oak floor, bottle-green panelling under warm plaster,
walnut counter with a brass register, shelves of folded stock, a tall mirror
and a velvet fitting-room curtain. Fixed colours (no paint mask).
The garments on display are not painted here: they use the hero atlas of the
piece they show (scripts/world/clothes_store.gd), so they match what you wear."""
import math
import random

from layout import CLOTHES, CLOTHES_SIZE
from make_textures import Canvas, shade, mix

# 3x5 capitals for the shop sign (only the letters it needs)
SIGN_GLYPHS = {
    "C": ["011", "100", "100", "100", "011"],
    "L": ["100", "100", "100", "100", "111"],
    "O": ["010", "101", "101", "101", "010"],
    "T": ["111", "010", "010", "010", "010"],
    "H": ["101", "101", "111", "101", "101"],
    "I": ["111", "010", "010", "010", "111"],
    "N": ["101", "111", "111", "111", "101"],
    "G": ["011", "100", "101", "101", "011"],
}

GREEN = (40, 70, 56)
GREEN_LO = (26, 46, 38)
WALNUT = (84, 54, 34)
CREAM = (222, 208, 170)
BRASS = (176, 140, 70)


def paint_clothes():
    cv = Canvas(CLOTHES_SIZE)
    rnd = random.Random(1952)
    T = CLOTHES

    # oak boards: long planks running across the tile, staggered joints
    x0, y0, w, h = T["floor"]
    for y in range(h):
        plank = y // 6
        for x in range(w):
            f = 0.92 + 0.12 * math.sin((x + plank * 11) * 0.35 + plank) ** 2 + (rnd.random() - 0.5) * 0.05
            c = shade((132, 96, 62), f)
            if y % 6 == 5 or (x + plank * 13) % 32 == 0:
                c = (70, 48, 30)                            # gaps between boards
            cv.put(x0 + x, y0 + y, c)
    cv.noise_rect(*T["wall"], (176, 168, 152), 0.07, rnd)
    # painted panelling: raised panels with a light bevel top-left, shadow bottom-right
    x0, y0, w, h = T["wainscot"]
    for y in range(h):
        for x in range(w):
            px, py = x % 16, y
            c = GREEN
            if px in (0, 15) or py in (0, 15):
                c = GREEN_LO
            elif px in (2, 3) and 2 <= py <= 13 or py in (2, 3) and 2 <= px <= 13:
                c = shade(GREEN, 1.25)
            elif px in (12, 13) and 2 <= py <= 13 or py in (12, 13) and 2 <= px <= 13:
                c = shade(GREEN, 0.75)
            cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.05))
    x0, y0, w, h = T["trim"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(WALNUT, 1.25 - 0.5 * y / h))
    x0, y0, w, h = T["ceiling"]
    for y in range(h):
        for x in range(w):
            c = (196, 192, 182)
            if y % 16 in (0, 1):
                c = (168, 164, 154)
            cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.04))

    # walnut counter front: two raised panels and a kick plate
    x0, y0, w, h = T["counter"]
    for y in range(h):
        for x in range(w):
            c = shade(WALNUT, 0.9 + 0.2 * math.sin(x * 0.6 + y * 0.08) ** 2)
            px = x % 32
            if y < 2 or y > h - 5:
                c = shade(WALNUT, 0.6)
            elif px in (0, 31):
                c = shade(WALNUT, 0.7)
            elif px in (3, 4) and 5 <= y <= h - 8 or y in (5, 6) and 3 <= px <= 28:
                c = shade(WALNUT, 1.3)
            elif px in (27, 28) and 5 <= y <= h - 8 or y in (h - 9, h - 8) and 3 <= px <= 28:
                c = shade(WALNUT, 0.7)
            cv.put(x0 + x, y0 + y, c)
    # glass counter top: dark glass with ties and gloves laid out under it
    x0, y0, w, h = T["counter_top"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, mix((64, 70, 72), (44, 48, 50), y / h))
    for i, col in enumerate([(120, 30, 34), (40, 52, 90), (130, 110, 60), (60, 40, 30), (90, 30, 50)]):
        tx = x0 + 3 + i * 6
        cv.rect(tx, y0 + 3, 3, 9, col)                          # folded ties
        cv.rect(tx + 1, y0 + 12, 1, 2, col)
    cv.rect(x0, y0, w, 1, (190, 194, 196))
    # brass cash register
    x0, y0, w, h = T["register"]
    cv.rect(x0, y0, w, h, shade(BRASS, 0.8))
    for y in range(h):
        for x in range(w):
            if (x + y) % 5 == 0:
                cv.put(x0 + x, y0 + y, shade(BRASS, 1.1))   # engraved scrolls
    cv.rect(x0 + 6, y0 + 2, 20, 4, (30, 30, 28))           # price window
    cv.rect(x0 + 8, y0 + 3, 2, 2, CREAM)
    cv.rect(x0 + 12, y0 + 3, 2, 2, CREAM)
    for r in range(2):
        for k in range(6):
            cv.rect(x0 + 4 + k * 4, y0 + 8 + r * 3, 2, 2, (220, 214, 196))   # keys
    x0, y0, w, h = T["wood"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(WALNUT, 0.85 + 0.3 * math.sin(x * 0.7 + y * 0.12) ** 2))

    # shelves of folded stock: shirts and knits in muted colours
    x0, y0, w, h = T["stock"]
    cv.rect(x0, y0, w, h, (46, 32, 22))
    cols = [(196, 192, 180), (120, 130, 150), (150, 60, 52), (88, 96, 74), (60, 70, 96),
            (176, 150, 110), (110, 108, 104), (200, 196, 184), (70, 48, 40)]
    for row in range(3):
        sy = y0 + 1 + row * 10
        cv.rect(x0, sy + 8, w, 2, shade(WALNUT, 1.2))
        x = 1
        while x < w - 6:
            col = cols[rnd.randrange(len(cols))]
            stack = rnd.randrange(2, 4)
            for k in range(stack):
                yy = sy + 8 - (k + 1) * 2
                cv.rect(x0 + x, yy, 6, 2, shade(col, 0.95 + 0.1 * (k % 2)))
                cv.rect(x0 + x, yy, 6, 1, shade(col, 1.15))
            x += 7
    # tall mirror: silver with a soft diagonal sheen and a walnut frame
    x0, y0, w, h = T["mirror"]
    for y in range(h):
        for x in range(w):
            c = mix((150, 158, 160), (104, 112, 116), y / h)
            if 10 < (x + y * 0.5) % 24 < 13:
                c = shade(c, 1.15)
            if x in (0, 1, w - 2, w - 1) or y in (0, 1, h - 2, h - 1):
                c = shade(WALNUT, 0.9)
            cv.put(x0 + x, y0 + y, c)
    # velvet curtain: vertical folds
    x0, y0, w, h = T["curtain"]
    for y in range(h):
        for x in range(w):
            f = 0.65 + 0.5 * math.sin(x * 0.8) ** 2
            c = shade((120, 30, 32), f * (1.0 - 0.15 * y / h))
            if y < 2:
                c = BRASS
            cv.put(x0 + x, y0 + y, c)
    # shop sign: CLOTHING in cream on bottle green, thin cream border
    x0, y0, w, h = T["sign"]
    cv.rect(x0, y0, w, h, GREEN)
    cv.rect(x0, y0, w, 1, CREAM)
    cv.rect(x0, y0 + h - 1, w, 1, CREAM)
    text = "CLOTHING"
    tw = sum(len(SIGN_GLYPHS[c][0]) + 1 for c in text) * 2 - 2
    tx, ty = x0 + (w - tw) // 2, y0 + 3
    for ch in text:
        g = SIGN_GLYPHS[ch]
        for gy, row in enumerate(g):
            for gx, bit in enumerate(row):
                if bit == "1":
                    cv.rect(tx + gx * 2, ty + gy * 2, 2, 2, CREAM)
        tx += (len(g[0]) + 1) * 2
    cv.noise_rect(*T["chrome"], (176, 178, 182), 0.12, rnd)
    cv.noise_rect(*T["plinth"], (34, 34, 36), 0.1, rnd)
    cv.rect(*T["lamp"], (250, 228, 170))
    cv.noise_rect(*T["frame"], GREEN, 0.15, rnd)
    x0, y0, w, h = T["window_in"]
    for y in range(h):
        for x in range(w):
            c = mix((176, 178, 180), (130, 132, 134), y / h)
            if x % 24 in (0, 23) or y in (0, h - 1):
                c = GREEN_LO
            cv.put(x0 + x, y0 + y, c)
    # shoe boxes: kraft card with a darker lid line and a white label
    x0, y0, w, h = T["shoebox"]
    for y in range(h):
        for x in range(w):
            c = (150, 116, 76) if y % 8 > 1 else (110, 82, 52)
            cv.put(x0 + x, y0 + y, shade(c, 0.96 + rnd.random() * 0.06))
    for k in range(2):
        cv.rect(x0 + 5, y0 + 4 + k * 8, 6, 2, (220, 216, 204))
    cv.noise_rect(*T["pouf"], (150, 104, 64), 0.12, rnd)
    x0, y0, w, h = T["rug"]
    for y in range(h):
        for x in range(w):
            c = (110, 40, 36)
            if y in (1, h - 2) or x in (1, w - 2):
                c = (190, 160, 100)
            elif (x // 4 + y // 4) % 2 and 3 < y < h - 4:
                c = (80, 30, 34)
            cv.put(x0 + x, y0 + y, shade(c, 0.92 + rnd.random() * 0.1))
    cv.noise_rect(*T["steel"], (96, 98, 100), 0.1, rnd)
    return cv
