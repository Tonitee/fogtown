"""Paints the protagonist's starting clothes (cuts shell, denim and hitop in
tools/hero/hero_v2.py) in the layout of cloth.py, at 512 px:
models/hero/clothes/{tech_jacket,blue_jeans,black_sneakers}.png
Needs Pillow and numpy:  python3 tools/hero/paint_hero_wear.py <repo_root>

u runs round each part. Jacket body: his back at 0/1, his left at 0.25, the
front at 0.5. Sleeves and jeans legs: the front at 0/1, +x at 0.25, the back
at 0.5. Shoes: the toe at 0/1, the heel at 0.5.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cloth import SIZE, TILES, ORDER, swatch_px  # noqa: E402

K = 4
CHARCOAL = (0.178, 0.187, 0.205)
SLATE = (0.315, 0.345, 0.375)
BLACK = (0.075, 0.078, 0.088)
ORANGE = (0.86, 0.43, 0.12)
DENIM = (0.190, 0.285, 0.440)
THREAD = (0.72, 0.50, 0.24)


def sm(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Tile:
    """One tile, painted in fractions u (round) and v (down), with the real
    size of the cloth it covers (w x h metres) so strokes keep their width."""

    def __init__(self, name, base, size, seed=1, grain=0.05, light=(1.10, 0.24)):
        _, _, w, h = TILES[name]
        self.name, self.w, self.h = name, w * K, h * K
        self.u, self.v = np.meshgrid((np.arange(self.w) + 0.5) / self.w, (np.arange(self.h) + 0.5) / self.h)
        self.sx, self.sy = size
        r = np.random.default_rng(seed)
        self.r = r
        self.c = np.broadcast_to(np.array(base, float), (self.h, self.w, 3)).copy()
        self.f = (light[0] - light[1] * self.v) * (1 + grain * (r.random((self.h, self.w)) - 0.5) * 2)
        # soft tone changes over the cloth
        lo = np.array(Image.fromarray((r.random((9, 9)) * 255).astype(np.uint8)).resize((self.w, self.h), Image.BICUBIC)) / 255.0
        self.f *= 1 + 0.10 * (lo - 0.5)

    def fill(self, mask, col, a=1.0):
        m = (np.asarray(mask, float) * a)[..., None]
        self.c = self.c * (1 - m) + np.array(col, float) * m

    def dist(self, pts, wrap=True):
        """(distance in metres, signed height above the line, place along it)."""
        best = np.full(self.u.shape, 9.0)
        sign, along = np.zeros_like(best), np.zeros_like(best)
        shifts = (-1, 0, 1) if wrap else (0,)
        n = len(pts) - 1
        for sh in shifts:
            for i, ((u0, v0), (u1, v1)) in enumerate(zip(pts, pts[1:])):
                px, py = (self.u + sh - u0) * self.sx, (self.v - v0) * self.sy
                dx, dy = (u1 - u0) * self.sx, (v1 - v0) * self.sy
                t = np.clip((px * dx + py * dy) / (dx * dx + dy * dy + 1e-12), 0, 1)
                ex, ey = px - t * dx, py - t * dy
                d = np.hypot(ex, ey)
                m = d < best
                best = np.where(m, d, best)
                sign = np.where(m, ey if abs(dx) >= abs(dy) else ex * np.sign(dx or 1), sign)
                along = np.where(m, (i + t) / n, along)
        return best, sign, along

    def crease(self, pts, depth=0.30, lit=0.16, wide=0.012):
        d, s, t = self.dist(pts)
        k = np.sin(np.pi * np.clip(t, 0, 1)) ** 0.7
        self.f *= 1 - depth * k * np.exp(-(d / (wide * 0.55)) ** 2)
        self.f *= 1 + lit * k * np.exp(-((d - wide * 0.9) / (wide * 0.6)) ** 2) * (s < 0)
        self.f *= 1 - 0.35 * depth * k * np.exp(-((d - wide) / (wide * 0.9)) ** 2) * (s >= 0)

    def seam(self, pts, depth=0.42, wide=0.0022, stitch=None, off=0.006, gap=0.010, lit=0.10):
        d, s, _ = self.dist(pts)
        self.f *= 1 - depth * np.exp(-(d / wide) ** 2)
        self.f *= 1 + lit * np.exp(-((d - wide * 2.2) / wide) ** 2)
        if stitch is not None:
            run = (np.floor((self.u * self.sx + self.v * self.sy) / (gap / 2)) % 2) == 0
            self.fill((np.abs(d - off) < 0.0017) * run, stitch, 0.75)

    def glow(self, u, v, ru, rv, f):
        du = np.minimum(np.abs(self.u - u), 1 - np.abs(self.u - u)) / ru
        d = du ** 2 + ((self.v - v) / rv) ** 2
        self.f *= 1 + (f - 1) * np.exp(-d)

    def line(self, pts, wide, col, a=1.0):
        d, _, _ = self.dist(pts)
        self.fill(sm(wide / 2 - d, -0.0012, 0.0012), col, a)

    def image(self):
        return np.clip(self.c * self.f[..., None], 0, 1)


def save(root, name, tiles):
    out = np.zeros((SIZE * K, SIZE * K, 3))
    for t in tiles:
        x, y, _, _ = TILES[t.name]
        im = t.image()
        out[y * K:y * K + t.h, x * K:x * K + t.w] = im
        sx, sy = swatch_px(t.name)
        out[sy * K:(sy + 8) * K, sx * K:(sx + 8) * K] = im[t.h // 4: t.h // 2].mean(axis=(0, 1))
    path = os.path.join(root, "models", "hero", "clothes", name + ".png")
    Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(path)
    print("wrote", path)


def mirror(fn, pts, about=0.5, **kw):
    fn(pts, **kw)
    fn([(2 * about - u, v) for u, v in pts], **kw)


def jacket(root):
    vz = lambda z: (1.50 - z) / 0.66  # noqa: E731
    b = Tile("body", CHARCOAL, (1.24, 0.66), 3, 0.035)
    q = np.linspace(0, 1, 2001)                    # undo hero_v2.front_warp
    b.u = np.interp(b.u, q + 0.5 * np.sin(4 * np.pi * q) / (4 * np.pi), q)
    u, v = b.u, b.v
    # slate yoke: a shaped panel over the shoulders, dipping to a point in front and behind
    au = np.abs(np.mod(u + 0.25, 0.5) - 0.25) * 4                 # 0 at front/back centre, 1 at the sides
    yoke = vz(1.335) + 0.075 * (1 - au) ** 1.2 * 0.6 - 0.030 * au
    front = np.abs(u - 0.5) < 0.25
    yoke = np.where(front, yoke - 0.02, yoke + 0.035)
    b.fill(sm(yoke - v, -0.002, 0.002), SLATE)
    d = np.abs(v - yoke) * 0.66
    b.f *= 1 - 0.40 * np.exp(-(d / 0.0024) ** 2)
    b.f *= 1 + 0.12 * np.exp(-((d - 0.007) / 0.003) ** 2)
    # darker stretch panels down the sides
    side = np.minimum(np.abs(u - 0.25), np.abs(u - 0.75))
    pan = 0.040 + 0.028 * sm(v, 0.35, 0.95)
    b.fill(sm(pan - side, -0.002, 0.002) * (v > vz(1.36)) * (v < vz(0.884)), BLACK, 0.65)
    b.f *= 1 - 0.32 * np.exp(-((side - pan) * 1.24 / 0.0024) ** 2) * (v > vz(1.36))
    # hand pockets: slanted welts with a taped edge and an orange pull
    for s in (1, -1):
        q = lambda x: 0.5 + s * x  # noqa: E731
        b.line([(q(0.105), vz(1.075)), (q(0.150), vz(0.955))], 0.020, BLACK)
        b.line([(q(0.1135), vz(1.075)), (q(0.1585), vz(0.955))], 0.0035, SLATE)
        b.line([(q(0.104), vz(1.080)), (q(0.107), vz(1.058))], 0.0075, ORANGE)
    # back: a reflective bar under the yoke, a centre vent seam
    for u0 in (0.0, 1.0):
        b.line([(u0 - 0.052, vz(1.262)), (u0 + 0.052, vz(1.262))], 0.011, (0.46, 0.48, 0.50))
    b.seam([(0.0, vz(1.235)), (0.0, vz(0.885))], depth=0.30)
    # the open throat: a dark T-shirt in the V above the zip
    ax = np.abs(u - 0.5) * 1.24
    vee = sm(0.060 * sm(vz(1.385) - v, 0.0, 0.16) - ax, -0.002, 0.002) * (v < vz(1.385))
    b.fill(vee, (0.085, 0.09, 0.10))
    b.f *= 1 - 0.35 * vee
    # hem band: ribbed stretch with a drawcord eyelet each side
    band = v > vz(0.884)
    b.fill(band, BLACK)
    b.f *= np.where(band, 0.88 + 0.22 * (np.sin(u * 1.24 / 0.0095 * 2 * np.pi) > 0), 1)
    b.seam([(0, vz(0.884)), (1, vz(0.884))], depth=0.5, wide=0.004)
    # wear and weight: pulls from the armpits, drape, cloth bunching over the band
    for pts in ([(0.285, vz(1.375)), (0.33, vz(1.33)), (0.40, vz(1.300))], [(0.29, vz(1.33)), (0.335, vz(1.265)), (0.375, vz(1.205))],
                [(0.30, vz(1.28)), (0.325, vz(1.19)), (0.34, vz(1.10))], [(0.43, vz(1.20)), (0.415, vz(1.10)), (0.43, vz(1.0))]):
        for base in (0.5, 0.0):
            for s in (1, -1):
                b.crease([(base + (0.5 - x) * s, y) for x, y in pts], depth=0.30, lit=0.18, wide=0.013)
    for i, z in enumerate((0.905, 0.925, 0.950)):
        for j in range(7):
            u0 = (j + 0.37 * i) / 7 + 0.015
            b.crease([(u0, vz(z)), (u0 + 0.045, vz(z + 0.010)), (u0 + 0.095, vz(z - 0.003))], depth=0.30 - 0.05 * i, lit=0.17, wide=0.009)
    for uu in (0.25, 0.75):
        b.glow(uu, vz(1.30), 0.055, 0.13, 0.72)
    b.glow(0.5, vz(1.38), 0.16, 0.06, 1.08)
    b.glow(0.5, vz(1.17), 0.18, 0.06, 0.92)

    s_ = Tile("sleeve", CHARCOAL, (0.50, 0.52), 5, 0.035)
    u, v = s_.u, s_.v
    s_.fill(sm(0.245 - v + 0.02 * np.cos(4 * np.pi * u), -0.003, 0.003), SLATE)
    line = 0.245 + 0.02 * np.cos(4 * np.pi * u)
    s_.fill(np.abs(v - line - 0.006) < 0.0075, ORANGE)
    s_.f *= 1 - 0.35 * np.exp(-((v - line - 0.019) / 0.005) ** 2)
    s_.seam([(0, 0.105), (1, 0.105)], depth=0.35)
    # articulated elbow: a darker panel with two darts
    elb = sm(1 - ((u - 0.5) / 0.20) ** 2 - ((v - 0.60) / 0.15) ** 2, -0.03, 0.03)
    s_.fill(elb, BLACK, 0.8)
    s_.seam([(0.30, 0.60), (0.36, 0.48), (0.5, 0.45), (0.64, 0.48), (0.70, 0.60), (0.64, 0.72), (0.5, 0.75), (0.36, 0.72), (0.30, 0.60)], depth=0.35)
    for vv in (0.50, 0.555, 0.61):
        for base in (0.0, 1.0):
            for s in (1, -1):
                s_.crease([(base + s * 0.02, vv + 0.01), (base + s * 0.13, vv - 0.012), (base + s * 0.24, vv + 0.012)], depth=0.34, lit=0.18, wide=0.010)
    for i, vv in enumerate((0.86, 0.905, 0.95)):
        for u0 in (0.05, 0.38, 0.70):
            s_.crease([(u0 + 0.1 * i, vv), (u0 + 0.1 + 0.1 * i, vv - 0.013), (u0 + 0.24 + 0.1 * i, vv + 0.007)], depth=0.32, lit=0.18, wide=0.009)
    s_.crease([(0.12, 0.27), (0.20, 0.36), (0.24, 0.46)], depth=0.20, lit=0.10)
    s_.crease([(0.88, 0.27), (0.80, 0.36), (0.76, 0.46)], depth=0.20, lit=0.10)

    c = Tile("body2", CHARCOAL, (0.60, 0.11), 7, 0.035, (1.06, 0.18))
    c.seam([(0, 0.13), (1, 0.13)], depth=0.35, wide=0.002)
    c.seam([(0, 0.80), (1, 0.80)], depth=0.40, wide=0.002)
    rib = Tile("rib", BLACK, (0.30, 0.03), 8)
    rib.f *= 0.85 + 0.3 * (np.sin(rib.u * 32 * 2 * np.pi) > 0)
    dark = Tile("dark", (0.062, 0.064, 0.072), (0.3, 0.3), 9)
    trim = Tile("trim", ORANGE, (0.05, 0.05), 10, 0.03)
    flap = Tile("x1", (0.120, 0.127, 0.142), (0.037, 0.55), 11)
    flap.seam([(0.80, 0), (0.80, 1)], depth=0.30, wide=0.0014)
    flap.fill(np.abs(flap.u - 0.16) < 0.07, (0.42, 0.43, 0.45), 0.8)
    flap.f *= np.where((np.abs(flap.u - 0.16) < 0.07) & (np.sin(flap.v * 90 * 2 * np.pi) > 0), 0.6, 1)
    pk = Tile("x2", (0.205, 0.228, 0.252), (0.19, 0.11), 12)
    pk.fill(np.abs(pk.v - 0.17) < 0.045, BLACK)
    save(root, "tech_jacket", [b, s_, c, rib, dark, trim, flap, pk])


def jeans(root):
    L = Tile("body", DENIM, (0.56, 0.865), 21, 0.07, (1.06, 0.16))
    u, v = L.u, L.v
    twill = np.sin((u * L.w + v * L.h) * 2 * np.pi / 4)
    slub = np.random.default_rng(4).random((1, L.w)).repeat(L.h, 0)
    L.f *= (1 + 0.045 * twill) * (0.95 + 0.10 * slub)
    # fading: thighs, knees and shins worn lighter, the seams and the back darker
    for base in (0.0,):
        L.glow(base, 0.30, 0.13, 0.17, 1.38)
        L.glow(base, 0.50, 0.12, 0.05, 1.24)
        L.glow(base, 0.72, 0.09, 0.14, 1.12)
    L.glow(0.5, 0.62, 0.12, 0.14, 1.12)
    L.glow(0.5, 0.48, 0.12, 0.04, 0.84)
    for uu in (0.25, 0.75):
        L.glow(uu, 0.5, 0.05, 0.9, 0.84)
        L.seam([(uu, 0.0), (uu, 1.0)], depth=0.40, stitch=THREAD, off=0.007)
    # whiskers at the hip, knee folds, honeycombs behind, stacking at the hem
    for base in (0.0, 1.0):
        for s in (1, -1):
            r = np.random.default_rng(40 + int(base * 2) + s)
            for i in range(3):
                j = r.uniform(-0.012, 0.012, 4)
                L.crease([(base + s * 0.02, 0.080 + 0.040 * i + j[0]), (base + s * (0.10 + j[1]), 0.105 + 0.042 * i), (base + s * (0.19 + j[2]), 0.090 + 0.050 * i + j[3])],
                         depth=0.17, lit=0.14, wide=0.012)
            for vv in ((0.455, 0.515, 0.555) if (s > 0) else (0.475, 0.535)):
                j = r.uniform(-0.012, 0.012, 4)
                L.crease([(base + s * (0.02 + j[0]), vv + j[1]), (base + s * 0.11, vv + 0.010), (base + s * (0.21 + j[2] * 2), vv - 0.012 + j[3])], depth=0.18, lit=0.13, wide=0.013)
    for i in range(5):
        vv = 0.435 + 0.032 * i
        L.crease([(0.37 + 0.02 * (i % 2), vv + 0.008), (0.47, vv - 0.004), (0.62 - 0.02 * (i % 2), vv + 0.010)], depth=0.32, lit=0.20, wide=0.010)
    for i, vv in enumerate((0.835, 0.868, 0.900, 0.935)):
        for j in range(3):
            u0 = (j + 0.45 * (i % 2)) / 3
            L.crease([(u0, vv), (u0 + 0.10, vv + 0.012), (u0 + 0.24, vv - 0.004)], depth=0.27, lit=0.15, wide=0.010)
    L.crease([(0.14, 0.18), (0.16, 0.28), (0.13, 0.38)], depth=0.16, lit=0.08)
    L.crease([(0.86, 0.60), (0.84, 0.70), (0.87, 0.80)], depth=0.16, lit=0.08)
    L.seam([(0, 0.978), (1, 0.978)], depth=0.25, stitch=THREAD, off=0.004)
    # seat: his front at u 0.5; the jacket covers most of it, but not a T-shirt or a crouch
    S = Tile("body2", DENIM, (0.95, 0.19), 22, 0.07, (1.04, 0.16))
    S.f *= 1 + 0.045 * np.sin((S.u * S.w + S.v * S.h) * 2 * np.pi / 4)
    S.fill(S.v < 0.215, (0.105, 0.075, 0.055))                         # brown leather belt
    S.f *= np.where(S.v < 0.215, 0.95, 1)
    S.seam([(0, 0.225), (1, 0.225)], depth=0.45, wide=0.003)
    S.fill((np.abs(S.u - 0.5) < 0.025) & (S.v < 0.20) & (S.v > 0.02), (0.62, 0.61, 0.57))
    S.fill((np.abs(S.u - 0.5) < 0.015) & (S.v < 0.15) & (S.v > 0.07), (0.105, 0.075, 0.055))
    for uu in (0.09, 0.27, 0.40, 0.60, 0.73, 0.91):
        S.fill((np.abs(S.u - uu) < 0.008) & (S.v < 0.27), DENIM, 0.95)
    S.seam([(0.5, 0.23), (0.5, 1.0)], depth=0.35, stitch=THREAD, off=0.006)
    S.seam([(0.0, 0.23), (0.0, 1.0)], depth=0.35, stitch=THREAD, off=0.006)
    for s in (1, -1):
        S.seam([(0.5 + s * 0.10, 0.23), (0.5 + s * 0.125, 0.42), (0.5 + s * 0.21, 0.52)], depth=0.35, stitch=THREAD, off=0.005)
        S.seam([(0.5 + s * 0.47, 0.36), (0.5 + s * 0.35, 0.36), (0.5 + s * 0.35, 0.80), (0.5 + s * 0.41, 0.90), (0.5 + s * 0.47, 0.80), (0.5 + s * 0.47, 0.36)], depth=0.30, stitch=THREAD, off=0.005)
    dark = Tile("dark", (0.125, 0.180, 0.285), (0.3, 0.3), 23)
    save(root, "blue_jeans", [L, S, dark])


def sneakers(root):
    U = Tile("body", (0.082, 0.084, 0.092), (0.70, 0.13), 31, 0.07, (1.25, 0.35))
    u, v = U.u, U.v
    au = np.minimum(u, 1 - u) * 2                                     # 0 toe .. 1 heel
    toe = sm(0.20 - au - 0.10 * (0.8 - v), -0.01, 0.01)
    U.fill(toe, (0.060, 0.061, 0.068))
    U.fill(sm(au - 0.80 - 0.05 * (0.5 - v), -0.01, 0.01), (0.050, 0.051, 0.058))
    # mesh quarter, a stitched overlay swept from the laces to the heel
    mesh = (np.sin(u * 700) * np.sin(v * 150) > 0.35) * (au > 0.24) * (au < 0.78)
    U.f *= 1 - 0.30 * mesh
    for s in (1, -1):
        b = 0.0 if s > 0 else 1.0
        U.line([(b + s * 0.13, 0.95), (b + s * 0.22, 0.62), (b + s * 0.30, 0.42), (b + s * 0.40, 0.36)], 0.014, (0.165, 0.170, 0.185))
        U.seam([(b + s * 0.10, 1.0), (b + s * 0.115, 0.70), (b + s * 0.085, 0.45)], depth=0.35, wide=0.0025)
        U.seam([(b + s * 0.39, 1.0), (b + s * 0.41, 0.30)], depth=0.35, wide=0.0025)
        U.seam([(b + s * 0.07, 0.50), (b + s * 0.14, 0.12)], depth=0.45, wide=0.003)
    U.fill((np.abs(u - 0.5) < 0.012) & (v < 0.35) & (v > 0.05), ORANGE)       # heel pull
    U.f *= 1 + 0.45 * np.exp(-((v - 0.80) / 0.05) ** 2) * (au < 0.20)          # light on the toe
    U.f *= 1 - 0.45 * np.exp(-((v - 1.0) / 0.05) ** 2)
    sole = Tile("x3", (0.155, 0.158, 0.168), (0.70, 0.04), 32, 0.05, (1.25, 0.5))
    sole.f *= np.where((sole.v > 0.72) & (np.sin(sole.u * 60 * 2 * np.pi) > 0), 0.6, 1)
    sole.f *= 1 - 0.4 * np.exp(-((sole.v - 0.42) / 0.05) ** 2)
    save(root, "black_sneakers", [U, sole, Tile("x2", (0.07, 0.07, 0.075), (0.1, 0.1), 33), Tile("dark", (0.045, 0.045, 0.05), (0.1, 0.1), 34),
                                  Tile("trim", (0.21, 0.215, 0.23), (0.05, 0.05), 35)])


if __name__ == "__main__":
    r = sys.argv[1] if len(sys.argv) > 1 else "."
    jacket(r)
    jeans(r)
    sneakers(r)
