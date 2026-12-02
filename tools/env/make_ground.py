"""Paints the tileable street-surface textures (16 px per metre, PS1-style).

    python3 tools/env/make_ground.py <repo_root>

Writes models/env/ground/*.png. Every texture wraps seamlessly so the ground
shader can repeat it in world space:
  road.png       128x64  one 8 m wide two-lane road x 4 m: gutters, worn wheel
                         tracks, dashed yellow centre line (road runs along v)
  asphalt.png     64x64  4 m of plain patched asphalt (the crossing)
  crosswalk.png  128x48  zebra crossing, 8 m wide x 3 m
  sidewalk.png    48x48  3 m of concrete slabs (1.5 m), cracks and gum stains
  kerb.png        16x16  granite kerb stone, 1 m (wraps along the street)
  lot.png         64x64  4 m of trampled dirt, gravel and grass tufts
"""
import math
import os
import random
import sys

from PIL import Image

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
OUT = os.path.join(ROOT, "models", "env", "ground")


def clamp(v):
    return max(0, min(255, int(v)))


def shade(c, f):
    return tuple(clamp(v * f) for v in c[:3])


def mix(a, b, t):
    return tuple(clamp(a[i] + (b[i] - a[i]) * t) for i in range(3))


def tile_noise(w, h, cell, seed):
    """Smooth value noise that wraps at the image edges. Returns f(x, y) in 0..1."""
    rnd = random.Random(seed)
    gw, gh = max(1, w // cell), max(1, h // cell)
    grid = [[rnd.random() for _ in range(gw)] for _ in range(gh)]

    def f(x, y):
        fx, fy = x / cell, y / cell
        x0, y0 = int(math.floor(fx)), int(math.floor(fy))
        tx, ty = fx - x0, fy - y0
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = grid[y0 % gh][x0 % gw]
        b = grid[y0 % gh][(x0 + 1) % gw]
        c = grid[(y0 + 1) % gh][x0 % gw]
        d = grid[(y0 + 1) % gh][(x0 + 1) % gw]
        return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty
    return f


class Tex:
    def __init__(self, w, h):
        self.img = Image.new("RGB", (w, h))
        self.px = self.img.load()
        self.w, self.h = w, h

    def put(self, x, y, c):
        self.px[x % self.w, y % self.h] = c[:3]

    def get(self, x, y):
        return self.px[x % self.w, y % self.h]


ASPHALT = (74, 74, 76)


def asphalt_base(t, seed, base=ASPHALT):
    rnd = random.Random(seed)
    big = tile_noise(t.w, t.h, 16, seed)
    small = tile_noise(t.w, t.h, 4, seed + 1)
    for y in range(t.h):
        for x in range(t.w):
            f = 0.86 + 0.16 * big(x, y) + 0.1 * small(x, y) + (rnd.random() - 0.5) * 0.12
            c = shade(base, f)
            if rnd.random() < 0.025:
                c = shade(base, 1.15)     # aggregate stones catching light
            t.put(x, y, c)
    # darker tar-sealed cracks and a patch or two
    for _ in range(3):
        x, y = rnd.randrange(t.w), rnd.randrange(t.h)
        for _ in range(rnd.randint(10, 26)):
            t.put(x, y, shade(base, 0.6))
            x += rnd.choice((-1, 0, 1))
            y += rnd.choice((0, 1, 1))
    px, py = rnd.randrange(t.w), rnd.randrange(t.h)
    for y in range(rnd.randint(6, 12)):
        for x in range(rnd.randint(8, 16)):
            t.put(px + x, py + y, shade(t.get(px + x, py + y), 0.82))


def road():
    t = Tex(128, 64)
    asphalt_base(t, 3)
    for y in range(t.h):
        for x in range(t.w):
            c = t.get(x, y)
            # gutters: darker, wetter strips along both kerbs
            g = min(x, t.w - 1 - x)
            if g < 5:
                c = shade(c, 0.72 + g * 0.04)
            # polished wheel tracks in the middle of each lane
            for lane in (32, 96):
                for track in (-11, 11):
                    d = abs(x - (lane + track))
                    if d < 4:
                        c = shade(c, 1.06 - d * 0.012)
            t.put(x, y, c)
    # dashed yellow centre line: 2 m dash, 2 m gap, worn at the edges
    rnd = random.Random(8)
    for y in range(0, 32):
        for x in (63, 64):
            if rnd.random() < 0.85:
                t.put(x, y, mix((196, 164, 64), t.get(x, y), rnd.random() * 0.3))
    # faded white edge lines
    for y in range(t.h):
        for x in (7, 120):
            if rnd.random() < 0.6:
                t.put(x, y, mix((170, 168, 160), t.get(x, y), 0.45))
    return t


def asphalt():
    t = Tex(64, 64)
    asphalt_base(t, 5)
    return t


def crosswalk():
    t = Tex(128, 48)
    asphalt_base(t, 9)
    rnd = random.Random(10)
    wear = tile_noise(t.w, t.h, 6, 11)
    for x in range(t.w):
        stripe = (x // 8) % 2 == 0 and 4 <= x < t.w - 4
        if not stripe:
            continue
        for y in range(4, t.h - 4):
            worn = wear(x, y) > 0.72       # patches where tyres wore the paint off
            if not worn and rnd.random() < 0.97:
                t.put(x, y, shade((188, 186, 176), 0.94 + rnd.random() * 0.08))
    return t


def sidewalk():
    t = Tex(48, 48)
    rnd = random.Random(21)
    base = (128, 125, 118)
    n = tile_noise(48, 48, 8, 22)
    for y in range(48):
        for x in range(48):
            slab = (x // 24) * 2 + (y // 24)
            f = 0.92 + 0.08 * n(x, y) + (rnd.random() - 0.5) * 0.08 + [0.0, 0.03, -0.03, 0.01][slab]
            c = shade(base, f)
            if x % 24 == 0 or y % 24 == 0:
                c = shade(base, 0.62)               # joints between slabs
            elif x % 24 == 1 or y % 24 == 1:
                c = shade(base, 1.08)               # slab edge highlight
            t.put(x, y, c)
    # a crack and some old chewing-gum spots
    x, y = 30, 3
    for _ in range(22):
        t.put(x, y, shade(base, 0.6))
        x += rnd.choice((-1, 0, 1))
        y += 1
    for _ in range(7):
        t.put(rnd.randrange(48), rnd.randrange(48), (88, 86, 82))
    return t


def kerb():
    t = Tex(16, 16)
    rnd = random.Random(31)
    base = (150, 148, 140)
    for y in range(16):
        for x in range(16):
            c = shade(base, 0.92 + rnd.random() * 0.14)
            if x == 0:
                c = shade(base, 0.6)                # joint every metre
            t.put(x, y, c)
    return t


def lot():
    t = Tex(64, 64)
    rnd = random.Random(41)
    big = tile_noise(64, 64, 16, 42)
    mid = tile_noise(64, 64, 8, 43)
    dirt, dry, grass = (82, 72, 58), (104, 96, 76), (70, 82, 52)
    for y in range(64):
        for x in range(64):
            g = big(x, y)
            c = mix(dirt, dry, mid(x, y))
            if g > 0.6:
                c = mix(c, grass, min(1, (g - 0.6) * 3))
            c = shade(c, 0.9 + rnd.random() * 0.18)
            if rnd.random() < 0.05:
                c = (122, 116, 104)                 # gravel
            t.put(x, y, c)
    for _ in range(40):                             # grass blades in the green patches
        x, y = rnd.randrange(64), rnd.randrange(64)
        if big(x, y) > 0.55:
            for i in range(rnd.randint(2, 4)):
                t.put(x, y - i, shade(grass, 1.15 + i * 0.05))
    return t


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in (("road", road), ("asphalt", asphalt), ("crosswalk", crosswalk),
                     ("sidewalk", sidewalk), ("kerb", kerb), ("lot", lot)):
        fn().img.save(os.path.join(OUT, f"{name}.png"))
    print("ground textures written to", OUT)


if __name__ == "__main__":
    main()
