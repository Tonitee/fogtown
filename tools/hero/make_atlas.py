"""Paints the protagonist's 256x256 texture atlas (layout in palette.py).
Run with any Python that has Pillow: python3 make_atlas.py <out.png> [variant]
Variants recolour the clothes for NPCs that share the hero's mesh and rig
(see VARIANTS in palette.py), e.g. python3 make_atlas.py models/hero/gangster_atlas.png gangster"""
import math, random, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image
from palette import SWATCHES, VARIANTS, ATLAS, HEAD_Z0, HEAD_Z1, HEAD_ROWS, HAIR_Y0, HAIR_Y1, tile_px

VARIANT = sys.argv[2] if len(sys.argv) > 2 else None
_cols = dict(SWATCHES)
if VARIANT:
    _cols.update(VARIANTS[VARIANT])
C = {n: tuple(int(round(v * 255)) for v in c) for n, c in _cols.items()}
img = Image.new("RGB", (ATLAS, ATLAS), (0, 0, 0))
px = img.load()
rnd = random.Random(7)
HAIR_HI = (52, 42, 36)       # strand highlight, shared by scalp and locks


def put(x, y, col):
    if 0 <= x < ATLAS and 0 <= y < ATLAS:
        px[x, y] = col


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def shade(col, f):
    return tuple(max(0, min(255, int(c * f))) for c in col)


