"""Paints models/env/harbor_atlas.png (layout HARBOR in layout.py).
Called from make_textures.py. Plaster pixels are written with alpha 0 around
neutral grey (150) so each warehouse/gatehouse gets its own colour in game."""
import math
import random

from layout import HARBOR, HARBOR_SIZE
from make_textures import Canvas, shade, mix, glyph_text, GLYPHS

GLYPHS.update({
    "P": ["110", "101", "110", "100", "100"], "R": ["110", "101", "110", "101", "101"],
    "K": ["101", "101", "110", "101", "101"], "H": ["101", "101", "111", "101", "101"],
    "G": ["011", "100", "101", "101", "011"],
    "J": ["001", "001", "001", "101", "010"],
})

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
            # oxide-red steel door, like the old port's sheds
            c = shade((150, 54, 42), 0.9 + 0.15 * (y % 3 == 0) + (rnd.random() - 0.5) * 0.05)
            if y % 3 == 2:
                c = (98, 36, 30)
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
                c = shade((146, 52, 40), 0.85 + 0.1 * (plank % 3) + (rnd.random() - 0.5) * 0.06)
                if x == aw // 2 or x % 4 == 3:
                    c = (92, 34, 28)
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
    paint_batch2(cv, rnd, plaster, brick, outline_rect, arch_glass, pilasters, plinth)
    return cv


