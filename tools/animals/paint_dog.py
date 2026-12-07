"""Paints models/animals/dog_atlas.png (64 px): short black coat with a
sheen, rich tan points, worn leather collar with a steel ring.
    python3 tools/animals/paint_dog.py <repo_root>"""
import os
import random
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dog_atlas import TILES, SIZE  # noqa: E402

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
img = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
px = img.load()
r = random.Random(11)


def fill(tile, base, grain=0.10, hair=True, light=(1.12, 0.35)):
    x0, y0, w, h = TILES[tile]
    for x in range(w):
        for y in range(h):
            f = light[0] - light[1] * y / (h - 1)
            f *= 1 + (r.random() - 0.5) * grain
            if hair and (x + 2 * y) % 5 == 0:
                f *= 0.90                                   # coarse guard hairs
            px[x0 + x, y0 + y] = tuple(max(0, min(255, int(c * 255 * f))) for c in base)


fill("black", (0.10, 0.09, 0.09), 0.18)
x0, y0, w, h = TILES["black"]
for x in range(w):                                          # a blue-grey sheen along the top
    for y in range(0, 4):
        c = px[x0 + x, y0 + y]
        px[x0 + x, y0 + y] = tuple(min(255, int(v * 1.35 + 6)) for v in c)
fill("tan", (0.58, 0.36, 0.17), 0.14)
fill("muzzle_top", (0.16, 0.12, 0.10), 0.12)               # dark mask over the muzzle
x0, y0, w, h = TILES["muzzle_top"]
for y in range(h):
    for x in (0, 1, w - 2, w - 1):
        px[x0 + x, y0 + y] = (120, 76, 38)
fill("collar", (0.30, 0.17, 0.09), 0.08, hair=False)
x0, y0, w, h = TILES["collar"]
for x in range(w):
    px[x0 + x, y0] = (70, 44, 26)
    px[x0 + x, y0 + h - 1] = (40, 24, 14)
    if x % 4 == 1:
        px[x0 + x, y0 + h // 2] = (150, 150, 145)            # rivets
for y in range(5, 11):                                      # steel ring
    px[x0 + 7, y0 + y] = (170, 170, 168)
    px[x0 + 9, y0 + y] = (150, 150, 148)
fill("nose", (0.06, 0.05, 0.05), 0.20, hair=False, light=(1.25, 0.5))
fill("eye", (0.20, 0.11, 0.05), 0.05, hair=False, light=(1.0, 0.2))
x0, y0, w, h = TILES["eye"]
for x in range(5, 11):
    for y in range(5, 11):
        px[x0 + x, y0 + y] = (12, 8, 6)                     # pupil
px[x0 + 6, y0 + 6] = (230, 225, 210)                        # catch light
fill("mouth", (0.42, 0.14, 0.16), 0.10, hair=False)
x0, y0, w, h = TILES["mouth"]
for x in range(0, w, 2):
    px[x0 + x, y0] = (225, 220, 205)                         # teeth along the edge
    px[x0 + x, y0 + h - 1] = (225, 220, 205)
fill("pad", (0.08, 0.07, 0.07), 0.12, hair=False)
fill("claw", (0.14, 0.13, 0.12), 0.06, hair=False)
out = os.path.join(ROOT, "models", "animals")
os.makedirs(out, exist_ok=True)
img.save(os.path.join(out, "dog_atlas.png"))
print("wrote dog_atlas.png")
