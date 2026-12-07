"""Paints the city-prop texture atlases (layouts in layout.py).

    python3 tools/env/make_textures.py <repo_root>

Writes models/env/plants_atlas.png, car_atlas.png, building_atlas.png and the
residential, deli, apartment, harbor, gas station, bike, neighbours' and
clothes store atlases.
Small, hand-painted-looking PS1-era tiles: muted colours, baked shading,
hard pixel edges. Everything is seeded, so reruns give identical files.
"""
import math
import os
import random
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from layout import (PLANTS, PLANTS_SIZE, CAR, CAR_SIZE, BUILDING, BUILDING_SIZE,  # noqa: E402
                    RESIDENTIAL, RESIDENTIAL_SIZE, DELI, DELI_SIZE,
                    APARTMENT, APARTMENT_SIZE)

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
OUT = os.path.join(ROOT, "models", "env")


def clamp(v):
    return max(0, min(255, int(v)))


def shade(c, f):
    return tuple(clamp(v * f) for v in c[:3])


def mix(a, b, t):
    return tuple(clamp(a[i] + (b[i] - a[i]) * t) for i in range(3))


class Canvas:
    def __init__(self, size):
        self.img = Image.new("RGBA", (size, size), (0, 0, 0, 255))
        self.px = self.img.load()
        self.size = size

    def put(self, x, y, c, a=255):
        if 0 <= x < self.size and 0 <= y < self.size:
            self.px[x, y] = (*c[:3], a)

    def get(self, x, y):
        return self.px[x, y]

    def rect(self, x0, y0, w, h, c, a=255):
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                self.put(x, y, c, a)

    def noise_rect(self, x0, y0, w, h, c, amt, rnd, a=255):
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                self.put(x, y, shade(c, 1 + (rnd.random() - 0.5) * amt), a)

    def alpha(self, x, y, a):
        r, g, b, _ = self.px[x, y]
        self.px[x, y] = (r, g, b, a)


