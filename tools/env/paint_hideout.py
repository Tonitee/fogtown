"""Paints models/env/hideout_atlas.png (layout HIDEOUT in layout.py).
Called from make_textures.py. Bar Gaivota, a smoky harbor bar with the gang's
back room in the cellar: dark boards, nicotine plaster, varnished panelling,
a bottle wall, green baize, old brick, grey steel. Muted and worn, PS1-era:
every tile is a few flat colours with a little noise, no gradients to speak of."""
import math
import random

from layout import HIDEOUT, HIDEOUT_SIZE
from make_textures import Canvas, shade, mix

# 3x5 capitals (only what the signs need)
FONT = {
    "A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
    "R": ["110", "101", "110", "101", "101"], "G": ["011", "100", "101", "101", "011"],
    "I": ["111", "010", "010", "010", "111"], "V": ["101", "101", "101", "101", "010"],
    "O": ["010", "101", "101", "101", "010"], "T": ["111", "010", "010", "010", "010"],
    "C": ["011", "100", "100", "100", "011"], "E": ["111", "100", "110", "100", "111"],
    "S": ["011", "100", "010", "001", "110"], "U": ["101", "101", "101", "101", "111"],
    "L": ["100", "100", "100", "100", "111"], "P": ["110", "101", "110", "100", "100"],
    "M": ["101", "111", "111", "101", "101"], "N": ["101", "111", "111", "111", "101"],
    "X": ["101", "101", "010", "101", "101"], "1": ["010", "110", "010", "010", "111"],
    "9": ["111", "101", "111", "001", "111"], "8": ["111", "101", "111", "101", "111"],
    "7": ["111", "001", "010", "010", "010"], "0": ["111", "101", "101", "101", "111"],
    "D": ["110", "101", "101", "101", "110"], " ": ["000", "000", "000", "000", "000"],
}


def text(cv, s, x, y, col, scale=1):
    for ch in s:
        g = FONT[ch]
        for gy, row in enumerate(g):
            for gx, bit in enumerate(row):
                if bit == "1":
                    cv.rect(x + gx * scale, y + gy * scale, scale, scale, col)
        x += 4 * scale
    return x


def text_w(s, scale=1):
    return len(s) * 4 * scale - scale


