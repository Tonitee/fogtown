"""Paints the yurei's 128 px texture atlas (models/spirits/yurei_atlas.png).

    python3 tools/spirits/make_yurei_atlas.py <repo_root>

PS1-era hand-painted look: muted colours, baked folds, hard pixel edges.
Seeded, so reruns give identical files. Tile layout lives in TILES below and
is shared with build_yurei.py.
"""
import math
import os
import random
import sys

from PIL import Image

SIZE = 128
# name: (x, y, w, h) in pixels, origin top-left
TILES = {
    "kimono": (0, 0, 64, 64),     # burial kimono, wraps the robe twice
    "sleeve": (64, 0, 32, 32),
    "hair": (96, 0, 32, 32),      # long black hair, vertical strands
    "face": (64, 32, 64, 32),     # head unwrap; the face sits at u = 0.75
    "skin": (0, 64, 16, 16),
    "paper": (16, 64, 16, 16),    # triangular headband
    "collar": (32, 64, 16, 16),
    "obi": (48, 64, 16, 16),
    "flame": (64, 64, 32, 32),    # soul flame, white core to cold blue
}

WHITE = (214, 216, 206)
FOLD = (156, 166, 170)
STAIN = (98, 112, 118)          # dark water stain toward the hem
SKIN = (150, 168, 170)
SKIN_LO = (104, 120, 126)
HAIR = (10, 10, 14)
HAIR_HI = (36, 40, 54)


def clamp(v):
    return max(0, min(255, int(v)))


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(clamp(a[i] + (b[i] - a[i]) * t) for i in range(3))


def shade(c, f):
    return tuple(clamp(v * f) for v in c)


def paint(path):
    rnd = random.Random(7)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 255))
    px = img.load()

    def put(x, y, c):
        px[x, y] = (*c, 255)

    # kimono: v runs bottom (hem) to top (shoulders) in image space y=63..0
    x0, y0, w, h = TILES["kimono"]
    folds = [rnd.uniform(0, w) for _ in range(7)]
    for y in range(h):
        up = 1 - y / (h - 1)          # 0 at hem, 1 at shoulders
        for x in range(w):
            c = WHITE
            for f in folds:              # soft vertical folds, deeper at the hem
                d = abs(x - f)
                if d < 2.5:
                    c = mix(c, FOLD, (1 - d / 2.5) * (0.85 - up * 0.5))
            stain = (1 - up) ** 2 * 1.1 + rnd.uniform(-0.12, 0.12)
            c = mix(c, STAIN, stain)
            c = shade(c, 1 + rnd.uniform(-0.04, 0.04))
            put(x0 + x, y0 + y, c)

    x0, y0, w, h = TILES["sleeve"]
    for y in range(h):
        for x in range(w):
            c = mix(WHITE, FOLD, 0.25 + 0.35 * (y / h) + (0.3 if x % 11 < 2 else 0))
            put(x0 + x, y0 + y, shade(c, 1 + rnd.uniform(-0.04, 0.04)))

    x0, y0, w, h = TILES["hair"]
    for x in range(w):
        hi = rnd.random() < 0.35
        for y in range(h):
            c = HAIR_HI if hi and rnd.random() < 0.8 else HAIR
            put(x0 + x, y0 + y, shade(c, 1 + rnd.uniform(-0.15, 0.15)))

    # head unwrap: u = angle around the head from +X counter-clockwise, so
    # the front (-Y) is at u = 0.75; v bottom = chin.
    x0, y0, w, h = TILES["face"]
    cx = int(w * 0.75)
    for y in range(h):
        for x in range(w):
            d = min(abs(x - cx), w - abs(x - cx)) / (w / 2)   # 0 front .. 1 back
            c = mix(SKIN, SKIN_LO, d * 1.3)
            put(x0 + x, y0 + y, shade(c, 1 + rnd.uniform(-0.03, 0.03)))
    ey = y0 + 13
    for s in (-1, 1):                    # sunken sockets
        for dx in range(-3, 3):
            for dy in range(-1, 3):
                put(x0 + cx + s * 5 + dx, ey + dy, (54, 60, 70))
    for dx in range(-1, 2):              # one bloodshot eye shows through the hair
        for dy in range(0, 2):
            put(x0 + cx + 5 + dx, ey + dy, (230, 40, 30))
    put(x0 + cx + 5, ey, (255, 220, 200))
    for dx in range(-3, 4):              # thin grey lips, mouth a little open
        put(x0 + cx + dx, y0 + 23, (60, 64, 74))
    put(x0 + cx, y0 + 24, (20, 10, 14))

    x0, y0, w, h = TILES["skin"]
    for y in range(h):
        for x in range(w):
            put(x0 + x, y0 + y, mix(SKIN, SKIN_LO, y / h * 0.6 + rnd.uniform(0, 0.1)))

    x0, y0, w, h = TILES["paper"]
    for y in range(h):
        for x in range(w):
            put(x0 + x, y0 + y, shade((236, 232, 216), 1 + rnd.uniform(-0.05, 0.03)))
    for i in range(w):                   # faded grey border, no symbol
        for j in (0, h - 1):
            put(x0 + i, y0 + j, (170, 166, 154))
            put(x0 + j, y0 + i, (170, 166, 154))

    x0, y0, w, h = TILES["collar"]
    for y in range(h):
        for x in range(w):
            put(x0 + x, y0 + y, mix(FOLD, STAIN, 0.3 + (0.3 if x < 3 else 0)))

    x0, y0, w, h = TILES["obi"]
    for y in range(h):
        for x in range(w):
            c = mix((150, 160, 166), (112, 122, 130), 0.5 if y in (3, 12) else 0)
            put(x0 + x, y0 + y, shade(c, 1 + rnd.uniform(-0.05, 0.05)))

    x0, y0, w, h = TILES["flame"]
    for y in range(h):
        for x in range(w):
            # v: bottom = round core, top = tapering tail
            t = 1 - y / (h - 1)
            core = math.exp(-((x - w / 2) / (w * 0.22)) ** 2) * (1 - t * 0.8)
            c = mix((40, 90, 200), (150, 210, 255), core * 1.6)
            c = mix(c, (245, 250, 255), max(0, core - 0.55) * 2.5)
            put(x0 + x, y0 + y, c)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("wrote", path)


if __name__ == "__main__":
    root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
    paint(os.path.join(root, "models", "spirits", "yurei_atlas.png"))
