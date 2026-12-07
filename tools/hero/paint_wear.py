"""Paints the texture of every clothing piece sold in the clothes store
(the cuts in tools/hero/wear.py), in the layout of tools/hero/cloth.py:
models/hero/clothes/<piece>.png, 128x128.

    python3 tools/hero/paint_wear.py <repo_root> [piece ...]

Same hand-painted late-90s treatment as the hero atlas (make_atlas.py):
each tile is lit at the top and in shadow at the bottom of the part it
wraps, with fabric grain, folds and seams baked in. Details too small for
geometry (stripes, plackets, lapels, the tie, pockets, laces) are painted.

Texture u runs round each part. Torso, seat and crowns: the front is the
middle of the tile (x = w/2), the wearer's left side at w/4. Sleeves and legs
(lofted downward): the front is at both edges (x = 0 and w), the back in the
middle. Shoes: four faces of 16 px: +x side (heel->toe), toe, -x side
(toe->heel), heel.
"""
import math
import os
import random
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from cloth import SIZE, TILES, ORDER, TOP_Z, swatch_px  # noqa: E402
import fabric_detail  # noqa: E402


def rgb(c):
    return tuple(int(round(v * 255)) for v in c) if isinstance(c[0], float) else tuple(c)


def shade(col, f):
    return tuple(max(0, min(255, int(c * f))) for c in col)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


