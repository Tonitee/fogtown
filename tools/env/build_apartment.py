"""Builds the player's starter apartment and exports models/env/apartment.glb.

    python3 tools/env/build_apartment.py <repo_root>

Layout approved by Antonio (apartment_layout_v1): an empty main room with a
big window and three moving boxes, a kitchen and a bathroom. It sits on the
first floor of the home apartment block (EnvProps.residential_home), so its
origin is the middle of that building's footprint at floor level and the big
window looks out of the building front (-Y in Blender = +Z in Godot) onto the
street. The facade quads are one-sided, so from inside they are culled and
the window shows the real city.

Blender coordinates, room floor at z = 0:
  main room   x -0.9..4.8,  y -4.8..2.2   (front door in the back wall)
  kitchen     x -4.8..-1.1, y -4.8..-1.3  (open doorway from the main room)
  bathroom    x -4.8..-1.1, y -1.15..2.2  (door from the main room, left open)
Objects:
  apartment_interior        walls, floors, ceilings, fixtures, front door
  apartment_box_1 .. _3     the moving boxes, origin at the middle of their base
  apartment_bed             double bed by the window, headboard on the east wall,
                            origin at the middle of its footprint
  apartment_nightstand      bedside table with a lamp, origin at the middle of its base
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

from layout import APARTMENT, APARTMENT_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export, Vector  # noqa: E402

CEIL = 2.7
FRONT, BACK = -4.8, 2.2          # inner faces of the front (window) and back (hallway) walls
EAST, WEST = 4.8, -4.8           # main room side / kitchen + bathroom side
PART_MAIN, PART_SIDE = -0.9, -1.1        # partition faces (main room side, kitchen/bath side)
KB_K, KB_B = -1.3, -1.15                 # kitchen / bathroom wall faces
FACADE = -5.0                            # outside of the front wall (building facade)
BIG_WIN = (-0.45, 4.35, 0.9, 2.4)        # x0, x1, sill, head
KIT_WIN = (-4.05, -1.55, 0.95, 2.3)    # wide black-framed window over the sink
KIT_DOOR = (-3.8, -2.2, 2.2)             # y0, y1, head (open doorway in the partition)
BATH_DOOR = (-0.2, 0.85, 2.1)            # 1.05 m: the player capsule is 0.8 m wide
FRONT_DOOR = (-0.3, 0.6, 2.1)            # x0, x1, head in the back wall
SPAWN = (0.15, 1.3)                      # where the player wakes up (see apartment.gd)
BOXES = [  # centre x, y, size x, y, z, yaw degrees
    (3.84, -0.1, 0.75, 0.6, 0.5, 8),
    (3.6, 0.8, 0.85, 0.65, 0.55, -6),
    (2.74, 0.25, 0.6, 0.55, 0.45, -14),
]
# Bed: 2.08 x 1.48 m frame (1.4 x 2.0 m mattress), headboard against the east
# wall, long side 0.5 m off the window wall. apartment.gd has the same numbers.
BED = (2.72, 4.8, -4.30, -2.82)          # x0 (foot), x1 (headboard), y0 (window side), y1 (room side)
NIGHTSTAND = (4.36, 4.78, -2.74, -2.34)  # x0, x1, y0, y1
ALL = ("-y", "+y", "+x", "-x", "+z", "-z")
FINE = {"teal_tile": (0.32, 0.64), "chevron": (0.4, 0.8)}   # textures that repeat every (w, h) metres
UP = Vector((0, 0, 1))


def floor(p, x0, x1, y0, y1, z, tile, cell=1.2, down=False):
    nx = max(1, round((x1 - x0) / cell))
    ny = max(1, round((y1 - y0) / cell))
    for i in range(nx):
        for j in range(ny):
            a = x0 + (x1 - x0) * i / nx
            b = x0 + (x1 - x0) * (i + 1) / nx
            c = y0 + (y1 - y0) * j / ny
            d = y0 + (y1 - y0) * (j + 1) / ny
            q = [Vector((a, c, z)), Vector((b, c, z)), Vector((b, d, z)), Vector((a, d, z))]
            if down:
                q = [q[1], q[0], q[3], q[2]]
            p.quad(*q, tile)


def wall(p, left, right, bands, holes=(), col=1.4):
    """Flat wall seen from inside the room: `left` and `right` are its ends as
    the viewer facing it sees them. bands = [(z0, z1, tile), ...] stacked up the
    wall; holes = [(t0, t1, z0, z1), ...] openings, t measured from `left`."""
    left, right = Vector(left), Vector(right)
    length = (right - left).length
    along = (right - left) * (1.0 / length)
    cuts = {0.0, length}
    n = max(1, round(length / col))
    cuts |= {length * k / n for k in range(1, n)}
    for t0, t1, _, _ in holes:
        cuts |= {t0, t1}
    cuts = sorted(c for c in cuts if 0 <= c <= length)
    for ta, tb in zip(cuts, cuts[1:]):
        if tb - ta < 1e-4:
            continue
        mid = (ta + tb) / 2
        gaps = [(z0, z1) for t0, t1, z0, z1 in holes if t0 <= mid <= t1]
        for z0, z1, tile in bands:
            spans = [(z0, z1)]
            for g0, g1 in gaps:
                nxt = []
                for s0, s1 in spans:
                    if g1 <= s0 or g0 >= s1:
                        nxt.append((s0, s1))
                        continue
                    if g0 > s0:
                        nxt.append((s0, g0))
                    if g1 < s1:
                        nxt.append((g1, s1))
                spans = nxt
            for s0, s1 in spans:
                a = left + along * ta
                b = left + along * tb
                # keep texel size steady: rows of at most ~1.3 m, small tiles finer
                cw, ch = FINE.get(tile, (None, 1.3))
                rows = max(1, round((s1 - s0) / ch))
                cols = max(1, round((tb - ta) / cw)) if cw else 1
                for r in range(rows):
                    r0 = s0 + (s1 - s0) * r / rows
                    r1 = s0 + (s1 - s0) * (r + 1) / rows
                    for c in range(cols):
                        ca = a + (b - a) * (c / cols)
                        cb = a + (b - a) * ((c + 1) / cols)
                        p.quad(ca + UP * r0, cb + UP * r0, cb + UP * r1, ca + UP * r1, tile)


def plaster(tile="wall", tiled_to=None, tiled="wall_tile"):
    if tiled_to:
        return [(0, tiled_to, tiled), (tiled_to, CEIL, tile)]
    return [(0, 0.1, "skirting"), (0.1, CEIL, tile)]


def window(p, x0, x1, z0, z1, splits, frame="frame", reveal="frame", sill="sill", transom=True):
    """Reveals, sill and a frame with mullions in the front wall.
    splits: mullion positions as fractions across the window (0 and 1 = the frame sides)."""
    y_in, y_out = FRONT, FACADE
    p.box((x0 - 0.05, y_out, z0 - 0.04), (x1 + 0.05, y_in + 0.1, z0),
          {"+z": sill, "+y": sill, "+x": sill, "-x": sill})
    p.box((x1, y_out, z0), (x1 + 0.02, y_in, z1), {"-x": reveal})       # jambs
    p.box((x0 - 0.02, y_out, z0), (x0, y_in, z1), {"+x": reveal})
    p.box((x0, y_out, z1), (x1, y_in, z1 + 0.02), {"-z": reveal})       # head
    fy0, fy1 = y_out + 0.04, y_out + 0.1
    t = 0.05
    p.box((x0, fy0, z0), (x1, fy1, z0 + t), {s: frame for s in ("+y", "-y", "+z")})
    p.box((x0, fy0, z1 - t), (x1, fy1, z1), {s: frame for s in ("+y", "-y", "-z")})
    for k in splits:
        cx = x0 + (x1 - x0) * k
        a = min(max(cx - t / 2, x0), x1 - t)
        p.box((a, fy0, z0), (a + t, fy1, z1), {s: frame for s in ("+y", "-y", "+x", "-x")})
    if transom:
        mid = (z0 + z1) / 2 + 0.15
        p.box((x0, fy0, mid), (x1, fy1, mid + 0.04), {s: frame for s in ("+y", "-y", "+z", "-z")})


def build_interior():
    p = Part("apartment_interior", APARTMENT, APARTMENT_SIZE)

    # ---------------------------------------------------------------- main room
    floor(p, PART_MAIN, EAST, FRONT, BACK, 0.0, "floor_wood")
    floor(p, PART_MAIN, EAST, FRONT, BACK, CEIL, "ceiling", 1.6, down=True)
    bx0, bx1, bz0, bz1 = BIG_WIN
    wall(p, (EAST, FRONT, 0), (PART_MAIN, FRONT, 0), plaster(),
         [(EAST - bx1, EAST - bx0, bz0, bz1)])
    wall(p, (PART_MAIN, BACK, 0), (EAST, BACK, 0), plaster())
    wall(p, (EAST, BACK, 0), (EAST, FRONT, 0), plaster())
    ky0, ky1, kh = KIT_DOOR
    dy0, dy1, dh = BATH_DOOR
    wall(p, (PART_MAIN, FRONT, 0), (PART_MAIN, BACK, 0), plaster(),
         [(ky0 - FRONT, ky1 - FRONT, 0, kh), (dy0 - FRONT, dy1 - FRONT, 0, dh)])
    window(p, bx0, bx1, bz0, bz1, [0, 0.25, 0.5, 0.75, 1])
    # radiator under the window, bare bulb on a cord
    p.box((1.15, FRONT, 0.15), (2.75, FRONT + 0.12, 0.72),
          {"+y": "radiator", "+z": "steel", "+x": "steel", "-x": "steel"})
    lamp(p, 1.95, -1.3)

    # front door (closed) with its frame, in the back wall
    fx0, fx1, fh = FRONT_DOOR
    p.quad(Vector((fx0, BACK - 0.02, 0)), Vector((fx1, BACK - 0.02, 0)),
           Vector((fx1, BACK - 0.02, fh)), Vector((fx0, BACK - 0.02, fh)), "door")
    for x in (fx0 - 0.08, fx1):
        p.box((x, BACK - 0.05, 0), (x + 0.08, BACK, fh + 0.08), {"-y": "frame", "+x": "frame", "-x": "frame"})
    p.box((fx0 - 0.08, BACK - 0.05, fh), (fx1 + 0.08, BACK, fh + 0.08), {"-y": "frame", "-z": "frame", "+z": "frame"})

    # doorway reveals through the partition (0.2 m thick)
    for y0, y1, h in (KIT_DOOR, BATH_DOOR):
        p.box((PART_SIDE, y1, 0), (PART_MAIN, y1 + 0.001, h), {"-y": "frame"})
        p.box((PART_SIDE, y0 - 0.001, 0), (PART_MAIN, y0, h), {"+y": "frame"})
        p.box((PART_SIDE, y0, h), (PART_MAIN, y1, h + 0.001), {"-z": "frame"})

    # ------------------------------------------------------------------ kitchen
    # Modern look from Antonio's reference photo: white marble slab walls, white
    # handleless fronts with a grip channel, white quartz top with a grey edge,
    # a wide black-framed window over a black sink, flat induction hob, a tall
    # oven column, big pale floor tiles and recessed downlights.
    floor(p, WEST, PART_SIDE, FRONT, KB_K, 0.0, "floor_stone", 1.2)
    floor(p, WEST, PART_SIDE, FRONT, KB_K, CEIL, "ceiling", 1.6, down=True)
    marble = [(0, CEIL, "marble")]
    kx0, kx1, kz0, kz1 = KIT_WIN
    wall(p, (PART_SIDE, FRONT, 0), (WEST, FRONT, 0), marble,
         [(PART_SIDE - kx1, PART_SIDE - kx0, kz0, kz1)])
    wall(p, (WEST, FRONT, 0), (WEST, KB_K, 0), marble)
    wall(p, (PART_SIDE, KB_K, 0), (PART_SIDE, FRONT, 0), marble, [(KB_K - ky1, KB_K - ky0, 0, kh)])
    wall(p, (WEST, KB_K, 0), (PART_SIDE, KB_K, 0), marble)
    window(p, kx0, kx1, kz0, kz1, [0, 0.22, 0.78, 1], frame="frame_black", reveal="marble",
           sill="counter_top", transom=False)
    # L counter: along the front wall (sink under the window) and the west wall (hob)
    body, top = 0.87, 0.92

    def unit(lo, hi, front):
        faces = {front: "cabinet"}
        p.box(lo, (hi[0], hi[1], body), faces)
        grow = {"+y": (0, 0, 0, 0.02), "+x": (0, 0.02, 0, 0)}[front]
        p.box((lo[0] - grow[0], lo[1] - grow[2], body), (hi[0] + grow[1], hi[1] + grow[3], top),
              {"+z": "counter_top", front: "counter_edge"})

    units = 6
    run = (PART_SIDE - 0.02 - WEST) / units
    for u in range(units):
        x0 = WEST + u * run
        unit((x0, FRONT, 0), (x0 + run, FRONT + 0.6, 0), "+y")
    p.box((PART_SIDE - 0.02, FRONT, body), (PART_SIDE, FRONT + 0.62, top), {"+x": "counter_edge"})
    sx = (kx0 + kx1) / 2
    p.quad(Vector((sx - 0.4, -4.72, top + 0.004)), Vector((sx + 0.4, -4.72, top + 0.004)),
           Vector((sx + 0.4, -4.32, top + 0.004)), Vector((sx - 0.4, -4.32, top + 0.004)), "sink_black")
    # black gooseneck tap and a soap pump
    p.box((sx - 0.03, -4.78, top), (sx + 0.03, -4.72, top + 0.42), {s: "dark" for s in ALL[:5]})
    p.box((sx - 0.03, -4.78, top + 0.38), (sx + 0.03, -4.52, top + 0.43), {s: "dark" for s in ALL})
    p.box((sx - 0.03, -4.56, top + 0.3), (sx + 0.03, -4.52, top + 0.38), {s: "dark" for s in ALL})
    p.box((sx + 0.25, -4.76, top), (sx + 0.29, -4.72, top + 0.22), {s: "dark" for s in ALL[:5]})
    wy0, wy1 = FRONT + 0.6, -2.25
    n = 3
    for u in range(n):
        a = wy0 + (wy1 - wy0) * u / n
        b = wy0 + (wy1 - wy0) * (u + 1) / n
        unit((WEST, a, 0), (WEST + 0.6, b, 0), "+x")
    p.box((WEST, wy1, 0), (WEST + 0.62, wy1 + 0.001, top), {"+y": "counter_top"})
    p.quad(Vector((WEST + 0.08, -3.75, top + 0.004)), Vector((WEST + 0.52, -3.75, top + 0.004)),
           Vector((WEST + 0.52, -3.1, top + 0.004)), Vector((WEST + 0.08, -3.1, top + 0.004)), "hob")
    # tall column: cupboard, built-in oven, cupboard (stands in for the fridge too)
    cy0, cy1 = -2.2, -1.45
    for z0, z1, tile in ((0, 0.85, "cabinet"), (0.85, 1.55, "oven"), (1.55, 2.3, "cabinet")):
        p.box((WEST, cy0, z0), (WEST + 0.65, cy1, z1), {"+x": tile})
    p.box((WEST, cy0, 0), (WEST + 0.65, cy1, 2.3), {"-y": "counter_top", "+z": "counter_top"})
    for x, y in ((-3.8, -4.0), (-2.1, -4.0), (-3.8, -2.4), (-2.1, -2.4)):
        downlight(p, x, y)

    # ----------------------------------------------------------------- bathroom
    # From Antonio's reference photo: teal stacked tiles in a glass-walled shower,
    # white chevron wallpaper behind a walnut floating vanity with a brass tap,
    # round brass mirror and sconce, big hex terrazzo floor, white walls.
    sx, sy = WEST + 1.2, BACK - 1.2                       # shower corner x WEST..sx, y sy..BACK
    floor(p, WEST, PART_SIDE, KB_B, BACK, 0.0, "terrazzo", 0.64)
    floor(p, WEST, PART_SIDE, KB_B, BACK, CEIL, "ceiling", 1.6, down=True)
    white = [(0, CEIL, "ceiling")]
    teal = [(0, CEIL, "teal_tile")]
    wall(p, (PART_SIDE, KB_B, 0), (WEST, KB_B, 0), white)
    wall(p, (WEST, KB_B, 0), (WEST, sy, 0), white)
    wall(p, (WEST, sy, 0), (WEST, BACK, 0), teal)
    wall(p, (WEST, BACK, 0), (sx, BACK, 0), teal)
    wall(p, (sx, BACK, 0), (PART_SIDE, BACK, 0), [(0, CEIL, "chevron")])
    wall(p, (PART_SIDE, BACK, 0), (PART_SIDE, KB_B, 0), white, [(BACK - dy1, BACK - dy0, 0, dh)])
    # bathroom door, swung open into the room
    p.box((PART_SIDE - (dy1 - dy0) + 0.02, dy0, 0.02), (PART_SIDE - 0.02, dy0 + 0.04, dh - 0.03),
          {"+y": "door_bath", "-y": "door_bath", "-x": "frame", "+z": "frame"})
    # toilet: cistern on the west wall, bowl and seat
    p.box((WEST, -0.98, 0.42), (WEST + 0.2, -0.52, 0.85), {s: "porcelain" for s in ("+x", "+y", "-y", "+z")})
    bowl = [ring((WEST + 0.48, -0.75, z), r * 0.3, r * 0.21, 8) for z, r in ((0.0, 0.75), (0.25, 0.85), (0.4, 1.0))]
    p.loft(bowl, "porcelain", cap_top="porcelain")
    p.box((WEST + 0.2, -0.95, 0.4), (WEST + 0.3, -0.55, 0.45), {s: "porcelain" for s in ALL})
    # walnut floating vanity: three fronts, pale stone top, white basin, brass tap
    vx0, vx1, vd = -2.95, -1.45, 0.5
    for k in range(3):
        a = vx0 + (vx1 - vx0) * k / 3
        b = vx0 + (vx1 - vx0) * (k + 1) / 3
        p.box((a, BACK - vd, 0.3), (b, BACK, 0.82), {"-y": "walnut", "-z": "walnut"})
    p.box((vx0, BACK - vd, 0.3), (vx1, BACK, 0.82), {"+x": "walnut", "-x": "walnut"})
    p.box((vx0 - 0.02, BACK - vd - 0.02, 0.82), (vx1 + 0.02, BACK, 0.86),
          {"+z": "counter_top", "-y": "counter_top", "+x": "counter_top", "-x": "counter_top"})
    bx = -2.05
    p.quad(Vector((bx - 0.24, BACK - 0.42, 0.864)), Vector((bx + 0.24, BACK - 0.42, 0.864)),
           Vector((bx + 0.24, BACK - 0.12, 0.864)), Vector((bx - 0.24, BACK - 0.12, 0.864)), "porcelain")
    p.box((bx - 0.025, BACK - 0.08, 0.86), (bx + 0.025, BACK - 0.03, 1.12), {s: "brass" for s in ALL[:5]})
    p.box((bx - 0.02, BACK - 0.2, 1.07), (bx + 0.02, BACK - 0.03, 1.11), {s: "brass" for s in ALL})
    p.box((bx + 0.06, BACK - 0.06, 1.04), (bx + 0.16, BACK - 0.04, 1.06), {s: "brass" for s in ALL})
    # round brass mirror over the basin, sconce to its left
    disc(p, (bx, BACK - 0.006, 1.6), 0.42, "brass")
    disc(p, (bx, BACK - 0.012, 1.6), 0.38, "mirror")
    sc = -2.75
    p.box((sc - 0.06, BACK - 0.02, 1.62), (sc + 0.06, BACK, 1.8), {s: "brass" for s in ALL[:5]})
    p.box((sc - 0.01, BACK - 0.12, 1.85), (sc + 0.01, BACK - 0.02, 1.88), {s: "brass" for s in ALL})
    glow = [ring((sc, BACK - 0.12, z), 0.05, 0.05, 6) for z in (1.3, 1.36, 1.8, 1.86)]
    glow[0] = ring((sc, BACK - 0.12, 1.3), 0.03, 0.03, 6)
    glow[-1] = ring((sc, BACK - 0.12, 1.86), 0.03, 0.03, 6)
    p.loft(glow, "lamp", cap_bottom="lamp", cap_top="lamp")
    # walk-in shower: small hex tray with a teal-tiled kerb, brass rain head and valve,
    # black glass frame (the glass itself is a see-through quad added in apartment.gd)
    p.box((WEST, sy, 0), (sx, BACK, 0.06), {"+z": "shower_floor", "+x": "teal_tile", "-y": "teal_tile"})
    p.box((-4.25, BACK - 0.35, 2.0), (-4.21, BACK, 2.04), {s: "brass" for s in ALL})
    p.loft([ring((-4.23, BACK - 0.4, 1.96), 0.1, 0.1, 8), ring((-4.23, BACK - 0.4, 2.0), 0.06, 0.06, 8)],
           "brass", cap_bottom="steel", cap_top="brass")
    p.box((-4.29, BACK - 0.03, 1.12), (-4.17, BACK, 1.24), {s: "brass" for s in ALL[:5]})
    t, top = 0.03, 2.05
    p.box((WEST, sy - t / 2, top - t), (sx + t / 2, sy + t / 2, top), {s: "frame_black" for s in ALL})
    p.box((sx - t / 2, sy, top - t), (sx + t / 2, BACK, top), {s: "frame_black" for s in ALL})
    for x, y in ((sx, sy), (sx, BACK - 0.02), (WEST + 0.02, sy), (WEST + 0.6, sy)):
        p.box((x - t / 2, y - t / 2, 0.06), (x + t / 2, y + t / 2, top), {s: "frame_black" for s in ALL[:4]})
    hx = WEST + 0.5                                       # door pull on the front glass
    p.box((hx - 0.015, sy - 0.07, 0.85), (hx + 0.015, sy - 0.05, 1.25), {s: "dark" for s in ALL})
    for z in (0.9, 1.2):
        p.box((hx - 0.01, sy - 0.05, z - 0.01), (hx + 0.01, sy, z + 0.01), {s: "dark" for s in ALL})
    for x, y in ((-2.6, 0.2), (-4.2, 1.6)):
        downlight(p, x, y)
    return p


def downlight(p, x, y, r=0.09):
    z = CEIL - 0.004
    p.quad(Vector((x + r, y - r, z)), Vector((x - r, y - r, z)),
           Vector((x - r, y + r, z)), Vector((x + r, y + r, z)), "downlight")


def disc(p, center, r, tile, n=16):
    """Round flat disc on the back wall, facing -Y (into the room)."""
    cx, y, cz = center
    u0, v0, u1, v1 = p.rect(tile)
    pts, uvs = [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        pts.append(Vector((cx + r * c, y, cz + r * s)))
        uvs.append((u0 + (u1 - u0) * (0.5 + c / 2), v0 + (v1 - v0) * (0.5 + s / 2)))
    p.face(pts, uvs)


def lamp(p, x, y):
    p.box((x - 0.01, y - 0.01, CEIL - 0.45), (x + 0.01, y + 0.01, CEIL), {s: "dark" for s in ALL[:4]})
    p.box((x - 0.05, y - 0.05, CEIL - 0.5), (x + 0.05, y + 0.05, CEIL - 0.45), {s: "dark" for s in ALL})
    bulb = [ring((x, y, CEIL - 0.5 - dz), r, r, 6) for dz, r in ((0.0, 0.035), (0.06, 0.06), (0.13, 0.03))]
    p.loft(bulb, "lamp", cap_bottom="lamp")


def build_box(i, cx, cy, sx, sy, sz, yaw):
    p = Part("apartment_box_%d" % (i + 1), APARTMENT, APARTMENT_SIZE)
    p.box((-sx / 2, -sy / 2, 0), (sx / 2, sy / 2, sz),
          {"-y": "box_side", "+y": "box_side", "+x": "box_side", "-x": "box_side", "+z": "box_top"})
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    p.verts = [Vector((v.x * c - v.y * s, v.x * s + v.y * c, v.z)) for v in p.verts]
    p.origin = Vector((cx, cy, 0))
    return p


def extrude_x(p, profile, x0, x1, tile, cap0=None, cap1=None):
    """Sweeps a (y, z) profile (outside first to outside last, over the top)
    along x from x0 to x1: the top of a duvet. Optional end caps."""
    for (ya, za), (yb, zb) in zip(profile, profile[1:]):
        p.quad(Vector((x0, ya, za)), Vector((x1, ya, za)), Vector((x1, yb, zb)), Vector((x0, yb, zb)), tile)
    for x, tile_c, flip in ((x0, cap0, False), (x1, cap1, True)):
        if not tile_c:
            continue
        u0, v0, u1, v1 = p.rect(tile_c)
        ys = [y for y, _ in profile]
        zs = [z for _, z in profile]
        pts = [Vector((x, y, z)) for y, z in profile]
        uvs = [(u0 + (u1 - u0) * (y - min(ys)) / (max(ys) - min(ys)),
                v0 + (v1 - v0) * (z - min(zs)) / (max(zs) - min(zs))) for y, z in profile]
        if flip:
            pts, uvs = pts[::-1], uvs[::-1]
        p.face(pts, uvs)


def build_bed():
    """Low oak platform bed, white mattress, slate linen duvet turned down at
    the head with the sheet folded over it, two plump pillows."""
    p = Part("apartment_bed", APARTMENT, APARTMENT_SIZE)
    x0, x1, y0, y1 = BED
    hb = 0.06                                   # headboard thickness
    rail = 0.04
    # legs (set in a little) and the rails of the platform
    for lx in (x0 + 0.06, x1 - hb - 0.1):
        for ly in (y0 + 0.06, y1 - 0.1):
            p.box((lx, ly, 0), (lx + 0.04, ly + 0.04, 0.1), {s: "oak" for s in ALL[:4]})
    p.box((x0, y0, 0.1), (x1 - hb, y0 + rail, 0.3), {s: "oak" for s in ("-y", "+z", "-z", "-x")})
    p.box((x0, y1 - rail, 0.1), (x1 - hb, y1, 0.3), {s: "oak" for s in ("+y", "+z", "-z", "-x")})
    p.box((x0, y0 + rail, 0.1), (x0 + rail, y1 - rail, 0.3), {s: "oak" for s in ("-x", "+z", "-z")})
    p.box((x0 + rail, y0 + rail, 0.1), (x1 - hb, y1 - rail, 0.12), {"-z": "oak"})
    # headboard: one panel with a thin top cap
    p.box((x1 - hb, y0, 0), (x1, y1, 1.0), {"-x": "oak", "+y": "oak", "-y": "oak"})
    p.box((x1 - hb - 0.015, y0 - 0.01, 1.0), (x1, y1 + 0.01, 1.03), {s: "oak" for s in ALL[:5]})
    # mattress, sheet on top
    mx0, mx1, my0, my1 = x0 + 0.04, x1 - hb, y0 + 0.04, y1 - 0.04
    mt = 0.5
    p.box((mx0, my0, 0.28), (mx1, my1, mt), {"-y": "mattress", "+y": "mattress", "-x": "mattress", "+z": "linen"})
    # duvet: puffed in the middle, hanging over the sides and the foot,
    # turned down 0.7 m from the headboard with the sheet folded over its edge
    dx1 = mx1 - 0.7
    prof = [(y0 - 0.03, 0.24), (y0 - 0.03, 0.52), (my0 + 0.08, 0.57), ((y0 + y1) / 2, 0.59),
            (my1 - 0.08, 0.57), (y1 + 0.03, 0.52), (y1 + 0.03, 0.24)]
    extrude_x(p, prof, x0 - 0.03, dx1, "duvet", cap0="duvet")
    mid = (y0 + y1) / 2
    fold = [(y + 0.006 * (y > mid) - 0.006 * (y < mid), z + 0.006) for y, z in prof]
    fold[0] = (fold[0][0], 0.42)
    fold[-1] = (fold[-1][0], 0.42)
    extrude_x(p, fold, dx1 - 0.2, dx1 + 0.005, "linen", cap1="linen")
    # two pillows against the headboard, slightly askew
    for cy, yaw, k in (((my0 + my1) / 2 + 0.35, 0.04, 1.0), ((my0 + my1) / 2 - 0.35, -0.06, 0.97)):
        cx = mx1 - 0.27
        rings = []
        for z, rx, ry in ((mt, 0.19, 0.28), (mt + 0.06, 0.23, 0.32), (mt + 0.12, 0.2, 0.29), (mt + 0.15, 0.12, 0.21)):
            r = ring((0, 0, z), rx * k, ry * k, 10, phase=math.pi / 10)
            c, s = math.cos(yaw), math.sin(yaw)
            rings.append([Vector((cx + v.x * c - v.y * s, cy + v.x * s + v.y * c, v.z)) for v in r])
        p.loft(rings, "linen", cap_top="linen")
    p.origin = Vector(((x0 + x1) / 2, (y0 + y1) / 2, 0))
    p.verts = [v - p.origin for v in p.verts]
    return p


def build_nightstand():
    """Walnut bedside table with one drawer (bar handle) facing the room's
    middle, oak top, a small lamp with a linen shade."""
    p = Part("apartment_nightstand", APARTMENT, APARTMENT_SIZE)
    x0, x1, y0, y1 = NIGHTSTAND
    h = 0.52
    p.box((x0, y0, 0.06), (x1, y1, h - 0.03), {"-x": "walnut", "+y": "walnut", "-y": "walnut", "-z": "walnut"})
    for lx in (x0 + 0.02, x1 - 0.05):
        for ly in (y0 + 0.02, y1 - 0.05):
            p.box((lx, ly, 0), (lx + 0.03, ly + 0.03, 0.06), {s: "dark" for s in ALL[:4]})
    p.box((x0 - 0.01, y0 - 0.01, h - 0.03), (x1 + 0.0, y1 + 0.01, h), {s: "oak" for s in ALL[:5]})
    # lamp: dark round base and stem, linen drum shade
    lx, ly = (x0 + x1) / 2 + 0.04, (y0 + y1) / 2 + 0.02
    p.loft([ring((lx, ly, h), 0.07, 0.07, 8), ring((lx, ly, h + 0.03), 0.06, 0.06, 8)], "dark", cap_top="dark")
    p.box((lx - 0.01, ly - 0.01, h + 0.03), (lx + 0.01, ly + 0.01, h + 0.24), {s: "dark" for s in ALL[:4]})
    p.loft([ring((lx, ly, h + 0.18), 0.13, 0.13, 10), ring((lx, ly, h + 0.36), 0.11, 0.11, 10)],
           "linen", cap_top="linen", cap_bottom="lamp")
    p.origin = Vector(((x0 + x1) / 2, (y0 + y1) / 2, 0))
    p.verts = [v - p.origin for v in p.verts]
    return p


def main():
    reset_scene()
    mat = atlas_material("apartment", os.path.join(ROOT, "models", "env", "apartment_atlas.png"))
    parts = [build_interior()] + [build_box(i, *b) for i, b in enumerate(BOXES)] + [build_bed(), build_nightstand()]
    export(parts, mat, os.path.join(ROOT, "models", "env", "apartment.glb"))


main()
