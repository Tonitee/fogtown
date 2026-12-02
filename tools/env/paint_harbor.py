"""Paints models/env/harbor_atlas.png (layout HARBOR in layout.py).
Called from make_textures.py. Plaster pixels are written with alpha 0 around
neutral grey (150) so each warehouse/gatehouse gets its own colour in game."""
import math
import random

from layout import HARBOR, HARBOR_SIZE
from make_textures import Canvas, shade, mix, glyph_text

PLASTER = (150, 150, 150)
STONE = (128, 124, 116)
STEEL = (92, 100, 98)
BRICK = (128, 62, 44)


def paint_harbor():
    cv = Canvas(HARBOR_SIZE)
    rnd = random.Random(2026)
    T = HARBOR

    def plaster(x0, y0, w, h, base=PLASTER, a=0, streaks=8):
        n = [[rnd.random() for _ in range(w // 4 + 2)] for _ in range(h // 4 + 2)]
        for y in range(h):
            for x in range(w):
                f = 0.93 + 0.08 * n[y // 4][x // 4] + (rnd.random() - 0.5) * 0.05
                # damp creeping up from the ground
                if y > h - 20:
                    f *= 1 - 0.15 * (y - (h - 20)) / 20
                cv.put(x0 + x, y0 + y, shade(base, f), a)
        for _ in range(streaks):   # rain streaks
            sx = rnd.randrange(w)
            for y in range(rnd.randrange(h // 2), h):
                if rnd.random() < 0.65:
                    r, g, b, aa = cv.get(x0 + sx, y0 + y)
                    cv.put(x0 + sx, y0 + y, shade((r, g, b), 0.88), aa)

    def brick(x0, y0, w, h):
        for y in range(h):
            for x in range(w):
                row = y // 3
                off = 3 if row % 2 else 0
                mortar = y % 3 == 2 or (x + off) % 6 == 5
                if mortar:
                    c = (92, 84, 76)
                else:
                    k = ((x + off) // 6 * 7 + row * 13) % 5
                    c = shade(BRICK, (0.85, 0.95, 1.0, 1.08, 0.9)[k] + (rnd.random() - 0.5) * 0.06)
                cv.put(x0 + x, y0 + y, c)

    def outline_rect(x0, y0, w, h, c, a=255):
        cv.rect(x0, y0, w, 1, c, a); cv.rect(x0, y0 + h - 1, w, 1, c, a)
        cv.rect(x0, y0, 1, h, c, a); cv.rect(x0 + w - 1, y0, 1, h, c, a)

    def arch_glass(x0, y0, w, h, frame, panes=(4, 3), lit=False):
        """Window from (x0,y0) top-left: rectangle + semicircular head."""
        r = w / 2
        cx = x0 + r - 0.5
        for y in range(h):
            for x in range(w):
                yy = y0 + y
                xx = x0 + x
                if y < r and (x - r + 0.5) ** 2 + (y - r + 0.5) ** 2 > r * r:
                    continue
                c = mix((70, 82, 90), (26, 30, 36), y / h)
                if (x + y) % 23 < 3:
                    c = mix(c, (130, 140, 146), 0.35)
                if lit:
                    c = mix((200, 170, 110), (120, 90, 60), y / h)
                edge = (y < r and abs(math.hypot(x - r + 0.5, y - r + 0.5) - r) < 1.2) or x in (0, w - 1) or y == h - 1
                if edge or (x % max(1, w // panes[0]) == 0) or (y > r and (y - int(r)) % max(1, (h - int(r)) // panes[1]) == 0):
                    c = frame
                cv.put(xx, yy, c)
        return cx

    def pilasters(x0, y0, w, h, base=PLASTER, a=0):
        for x in list(range(0, 4)) + list(range(w - 4, w)):
            for y in range(h):
                r, g, b, aa = cv.get(x0 + x, y0 + y)
                f = 1.08 if x in (0, 1, w - 4, w - 3) else 0.92
                cv.put(x0 + x, y0 + y, shade((r, g, b), f), aa)

    def plinth(x0, y0, w, rows=8):
        for y in range(rows):
            for x in range(w):
                c = STONE if (x + (y // 4) * 8) % 16 else shade(STONE, 0.7)
                if y % 4 == 3:
                    c = shade(STONE, 0.72)
                cv.put(x0 + x, y0 + y, shade(c, 0.95 + rnd.random() * 0.1))

    def frieze(x0, y0, w):
        for x in range(w):
            r, g, b, a = cv.get(x0 + x, y0)
            cv.put(x0 + x, y0, shade((r, g, b), 1.15), a)
            cv.put(x0 + x, y0 + 1, shade(PLASTER, 0.75), 0)
            cv.put(x0 + x, y0 + 5, shade(PLASTER, 0.8), 0)

    # ---------------------------------------------------------- warehouse bays
    for name in ("wh_door", "wh_win", "wh_plain", "wh_end"):
        x0, y0, w, h = T[name]
        plaster(x0, y0, w, h)
        pilasters(x0, y0, w, h)
        frieze(x0, y0 + 6, w)
        plinth(x0, y0 + h - 8, w)
    # roller door, 2.5 m wide x 4.5 m, with a transom window over it
    x0, y0, w, h = T["wh_door"]
    dx, dw, dh = x0 + 12, 40, 72
    dy = y0 + h - 8 - dh
    for y in range(dh):
        for x in range(dw):
            c = shade((96, 108, 100), 0.9 + 0.2 * (y % 3 == 0) + (rnd.random() - 0.5) * 0.05)
            if y % 3 == 2:
                c = (60, 66, 62)
            if rnd.random() < 0.04 + 0.2 * (y / dh) ** 3:
                c = mix(c, (120, 70, 40), 0.6)      # rust low down
            cv.put(dx + x, dy + y, c)
    outline_rect(dx - 2, dy - 2, dw + 4, dh + 2, shade(STONE, 0.8))
    cv.rect(dx - 2, dy - 2, dw + 4, 2, shade(STONE, 0.9))
    for y in range(12):
        for x in range(dw):
            c = mix((60, 72, 80), (30, 34, 40), y / 12)
            if x % 10 == 0 or y in (0, 11):
                c = (52, 56, 54)
            cv.put(dx + x, dy - 18 + y, c)
    # tall arched window, 1.75 m x 4 m
    x0, y0, w, h = T["wh_win"]
    arch_glass(x0 + 18, y0 + 34, 28, 70, (64, 70, 68), (4, 4))
    cv.rect(x0 + 16, y0 + 104, 32, 3, shade(STONE, 1.05))
    cv.rect(x0 + 16, y0 + 107, 32, 1, shade(STONE, 0.6))
    # end bay: big arched double door (3 m) with a fanlight
    x0, y0, w, h = T["wh_end"]
    ax, aw = x0 + 8, 48
    ay = y0 + 40
    for y in range(h - 8 - (ay - y0)):
        for x in range(aw):
            r = aw / 2
            if y < r and (x - r + 0.5) ** 2 + (y - r + 0.5) ** 2 > r * r:
                continue
            if y < r:
                c = mix((70, 82, 90), (40, 44, 50), y / r)
                if (x - int(r)) % 6 == 0 or abs(math.hypot(x - r + 0.5, y - r + 0.5) - r) < 1.5:
                    c = (58, 62, 58)
            else:
                plank = x // 4
                c = shade((84, 62, 44), 0.85 + 0.1 * (plank % 3) + (rnd.random() - 0.5) * 0.06)
                if x == aw // 2 or x % 4 == 3:
                    c = (44, 32, 24)
                if abs(y - int(r) - 30) < 2 and (x < 6 or x > aw - 7):
                    c = (40, 40, 40)    # strap hinges
            cv.put(ax + x, ay + y, c)
    for t in range(-1, 2):   # keystone
        cv.rect(x0 + 29 + t, y0 + 36, 6 - 2 * abs(t), 6, shade(STONE, 1.1))

    # ---------------------------------------------------------- parapet band
    x0, y0, w, h = T["wh_parapet"]
    plaster(x0, y0, w, h, streaks=6)
    for x in range(w):
        for y in range(4):
            cv.put(x0 + x, y0 + y, shade(PLASTER, 1.12 - y * 0.06), 0)
        cv.put(x0 + x, y0 + 4, shade(PLASTER, 0.6), 0)
        cv.put(x0 + x, y0 + h - 1, shade(PLASTER, 0.65), 0)
    for k in range(4):   # recessed panels between pilaster strips
        px = x0 + k * 32 + 6
        outline_rect(px, y0 + 9, 20, 16, shade(PLASTER, 0.78), 0)
        outline_rect(px + 1, y0 + 10, 18, 14, shade(PLASTER, 1.1), 0)

    # ---------------------------------------------------------- corrugated roof
    x0, y0, w, h = T["wh_roof"]
    for y in range(h):
        for x in range(w):
            f = (1.12, 1.0, 0.86, 0.94)[x % 4]
            c = shade((112, 114, 110), f + (rnd.random() - 0.5) * 0.06)
            if y % 32 == 31:
                c = shade(c, 0.7)         # sheet overlap
            cv.put(x0 + x, y0 + y, c)
    for _ in range(9):                    # rust runs from the fixings
        sx, sy = rnd.randrange(w), rnd.randrange(h)
        for y in range(sy, min(h, sy + rnd.randrange(6, 22))):
            r, g, b, _ = cv.get(x0 + sx, y0 + y)
            cv.put(x0 + sx, y0 + y, mix((r, g, b), (126, 72, 40), 0.55))

    # ---------------------------------------------------------- number plates
    for i in range(1, 5):
        x0, y0, w, h = T[f"num_{i}"]
        cv.rect(x0, y0, w, h, (34, 52, 84))
        outline_rect(x0 + 1, y0 + 1, w - 2, h - 2, (214, 208, 190))
        glyph_text(cv, str(i), x0 + 10, y0 + 6, (230, 224, 206), 4)
        for (px, py) in ((3, 3), (w - 4, 3), (3, h - 4), (w - 4, h - 4)):
            cv.put(x0 + px, y0 + py, (90, 90, 90))

    # ---------------------------------------------------------- gatehouse
    for name in ("gh_win", "gh_plain"):
        x0, y0, w, h = T[name]
        plaster(x0, y0, w, h, streaks=5)
        # rusticated ground floor: grooves every 0.5 m
        for y in range(64, h - 8):
            if (y - 64) % 8 == 7:
                for x in range(w):
                    cv.put(x0 + x, y0 + y, shade(PLASTER, 0.72), 0)
        # string course between floors
        for x in range(w):
            cv.put(x0 + x, y0 + 60, shade(PLASTER, 1.15), 0)
            cv.put(x0 + x, y0 + 61, shade(PLASTER, 1.1), 0)
            cv.put(x0 + x, y0 + 63, shade(PLASTER, 0.7), 0)
        plinth(x0, y0 + h - 8, w)
    x0, y0, w, h = T["gh_win"]
    arch_glass(x0 + 20, y0 + 74, 24, 38, (58, 56, 50), (3, 2))         # ground floor
    for y in range(36):                                                 # first floor
        for x in range(22):
            c = mix((70, 82, 90), (28, 32, 38), y / 36)
            if x in (0, 11, 21) or y in (0, 18, 35):
                c = (226, 222, 210)
            cv.put(x0 + 21 + x, y0 + 18 + y, c)
    outline_rect(x0 + 18, y0 + 15, 28, 42, shade(PLASTER, 1.15), 0)   # architrave
    for t in range(7):                                                  # pediment
        cv.rect(x0 + 17 + t * 2, y0 + 13 - t, 30 - t * 4, 1, shade(PLASTER, 1.15 - t * 0.02), 0)
    cv.rect(x0 + 17, y0 + 56, 30, 2, shade(PLASTER, 1.15), 0)          # sill
    x0, y0, w, h = T["gh_plain"]
    pilasters(x0, y0, w, 60)
    plaster(*T["gh_pass"], streaks=3)
    x0, y0, w, h = T["gh_pass"]
    for y in range(h):
        if y % 8 == 7:
            for x in range(w):
                cv.put(x0 + x, y0 + y, shade(PLASTER, 0.7), 0)
    x0, y0, w, h = T["gh_cornice"]
    for y in range(h):
        for x in range(w):
            f = (1.2, 1.15, 1.05, 0.7, 1.1, 1.1, 0.75, 1.0, 1.0, 0.95, 0.9, 0.6, 1.0, 0.95, 0.9, 0.7)[y]
            if 6 <= y <= 9 and x % 4 == 0:
                f = 0.6           # dentils
            cv.put(x0 + x, y0 + y, shade(PLASTER, f), 0)
    x0, y0, w, h = T["gh_roof"]
    for y in range(h):
        for x in range(w):
            c = shade((88, 120, 108), 0.9 + 0.15 * (x % 8 == 0) + (rnd.random() - 0.5) * 0.1)
            cv.put(x0 + x, y0 + y, c)
    # clock face
    x0, y0, w, h = T["clock"]
    cv.rect(x0, y0, w, h, shade(STONE, 1.05))
    c0 = (x0 + 31.5, y0 + 31.5)
    for y in range(h):
        for x in range(w):
            d = math.hypot(x0 + x - c0[0], y0 + y - c0[1])
            if d < 27:
                cv.put(x0 + x, y0 + y, (222, 214, 190) if d < 24 else (40, 40, 36))
    for k in range(12):
        a = k * math.pi / 6
        for r in range(19, 23 if k % 3 else 24):
            cv.put(int(c0[0] + math.sin(a) * r), int(c0[1] - math.cos(a) * r), (30, 30, 28))
    for a, ln in ((math.radians(300), 12), (math.radians(60), 18)):   # ten past ten... ish
        for r in range(ln):
            for t in (0, 1):
                cv.put(int(c0[0] + math.sin(a) * r) + t, int(c0[1] - math.cos(a) * r), (24, 24, 22))

    # ---------------------------------------------------------- stone + glass
    x0, y0, w, h = T["stone"]
    for y in range(h):
        for x in range(w):
            c = shade(STONE, 0.95 + rnd.random() * 0.1)
            if x % 32 == 31 or y == h - 1:
                c = shade(STONE, 0.65)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["glass"]
    for y in range(h):
        for x in range(w):
            c = mix((70, 82, 90), (26, 30, 36), y / h)
            if x % 8 == 0 or y % 8 == 0:
                c = (50, 54, 52)
            cv.put(x0 + x, y0 + y, c)

    # ---------------------------------------------------------- power station
    for name in ("ps_win", "ps_door"):
        x0, y0, w, h = T[name]
        brick(x0, y0, w, h)
        for x in list(range(0, 5)) + list(range(w - 5, w)):    # brick pilasters, lit edge
            for y in range(h):
                r, g, b, _ = cv.get(x0 + x, y0 + y)
                cv.put(x0 + x, y0 + y, shade((r, g, b), 1.12 if x < 2 or x == w - 5 else 0.82))
        for y in range(h - 6, h):
            for x in range(w):
                cv.put(x0 + x, y0 + y, shade(STONE, 0.8 + rnd.random() * 0.1))
    x0, y0, w, h = T["ps_win"]
    arch_glass(x0 + 14, y0 + 14, 36, 92, (40, 44, 42), (6, 9))
    cv.rect(x0 + 12, y0 + 106, 40, 3, shade(STONE, 1.0))
    for t in range(7):   # brick arch voussoirs
        a = math.pi * t / 6
        cv.rect(int(x0 + 31 + math.cos(a) * 20), int(y0 + 32 - math.sin(a) * 20), 3, 3, (168, 150, 124))
    x0, y0, w, h = T["ps_door"]
    dx, dy, dw, dh = x0 + 8, y0 + 58, 48, 64
    for y in range(dh):
        for x in range(dw):
            c = shade((70, 76, 72), 0.9 + 0.15 * ((x // 8) % 2) + (rnd.random() - 0.5) * 0.08)
            if x % 8 == 0 or y in (0, dh // 2):
                c = (44, 46, 44)
            if rnd.random() < 0.08 * (y / dh) + 0.02:
                c = mix(c, (126, 70, 40), 0.7)
            cv.put(dx + x, dy + y, c)
    cv.rect(dx - 3, dy - 4, dw + 6, 4, (52, 54, 52))           # sliding rail
    arch_glass(x0 + 18, y0 + 14, 28, 36, (40, 44, 42), (4, 3))
    x0, y0, w, h = T["ps_cornice"]
    brick(x0, y0, w, h)
    for y in range(h):
        for x in range(w):
            if y in (0, 1) or (6 <= y <= 9 and x % 6 < 3):
                r, g, b, _ = cv.get(x0 + x, y0 + y)
                cv.put(x0 + x, y0 + y, shade((r, g, b), 1.2))
            if y in (2, 10, 15):
                cv.put(x0 + x, y0 + y, (60, 40, 32))
    x0, y0, w, h = T["ps_roof"]
    for y in range(h):
        for x in range(w):
            c = shade((70, 68, 66), 0.9 + 0.12 * (x % 6 < 2) + (rnd.random() - 0.5) * 0.1)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["brick"]
    brick(x0, y0, w, h)
    for y in range(26, 34):          # decorative darker band
        for x in range(w):
            r, g, b, _ = cv.get(x0 + x, y0 + y)
            cv.put(x0 + x, y0 + y, shade((r, g, b), 0.7 if y in (26, 33) else 1.18))
    x0, y0, w, h = T["soot"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((40, 34, 32), 0.8 + rnd.random() * 0.4))

    # ---------------------------------------------------------- flood wall
    def concrete(x0, y0, w, h):
        for y in range(h):
            for x in range(w):
                f = 0.92 + 0.08 * math.sin(x * 0.7 + y * 0.05) ** 2 + (rnd.random() - 0.5) * 0.08
                if y > h - 8:
                    f *= 0.85
                c = shade((142, 140, 132), f)
                if x in (0, 31) or y % 16 == 15 and x % 3:
                    c = shade((142, 140, 132), 0.7)    # formwork joints / tie holes
                cv.put(x0 + x, y0 + y, c)
        for _ in range(5):
            sx = rnd.randrange(w)
            for y in range(rnd.randrange(8), rnd.randrange(20, h)):
                r, g, b, _ = cv.get(x0 + sx, y0 + y)
                cv.put(x0 + sx, y0 + y, shade((r, g, b), 0.82))

    for name in ("wall", "wall_graf_a", "wall_graf_b"):
        concrete(*T[name])

    def bubble(x0, y0, text, fill, edge, scale):
        # outline first (drawn 1 px around), then fill
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (1, -1), (-1, 1)):
            glyph_text(cv, text, x0 + dx, y0 + dy, edge, scale)
        glyph_text(cv, text, x0, y0, fill, scale)

    x0, y0, w, h = T["wall_graf_a"]
    for y in range(14, 38):     # sprayed backdrop blob
        for x in range(4, 60):
            if ((x - 32) / 30) ** 2 + ((y - 26) / 13) ** 2 < 1 and rnd.random() < 0.92:
                cv.put(x0 + x, y0 + y, (86, 120, 126))
    bubble(x0 + 9, y0 + 15, "LUA", (214, 190, 96), (36, 30, 40), 4)
    x0, y0, w, h = T["wall_graf_b"]
    bubble(x0 + 6, y0 + 8, "SOL", (190, 84, 70), (230, 226, 210), 4)
    for x in range(w):         # drips + a tag line
        if rnd.random() < 0.25:
            for y in range(30, 30 + rnd.randrange(3, 9)):
                cv.put(x0 + x, y0 + y, (150, 70, 60))
    glyph_text(cv, "DOCE", x0 + 20, y0 + 36, (40, 40, 48), 2)
    x0, y0, w, h = T["wall_top"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((150, 148, 140), 0.85 + rnd.random() * 0.15 - (0.2 if y in (0, h - 1) else 0)))
    x0, y0, w, h = T["gate"]
    for y in range(h):
        for x in range(w):
            c = shade((74, 92, 96), 0.88 + 0.2 * (x % 6 < 2) + (rnd.random() - 0.5) * 0.08)
            if y in (0, 1, h - 10, h - 9) or x in (0, w - 1):
                c = (46, 52, 54)
            if y > h - 9:                      # hazard stripe along the bottom
                c = (210, 170, 50) if ((x + y) // 4) % 2 else (30, 30, 30)
            if rnd.random() < 0.05 + 0.25 * (y / h) ** 4:
                c = mix(c, (130, 72, 40), 0.7)
            cv.put(x0 + x, y0 + y, c)

    # ---------------------------------------------------------- crane
    YEL = (196, 150, 52)
    for name, base, rust in (("crane_paint", YEL, 0.12), ("crane_rust", (122, 76, 46), 0.0)):
        x0, y0, w, h = T[name]
        for y in range(h):
            for x in range(w):
                c = shade(base, 0.9 + (rnd.random() - 0.5) * 0.12)
                if rnd.random() < rust:
                    c = mix(c, (122, 76, 46), 0.8)
                cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["crane_cab"]
    for y in range(h):
        for x in range(w):
            c = shade(YEL, 0.9 + (rnd.random() - 0.5) * 0.12)
            if 6 <= y <= 18 and x % 16 >= 3 and x % 16 <= 13:
                c = mix((80, 92, 100), (34, 38, 44), (y - 6) / 12)
                if (x + y) % 11 < 2:
                    c = (120, 130, 136)
            if y == h - 1 or y == 0:
                c = (60, 52, 40)
            if rnd.random() < 0.06:
                c = mix(c, (122, 76, 46), 0.7)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["crane_dark"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((44, 44, 42), 0.85 + rnd.random() * 0.3))
    x0, y0, w, h = T["crane_truss"]
    for y in range(h):
        for x in range(w):
            c = (34, 36, 38)                              # dark gaps between members
            diag = (x + y) % 32 < 3 or (x - y) % 32 < 3
            if y < 4 or y >= h - 4 or x % 32 < 3 or diag:
                c = shade(YEL, 0.85 + (rnd.random() - 0.5) * 0.15)
                if rnd.random() < 0.1:
                    c = mix(c, (122, 76, 46), 0.7)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["wheel"]
    for y in range(h):
        for x in range(w):
            d = math.hypot(x - 15.5, y - 15.5)
            c = (30, 30, 30) if d > 14 else (70, 70, 66) if d > 5 else (110, 104, 90)
            cv.put(x0 + x, y0 + y, c)
    return cv
