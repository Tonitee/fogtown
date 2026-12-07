"""Second painting pass that makes a clothing texture read as fabric: the
128 px piece (paint_wear.py) is doubled to 256 px and gets hand-placed
creases where the body bends, seams with stitching, hem stitch rows and
soft ambient shadow (under the arms, along the sides, where the cloth
bunches). PS1 games could use 256 px textures; the layout (cloth.py) is the
same, only twice the texels, so the meshes' UVs don't change.

Strokes are given in tile coordinates: u 0..1 round the part, v 0..1 top to
bottom. Torso tiles: front at u 0.5, the wearer's left side at 0.25, back at
0/1. Sleeve tiles: front at the edges, back at 0.5, the two sides at 0.25 and
0.75 (one of them faces the body; both sleeves share the texture).
"""
import math

from PIL import Image

from cloth import TILES

K = 2   # upscale


class Light:
    """Multiplicative light map over the doubled image."""

    def __init__(self, img):
        self.img = img.resize((img.width * K, img.height * K), Image.NEAREST)
        self.w, self.h = self.img.size
        self.m = [[1.0] * self.h for _ in range(self.w)]

    def _px(self, tile, u, v):
        tx, ty, w, h = TILES[tile]
        return (tx + u * w) * K, (ty + v * h) * K, (tx * K, ty * K, (tx + w) * K, (ty + h) * K)

    def mul(self, x, y, f, box):
        x, y = int(x), int(y)
        if box[0] <= x < box[2] and box[1] <= y < box[3]:
            self.m[x][y] *= f

    def crease(self, tile, pts, depth=0.2, lit=0.08, width=1, soft=3):
        """A fold: a soft shadowed valley with a crisp dark core and a lit ridge
        just above it catching the light. pts: (u, v) polyline."""
        dark = {}
        light = {}
        for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
            x0, y0, box = self._px(tile, u0, v0)
            x1, y1, _ = self._px(tile, u1, v1)
            n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
            for i in range(n + 1):
                t = i / n
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                k = 0.35 + 0.65 * math.sin(math.pi * t)       # fade in and out
                for dx in range(-soft, soft + 1):
                    for dy in range(-soft, soft + 2):
                        r = math.hypot(dx, dy * 1.3) / (soft + 0.5)
                        if r >= 1:
                            continue
                        a = (1 - r) ** 1.5 * k
                        if dy >= 0:
                            key = (int(x) + dx, int(y) + dy)
                            core = 1.0 if (dx == 0 and dy < width) else 0.45
                            dark[key] = max(dark.get(key, 0.0), a * core)
                        else:
                            key = (int(x) + dx, int(y) + dy)
                            light[key] = max(light.get(key, 0.0), a)
        for (x, y), a in dark.items():
            self.mul(x, y, 1 - depth * a, box)
        for (x, y), a in light.items():
            if (x, y) not in dark:
                self.mul(x, y, 1 + lit * a, box)

    def seam(self, tile, pts, depth=0.14, stitch=4):
        """A seam: a thin dark line, every `stitch` px a lit stitch beside it."""
        for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
            x0, y0, box = self._px(tile, u0, v0)
            x1, y1, _ = self._px(tile, u1, v1)
            n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
            horiz = abs(x1 - x0) >= abs(y1 - y0)
            for i in range(n + 1):
                t = i / n
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                self.mul(x, y, 1 - depth, box)
                if i % stitch == 0:
                    self.mul(x + (0 if horiz else 1), y + (1 if horiz else 0), 1.10, box)

    def stitch_row(self, tile, v, u0=0.0, u1=1.0, gap=3):
        x0, y, box = self._px(tile, u0, v)
        x1, _, _ = self._px(tile, u1, v)
        for x in range(int(x0), int(x1)):
            self.mul(x, y, 0.86 if (x // gap) % 2 == 0 else 1.06, box)

    def shadow(self, tile, u, v, ru, rv, f):
        """Soft elliptical shadow (f < 1) or light (f > 1) centred at u, v."""
        tx, ty, w, h = TILES[tile]
        box = (tx * K, ty * K, (tx + w) * K, (ty + h) * K)
        for x in range(box[0], box[2]):
            for y in range(box[1], box[3]):
                uu, vv = (x / K - tx) / w, (y / K - ty) / h
                du = min(abs(uu - u), 1 - abs(uu - u)) / ru
                d = du * du + ((vv - v) / rv) ** 2
                if d < 1:
                    s = (1 - d) ** 2
                    self.mul(x, y, 1 + (f - 1) * s, box)

    def save(self, path):
        px = self.img.load()
        for x in range(self.w):
            for y in range(self.h):
                f = self.m[x][y]
                if f != 1.0:
                    c = px[x, y]
                    px[x, y] = tuple(max(0, min(255, int(ch * f))) for ch in c)
        self.img.save(path)


# ------------------------------------------------------------ mirroring
def _four(u):
    """A front-left u (0.25..0.5) -> front-left, front-right, back-left, back-right."""
    return (u, 1 - u, 0.5 - u, 0.5 + u)


def crease4(L, tile, pts, **kw):
    for k in range(4):
        L.crease(tile, [(_four(u)[k] % 1.0, v) for u, v in pts], **kw)


def sym2(L, tile, pts, fn="crease", **kw):
    """Sleeve strokes given near one side (u ~0.25): mirrored to the other side."""
    getattr(L, fn)(tile, pts, **kw)
    getattr(L, fn)(tile, [(1 - u, v) for u, v in pts], **kw)


# ------------------------------------------------------------ garments
def torso_common(L, armpit=0.30, hem=0.955, waist=(0.80, 0.90), heavy=1.0):
    t = "body"
    # side seams and the shoulder seam over the top
    for u in (0.25, 0.75):
        L.seam(t, [(u, armpit + 0.02), (u, 0.99)], depth=0.07, stitch=6)
    for u in (0.25, 0.75):
        L.seam(t, [(u - 0.09, 0.07), (u + 0.09, 0.07)], depth=0.07, stitch=6)
    # shadow under the arms and down the sides, the chest's shadow above the belly
    for u in (0.25, 0.75):
        L.shadow(t, u, armpit + 0.10, 0.07, 0.20, 0.80)
        L.shadow(t, u, 0.62, 0.05, 0.30, 0.90)
    L.shadow(t, 0.5, 0.43, 0.16, 0.05, 0.93)
    L.shadow(t, 0.5, 0.02, 0.10, 0.04, 0.85)           # under the collar
    L.shadow(t, 0.5, 0.18, 0.12, 0.10, 1.06)           # chest catches the light
    # folds pulling from the armpit across the chest and back
    for pts in ([(0.26, armpit), (0.31, armpit + 0.05), (0.37, armpit + 0.08)],
                [(0.27, armpit + 0.04), (0.32, armpit + 0.11), (0.36, armpit + 0.17)],
                [(0.27, armpit + 0.09), (0.30, armpit + 0.18), (0.31, armpit + 0.26)]):
        crease4(L, t, pts, depth=0.26 * heavy, lit=0.10)
    # long soft drape from the chest down the front
    crease4(L, t, [(0.42, 0.46), (0.43, 0.58), (0.41, 0.70)], depth=0.14 * heavy, lit=0.06, soft=5)
    # cloth bunching at the waist
    w0, w1 = waist
    for i, v in enumerate((w0, (w0 + w1) / 2, w1)):
        a = 0.02 * (i - 1)
        crease4(L, t, [(0.27 + a, v + 0.012), (0.33 - a, v - 0.008), (0.40, v + 0.010 - a * 0.3), (0.47 - a, v - 0.002)],
                depth=0.22 * heavy, lit=0.10)
    L.stitch_row(t, hem)
    L.seam(t, [(0.0, hem - 0.015), (1.0, hem - 0.015)], depth=0.08, stitch=99)


def tee(L):
    torso_common(L)
    s = "sleeve"
    # short sleeve: folds from the armpit side, stitched hem
    sym2(L, s, [(0.20, 0.35), (0.26, 0.50), (0.30, 0.66)])
    sym2(L, s, [(0.30, 0.30), (0.33, 0.45)], depth=0.14)
    L.seam(s, [(0.0, 0.14), (1.0, 0.14)], depth=0.10, stitch=5)    # set-in sleeve seam
    L.stitch_row(s, 0.86)
    L.shadow(s, 0.25, 0.75, 0.10, 0.25, 0.88)
    L.shadow(s, 0.75, 0.75, 0.10, 0.25, 0.88)


def hoodie(L):
    torso_common(L, waist=(0.80, 0.86), hem=0.985, heavy=1.25)
    t = "body"
    # the body blouses over the knit band: deep folds just above it
    for v in (0.855, 0.875):
        crease4(L, t, [(0.26, v), (0.32, v - 0.012), (0.40, v + 0.006), (0.49, v - 0.006)], depth=0.24, width=2)
    s = "sleeve"
    # set-in sleeve seam, elbow folds on the inside, bunching above the cuff
    L.seam(s, [(0.0, 0.10), (1.0, 0.10)], depth=0.10, stitch=5)
    for v in (0.50, 0.56, 0.62):
        sym2(L, s, [(0.14, v), (0.22, v + 0.025), (0.32, v)], depth=0.22)
    for i, v in enumerate((0.76, 0.80, 0.84)):
        for u0 in (0.0, 0.5):
            L.crease(s, [(u0 + 0.02, v), (u0 + 0.14, v + 0.012), (u0 + 0.27, v - 0.01), (u0 + 0.42, v + 0.006)],
                     depth=0.20)
    L.shadow(s, 0.25, 0.55, 0.12, 0.20, 0.86)
    L.shadow(s, 0.75, 0.55, 0.12, 0.20, 0.86)
    # the hood lying on the back: folds running down into it
    h = "body2"
    for u in (0.25, 0.42, 0.58, 0.75):
        L.crease(h, [(u, 0.15), (u + (0.5 - u) * 0.15, 0.55), (u + (0.5 - u) * 0.3, 0.85)], depth=0.18)
    L.shadow(h, 0.5, 0.95, 0.30, 0.15, 0.80)


def _long_sleeve(L, depth=1.0, cuff=0.80):
    s = "sleeve"
    L.seam(s, [(0.0, 0.10), (1.0, 0.10)], depth=0.08, stitch=5)
    for v in (0.50, 0.56, 0.62):
        sym2(L, s, [(0.14, v), (0.22, v + 0.025), (0.32, v)], depth=0.20 * depth)
    for v in (cuff - 0.04, cuff):
        for u0 in (0.0, 0.5):
            L.crease(s, [(u0 + 0.02, v), (u0 + 0.14, v + 0.012), (u0 + 0.27, v - 0.01), (u0 + 0.42, v + 0.006)],
                     depth=0.17 * depth)
    L.shadow(s, 0.25, 0.55, 0.12, 0.20, 0.88)
    L.shadow(s, 0.75, 0.55, 0.12, 0.20, 0.88)


def tank(L):
    t = "body"
    for u in (0.25, 0.75):
        L.seam(t, [(u, 0.30), (u, 0.99)], depth=0.06, stitch=6)
        L.shadow(t, u, 0.55, 0.05, 0.30, 0.90)
    L.shadow(t, 0.5, 0.45, 0.16, 0.05, 0.93)
    crease4(L, t, [(0.29, 0.36), (0.33, 0.44), (0.35, 0.52)], depth=0.16, soft=2)
    crease4(L, t, [(0.42, 0.50), (0.43, 0.62), (0.41, 0.72)], depth=0.12, lit=0.05, soft=5)
    for i, v in enumerate((0.80, 0.86)):
        a = 0.02 * i
        crease4(L, t, [(0.27 + a, v + 0.01), (0.34, v - 0.008), (0.41 - a, v + 0.008), (0.47, v)], depth=0.18)
    L.stitch_row(t, 0.955)


def sweat(L):
    torso_common(L, waist=(0.80, 0.86), hem=0.985, heavy=1.2)
    t = "body"
    for v in (0.855, 0.875):
        crease4(L, t, [(0.26, v), (0.32, v - 0.012), (0.40, v + 0.006), (0.49, v - 0.006)], depth=0.22, width=2)
    _long_sleeve(L, 1.1)


def shirt(L):
    torso_common(L, waist=(0.78, 0.86), hem=0.97, heavy=0.8)
    _long_sleeve(L, 0.85, cuff=0.78)


def suit(L):
    t = "body"
    for u in (0.25, 0.75):
        L.shadow(t, u, 0.40, 0.07, 0.20, 0.84)
    # wool hangs smooth: only soft pulls from the armpits and at the button
    crease4(L, t, [(0.27, 0.32), (0.32, 0.38), (0.36, 0.42)], depth=0.12, soft=4)
    crease4(L, t, [(0.44, 0.52), (0.47, 0.56)], depth=0.10, soft=3)
    s = "sleeve"
    for v in (0.52, 0.58):
        sym2(L, s, [(0.16, v), (0.24, v + 0.02), (0.32, v)], depth=0.12, soft=4)
    L.shadow(s, 0.25, 0.55, 0.12, 0.20, 0.90)
    L.shadow(s, 0.75, 0.55, 0.12, 0.20, 0.90)


def legs(L, heavy=1.0, stack=True):
    """Shorts and trousers: legs lofted downward, front at the tile edges,
    sides at 0.25 / 0.75, back in the middle. Thigh and shin share the tile."""
    t = "body"
    # front: pulls from the crotch (top) and creases at the knee (bottom of the thigh)
    for u0, sgn in ((0.0, 1), (1.0, -1)):
        for k in range(3):
            L.crease(t, [(u0 + sgn * 0.02, 0.06 + k * 0.05), (u0 + sgn * 0.10, 0.10 + k * 0.05),
                         (u0 + sgn * 0.16, 0.12 + k * 0.05)], depth=0.18 * heavy)
        for k in range(2):
            L.crease(t, [(u0 + sgn * 0.01, 0.80 + k * 0.05), (u0 + sgn * 0.09, 0.82 + k * 0.05),
                         (u0 + sgn * 0.15, 0.80 + k * 0.05)], depth=0.16 * heavy)
    # back of the knee
    for k in range(3):
        L.crease(t, [(0.40, 0.84 + k * 0.035), (0.5, 0.85 + k * 0.035), (0.60, 0.84 + k * 0.035)],
                 depth=0.18 * heavy)
    for u in (0.25, 0.75):
        L.shadow(t, u, 0.5, 0.06, 0.5, 0.92)
    L.shadow(t, 0.5, 0.05, 0.15, 0.08, 0.85)
    if stack:
        L.stitch_row(t, 0.95)


GARMENTS = {"tee": tee, "hoodie": hoodie, "tank": tank, "sweat": sweat, "shirt": shirt, "suit": suit,
            "legs": legs, "trousers": lambda L: legs(L, 0.7)}
