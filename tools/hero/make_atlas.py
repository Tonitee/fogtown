"""Paints the protagonist's 128x128 texture atlas.
Rows 0-63: head (cylindrical unwrap, front of face at x=64).
Rows 64-95: hair shell. Rows 96-127: flat colour swatches.
Run with any Python that has Pillow: python3 make_atlas.py <out.png>"""
import math, random, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image
from palette import SWATCHES, ATLAS, HEAD_Z0, HEAD_Z1

C = {n: tuple(int(round(v * 255)) for v in c) for n, c in SWATCHES}
img = Image.new("RGB", (ATLAS, ATLAS), C["skin"])
px = img.load()
rnd = random.Random(7)


def put(x, y, col):
    if 0 <= x < ATLAS and 0 <= y < ATLAS:
        px[x % ATLAS, y] = col


def head_y(z):
    return int((HEAD_Z1 - z) / (HEAD_Z1 - HEAD_Z0) * 64)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

# --- head band -----------------------------------------------------------
for x in range(128):
    dx = abs(x - 64)                  # 0 = middle of face, 64 = back of head
    for y in range(64):
        z = HEAD_Z1 - (y + 0.5) / 64 * (HEAD_Z1 - HEAD_Z0)
        col = C["skin"]
        # hairline: forehead peak at the middle part, dropping to the nape
        if dx <= 14:
            hair_z = 1.712 + (0.012 if dx <= 1 else 0.0) - dx * 0.0004
        elif dx <= 26:
            hair_z = 1.706 - (dx - 14) * 0.0035   # temples down toward ears
        else:
            hair_z = 1.664 - (dx - 26) * 0.0022   # around the back
        if z > hair_z:
            col = C["hair"] if rnd.random() > 0.08 else mix(C["hair"], (90, 70, 55), 0.4)
        # beard: under the cheekbones, up the sides as sideburns
        if dx <= 28:
            if dx <= 10:
                beard_top = 1.637
            elif dx <= 22:
                beard_top = 1.637 + (dx - 10) * 0.0030
            else:
                beard_top = 1.673
            beard_bottom = HEAD_Z0 if dx <= 22 else 1.615
            if beard_bottom <= z <= beard_top:
                col = C["beard"] if rnd.random() > 0.15 else mix(C["beard"], C["hair"], 0.12)
            if 22 < dx <= 28 and z > beard_top and z <= hair_z:
                col = C["skin"]
        if dx > 28 and z <= 1.615:
            col = C["skin_shadow"]    # neck behind the jaw
        put(x, y, col)

# face details (drawn after the base so they sit on top)
yb = head_y(1.684)
for x in list(range(54, 61)) + list(range(68, 75)):
    put(x, yb, C["hair"])
ye = head_y(1.668)
for cx in (57, 71):
    for x in range(cx - 3, cx + 3):
        put(x, ye, (235, 230, 220))
    put(cx - 1, ye, (40, 32, 30)); put(cx, ye, (40, 32, 30))
    put(cx - 1, ye + 1, C["skin_shadow"]); put(cx, ye + 1, C["skin_shadow"])
for y in range(head_y(1.662), head_y(1.646)):
    put(62, y, C["skin_shadow"]); put(66, y, C["skin_shadow"])
put(63, head_y(1.646), C["skin_shadow"]); put(65, head_y(1.646), C["skin_shadow"])
ym = head_y(1.628)
for x in range(60, 69):
    put(x, ym, C["lip"])
for x in range(58, 71):                # moustache sits just above the mouth
    put(x, ym - 2, mix(C["beard"], C["hair"], 0.15))

# --- hair shell band (rows 64-95) -----------------------------------------
# Brushed look: strands run along the hair (vertically here), lighter
# highlights on top, darker toward the tips, swept away from the middle part.
HL = (78, 62, 50)
for x in range(128):
    for y in range(64, 96):
        put(x, y, C["hair"])
for x in range(128):
    if rnd.random() < 0.55:
        length = rnd.randint(8, 26)
        start = rnd.randint(64, 80)
        lean = -1 if x > 64 else 1        # strands fan out from the part
        for i in range(length):
            yy = start + i
            if yy >= 96:
                break
            xx = x - lean * (i // 7)
            put(xx, yy, mix(C["hair"], HL, 0.25 + 0.35 * rnd.random()))
for x in range(128):                     # shadowed tips
    for y in range(90, 96):
        if rnd.random() < 0.6:
            put(x, y, mix(C["hair"], (0, 0, 0), 0.35))
for y in range(64, 80):                  # the parting line itself
    put(64, y, mix(C["skin"], C["hair"], 0.4))

# --- swatches -------------------------------------------------------------
for i, (name, _) in enumerate(SWATCHES):
    sx, sy = (i % 16) * 8, 96 + (i // 16) * 8
    for x in range(sx, sx + 8):
        for y in range(sy, sy + 8):
            px[x, y] = C[name]

img.save(sys.argv[1])
print("wrote", sys.argv[1])
