"""Paints models/env/gas_atlas.png (layout GAS in layout.py).
Called from make_textures.py. A small roadside gas station from the late
70s: red and cream pumps with spinning-number dials, a white canopy with a
red band, a pole sign with the price, and a cashier booth. Original design,
no real brand. Fixed colours (no paint mask)."""
import random

from layout import GAS, GAS_SIZE
from make_textures import Canvas, shade, mix, glyph_text, GLYPHS

GLYPHS.update({
    "G": ["011", "100", "101", "101", "011"],
    "R": ["110", "101", "110", "101", "101"],
    "P": ["110", "101", "110", "100", "100"],
    "V": ["101", "101", "101", "101", "010"],
    "H": ["101", "101", "111", "101", "101"],
    "6": ["111", "100", "111", "101", "111"],
    "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"],
    "9": ["111", "101", "111", "001", "111"],
})

RED = (150, 40, 34)
RED_LO = (104, 28, 26)
CREAM = (206, 196, 168)
WHITE = (196, 194, 186)
STEEL = (110, 114, 116)
DARK = (28, 28, 30)


def text_width(s, scale=1):
    return sum((len(GLYPHS[c][0]) + 1) * scale for c in s) - scale


def paint_gas():
    cv = Canvas(GAS_SIZE)
    rnd = random.Random(1979)
    T = GAS

    def grime(x0, y0, w, h, amt=0.05, bottom=10):
        """Noise plus dirt creeping up from the bottom edge."""
        for y in range(h):
            for x in range(w):
                r, g, b, a = cv.get(x0 + x, y0 + y)
                f = 1 + (rnd.random() - 0.5) * amt
                if y > h - bottom:
                    f *= 1 - 0.25 * (y - (h - bottom)) / bottom
                cv.put(x0 + x, y0 + y, shade((r, g, b), f), a)

    def frame(x0, y0, w, h, c):
        cv.rect(x0, y0, w, 1, c); cv.rect(x0, y0 + h - 1, w, 1, c)
        cv.rect(x0, y0, 1, h, c); cv.rect(x0 + w - 1, y0, 1, h, c)

    # ---- pump face: 32 x 80 px = 0.62 x 1.55 m ---------------------------------
    x0, y0, w, h = T["pump_front"]
    cv.rect(x0, y0, w, h, RED)
    cv.rect(x0, y0 + 2, w, 34, CREAM)                    # upper bezel
    frame(x0 + 2, y0 + 4, 28, 30, shade(CREAM, 0.75))
    # two dial windows: SALE (dollars) and GALLONS, black with white tumblers
    for row, label, digits in ((0, "SALE", "0.00"), (1, "GAL", "0.0")):
        ry = y0 + 6 + row * 14
        glyph_text(cv, label, x0 + 4, ry, shade(RED_LO, 0.9))
        cv.rect(x0 + 4, ry + 6, 24, 7, DARK)
        glyph_text(cv, digits, x0 + 6, ry + 7, (226, 222, 206))
    cv.rect(x0 + 2, y0 + 36, w - 4, 1, shade(RED, 0.6))
    # price per gallon plate
    cv.rect(x0 + 6, y0 + 39, 20, 8, CREAM)
    glyph_text(cv, "59.9", x0 + 8, y0 + 40, DARK)
    # lower cabinet: louvres and a service panel outline
    for ly in range(52, 72, 3):
        cv.rect(x0 + 5, y0 + ly, 22, 1, RED_LO)
    frame(x0 + 3, y0 + 49, 26, 25, shade(RED, 0.8))
    cv.rect(x0, y0 + h - 4, w, 4, (48, 46, 44))          # kick plate
    grime(x0, y0, w, h, 0.06, 14)

    # ---- pump side: hose port near the top, plain red ----------------------
    x0, y0, w, h = T["pump_side"]
    cv.rect(x0, y0, w, h, shade(RED, 0.9))
    cv.rect(x0, y0 + 2, w, 34, shade(CREAM, 0.92))
    cv.rect(x0 + 9, y0 + 8, 6, 6, STEEL)
    cv.rect(x0 + 10, y0 + 9, 4, 4, DARK)
    frame(x0 + 3, y0 + 49, 18, 25, shade(RED, 0.72))
    cv.rect(x0, y0 + h - 4, w, 4, (48, 46, 44))
    grime(x0, y0, w, h, 0.06, 14)

    # ---- lit top sign ------------------------------------------------------
    x0, y0, w, h = T["pump_sign"]
    cv.rect(x0, y0, w, h, (236, 228, 204))
    frame(x0, y0, w, h, RED)
    tx = x0 + (w - text_width("GAS", 2)) // 2
    glyph_text(cv, "GAS", tx, y0 + 3, RED, 2)
    cv.rect(*T["sign_end"], RED)
    cv.rect(T["sign_end"][0] + 2, T["sign_end"][1] + 2, 12, 12, (236, 228, 204))
    cv.noise_rect(*T["metal"], STEEL, 0.15, rnd)
    x0, y0, w, h = T["hose"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (34, 34, 36) if (y // 2) % 2 else (24, 24, 26))
    # holster: steel cup with the nozzle's black grip and spout
    x0, y0, w, h = T["nozzle"]
    cv.rect(x0, y0, w, h, STEEL)
    cv.rect(x0 + 3, y0 + 2, 10, 9, DARK)
    cv.rect(x0 + 5, y0 + 11, 3, 4, (150, 152, 154))
    frame(x0, y0, w, h, shade(STEEL, 0.7))

    # ---- pole sign board: 64 x 48 = 2.4 x 1.8 m ------------------------------
    x0, y0, w, h = T["board"]
    cv.rect(x0, y0, w, h, WHITE)
    cv.rect(x0, y0, w, 20, RED)
    frame(x0, y0, w, h, shade(STEEL, 0.6))
    glyph_text(cv, "GAS", x0 + (w - text_width("GAS", 3)) // 2, y0 + 3, (240, 232, 210), 3)
    # changeable price letters on a black strip
    cv.rect(x0 + 4, y0 + 24, w - 8, 18, DARK)
    glyph_text(cv, "59.9", x0 + 8, y0 + 27, (230, 226, 210), 2)
    glyph_text(cv, "REG", x0 + w - 18, y0 + 28, (200, 60, 50))
    glyph_text(cv, "CASH", x0 + w - 20, y0 + 34, (200, 60, 50))
    grime(x0, y0, w, h, 0.05, 6)
    x0, y0, w, h = T["pole"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(STEEL, 0.85 + 0.3 * (1 - abs(x - 6) / 8) + (rnd.random() - 0.5) * 0.05))
    cv.noise_rect(*T["red"], RED, 0.06, rnd)

    # ---- concrete island, hazard stripes ---------------------------------
    x0, y0, w, h = T["concrete"]
    cv.noise_rect(x0, y0, w, h, (138, 134, 126), 0.12, rnd)
    for _ in range(5):                                   # oil stains
        cx, cy, r = rnd.randrange(w), rnd.randrange(h), rnd.uniform(2, 5)
        for y in range(h):
            for x in range(w):
                if (x - cx) ** 2 + (y - cy) ** 2 < r * r:
                    rr, g, b, a = cv.get(x0 + x, y0 + y)
                    cv.put(x0 + x, y0 + y, shade((rr, g, b), 0.8))
    x0, y0, w, h = T["hazard"]
    for y in range(h):
        for x in range(w):
            c = (196, 162, 40) if ((x + y) // 4) % 2 == 0 else (30, 28, 26)
            cv.put(x0 + x, y0 + y, shade(c, 0.95 + rnd.random() * 0.08))
    grime(x0, y0, w, h, 0.04, 6)

    # ---- canopy ------------------------------------------------------------
    for tile, text in (("fascia", None), ("fascia_text", "GAS   SERVICE")):
        x0, y0, w, h = T[tile]
        cv.rect(x0, y0, w, h, WHITE)
        cv.rect(x0, y0 + 9, w, 4, RED)
        cv.rect(x0, y0 + 13, w, 1, RED_LO)
        cv.rect(x0, y0 + h - 1, w, 1, (90, 88, 84))
        if text:
            glyph_text(cv, text, x0 + (w - text_width(text)) // 2, y0 + 2, RED_LO)
        grime(x0, y0, w, h, 0.05, 3)
    x0, y0, w, h = T["canopy_under"]
    cv.noise_rect(x0, y0, w, h, (150, 148, 142), 0.06, rnd)
    for gx in range(0, w, 16):
        cv.rect(x0 + gx, y0, 1, h, (110, 108, 104))
    for gy in range(0, h, 16):
        cv.rect(x0, y0 + gy, w, 1, (110, 108, 104))
    for lx, ly in ((8, 8), (40, 8), (8, 40), (40, 40)):  # fluorescent boxes
        cv.rect(x0 + lx, y0 + ly, 16, 6, (90, 90, 88))
        cv.rect(x0 + lx + 1, y0 + ly + 1, 14, 4, (236, 238, 226))
    x0, y0, w, h = T["column"]
    for y in range(h):
        for x in range(w):
            c = WHITE if y < h - 16 else RED
            cv.put(x0 + x, y0 + y, shade(c, 0.9 + 0.15 * (1 - abs(x - 7.5) / 8) + (rnd.random() - 0.5) * 0.04))
    cv.rect(x0, y0 + h - 18, w, 2, (60, 58, 56))
    x0, y0, w, h = T["roof"]
    cv.noise_rect(x0, y0, w, h, (70, 68, 66), 0.25, rnd)

    # ---- cashier booth ----------------------------------------------------
    BRICK = (128, 70, 52)

    def brick_band(x0, y0, w, h):
        for y in range(h):
            for x in range(w):
                row = y // 3
                off = 3 if row % 2 else 0
                mortar = y % 3 == 2 or (x + off) % 6 == 5
                c = (96, 88, 80) if mortar else shade(BRICK, 0.88 + 0.2 * rnd.random())
                cv.put(x0 + x, y0 + y, c)

    def glass(x0, y0, w, h):
        for y in range(h):
            for x in range(w):
                c = mix((150, 140, 104), (70, 64, 50), y / h)   # warm lit interior
                if (x + y) % 19 < 2:
                    c = mix(c, (210, 206, 190), 0.4)
                cv.put(x0 + x, y0 + y, c)

    x0, y0, w, h = T["kiosk_win"]
    cv.rect(x0, y0, w, h, CREAM)
    brick_band(x0, y0 + 44, w, 20)
    glass(x0 + 2, y0 + 12, w - 4, 30)
    frame(x0 + 1, y0 + 11, w - 2, 32, (60, 58, 54))
    cv.rect(x0 + 2, y0 + 30, w - 4, 1, (60, 58, 54))
    cv.rect(x0 + 6, y0 + 38, 20, 3, STEEL)               # cash tray
    cv.rect(x0 + 1, y0 + 2, w - 2, 8, RED)
    glyph_text(cv, "CASH", x0 + (w - text_width("CASH")) // 2, y0 + 4, (240, 232, 210))
    grime(x0, y0, w, h, 0.05, 8)

    x0, y0, w, h = T["kiosk_door"]
    cv.rect(x0, y0, w, h, CREAM)
    brick_band(x0, y0 + 44, 4, 20)
    brick_band(x0 + w - 4, y0 + 44, 4, 20)
    cv.rect(x0 + 4, y0 + 14, w - 8, h - 14, (60, 58, 54))
    glass(x0 + 6, y0 + 16, w - 12, 28)
    cv.rect(x0 + 6, y0 + 46, w - 12, h - 47, (88, 84, 76))
    cv.rect(x0 + w - 10, y0 + 40, 2, 4, STEEL)           # handle
    cv.rect(x0 + 9, y0 + 20, 14, 6, (200, 196, 180))     # OPEN card
    glyph_text(cv, "OPEN", x0 + 9, y0 + 20, (40, 110, 60))
    cv.rect(x0 + 1, y0 + 2, w - 2, 8, RED)
    grime(x0, y0, w, h, 0.05, 8)

    x0, y0, w, h = T["kiosk_side"]
    cv.rect(x0, y0, w, h, CREAM)
    brick_band(x0, y0 + 44, w, 20)
    glass(x0 + 8, y0 + 18, 20, 18)
    frame(x0 + 7, y0 + 17, 22, 20, (60, 58, 54))
    cv.rect(x0 + 32, y0 + 16, 31, 22, (236, 228, 204))   # REPAIRS / OIL sign
    frame(x0 + 32, y0 + 16, 31, 22, RED)
    glyph_text(cv, "REPAIRS", x0 + 34, y0 + 19, RED_LO)
    glyph_text(cv, "OIL", x0 + 32 + (31 - text_width("OIL")) // 2, y0 + 27, RED_LO)
    cv.rect(x0 + 1, y0 + 2, w - 2, 8, RED)
    grime(x0, y0, w, h, 0.05, 8)
    cv.noise_rect(*T["kiosk_roof"], (78, 74, 70), 0.25, rnd)
    x0, y0, w, h = T["kiosk_trim"]
    cv.rect(x0, y0, w, h, WHITE)
    cv.rect(x0, y0 + h - 4, w, 4, RED)
    grime(x0, y0, w, h, 0.05, 3)
    return cv
