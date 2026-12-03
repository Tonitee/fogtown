"""Paints models/env/bike_atlas.png (layout BIKE in layout.py).
Called from make_textures.py. The city's shared bikes: an upright
step-through city bike and its docking station (bollards, a totem with the
map and a pay screen). Original design, no real operator or brand.

Alpha means two things here (see layout.py): on the painted tiles (frame,
guard stripe, dock posts) alpha 0 = the fleet colour the game picks; on the
cut-out tiles (spokes, chainring, basket) alpha 0 = a hole."""
import math
import random

from layout import BIKE, BIKE_SIZE
from make_textures import Canvas, shade, mix, glyph_text, GLYPHS

GLYPHS.update({
    "B": ["110", "101", "110", "101", "110"],
    "I": ["111", "010", "010", "010", "111"],
    "K": ["101", "101", "110", "101", "101"],
    "E": ["111", "100", "110", "100", "111"],
    "S": ["011", "100", "010", "001", "110"],
    "6": ["111", "100", "111", "101", "111"],
    "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"],
    "9": ["111", "101", "111", "001", "111"],
})

PAINT_GREY = (150, 150, 150)   # paint-mask base: the shader maps 150 grey to the paint colour
STEEL = (150, 152, 150)
DARK = (30, 30, 32)
RUBBER = (34, 33, 32)
CONCRETE = (128, 125, 118)


