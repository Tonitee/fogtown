"""Paints the gangster's 256x256 texture atlas (same layout as the hero's, see
palette.py; colours in GANGSTER_SWATCHES).
Run with any Python that has Pillow:
    python3 make_gangster_atlas.py models/gangster/gangster_atlas.png"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image  # noqa: E402
import palette  # noqa: E402
from palette import GANGSTER_SWATCHES, ATLAS, HEAD_Z0, HEAD_Z1, HEAD_ROWS, HAIR_Y0, HAIR_Y1  # noqa: E402

palette.use_swatches(GANGSTER_SWATCHES)
C = {n: tuple(int(round(v * 255)) for v in c) for n, c in GANGSTER_SWATCHES}
img = Image.new("RGB", (ATLAS, ATLAS), (0, 0, 0))
px = img.load()


def put(x, y, col):
    if 0 <= x < ATLAS and 0 <= y < ATLAS:
        px[x, y] = col


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def shade(col, f):
    return tuple(max(0, min(255, int(c * f))) for c in col)


def zy(y):
    return HEAD_Z1 - (y + 0.5) / HEAD_ROWS * (HEAD_Z1 - HEAD_Z0)


def yz(z):
    return int((HEAD_Z1 - z) / (HEAD_Z1 - HEAD_Z0) * HEAD_ROWS)


def xa(a):
    return int(round(128 + a * 2))


def hair_px(x, y):
    """Slicked-back hair: long horizontal comb lines running to the back."""
    r = random.Random((y * 7919) + (x // 6) * 104729).random()
    if r < 0.25:
        return mix(C["hair"], (70, 66, 62), 0.55)     # pomade shine
    return C["hair"]


def hairline(a):
    """Short back-and-sides cut: high at the front (under the hat), short
    sideburns at the temples, tapered nape at the back."""
    a = abs(a)
    pts = [(0, 1.728), (14, 1.712), (22, 1.686), (25, 1.650), (28, 1.650), (31, 1.680),
           (40, 1.640), (64, 1.605)]
    for (a0, z0), (a1, z1) in zip(pts, pts[1:]):
        if a <= a1:
            return z0 + (z1 - z0) * (a - a0) / (a1 - a0)
    return pts[-1][1]


# --- head ------------------------------------------------------------------
for x in range(256):
    a = (x - 128) / 2
    aa = abs(a)
    for y in range(HEAD_ROWS):
        z = zy(y)
        col = C["skin"]
        if z > hairline(a):
            col = hair_px(x, y)
        elif aa <= 26 and z <= 1.637:
            # shaved jaw: blue-grey stubble speckle, thinning toward the cheeks
            r = random.Random(x * 31 + y * 17).random()
            t = 0.42 if r < 0.55 else 0.30
            if z > 1.630 and aa > 8:
                t *= 0.6
            col = mix(C["skin"], C["stubble"], t)
        elif aa > 26 and z <= 1.612:
            col = C["skin_shadow"]                         # neck behind the jaw
        # painted light: front lit, sides and jaw underside dark, and the hat
        # brim throws the brow and eyes into shadow
        f = 1.0 - 0.30 * min(1.0, max(0.0, (aa - 8) / 22))
        if z < 1.572:
            f *= 0.82
        if z > 1.660:
            f *= 0.86
        if 1.666 <= z <= 1.681 and 3 <= aa <= 11:
            f *= 0.82                                      # deep-set eye sockets
        if 1.640 <= z <= 1.656 and 10 <= aa <= 17:
            f *= 1.05                                      # cheekbones
        if 1.600 <= z <= 1.640 and 14 <= aa <= 20:
            f *= 0.92                                      # hollow cheeks
        put(x, y, shade(col, f))

# eyebrows: heavy, low, angled down to the nose (a permanent scowl)
for side in (-1, 1):
    for a10 in range(25, 106):
        a = a10 / 10
        z = 1.6800 + 0.0045 * (a - 2.5) / 8.0
        for dz in (0, 0.0018, 0.0036):
            put(xa(side * a), yz(z + dz), mix(C["hair"], C["skin"], 0.10))
# eyes: narrow, pale grey-green irises with a cold glint
for side in (-1, 1):
    cx = side * 7
    for x in range(xa(cx - 2.6), xa(cx + 2.6) + 1):
        for y in range(yz(1.6700), yz(1.6650) + 1):
            put(x, y, (200, 196, 182))
    ix = xa(cx - side * 0.3)
    for x in (ix - 1, ix, ix + 1):
        for y in range(yz(1.6695), yz(1.6655) + 1):
            put(x, y, (110, 140, 120))
    put(ix, yz(1.6675), (20, 22, 20))
    put(ix - side, yz(1.6690), (200, 240, 210))           # glint
    for x in range(xa(cx - 3.0), xa(cx + 3.0) + 1):
        put(x, yz(1.6712), (36, 28, 26))                  # heavy upper lid
        put(x, yz(1.6635), shade(C["skin"], 0.72))        # bags under the eyes
# nose: broad, once broken (bridge shading off-centre)
for y in range(yz(1.670), yz(1.644)):
    put(xa(-2.8), y, shade(C["skin"], 0.78))
    put(xa(2.2), y, shade(C["skin"], 0.84))
for y in range(yz(1.664), yz(1.658)):
    put(xa(-1.0), y, shade(C["skin"], 1.08))
for side in (-1, 1):
    put(xa(side * 1.5), yz(1.6425), (90, 58, 50))
# pencil moustache with a parting, thin down-turned mouth
for a10 in range(-45, 46):
    a = a10 / 10
    if abs(a) < 0.6:
        continue
    put(xa(a), yz(1.6345), mix(C["hair"], C["skin"], 0.25))
for x in range(xa(-4.4), xa(4.4) + 1):
    a = (x - 128) / 2
    droop = 0.0014 * max(0.0, abs(a) - 2.5)
    put(x, yz(1.6290 - droop), (78, 46, 42))
    put(x, yz(1.6270 - droop), mix(C["lip"], C["skin"], 0.4))
# chin cleft
put(xa(0), yz(1.556), shade(C["skin"], 0.75))
put(xa(0), yz(1.559), shade(C["skin"], 0.8))
# scar across the left cheek, from the cheekbone down toward the jaw
for i in range(14):
    a = -(11.0 + i * 0.45)
    z = 1.657 - i * 0.0019
    put(xa(a), yz(z), (214, 170, 160))
    put(xa(a), yz(z) + 1, shade(C["skin"], 0.8))
    if i % 3 == 1:                                         # stitch marks
        put(xa(a) - 1, yz(z) - 1, (150, 108, 100))

# --- hair strand rows (unused by the gangster mesh, kept for the layout) ---
for x in range(128):
    for y in range(HAIR_Y0, HAIR_Y1):
        put(x, y, hair_px(x, y))

# --- flat swatches ---------------------------------------------------------
for i, (name, _) in enumerate(GANGSTER_SWATCHES):
    sx, sy = (i % 16) * 8, 160 + (i // 16) * 8
    for x in range(sx, sx + 8):
        for y in range(sy, sy + 8):
            px[x, y] = C[name]

# --- painted material tiles (16x32 each) ------------------------------------
for name, _ in GANGSTER_SWATCHES:
    tx, ty = palette.tile_px(name)
    base = C[name]
    trnd = random.Random(name)
    suit = name.startswith("suit")
    cloth = suit or name in ("shirt", "spat")
    for x in range(16):
        for y in range(32):
            v = y / 31
            f = 1.20 - 0.52 * v                          # top lit, bottom in shadow
            f *= 1.0 + (trnd.random() - 0.5) * (0.10 if name == "hat" else 0.05)
            if cloth and y == 0:
                f *= 1.15                                # rim of light on the edge
            col = shade(base, f)
            if suit and name != "suit_dark" and x % 3 == 1:
                col = mix(col, (168, 166, 160), 0.13)    # chalk pinstripe
            if name == "tie" and (x + y) % 6 == 0:
                col = shade(col, 0.78)                   # diagonal silk weave
            if name == "accent":
                col = mix(base, (240, 255, 235), 0.35 * trnd.random())  # petals
            px[tx + x, ty + y] = col
    if cloth:
        for _ in range(4):                               # folds: short dark creases
            fx, fy = trnd.randint(1, 13), trnd.randint(6, 26)
            for k in range(3):
                xx, yy = tx + fx + k, ty + fy + (k if trnd.random() < 0.5 else 0)
                px[xx, yy] = shade(px[xx, yy], 0.72)
                if yy - 1 >= ty:
                    px[xx, yy - 1] = shade(px[xx, yy - 1], 1.12)
    if name in ("shoe", "button"):
        for x in range(16):                              # leather / brass shine
            px[tx + x, ty + 3] = shade(base, 2.6 if name == "shoe" else 1.5)
    if name == "spat":
        for y in (8, 16, 24):                            # side buttons
            px[tx + 13, ty + y] = (40, 36, 30)

img.save(sys.argv[1])
print("wrote", sys.argv[1])
