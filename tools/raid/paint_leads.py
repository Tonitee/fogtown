"""Paints the two small textures for finding hideouts (Leads):

  models/items/case_board.png  64x48  cork board with pinned notes, photos,
                                      a street map, red string between them
  models/env/gang_tag.png      64x40  the gang's tag (a crow's head over
                                      three bars), sprayed black and red

    python3 tools/raid/paint_leads.py <repo_root>

The gang and its mark are made up for Fogtown."""
import math
import random
import sys

from PIL import Image

root = sys.argv[1] if len(sys.argv) > 1 else "."
rnd = random.Random(11)


def clamp(c):
    return tuple(int(max(0, min(255, v))) for v in c)


# ----------------------------------------------------------------- case board
W, H = 64, 48
img = Image.new("RGB", (W, H))
px = img.load()
CORK = (168, 124, 78)
for x in range(W):
    for y in range(H):
        f = 1.0 + (rnd.random() - 0.5) * 0.22
        if rnd.random() < 0.08:
            f *= 0.8
        px[x, y] = clamp(tuple(c * f for c in CORK))
# frame
for x in range(W):
    for y in range(H):
        if min(x, y, W - 1 - x, H - 1 - y) < 2:
            px[x, y] = clamp((92, 62, 38) if min(x, y, W - 1 - x, H - 1 - y) == 0 else (120, 84, 52))


def rect(x0, y0, w, h, c, shade=True):
    for x in range(x0, x0 + w):
        for y in range(y0, y0 + h):
            f = 1.0 - (rnd.random() * 0.06 if shade else 0)
            px[x, y] = clamp(tuple(v * f for v in c))


def pin(x, y, c=(200, 40, 40)):
    px[x, y] = c
    px[x + 1, y] = clamp(tuple(v * 0.7 for v in c))


notes = []
# a street map (pale green/grey with roads) top left
rect(4, 4, 18, 14, (196, 204, 180))
for x in range(4, 22):
    px[x, 10] = (236, 232, 220)
for y in range(4, 18):
    px[12, y] = (236, 232, 220)
for x, y in ((16, 7), (8, 14)):
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            if abs(math.hypot(dx, dy) - 2) < 0.6:
                px[x + dx, y + dy] = (220, 190, 60)     # yellow search circles
pin(12, 5)
notes.append((13, 11))
# three photos (white border, dark face)
for i, (x0, y0) in enumerate(((27, 5), (40, 6), (51, 4))):
    rect(x0, y0, 9, 11, (230, 226, 214))
    rect(x0 + 1, y0 + 1, 7, 7, (70, 66, 64))
    for dx in range(3):
        for dy in range(3):
            px[x0 + 3 + dx, y0 + 2 + dy] = (150, 120, 100)     # a face
    pin(x0 + 4, y0)
    notes.append((x0 + 4, y0 + 5))
# index cards with writing
for x0, y0, c in ((6, 24, (236, 230, 200)), (22, 22, (240, 236, 222)), (38, 24, (232, 214, 140)),
                  (50, 22, (236, 230, 200)), (12, 35, (240, 236, 222)), (30, 34, (236, 210, 210))):
    w, h = 11, 8
    rect(x0, y0, w, h, c)
    for yy in range(y0 + 2, y0 + h - 1, 2):
        for xx in range(x0 + 1, x0 + w - 1):
            if rnd.random() < 0.55:
                px[xx, yy] = (60, 60, 90)
    pin(x0 + 5, y0)
    notes.append((x0 + 5, y0 + 4))
# a matchbook pinned up (the first clue)
rect(48, 35, 7, 5, (150, 34, 40))
rect(49, 36, 5, 2, (232, 222, 196), False)
pin(51, 35, (40, 60, 180))
notes.append((51, 37))


def line(a, b, c=(176, 30, 34)):
    n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) + 1
    for i in range(n):
        t = i / max(1, n - 1)
        x = round(a[0] + (b[0] - a[0]) * t)
        y = round(a[1] + (b[1] - a[1]) * t + math.sin(t * math.pi) * 1.0)   # a little sag
        px[x, y] = c


# red string: map -> photos -> cards -> matchbook
for a, b in ((0, 1), (1, 2), (2, 3), (1, 5), (3, 7), (5, 9), (9, 10), (7, 10)):
    line(notes[a], notes[b])
img.save(f"{root}/models/items/case_board.png")

# ----------------------------------------------------------------- gang tag
W, H = 64, 40
tag = Image.new("RGBA", (W, H), (0, 0, 0, 0))
tp = tag.load()
BLACK, RED = (22, 20, 24), (176, 30, 30)


def spray(x, y, c, r=1.4, density=1.0):
    for dx in range(-3, 4):
        for dy in range(-3, 4):
            d = math.hypot(dx, dy)
            if d <= r or (d <= r + 1.6 and rnd.random() < 0.25 * density):
                xx, yy = int(x + dx), int(y + dy)
                if 0 <= xx < W and 0 <= yy < H:
                    a = 255 if d <= r else 150
                    tp[xx, yy] = c + (a,)


def stroke(pts, c, r=1.4):
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        n = int(math.hypot(bx - ax, by - ay) * 2) + 1
        for i in range(n):
            t = i / max(1, n - 1)
            spray(ax + (bx - ax) * t, ay + (by - ay) * t, c, r)


# crow's head in profile, beak to the right: a solid black shape with a
# hard edge (fat cap), a red eye, three red bars under it, drips
from PIL import ImageDraw
d = ImageDraw.Draw(tag)
d.polygon([(10, 24), (9, 15), (14, 8), (23, 5), (31, 7), (36, 11), (52, 13), (37, 17), (34, 22), (24, 26)], fill=BLACK + (255,))
d.polygon([(10, 24), (4, 27), (12, 20)], fill=BLACK + (255,))          # neck feathers
d.ellipse((25, 9, 30, 14), fill=RED + (255,))
d.point((27, 11), fill=(240, 220, 200, 255))
for x in (12, 24, 36):
    d.rectangle((x, 29, x + 9, 32), fill=RED + (255,))
# overspray speckle round every painted pixel, then drips
paint = [(x, y) for x in range(W) for y in range(H) if tp[x, y][3] > 0]
for x, y in paint:
    for _ in range(1):
        if rnd.random() < 0.35:
            xx, yy = x + rnd.randint(-2, 2), y + rnd.randint(-2, 2)
            if 0 <= xx < W and 0 <= yy < H and tp[xx, yy][3] == 0:
                tp[xx, yy] = tp[x, y][:3] + (255,)
for x, y0, n, c in ((14, 25, 7, BLACK), (30, 24, 4, BLACK), (17, 32, 5, RED), (40, 32, 6, RED)):
    for k in range(n):
        tp[x, y0 + k] = c + (255,)
tag.save(f"{root}/models/env/gang_tag.png")
print("wrote case_board.png and gang_tag.png")