def hair_px(x, y):
    """Same strand pattern for the scalp and the locks so they read as one."""
    r = random.Random(x * 7919 + (y // 3) * 104729).random()
    return mix(C["hair"], HAIR_HI, 0.6) if r < 0.22 else C["hair"]


# --- head (x: a = offset from the middle of the face in 1/128 turns) -------
def zy(y):
    return HEAD_Z1 - (y + 0.5) / HEAD_ROWS * (HEAD_Z1 - HEAD_Z0)


def hairline(a):
    """Inverted V at the parting, down the temples into the sideburns, then
    around the back. Sits under the locks so painted hair never shows past them."""
    a = abs(a)
    pts = [(0, 1.740), (6, 1.726), (12, 1.706), (18, 1.686), (24, 1.668), (28, 1.640), (40, 1.600), (64, 1.590)]
    for (a0, z0), (a1, z1) in zip(pts, pts[1:]):
        if a <= a1:
            return z0 + (z1 - z0) * (a - a0) / (a1 - a0)
    return pts[-1][1]


def beard_top(a):
    a = abs(a)
    if a <= 3:
        return 1.640
    if a <= 6:
        return 1.636
    if a <= 22:
        return 1.636 + (a - 6) * 0.0022
    return 1.672


for x in range(256):
    a = (x - 128) / 2
    aa = abs(a)
    for y in range(HEAD_ROWS):
        z = zy(y)
        col = C["skin"]
        if z > hairline(a):
            col = hair_px(x, y)
            if aa < 0.6:
                col = mix(C["skin"], C["hair"], 0.55)      # the parting
        elif aa <= 27 and z <= beard_top(a) and (aa <= 22 or z >= 1.612):
            # trimmed full beard: short vertical strokes, thinner at its edge
            r = random.Random(x * 31 + (y // 3) * 17).random()   # short vertical strokes
            col = C["beard"]
            if r < 0.18:
                col = shade(C["beard"], 0.88)
            elif r > 0.92:
                col = shade(C["beard"], 1.07)
            if beard_top(a) - z < 0.003 and aa > 6:
                col = mix(col, C["skin"], 0.45)            # soft cheek edge
        elif aa > 27 and z <= 1.612:
            col = C["skin_shadow"]                         # neck behind the jaw
        # painted light: face lit from the front, sides and jaw underside in shadow
        f = 1.0 - 0.28 * min(1.0, max(0.0, (aa - 8) / 22))
        if z < 1.572:
            f *= 0.85
        if 1.669 <= z <= 1.680 and 3 <= aa <= 11:
            f *= 0.88                                      # eye sockets
        if 1.640 <= z <= 1.658 and 9 <= aa <= 16:
            f *= 1.06                                      # cheekbones
        put(x, y, shade(col, f))


def yz(z):
    return int((HEAD_Z1 - z) / (HEAD_Z1 - HEAD_Z0) * HEAD_ROWS)


def xa(a):
    return int(round(128 + a * 2))


# eyebrows: thick, slightly arched
for side in (-1, 1):
    for a10 in range(35, 106):
        a = a10 / 10
        z = 1.6835 + 0.0015 * math.sin((a - 3.5) / 7 * math.pi)
        for dz in (0, 0.0018):
            put(xa(side * a), yz(z + dz), mix(C["hair"], C["skin"], 0.15))
# eyes: white, dark iris toward the middle, heavy upper lid
for side in (-1, 1):
    cx = side * 7
    for x in range(xa(cx - 2.8), xa(cx + 2.8) + 1):
        for y in range(yz(1.6715), yz(1.6645) + 1):
            put(x, y, (226, 220, 208))
    ix = xa(cx - side * 0.4)
    for x in (ix - 1, ix, ix + 1):
        for y in range(yz(1.6705), yz(1.6650) + 1):
            put(x, y, (70, 52, 40))
    put(ix, yz(1.668), (25, 18, 15))
    for x in range(xa(cx - 3.0), xa(cx + 3.0) + 1):
        put(x, yz(1.6722), (45, 32, 28))                   # upper lid line
        put(x, yz(1.6638), shade(C["skin"], 0.82))         # lower lid shadow
# nose shading and nostrils
for y in range(yz(1.668), yz(1.646)):
    for side in (-1, 1):
        put(xa(side * 2.4), y, shade(C["skin"], 0.8))
for side in (-1, 1):
    put(xa(side * 1.3), yz(1.6435), (95, 60, 50))
# mouth inside the beard: lip line, a hint of lower lip, darker moustache
for x in range(xa(-4.2), xa(4.2) + 1):
    put(x, yz(1.6275), (85, 50, 42))
    put(x, yz(1.6255), mix(C["lip"], C["beard"], 0.5))
    for z in (1.632, 1.6335):
        put(x, yz(z), shade(C["beard"], 0.78))

# --- hair strands for the locks (rows 128-159) -----------------------------
for x in range(128):
    for y in range(HAIR_Y0, HAIR_Y1):
        col = hair_px(x, y)
        if y >= HAIR_Y1 - 6:
            col = shade(col, 0.75)                         # tips in shadow
        if y < HAIR_Y0 + 2:
            col = shade(col, 1.15)                         # light on the roots
        put(x, y, col)

# --- flat swatches (rows 96-127, for caps and tiny parts) -----------------
for i, (name, _) in enumerate(SWATCHES):
    sx, sy = (i % 16) * 8, 160 + (i // 16) * 8
    for x in range(sx, sx + 8):
        for y in range(sy, sy + 8):
            px[x, y] = C[name]

# --- painted material tiles (16x32 each, x 128-255) -----------------------
# Each body segment maps one tile top-to-bottom, so every segment carries
# hand-painted shading: light catching the top, shadow at the bottom, plus
# folds and seams. This is where most of the late-90s look comes from.
for name, _ in SWATCHES:
    tx, ty = tile_px(name)
    base = C[name]
    trnd = random.Random(name)
    denim = name.startswith("denim")
    cloth = name.startswith("jacket") or denim
    for x in range(16):
        for y in range(32):
            v = y / 31
            f = 1.18 - 0.50 * v                         # top lit, bottom in shadow
            f *= 1.0 + (trnd.random() - 0.5) * (0.08 if denim else 0.06)
            if denim and (x + y) % 4 == 0:
                f *= 0.97                               # twill
            if cloth and y == 0:
                f *= 1.15                               # rim of light on the edge
            px[tx + x, ty + y] = shade(base, f)
    if cloth:
        for _ in range(4):                              # folds: short dark creases
            fx, fy = trnd.randint(1, 13), trnd.randint(6, 26)
            for k in range(3):
                xx, yy = tx + fx + k, ty + fy + (k if trnd.random() < 0.5 else 0)
                px[xx, yy] = shade(px[xx, yy], 0.72)
                if yy - 1 >= ty:
                    px[xx, yy - 1] = shade(px[xx, yy - 1], 1.12)
    if denim:
        for sx in (4, 12):                              # outseam and inseam
            for y in range(32):
                px[tx + sx, ty + y] = shade(px[tx + sx, ty + y], 0.88)
                if y % 4 == 0:
                    px[tx + sx + 1, ty + y] = mix(px[tx + sx + 1, ty + y], (200, 170, 110), 0.2)
    if name.startswith("jacket"):
        for x in range(16):                             # seam line near the band bottom
            px[tx + x, ty + 28] = shade(px[tx + x, ty + 28], 0.75)
    if name in ("shoe", "sole"):
        for x in range(16):
            px[tx + x, ty + 2] = shade(base, 2.2) if name == "shoe" else px[tx + x, ty + 2]

img.save(sys.argv[1])
print("wrote", sys.argv[1])