def paint_bike():
    cv = Canvas(BIKE_SIZE)
    rnd = random.Random(2026)
    T = BIKE

    def mask(x0, y0, w, h, lo=0.9, hi=1.1, band=None):
        """Paint-mask pixels (alpha 0) with a soft vertical highlight."""
        for y in range(h):
            for x in range(w):
                f = lo + (hi - lo) * math.sin(math.pi * (x + 0.5) / w)
                if band and band[0] <= y < band[1]:
                    f *= 1.08
                f *= 1 + (rnd.random() - 0.5) * 0.04
                cv.put(x0 + x, y0 + y, shade(PAINT_GREY, f), 0)

    def clear(x0, y0, w, h):
        for y in range(h):
            for x in range(w):
                cv.put(x0 + x, y0 + y, (0, 0, 0), 0)

    # ---- frame enamel, metal, plastics --------------------------------------
    mask(*T["paint"])
    x0, y0, w, h = T["steel"]
    for y in range(h):
        for x in range(w):
            f = 0.75 + 0.45 * math.sin(math.pi * (x + 0.5) / w) ** 2
            cv.put(x0 + x, y0 + y, shade(STEEL, f * (1 + (rnd.random() - 0.5) * 0.05)))
    cv.noise_rect(*T["black"], (40, 40, 42), 0.12, rnd)
    x0, y0, w, h = T["saddle"]
    cv.noise_rect(x0, y0, w, h, (46, 36, 30), 0.1, rnd)
    for x in range(w):                           # stitched edge
        cv.put(x0 + x, y0 + 1, (70, 58, 48))
        cv.put(x0 + x, y0 + h - 2, (70, 58, 48))
    cv.noise_rect(*T["tyre"], RUBBER, 0.1, rnd)
    x0, y0, w, h = T["tread"]
    cv.noise_rect(x0, y0, w, h, RUBBER, 0.08, rnd)
    for y in range(0, h, 3):
        for x in range(2, w - 2):
            if (x + y) % 4 < 2:
                cv.put(x0 + x, y0 + y, (20, 20, 20))
    # chain guard: dark plate, a fleet-colour stripe, a white fleet number
    x0, y0, w, h = T["guard"]
    cv.noise_rect(x0, y0, w, h, (52, 52, 54), 0.06, rnd)
    for y in range(5, 10):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(PAINT_GREY, 1.0 + (rnd.random() - 0.5) * 0.04), 0)
    glyph_text(cv, "0417", x0 + 9, y0 + 10, (196, 194, 186))

    # ---- cut-out wheel face: rim, 28 spokes, hub -----------------------------
    x0, y0, w, h = T["spokes"]
    clear(x0, y0, w, h)
    c = (w - 1) / 2
    R = w / 2
    for y in range(h):
        for x in range(w):
            r = math.hypot(x - c, y - c)
            if R * 0.82 <= r < R * 0.98:           # tyre seen face on
                cv.put(x0 + x, y0 + y, shade(RUBBER, 0.9 + 0.2 * rnd.random()))
            elif R * 0.74 <= r < R * 0.82:         # alloy rim
                cv.put(x0 + x, y0 + y, shade(STEEL, 1.05 if r < R * 0.78 else 0.8))
            elif r < R * 0.1:                      # hub (drum brake shell)
                cv.put(x0 + x, y0 + y, shade(STEEL, 0.85 + 0.25 * (1 - r / (R * 0.1))))
    for i in range(28):
        a = 2 * math.pi * i / 28
        # tangential lacing: each spoke leaves the hub flange off-centre
        ha = a + (0.35 if i % 2 else -0.35)
        hx, hy = c + math.cos(ha) * R * 0.09, c + math.sin(ha) * R * 0.09
        rx, ry = c + math.cos(a) * R * 0.75, c + math.sin(a) * R * 0.75
        n = 40
        for k in range(n + 1):
            t = k / n
            px, py = round(hx + (rx - hx) * t), round(hy + (ry - hy) * t)
            cv.put(x0 + px, y0 + py, shade(STEEL, 0.95))

    # ---- chainring with five lightening holes --------------------------------
    x0, y0, w, h = T["chainring"]
    clear(x0, y0, w, h)
    c = (w - 1) / 2
    R = w / 2
    for y in range(h):
        for x in range(w):
            r = math.hypot(x - c, y - c)
            a = math.atan2(y - c, x - c)
            if r < R * 0.98:
                teeth = r > R * 0.88 and (int((a + math.pi) / (2 * math.pi) * 38) % 2 == 0)
                if r > R * 0.88 and not teeth:
                    continue
                hole = False
                for i in range(5):
                    ha = 2 * math.pi * i / 5
                    if math.hypot(x - (c + math.cos(ha) * R * 0.55), y - (c + math.sin(ha) * R * 0.55)) < R * 0.2:
                        hole = True
                if hole:
                    continue
                cv.put(x0 + x, y0 + y, shade(STEEL, 0.8 if r > R * 0.7 else 0.95))

    # ---- wire basket ---------------------------------------------------------
    x0, y0, w, h = T["basket"]
    clear(x0, y0, w, h)
    for y in range(h):
        for x in range(w):
            if x % 5 == 0 or y % 5 == 0 or x in (0, w - 1) or y in (0, h - 1):
                cv.put(x0 + x, y0 + y, (26, 26, 28) if (x + y) % 7 else (54, 54, 58))

    # ---- lamps -----------------------------------------------------------------
    x0, y0, w, h = T["lamp"]
    cv.rect(x0, y0, w, h, (60, 60, 62))
    for y in range(h):
        for x in range(w):
            if math.hypot(x - 7.5, y - 7.5) < 6:
                cv.put(x0 + x, y0 + y, mix((240, 232, 200), (170, 166, 150), math.hypot(x - 5, y - 5) / 8))
    x0, y0, w, h = T["reflector"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (170, 30, 26) if (x // 2 + y // 2) % 2 else (130, 22, 20))
    x0, y0, w, h = T["chain"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (60, 58, 56) if (x % 3 and 2 <= y < 6) else (30, 30, 30))

    # ---- docking station -----------------------------------------------------
    # bollard face: fleet colour, a steel lock jaw near the top, a status LED
    # pair, a small white slot number
    x0, y0, w, h = T["post"]
    mask(x0, y0, w, h, 0.85, 1.05)
    cv.rect(x0 + 3, y0 + 4, 10, 8, (70, 72, 74))                 # lock jaw
    cv.rect(x0 + 5, y0 + 6, 6, 4, (24, 24, 26))
    cv.rect(x0 + 4, y0 + 15, 3, 2, (60, 170, 80))                # green: bike here
    cv.rect(x0 + 9, y0 + 15, 3, 2, (70, 30, 28))
    cv.rect(x0 + 3, y0 + 20, 10, 7, (200, 198, 190))             # number plate
    glyph_text(cv, "4", x0 + 7, y0 + 21, (30, 30, 32))
    for y in range(h - 6, h):                                    # scuffed foot
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((70, 68, 64), 0.9 + rnd.random() * 0.2))
    x0, y0, w, h = T["post_side"]
    mask(x0, y0, w, h, 0.8, 0.95)
    for y in range(h - 6, h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((70, 68, 64), 0.9 + rnd.random() * 0.2))

    # totem: header with a bike pictogram, district map, small pay screen
    x0, y0, w, h = T["totem"]
    mask(x0, y0, w, h, 0.9, 1.0)
    cv.rect(x0 + 2, y0 + 2, w - 4, 9, (226, 224, 214))
    pictogram(cv, x0 + 3, y0 + 3, (30, 30, 32))
    glyph_text(cv, "BIKES", x0 + 12, y0 + 4, (30, 30, 32))
    # map panel: river, quay, streets, a you-are-here dot
    mx, my, mw, mh = x0 + 3, y0 + 13, w - 6, 18
    cv.rect(mx, my, mw, mh, (214, 210, 196))
    cv.rect(mx, my, mw, 5, (120, 146, 160))
    cv.rect(mx, my, 4, mh, (120, 146, 160))
    for sx in (mx + 9, mx + 18):
        cv.rect(sx, my + 5, 1, mh - 5, (150, 146, 136))
    cv.rect(mx + 4, my + 10, mw - 4, 1, (150, 146, 136))
    cv.rect(mx + 6, my + 6, 1, mh - 6, (176, 64, 44))           # the bike lane, red
    cv.rect(mx + 5, my + 13, 3, 3, (40, 120, 60))
    # screen + card reader
    cv.rect(x0 + 8, y0 + 34, 16, 8, (24, 26, 28))
    cv.rect(x0 + 9, y0 + 35, 14, 6, (60, 110, 96))
    cv.rect(x0 + 13, y0 + 43, 6, 3, (36, 36, 38))
    x0, y0, w, h = T["totem_side"]
    mask(x0, y0, w, h, 0.8, 0.95)
    cv.noise_rect(*T["concrete"], CONCRETE, 0.12, rnd)
    cv.rect(*T["led_green"], (90, 230, 120))
    cv.rect(*T["led_red"], (230, 70, 60))
    cv.noise_rect(*T["rubber_strip"], (30, 30, 30), 0.1, rnd)
    # plinth: concrete with a black rubber wheel channel down the middle
    x0, y0, w, h = T["plinth"]
    cv.noise_rect(x0, y0, w, h, CONCRETE, 0.12, rnd)
    for x in range(w):
        cv.put(x0 + x, y0, shade(CONCRETE, 0.75))
        cv.put(x0 + x, y0 + h - 1, shade(CONCRETE, 0.75))
    cv.rect(x0, y0 + 6, w, 4, (32, 32, 32))
    # roof sign: white with the pictogram and BIKES, fleet-colour border
    x0, y0, w, h = T["header"]
    for y in range(h):
        for x in range(w):
            if y < 2 or y >= h - 2 or x < 2 or x >= w - 2:
                cv.put(x0 + x, y0 + y, PAINT_GREY, 0)
            else:
                cv.put(x0 + x, y0 + y, (226, 224, 214))
    pictogram(cv, x0 + 6, y0 + 4, (30, 30, 32))
    glyph_text(cv, "BIKES", x0 + 18, y0 + 5, (30, 30, 32))
    cv.noise_rect(*T["dark"], (36, 36, 38), 0.08, rnd)
    return cv


def pictogram(cv, x, y, col):
    """8x7 px bicycle: two wheels and a frame."""
    rows = ["00000110",
            "00001000",
            "01101110",
            "10011001",
            "10010101",
            "10010101",
            "01100110"]
    for gy, row in enumerate(rows):
        for gx, bit in enumerate(row):
            if bit == "1":
                cv.put(x + gx, y + gy, col)