def paint_hideout():
    cv = Canvas(HIDEOUT_SIZE)
    rnd = random.Random(1997)
    T = HIDEOUT

    def tile(name):
        return T[name]

    def fill(name, c, amt=0.08):
        x0, y0, w, h = T[name]
        cv.noise_rect(x0, y0, w, h, c, amt, rnd)

    def each(name, fn):
        x0, y0, w, h = T[name]
        for y in range(h):
            for x in range(w):
                c = fn(x, y, w, h)
                if c is not None:
                    cv.put(x0 + x, y0 + y, c)

    def frame(name, c, inset=0):
        x0, y0, w, h = T[name]
        for x in range(inset, w - inset):
            cv.put(x0 + x, y0 + inset, c)
            cv.put(x0 + x, y0 + h - 1 - inset, c)
        for y in range(inset, h - inset):
            cv.put(x0 + inset, y0 + y, c)
            cv.put(x0 + w - 1 - inset, y0 + y, c)

    # ---------------------------------------------------------- walls, floors
    def ext(x, y, w, h):
        c = (184, 150, 96)
        if rnd.random() < 0.08:
            c = shade(c, 0.85)
        if (y > 22 and rnd.random() < 0.25) or (x + y * 3) % 37 == 0:
            c = shade(c, 0.78)            # damp near the bottom, a few stains
        return shade(c, 0.95 + rnd.random() * 0.08)
    each("ext", ext)

    def ext_base(x, y, w, h):
        c = (118, 116, 110) if (y // 8 + x // 16) % 2 == 0 else (106, 104, 100)
        if y % 8 == 7 or (x + (8 if (y // 8) % 2 else 0)) % 16 == 0:
            c = (70, 68, 64)
        return shade(c, 0.92 + rnd.random() * 0.12)
    each("ext_base", ext_base)

    def boards(x, y, w, h):
        plank = x // 5
        c = shade((84, 58, 38), 0.85 + 0.2 * math.sin(plank * 2.1) ** 2)
        if x % 5 == 4 or (y + plank * 11) % 29 == 0:
            c = (40, 28, 20)
        if rnd.random() < 0.05:
            c = shade(c, 0.8)
        return c
    each("boards", boards)

    def checker(x, y, w, h):
        black = ((x // 8) + (y // 8)) % 2 == 0
        c = (38, 38, 40) if black else (176, 172, 158)
        if x % 8 == 7 or y % 8 == 7:
            c = (90, 88, 80)
        return shade(c, 0.9 + rnd.random() * 0.12)
    each("checker", checker)

    def concrete(x, y, w, h):
        c = (96, 94, 88)
        d = math.hypot(x - 20, y - 12)
        if d < 7:
            c = shade(c, 0.82)            # oil stain
        if (x * 7 + y * 13) % 41 == 0:
            c = (70, 68, 64)
        return shade(c, 0.9 + rnd.random() * 0.14)
    each("concrete", concrete)

    def plaster(x, y, w, h):
        c = (176, 156, 112)               # nicotine yellow
        if y < 6:
            c = shade(c, 0.82 + y * 0.03)   # darker near the ceiling: smoke
        if rnd.random() < 0.05:
            c = shade(c, 0.9)
        return shade(c, 0.95 + rnd.random() * 0.07)
    each("plaster", plaster)

    def wainscot(x, y, w, h):
        px = x % 16
        c = (66, 40, 26)
        if px in (0, 15) or y in (0, 15):
            c = (40, 24, 16)
        elif px in (2, 3) or y in (2, 3):
            c = (86, 54, 34)
        return shade(c, 0.94 + rnd.random() * 0.08)
    each("wainscot", wainscot)
    each("trim", lambda x, y, w, h: shade((92, 60, 36), 1.15 - 0.5 * y / h))

    def ceiling(x, y, w, h):
        c = (128, 118, 96)
        if (x + y) % 23 == 0 or rnd.random() < 0.03:
            c = (104, 96, 78)
        return shade(c, 0.95 + rnd.random() * 0.06)
    each("ceiling", ceiling)

    # ---------------------------------------------------------- row 1
    wash = [(random.Random(91 + i).randint(0, 31), random.Random(53 + i).randint(0, 31),
             random.Random(17 + i).uniform(2.0, 4.5)) for i in range(4)]
    tones = [random.Random(7 + i).choice([(122, 70, 52), (108, 62, 46), (130, 80, 58), (98, 56, 44)]) for i in range(64)]

    def brick(x, y, w, h):
        row = y // 4
        off = 4 if row % 2 else 0
        c = tones[(row * 5 + (x + off) // 8) % len(tones)]      # one tone per brick
        if y % 4 == 3 or (x + off) % 8 == 7:
            c = (140, 130, 112)            # mortar
        for wx, wy, r in wash:             # old whitewash, flaking in patches
            dx = min(abs(x - wx), 32 - abs(x - wx))
            dy = min(abs(y - wy), 32 - abs(y - wy))
            if dx * dx + dy * dy < r * r:
                c = mix(c, (186, 180, 164), 0.55)
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("brick", brick)

    def bar_front(x, y, w, h):
        px = x % 16
        c = (70, 42, 26)
        if y < 3:
            c = (110, 72, 40)              # counter edge
        elif y > 26:
            c = (34, 22, 14)               # kick plate
            if y == 27:
                c = (190, 150, 70)         # brass foot rail
        elif px in (0, 15) or y in (3, 26):
            c = (44, 26, 16)
        elif px in (2, 3) or y in (5, 6):
            c = (92, 58, 34)
        return shade(c, 0.94 + rnd.random() * 0.08)
    each("bar_front", bar_front)

    x0, y0, w, h = tile("bottles")
    cv.rect(x0, y0, w, h, (40, 26, 18))
    cols = [(70, 110, 60), (120, 70, 30), (160, 150, 120), (40, 60, 40), (150, 40, 30), (200, 170, 90), (90, 60, 40)]
    for shelf in range(3):
        sy = y0 + 3 + shelf * 10
        cv.rect(x0, sy + 8, w, 2, (96, 64, 38))
        x = 1
        while x < w - 3:
            col = cols[rnd.randrange(len(cols))]
            bh = rnd.choice((6, 7, 8))
            cv.rect(x0 + x, sy + 8 - bh + 2, 2, bh - 2, col)
            cv.put(x0 + x, sy + 8 - bh, shade(col, 0.6))
            cv.put(x0 + x, sy + 8 - bh + 1, shade(col, 0.7))
            cv.put(x0 + x, sy + 8 - bh + 2, shade(col, 1.4))
            x += 3 + (1 if rnd.random() < 0.3 else 0)

    def mirror(x, y, w, h):
        c = mix((150, 150, 140), (90, 92, 90), (x + y) / (w + h))
        if (x - y) % 11 == 0:
            c = shade(c, 1.15)
        if x < 2 or y < 2 or x > w - 3 or y > h - 3:
            c = (110, 80, 40)
        return shade(c, 0.95 + rnd.random() * 0.06)
    each("mirror", mirror)

    def door_wood(x, y, w, h):
        c = (88, 60, 38)
        inner = 3 <= x < w - 3 and (4 <= y < 28 or 34 <= y < h - 4)
        if x < 2 or x > w - 3 or y < 2:
            c = (60, 40, 26)
        elif not inner and (x in (3, w - 4) or y in (4, 28, 33, h - 5)):
            c = (52, 34, 22)
        elif inner:
            c = (100, 70, 44)
        if x == w - 6 and 30 <= y <= 32:
            c = (190, 150, 70)             # brass knob
        return shade(c, 0.93 + rnd.random() * 0.08)
    each("door_wood", door_wood)

    def door_metal(x, y, w, h):
        c = (96, 100, 98)
        if x < 1 or x > w - 2 or y < 1 or y > h - 2:
            c = (60, 62, 62)
        if (x * 5 + y * 3) % 31 == 0 or (y > 50 and rnd.random() < 0.3):
            c = (110, 70, 44)              # rust
        if 4 <= x <= 7 and 30 <= y <= 33:
            c = (40, 40, 40)               # handle + lock
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("door_metal", door_metal)

    # ---------------------------------------------------------- row 2
    def window(x, y, w, h):
        c = mix((210, 160, 80), (150, 100, 50), y / h)   # warm light behind the glass
        if x in (0, 1, w - 2, w - 1, w // 2) or y in (0, 1, h - 2, h - 1, h // 2):
            c = (52, 40, 30)
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("window", window)

    def shutter(x, y, w, h):
        c = (64, 92, 70)
        if y % 3 == 2:
            c = (40, 58, 44)
        if x in (0, w - 1, w // 2, w // 2 - 1) or y < 1 or y > h - 2:
            c = (34, 48, 36)
        if rnd.random() < 0.06:
            c = (120, 110, 90)             # flaking paint
        return c
    each("shutter", shutter)

    x0, y0, w, h = tile("sign")
    cv.rect(x0, y0, w, h, (30, 46, 60))
    frame("sign", (180, 150, 80))
    s = "BAR GAIVOTA"
    text(cv, s, x0 + (w - text_w(s, 2)) // 2, y0 + 3, (226, 210, 160), 2)

    def awning(x, y, w, h):
        c = (150, 50, 40) if (x // 8) % 2 == 0 else (210, 196, 160)
        if y > 11:
            c = shade(c, 0.75)
            if (x % 8) in (0, 7) and y > 13:
                return (40, 30, 26)
        return shade(c, 0.9 + rnd.random() * 0.1)
    each("awning", awning)

    def jukebox(x, y, w, h):
        cx = w / 2
        r = math.hypot(x - cx, y - 12)
        if y < 14 and r > 14:
            return (30, 20, 16)
        c = (130, 40, 36)
        if y < 14 and r < 11:
            c = mix((230, 200, 110), (200, 120, 50), r / 11)   # glowing dome
        elif 16 <= y < 22 and 6 <= x < w - 6:
            c = (200, 190, 160) if x % 3 else (60, 50, 40)     # song cards
        elif y >= 24 and 8 <= x < w - 8:
            c = (180, 160, 110) if y % 2 else (90, 60, 40)     # speaker grille
        return shade(c, 0.94 + rnd.random() * 0.08)
    each("jukebox", jukebox)

    # ---------------------------------------------------------- row 3
    def pinball(x, y, w, h):
        if y < 10:                                             # backbox art
            return mix((60, 60, 140), (200, 80, 60), x / w) if (x + y) % 5 else (230, 210, 120)
        c = (40, 40, 80)
        if (x - 16) ** 2 + (y - 18) ** 2 < 9 or (x - 8) ** 2 + (y - 22) ** 2 < 5:
            c = (220, 190, 90)                                 # bumpers
        if y > 26 and abs(x - 16) < 6 and abs(x - 16) > 2:
            c = (220, 220, 220)                                # flippers
        return c
    each("pinball", pinball)

    def slot(x, y, w, h):
        c = (100, 40, 110)
        if 4 <= x < w - 4 and 6 <= y < 18:
            c = (220, 214, 190)
            if 6 <= y < 18 and (x - 4) % 8 in (2, 3, 4) and 9 <= y < 15:
                c = [(200, 40, 40), (230, 190, 40), (60, 140, 60)][((x - 4) // 8) % 3]   # cherries, bells, sevens
        elif y < 4:
            c = (230, 200, 90)
        elif 20 <= y < 23 and 6 <= x < w - 6:
            c = (40, 30, 30)
        return shade(c, 0.94 + rnd.random() * 0.08)
    each("slot", slot)

    fill("felt", (36, 96, 56), 0.12)

    def crate(x, y, w, h):
        c = (150, 116, 72) if (y // 8) % 2 == 0 else (140, 106, 66)
        if y % 8 == 7 or x in (0, w - 1):
            c = (80, 60, 38)
        if abs(x - y) < 2 or abs(x - (w - 1 - y)) < 2:
            c = (120, 90, 56)              # cross brace
        return shade(c, 0.9 + rnd.random() * 0.14)
    each("crate", crate)

    def carton(x, y, w, h):
        c = (168, 132, 86)
        if 13 <= y <= 18:
            c = (200, 184, 140)            # tape
        if 4 <= x <= 14 and 22 <= y <= 27:
            c = (60, 50, 40) if (x + y) % 2 else (168, 132, 86)   # stencil
        if x in (0, w - 1) or y in (0, h - 1):
            c = (120, 92, 58)
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("carton", carton)

    def keg(x, y, w, h):
        c = mix((170, 172, 170), (110, 112, 112), abs(x - w / 2) / (w / 2))
        if y in (3, 4, 27, 28):
            c = shade(c, 0.7)
        return shade(c, 0.95 + rnd.random() * 0.06)
    each("keg", keg)
    fill("metal", (88, 94, 96), 0.1)
    fill("dark", (24, 24, 26), 0.1)

    # ---------------------------------------------------------- row 4 clutter
    x0, y0, w, h = tile("poster_a")
    cv.rect(x0, y0, w, h, (220, 214, 196))
    for i in range(3):                     # the team in tricolour, three rows of heads
        for k in range(6):
            px, py = x0 + 3 + k * 4 + (i % 2) * 2, y0 + 9 + i * 6
            cv.rect(px, py + 2, 3, 3, [(40, 90, 160), (30, 30, 30), (230, 230, 230)][k % 3])
            cv.rect(px + 1, py, 2, 2, (190, 150, 120))
    text(cv, "1997", x0 + 9, y0 + 2, (40, 90, 160))
    cv.rect(x0, y0 + h - 4, w, 4, (40, 90, 160))

    x0, y0, w, h = tile("poster_b")
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, mix((90, 170, 200), (230, 200, 140), y / h))
    for y in range(8, 28):                 # a bather in a red swimsuit, old beer ad
        half = 3 if y < 12 else (2 if y < 16 else 3) if y < 22 else 2
        for x in range(16 - half, 16 + half):
            c = (200, 150, 120)
            if 13 <= y <= 20:
                c = (190, 40, 40)
            cv.put(x0 + x, y0 + y, c)
    cv.rect(x0 + 14, y0 + 5, 4, 3, (200, 150, 120))
    cv.rect(x0 + 13, y0 + 4, 6, 2, (60, 40, 20))
    text(cv, "CERVE", x0 + 6, y0 + 1, (180, 30, 30))
    cv.rect(x0 + 22, y0 + 18, 5, 9, (180, 140, 40))     # the beer bottle

    x0, y0, w, h = tile("calendar")
    cv.rect(x0, y0, w, h, (230, 226, 214))
    cv.rect(x0, y0, w, 13, (90, 150, 190))
    cv.rect(x0 + 10, y0 + 3, 12, 9, (200, 160, 120))
    for r in range(4):
        for k in range(7):
            cv.rect(x0 + 2 + k * 4, y0 + 16 + r * 4, 2, 2, (60, 60, 60) if (r, k) != (2, 3) else (200, 40, 40))

    x0, y0, w, h = tile("pennants")
    cv.rect(x0, y0, w, h, (176, 156, 112))
    for i in range(8):
        cols3 = [(40, 90, 160), (200, 40, 40), (30, 30, 30), (230, 230, 230)]
        col = cols3[i % 4]
        for y in range(1, 14):
            half = max(0, 3 - y // 4)
            for x in range(i * 8 + 4 - half, i * 8 + 4 + half + 1):
                cv.put(x0 + x, y0 + y, col)
    cv.rect(x0, y0 + 1, w, 1, (60, 50, 40))

    def dart(x, y, w, h):
        r = math.hypot(x - 7.5, y - 7.5)
        if r > 7.6:
            return (176, 156, 112)
        if r < 1.2:
            return (200, 40, 40)
        ring = int(r / 1.6)
        seg = int((math.atan2(y - 7.5, x - 7.5) + math.pi) / (math.pi / 5))
        return (30, 30, 30) if (seg + ring) % 2 else (220, 210, 170)
    each("dartboard", dart)

    def clock(x, y, w, h):
        r = math.hypot(x - 7.5, y - 7.5)
        if r > 7.6:
            return (176, 156, 112)
        if r > 6.5:
            return (40, 30, 26)
        if (x == 7 and 3 <= y <= 7) or (y == 8 and 8 <= x <= 11):
            return (20, 20, 20)
        return (226, 220, 200)
    each("clock", clock)

    x0, y0, w, h = tile("citymap")
    cv.noise_rect(x0, y0, w, h, (210, 200, 170), 0.06, rnd)
    for k in range(0, w, 6):
        cv.rect(x0 + k, y0, 1, h, (170, 160, 140))
    for k in range(0, h, 5):
        cv.rect(x0, y0 + k, w, 1, (170, 160, 140))
    cv.rect(x0, y0 + 2, 8, h - 2, (110, 150, 180))       # the river
    for px, py in ((12, 4), (20, 9), (26, 5), (15, 12)):
        cv.rect(x0 + px, y0 + py, 2, 2, (200, 30, 30))

    def tv(x, y, w, h):
        if x < 2 or x > w - 3 or y < 2 or y > h - 7:
            return (40, 36, 32) if y < h - 6 else (60, 54, 48)
        c = (60, 130, 60) if (y // 4) % 2 else (70, 140, 66)       # the pitch
        if y == 13 or x == 16:
            c = (210, 220, 210)
        if (x, y) in ((10, 9), (11, 9), (20, 16), (21, 16), (13, 18)):
            c = (230, 230, 230) if x < 15 else (200, 40, 40)        # players
        return shade(c, 0.85 + rnd.random() * 0.2)
    each("tv", tv)

    def radio(x, y, w, h):
        c = (120, 84, 50)
        if 2 <= x < 14 and 3 <= y < 13:
            c = (60, 46, 34) if (x + y) % 2 else (90, 66, 44)       # speaker cloth
        elif 17 <= x < 30 and 4 <= y < 8:
            c = (210, 190, 120)                                     # dial
        elif 20 <= x < 24 and 10 <= y < 13:
            c = (40, 30, 20)
        return c
    each("radio", radio)

    def news(x, y, w, h):
        c = (200, 196, 182) if y % 3 else (160, 156, 146)
        if 2 <= y < 7 and 2 <= x < 28:
            c = (60, 60, 60) if (x * 3 + y) % 4 else (200, 196, 182)
        return c
    each("news", news)

    def photo(x, y, w, h):
        if x < 2 or y < 2 or x > w - 3 or y > h - 3:
            return (40, 30, 22)
        c = mix((170, 160, 130), (130, 120, 100), y / h)
        if 10 <= y < 24:
            k = (x - 3) % 4
            if k < 3:
                c = (40, 90, 160) if y > 15 else (180, 150, 120)
        return shade(c, 0.9 + rnd.random() * 0.12)
    each("photo", photo)

    # ---------------------------------------------------------- row 5
    def stove(x, y, w, h):
        c = (200, 196, 186)
        for cx, cy in ((8, 8), (23, 8), (8, 22), (23, 22)):
            r = math.hypot(x - cx, y - cy)
            if r < 5:
                c = (30, 30, 30) if r > 2 else (60, 60, 60)
        if rnd.random() < 0.05:
            c = (120, 100, 60)             # grease
        return c
    each("stove", stove)

    def fridge(x, y, w, h):
        c = (210, 204, 186)
        if y in (10, 11):
            c = (120, 116, 106)
        if x in (w - 4, w - 3) and (3 <= y <= 8 or 14 <= y <= 24):
            c = (160, 160, 160)
        return shade(c, 0.92 + rnd.random() * 0.08)
    each("fridge", fridge)

    def sink(x, y, w, h):
        if 3 <= x < w - 3 and 3 <= y < h - 3:
            return (130, 136, 138)
        return (180, 184, 186)
    each("sink", sink)
    fill("steel", (160, 164, 166), 0.08)
    fill("porcelain", (214, 212, 204), 0.05)

    def wtile(x, y, w, h):
        c = (206, 206, 196)
        if x % 8 == 7 or y % 8 == 7:
            c = (150, 146, 136)
        if rnd.random() < 0.04:
            c = (170, 160, 130)
        return c
    each("wtile", wtile)
    fill("fabric", (120, 44, 40), 0.14)

    def mattress(x, y, w, h):
        c = (196, 190, 170) if (x // 3) % 2 else (150, 156, 170)
        if math.hypot(x - 20, y - 14) < 6:
            c = mix(c, (150, 130, 90), 0.5)     # stain
        return shade(c, 0.9 + rnd.random() * 0.1)
    each("mattress", mattress)
    fill("leather", (92, 58, 34), 0.14)

    # ---------------------------------------------------------- row 6
    def cash(x, y, w, h):
        band = (y // 6) % 2
        c = (110, 140, 100) if band else (150, 120, 90)    # green and brown notes
        if y % 6 == 5:
            c = (60, 70, 56)
        if x in (14, 15, 16):
            c = (210, 200, 160)                            # paper band
        return shade(c, 0.9 + rnd.random() * 0.14)
    each("cash", cash)

    def safe(x, y, w, h):
        c = (60, 72, 70)
        if x < 2 or y < 2 or x > w - 3 or y > h - 3:
            c = (40, 48, 46)
        r = math.hypot(x - 16, y - 14)
        if r < 5:
            c = (190, 180, 150) if r > 3 else (50, 50, 50)  # dial
        if 22 <= x <= 25 and 20 <= y <= 24:
            c = (180, 170, 140)
        return shade(c, 0.93 + rnd.random() * 0.08)
    each("safe", safe)

    def counter_mc(x, y, w, h):
        c = (170, 168, 156)
        if 4 <= x < 28 and 4 <= y < 10:
            c = (40, 60, 40)
            if 6 <= x < 22 and 6 <= y < 8 and x % 3:
                c = (120, 220, 120)        # counter digits
        if 8 <= x < 24 and 16 <= y < 22:
            c = (110, 140, 100)            # notes in the hopper
        return c
    each("counter_mc", counter_mc)

    def gunrack(x, y, w, h):
        c = (150, 120, 80)
        if x % 4 == 1 and y % 4 == 1:
            c = (60, 46, 30)               # pegboard holes
        return c
    each("gunrack", gunrack)

    def wine(x, y, w, h):
        c = (70, 50, 34)
        cx, cy = (x % 8) - 3.5, (y % 8) - 3.5
        r = math.hypot(cx, cy)
        if r < 3:
            c = (40, 60, 40) if r > 1.5 else (90, 30, 30)
            if rnd.random() < 0.3:
                c = (130, 126, 110)        # dust
        return c
    each("wine", wine)

    def boiler(x, y, w, h):
        c = (110, 60, 40)
        if y in (5, 6, 25, 26):
            c = (70, 40, 30)
        if 10 <= x < 22 and 12 <= y < 20:
            c = (40, 30, 26) if (x + y) % 3 else (200, 110, 40)   # firebox glow
        if rnd.random() < 0.08:
            c = (130, 90, 60)
        return c
    each("boiler", boiler)

    def coal(x, y, w, h):
        c = (26, 26, 28)
        if rnd.random() < 0.18:
            c = (60, 60, 66)
        return c
    each("coal", coal)

    def ammo(x, y, w, h):
        c = (86, 94, 60)
        if y in (0, 1) or x in (0, w - 1):
            c = (60, 66, 40)
        if 6 <= y <= 10 and 4 <= x < 28 and (x + y) % 2:
            c = (200, 190, 110)            # stencil
        if 14 <= x <= 17 and y < 4:
            c = (40, 40, 40)               # latch
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("ammo", ammo)

    # ---------------------------------------------------------- row 7
    each("ledger", lambda x, y, w, h: (110, 30, 30) if x > 1 else (60, 20, 20))
    each("papers", lambda x, y, w, h: (210, 206, 190) if y % 3 else (130, 130, 130))
    each("lamp", lambda x, y, w, h: mix((255, 236, 170), (230, 170, 80), math.hypot(x - 7.5, y - 7.5) / 10))
    each("brass", lambda x, y, w, h: shade((190, 150, 70), 0.85 + 0.3 * ((x + y) % 4 == 0)))

    def rug(x, y, w, h):
        c = (110, 50, 40)
        if x < 3 or y < 3 or x > w - 4 or y > h - 4:
            c = (60, 40, 60)
        elif (abs(x - 16) + abs(y - 16)) % 8 < 2:
            c = (180, 150, 90)
        return shade(c, 0.88 + rnd.random() * 0.14)
    each("rug", rug)
    each("wood", lambda x, y, w, h: shade((110, 76, 46), 0.85 + 0.22 * math.sin(x * 0.6 + y * 0.08) ** 2))
    each("chrome", lambda x, y, w, h: mix((210, 212, 214), (120, 124, 128), ((x + y) % 16) / 16))

    def fusebox(x, y, w, h):
        c = (120, 124, 116)
        if x < 2 or y < 2 or x > w - 3 or y > h - 3:
            c = (70, 72, 68)
        if 6 <= y < 26 and (x - 6) % 6 < 3 and 6 <= x < 26:
            c = (40, 40, 40) if y % 5 else (200, 180, 60)    # rows of fuses
        if 3 <= x < 13 and 27 <= y < 30:
            c = (200, 170, 40)             # hazard label
        return c
    each("fusebox", fusebox)
    each("bell", lambda x, y, w, h: (190, 30, 30) if math.hypot(x - 7.5, y - 7.5) < 6.5 else (80, 70, 60))
    each("phonebox", lambda x, y, w, h: (130, 134, 130) if 1 <= x < 15 and 1 <= y < 15 else (60, 60, 60))

    def chain(x, y, w, h):
        return (150, 154, 150) if (x + y) % 6 == 0 or (x - y) % 6 == 0 else (30, 32, 34)
    each("chain", chain)
    cx, cy, cw, ch = HIDEOUT["chain"]
    for y in range(ch):                     # holes see-through (drawn with the cutout material)
        for x in range(cw):
            if not ((x + y) % 6 == 0 or (x - y) % 6 == 0 or x < 1 or x >= cw - 1 or y < 1 or y >= ch - 1):
                cv.alpha(cx + x, cy + y, 0)
    fill("red", (150, 40, 34), 0.06)
    fill("cream", (210, 196, 160), 0.06)
    return cv