class Tex:
    def __init__(self, seed):
        self.img = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
        self.px = self.img.load()
        self.rnd = random.Random(seed)

    def put(self, x, y, col):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = col

    def get(self, x, y):
        return self.px[x, y]

    def tile(self, name, base, grain="cotton", light=(1.18, 0.50), folds=4, pattern=None):
        """Fill a tile: top lit, bottom in shadow, fabric grain and folds.
        pattern(x, y, w, h) -> colour overrides the base per texel."""
        tx, ty, w, h = TILES[name]
        base = rgb(base)
        r = random.Random(f"{name}{base}")
        for x in range(w):
            for y in range(h):
                v = y / (h - 1)
                f = light[0] - light[1] * v
                col = rgb(pattern(x, y, w, h)) if pattern else base
                n = {"cotton": 0.06, "knit": 0.05, "fleece": 0.08, "rib": 0.05, "wool": 0.05, "denim": 0.09,
                     "leather": 0.04, "suede": 0.10, "mesh": 0.05, "rubber": 0.05, "canvas": 0.08,
                     "plastic": 0.02, "acetate": 0.02}[grain]
                f *= 1.0 + (r.random() - 0.5) * n
                if grain == "rib" and x % 2 == 1:
                    f *= 0.88
                if grain == "denim" and (x + y) % 4 == 0:
                    f *= 0.96
                if grain in ("wool", "canvas") and (x + y) % 3 == 0:
                    f *= 0.97
                if grain == "fleece" and r.random() < 0.12:
                    f *= 1.08                             # heathered fibres
                if grain == "mesh" and (x % 3 == 0 and y % 3 == 0):
                    f *= 0.82
                if grain in ("cotton", "fleece", "wool", "denim", "canvas") and y == 0:
                    f *= 1.12                             # rim of light
                self.px[tx + x, ty + y] = shade(col, f)
        for _ in range(folds):                            # short dark creases with a lit edge above
            fx, fy = r.randint(1, max(1, w - 4)), r.randint(max(1, h // 6), max(2, h - 6))
            for k in range(3):
                xx, yy = tx + fx + k, ty + fy + (k if r.random() < 0.5 else 0)
                if xx < tx + w and yy < ty + h:
                    self.px[xx, yy] = shade(self.px[xx, yy], 0.74)
                    if yy - 1 >= ty:
                        self.px[xx, yy - 1] = shade(self.px[xx, yy - 1], 1.10)

    def line_h(self, name, y, f=0.75, x0=0, x1=None, every=1, col=None):
        tx, ty, w, h = TILES[name]
        for x in range(x0, x1 if x1 is not None else w, every):
            if 0 <= y < h:
                self.px[tx + x, ty + y] = rgb(col) if col else shade(self.px[tx + x, ty + y], f)

    def line_v(self, name, x, f=0.75, y0=0, y1=None, every=1, col=None):
        tx, ty, w, h = TILES[name]
        for y in range(y0, y1 if y1 is not None else h, every):
            if 0 <= x < w:
                self.px[tx + x, ty + y] = rgb(col) if col else shade(self.px[tx + x, ty + y], f)

    def dot(self, name, x, y, col, f=None):
        tx, ty, w, h = TILES[name]
        if 0 <= x < w and 0 <= y < h:
            self.px[tx + x, ty + y] = shade(self.px[tx + x, ty + y], f) if f else rgb(col)

    def swatches(self):
        """Flat swatch per tile (caps, tiny parts): the tile's middle colour."""
        for name in ORDER:
            tx, ty, w, h = TILES[name]
            cols = [self.px[tx + x, ty + h // 3 + y] for x in range(w) for y in range(h // 3)]
            avg = tuple(sum(c[i] for c in cols) // len(cols) for i in range(3))
            sx, sy = swatch_px(name)
            for x in range(sx, sx + 8):
                for y in range(sy, sy + 8):
                    self.px[x, y] = avg

    def save(self, path):
        self.swatches()
        self.img.save(path)


def row(cut, z, h=64):
    """Body-tile row of a torso height (cut's hem..shoulder range)."""
    z0, z1 = TOP_Z[cut]
    return int(round((z1 - z) / (z1 - z0) * (h - 1)))


# ---------------------------------------------------------------- tops
def team_shirt(t):
    """The city's football club at home: vertical sky-blue and black stripes
    split by thin white pinstripes (the classic gaúcho tricolour pattern),
    black crew collar tipped white. No crest, no sponsor: an original kit."""
    blue, black, white = (0.40, 0.68, 0.88), (0.07, 0.07, 0.08), (0.92, 0.92, 0.90)

    def stripes(off):
        def f(x, y, w, h):
            k = (x + off) % 8
            return blue if k < 3 else white if k in (3, 7) else black
        return f
    t.tile("body", blue, "cotton", pattern=stripes(1), folds=6)     # a blue stripe down the middle (x 31-33)
    t.tile("sleeve", blue, "cotton", pattern=stripes(1), folds=3)
    t.tile("rib", black, "rib", folds=0)
    t.line_h("rib", 1, col=shade(rgb(white), 1.0))
    t.line_h("rib", 2, col=shade(rgb(white), 0.9))
    t.tile("dark", shade(rgb(blue), 0.45), "cotton", folds=0)
    for y in (58, 59, 60, 61, 62, 63):                     # black sleeve ends
        t.line_h("sleeve", y, col=shade(rgb(black), 1.0 - (y - 58) * 0.03))
    t.line_h("sleeve", 57, col=rgb(white))
    for name in ("body2", "trim", "x1", "x2", "x3", "x4", "x5"):
        t.tile(name, blue, "cotton", folds=0)


def tee(col):
    def paint(t):
        t.tile("body", col, "cotton", folds=6)
        t.tile("sleeve", col, "cotton", folds=3)
        t.tile("rib", shade(rgb(col), 0.92), "rib", folds=0)
        t.tile("dark", shade(rgb(col), 0.55), "cotton", folds=0)
        t.line_h("sleeve", 60, 0.82)                       # hem stitching
        t.line_h("body", 60, 0.85)
        for name in ("body2", "trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "cotton", folds=0)
    return paint


def tank(col):
    def paint(t):
        t.tile("body", col, "rib", folds=4)
        t.tile("dark", shade(rgb(col), 0.55), "rib", folds=0)
        # binding round the neck and armholes catches the light
        t.line_h("body", 61, 0.85)
        for name in ("sleeve", "body2", "rib", "trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "rib", folds=0)
    return paint


def sweat(col):
    def paint(t):
        t.tile("body", col, "fleece", folds=7)
        t.tile("sleeve", col, "fleece", folds=4)
        t.tile("rib", shade(rgb(col), 0.94), "rib", folds=0)
        t.tile("dark", shade(rgb(col), 0.55), "fleece", folds=0)
        # raglan-free set-in sleeve seams at the shoulder line, side seams
        for x in (16, 48):
            t.line_v("body", x, 0.88, y0=6)
        t.line_h("sleeve", 1, 0.85)
        for name in ("body2", "trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "fleece", folds=0)
    return paint


def hoodie(col, string):
    def paint(t):
        sweat(col)(t)
        t.tile("body2", col, "fleece", folds=4)
        t.line_h("body2", 0, 0.70)                       # hood edge
        t.tile("trim", string, "cotton", folds=0)
        # kangaroo pocket: patch over the belly with slanted hand openings
        y0, y1 = row("hoodie", 1.12), row("hoodie", 0.93)
        for y in range(y0, y1 + 1):
            k = (y - y0) / max(1, y1 - y0)
            half = int(8 + 3 * k)
            for x in (32 - half, 32 + half):
                t.dot("body", x, y, None, 0.70)
            if y == y1:
                t.line_h("body", y, 0.75, 32 - half, 32 + half + 1)
            if k < 0.55:                                  # hand openings: shadow inside the slant
                for x in (32 - half + 1, 32 + half - 1):
                    t.dot("body", x, y, None, 0.62)
        t.line_h("body", y0, 0.72, 32 - 8, 32 + 9)
        t.line_h("body", y0 + 1, 1.10, 32 - 7, 32 + 8)
    return paint


def dress_shirt(col):
    def paint(t):
        t.tile("body", col, "cotton", folds=5, light=(1.12, 0.36))
        t.tile("sleeve", col, "cotton", folds=4, light=(1.12, 0.36))
        t.tile("body2", col, "cotton", folds=0)
        t.tile("rib", col, "cotton", folds=0)
        t.tile("dark", shade(rgb(col), 0.6), "cotton", folds=0)
        # placket down the front with buttons, top button undone
        y_top, y_bot = row("shirt", 1.47), row("shirt", 0.84)
        for y in range(y_top, y_bot):
            t.dot("body", 30, y, None, 0.86)
            t.dot("body", 34, y, None, 0.92)
        for z in (1.40, 1.31, 1.22, 1.13, 1.04, 0.95, 0.87):
            y = row("shirt", z)
            t.dot("body", 32, y, (240, 238, 232))
            t.dot("body", 32, y + 1, None, 0.75)
        # chest pocket on his left
        py0, py1 = row("shirt", 1.36), row("shirt", 1.29)
        for y in range(py0, py1 + 1):
            t.dot("body", 21, y, None, 0.85)
            t.dot("body", 27, y, None, 0.85)
        t.line_h("body", py1, 0.85, 21, 28)
        t.line_h("body", py0, 0.80, 21, 28)
        # cuff: button
        t.dot("rib", 8, 14, (240, 238, 232))
        t.line_h("rib", 0, 0.82)
        for name in ("trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "cotton", folds=0)
    return paint


def suit(col, tie):
    def paint(t):
        shirt_w = (0.88, 0.88, 0.86)
        t.tile("body", col, "wool", folds=4, light=(1.16, 0.42))
        t.tile("sleeve", col, "wool", folds=3, light=(1.16, 0.42))
        t.tile("body2", shade(rgb(col), 0.92), "wool", folds=0)
        t.tile("dark", shade(rgb(col), 0.5), "wool", folds=0)
        t.tile("x1", shirt_w, "cotton", folds=0, light=(1.1, 0.25))
        t.line_h("x1", 0, 0.85)
        z_v, z_top = 1.19, 1.49                           # the V: from the shoulders to the top button
        y_top, y_v = row("suit", 1.468), row("suit", z_v)
        tie_c = rgb(tie)
        for y in range(0, y_v + 1):
            z = TOP_Z["suit"][1] - y / 63 * (TOP_Z["suit"][1] - TOP_Z["suit"][0])
            half = max(0, int(round(8.5 * (z - z_v) / (z_top - z_v))))
            for x in range(32 - half, 32 + half + 1):
                c = rgb(shirt_w)
                if abs(x - 32) <= (1 if y > y_top + 2 else 2):
                    c = shade(tie_c, 1.08 if y <= y_top + 2 else 1.0)      # knot, then the blade
                t.dot("body", x, y, shade(c, 1.12 - 0.3 * y / 63))
            # lapel: a lighter band outside each edge, dark line on the edge
            for e in (-1, 1):
                for k in (1, 2, 3):
                    x = 32 + e * (half + k)
                    t.dot("body", x, y, None, 1.10 if k > 1 else 0.68)
                if y < y_top + 6 and half > 4:              # notch of the lapel
                    t.dot("body", 32 + e * (half + 4), y, None, 0.75)
        # closed front below the V: edge line and two buttons, cutaway to the hem
        y_hem = 63
        for y in range(y_v, y_hem + 1):
            z = TOP_Z["suit"][1] - y / 63 * (TOP_Z["suit"][1] - TOP_Z["suit"][0])
            off = 0 if z > 0.92 else int(round((0.92 - z) / 0.14 * 4))
            t.dot("body", 32 + off, y, None, 0.62)
            t.dot("body", 32 - off, y, None, 0.9)
        for z in (1.15, 1.03):
            y = row("suit", z)
            t.dot("body", 31, y, (20, 20, 22))
        # pocket flaps and a breast welt
        for e in (-1, 1):
            yf = row("suit", 0.99)
            for x in range(min(32 + e * 9, 32 + e * 17), max(32 + e * 9, 32 + e * 17) + 1):
                t.dot("body", x, yf, None, 0.66)
                t.dot("body", x, yf + 2, None, 0.78)
        yb = row("suit", 1.34)
        for x in range(20, 27):
            t.dot("body", x, yb, None, 0.7)
            t.dot("body", x, yb - 1, None, 1.08)
        # sleeve: three buttons near the cuff, on the back of the sleeve
        for k in range(3):
            t.dot("sleeve", 15 + k, 58, (20, 20, 22))
        for name in ("rib", "trim", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "wool", folds=0)
    return paint


# ---------------------------------------------------------------- legs
def _legwear(t, col, grain, sock=(0.90, 0.90, 0.88), belt=None, waist=None, side_stripe=None, crease=False,
             fray=False):
    t.tile("body", col, grain, folds=5)
    t.tile("body2", col, grain, folds=3)
    t.tile("dark", shade(rgb(col), 0.5), grain, folds=0)
    t.tile("x1", sock, "knit", folds=0, light=(1.1, 0.35))
    t.line_h("x1", 0, 0.8)
    # out- and inseams (legs: front at the edges, sides at w/4 and 3w/4)
    for x in (16, 48):
        t.line_v("body", x, 0.84)
    if side_stripe:
        for x in (15, 16, 47, 48):
            t.line_v("body", x, col=side_stripe)
    if crease:
        t.line_v("body", 0, 1.14)
        t.line_v("body", 63, 1.14)
        t.line_v("body", 1, 0.92)
    if fray:
        r = random.Random(3)
        for x in range(64):
            for y in range(60 - r.randint(0, 2), 64):
                t.dot("body", x, y, (205, 205, 200))
    else:
        t.line_h("body", 61, 0.8)                        # hem stitching
    # seat: waistband in the top rows, fly down the front (middle), back pockets
    wb = waist or shade(rgb(col), 0.92)
    for y in range(0, 6):
        t.line_h("body2", y, col=shade(rgb(wb), 1.1 - y * 0.03))
    t.line_h("body2", 6, 0.7)
    if belt:
        for y in range(1, 5):
            t.line_h("body2", y, col=shade(rgb(belt), 1.05 - y * 0.03))
        for y in range(1, 5):                            # buckle at the front
            for x in (15, 16, 17):
                t.dot("body2", x, y, (170, 160, 130) if x != 16 or y in (1, 4) else shade(rgb(belt), 0.9))
    else:
        for x in range(0, 32, 5):                        # belt loops
            for y in range(0, 6):
                t.dot("body2", x, y, None, 0.85)
    for y in range(7, 30):
        t.dot("body2", 16, y, None, 0.8)                 # fly
    for x0 in (2, 26):                                   # back pockets
        t.line_h("body2", 12, 0.78, x0, x0 + 5)
    for name in ("sleeve", "rib", "trim", "x2", "x3", "x4", "x5"):
        t.tile(name, col, grain, folds=0)


def shorts(col, grain, **kw):
    return lambda t: _legwear(t, col, grain, **kw)


def trousers(col):
    return lambda t: _legwear(t, col, "wool", belt=(0.06, 0.05, 0.05), crease=True)


# ---------------------------------------------------------------- shoes
def _shoe_side_stripe(t, col, y0, y1, wave=1.0):
    """An original side mark: a long low sweep from heel to toe on both
    side faces (x 0-15 heel->toe, x 32-47 toe->heel)."""
    for x in range(16):
        k = x / 15
        y = int(round(y0 + (y1 - y0) * k + wave * math.sin(k * math.pi) * 2))
        for xx in (x, 47 - x):
            t.dot("body", xx, y, col)
            t.dot("body", xx, y + 1, col)
            t.dot("body", xx, y + 2, None, 0.8)


def _laces(t, name, x0, x1, y0, y1, col):
    for y in range(y0, y1, 2):
        for x in range(x0, x1):
            t.dot(name, x, y, col)
        t.dot(name, x0, y + 1, None, 0.7)
        t.dot(name, x1 - 1, y + 1, None, 0.7)


def runners(upper, accent, mid=(0.92, 0.92, 0.90), out=(0.20, 0.20, 0.21)):
    def paint(t):
        t.tile("body", upper, "mesh", folds=0, light=(1.15, 0.3))
        t.tile("x3", mid, "plastic", folds=0, light=(1.1, 0.2))
        t.tile("x2", out, "rubber", folds=0)
        t.tile("dark", shade(rgb(upper), 0.45), "mesh", folds=0)
        _shoe_side_stripe(t, rgb(accent), 54, 40)
        _laces(t, "body", 20, 28, 30, 52, (235, 235, 230))
        for x in range(48, 64):                          # heel counter
            for y in range(36, 64):
                t.dot("body", x, y, None, 0.8)
        for name in ("sleeve", "body2", "rib", "trim", "x1", "x4", "x5"):
            t.tile(name, upper, "mesh", folds=0)
    return paint


def court(upper, tab):
    def paint(t):
        t.tile("body", upper, "leather", folds=0, light=(1.12, 0.25))
        t.tile("x3", (0.93, 0.92, 0.88), "rubber", folds=0, light=(1.08, 0.2))
        t.line_h("x3", 12, 0.8)                         # cupsole stitching
        t.line_h("x3", 12, 0.65, every=2)
        t.tile("x2", (0.55, 0.42, 0.28), "rubber", folds=0)
        t.tile("dark", shade(rgb(upper), 0.5), "leather", folds=0)
        for y in range(40, 60, 3):                       # perforated toe
            for x in range(19, 29, 3):
                t.dot("body", x, y, None, 0.8)
        for y in range(18, 34):                          # heel tab
            for x in range(50, 62):
                t.dot("body", x, y, rgb(tab))
        _laces(t, "body", 20, 28, 18, 38, (240, 240, 236))
        for x in range(16):                              # toe overlay seam on the sides
            for xx in (x, 47 - x):
                if x > 10:
                    t.dot("body", xx, 34 + (x - 10), None, 0.82)
        for name in ("sleeve", "body2", "rib", "trim", "x1", "x4", "x5"):
            t.tile(name, upper, "leather", folds=0)
    return paint


def skate(upper, stripe):
    def paint(t):
        t.tile("body", upper, "suede", folds=0, light=(1.12, 0.3))
        t.tile("x3", (0.78, 0.60, 0.38), "rubber", folds=0)          # gum sole
        t.tile("trim", (0.90, 0.89, 0.86), "rubber", folds=0)       # foxing
        t.line_h("trim", 10, col=shade(rgb(upper), 1.0))
        t.line_h("trim", 11, col=shade(rgb(upper), 1.0))
        t.tile("x2", (0.70, 0.54, 0.34), "rubber", folds=0)
        t.tile("dark", shade(rgb(upper), 0.6), "suede", folds=0)
        _shoe_side_stripe(t, rgb(stripe), 50, 38, wave=-1.5)
        for y in range(54, 64):                          # rubber toe cap
            for x in range(16, 32):
                t.dot("body", x, y, (225, 224, 218))
        _laces(t, "body", 20, 28, 24, 50, (230, 230, 226))
        for name in ("sleeve", "body2", "rib", "x1", "x4", "x5"):
            t.tile(name, upper, "suede", folds=0)
    return paint


def boots(leather, sole):
    def paint(t):
        t.tile("body", leather, "leather", folds=2, light=(1.15, 0.35))
        t.tile("sleeve", leather, "leather", folds=2, light=(1.15, 0.35))
        t.tile("trim", shade(rgb(leather), 0.7), "leather", folds=0)
        t.tile("x2", sole, "rubber", folds=0)
        for y in range(4, 32, 4):                        # lugs
            t.line_h("x2", y, 0.6)
        t.tile("dark", shade(rgb(leather), 0.45), "leather", folds=0)
        _laces(t, "body", 20, 28, 10, 44, (0.20, 0.14, 0.09))
        for x in range(16, 32):                          # toe cap seam
            t.dot("body", x, 46, None, 0.7)
        for x in range(16):
            for xx in (x, 47 - x):
                t.dot("body", xx, 58 - x // 3, None, 0.82)   # welt line
        # shaft (upward loft, front in the middle): eyelets and laces
        _laces(t, "sleeve", 13, 20, 2, 60, (0.20, 0.14, 0.09))
        for name in ("body2", "rib", "x1", "x3", "x4", "x5"):
            t.tile(name, leather, "leather", folds=0)
    return paint


def oxfords(leather):
    def paint(t):
        t.tile("body", leather, "leather", folds=0, light=(1.25, 0.45))
        t.tile("x2", (0.16, 0.10, 0.07), "leather", folds=0)
        t.tile("dark", shade(rgb(leather), 0.6), "leather", folds=0)
        for x in range(16, 32):                          # toe cap with a shine
            t.dot("body", x, 44, None, 0.6)
            if 20 <= x <= 25:
                t.dot("body", x, 52, None, 2.4)
        _laces(t, "body", 21, 27, 22, 38, (0.05, 0.05, 0.05))
        for name in ("sleeve", "body2", "rib", "trim", "x1", "x3", "x4", "x5"):
            t.tile(name, leather, "leather", folds=0)
    return paint


# ---------------------------------------------------------------- head
def cap(crown, peak, button=None):
    def paint(t):
        t.tile("body", crown, "cotton", folds=2, light=(1.15, 0.35))
        for k in range(6):                               # six panels, eyelets
            x = int(round(k * 64 / 6))
            t.line_v("body", x, 0.78)
            t.dot("body", x + 5, 28, None, 0.5)
        t.line_h("body", 63, 0.7)
        t.tile("body2", peak, "cotton", folds=0, light=(1.1, 0.25))
        for x in (4, 8, 24, 28):                         # stitch rows on the peak
            t.line_v("body2", x, 0.85, every=2)
        t.tile("trim", button or crown, "cotton", folds=0)
        t.tile("dark", shade(rgb(crown), 0.45), "cotton", folds=0)
        for name in ("sleeve", "rib", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, crown, "cotton", folds=0)
    return paint


def beanie(col):
    def paint(t):
        t.tile("body", col, "rib", folds=0, light=(1.15, 0.4))
        t.tile("rib", shade(rgb(col), 0.95), "rib", folds=0)
        t.tile("dark", shade(rgb(col), 0.5), "rib", folds=0)
        for name in ("sleeve", "body2", "trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "rib", folds=0)
    return paint


def bucket(col):
    def paint(t):
        t.tile("body", col, "canvas", folds=2)
        t.tile("body2", col, "canvas", folds=0, light=(1.1, 0.3))
        for y in (8, 16, 24, 32, 40, 48, 56):            # rings of stitching round the brim
            t.line_h("body2", y, 0.84, every=2)
        t.line_h("body", 60, 0.8, every=2)
        t.tile("dark", shade(rgb(col), 0.55), "canvas", folds=0)
        for name in ("sleeve", "rib", "trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "canvas", folds=0)
    return paint


def glasses(frame, lens=None, tortoise=False):
    def paint(t):
        if tortoise:
            r = random.Random(5)

            def tort(x, y, w, h):
                k = r.random()
                return (0.30, 0.17, 0.08) if k < 0.45 else (0.55, 0.33, 0.12) if k < 0.8 else (0.12, 0.07, 0.04)
            t.tile("body", frame, "acetate", folds=0, light=(1.1, 0.2), pattern=tort)
        else:
            t.tile("body", frame, "acetate", folds=0, light=(1.2, 0.3))
        t.tile("x1", lens or frame, "plastic", folds=0, light=(1.2, 0.5))
        if lens:
            for k in range(6):                           # a streak of reflected sky
                t.dot("x1", 3 + k, 4 + k, None, 2.2)
                t.dot("x1", 4 + k, 4 + k, None, 1.8)
        for name in ("sleeve", "body2", "rib", "dark", "trim", "x2", "x3", "x4", "x5"):
            t.tile(name, frame, "acetate", folds=0)
    return paint


# ---------------------------------------------------------------- crew pieces (raid enemies; also sold)
def _v_opening(t, cut, z_v, fill, edge=0.62, z_top=1.49):
    """A V from the shoulders down to z_v at the front centre (x 32),
    filled by fill(x, y, z) -> colour; dark line on each edge."""
    z1, z0 = TOP_Z[cut][1], TOP_Z[cut][0]
    y_v = row(cut, z_v)
    for y in range(0, y_v + 1):
        z = z1 - y / 63 * (z1 - z0)
        half = max(0, int(round(9 * (z - z_v) / (z_top - z_v))))
        for x in range(32 - half, 32 + half + 1):
            t.dot("body", x, y, fill(x, y, z))
        for e in (-1, 1):
            t.dot("body", 32 + e * (half + 1), y, None, edge)


def waistcoat(vest, shirt_col, back, tie=None, bow=None):
    """Waistcoat over a dress shirt: the body tile is the vest (front panels
    wool, back satin), the sleeves, collar and shoulders are the shirt."""
    def paint(t):
        dress_shirt(shirt_col)(t)                         # sleeves, collar, cuffs
        shirt_c = rgb(shirt_col)
        t.tile("body", vest, "wool", folds=3, light=(1.14, 0.40))
        # satin back panel (behind: body tile edges) with a sheen stripe
        for y in range(64):
            for x in list(range(0, 12)) + list(range(53, 64)):
                f = 1.0 + 0.10 * math.cos((x if x < 32 else x - 64) * 0.4)
                t.dot("body", x, y, shade(rgb(back), f * (1.1 - 0.3 * y / 63)))
        for x in (12, 52):
            t.line_v("body", x, 0.7)
        # the shirt shows above the vest at the shoulders and in the armholes
        for y in range(0, row("waistcoat", 1.43)):
            for x in range(64):
                if abs(x - 32) > 7:
                    t.dot("body", x, y, shade(shirt_c, 1.12 - 0.2 * y / 10))

        def v_fill(x, y, z):
            if (tie or bow) and abs(x - 32) <= 1 and z > 1.30:
                return shade(rgb(tie or bow), 1.05)
            return shade(shirt_c, 1.10 - 0.25 * y / 30)
        _v_opening(t, "waistcoat", 1.24, v_fill)
        if bow:                                           # bow tie at the collar
            yb = row("waistcoat", 1.465)
            for x in range(29, 36):
                t.dot("body", x, yb, shade(rgb(bow), 1.0 if x != 32 else 0.8))
                t.dot("body", x, yb + 1, shade(rgb(bow), 0.85))
        # buttons down the front, welt pockets, pointed front hem
        for z in (1.21, 1.13, 1.05, 0.97, 0.90):
            y = row("waistcoat", z)
            t.dot("body", 32, y, (30, 28, 26) if sum(rgb(vest)) > 200 else (150, 140, 120))
            t.line_v("body", 32, 0.7, y0=y + 1, y1=y + 3)
        for e in (-1, 1):
            yw = row("waistcoat", 0.99)
            for x in range(32 + e * 6, 32 + e * 13, e):
                t.dot("body", x, yw, None, 0.62)
            yh = row("waistcoat", 0.88)
            for k in range(0, 10):
                t.dot("body", 32 + e * k, min(63, yh + max(0, 4 - k // 2)), None, 0.66)
        t.tile("body2", shirt_col, "cotton", folds=0)
    return paint


def plate_carrier(tee_col, nylon):
    """T-shirt torso and sleeves; the carrier (x2 plates, x3 cummerbund and
    straps, x1 admin pouch) in nylon webbing with MOLLE rows."""
    def paint(t):
        tee(tee_col)(t)
        n = rgb(nylon)
        t.tile("x2", n, "canvas", folds=0, light=(1.12, 0.35))
        for y in range(4, 32, 4):                         # MOLLE webbing rows
            t.line_h("x2", y, 0.70)
            t.line_h("x2", y + 1, 1.08, every=3)
        t.line_v("x2", 0, 0.7)
        t.line_v("x2", 15, 0.7)
        t.tile("x3", shade(n, 0.92), "canvas", folds=0, light=(1.05, 0.2))
        for y in range(2, 32, 6):
            t.line_h("x3", y, 0.72)
        t.tile("x1", shade(n, 1.05), "canvas", folds=0)
        t.line_h("x1", 2, 0.6)                            # pouch flap
        t.dot("x1", 8, 5, (40, 40, 40))
    return paint


def overcoat(col, lining):
    """Three-quarter double-breasted wool coat: wide lapels to a high V,
    two rows of three buttons, flap pockets, a back vent."""
    def paint(t):
        t.tile("body", col, "wool", folds=6, light=(1.16, 0.44))
        t.tile("sleeve", col, "wool", folds=4, light=(1.16, 0.44))
        t.tile("body2", shade(rgb(col), 0.94), "wool", folds=0)
        t.tile("dark", rgb(lining), "cotton", folds=0)
        t.tile("x1", (0.86, 0.86, 0.84), "cotton", folds=0)  # shirt cuff
        scarf = shade(rgb(col), 0.55)

        def v_fill(x, y, z):
            return shade(scarf, 1.15 - 0.2 * y / 20)         # dark knit scarf in the V
        _v_opening(t, "coat", 1.27, v_fill)
        z1, z0 = TOP_Z["coat"][1], TOP_Z["coat"][0]
        y_v = row("coat", 1.27)
        for y in range(0, y_v + 1):                           # lapels
            z = z1 - y / 63 * (z1 - z0)
            half = max(0, int(round(9 * (z - 1.27) / (1.49 - 1.27))))
            for e in (-1, 1):
                for k in (2, 3, 4):
                    t.dot("body", 32 + e * (half + k), y, None, 1.12)
                t.dot("body", 32 + e * (half + 5), y, None, 0.72)
        for y in range(y_v, 64):                              # overlap edge, off centre
            t.dot("body", 36, y, None, 0.6)
            t.dot("body", 37, y, None, 1.08)
        for z in (1.22, 1.10, 0.98):
            y = row("coat", z)
            for x in (27, 37):
                t.dot("body", x, y, (24, 22, 20))
        for e in (-1, 1):                                     # flap pockets
            yf = row("coat", 0.86)
            for x in range(32 + e * 8, 32 + e * 18, e):
                t.dot("body", x, yf, None, 0.62)
                t.dot("body", x, yf + 3, None, 0.80)
        t.line_v("body", 0, 0.55, y0=row("coat", 0.82))      # back vent
        t.line_v("body", 63, 0.55, y0=row("coat", 0.82))
        for k in range(3):
            t.dot("sleeve", 15 + k, 58, (24, 22, 20))
        for name in ("rib", "trim", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "wool", folds=0)
    return paint


def cook_apron(tee_col, apron_col, tape):
    def paint(t):
        tee(tee_col)(t)
        a = rgb(apron_col)
        t.tile("body2", a, "canvas", folds=5, light=(1.10, 0.30))
        tx, ty, w, h = (96, 0, 32, 64)
        r = random.Random(7)
        for _ in range(14):                                   # grease and sauce marks
            x, y = r.randint(3, 28), r.randint(18, 60)
            c = shade(a, 0.80) if r.random() < 0.6 else (150, 92, 70)
            for k in range(r.randint(1, 3)):
                t.dot("body2", x + k, y + (k % 2), c)
        t.line_v("body2", 1, 0.8)
        t.line_v("body2", 30, 0.8)
        yp = 30                                               # front pocket
        t.line_h("body2", yp, 0.72, 8, 24)
        t.line_v("body2", 16, 0.82, y0=yp, y1=yp + 10)
        t.tile("trim", tape, "canvas", folds=0)
    return paint


def track_jacket(col, stripe, zip_col=(0.75, 0.75, 0.72)):
    """Zip-up track top on the sweatshirt cut: two stripes down each sleeve,
    full zip, contrast collar band."""
    def paint(t):
        sweat(col)(t)
        t.tile("body", col, "knit", folds=5)
        t.tile("sleeve", col, "knit", folds=3)
        st = rgb(stripe)
        for y in range(64):
            for x in (4, 6, 26, 28):                          # stripes on the outer arm
                t.dot("sleeve", x, y, shade(st, 1.08 - 0.25 * y / 63))
        for y in range(1, 64):
            t.dot("body", 32, y, shade(rgb(zip_col), 1.05 - 0.2 * y / 63))
            t.dot("body", 31, y, None, 0.75)
        t.dot("body", 33, 4, shade(rgb(zip_col), 1.2))          # zip pull
        t.dot("body", 33, 5, shade(rgb(zip_col), 1.0))
        t.tile("rib", shade(rgb(col), 0.9), "rib", folds=0)
        for y in range(0, 32, 8):
            t.line_h("rib", y, col=st)
        for e in (-1, 1):                                     # zipped hand pockets
            for y in range(row("sweat", 1.05), row("sweat", 0.93)):
                t.dot("body", 32 + e * 12 + (y // 6) * e, y, None, 0.70)
    return paint


def cardigan(col, button):
    """Knit cardigan on the sweatshirt cut: V-neck over a shirt, five
    buttons, two patch pockets."""
    def paint(t):
        sweat(col)(t)
        t.tile("body", col, "knit", folds=4)
        t.tile("sleeve", col, "knit", folds=2)
        for x in range(0, 64, 2):                              # cable/rib knit texture
            t.line_v("body", x, 0.94)

        def v_fill(x, y, z):
            if abs(x - 32) <= 1 and z > 1.34:
                return (110, 40, 40)                            # tie
            return shade((220, 220, 212), 1.08 - 0.2 * y / 20)
        _v_opening(t, "sweat", 1.22, v_fill)
        for z in (1.18, 1.10, 1.02, 0.95, 0.88):
            y = row("sweat", z)
            t.dot("body", 32, y, rgb(button))
        for y in range(row("sweat", 1.22), 64):
            t.dot("body", 33, y, None, 0.72)
        for e in (-1, 1):
            y0, y1 = row("sweat", 1.04), row("sweat", 0.93)
            t.line_h("body", y0, 0.72, 32 + e * 8 if e > 0 else 32 - 18, 32 + 18 if e > 0 else 32 - 8)
            for y in range(y0, y1):
                t.dot("body", 32 + e * 8, y, None, 0.80)
                t.dot("body", 32 + e * 18, y, None, 0.80)
    return paint


def track_pants(col, stripe):
    def paint(t):
        _legwear(t, col, "knit", side_stripe=stripe, waist=shade(rgb(col), 0.9))
        for y in range(56, 64):                                 # elastic ankle cuff
            t.line_h("body", y, 0.92 if y % 2 else 1.0)
    return paint


def flatcap(col, check=None):
    def paint(t):
        c = rgb(col)

        def tweed(x, y, w, h):
            f = 1.0 + (0.08 if (x // 4 + y // 4) % 2 == 0 else -0.04)
            if check and (x % 8 == 0 or y % 8 == 0):
                return shade(rgb(check), 1.0)
            return shade(c, f)
        t.tile("body", col, "wool", folds=1, light=(1.15, 0.35), pattern=tweed)
        t.tile("body2", col, "wool", folds=0, light=(1.1, 0.25), pattern=tweed)
        t.line_h("body2", 0, 0.7)
        t.line_v("body", 32, 0.78)                               # front seam
        t.tile("dark", shade(c, 0.45), "wool", folds=0)
        for name in ("sleeve", "rib", "trim", "x1", "x2", "x3", "x4", "x5"):
            t.tile(name, col, "wool", folds=0)
    return paint


PIECES = {
    # tops
    "team_shirt": team_shirt,
    "tee_white": tee((0.86, 0.86, 0.84)),
    "tee_black": tee((0.10, 0.10, 0.11)),
    "tank_white": tank((0.88, 0.88, 0.86)),
    "tank_grey": tank((0.48, 0.49, 0.50)),
    "sweat_grey": sweat((0.55, 0.55, 0.56)),
    "sweat_navy": sweat((0.13, 0.16, 0.27)),
    "hoodie_black": hoodie((0.10, 0.10, 0.11), (0.85, 0.85, 0.83)),
    "hoodie_grey": hoodie((0.47, 0.48, 0.49), (0.85, 0.85, 0.83)),
    "hoodie_olive": hoodie((0.29, 0.31, 0.20), (0.20, 0.21, 0.14)),
    "shirt_white": dress_shirt((0.88, 0.88, 0.86)),
    "shirt_blue": dress_shirt((0.62, 0.72, 0.84)),
    "suit_charcoal": suit((0.19, 0.19, 0.21), (0.45, 0.08, 0.10)),
    "suit_navy": suit((0.11, 0.13, 0.22), (0.50, 0.52, 0.56)),
    # legs
    "shorts_khaki": shorts((0.62, 0.55, 0.40), "canvas"),
    "shorts_team": shorts((0.08, 0.08, 0.09), "cotton", waist=(0.06, 0.06, 0.07), side_stripe=(0.92, 0.92, 0.90)),
    "shorts_denim": shorts((0.30, 0.42, 0.60), "denim", fray=True),
    "trousers_charcoal": trousers((0.19, 0.19, 0.21)),
    "trousers_navy": trousers((0.11, 0.13, 0.22)),
    # feet
    "runners_grey": runners((0.50, 0.52, 0.55), (0.95, 0.45, 0.15)),
    "court_white": court((0.90, 0.89, 0.86), (0.16, 0.36, 0.22)),
    "skate_black": skate((0.10, 0.10, 0.11), (0.92, 0.92, 0.90)),
    "boots_brown": boots((0.36, 0.22, 0.12), (0.12, 0.10, 0.08)),
    "oxfords_black": oxfords((0.07, 0.07, 0.08)),
    # head
    "cap_navy": cap((0.13, 0.16, 0.27), (0.13, 0.16, 0.27)),
    "cap_team": cap((0.07, 0.07, 0.08), (0.40, 0.68, 0.88), (0.92, 0.92, 0.90)),
    "beanie_charcoal": beanie((0.20, 0.20, 0.22)),
    "bucket_khaki": bucket((0.62, 0.55, 0.40)),
    # crew pieces (raid enemies)
    "waistcoat_black": waistcoat((0.10, 0.10, 0.11), (0.62, 0.72, 0.84), (0.30, 0.30, 0.34), tie=(0.12, 0.13, 0.20)),
    "waistcoat_wine": waistcoat((0.36, 0.09, 0.11), (0.88, 0.88, 0.86), (0.12, 0.11, 0.12), bow=(0.08, 0.08, 0.09)),
    "plate_black": plate_carrier((0.34, 0.35, 0.30), (0.10, 0.10, 0.11)),
    "coat_charcoal": overcoat((0.21, 0.21, 0.23), (0.32, 0.12, 0.12)),
    "apron_white": cook_apron((0.86, 0.86, 0.84), (0.90, 0.89, 0.85), (0.30, 0.28, 0.26)),
    "track_navy": track_jacket((0.10, 0.13, 0.30), (0.92, 0.92, 0.90)),
    "cardigan_brown": cardigan((0.36, 0.26, 0.17), (0.70, 0.62, 0.48)),
    "trackpants_navy": track_pants((0.10, 0.13, 0.30), (0.92, 0.92, 0.90)),
    "flatcap_tweed": flatcap((0.38, 0.33, 0.25), check=(0.31, 0.26, 0.20)),
    # eyes
    "sunglasses_black": glasses((0.06, 0.06, 0.07), (0.10, 0.13, 0.12)),
    "glasses_tortoise": glasses((0.30, 0.17, 0.08), tortoise=True),
}


# pieces that get the 256 px fabric pass (tools/hero/fabric_detail.py)
DETAIL = {"team_shirt": "tee", "tee_white": "tee", "tee_black": "tee",
          "hoodie_black": "hoodie", "hoodie_grey": "hoodie", "hoodie_olive": "hoodie",
          "tank_white": "tank", "tank_grey": "tank", "sweat_grey": "sweat", "sweat_navy": "sweat",
          "shirt_white": "shirt", "shirt_blue": "shirt", "suit_charcoal": "suit", "suit_navy": "suit",
          "shorts_khaki": "legs", "shorts_team": "legs", "shorts_denim": "legs",
          "trousers_charcoal": "trousers", "trousers_navy": "trousers",
          "waistcoat_black": "shirt", "waistcoat_wine": "shirt", "plate_black": "tee", "coat_charcoal": "suit",
          "apron_white": "tee", "track_navy": "sweat", "cardigan_brown": "sweat", "trackpants_navy": "legs"}


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    only = sys.argv[2:]
    out = os.path.join(root, "models", "hero", "clothes")
    os.makedirs(out, exist_ok=True)
    for name, fn in PIECES.items():
        if only and name not in only:
            continue
        t = Tex(name)
        fn(t)
        garment = DETAIL.get(name)
        if garment:
            # fabric pass at 256 px: creases, seams, stitching, soft shadow
            t.swatches()
            L = fabric_detail.Light(t.img)
            fabric_detail.GARMENTS[garment](L)
            L.save(os.path.join(out, name + ".png"))
        else:
            t.save(os.path.join(out, name + ".png"))
    print("painted", len(only or PIECES), "pieces into", out)


if __name__ == "__main__":
    main()
