"""Paints a neighbourhood NPC's 256x256 atlas (hero layout, see
tools/hero/palette.py; settings in npc_specs.py).
Run with any Python that has Pillow:
    python3 make_npc_atlas.py <name> <out.png>"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "hero"))
from PIL import Image  # noqa: E402
import palette  # noqa: E402
from palette import ATLAS, HEAD_Z0, HEAD_Z1, HEAD_ROWS, HAIR_Y0, HAIR_Y1  # noqa: E402
from npc_specs import NPCS  # noqa: E402

NAME = sys.argv[1]
SPEC = NPCS[NAME]
FACE = SPEC["face"]
SW = SPEC["swatches"]
palette.use_swatches(SW)
C = {n: tuple(int(round(v * 255)) for v in c) for n, c in SW}
img = Image.new("RGB", (ATLAS, ATLAS), (0, 0, 0))
px = img.load()


def put(x, y, col):
    if 0 <= x < ATLAS and 0 <= y < ATLAS:
        px[x, y] = col


def get(x, y):
    return px[x % ATLAS, max(0, min(ATLAS - 1, y))]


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


def interp(pts, a):
    a = abs(a)
    for (a0, z0), (a1, z1) in zip(pts, pts[1:]):
        if a <= a1:
            return z0 + (z1 - z0) * (a - a0) / (a1 - a0)
    return pts[-1][1]


# hairline z per style, as (|a|, z) points: a = 0 is the middle of the face,
# a = 64 the back of the head; the ears sit around a = 27
HAIRLINES = {
    "cropped":     [(0, 1.722), (14, 1.712), (22, 1.690), (25, 1.655), (28, 1.655), (32, 1.675),
                    (42, 1.630), (64, 1.600)],
    "curls":       [(0, 1.716), (10, 1.712), (18, 1.700), (23, 1.672), (26, 1.640), (30, 1.640),
                    (40, 1.610), (64, 1.592)],
    "buzz":        [(0, 1.724), (12, 1.720), (18, 1.708), (21, 1.690), (24, 1.668), (28, 1.668),
                    (32, 1.680), (42, 1.630), (64, 1.608)],
    "pulled_back": [(0, 1.728), (8, 1.726), (16, 1.712), (22, 1.688), (25, 1.660), (30, 1.664),
                    (40, 1.620), (64, 1.598)],
    "receding":    [(0, 1.736), (5, 1.738), (11, 1.752), (17, 1.722), (22, 1.690), (25, 1.660),
                    (29, 1.660), (34, 1.672), (44, 1.632), (64, 1.606)],
}
hl = HAIRLINES[FACE["hairline"]]


def hair_px(x, y, a):
    style = FACE["hairline"]
    base = C["hair"]
    if style == "curls":
        # tight set curls: little rings of light and shadow
        cx, cy = x % 5, y % 4 + (x // 5) % 2
        d = (cx - 2) ** 2 + (cy - 2) ** 2
        dark = C.get("hair_dark", shade(base, 0.7))
        return mix(base, (150, 90, 70), 0.35) if d <= 1 else (dark if d >= 4 else base)
    if style == "buzz":
        r = random.Random(x * 7919 + y * 104729).random()
        return mix(base, C["skin_shadow"], 0.35 if r < 0.35 else 0.12)
    if style == "pulled_back":
        r = random.Random((y * 7919) + (x // 7) * 104729).random()
        return mix(base, (70, 56, 50), 0.6) if r < 0.2 else base
    if style == "receding":
        r = random.Random(x * 31 + (y // 2) * 977).random()
        thin = max(0.0, 1 - abs(a) / 14) * 0.45 if zy(y) > 1.70 else 0.0
        col = mix(base, (190, 188, 184), 0.4) if r < 0.3 else base
        return mix(col, C["skin"], thin)
    r = random.Random(x * 131 + y * 71).random()
    return mix(base, (220, 220, 214), 0.3) if r < 0.3 else shade(base, 0.85)


# --- head ------------------------------------------------------------------
age = FACE.get("age", 0.0)
for x in range(256):
    a = (x - 128) / 2
    aa = abs(a)
    for y in range(HEAD_ROWS):
        z = zy(y)
        col = C["skin"]
        if z > interp(hl, a):
            col = hair_px(x, y, a)
        elif FACE.get("stubble") and aa <= 26 and z <= 1.637:
            r = random.Random(x * 31 + y * 17).random()
            t = FACE["stubble"] * (1.0 if r < 0.5 else 0.6)
            if z > 1.630 and aa > 8:
                t *= 0.6
            col = mix(C["skin"], C["stubble"], t)
        elif aa > 26 and z <= 1.612:
            col = C["skin_shadow"]                         # neck behind the jaw
        f = 1.0 - 0.28 * min(1.0, max(0.0, (aa - 8) / 22))
        if z < 1.572:
            f *= 0.84
        if 1.665 <= z <= 1.680 and 3 <= aa <= 11:
            f *= 0.88 if FACE["eyes"] != "baggy" else 0.80   # eye sockets
        cheeks = FACE.get("cheeks")
        if 1.630 <= z <= 1.652 and 9 <= aa <= 17:
            if cheeks == "rosy":
                col = mix(col, (214, 120, 110), 0.30)
            elif cheeks == "ruddy":
                col = mix(col, (200, 100, 90), 0.22)
        if cheeks == "hollow" and 1.600 <= z <= 1.640 and 13 <= aa <= 20:
            f *= 0.90
        put(x, y, shade(col, f))

# wrinkles with age: forehead lines, crow's feet, nose-to-mouth folds
if age > 0.3:
    wr = shade(C["skin"], 0.80)
    for i, zf in enumerate((1.700, 1.708, 1.716)):
        if i / 3 < age and zf < interp(hl, 0) - 0.004:
            for a10 in range(-90, 91, 5):
                a = a10 / 10
                if random.Random(a10 * 7 + i).random() < 0.8:
                    put(xa(a), yz(zf + 0.0012 * math.cos(a / 3)), wr)
    for side in (-1, 1):
        for k in range(3):
            put(xa(side * (11.2 + k * 0.8)), yz(1.671 - k * 0.003 * (k - 1)), wr)
            put(xa(side * (11.0 + k * 0.8)), yz(1.664 - k * 0.002), wr)
        for k in range(int(6 + 6 * age)):
            put(xa(side * (4.0 + k * 0.45)), yz(1.648 - k * 0.0028), wr)

# eyebrows
brow = FACE["brows"]
bcol = {"thin_grey": mix(C["hair"], C["skin"], 0.2), "pencilled": (92, 52, 40),
        "young": C["hair"], "arched": C["hair"], "bushy_grey": shade(C["hair"], 0.92)}[brow]
for side in (-1, 1):
    for a10 in range(25, 112):
        a = a10 / 10
        t = (a - 2.5) / 8.5
        if brow == "arched":
            z = 1.6815 + 0.0040 * math.sin(math.pi * min(1, t * 1.3))
        elif brow == "pencilled":
            z = 1.6840 + 0.0050 * math.sin(math.pi * t)
        elif brow == "bushy_grey":
            z = 1.6800 - 0.0020 * t
        else:
            z = 1.6810 + 0.0015 * math.sin(math.pi * t)
        rows = {"bushy_grey": (0, 0.0018, 0.0036, -0.0018), "young": (0, 0.0018, 0.0036),
                "thin_grey": (0,), "pencilled": (0,), "arched": (0, 0.0018)}[brow]
        for dz in rows:
            put(xa(side * a), yz(z + dz), bcol)

# eyes
eyes = FACE["eyes"]
ecol = FACE["eye_col"]
white = (206, 200, 190) if eyes != "baggy" else (204, 190, 172)
for side in (-1, 1):
    cx = side * 7
    hw = 2.8 if eyes in ("big", "round") else 2.5
    ztop, zbot = (1.6705, 1.6650)
    if eyes == "big":
        ztop, zbot = 1.6720, 1.6640
    if eyes == "monolid":
        ztop, zbot = 1.6695, 1.6660
    for x in range(xa(cx - hw), xa(cx + hw) + 1):
        for y in range(yz(ztop), yz(zbot) + 1):
            put(x, y, white)
    ix = xa(cx - side * 0.2)
    for x in (ix - 1, ix, ix + 1):
        for y in range(yz(ztop - 0.0005), yz(zbot + 0.0005) + 1):
            put(x, y, ecol)
    put(ix, yz((ztop + zbot) / 2), (18, 14, 12))
    put(ix - side, yz(ztop - 0.0010), (236, 232, 224))   # glint
    lid = (40, 28, 24)
    for x in range(xa(cx - hw - 0.4), xa(cx + hw + 0.4) + 1):
        put(x, yz(ztop + 0.0018), lid)                     # upper lid line
        if eyes == "liner":
            put(x, yz(ztop + 0.0036), (20, 14, 14))
            put(x, yz(zbot - 0.0016), (40, 26, 24))
        if eyes in ("round", "big"):
            put(x, yz(ztop + 0.0045), shade(C["skin"], 0.84))   # lid crease
        if eyes == "baggy":
            put(x, yz(zbot - 0.0020), shade(C["skin"], 0.70))
            put(x, yz(zbot - 0.0040), shade(C["skin"], 0.78))
    if eyes == "liner":                                    # little wing at the outer corner
        put(xa(cx + side * (hw + 1.0)), yz(ztop + 0.0045), (20, 14, 14))
        put(xa(cx + side * (hw + 1.6)), yz(ztop + 0.0060), (20, 14, 14))
    if eyes == "monolid":                                  # long, low, gently slanted lid
        for x in range(xa(cx - hw - 0.6), xa(cx + hw + 0.6) + 1):
            put(x, yz(ztop + 0.0030), shade(C["skin"], 0.86))

# nose
red = FACE.get("nose") == "red"
for y in range(yz(1.668), yz(1.644)):
    put(xa(-2.4), y, shade(C["skin"], 0.82))
    put(xa(2.4), y, shade(C["skin"], 0.86))
for y in range(yz(1.660), yz(1.646)):
    put(xa(0), y, mix(C["skin"], (210, 110, 100), 0.45) if red else shade(C["skin"], 1.06))
for side in (-1, 1):
    put(xa(side * 1.6), yz(1.6425), shade(C["skin"], 0.55))

# moustache
if FACE.get("moustache") == "thin":
    for a10 in range(-50, 51, 1):
        a = a10 / 10
        put(xa(a), yz(1.6355 - 0.0015 * max(0.0, abs(a) - 3)), mix(C["hair"], C["skin"], 0.35))

if FACE.get("moustache") == "thick":                      # full grey moustache over the lip
    y0 = yz(1.6345)
    for a10 in range(-58, 59, 1):
        a = a10 / 10
        drop = int(max(0.0, abs(a) - 3.8) * 0.9)         # ends droop toward the jaw
        rows = 4 if abs(a) < 4.6 else 3
        for k in range(rows):
            put(xa(a), y0 - k + drop + 1, shade(C["hair"], 0.72 if k == 0 else (0.95 if k == 2 else 0.85)))

# mouth
mouth = FACE["mouth"]
lipc = C["lip"]
for x in range(xa(-4.6), xa(4.6) + 1):
    a = (x - 128) / 2
    k = abs(a) / 4.6
    dz = {"smile": 0.0022 * k * k, "smirk": 0.0018 * max(0.0, a / 4.6) ** 2,
          "droop": -0.0018 * max(0.0, abs(a) - 2.0) / 2.6, "flat": 0.0,
          "flat_firm": -0.0006 * k}[mouth]
    put(x, yz(1.6290 + dz), (78, 44, 40))
    if FACE.get("lipstick"):
        put(x, yz(1.6290 + dz) + 1, lipc)
        if abs(a) < 3.6:
            put(x, yz(1.6290 + dz) - 1, shade(lipc, 1.1))
    else:
        put(x, yz(1.6270 + dz), mix(lipc, C["skin"], 0.45))
put(xa(0), yz(1.556), shade(C["skin"], 0.80))             # chin shading

# reading glasses: thin wire frames on the lower bridge of the nose
if FACE.get("glasses"):
    fr = (60, 50, 44)
    for side in (-1, 1):
        cx = side * 7
        for x in range(xa(cx - 3.6), xa(cx + 3.6) + 1):
            put(x, yz(1.6735), fr)
            put(x, yz(1.6605), fr)
        for y in range(yz(1.6735), yz(1.6605) + 1):
            put(xa(cx - 3.6), y, fr)
            put(xa(cx + 3.6), y, fr)
        for a10 in range(int(10 * 10.6), int(10 * 26)):    # arms back to the ears
            put(xa(side * a10 / 10), yz(1.6720), fr)
    for x in range(xa(-3.4), xa(3.4) + 1):
        put(x, yz(1.6700), fr)

# --- hair strand rows (for hair meshes) -----------------------------------
for x in range(128):
    for y in range(HAIR_Y0, HAIR_Y1):
        put(x, y, hair_px(x + 300, y, 30))

# --- flat swatches ---------------------------------------------------------
for i, (name, _) in enumerate(SW):
    sx, sy = (i % 16) * 8, 160 + (i // 16) * 8
    for x in range(sx, sx + 8):
        for y in range(sy, sy + 8):
            px[x, y] = C[name]

# --- painted material tiles (16x32 each) ------------------------------------
PAT = SPEC.get("patterns", {})
for name, _ in SW:
    tx, ty = palette.tile_px(name)
    base = C[name]
    pat = PAT.get(name, "skin" if name.startswith("skin") else "plain")
    trnd = random.Random(NAME + name)
    for x in range(16):
        for y in range(32):
            v = y / 31
            f = 1.18 - 0.48 * v                          # top lit, bottom in shadow
            f *= 1.0 + (trnd.random() - 0.5) * 0.05
            col = shade(base, f)
            if pat in ("oilskin", "gabardine", "canvas", "greasy"):   # heavy cloth: no per-texel noise
                col = shade(base, f)
            if pat == "oilskin":                         # waxed coat: vertical shine streaks
                if x % 4 == 0:
                    col = shade(col, 0.93)
            elif pat == "floral":                        # scattered cream and pink flowers
                cx, cy = (x + (y // 6) * 2) % 4, y % 6
                if cx == 1 and cy in (2, 3):
                    col = shade((226, 214, 190) if (y // 6 + x // 4) % 2 else (222, 138, 150), f)
                elif cx == 1 and cy in (1, 4):
                    col = mix(col, (210, 190, 160), 0.35)
                elif cx == 2 and cy == 4:
                    col = mix(col, (110, 150, 80), 0.55)
            elif pat == "knit":
                if x % 2 == 0:
                    col = shade(col, 0.90)
            elif pat == "mesh":                          # football jersey mesh + side stripe
                if (x + y) % 2 == 0:
                    col = shade(col, 0.92)
                if x in (0, 15):
                    col = mix(col, (230, 228, 220), 0.7)
            elif pat == "rib":
                if x % 2 == 0:
                    col = shade(col, 0.86)
            elif pat == "denim":
                if (x + y) % 3 == 0:
                    col = mix(col, (120, 130, 150), 0.14)
            elif pat == "canvas" or pat == "gabardine":
                if x % 3 == 0:
                    col = shade(col, 0.94)
            elif pat == "towel":                         # cream with two blue stripes
                if 9 <= y <= 11 or 20 <= y <= 22:
                    col = shade((70, 100, 150), f)
                if (x + y) % 2 == 0:
                    col = shade(col, 0.94)
            elif pat == "tattoo":                        # black-and-grey sleeve: waves and koi lines
                w = math.sin(x / 2.4 + y / 3.0) + math.sin(y / 1.7 - x / 4.0)
                if abs(w) < 0.25:
                    col = mix(col, (40, 44, 54), 0.75)
                elif 0.25 <= abs(w) < 0.45:
                    col = mix(col, (70, 72, 80), 0.35)
                if 12 <= y <= 18 and 5 <= x <= 10 and (x + y) % 2 == 0:
                    col = mix(col, (150, 50, 40), 0.55)  # a red koi
            elif pat == "rubber":
                if y in (3, 4):
                    col = shade(col, 2.2)
            elif pat in ("metal", "leather"):
                if y == 3:
                    col = shade(base, 1.8 if pat == "metal" else 2.4)
            elif pat == "foam":
                if trnd.random() < 0.3:
                    col = shade(col, 0.95)
                if y in (1, 30):
                    col = shade(col, 0.82)
            elif pat == "gourd":                         # carved cuia with a silver rim
                if y < 4:
                    col = shade(C.get("silver", base), 1.0)
                elif (x + y) % 4 == 0:
                    col = shade(col, 0.82)
            elif pat == "wood":
                if x % 4 == 1:
                    col = shade(col, 0.82)
            elif pat == "silk":
                if (x + y) % 5 == 0:
                    col = shade(col, 0.80)
            elif pat == "curls":                         # set curls: each facet its own clump of light/shadow
                r = random.Random(x * 131 + (y // 5) * 17).random()
                col = shade(col, 0.78 + 0.45 * r)
            elif pat == "strands":                       # hair combed in one direction
                if x % 3 == 0:
                    col = shade(col, 0.78)
                elif x % 3 == 1 and y % 5 == 0:
                    col = shade(col, 1.25)
            elif pat == "stitched":
                if x in (0, 15) or y in (2, 29):
                    col = mix(col, (200, 200, 190), 0.5) if (x + y) % 2 == 0 else col
            px[tx + x, ty + y] = col
    if pat in ("floral", "knit", "cloth", "denim", "mesh", "nylon", "rib"):
        for _ in range(4):                               # folds: short dark creases
            fx, fy = trnd.randint(1, 13), trnd.randint(6, 26)
            for k in range(3):
                xx, yy = tx + fx + k, ty + fy + (k if trnd.random() < 0.5 else 0)
                px[xx, yy] = shade(px[xx, yy], 0.74)
                if yy - 1 >= ty:
                    px[xx, yy - 1] = shade(px[xx, yy - 1], 1.10)
    if pat == "greasy":                                  # grease smudges and wiped-hand marks
        for _ in range(2):
            sx, sy = trnd.randint(3, 12), trnd.randint(6, 26)
            for dx in range(-2, 3):
                for dy in range(-1, 2):
                    if abs(dx) + abs(dy) < 3 and trnd.random() < 0.8:
                        px[tx + sx + dx, ty + sy + dy] = mix(px[tx + sx + dx, ty + sy + dy], (22, 20, 18), 0.45)
    if pat == "gabardine":                               # coffee stains on the old trench
        for _ in range(2):
            sx, sy = trnd.randint(2, 12), trnd.randint(8, 26)
            for dx in range(-1, 2):
                for dy in range(-1, 2):
                    if abs(dx) + abs(dy) < 2:
                        px[tx + sx + dx, ty + sy + dy] = shade(px[tx + sx + dx, ty + sy + dy], 0.82)

os.makedirs(os.path.dirname(os.path.abspath(sys.argv[2])), exist_ok=True)
img.save(sys.argv[2])
print("wrote", sys.argv[2])
