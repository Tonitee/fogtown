"""Paints models/env/aurora_atlas.png (layout AURORA in layout.py): hideout 5,
Edifício Aurora, a 60s downtown block (faded pastilha mosaic outside, terrazzo
lobby) that the gang turned into barracks, a card den and O Doutor's
penthouse. Tiles shared with Bar Gaivota are copied from the hideout atlas so
the two places stay one family. PS1-era: flat colours, a little noise.

    python3 tools/env/paint_aurora.py <repo_root>"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from layout import AURORA, AURORA_SIZE, HIDEOUT  # noqa: E402
from make_textures import Canvas, shade, mix  # noqa: E402
from paint_hideout import paint_hideout, text, text_w, FONT  # noqa: E402

FONT.setdefault("F", ["111", "100", "110", "100", "100"])

COPY = ["boards", "checker", "concrete", "plaster", "ceiling", "brick", "wtile", "wainscot", "trim", "window",
        "felt", "crate", "carton", "keg", "metal", "dark", "slot", "jukebox", "poster_a", "poster_b", "calendar",
        "tv", "radio", "news", "citymap", "photo", "stove", "fridge", "sink", "steel", "porcelain", "fabric",
        "mattress", "leather", "cash", "safe", "ammo", "ledger", "papers", "lamp", "brass", "rug", "wood",
        "chrome", "red", "cream", "chain", "fusebox"]


def paint_aurora():
    cv = Canvas(AURORA_SIZE)
    src = paint_hideout()
    rnd = random.Random(1966)
    T = AURORA
    for name in COPY:
        sx, sy, w, h = HIDEOUT[name]
        dx, dy, dw, dh = T[name]
        assert (w, h) == (dw, dh), name
        for y in range(h):
            for x in range(w):
                c = src.get(sx + x, sy + y)
                cv.put(dx + x, dy + y, c[:3], c[3] if len(c) > 3 else 255)

    def each(name, fn):
        x0, y0, w, h = T[name]
        for y in range(h):
            for x in range(w):
                c = fn(x, y, w, h)
                if c is not None:
                    cv.put(x0 + x, y0 + y, c)

    def fill(name, c, amt=0.08):
        x0, y0, w, h = T[name]
        cv.noise_rect(x0, y0, w, h, c, amt, rnd)

    # ---------------------------------------------------------- outside
    def ext(x, y, w, h):
        # 2 px pastilha (glass mosaic) chips, grout lines, a few chips gone
        if x % 3 == 2 or y % 3 == 2:
            return shade((120, 122, 118), 0.9 + rnd.random() * 0.1)
        c = (118, 140, 150) if rnd.random() < 0.8 else (96, 118, 130)
        if rnd.random() < 0.04:
            c = (70, 72, 70)                 # missing chip
        if y > 24 and rnd.random() < 0.3:
            c = shade(c, 0.8)                # grime from the street
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("ext", ext)

    def ext_base(x, y, w, h):
        c = (52, 50, 52) if rnd.random() < 0.7 else (78, 74, 76)
        if rnd.random() < 0.06:
            c = (120, 116, 112)              # granite flecks
        if y in (15, 31):
            c = (30, 30, 30)
        return c
    each("ext_base", ext_base)

    def lobby(x, y, w, h):
        c = (150, 140, 124)
        r = rnd.random()
        if r < 0.12:
            c = (90, 84, 76)
        elif r < 0.2:
            c = (186, 174, 150)
        elif r < 0.24:
            c = (120, 70, 50)                # terrazzo chips
        if x % 16 == 15 or y % 16 == 15:
            c = (110, 100, 70)               # brass strips
        if abs((x - 4) - (y * 0.7)) < 0.6 and 6 < y < 26:
            c = (60, 56, 50)                 # crack
        return shade(c, 0.9 + rnd.random() * 0.08)
    each("lobby", lobby)

    # ---------------------------------------------------------- inside
    def carpet(x, y, w, h):
        c = (106, 34, 38)
        if abs(x - 16) < 6:
            c = shade(c, 0.82)               # worn path
        if (x + y) % 8 == 0:
            c = shade(c, 1.12)
        return shade(c, 0.9 + rnd.random() * 0.1)
    each("carpet", carpet)

    def lino(x, y, w, h):
        sq = ((x // 16) + (y // 16)) % 2
        c = (96, 98, 70) if sq else (120, 96, 66)
        if rnd.random() < 0.05:
            c = shade(c, 0.75)
        return shade(c, 0.92 + rnd.random() * 0.08)
    each("lino", lino)

    def roof(x, y, w, h):
        c = (58, 56, 54)
        if rnd.random() < 0.25:
            c = (96, 92, 86)                 # gravel
        if y % 16 == 0:
            c = (40, 38, 36)                 # tar paper seams
        return c
    each("roof", roof)

    def terrace(x, y, w, h):
        c = (150, 76, 50)
        if x % 16 == 0 or y % 16 == 0:
            c = (110, 104, 96)
        if rnd.random() < 0.06:
            c = shade(c, 0.8)
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("terrace", terrace)

    def wallpaper(x, y, w, h):
        cx, cy = x % 16 - 7.5, y % 16 - 7.5
        r = math.hypot(cx, cy)
        c = (150, 104, 58)
        if 4.5 < r < 6.5:
            c = (196, 120, 40)               # orange rings
        elif r < 2.5:
            c = (92, 60, 36)
        return shade(c, 0.94 + rnd.random() * 0.06)
    each("wallpaper", wallpaper)

    # ---------------------------------------------------------- fronts and signs
    def window_dk(x, y, w, h):
        if x < 2 or x > w - 3 or y < 2 or y > h - 3 or x in (15, 16):
            return (62, 64, 62)              # frame and mullion
        if y < 8 or x < 7 or x > 24:
            return shade((120, 104, 80), 0.9 + rnd.random() * 0.06)    # curtains
        return shade((36, 44, 52), 0.9 + rnd.random() * 0.15)
    each("window_dk", window_dk)

    for name, word, bg, fg in (("sign", "EDIFICIO AURORA", (30, 30, 34), (210, 190, 120)),
                               ("sign_bet", "APOSTAS", (150, 30, 30), (240, 220, 120))):
        x0, y0, w, h = T[name]
        cv.noise_rect(x0, y0, w, h, bg, 0.05, rnd)
        for x in range(w):
            cv.put(x0 + x, y0, shade(bg, 0.6))
            cv.put(x0 + x, y0 + h - 1, shade(bg, 0.6))
        sc = 2
        tw = text_w(word, sc)
        if tw > w - 4:
            sc = 1
            tw = text_w(word, sc)
        old_p = FONT["P"]
        FONT["P"] = ["111", "101", "111", "100", "100"]     # reads better than the bar's P at 2x
        text(cv, word, x0 + (w - tw) // 2, y0 + (h - 5 * sc) // 2, fg, sc)
        FONT["P"] = old_p

    def rolldoor(x, y, w, h):
        c = (120, 124, 126) if y % 4 else (70, 72, 74)
        if rnd.random() < 0.04:
            c = (130, 90, 60)                # rust
        if y > 26 and rnd.random() < 0.4:
            c = shade(c, 0.7)
        return c
    each("rolldoor", rolldoor)

    def mailbox(x, y, w, h):
        if x % 8 in (0, 7) or y % 8 in (0, 7):
            return (90, 70, 30)
        if y % 8 == 2 and 2 <= x % 8 <= 5:
            return (30, 26, 20)              # slot
        return shade((176, 140, 64), 0.88 + rnd.random() * 0.12)
    each("mailbox", mailbox)

    def chalk(x, y, w, h):
        if x < 2 or y < 2 or x > w - 3 or y > h - 3:
            return (110, 76, 46)
        c = (40, 52, 44)
        if y % 6 == 3 and (x * 7 + y) % 5 < 3 and 4 < x < w - 4:
            c = (200, 200, 186)              # rows of numbers
        return c
    each("chalk", chalk)

    def scanner(x, y, w, h):
        c = (40, 40, 42)
        if 2 <= y < 7 and 3 <= x < 20:
            c = (60, 160, 90) if (x // 2) % 3 else (20, 60, 30)     # green readout
        if y >= 10 and x % 5 == 2:
            c = (150, 150, 140)              # buttons
        if x > 24 and y < 12:
            c = (90, 90, 90) if (x + y) % 2 else (60, 60, 60)    # speaker grille
        return c
    each("scanner", scanner)

    def art(x, y, w, h):
        if x < 2 or y < 2 or x > w - 3 or y > h - 3:
            return (200, 170, 70)            # gold frame
        if math.hypot(x - 12, y - 14) < 8:
            return (200, 60, 40)
        if x > 18 and y < 18:
            return (40, 70, 150)
        if y > 22:
            return (230, 200, 60)
        return (230, 226, 214)
    each("art", art)

    def blanket(x, y, w, h):
        c = (78, 86, 56)
        if y % 12 in (0, 1):
            c = (60, 64, 44)
        return shade(c, 0.9 + rnd.random() * 0.1)
    each("blanket", blanket)

    # ---------------------------------------------------------- things
    def water(x, y, w, h):
        c = (50, 110, 120)
        if (x + int(3 * math.sin(y * 0.5))) % 9 == 0:
            c = (110, 170, 170)
        if 8 < x < 13 and 12 < y < 15:
            c = (220, 130, 40)               # a fish
        return shade(c, 0.92 + rnd.random() * 0.1)
    each("water", water)

    def leaves(x, y, w, h):
        c = (52, 92, 46) if rnd.random() < 0.6 else (36, 70, 36)
        if rnd.random() < 0.08:
            c = (90, 120, 60)
        return c
    each("leaves", leaves)

    def tyre(x, y, w, h):
        c = (30, 30, 32)
        if (x + y * 2) % 6 == 0:
            c = (50, 50, 52)                 # tread
        return c
    each("tyre", tyre)

    def car_red(x, y, w, h):
        c = (140, 30, 30)
        if y < 3:
            c = (180, 70, 60)                # highlight on the roof line
        if rnd.random() < 0.03:
            c = (90, 60, 50)
        return shade(c, 0.94 + rnd.random() * 0.06)
    each("car_red", car_red)

    def van(x, y, w, h):
        c = (196, 190, 172)
        if y > 26 and rnd.random() < 0.5:
            c = (140, 120, 90)               # mud
        if rnd.random() < 0.03:
            c = (130, 90, 60)                # rust
        return shade(c, 0.94 + rnd.random() * 0.06)
    each("van", van)
    each("bottles", lambda x, y, w, h: [(40, 90, 50), (130, 80, 30), (170, 180, 170), (60, 40, 30)][(x // 3) % 4]
         if y > 3 else (30, 30, 30))
    each("pigeon", lambda x, y, w, h: shade((120, 124, 132) if y > 4 else (90, 110, 104), 0.9 + rnd.random() * 0.15))
    each("gold", lambda x, y, w, h: mix((230, 190, 80), (150, 110, 40), ((x + y) % 8) / 8))
    each("glass", lambda x, y, w, h: (40, 52, 60) if (x - y) % 7 else (90, 110, 120))
    return cv


if __name__ == "__main__":
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    out = os.path.join(root, "models", "env", "aurora_atlas.png")
    paint_aurora().img.save(out)
    print("wrote", out)