def paint_batch2(cv, rnd, plaster, brick, outline_rect, arch_glass, pilasters, plinth):
    T = HARBOR
    WHITE = (226, 222, 210)
    IRON = (40, 42, 44)
    GREEN = (52, 92, 70)

    def band(x0, y0, w, f, a=0):
        for x in range(w):
            cv.put(x0 + x, y0, shade(PLASTER, f), a)

    def balcony(x0, y0, w):
        cv.rect(x0, y0, w, 2, shade(STONE, 1.0))
        for x in range(0, w, 3):
            cv.rect(x0 + x, y0 - 7, 1, 7, IRON)
        cv.rect(x0, y0 - 8, w, 1, IRON)
        cv.rect(x0, y0 - 4, w, 1, IRON)

    def french_window(x0, y0, w, h, shutters=GREEN):
        for y in range(h):
            for x in range(w):
                c = mix((70, 82, 90), (26, 30, 36), y / h)
                if x in (0, w // 2, w - 1) or y in (0, h // 3, 2 * h // 3, h - 1):
                    c = WHITE
                cv.put(x0 + x, y0 + y, c)
        if shutters:
            for side in (x0 - 7, x0 + w + 1):
                for y in range(h):
                    for x in range(6):
                        c = shade(shutters, 0.85 + 0.25 * (y % 3 == 0))
                        cv.put(side + x, y0 + y, c)

    def stall_goods(x0, y0, w, h):
        cols = [(196, 60, 40), (220, 170, 50), (90, 140, 60), (200, 110, 40), (150, 60, 110), (230, 220, 190)]
        for y in range(0, h, 3):
            for x in range(0, w, 3):
                if rnd.random() < 0.8:
                    cv.rect(x0 + x, y0 + y, 2, 2, cols[rnd.randrange(len(cols))])

    # ---------------------------------------------------------- market bays
    for name in ("mk_arch", "mk_door", "mk_tower"):
        x0, y0, w, h = T[name]
        plaster(x0, y0, w, h, streaks=5)
        for y in range(64, h - 8):         # rusticated ground floor
            if (y - 64) % 8 == 7:
                band(x0, y0 + y, w, 0.72)
        band(x0, y0 + 60, w, 1.15); band(x0, y0 + 61, w, 1.12); band(x0, y0 + 63, w, 0.7)
        band(x0, y0 + 4, w, 1.15); band(x0, y0 + 6, w, 0.72)
        plinth(x0, y0 + h - 8, w)
    for name in ("mk_arch", "mk_door"):
        x0, y0, w, h = T[name]
        pilasters(x0, y0 + 8, w, 52)
        french_window(x0 + 22, y0 + 16, 20, 34, None)
        outline_rect(x0 + 19, y0 + 13, 26, 39, shade(PLASTER, 1.15), 0)
        for t in range(5):
            cv.rect(x0 + 18 + t * 2, y0 + 11 - t, 28 - t * 4, 1, shade(PLASTER, 1.15), 0)
        balcony(x0 + 16, y0 + 52, 32)
    # shop arch: half-rolled green shutter, stall inside
    x0, y0, w, h = T["mk_arch"]
    ax, ay, aw, ah = x0 + 12, y0 + 72, 40, 48
    r = aw / 2
    for y in range(ah):
        for x in range(aw):
            if y < r and (x - r + 0.5) ** 2 + (y - r + 0.5) ** 2 > r * r:
                continue
            c = (30, 28, 26)
            if y < 26:
                c = shade(GREEN, 0.8 + 0.3 * (y % 3 == 0)) if y > 8 else (40, 44, 40)
            cv.put(ax + x, ay + y, c)
    stall_goods(ax + 3, ay + 30, aw - 6, 10)
    cv.rect(ax, ay + 40, aw, 8, (96, 70, 48))
    for t in range(-1, 2):
        cv.rect(x0 + 29 + t, y0 + 68, 6 - 2 * abs(t), 5, shade(STONE, 1.1))
    # entrance: keystone + market sign over where the arch is cut
    x0, y0, w, h = T["mk_door"]
    for t in range(-1, 2):
        cv.rect(x0 + 29 + t, y0 + 66, 6 - 2 * abs(t), 6, shade(STONE, 1.1))
    # corner tower: rusticated quoins, oculus up top, tall window below
    x0, y0, w, h = T["mk_tower"]
    for y in range(8, h - 8):
        for x in list(range(0, 6)) + list(range(w - 6, w)):
            if (y // 6) % 2 == 0 or x in (0, 1, w - 1, w - 2):
                cv.put(x0 + x, y0 + y, shade(PLASTER, 1.1 if x < 3 or x > w - 4 else 0.85), 0)
    cx, cy = x0 + 32, y0 + 32
    for y in range(-14, 15):
        for x in range(-11, 12):
            d = (x / 11) ** 2 + (y / 14) ** 2
            if d < 1:
                c = (26, 30, 36) if d < 0.7 else shade(STONE, 1.1)
                cv.put(cx + x, cy + y, c)
    arch_glass(x0 + 22, y0 + 74, 20, 38, (58, 56, 50), (2, 2))

    # ---------------------------------------------------------- courtyard stall
    x0, y0, w, h = T["mk_inner"]
    cv.rect(x0, y0, w, h, (60, 54, 46))
    awn = [(170, 52, 44), (226, 220, 200)] if rnd.random() < 2 else None
    for y in range(4, 16):
        for x in range(w):
            c = awn[(x // 6) % 2]
            if y == 15 and x % 6 < 3:
                c = (40, 36, 32)
            cv.put(x0 + x, y0 + y, shade(c, 0.9 + 0.1 * (y < 8)))
    cv.rect(x0, y0, w, 4, shade(PLASTER, 0.9))
    for y in range(16, 40):
        for x in range(w):
            cv.put(x0 + x, y0 + y, (36, 32, 28))
    cv.rect(x0 + 4, y0 + 22, w - 8, 2, (110, 90, 60))         # shelf
    stall_goods(x0 + 5, y0 + 17, w - 10, 5)
    stall_goods(x0 + 5, y0 + 25, w - 10, 12)
    cv.rect(x0 + 6, y0 + 18, 10, 6, (220, 210, 170))           # menu board
    for x in range(8, 15, 2):
        cv.put(x0 + x, y0 + 20, (60, 60, 60)); cv.put(x0 + x, y0 + 22, (60, 60, 60))
    for y in range(40, h - 4):                                  # counter, glass case on top
        for x in range(w):
            c = shade((122, 88, 58), 0.85 + 0.2 * ((x // 8) % 2))
            if y < 46:
                c = mix((150, 170, 170), (90, 110, 110), (y - 40) / 6)
            if y == 46:
                c = (200, 196, 186)
            cv.put(x0 + x, y0 + y, c)
    stall_goods(x0 + 4, y0 + 41, w - 8, 4)
    cv.rect(x0, y0 + h - 4, w, 4, shade(STONE, 0.8))

    # ---------------------------------------------------------- church
    x0, y0, w, h = T["ch_tower"]
    plaster(x0, y0, w, h, streaks=4)
    pilasters(x0, y0, w, h)
    band(x0, y0 + 6, w, 1.15); band(x0, y0 + 8, w, 0.7)
    band(x0, y0 + 62, w, 1.15); band(x0, y0 + 64, w, 0.7)
    ax, ay, aw, ah = x0 + 16, y0 + 14, 32, 42                  # belfry
    for y in range(ah):
        for x in range(aw):
            if y < 16 and (x - 15.5) ** 2 + (y - 15.5) ** 2 > 16 * 16:
                continue
            c = (24, 22, 22)
            if abs(math.hypot(x - 15.5, y - 15.5) - 16) < 1.3 and y < 16 or x in (0, aw - 1):
                c = shade(STONE, 1.1)
            cv.put(ax + x, ay + y, c)
    for y in range(18):                                          # bell
        half = 3 + y // 3
        cv.rect(ax + 16 - half, ay + 18 + y, half * 2, 1, (120, 96, 50) if y % 5 else (90, 70, 36))
    cv.rect(ax - 2, ay + ah, aw + 4, 2, shade(STONE, 1.0))
    arch_glass(x0 + 26, y0 + 80, 12, 26, (58, 56, 50), (2, 2))
    x0, y0, w, h = T["ch_front"]
    plaster(x0, y0, w, h, streaks=6)
    for px in (0, 30, 94, 124):
        for y in range(10, h - 8):
            for x in range(4):
                cv.put(x0 + px + x, y0 + y, shade(PLASTER, 1.12 if x < 2 else 0.88), 0)
    band(x0, y0 + 6, w, 1.15); band(x0, y0 + 8, w, 0.7)
    cx, cy = x0 + 64, y0 + 34                                    # rose window
    for y in range(-18, 19):
        for x in range(-18, 19):
            d = math.hypot(x, y)
            if d < 18:
                if d > 15:
                    c = shade(STONE, 1.1)
                else:
                    a = math.atan2(y, x)
                    c = [(120, 40, 50), (50, 70, 120), (180, 140, 60)][int((a + math.pi) / (math.pi / 4)) % 3]
                    if d < 4 or int(d) % 6 == 0 or abs(math.sin(a * 4)) < 0.12:
                        c = shade(STONE, 0.9)
                cv.put(cx + x, cy + y, c)
    ax, ay, aw = x0 + 46, y0 + 62, 36                            # portal
    for y in range(h - 8 - (ay - y0)):
        for x in range(aw):
            r = aw / 2
            if y < r and (x - r + 0.5) ** 2 + (y - r + 0.5) ** 2 > r * r:
                continue
            c = shade((92, 60, 38), 0.85 + 0.12 * ((x // 4) % 2))
            if x == aw // 2 or (y - 20) % 14 == 0:
                c = (50, 34, 22)
            if abs(math.hypot(x - r + 0.5, y - r + 0.5) - r) < 2 and y < r or x < 2 or x > aw - 3:
                c = shade(STONE, 1.05)
            cv.put(ax + x, ay + y, c)
    plinth(x0, y0 + h - 8, w)

    # ---------------------------------------------------------- colonial houses
    for name in ("col_shop", "col_shop_b", "col_win"):
        x0, y0, w, h = T[name]
        plaster(x0, y0, w, h, streaks=4)
        for y in range(h):     # rendered corner strips
            for x in (0, 1, w - 2, w - 1):
                cv.put(x0 + x, y0 + y, shade(PLASTER, 1.12), 0)
    x0, y0, w, h = T["col_shop"]                     # arched wooden door + shop window
    dx, dy = x0 + 6, y0 + 18
    for y in range(h - 4 - 18):
        for x in range(18):
            if y < 9 and (x - 8.5) ** 2 + (y - 8.5) ** 2 > 81:
                continue
            c = shade((100, 66, 40), 0.85 + 0.15 * (x % 6 < 3))
            if y < 9:
                c = (40, 46, 52)
            if x in (0, 17) or x == 9:
                c = shade(STONE, 1.0) if x != 9 else (50, 34, 22)
            cv.put(dx + x, dy + y, c)
    for y in range(26):
        for x in range(28):
            c = mix((80, 92, 100), (30, 34, 40), y / 26)
            if x in (0, 27) or y in (0, 25) or x == 14:
                c = WHITE
            cv.put(x0 + 30 + x, y0 + 26 + y, c)
    stall_goods(x0 + 32, y0 + 44, 24, 6)
    cv.rect(x0 + 28, y0 + 16, 32, 7, (120, 40, 36))
    glyph_text(cv, "LOJA", x0 + 33, y0 + 17, (230, 214, 170), 1)
    cv.rect(x0, y0 + h - 4, w, 4, shade(STONE, 0.85))
    x0, y0, w, h = T["col_shop_b"]                   # green door + barred window
    for y in range(40):
        for x in range(16):
            c = shade(GREEN, 0.85 + 0.2 * (y % 8 < 2))
            if x in (0, 15) or y == 0:
                c = shade(STONE, 1.05)
            cv.put(x0 + 40 + x, y0 + 20 + y, c)
    for y in range(22):
        for x in range(18):
            c = mix((70, 82, 90), (26, 30, 36), y / 22)
            if x % 4 == 0:
                c = IRON
            if x in (0, 17) or y in (0, 21):
                c = shade(STONE, 1.05)
            cv.put(x0 + 10 + x, y0 + 22 + y, c)
    cv.rect(x0, y0 + h - 4, w, 4, shade(STONE, 0.85))
    x0, y0, w, h = T["col_win"]
    french_window(x0 + 22, y0 + 14, 20, 40)
    outline_rect(x0 + 21, y0 + 13, 22, 42, shade(STONE, 1.05))
    balcony(x0 + 14, y0 + 56, 36)
    band(x0, y0 + 2, w, 1.12, 0)
    x0, y0, w, h = T["col_azulejo"]                  # blue and white tiles, fixed colour
    for y in range(h):
        for x in range(w):
            tx, ty = x % 8, y % 8
            c = (222, 222, 214)
            if (tx in (3, 4) or ty in (3, 4)) or abs(tx - ty) < 1 or abs(tx + ty - 7) < 1:
                c = (46, 78, 142)
            if tx == 7 or ty == 7:
                c = (190, 192, 188)
            cv.put(x0 + x, y0 + y, shade(c, 0.95 + rnd.random() * 0.08))
    for y in range(44):
        for x in range(26):
            cv.put(x0 + 19 + x, y0 + 10 + y, shade(STONE, 1.15))
    french_window(x0 + 22, y0 + 13, 20, 40, None)
    balcony(x0 + 14, y0 + 56, 36)
    x0, y0, w, h = T["col_cornice"]
    for y in range(h):
        f = (1.2, 1.15, 0.75, 1.1, 1.05, 1.0, 0.95, 0.7, 1.1, 1.0, 0.95, 0.9, 0.85, 0.8, 0.75, 0.6)[y]
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade(PLASTER, f), 0)
    x0, y0, w, h = T["tile_roof"]
    for y in range(h):
        for x in range(w):
            row = y // 8
            k = (x + (4 if row % 2 else 0)) % 8
            c = shade((160, 82, 52), (0.75, 0.9, 1.05, 1.12, 1.1, 1.0, 0.88, 0.7)[k] * (0.9 + 0.12 * ((y % 8) / 8)))
            if y % 8 == 7:
                c = shade(c, 0.6)
            if rnd.random() < 0.05:
                c = mix(c, (70, 80, 60), 0.5)      # moss
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["mansard"]
    for y in range(h):
        for x in range(w):
            k = (x + (2 if (y // 4) % 2 else 0)) % 4
            c = shade((74, 80, 88), 0.85 + 0.08 * k + (rnd.random() - 0.5) * 0.08)
            if y % 4 == 3:
                c = (44, 46, 50)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["azulejo_cap"]
    for y in range(h):
        for x in range(w):
            c = (46, 78, 142) if (x // 4 + y // 4) % 2 else (210, 212, 204)
            cv.put(x0 + x, y0 + y, shade(c, 0.9 + rnd.random() * 0.15))
    for name, txt, bg, fg in (("police", "POLICIA", (34, 62, 120), (236, 236, 230)),
                              ("sign_market", "MERCADO", (40, 70, 52), (220, 186, 90))):
        x0, y0, w, h = T[name]
        cv.rect(x0, y0, w, h, bg)
        outline_rect(x0 + 1, y0 + 1, w - 2, h - 2, fg)
        tw = len(txt) * 4 * 2 - 2
        glyph_text(cv, txt, x0 + (w - tw // 1) // 2 + 1, y0 + 3, fg, 2) if tw <= w - 4 else glyph_text(cv, txt, x0 + 4, y0 + 5, fg, 1)

    # ---------------------------------------------------------- freighter
    x0, y0, w, h = T["hull"]
    for y in range(h):
        for x in range(w):
            if y < 44:
                c = shade((112, 46, 36), 0.85 + 0.15 * (y % 16 == 0) + (rnd.random() - 0.5) * 0.08)
            elif y < 47:
                c = (214, 210, 200)
            else:
                c = shade((30, 30, 32), 0.9 + rnd.random() * 0.2)
            if x % 32 == 31 and y < 44:
                c = shade(c, 0.75)               # plate seams
            cv.put(x0 + x, y0 + y, c)
    for _ in range(26):                          # rust weeping from the deck edge and seams
        sx = rnd.randrange(w)
        for y in range(rnd.randrange(0, 12), rnd.randrange(14, 44)):
            r_, g_, b_, _ = cv.get(x0 + sx, y0 + y)
            cv.put(x0 + sx, y0 + y, mix((r_, g_, b_), (150, 86, 44), 0.55))
    for y in (50, 54, 58):
        cv.rect(x0 + 58, y0 + y, 3, 2, (214, 210, 200))
    x0, y0, w, h = T["hatch"]
    for y in range(h):
        for x in range(w):
            c = shade((70, 92, 78), 0.85 + 0.25 * (x % 8 < 2) + (rnd.random() - 0.5) * 0.1)
            if y % 32 == 0:
                c = (40, 44, 40)
            if rnd.random() < 0.12:
                c = mix(c, (140, 80, 44), 0.7)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["deck"]
    for y in range(h):
        for x in range(w):
            c = shade((96, 100, 92), 0.9 + (rnd.random() - 0.5) * 0.12)
            if x % 32 == 0 or y % 32 == 0:
                c = (64, 66, 62)
            if rnd.random() < 0.06:
                c = mix(c, (140, 80, 44), 0.7)
            cv.put(x0 + x, y0 + y, c)
    for name in ("bridge_win", "bridge_wall"):
        x0, y0, w, h = T[name]
        for y in range(h):
            for x in range(w):
                c = shade((206, 204, 196), 0.9 + (rnd.random() - 0.5) * 0.08)
                if y == h - 1:
                    c = (120, 110, 100)
                cv.put(x0 + x, y0 + y, c)
        for _ in range(8):
            sx = rnd.randrange(w)
            for y in range(rnd.randrange(h // 2), h):
                r_, g_, b_, _ = cv.get(x0 + sx, y0 + y)
                cv.put(x0 + sx, y0 + y, mix((r_, g_, b_), (150, 90, 50), 0.4))
    x0, y0, w, h = T["bridge_win"]
    for y in range(8, 20):
        for x in range(2, w - 2):
            c = mix((70, 86, 96), (24, 28, 34), (y - 8) / 12)
            if x % 10 < 2:
                c = (60, 60, 58)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["bridge_wall"]
    for px in (12, 32, 52):
        for y in range(-4, 5):
            for x in range(-4, 5):
                d = math.hypot(x, y)
                if d < 4.5:
                    cv.put(x0 + px + x, y0 + 13 + y, (60, 60, 58) if d > 3.2 else (40, 52, 60))
    x0, y0, w, h = T["funnel"]
    for y in range(h):
        for x in range(w):
            c = (34, 32, 32) if y < 12 else (168, 50, 40) if y < 34 else (40, 40, 40)
            if 34 <= y < 38:
                c = (214, 210, 200)
            cv.put(x0 + x, y0 + y, shade(c, 0.9 + (rnd.random() - 0.5) * 0.1))
    for k in range(5):                         # made-up company mark: white five-point star
        a = -math.pi / 2 + k * 2 * math.pi / 5
        for r_ in range(0, 8):
            cv.put(int(x0 + 16 + math.cos(a) * r_), int(y0 + 23 + math.sin(a) * r_), (232, 228, 218))
    # ---------------------------------------------------------- ferry + pier
    x0, y0, w, h = T["ferry_side"]
    for y in range(h):
        for x in range(w):
            c = shade((222, 222, 216), 0.94 + rnd.random() * 0.06)
            if 6 <= y < 16:
                c = mix((70, 90, 104), (28, 34, 42), (y - 6) / 10)
                if x % 16 < 2:
                    c = (200, 200, 196)
            if y >= 24:
                c = (40, 66, 110)
            if y == 22:
                c = (190, 60, 50)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["ferry_top"]
    for y in range(h):
        for x in range(w):
            cv.put(x0 + x, y0 + y, shade((200, 200, 194), 0.9 + rnd.random() * 0.1 - (0.15 if (x % 16 == 0 or y % 16 == 0) else 0)))
    x0, y0, w, h = T["planks"]
    for y in range(h):
        for x in range(w):
            board = y // 4
            c = shade([(112, 90, 66), (100, 80, 58), (118, 96, 70)][board % 3], 0.85 + rnd.random() * 0.15)
            if y % 4 == 3:
                c = (40, 34, 28)
            cv.put(x0 + x, y0 + y, c)
    x0, y0, w, h = T["pile"]
    for y in range(h):
        for x in range(w):
            c = shade((70, 58, 46), 0.8 + 0.25 * (x % 5 < 2) + (rnd.random() - 0.5) * 0.1)
            if y > h - 10:
                c = mix(c, (50, 70, 60), 0.5)
            cv.put(x0 + x, y0 + y, c)
