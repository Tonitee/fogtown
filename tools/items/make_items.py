"""Paints the 64x64 atlas for small hand-held items: toast, the deli coffee
cup and a bundle of cash. Run with any Python that has Pillow:

    python3 tools/items/make_items.py models/items/items_atlas.png

Regions (x, y, w, h) are mirrored in scripts/items/item_meshes.gd (RECTS).
The money is made-up Fogtown scrip, not any real currency."""
import random
import sys

from PIL import Image

W = 64
img = Image.new("RGBA", (W, W), (0, 0, 0, 255))
px = img.load()
rnd = random.Random(7)


def put(x, y, c):
    if 0 <= x < W and 0 <= y < W:
        px[x, y] = tuple(int(max(0, min(255, v))) for v in c[:3]) + (255,)


def shade(c, f):
    return tuple(v * f for v in c)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def fill(x0, y0, w, h, fn):
    for x in range(x0, x0 + w):
        for y in range(y0, y0 + h):
            put(x, y, fn(x - x0, y - y0))


# --- toast face (0,0 16x16): golden crumb, darker toasted patches, crust rim
GOLD, TOAST_DARK, CRUST = (214, 160, 82), (168, 104, 46), (118, 68, 30)


def toast_face(x, y):
    edge = min(x, y, 15 - x, 15 - y)
    if edge == 0:
        return CRUST
    if edge == 1:
        return mix(CRUST, TOAST_DARK, 0.6)
    # dome-shaped top edge of a bread slice: round off the top corners
    c = mix(GOLD, TOAST_DARK, max(0.0, 0.55 - edge * 0.08) + rnd.random() * 0.25)
    if rnd.random() < 0.12:
        c = shade(c, 0.82)          # crumb holes
    return c


fill(0, 0, 16, 16, toast_face)
# butter pat melting in the middle
for x in range(6, 10):
    for y in range(6, 10):
        put(x, y, (238, 214, 120) if (x + y) % 3 else (250, 232, 150))

# --- crust sides (16,0 16x8)
fill(16, 0, 16, 8, lambda x, y: shade(CRUST, 1.15 - y * 0.05 + (rnd.random() - 0.5) * 0.12))

# --- wax paper (32,0 16x16): off-white with a faint red check
def paper(x, y):
    c = (226, 220, 204)
    if x % 4 == 0 or y % 4 == 0:
        c = mix(c, (190, 70, 60), 0.18)
    return shade(c, 1.0 - rnd.random() * 0.04)


fill(32, 0, 16, 16, paper)

# --- cup side (0,16 32x16): cream paper, maroon band with diamonds, rim
CREAM, MAROON = (226, 216, 190), (128, 38, 36)


def cup_side(x, y):
    if y <= 1:
        return (240, 236, 226)      # rolled rim
    c = CREAM
    if 5 <= y <= 10:
        c = MAROON
        # a row of cream diamonds round the band
        cx = x % 8
        if abs(cx - 4) + abs(y - 7.5) < 2.2:
            c = (232, 200, 120)
    if y in (4, 11):
        c = (180, 140, 70)          # thin gold pinstripes
    return shade(c, 1.0 - y * 0.012)


fill(0, 16, 32, 16, cup_side)

# --- lid (32,16 16x16): white plastic disc, raised ring, sip hole
def lid(x, y):
    dx, dy = x - 7.5, y - 7.5
    r = (dx * dx + dy * dy) ** 0.5
    c = (236, 234, 228)
    if 5.5 < r < 6.8:
        c = (205, 203, 196)         # raised ring
    if abs(dx - 0) < 1.6 and -5.5 < dy < -3.5:
        c = (40, 30, 26)            # sip hole
    return c


fill(32, 16, 16, 16, lid)

# --- sleeve (0,32 32x8): corrugated brown card
fill(0, 32, 32, 8, lambda x, y: shade((150, 108, 66), 1.08 if x % 2 else 0.92))

# --- coffee surface (32,32 8x8)
fill(32, 32, 8, 8, lambda x, y: mix((70, 42, 24), (120, 80, 48), rnd.random() * 0.4))

# --- banknote face (0,40 32x16): grey-green scrip, border, medallion, 5s
NOTE, INK = (150, 170, 132), (58, 84, 60)


def note(x, y):
    c = shade(NOTE, 1.0 + (rnd.random() - 0.5) * 0.06)
    if x in (1, 30) or y in (1, 14):
        c = INK                     # printed border
    if x in (0, 31) or y in (0, 15):
        c = (196, 204, 180)         # paper margin
    dx, dy = (x - 16) / 5.0, (y - 7.5) / 5.5
    if 0.75 < dx * dx + dy * dy < 1.0:
        c = INK                     # medallion ring
    elif dx * dx + dy * dy <= 0.75:
        c = mix(NOTE, (200, 196, 160), 0.5)
        if abs(x - 16) <= 1 and 4 <= y <= 11:
            c = shade(INK, 1.2)     # a stylised lamp post in the medallion
        if 5 <= y <= 6 and abs(x - 16) <= 2:
            c = shade(INK, 1.2)
    return c


fill(0, 40, 32, 16, note)
FIVE = ["111", "100", "110", "001", "110"]
for ox, oy in ((4, 4), (25, 7)):
    for j, row in enumerate(FIVE):
        for i, b in enumerate(row):
            if b == "1":
                put(ox + i, 40 + oy + j, INK)

# --- note edges (32,40 16x8): stacked paper, alternating light/dark lines
fill(32, 40, 16, 8, lambda x, y: (200, 208, 186) if y % 2 else (132, 150, 118))

# --- paper band (48,40 8x8): mustard with a stamp
fill(48, 40, 8, 8, lambda x, y: (204, 168, 70) if not (3 <= x <= 4 and 2 <= y <= 5) else (150, 60, 40))

# --- clues gangsters carry (Leads) -------------------------------------------
# matchbook cover (32,48 16x8): wine red card, a cream strip with a gull
# (Bar Gaivota's matches), striker strip at the fold
def match(x, y):
    c = shade((150, 34, 40), 1.0 + (rnd.random() - 0.5) * 0.08)
    if 2 <= y <= 5 and 3 <= x <= 12:
        c = (232, 222, 196)
        if (y == 3 and x in (6, 7, 9, 10)) or (y == 4 and x == 8):
            c = (40, 40, 48)            # a little gull
    if x >= 14:
        c = (86, 64, 52)                # striker
    return c


fill(32, 48, 16, 8, match)

# key tag (48,48 16x8): yellow plastic tag, a ring hole, a number in marker
def keytag(x, y):
    c = (226, 190, 70)
    if x <= 2 and 3 <= y <= 4:
        c = (40, 36, 30)                # the hole
    if 6 <= x <= 13 and 2 <= y <= 5 and (x + y) % 3 == 0:
        c = (40, 40, 60)                # scrawled number
    return shade(c, 1.0 - rnd.random() * 0.06)


fill(48, 48, 16, 8, keytag)

# delivery slip (0,56 32x8): pink carbon copy, ruled lines, blue biro
def slip(x, y):
    c = (232, 196, 196)
    if y in (2, 5):
        c = (200, 150, 160)
    if y in (1, 3, 4, 6) and 4 <= x <= 26 and rnd.random() < 0.35:
        c = (60, 70, 150)
    return shade(c, 1.0 - rnd.random() * 0.05)


fill(0, 56, 32, 8, slip)

img.save(sys.argv[1])
print("wrote", sys.argv[1])
