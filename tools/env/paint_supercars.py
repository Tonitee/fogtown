"""Paints the supercar store's atlases (layout SUPER in layout.py), one per
car: models/env/hyper_atlas.png, aero_atlas.png, gt_atlas.png.

    python3 tools/env/paint_supercars.py <repo_root>

Alpha 0 = body paint (recoloured per car in game), alpha 255 = fixed colour
(glass, carbon, lamps, leather). Original designs: no badges, no makes.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from layout import SUPER, SUPER_SIZE  # noqa: E402
from make_textures import Canvas, shade, mix, PAINT, PAINT_HI, PAINT_LO  # noqa: E402

sys.argv = sys.argv[:2]
import build_supercars as B  # noqa: E402  (shape numbers only; its main() is skipped below)

BLACK = (18, 18, 20)
GLOSS = (30, 30, 34)
CARBON = (34, 34, 38)
CARBON_LO = (22, 22, 26)
SATIN = (70, 72, 76)
GLASS_T = (34, 40, 46)
GLASS_HI = (88, 100, 108)
LED = (236, 240, 246)
LED_DIM = (150, 160, 172)
TAIL = (196, 24, 26)
TAIL_HI = (246, 70, 60)
AMBER = (220, 150, 50)

LOOKS = {
    # dark carbon lower body, big side intake, thin slit lamps
    "hyper": {"lower": 0.42, "intake": (0.50, 1.15, 0.44, 0.74), "handles": False,
              "leather": (128, 30, 30), "accent": (30, 30, 30), "wheel": "spokes10"},
    # black cladding, flush handles, a light strip down the shoulder
    "aero": {"lower": 0.36, "intake": None, "handles": True,
             "leather": (176, 130, 84), "accent": (60, 60, 60), "wheel": "ysplit"},
    # dark sills, side vent behind the front wheel, door handles
    "gt": {"lower": 0.32, "intake": None, "handles": True,
           "leather": (120, 70, 42), "accent": (220, 200, 170), "wheel": "ysplit"},
}


def paint(kit):
    cv = Canvas(SUPER_SIZE)
    rnd = random.Random(hash(kit) & 0xffff)
    T = SUPER
    S = B.SPECS[kit]
    look = LOOKS[kit]
    L = S["L"]

    # --- side: 256 px = 2L (front at x 0), 64 px = z 1.0 (top) .. 0.2
    x0, y0, w, h = T["side"]
    xpx = lambda y: (y + L) / (2 * L) * w            # noqa: E731
    zpx = lambda z: (1.0 - z) / 0.8 * h              # noqa: E731
    for y in range(h):
        for x in range(w):
            z = 1.0 - (y + 0.5) / h * 0.8
            c = PAINT
            if z > S["line"] + 0.12:
                c = PAINT_HI if z > S["line"] + 0.28 else PAINT
            elif z < S["line"] - 0.02:
                c = shade(PAINT, 0.82)
            cv.put(x0 + x, y0 + y, shade(c, 0.98 + rnd.random() * 0.03), 0)
            if z < look["lower"]:
                cv.put(x0 + x, y0 + y, CARBON if (x + y) % 2 else CARBON_LO)
    # feature crease along the line
    for x in range(4, w - 4):
        cv.put(x0 + x, y0 + int(zpx(S["line"])), PAINT_LO, 0)
    # door shut lines (front door) and, on the saloons, the rear door
    seams = [B.HINGE_Y, S["door"]]
    if S["rear_bench"]:
        seams.append(S["door"] + 0.82)
    for sy in seams:
        for y in range(int(zpx(0.97)), int(zpx(look["lower"]))):
            cv.put(x0 + int(xpx(sy)), y0 + y, PAINT_LO, 0)
    if look["handles"]:
        for hy in ([S["door"] - 0.18, S["door"] + 0.62] if S["rear_bench"] else [S["door"] - 0.18]):
            cv.rect(x0 + int(xpx(hy)), y0 + int(zpx(S["line"] + 0.16)), 7, 2, SATIN)
    if look["intake"]:
        ya, yb, za, zb = look["intake"]
        for y in range(int(zpx(zb)), int(zpx(za))):
            for x in range(int(xpx(ya)), int(xpx(yb))):
                # a scoop that narrows toward the front
                t = (x - xpx(ya)) / (xpx(yb) - xpx(ya))
                if y > zpx(zb) + (1 - t) * (zpx(za) - zpx(zb)) * 0.55:
                    cv.put(x0 + x, y0 + y, BLACK if (x % 3) else GLOSS)
    if kit == "gt":                                   # vent behind the front wheel
        for i in range(3):
            cv.rect(x0 + int(xpx(-0.86)) + i * 3, y0 + int(zpx(0.66)), 1, 7, BLACK)
    if kit == "aero":
        # a sculpted dip low on the doors, and the tail light wrapping round
        for x in range(int(xpx(-0.6)), int(xpx(1.0))):
            cv.put(x0 + x, y0 + int(zpx(0.46 + 0.03 * (x - xpx(-0.6)) / (xpx(1.0) - xpx(-0.6)))), PAINT_LO, 0)
        for x in range(int(xpx(L - 0.35)), w - 1):
            cv.put(x0 + x, y0 + int(zpx(0.86)), TAIL)
        for x in range(int(xpx(1.75)), int(xpx(L - 0.36))):
            cv.put(x0 + x, y0 + int(zpx(0.86)), BLACK)
    # wheel arches
    R = S["wheel_r"]
    for ay in (-B.AXLE_Y, B.AXLE_Y):
        for y in range(h):
            for x in range(w):
                yy = -L + (x + 0.5) / w * 2 * L
                z = 1.0 - (y + 0.5) / h * 0.8
                d = math.hypot((yy - ay) / (R + 0.08), (z - R) / (R + 0.08))
                if d < 1:
                    cv.put(x0 + x, y0 + y, (10, 10, 12))
                elif d < 1.08:
                    cv.put(x0 + x, y0 + y, CARBON if kit == "aero" else PAINT_LO, 0 if kit != "aero" else 255)
    cv.rect(x0 + 2, y0 + int(zpx(0.55)), 6, 2, AMBER)
    cv.rect(x0 + w - 8, y0 + int(zpx(0.62)), 6, 2, TAIL)

    # --- glass: dark tint with a soft reflection band
    for tile in ("glass_s", "glass_f", "glass_r"):
        x0, y0, w, h = T[tile]
        for y in range(h):
            for x in range(w):
                c = mix(GLASS_HI, GLASS_T, min(1.0, y / h * 1.4))
                if (x - y * 1.8) % 41 < 4:
                    c = mix(c, (150, 160, 166), 0.35)
                if tile != "glass_s" and (y < 2 or y >= h - 2):
                    c = BLACK                         # frit band
                cv.put(x0 + x, y0 + y, c)

    # --- front 128 x 48 (x across the car, y down from the top of the nose)
    x0, y0, w, h = T["front"]
    cv.rect(x0, y0, w, h, shade(PAINT, 0.92), 0)
    if kit == "hyper":
        # slit lamps raked up at the outer corners, big dark mouth, splitter
        for side in (1, -1):
            for i in range(26):
                x = 64 + side * (36 + i)
                yy = 14 - i * 0.25
                cv.rect(x0 + int(x), y0 + int(yy), 1, 3, LED if i % 6 else LED_DIM)
        for y in range(24, 44):
            for x in range(16, 112):
                if abs(x - 64) < 44 - (y - 24) * 0.4:
                    cv.put(x0 + x, y0 + y, BLACK if (x + y) % 4 else GLOSS)
        cv.rect(x0 + 10, y0 + 44, 108, 4, CARBON)
    elif kit == "aero":
        # full-width light bar under the bonnet edge, black mask below
        cv.rect(x0 + 4, y0 + 12, 120, 2, LED)
        cv.rect(x0 + 4, y0 + 14, 120, 1, LED_DIM)
        for side in (1, -1):
            for i in range(6):
                cv.rect(x0 + 64 + side * (52 + i) - (1 if side < 0 else 0), y0 + 15 + i * 2, 2, 1, LED)
        for y in range(30, 44):
            for x in range(14, 114):
                if abs(x - 64) > 50 - (y - 30) * 0.5:
                    continue
                c = GLOSS
                if 33 <= y <= 40 and 26 <= x <= 102 and x % 4 == 0:
                    c = BLACK                        # slotted lower intake
                cv.put(x0 + x, y0 + y, c)
    else:
        # split lamps: slim upper LED + lower lamp block, single wide grille
        for side in (1, -1):
            cx = 64 + side * 44
            cv.rect(x0 + cx - 14, y0 + 10, 28, 3, LED)
            cv.rect(x0 + cx - 12, y0 + 13, 24, 5, GLOSS)
            cv.rect(x0 + cx - 10, y0 + 14, 6, 3, LED_DIM)
            cv.rect(x0 + cx + 4, y0 + 14, 6, 3, LED_DIM)
            for y in range(24, 42):                  # outer intakes
                for x in range(cx - 14, cx + 12):
                    if (x - cx) * side > -10 - (y - 24) * 0.2:
                        cv.put(x0 + x, y0 + y, BLACK if y % 3 else GLOSS)
        for y in range(14, 26):
            for x in range(34, 94):
                cv.put(x0 + x, y0 + y, BLACK if (x + y) % 3 else (60, 62, 66))  # mesh grille
        cv.rect(x0 + 34, y0 + 13, 60, 1, SATIN)
        cv.rect(x0 + 30, y0 + 34, 68, 8, BLACK)
    cv.rect(x0 + 40, y0 + 30, 48, 0, BLACK)

    # --- rear 128 x 48
    x0, y0, w, h = T["rear"]
    cv.rect(x0, y0, w, h, shade(PAINT, 0.9), 0)
    if kit in ("hyper", "aero"):
        cv.rect(x0 + 4, y0 + 10, 120, 3, TAIL)       # full-width light bar
        cv.rect(x0 + 4, y0 + 10, 120, 1, TAIL_HI)
    else:
        for side in (1, -1):                         # L-shaped tail lamps
            cx = 64 + side * 46
            cv.rect(x0 + cx - 14, y0 + 8, 28, 9, GLOSS)
            cv.rect(x0 + cx - 13, y0 + 9, 26, 2, TAIL_HI)
            cv.rect(x0 + cx + (10 if side > 0 else -12), y0 + 9, 2, 7, TAIL)
    for y in range(30, 48):                          # diffuser
        for x in range(8, 120):
            c = CARBON if (x // 2 + y) % 2 else CARBON_LO
            if y > 34 and (x - 8) % 14 == 0:
                c = BLACK                            # strakes
            cv.put(x0 + x, y0 + y, c)
    if kit == "hyper":
        cv.rect(x0 + 56, y0 + 34, 16, 6, (10, 10, 10))   # centre exhaust
        cv.rect(x0 + 58, y0 + 35, 12, 4, (60, 58, 56))
    elif kit == "gt":
        for ex in (14, 26, 92, 104):                     # quad tailpipes
            cv.rect(x0 + ex, y0 + 38, 8, 6, (110, 110, 112))
            cv.rect(x0 + ex + 1, y0 + 39, 6, 4, (14, 14, 14))
    cv.rect(x0 + 48, y0 + 18, 32, 9, (214, 210, 196))    # plate
    for i in range(6):
        cv.rect(x0 + 51 + i * 5, y0 + 21, 2, 3, (40, 40, 44))

    x0, y0, w, h = T["paint"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(PAINT, 1.0 + 0.08 * (1 - y / h) + (rnd.random() - 0.5) * 0.03), 0)

    # --- wheels: big alloy, tyre ring
    x0, y0, w, h = T["tyre"]
    for y in range(h):
        for x in range(w):
            dx, dy = x - 31.5, y - 31.5
            d = math.hypot(dx, dy) / 32
            a = math.atan2(dy, dx)
            if d > 1:
                c = (16, 16, 16)
            elif d > 0.78:
                c = (30, 30, 32) if (d * 60) % 4 > 1 else (20, 20, 22)
            elif d > 0.72:
                c = (96, 98, 102)                    # rim lip
            elif d < 0.13:
                c = (40, 40, 44)
            else:
                st = look["wheel"]
                if st == "spokes10":
                    f = (a * 10 / (2 * math.pi)) % 1.0
                    on = f < 0.3
                    c = (58, 60, 64) if on else (12, 12, 14)
                elif st == "turbine":
                    f = (a * 12 / (2 * math.pi) + d * 1.4) % 1.0
                    c = (170, 172, 176) if f < 0.35 else (26, 26, 28)
                else:
                    f = (a * 5 / (2 * math.pi)) % 1.0
                    on = f < 0.16 or (0.24 < f < 0.32 and d > 0.4) or (0.0 < f < 0.4 and d > 0.62)
                    c = (78, 80, 84) if on else (14, 14, 16)
                if d < 0.6 and 0.3 < d and look["wheel"] == "spokes10" and (a * 10 / (2 * math.pi)) % 1.0 < 0.3:
                    c = shade(c, 1.2)
            cv.put(x0 + x, y0 + y, c)
    # brake caliper peeking (red on the hyper)
    if kit == "hyper":
        for y in range(18, 30):
            for x in range(10, 16):
                if cv.get(x0 + x, y0 + y)[:3] == (12, 12, 14):
                    cv.put(x0 + x, y0 + y, (170, 26, 24))
    x0, y0, w, h = T["tread"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (34, 34, 36) if (y + (x // 6) * 3) % 6 < 3 else (18, 18, 20))
    cv.noise_rect(*T["under"], (20, 20, 22), 0.2, rnd)
    cv.noise_rect(*T["chrome"], SATIN, 0.1, rnd)
    x0, y0, w, h = T["bumper"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, mix((50, 50, 56), (14, 14, 16), y / h))

    # --- cabin
    LE = look["leather"]
    AC = look["accent"]
    cv.noise_rect(*T["carpet"], (34, 32, 32), 0.2, rnd)
    x0, y0, w, h = T["cabin"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((44, 42, 42), 1.0 + (rnd.random() - 0.5) * 0.06))
    x0, y0, w, h = T["seat"]
    for y in range(h):
        for x in range(w):
            # padded leather: rounded light, a perforated centre insert
            # between stitched seams, piping round the edge
            u, v = (x + 0.5) / w, (y + 0.5) / h
            c = shade(LE, 0.78 + 0.32 * math.sin(u * math.pi) * math.sin(v * math.pi) + (rnd.random() - 0.5) * 0.03)
            if 18 <= x < w - 18 and 6 <= y < h - 6 and x % 4 == 0 and y % 4 == 0:
                c = shade(c, 0.9)                            # perforation
            if x in (17, w - 18) and 5 <= y < h - 5:
                c = AC                                       # contrast stitching
            if y < 1 or y >= h - 1 or x < 1 or x >= w - 1:
                c = shade(LE, 0.55)                          # piping
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["dash"]
    cv.rect(x0, y0, w, h, (26, 26, 28))
    cv.rect(x0, y0, w, 5, shade(LE, 0.8))
    cv.rect(x0 + 6, y0 + 12, 52, 16, (12, 14, 18))           # wide screen
    for i in range(6):
        cv.rect(x0 + 9 + i * 8, y0 + 18, 5, 6, mix((40, 120, 170), (220, 220, 230), i / 6))
    cv.rect(x0 + 4, y0 + 34, w - 8, 2, AC)
    x0, y0, w, h = T["door_in"]
    for y in range(h):
        for x in range(w):
            c = shade(LE, 0.9 + (rnd.random() - 0.5) * 0.05)
            if y < 5:
                c = (28, 28, 30)
            cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 10, y0 + 22, 60, 2, AC)
    cv.rect(x0 + 8, y0 + 12, 10, 3, SATIN)
    x0, y0, w, h = T["steering"]
    for y in range(h):
        for x in range(w):
            d = math.hypot(x - 15.5, y - 15.5) / 16
            c = (22, 22, 24) if d > 0.7 else (40, 40, 44)
            if d < 0.3:
                c = (30, 30, 32)
            if d > 0.7 and y < 4:
                c = AC                                       # top-dead-centre stripe
            cv.put(x0 + x, y0 + y, c)
    return cv


if __name__ == "__main__":
    root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
    for kit in B.SPECS:
        out = os.path.join(root, "models", "env", kit + "_atlas.png")
        paint(kit).img.save(out)
        print("wrote", out)
