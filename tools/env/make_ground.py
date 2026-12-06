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
  cobble.png      64x64  4 m of old granite setts with grass in the joints
                         (the port's quay apron, Antonio's reference photo)
  bike_lane.png   32x64  2 m two-way bike lane x 4 m: red asphalt, white edge
                         lines, dashed white centre line (runs along v)
  bike_lane_mark.png 64x128  the same 4 m (at 32 px/m) with a white bike symbol and an
                         arrow each way (one every 24 m along the lane)
  grass.png      64x64  4 m of rough, muted park grass with dry straw patches and
                         a few clover/dirt specks (the 4th district's parkland)
  water.png     128x128  8 m of murky river: olive-brown water, ripple crests
                         stretched along the flow (x), sky glints, foam flecks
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


def grass():
    """Rough municipal grass, not lawn-green: muted olive with dry straw
    patches, darker clumps and the odd bare speck. Tiles every 4 m."""
    t = Tex(64, 64)
    rnd = random.Random(71)
    big = tile_noise(64, 64, 16, 72)
    mid = tile_noise(64, 64, 8, 73)
    green, olive, straw = (66, 80, 46), (84, 90, 56), (112, 104, 70)
    for y in range(64):
        for x in range(64):
            c = mix(green, olive, mid(x, y))
            g = big(x, y)
            if g > 0.66:
                c = mix(c, straw, min(1, (g - 0.66) * 2.5))
            c = shade(c, 0.88 + rnd.random() * 0.2)
            if rnd.random() < 0.012:
                c = (92, 80, 62)                    # bare earth speck
            t.put(x, y, c)
    for _ in range(90):                             # blades: short vertical strokes
        x, y = rnd.randrange(64), rnd.randrange(64)
        base = t.get(x, y)
        for i in range(rnd.randint(2, 3)):
            t.put(x, y - i, shade(base, 1.12 + i * 0.06))
        t.put(x, y + 1, shade(base, 0.75))
    return t


def cobble():
    """Grey-brown granite setts in staggered rows, grass growing in the
    joints, thicker where the big noise says nobody walks."""
    t = Tex(64, 64)
    rnd = random.Random(61)
    weeds = tile_noise(64, 64, 16, 62)
    wet = tile_noise(64, 64, 32, 63)
    sw, sh = 4, 3                                   # one sett = 4 x 3 px (25 x 19 cm)
    stones = {}
    for y in range(64):
        row = y // sh
        for x in range(64):
            xs = x + (2 if row % 2 else 0)
            key = ((xs // sw) % (64 // sw), row)
            if key not in stones:
                f = 0.78 + rnd.random() * 0.34
                tint = rnd.choice([(112, 106, 98), (100, 98, 96), (120, 112, 100), (94, 90, 86)])
                stones[key] = shade(tint, f)
            c = stones[key]
            jx, jy = xs % sw == 0, y % sh == 0
            if jx or jy:
                g = weeds(x, y)
                if g > 0.42 or rnd.random() < 0.25:
                    c = mix((58, 74, 40), (88, 102, 56), rnd.random())   # grass in the joint
                else:
                    c = (52, 50, 46)
            elif xs % sw == 1 and y % sh == 1:
                c = shade(c, 1.12)                  # worn, lit top edge
            c = shade(c, 0.85 + 0.15 * wet(x, y))   # damp, darker patches
            t.put(x, y, c)
    for _ in range(30):                             # tufts spilling over the stones
        x, y = rnd.randrange(64), rnd.randrange(64)
        if weeds(x, y) > 0.5:
            for i in range(rnd.randint(1, 3)):
                t.put(x + rnd.randint(-1, 1), y - i, (76 + i * 8, 94 + i * 8, 48))
    return t


LANE_RED = (124, 62, 52)


def bike_lane(mark=False):
    """Two-way lane, 2 m (32 px) across, 4 m (64 px) along. Painted red
    asphalt like the city's bike lanes along the waterfront, worn where the
    tyres run, white edge lines, a dashed white centre line."""
    t = Tex(32, 64)
    asphalt_base(t, 91 if not mark else 92, LANE_RED)
    rnd = random.Random(93 if not mark else 94)
    paint = (188, 184, 172)
    for y in range(t.h):
        for x in range(t.w):
            c = t.get(x, y)
            if x in (8, 9, 22, 23):                  # darker, polished tyre tracks
                c = shade(c, 0.93)
            if x in (1, 30) and rnd.random() < 0.85:
                c = mix(paint, c, rnd.random() * 0.3)
            if x in (15, 16) and y % 32 < 16 and rnd.random() < 0.85:
                c = mix(paint, c, rnd.random() * 0.3)
            t.put(x, y, c)
    if mark:
        # The marking is painted at twice the ground's resolution (32 px/m)
        # so the symbol keeps its shape; the asphalt under it is the same
        # 16 px/m texture blown up.
        big = Tex(64, 128)
        for y in range(128):
            for x in range(64):
                big.put(x, y, t.get(x // 2, y // 2))
        t = big
        # a white bike symbol and an arrow in each half, laid along the lane
        # so they read upright to someone riding that half (right-hand
        # traffic: the +u half rides toward +v, the other half toward -v)
        def dot(x, y):     # a 2 x 2 px brush (6 cm): stencil paint is thick
            for ox in (0, 1):
                for oy in (0, 1):
                    if rnd.random() < 0.95:
                        px, py = int(x) + ox, int(y) + oy
                        t.put(px, py, mix(paint, t.get(px, py), 0.12))

        def line(a, b):
            n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) * 2 + 1
            for k in range(n + 1):
                dot(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n)

        for half, sgn in ((0, -1), (1, 1)):
            # painted side-on, stretched along the lane (like real lane
            # stencils): wheels side by side across the half, the top of the
            # bike pointing the way you ride
            cx = half * 32 + 16
            base = 16 if sgn > 0 else 112
            f = lambda u, h: (cx + u * 2 * sgn, base + h * 4.0 * sgn)   # noqa: E731
            for wu in (-3.8, 3.8):
                for k in range(64):
                    ang = 2 * math.pi * k / 64
                    dot(*f(wu + math.cos(ang) * 2.6, 3 + math.sin(ang) * 2.6))
            line(f(-3.8, 3), f(0, 3))            # chain stay
            line(f(0, 3), f(-1.5, 7.5))          # seat tube
            line(f(-3, 8), f(-0.5, 8))           # saddle
            line(f(0, 3), f(3, 7))               # down tube
            line(f(-1.2, 6.5), f(3, 7))          # top tube
            line(f(3.8, 3), f(3, 8.5))           # fork and stem
            line(f(3, 8.5), f(4.5, 9))           # bars
            # arrow beyond the top of the bike
            for w in (-0.25, 0.0, 0.25):
                line(f(w, 12), f(w, 16.5))
            for k in range(8):
                line(f(-k * 0.5, 18.5 - k * 0.3), f(k * 0.5, 18.5 - k * 0.3))
    return t


def water():
    """Murky river water (the harbor). Ripples run along x; the shader
    scrolls two copies of it at different speeds and scales."""
    t = Tex(128, 128)
    rnd = random.Random(77)
    broad = tile_noise(128, 128, 32, 78)
    patch = tile_noise(128, 128, 16, 79)     # where the wind catches the water
    phase = tile_noise(128, 128, 32, 80)
    deep, silt = (44, 54, 50), (78, 76, 58)
    crest, glint = (112, 120, 116), (150, 156, 150)
    for y in range(128):
        for x in range(128):
            c = mix(deep, silt, broad(x, y) * 0.8)
            # broken ripple crests: short wavy dashes along x, only in the
            # patches the wind is ruffling, so it doesn't read as stripes
            yy = y + 4.0 * math.sin(x * 2 * math.pi / 64) + 6.0 * phase(x, y)
            w = math.sin(yy * 2 * math.pi / 8)
            p_ = patch(x, y)
            if w > 0.8 and p_ > 0.45:
                c = mix(c, crest, min(1.0, (w - 0.8) * 3.0 * (p_ - 0.35) * 2.5))
            elif w < -0.7 and p_ > 0.4:
                c = shade(c, 0.9)
            if (x + y) % 2 == 0 and broad(x, y) > 0.55:
                c = shade(c, 1.04)          # PS1-style dither on the silt
            t.put(x, y, shade(c, 0.97 + rnd.random() * 0.06))
    for _ in range(70):                             # short sky glints on the crests
        x, y = rnd.randrange(128), rnd.randrange(128)
        y -= y % 8
        y += 1
        for i in range(rnd.randint(2, 6)):
            t.put(x + i, y, glint)
    for _ in range(25):                             # foam / flotsam flecks
        x, y = rnd.randrange(128), rnd.randrange(128)
        t.put(x, y, (170, 168, 154))
        t.put(x + 1, y, (140, 140, 128))
    return t


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in (("road", road), ("asphalt", asphalt), ("crosswalk", crosswalk),
                     ("sidewalk", sidewalk), ("kerb", kerb), ("lot", lot), ("cobble", cobble), ("water", water), ("grass", grass),
                     ("bike_lane", bike_lane), ("bike_lane_mark", lambda: bike_lane(True))):
        fn().img.save(os.path.join(OUT, f"{name}.png"))
    print("ground textures written to", OUT)


if __name__ == "__main__":
    main()