# ======================================================================= plants
def paint_plants():
    cv = Canvas(PLANTS_SIZE)
    rnd = random.Random(11)

    def bark(tile, base, groove, hi):
        x0, y0, w, h = PLANTS[tile]
        # vertical plates with dark furrows that wander a little
        offs = [rnd.randint(0, 5) for _ in range(w)]
        for x in range(w):
            for y in range(h):
                ph = math.sin((x + offs[(y // 6) % w] * 0.3) * 0.9) + 0.3 * math.sin(y * 0.4 + x)
                c = base
                if ph > 0.65:
                    c = groove
                elif ph < -0.7:
                    c = hi
                c = shade(c, 0.9 + rnd.random() * 0.2)
                # darker toward the left/right edge: fake roundness
                edge = abs((x + 0.5) / w - 0.5) * 2
                c = shade(c, 1.05 - 0.3 * edge ** 2)
                cv.put(x0 + x, y0 + y, c)

    bark("bark", (78, 66, 54), (44, 37, 31), (104, 92, 76))
    bark("bark_dead", (92, 90, 86), (52, 50, 50), (122, 118, 110))

    def leaves(tile, cut):
        """Clusters of small leaf blobs with light from the top-left."""
        x0, y0, w, h = PLANTS[tile]
        dark, mid, light = (38, 52, 32), (62, 80, 46), (98, 112, 64)
        if not cut:
            cv.noise_rect(x0, y0, w, h, dark, 0.3, rnd)
        else:
            cv.rect(x0, y0, w, h, dark, 0)
        cx, cy = w / 2, h / 2
        for _ in range(260 if not cut else 420):
            lx, ly = rnd.uniform(0, w), rnd.uniform(0, h)
            if cut and math.hypot((lx - cx) / (w * 0.46), (ly - cy) / (h * 0.46)) > 1:
                continue
            r = rnd.uniform(1.4, 3.2)
            for yy in range(int(ly - r), int(ly + r) + 1):
                for xx in range(int(lx - r), int(lx + r) + 1):
                    d = math.hypot(xx - lx, yy - ly)
                    if d > r:
                        continue
                    if not cut:
                        xx %= w
                        yy %= h
                    elif not (0 <= xx < w and 0 <= yy < h):
                        continue
                    lit = (lx - xx) + (ly - yy)   # top-left of each leaf is lit
                    col = light if lit > r * 0.5 else (mid if lit > -r * 0.4 else dark)
                    cv.put(x0 + xx, y0 + yy, shade(col, 0.9 + rnd.random() * 0.2))
    leaves("leaf_blob", False)
    leaves("leaf_card", True)
    # card edges: fewer leaves at the bottom so the bottom reads as shadowed
    x0, y0, w, h = PLANTS["leaf_card"]
    for y in range(h):
        for x in range(w):
            r, g, b, a = cv.get(x0 + x, y0 + y)
            if a:
                cv.put(x0 + x, y0 + y, shade((r, g, b), 1.08 - 0.35 * y / h), 255)

    # pine: drooping needle tiers
    x0, y0, w, h = PLANTS["pine"]
    for y in range(h):
        for x in range(w):
            t = (y % 8) / 8
            c = mix((58, 74, 56), (24, 36, 30), t)
            if rnd.random() < 0.25:
                c = shade(c, 1.25)
            cv.put(x0 + x, y0 + y, c)

    # weed tuft: thin blades from the bottom, cut-out
    x0, y0, w, h = PLANTS["weed_card"]
    cv.rect(x0, y0, w, h, (60, 70, 40), 0)
    for _ in range(26):
        bx = rnd.uniform(4, w - 4)
        lean = rnd.uniform(-0.45, 0.45)
        ht = rnd.uniform(h * 0.35, h * 0.95)
        col = rnd.choice([(84, 92, 52), (70, 80, 44), (104, 104, 62), (92, 86, 58)])
        for i in range(int(ht)):
            yy = h - 1 - i
            xx = int(bx + lean * i + 0.15 * lean * i * i / h)
            cv.put(x0 + xx, y0 + yy, shade(col, 0.7 + 0.4 * i / ht))
            if i < ht * 0.4:
                cv.put(x0 + xx + 1, y0 + yy, shade(col, 0.6))

    cv.noise_rect(*PLANTS["concrete"], (126, 124, 116), 0.18, rnd)
    x0, y0, w, h = PLANTS["concrete"]
    for x in range(w):  # rim highlight + stained bottom
        cv.put(x0 + x, y0, (150, 148, 140))
        for y in range(h - 6, h):
            cv.put(x0 + x, y0 + y, shade(cv.get(x0 + x, y0 + y), 0.8))
    cv.noise_rect(*PLANTS["soil"], (52, 42, 32), 0.5, rnd)
    x0, y0, w, h = PLANTS["grate"]
    for y in range(h):
        for x in range(w):
            ring = (math.hypot(x - 7.5, y - 7.5) % 3) < 1.1
            cv.put(x0 + x, y0 + y, (58, 56, 54) if ring else (24, 22, 22))
    x0, y0, w, h = PLANTS["pot"]
    for y in range(h):
        for x in range(w):
            c = (132, 72, 50) if y > 3 else (150, 88, 62)
            cv.put(x0 + x, y0 + y, shade(c, 0.85 + 0.25 * rnd.random() - 0.2 * y / h))
    return cv


# ========================================================================== car
PAINT = (150, 150, 150)   # neutral body colour, recoloured by tint in game
PAINT_HI = (184, 184, 184)
PAINT_LO = (104, 104, 104)


def paint_car():
    cv = Canvas(CAR_SIZE)
    rnd = random.Random(5)
    # side: 128 px = 4.4 m long (front of car at x=0), 32 px = 0.2 .. 1.0 m high
    x0, y0, w, h = CAR["side"]
    for y in range(h):
        for x in range(w):
            c = PAINT
            if y < 4:
                c = PAINT_HI                    # shoulder catch-light
            elif y > 24:
                c = shade(PAINT, 0.78)          # lower flank in shadow
            cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.05), 0)
    # chrome strip
    for x in range(2, w - 2):
        cv.put(x0 + x, y0 + 14, (196, 198, 200))
        cv.put(x0 + x, y0 + 15, (90, 92, 96))
    # door seams and handles (body coloured, so tinted -> alpha 0)
    for sx in (44, 70, 95):
        for y in range(3, 26):
            cv.put(x0 + sx, y0 + y, PAINT_LO, 0)
    for hx in (49, 75):
        cv.rect(x0 + hx, y0 + 8, 4, 1, (200, 200, 204))
    # wheel arches: dark tyre wells (front axle 0.9 m from front, rear 3.5 m)
    for ax in (26, 102):
        for y in range(h):
            for x in range(w):
                d = math.hypot((x - ax) / 12, (y - 27) / 15)
                if d < 1:
                    cv.put(x0 + x, y0 + y, (16, 16, 18))
                elif d < 1.12:
                    cv.put(x0 + x, y0 + y, PAINT_LO, 0)
    # rocker + front/back light corners
    cv.rect(x0 + 2, y0 + 21, 4, 3, (210, 150, 60))      # front side marker
    cv.rect(x0 + w - 5, y0 + 20, 3, 4, (150, 30, 26))   # rear side marker

    def glass(tile, pillars):
        x0, y0, w, h = CAR[tile]
        for y in range(h):
            for x in range(w):
                t = y / h
                c = mix((92, 104, 116), (30, 36, 44), t)
                if (x - y * 1.4) % 37 < 4:          # diagonal reflection streak
                    c = mix(c, (150, 160, 168), 0.5)
                cv.put(x0 + x, y0 + y, c)
        for px in pillars:
            for y in range(h):
                for dx in range(-1, 2):
                    cv.put(x0 + px + dx, y0 + y, shade(PAINT, 0.85), 0)
        for x in range(w):
            cv.put(x0 + x, y0 + h - 1, (24, 24, 26))   # rubber seal
            cv.put(x0 + x, y0, (24, 24, 26))
    glass("glass_s", (1, 30, 62))
    glass("glass_f", ())
    glass("glass_r", ())

    # front: 64 x 24 = 1.8 m wide x 0.62 m high
    x0, y0, w, h = CAR["front"]
    cv.rect(x0, y0, w, h, shade(PAINT, 0.9), 0)
    cv.rect(x0 + 12, y0 + 6, 40, 9, (26, 26, 28))           # grille
    for gx in range(14, 52, 3):
        for y in range(7, 14):
            cv.put(x0 + gx, y0 + y, (120, 122, 126))
    for hx in (3, 51):                                      # square headlights
        cv.rect(x0 + hx, y0 + 5, 10, 9, (140, 140, 132))
        cv.rect(x0 + hx + 2, y0 + 7, 6, 5, (226, 222, 196))
    for hx in (3, 55):
        cv.rect(x0 + hx, y0 + 15, 6, 2, (214, 150, 58))     # indicators
    cv.rect(x0, y0 + 18, w, 5, (176, 178, 182))             # chrome bumper
    cv.rect(x0, y0 + 22, w, 2, (70, 70, 74))
    cv.rect(x0 + 24, y0 + 18, 16, 4, (210, 206, 190))       # plate
    for i in range(5):
        cv.put(x0 + 26 + i * 3, y0 + 20, (40, 40, 44))

    x0, y0, w, h = CAR["rear"]
    cv.rect(x0, y0, w, h, shade(PAINT, 0.88), 0)
    for hx in (2, 46):
        cv.rect(x0 + hx, y0 + 5, 16, 8, (120, 24, 22))       # tail lights
        cv.rect(x0 + hx + 1, y0 + 6, 14, 3, (190, 46, 38))
        cv.rect(x0 + hx + (11 if hx < 30 else 1), y0 + 10, 4, 2, (210, 206, 200))
    cv.rect(x0 + 22, y0 + 6, 20, 1, (190, 190, 194))        # boot lid chrome
    cv.rect(x0 + 22, y0 + 12, 20, 7, (210, 206, 190))       # plate
    for i in range(6):
        cv.put(x0 + 24 + i * 3, y0 + 15, (40, 40, 44))
    cv.rect(x0, y0 + 19, w, 4, (176, 178, 182))
    cv.rect(x0, y0 + 22, w, 2, (70, 70, 74))
    cv.rect(x0 + 8, y0 + 22, 3, 2, (30, 30, 30))            # exhaust

    x0, y0, w, h = CAR["paint"]
    for y in range(h):
        for x in range(w):
            c = shade(PAINT, 1.0 + 0.08 * (1 - y / h) + (rnd.random() - 0.5) * 0.04)
            cv.put(x0 + x, y0 + y, c, 0)

    x0, y0, w, h = CAR["tyre"]
    for y in range(h):
        for x in range(w):
            d = math.hypot(x - 15.5, y - 15.5) / 16
            if d > 1:
                c = (20, 20, 20)
            elif d > 0.62:
                c = (30, 30, 32) if (d * 40) % 4 > 1 else (22, 22, 24)
            elif d > 0.56:
                c = (60, 60, 62)
            else:
                c = mix((200, 202, 206), (110, 112, 116), (x + y) / 32)   # hubcap
                if 0.18 < d < 0.24:
                    c = (80, 80, 84)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = CAR["tread"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (36, 36, 38) if (y + (x // 4) * 2) % 4 < 2 else (20, 20, 22))
    cv.noise_rect(*CAR["under"], (22, 22, 24), 0.3, rnd)
    cv.noise_rect(*CAR["chrome"], (176, 178, 182), 0.1, rnd)
    x0, y0, w, h = CAR["bumper"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, mix((210, 212, 216), (70, 70, 74), y / h))
    paint_car_interior(cv, rnd)
    return cv


VINYL = (104, 66, 44)      # tan-brown vinyl, a late-70s favourite
VINYL_LO = (62, 38, 26)


def paint_car_interior(cv, rnd):
    """Seats, dash, door cards and trim, seen when a door swings open."""
    cv.noise_rect(*CAR["carpet"], (46, 34, 28), 0.25, rnd)
    cv.noise_rect(*CAR["cabin"], (78, 70, 60), 0.08, rnd)
    x0, y0, w, h = CAR["cabin"]
    for x in range(w):
        cv.put(x0 + x, y0 + h - 1, (40, 36, 32))
    # bench seat: piping round the edge, vertical tuck-and-roll pleats
    x0, y0, w, h = CAR["seat"]
    for y in range(h):
        for x in range(w):
            # padded vinyl: rounded (lit in the middle, falling off to the
            # edges), button tufts in a staggered grid, piping round the panel
            u, v = (x + 0.5) / w, (y + 0.5) / h
            c = shade(VINYL, 0.8 + 0.3 * math.sin(u * math.pi) * math.sin(v * math.pi) + (rnd.random() - 0.5) * 0.04)
            if (x % 8, y % 8) in ((4, 3), (0, 7)):
                c = shade(VINYL, 0.62)
            if y < 1 or y >= h - 1 or x < 1 or x >= w - 1:
                c = VINYL_LO
            cv.put(x0 + x, y0 + y, c)
    # dash: dark top pad, chrome-ringed dials, radio, glovebox
    x0, y0, w, h = CAR["dash"]
    cv.noise_rect(x0, y0, w, h, (44, 40, 38), 0.1, rnd)
    cv.rect(x0, y0, w, 5, (28, 26, 26))
    for dx in (5, 13):
        for y in range(8):
            for x in range(8):
                d = math.hypot(x - 3.5, y - 3.5)
                if d < 4:
                    cv.put(x0 + dx + x, y0 + 7 + y, (150, 152, 156) if d > 3 else (20, 22, 22))
        cv.put(x0 + dx + 4, y0 + 9, (220, 120, 60))
        cv.put(x0 + dx + 4, y0 + 10, (220, 120, 60))
    cv.rect(x0 + 22, y0 + 9, 8, 4, (24, 24, 26))       # radio
    cv.rect(x0 + 23, y0 + 10, 5, 1, (200, 160, 80))
    cv.rect(x0 + 2, y0 + 17, w - 4, 1, (90, 92, 96))    # trim strip
    # door card: body-colour top rail (tinted), vinyl panel, armrest, handle, crank
    x0, y0, w, h = CAR["door_in"]
    for y in range(h):
        for x in range(w):
            if y < 4:
                cv.put(x0 + x, y0 + y, shade(PAINT, 0.8), 0)
            else:
                c = shade(VINYL, 0.95 + (rnd.random() - 0.5) * 0.06)
                if y in (4, h - 1) or (y - 4) % 7 == 0:
                    c = VINYL_LO
                cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 10, y0 + 11, 26, 3, VINYL_LO)           # armrest
    cv.rect(x0 + 10, y0 + 10, 26, 1, shade(VINYL, 1.15))
    cv.rect(x0 + 4, y0 + 7, 4, 2, (190, 192, 196))       # chrome handle
    cv.rect(x0 + 38, y0 + 15, 5, 1, (170, 172, 176))     # window crank
    cv.put(x0 + 42, y0 + 16, (170, 172, 176))
    # steering wheel: dark rim and spokes, chrome hub (the octagon is cut by geometry)
    x0, y0, w, h = CAR["steering"]
    for y in range(h):
        for x in range(w):
            d = math.hypot(x - 7.5, y - 7.5) / 8
            c = (30, 30, 32) if d > 0.72 else (40, 40, 42)
            if d < 0.25:
                c = (170, 172, 176)
            elif d <= 0.72 and (abs(x - 7.5) < 1 or (y > 7 and abs(y - 7.5) < 1)):
                c = (26, 26, 28)
            cv.put(x0 + x, y0 + y, c)


# ===================================================================== building
BRICK = (150, 150, 150)   # neutral brick, tinted per building in game
MORTAR = (118, 114, 108)
STONE = (150, 144, 128)
STONE_LO = (104, 100, 90)


def paint_building():
    cv = Canvas(BUILDING_SIZE)
    rnd = random.Random(3)

    def brick_tile(x0, y0, w, h):
        """Running-bond brick, 4 px courses. Alpha 0 = tintable."""
        for y in range(h):
            course = y // 4
            for x in range(w):
                bx = (x + (4 if course % 2 else 0)) % 8
                if y % 4 == 3 or bx == 7:
                    cv.put(x0 + x, y0 + y, shade(MORTAR, 0.95 + rnd.random() * 0.1))
                    continue
                else:
                    seed = (course * 131 + (x + (4 if course % 2 else 0)) // 8 * 17) % 97
                    c = shade(BRICK, 0.86 + (seed % 9) * 0.035)
                    if y % 4 == 0:
                        c = shade(c, 1.06)
                c = shade(c, 0.96 + rnd.random() * 0.08)
                cv.put(x0 + x, y0 + y, c, 0)

    def window(x0, y0, kind):
        # opening 24 x 34 at (20, 14) inside a 64x64 bay
        wx, wy, ww, wh = x0 + 20, y0 + 12, 24, 36
        cv.rect(wx - 2, wy - 4, ww + 4, 4, STONE)               # lintel
        cv.rect(wx - 2, wy - 1, ww + 4, 1, STONE_LO)
        cv.rect(wx - 3, wy + wh, ww + 6, 3, STONE)              # sill
        cv.rect(wx - 3, wy + wh + 3, ww + 6, 1, (70, 66, 60))
        for y in range(wh):
            for x in range(ww):
                c = mix((70, 80, 90), (26, 30, 36), y / wh)
                if kind == "lit":
                    c = mix((222, 176, 104), (168, 118, 60), y / wh)
                if (x - y) % 23 < 3 and kind != "lit":
                    c = mix(c, (130, 140, 148), 0.4)
                cv.put(wx + x, wy + y, c)
        if kind == "lit":   # drawn blind with a silhouette of a lampshade
            for y in range(wh):
                for x in range(ww):
                    if math.hypot((x - 17) / 4, (y - 22) / 3) < 1 or (16 <= x <= 17 and 24 < y < 33):
                        cv.put(wx + x, wy + y, (120, 72, 36))
        if kind == "shade":
            cv.rect(wx, wy, ww, wh // 2, (178, 166, 132))
            cv.rect(wx, wy + wh // 2 - 1, ww, 1, (110, 100, 80))
        # sash frame
        frame = (204, 200, 186)
        cv.rect(wx, wy, ww, 1, frame)
        cv.rect(wx, wy + wh - 1, ww, 1, frame)
        cv.rect(wx, wy, 1, wh, frame)
        cv.rect(wx + ww - 1, wy, 1, wh, frame)
        cv.rect(wx, wy + wh // 2, ww, 2, frame)
        cv.rect(wx + ww // 2, wy, 1, wh, frame)
        # soot streak under the sill
        for y in range(wy + wh + 4, y0 + 64):
            for x in range(wx, wx + ww):
                if rnd.random() < 0.5 - (y - wy - wh) * 0.04:
                    r, g, b, a = cv.get(x, y)
                    cv.put(x, y, shade((r, g, b), 0.85), a)

    for name, kind in (("win", "dark"), ("win_lit", "lit"), ("win_shade", "shade")):
        x0, y0, _, _ = BUILDING[name]
        brick_tile(x0, y0, 64, 64)
        window(x0, y0, kind)
    brick_tile(*BUILDING["brick"])
    # a faded painted ad ghost on the plain brick
    x0, y0, _, _ = BUILDING["brick"]
    for y in range(20, 40):
        for x in range(6, 58):
            r, g, b, a = cv.get(x0 + x, y0 + y)
            cv.put(x0 + x, y0 + y, mix((r, g, b), (190, 184, 160), 0.18), a)

    # ---- ground floor (shop front). Painted wood/iron frame: fixed colour.
    FRAME = (52, 58, 54)
    x0, y0, _, _ = BUILDING["shop"]
    cv.rect(x0, y0, 64, 64, FRAME)
    for y in range(14, 54):
        for x in range(4, 60):
            c = mix((84, 92, 96), (34, 38, 42), (y - 14) / 40)
            if (x - y) % 29 < 4:
                c = mix(c, (150, 156, 160), 0.35)
            if y > 40 and 10 < x < 54 and rnd.random() < 0.12:
                c = (130, 110, 70)    # goods on the display shelf
            cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 31, y0 + 14, 2, 40, FRAME)
    cv.rect(x0, y0 + 54, 64, 10, (70, 74, 70))      # kick plate
    cv.rect(x0 + 2, y0 + 56, 60, 6, (60, 64, 60))
    cv.rect(x0, y0, 64, 12, (40, 44, 42))           # sign band (letters on "sign" tile)
    x0, y0, _, _ = BUILDING["shop_door"]
    cv.rect(x0, y0, 64, 64, FRAME)
    cv.rect(x0 + 4, y0 + 14, 56, 12, (70, 80, 86))  # transom
    cv.rect(x0 + 18, y0 + 28, 28, 36, (44, 50, 46)) # door
    cv.rect(x0 + 21, y0 + 31, 22, 20, (90, 98, 102))
    cv.rect(x0 + 40, y0 + 46, 2, 4, (200, 180, 110))  # handle
    cv.rect(x0 + 4, y0 + 28, 12, 26, (60, 70, 76))
    cv.rect(x0 + 48, y0 + 28, 12, 26, (60, 70, 76))
    cv.rect(x0, y0, 64, 12, (40, 44, 42))
    x0, y0, _, _ = BUILDING["entry"]
    brick_tile(x0, y0, 64, 64)
    cv.rect(x0 + 16, y0 + 6, 32, 6, STONE)          # pediment
    cv.rect(x0 + 18, y0 + 12, 28, 44, (66, 46, 34)) # door
    cv.rect(x0 + 20, y0 + 14, 24, 8, (210, 180, 110))  # fanlight, lit
    for x in range(21, 44, 4):
        cv.rect(x0 + x, y0 + 14, 1, 8, (66, 46, 34))
    for panel in ((21, 25), (33, 25), (21, 40), (33, 40)):
        cv.rect(x0 + panel[0], y0 + panel[1], 10, 12, (54, 38, 28))
    cv.rect(x0 + 12, y0 + 56, 40, 4, STONE)          # stoop steps
    cv.rect(x0 + 10, y0 + 60, 44, 4, STONE_LO)
    x0, y0, _, _ = BUILDING["side_low"]
    brick_tile(x0, y0, 64, 64)
    cv.rect(x0 + 22, y0 + 18, 20, 16, (28, 30, 34))
    for x in range(24, 42, 4):
        cv.rect(x0 + x, y0 + 18, 1, 16, (80, 80, 84))   # bars
    cv.rect(x0 + 20, y0 + 34, 24, 3, STONE)

    # ---- bands and roof
    def band(name, base, lo, dentils):
        x0, y0, w, h = BUILDING[name]
        for y in range(h):
            for x in range(w):
                c = shade(base, 1.08 - 0.4 * y / h) if y > 2 else shade(base, 1.15)
                if dentils and 8 <= y < 12 and x % 6 < 3:
                    c = lo
                cv.put(x0 + x, y0 + y, shade(c, 0.96 + rnd.random() * 0.08))
    band("cornice", STONE, STONE_LO, True)
    band("belt", STONE, STONE_LO, False)
    band("plinth", (110, 106, 100), (80, 78, 74), False)
    band("cap", (140, 136, 128), STONE_LO, False)

    x0, y0, w, h = BUILDING["awning"]
    for y in range(h):
        for x in range(w):
            c = (122, 40, 36) if (x // 8) % 2 == 0 else (196, 184, 160)
            c = shade(c, 1.0 - 0.35 * y / h)
            if y > h - 5:                           # scalloped valance
                if math.hypot((x % 8) - 3.5, y - (h - 5)) > 4:
                    c = shade(c, 0.4)
            cv.put(x0 + x, y0 + y, c)
    # sign: cream letters on a dark board. 5x7 font, original words.
    x0, y0, w, h = BUILDING["sign"]
    cv.rect(x0, y0, w, h, (36, 40, 38))
    cv.rect(x0 + 1, y0 + 1, w - 2, 1, (150, 120, 60))
    cv.rect(x0 + 1, y0 + h - 2, w - 2, 1, (150, 120, 60))
    FONT = {
        "D": ["1110", "1001", "1001", "1001", "1001", "1001", "1110"],
        "E": ["1111", "1000", "1000", "1110", "1000", "1000", "1111"],
        "L": ["1000", "1000", "1000", "1000", "1000", "1000", "1111"],
        "I": ["111", "010", "010", "010", "010", "010", "111"],
        "A": ["0110", "1001", "1001", "1111", "1001", "1001", "1001"],
        "N": ["1001", "1101", "1101", "1011", "1011", "1001", "1001"],
        "O": ["0110", "1001", "1001", "1001", "1001", "1001", "0110"],
        "S": ["0111", "1000", "1000", "0110", "0001", "0001", "1110"],
        "'": ["1", "1", "0", "0", "0", "0", "0"],
        " ": ["00", "00", "00", "00", "00", "00", "00"],
    }

    def text(s, tx, ty, col, scale=2):
        for ch in s:
            g = FONT[ch]
            for gy, row in enumerate(g):
                for gx, bit in enumerate(row):
                    if bit == "1":
                        cv.rect(tx + gx * scale, ty + gy * scale, scale, scale, col)
            tx += (len(g[0]) + 1) * scale
    text("DELI", x0 + 6, y0 + 4, (226, 210, 160), 3)

    x0, y0, w, h = BUILDING["tank"]
    for y in range(h):
        for x in range(w):
            c = (98, 76, 56) if x % 4 else (60, 46, 34)
            if y in (6, 7, 22, 23):
                c = (54, 54, 56)                    # iron hoops
            cv.put(x0 + x, y0 + y, shade(c, 0.9 + 0.2 * rnd.random() - 0.15 * y / h))
    x0, y0, w, h = BUILDING["tank_roof"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((70, 62, 54), 0.85 + 0.3 * rnd.random()))
    cv.noise_rect(*BUILDING["roof"], (64, 62, 60), 0.35, rnd)
    x0, y0, w, h = BUILDING["roof"]
    for _ in range(40):  # tar patches
        px_, py_ = rnd.randrange(w), rnd.randrange(h)
        for yy in range(3):
            for xx in range(rnd.randint(3, 9)):
                if px_ + xx < w and py_ + yy < h:
                    cv.put(x0 + px_ + xx, y0 + py_ + yy, (38, 38, 40))

    # fire escape railing, cut-out: top rail, balusters, landing slats
    x0, y0, w, h = BUILDING["escape"]
    cv.rect(x0, y0, w, h, (30, 32, 34), 0)
    IRON = (40, 42, 44)
    IRON_HI = (84, 86, 88)
    for x in range(w):
        for y in (2, 3, 30):
            cv.put(x0 + x, y0 + y, IRON_HI if y == 2 else IRON)
        for y in range(58, 64):                     # landing edge
            cv.put(x0 + x, y0 + y, IRON if y % 2 else IRON_HI)
    for x in range(0, w, 5):
        for y in range(2, 58):
            cv.put(x0 + x, y0 + y, IRON)
    cv.noise_rect(*BUILDING["steel"], (46, 48, 50), 0.4, rnd)
    x0, y0, w, h = BUILDING["roof_door"]
    cv.rect(x0, y0, w, h, (120, 112, 100))
    cv.rect(x0 + 8, y0 + 6, 16, 26, (70, 64, 56))
    cv.rect(x0 + 20, y0 + 18, 2, 2, (40, 40, 40))
    cv.noise_rect(*BUILDING["duct"], (140, 142, 144), 0.2, rnd)
    return cv


# ================================================================== residential
STUCCO = (150, 150, 150)   # neutral, tinted per building in game


GLYPHS = {
    "0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"], "3": ["111", "001", "011", "001", "111"],
    "4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "111", "001", "111"],
    "$": ["011", "110", "010", "011", "110"], ".": ["0", "0", "0", "0", "1"],
    "T": ["111", "010", "010", "010", "010"], "O": ["111", "101", "101", "101", "111"],
    "A": ["010", "101", "111", "101", "101"], "S": ["011", "100", "010", "001", "110"],
    "C": ["011", "100", "100", "100", "011"], "F": ["111", "100", "110", "100", "100"],
    "E": ["111", "100", "110", "100", "111"], "D": ["110", "101", "101", "101", "110"],
    "L": ["100", "100", "100", "100", "111"], "I": ["111", "010", "010", "010", "111"],
    "M": ["101", "111", "111", "101", "101"], "N": ["101", "111", "111", "111", "101"],
    "U": ["101", "101", "101", "101", "111"], " ": ["0", "0", "0", "0", "0"],
}


def glyph_text(cv, s, x, y, col, scale=1):
    for ch in s:
        g = GLYPHS[ch]
        for gy, row in enumerate(g):
            for gx, bit in enumerate(row):
                if bit == "1":
                    cv.rect(x + gx * scale, y + gy * scale, scale, scale, col)
        x += (len(g[0]) + 1) * scale
    return x


def paint_residential():
    cv = Canvas(RESIDENTIAL_SIZE)
    rnd = random.Random(61)

    def stucco(x0, y0, w, h):
        n = [[rnd.random() for _ in range(w // 4 + 2)] for _ in range(h // 4 + 2)]
        for y in range(h):
            for x in range(w):
                f = 0.95 + 0.06 * n[y // 4][x // 4] + (rnd.random() - 0.5) * 0.05
                cv.put(x0 + x, y0 + y, shade(STUCCO, f), 0)
        # rain streaks under where sills would be
        for _ in range(6):
            sx = rnd.randrange(w)
            for y in range(rnd.randrange(h // 2), h):
                if rnd.random() < 0.7:
                    r, g, b, a = cv.get(x0 + sx, y0 + y)
                    cv.put(x0 + sx, y0 + y, shade((r, g, b), 0.9), a)

    ALU = (176, 178, 176)

    def glass(x0, y0, w, h, lit):
        for y in range(h):
            for x in range(w):
                c = mix((80, 90, 100), (30, 34, 40), y / h)
                if lit:
                    c = mix((214, 184, 120), (160, 120, 70), y / h)
                elif (x - y) % 19 < 3:
                    c = mix(c, (140, 150, 156), 0.4)
                cv.put(x0 + x, y0 + y, c)

    def window(x0, y0, kind):
        wx, wy, ww, wh = x0 + 12, y0 + 16, 40, 28
        glass(wx, wy, ww, wh, kind == "lit")
        if kind == "shutter":
            for y in range(wh * 6 // 10):
                cv.rect(wx, wy + y, ww, 1, (196, 192, 180) if y % 2 else (168, 164, 154))
        cv.rect(wx, wy, ww, 1, ALU)
        cv.rect(wx, wy + wh - 1, ww, 1, ALU)
        cv.rect(wx, wy, 1, wh, ALU)
        cv.rect(wx + ww - 1, wy, 1, wh, ALU)
        cv.rect(wx + ww // 2, wy, 1, wh, ALU)
        cv.rect(wx - 2, wy + wh, ww + 4, 3, (186, 184, 176))     # sill
        cv.rect(wx - 2, wy + wh + 3, ww + 4, 1, (96, 94, 90))

    for name, kind in (("win", "dark"), ("win_lit", "lit"), ("win_shutter", "shutter")):
        x0, y0, _, _ = RESIDENTIAL[name]
        stucco(x0, y0, 64, 64)
        window(x0, y0, kind)
    stucco(*RESIDENTIAL["plain"])

    for name, lit in (("balc_door", False), ("balc_door_lit", True)):
        x0, y0, _, _ = RESIDENTIAL[name]
        stucco(x0, y0, 64, 64)
        dx, dy, dw, dh = x0 + 10, y0 + 8, 44, 56
        glass(dx, dy, dw, dh, lit)
        if lit:   # curtain drawn on one side
            for y in range(dh):
                for x in range(16):
                    cv.put(dx + x, dy + y, (172, 150, 120) if (x // 3) % 2 else (150, 128, 100))
        for fx in (0, dw // 2, dw - 1):
            cv.rect(dx + fx, dy, 1, dh, ALU)
        cv.rect(dx, dy, dw, 1, ALU)

    # lobby: granite cladding, glass double door, steel canopy edge, street number
    x0, y0, _, _ = RESIDENTIAL["lobby"]
    for y in range(64):
        for x in range(64):
            cv.put(x0 + x, y0 + y, shade((70, 68, 70), 0.9 + rnd.random() * 0.2))
    glass(x0 + 14, y0 + 16, 36, 48, True)
    for fx in (14, 31, 32, 49):
        cv.rect(x0 + fx, y0 + 16, 1, 48, (40, 40, 42))
    cv.rect(x0 + 14, y0 + 16, 36, 1, (40, 40, 42))
    cv.rect(x0 + 6, y0 + 8, 52, 5, (52, 54, 56))                 # canopy edge
    cv.rect(x0 + 6, y0 + 13, 52, 1, (24, 24, 26))
    cv.rect(x0 + 1, y0 + 22, 13, 9, (40, 40, 42))                # number plate beside the door
    glyph_text(cv, "214", x0 + 2, y0 + 24, (210, 200, 160))

    x0, y0, _, _ = RESIDENTIAL["ground_win"]
    for y in range(64):
        for x in range(64):
            c = shade((74, 72, 74), 0.9 + rnd.random() * 0.2)
            if y % 21 == 0 or x % 32 == 0:
                c = (50, 50, 52)
            cv.put(x0 + x, y0 + y, c)
    glass(x0 + 16, y0 + 18, 32, 22, False)
    for bx in range(18, 48, 5):
        cv.rect(x0 + bx, y0 + 18, 1, 22, (110, 110, 114))

    # railing (cut-out): top rail, glass-free steel bars, bottom rail
    x0, y0, w, h = RESIDENTIAL["rail"]
    cv.rect(x0, y0, w, h, (40, 40, 40), 0)
    for x in range(w):
        for y in (1, 2, h - 2):
            cv.put(x0 + x, y0 + y, (150, 152, 154) if y == 1 else (90, 92, 94))
    for x in range(0, w, 4):
        for y in range(2, h - 1):
            cv.put(x0 + x, y0 + y, (96, 98, 100))

    def band(name, base, f0=1.1, f1=0.75):
        x0, y0, w, h = RESIDENTIAL[name]
        for y in range(h):
            for x in range(w):
                cv.put(x0 + x, y0 + y, shade(base, (f0 + (f1 - f0) * y / h) * (0.96 + rnd.random() * 0.08)))
    band("slab", (176, 174, 168))
    band("band", (164, 160, 152))
    band("cap", (170, 168, 162))
    cv.noise_rect(*RESIDENTIAL["cladding"], (70, 68, 70), 0.25, rnd)
    x0, y0, w, h = RESIDENTIAL["cladding"]
    for x in range(w):
        cv.put(x0 + x, y0, (110, 108, 108))
    cv.noise_rect(*RESIDENTIAL["slab_under"], (150, 148, 142), 0.12, rnd)
    cv.noise_rect(*RESIDENTIAL["roof"], (86, 86, 84), 0.3, rnd)
    cv.noise_rect(*RESIDENTIAL["steel"], (60, 62, 64), 0.3, rnd)

    x0, y0, _, _ = RESIDENTIAL["ac"]
    cv.rect(x0, y0, 32, 32, (196, 194, 186))
    for y in range(6, 26, 3):
        cv.rect(x0 + 4, y0 + y, 24, 1, (120, 120, 116))
    cv.rect(x0 + 2, y0 + 28, 28, 2, (110, 104, 90))               # rust drip
    x0, y0, _, _ = RESIDENTIAL["ac_side"]
    cv.rect(x0, y0, 32, 32, (176, 174, 166))
    for y in range(4, 28, 2):
        for x in range(4, 28, 2):
            cv.put(x0 + x, y0 + y, (90, 90, 88))

    x0, y0, _, _ = RESIDENTIAL["hut"]
    stucco(x0, y0, 64, 64)
    cv.rect(x0 + 20, y0 + 16, 24, 48, (70, 74, 78))
    cv.rect(x0 + 22, y0 + 18, 20, 44, (84, 88, 92))
    cv.rect(x0 + 38, y0 + 40, 2, 3, (190, 190, 190))
    return cv


# ======================================================================== deli
def paint_deli():
    cv = Canvas(DELI_SIZE)
    rnd = random.Random(71)
    x0, y0, w, h = DELI["floor"]
    for y in range(h):
        for x in range(w):
            black = ((x // 8) + (y // 8)) % 2 == 0
            c = (40, 40, 42) if black else (196, 192, 180)
            if x % 8 == 7 or y % 8 == 7:
                c = (110, 108, 100)
            cv.put(x0 + x, y0 + y, shade(c, 0.93 + rnd.random() * 0.1))
    cv.noise_rect(*DELI["wall"], (196, 184, 152), 0.08, rnd)
    x0, y0, w, h = DELI["wainscot"]
    for y in range(h):
        for x in range(w):
            c = (64, 104, 84) if (x % 8 != 7 and y % 8 != 7) else (170, 170, 156)
            if x % 8 < 2 and y % 8 < 2:
                c = shade(c, 1.25)       # glaze highlight
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = DELI["trim"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((84, 56, 36), 1.15 - 0.4 * y / h))
    x0, y0, w, h = DELI["ceiling"]
    for y in range(h):
        for x in range(w):
            d = math.hypot((x % 16) - 7.5, (y % 16) - 7.5)
            c = (176, 172, 160) if d < 4 or 6 < d < 7 else (150, 146, 136)
            cv.put(x0 + x, y0 + y, c)
    # counter front: wood base, glass pastry case on top
    x0, y0, w, h = DELI["counter"]
    for y in range(h):
        for x in range(w):
            if y < 14:
                c = mix((70, 80, 84), (40, 44, 48), y / 14)          # glass case
            else:
                c = (102, 66, 40) if (x // 16 + (1 if y > 23 else 0)) % 2 else (92, 58, 36)
                if x % 16 == 0 or y in (14, 23, 31):
                    c = (60, 38, 24)
            cv.put(x0 + x, y0 + y, c)
    for i in range(10):                                         # pastries and bread
        px, py = 3 + i * 6, 7 + (i % 2)
        cv.rect(x0 + px, y0 + py, 4, 3, (196, 150, 84) if i % 3 else (170, 110, 60))
        cv.rect(x0 + px, y0 + py, 4, 1, (220, 186, 120))
    cv.rect(x0, y0 + 12, w, 2, (180, 182, 184))                 # chrome shelf edge
    x0, y0, w, h = DELI["counter_top"]
    for y in range(h):
        for x in range(w):
            c = (206, 204, 196)
            if (x + y * 2) % 13 == 0 or rnd.random() < 0.06:
                c = (160, 158, 154)                             # marble veins
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = DELI["wood"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((104, 70, 44), 0.85 + 0.25 * math.sin(x * 0.7 + y * 0.1) ** 2))
    # shelves with goods
    x0, y0, w, h = DELI["shelf"]
    cv.rect(x0, y0, w, h, (60, 42, 28))
    for row in range(3):
        sy = y0 + 2 + row * 10
        cv.rect(x0, sy + 8, w, 2, (110, 76, 48))
        x = 2
        while x < w - 4:
            kind = rnd.randrange(4)
            col = [(170, 40, 36), (210, 190, 120), (60, 110, 70), (200, 140, 60)][kind]
            hgt = [6, 5, 7, 4][kind]
            wid = [3, 4, 2, 6][kind]
            cv.rect(x0 + x, sy + 8 - hgt, wid, hgt, col)
            cv.rect(x0 + x, sy + 8 - hgt, wid, 1, shade(col, 1.3))
            x += wid + 1
    # chalk menu board
    x0, y0, w, h = DELI["menu"]
    cv.rect(x0, y0, w, h, (96, 64, 40))
    cv.rect(x0 + 2, y0 + 2, w - 4, h - 4, (34, 40, 36))
    chalk = (226, 224, 210)
    glyph_text(cv, "MENU", x0 + 22, y0 + 4, (230, 200, 120))
    glyph_text(cv, "TOAST", x0 + 6, y0 + 13, chalk)
    glyph_text(cv, "$2", x0 + 48, y0 + 13, chalk)
    glyph_text(cv, "COFFEE", x0 + 6, y0 + 21, chalk)
    glyph_text(cv, "$1", x0 + 48, y0 + 21, chalk)
    # espresso machine
    x0, y0, w, h = DELI["coffee"]
    cv.rect(x0, y0, w, h, (176, 178, 182))
    cv.rect(x0 + 2, y0 + 4, 28, 10, (150, 40, 34))
    cv.rect(x0 + 6, y0 + 16, 4, 6, (40, 40, 42))
    cv.rect(x0 + 22, y0 + 16, 4, 6, (40, 40, 42))
    cv.rect(x0 + 5, y0 + 24, 6, 4, (230, 226, 216))             # cups
    cv.rect(x0 + 21, y0 + 24, 6, 4, (230, 226, 216))
    cv.rect(x0 + 13, y0 + 8, 6, 3, (230, 210, 120))
    # drinks cooler
    x0, y0, w, h = DELI["cooler"]
    cv.rect(x0, y0, w, h, (200, 200, 204))
    for row in range(4):
        for i in range(6):
            col = [(170, 40, 40), (60, 120, 180), (230, 200, 70), (70, 150, 80)][(row + i) % 4]
            cv.rect(x0 + 3 + i * 4, y0 + 4 + row * 7, 3, 5, col)
    for x in range(w):
        if (x * 3) % 11 < 2:
            for y in range(h):
                r, g, b, a = cv.get(x0 + x, y0 + y)
                cv.put(x0 + x, y0 + y, mix((r, g, b), (230, 240, 245), 0.3))
    cv.noise_rect(*DELI["table"], (190, 186, 172), 0.08, rnd)
    cv.noise_rect(*DELI["chrome"], (180, 182, 186), 0.12, rnd)
    cv.noise_rect(*DELI["vinyl"], (150, 36, 32), 0.15, rnd)
    cv.rect(*DELI["lamp"], (250, 226, 160))
    cv.noise_rect(*DELI["frame"], (52, 58, 54), 0.15, rnd)
    x0, y0, w, h = DELI["window_in"]
    for y in range(h):
        for x in range(w):
            c = mix((176, 178, 180), (130, 132, 134), y / h)
            if x % 24 in (0, 23) or y in (0, h - 1):
                c = (52, 58, 54)
            cv.put(x0 + x, y0 + y, c)
    glyph_text(cv, "DELI", x0 + 4, y0 + 5, (60, 64, 60))        # sign letters seen backwards would be fussy; keep it simple
    return cv


# ==================================================================== apartment
def paint_apartment():
    cv = Canvas(APARTMENT_SIZE)
    rnd = random.Random(1103)
    T = APARTMENT

    # worn floorboards: 4 boards across the tile, staggered joints, dark gaps
    x0, y0, w, h = T["floor_wood"]
    for x in range(w):
        board = x // 8
        base = [(118, 84, 56), (108, 76, 50), (124, 90, 60), (102, 72, 48)][board % 4]
        joint = (board * 13 + 5) % h
        for y in range(h):
            c = shade(base, 0.9 + 0.2 * math.sin(y * 0.45 + board * 2.1) ** 2 + (rnd.random() - 0.5) * 0.08)
            if x % 8 == 7 or y == joint:
                c = (54, 38, 26)
            if 2 < x % 8 < 5 and (y + board * 5) % 16 < 5:
                c = shade(c, 1.12)          # scuffed where people walk
            cv.put(x0 + x, y0 + y, c)

    # kitchen floor: big pale stone tiles, two by two per texture
    x0, y0, w, h = T["floor_stone"]
    for y in range(h):
        for x in range(w):
            c = (184, 182, 176) if x % 16 == 15 or y % 16 == 15 else (214, 211, 204)
            cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.05))

    cv.noise_rect(*T["ceiling"], (182, 178, 166), 0.06, rnd)

    # plaster walls: faded green-grey, a little uneven; yellowed in the kitchen
    for tile, base in (("wall", (150, 158, 142)),):
        x0, y0, w, h = T[tile]
        for y in range(h):
            for x in range(w):
                f = 0.95 + 0.05 * math.sin(x * 0.3 + y * 0.17) + (rnd.random() - 0.5) * 0.05
                cv.put(x0 + x, y0 + y, shade(base, f))

    x0, y0, w, h = T["skirting"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((70, 52, 38), 1.2 if y == 0 else 0.95))
    cv.noise_rect(*T["frame"], (196, 190, 172), 0.06, rnd)

    # front door: dark green panels, brass knob, peephole, chain
    def door(tile, base, peephole):
        x0, y0, w, h = T[tile]
        cv.rect(x0, y0, w, h, base)
        for (px, py, pw, ph) in ((2, 2, 12, 12), (2, 17, 12, 13)):
            cv.rect(x0 + px, y0 + py, pw, ph, shade(base, 0.82))
            cv.rect(x0 + px, y0 + py, pw, 1, shade(base, 1.2))
            cv.rect(x0 + px, y0 + py, 1, ph, shade(base, 1.15))
        cv.rect(x0 + 12, y0 + 15, 2, 2, (200, 168, 80))             # knob
        if peephole:
            cv.put(x0 + 7, y0 + 7, (30, 30, 30))
            cv.put(x0 + 8, y0 + 7, (30, 30, 30))
            for i in range(4):
                cv.put(x0 + 10 + i // 2, y0 + 11 + i, (170, 170, 164))   # chain
    door("door", (56, 72, 60), True)
    door("door_bath", (184, 180, 166), False)

    # white handleless kitchen front: one door, grip channel along the top, plinth
    x0, y0, w, h = T["cabinet"]
    for y in range(h):
        for x in range(w):
            c = shade((216, 216, 214), 0.97 + rnd.random() * 0.04)
            if x == 0 or x == w - 1:
                c = (176, 176, 176)                                  # gap to the next front
            if y in (1, 2):
                c = (126, 128, 130)                                  # grip channel
            if y == h - 1:
                c = (150, 150, 150)                                  # recessed plinth
            cv.put(x0 + x, y0 + y, c)
    cv.noise_rect(*T["counter_top"], (232, 232, 228), 0.04, rnd)
    cv.noise_rect(*T["counter_edge"], (138, 140, 142), 0.06, rnd)
    x0, y0, w, h = T["hob"]
    for y in range(h):
        for x in range(w):
            c = (26, 26, 28)
            for cx, cy, r in ((4.5, 4.5, 3), (11, 4.5, 3), (4.5, 11, 3), (11, 11, 3)):
                if abs(math.hypot(x - cx, y - cy) - r) < 0.5:
                    c = (60, 60, 64)
            if x + y == 3:
                c = (90, 92, 96)                                     # glass glint
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["oven"]
    cv.rect(x0, y0, w, h, (34, 36, 38))
    cv.rect(x0 + 1, y0 + 4, w - 2, h - 5, (20, 20, 22))             # door glass
    cv.rect(x0 + 2, y0 + 2, w - 4, 1, (150, 152, 154))              # handle
    cv.rect(x0 + 6, y0 + 1, 4, 1, (90, 200, 140))                   # clock display
    cv.rect(*T["frame_black"], (30, 30, 32))
    x0, y0, w, h = T["frame_black"]
    cv.rect(x0, y0, w, 1, (52, 52, 56))
    x0, y0, w, h = T["sink_black"]
    cv.rect(x0, y0, w, h, (150, 150, 148))
    cv.rect(x0 + 1, y0 + 1, w - 2, h - 2, (36, 36, 38))
    cv.rect(x0 + 7, y0 + 7, 2, 2, (70, 70, 72))
    x0, y0, w, h = T["downlight"]
    for y in range(h):
        for x in range(w):
            d = math.hypot(x - 7.5, y - 7.5)
            c = (182, 178, 166) if d > 6 else ((200, 200, 198) if d > 4.5 else (255, 250, 236))
            cv.put(x0 + x, y0 + y, c)
    # white marble: soft grey veins wandering across
    x0, y0, w, h = T["marble"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((228, 228, 224), 0.98 + rnd.random() * 0.03))
    vr = random.Random(9)
    for v in range(2):
        x, y = vr.uniform(0, w), 0.0
        while y < h:
            px = int(x) % w
            cv.put(x0 + px, y0 + int(y), (196, 196, 194) if v else (182, 182, 180))
            x += vr.uniform(-0.6, 1.4)
            y += vr.uniform(0.4, 0.9)
    cv.noise_rect(*T["steel"], (166, 170, 172), 0.12, rnd)

    x0, y0, w, h = T["sink"]
    cv.rect(x0, y0, w, h, (166, 170, 172))
    cv.rect(x0 + 2, y0 + 2, 12, 12, (112, 116, 118))
    cv.rect(x0 + 7, y0 + 7, 2, 2, (40, 40, 40))
    cv.noise_rect(*T["porcelain"], (226, 226, 220), 0.05, rnd)

    # moving box: cardboard, tape down the middle, "FILES" in marker, arrows
    x0, y0, w, h = T["box_side"]
    for y in range(h):
        for x in range(w):
            c = shade((170, 126, 78), 0.92 + (rnd.random() - 0.5) * 0.08 + (0.06 if y % 6 == 0 else 0))
            cv.put(x0 + x, y0 + y, c)
    cv.rect(x0, y0, w, 3, (196, 170, 120))                           # tape over the top edge
    cv.rect(x0, y0 + h - 2, w, 2, shade((170, 126, 78), 0.75))
    glyph_text(cv, "FILES", x0 + 2, y0 + 10, (40, 34, 30))
    for ax in (x0 + 4, x0 + 24):                                      # this-way-up arrows
        cv.rect(ax + 1, y0 + 21, 1, 6, (40, 34, 30))
        cv.rect(ax, y0 + 22, 3, 1, (40, 34, 30))
    x0, y0, w, h = T["box_top"]
    for y in range(h):
        for x in range(w):
            c = shade((176, 132, 82), 0.92 + (rnd.random() - 0.5) * 0.08)
            if y == 15 or y == 16:
                c = (110, 78, 46)                                     # flap seam
            if 13 <= y <= 18:
                c = mix(c, (210, 186, 136), 0.75)                     # tape
            cv.put(x0 + x, y0 + y, c)

    x0, y0, w, h = T["mirror"]
    for y in range(h):
        for x in range(w):
            c = mix((150, 166, 170), (96, 108, 114), y / h)
            if (x + y) % 9 == 0 and y < 9:
                c = (196, 210, 212)
            if x in (0, w - 1) or y in (0, h - 1):
                c = (170, 170, 172)
            cv.put(x0 + x, y0 + y, c)

    def hexes(tile, period, base, grout, speckle):
        """Hex-ish Voronoi tiles on a lattice that wraps with the texture."""
        x0, y0, w, h = T[tile]
        cells = []
        for j in range(h // period):
            for i in range(w // period):
                cells.append((i * period + (period // 2 if j % 2 else 0), j * period))
        for y in range(h):
            for x in range(w):
                ds = sorted(min(math.hypot((x - cx + dx) , (y - cy + dy))
                                for dx in (-w, 0, w) for dy in (-h, 0, h)) for cx, cy in cells)
                c = grout if ds[1] - ds[0] < 1.0 else base
                if c is base and rnd.random() < speckle:
                    c = shade((150, 150, 148), 0.8 + rnd.random() * 0.4)    # terrazzo chips
                cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.05))

    hexes("terrazzo", 16, (226, 226, 222), (186, 186, 182), 0.06)
    hexes("shower_floor", 4, (232, 232, 228), (176, 176, 172), 0.0)
    x0, y0, w, h = T["shower_floor"]
    cv.rect(x0 + 6, y0 + 7, 4, 2, (90, 90, 92))                         # drain

    # teal glazed tiles, stacked vertically: 4 across, 2 up per texture
    x0, y0, w, h = T["teal_tile"]
    tr = random.Random(31)
    shades = [tr.uniform(0.85, 1.12) for _ in range(8)]
    for y in range(h):
        for x in range(w):
            k = shades[(x // 4) + 4 * (y // 16)]
            c = shade((38, 98, 108), k * (1.08 if x % 4 == 0 else 1.0))
            if x % 4 == 3 or y % 16 == 15:
                c = (176, 186, 184)
            cv.put(x0 + x, y0 + y, c)

    # chevron wallpaper: white, black dashes in herringbone columns
    x0, y0, w, h = T["chevron"]
    cv.rect(x0, y0, w, h, (234, 234, 230))
    for col in range(2):
        for yy in range(0, h, 8):
            for k in range(6):
                px = col * 8 + (1 + k if col == 0 else 6 - k)
                cv.put(x0 + px, y0 + (yy + 6 - k) % h, (30, 30, 32))

    x0, y0, w, h = T["walnut"]
    for y in range(h):
        for x in range(w):
            c = shade((112, 64, 38), 0.88 + 0.18 * math.sin(x * 1.3 + math.sin(y * 0.3) * 1.5) ** 2)
            if x == 0 or x == w - 1 or y == h - 1:
                c = (60, 36, 22)
            cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 3, y0 + 2, 10, 1, (24, 24, 26))                       # black bar handle
    x0, y0, w, h = T["brass"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((188, 148, 72), 0.95 + 0.1 * (x % 4 == 0) + rnd.random() * 0.06))

    x0, y0, w, h = T["radiator"]
    for y in range(h):
        for x in range(w):
            c = (178, 174, 162) if x % 3 != 2 else (112, 108, 100)
            cv.put(x0 + x, y0 + y, c)
    cv.rect(*T["lamp"], (252, 236, 180))
    cv.noise_rect(*T["sill"], (150, 148, 140), 0.1, rnd)
    cv.noise_rect(*T["dark"], (40, 38, 36), 0.1, rnd)
    _paint_bed(cv, T)
    return cv


def _paint_bed(cv, T):
    """Bed and nightstand tiles (own RNG so the older tiles stay identical)."""
    rnd = random.Random(2412)
    # light oak: straight grain running along the tile, a few darker lines
    x0, y0, w, h = T["oak"]
    lines = {rnd.randrange(w) for _ in range(4)}
    for y in range(h):
        for x in range(w):
            g = 0.93 + 0.07 * math.sin(x * 1.7 + math.sin(y * 0.21 + x) * 0.8)
            c = shade((176, 138, 96), g + (rnd.random() - 0.5) * 0.04)
            if x in lines and (y * 7 + x) % 11 > 2:
                c = shade(c, 0.86)
            cv.put(x0 + x, y0 + y, c)
    # duvet: washed slate-blue linen, soft diagonal creases, faint weave
    x0, y0, w, h = T["duvet"]
    for y in range(h):
        for x in range(w):
            crease = 0.5 + 0.5 * math.sin((x * 0.55 + y * 0.32) + math.sin(y * 0.4) * 1.2)
            f = 0.90 + 0.12 * crease ** 3 + (0.02 if (x + y) % 2 else -0.02) + (rnd.random() - 0.5) * 0.03
            cv.put(x0 + x, y0 + y, shade((92, 108, 124), f))
    # linen: off-white, faint weave and a soft shadowed fold
    x0, y0, w, h = T["linen"]
    for y in range(h):
        for x in range(w):
            f = 0.95 + (0.025 if (x + y) % 2 else -0.025) + 0.05 * math.sin(y * 0.5 + x * 0.2) ** 2
            cv.put(x0 + x, y0 + y, shade((214, 210, 198), f + (rnd.random() - 0.5) * 0.03))
    # mattress side: white ticking with fine stripes and a piped seam top and bottom
    x0, y0, w, h = T["mattress"]
    for y in range(h):
        for x in range(w):
            c = (206, 204, 196) if x % 3 else (188, 188, 184)
            if y in (0, h - 1):
                c = (168, 166, 160)
            cv.put(x0 + x, y0 + y, shade(c, 0.97 + rnd.random() * 0.04))

def main():
    os.makedirs(OUT, exist_ok=True)
    paint_plants().img.save(os.path.join(OUT, "plants_atlas.png"))
    paint_car().img.save(os.path.join(OUT, "car_atlas.png"))
    paint_building().img.save(os.path.join(OUT, "building_atlas.png"))
    paint_residential().img.save(os.path.join(OUT, "residential_atlas.png"))
    paint_deli().img.save(os.path.join(OUT, "deli_atlas.png"))
    paint_apartment().img.save(os.path.join(OUT, "apartment_atlas.png"))
    from paint_harbor import paint_harbor
    paint_harbor().img.save(os.path.join(OUT, "harbor_atlas.png"))
    from paint_gas import paint_gas
    paint_gas().img.save(os.path.join(OUT, "gas_atlas.png"))
    from paint_bike import paint_bike
    paint_bike().img.save(os.path.join(OUT, "bike_atlas.png"))
    from paint_neighbors import paint_neighbors
    paint_neighbors().img.save(os.path.join(OUT, "neighbors_atlas.png"))
    from paint_clothes import paint_clothes
    paint_clothes().img.save(os.path.join(OUT, "clothes_atlas.png"))
    from paint_hideout import paint_hideout
    paint_hideout().img.save(os.path.join(OUT, "hideout_atlas.png"))
    print("textures written to", OUT)


if __name__ == "__main__":
    main()
