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
BATH_DOOR = (-0.1, 0.7, 2.05)
FRONT_DOOR = (-0.3, 0.6, 2.1)            # x0, x1, head in the back wall
SPAWN = (0.15, 1.3)                      # where the player wakes up (see apartment.gd)
BOXES = [  # centre x, y, size x, y, z, yaw degrees
    (3.84, -0.1, 0.75, 0.6, 0.5, 8),
    (3.6, 0.8, 0.85, 0.65, 0.55, -6),
    (2.74, 0.25, 0.6, 0.55, 0.45, -14),
]
ALL = ("-y", "+y", "+x", "-x", "+z", "-z")
FINE = {"wall_tile": 0.32}               # small-tile textures repeat every this many metres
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
                cell = FINE.get(tile)
                rows = max(1, round((s1 - s0) / (cell or 1.3)))
                cols = max(1, round((tb - ta) / cell)) if cell else 1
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
        r = 0.09
        z = CEIL - 0.004
        p.quad(Vector((x + r, y - r, z)), Vector((x - r, y - r, z)),
               Vector((x - r, y + r, z)), Vector((x + r, y + r, z)), "downlight")

    # ----------------------------------------------------------------- bathroom
    floor(p, WEST, PART_SIDE, KB_B, BACK, 0.0, "floor_tile", 0.6)
    floor(p, WEST, PART_SIDE, KB_B, BACK, CEIL, "ceiling", 1.6, down=True)
    bath = [(0, 1.5, "wall_tile"), (1.5, CEIL, "wall")]
    wall(p, (PART_SIDE, KB_B, 0), (WEST, KB_B, 0), bath)
    wall(p, (WEST, KB_B, 0), (WEST, BACK, 0), bath)
    wall(p, (WEST, BACK, 0), (PART_SIDE, BACK, 0), bath)
    wall(p, (PART_SIDE, BACK, 0), (PART_SIDE, KB_B, 0), bath, [(BACK - dy1, BACK - dy0, 0, dh)])
    # bathroom door, swung open into the room
    p.box((PART_SIDE - 0.78, dy0, 0.02), (PART_SIDE - 0.02, dy0 + 0.04, dh - 0.03),
          {"+y": "door_bath", "-y": "door_bath", "-x": "frame", "+z": "frame"})
    # toilet: cistern on the west wall, bowl and seat
    p.box((WEST, -0.98, 0.42), (WEST + 0.2, -0.52, 0.85), {s: "porcelain" for s in ("+x", "+y", "-y", "+z")})
    bowl = [ring((WEST + 0.48, -0.75, z), r * 0.3, r * 0.21, 8) for z, r in ((0.0, 0.75), (0.25, 0.85), (0.4, 1.0))]
    p.loft(bowl, "porcelain", cap_top="porcelain")
    p.box((WEST + 0.2, -0.95, 0.4), (WEST + 0.3, -0.55, 0.45), {s: "porcelain" for s in ALL})
    # basin with a mirror on the back wall
    p.box((-2.6, BACK - 0.45, 0.75), (-1.8, BACK, 0.88), {s: "porcelain" for s in ("-y", "+x", "-x", "-z", "+z")})
    p.quad(Vector((-2.48, BACK - 0.38, 0.884)), Vector((-1.92, BACK - 0.38, 0.884)),
           Vector((-1.92, BACK - 0.08, 0.884)), Vector((-2.48, BACK - 0.08, 0.884)), "sink")
    p.box((-2.27, BACK - 0.2, 0), (-2.13, BACK, 0.75), {s: "porcelain" for s in ("-y", "+x", "-x")})
    p.quad(Vector((-2.55, BACK - 0.01, 1.2)), Vector((-1.85, BACK - 0.01, 1.2)),
           Vector((-1.85, BACK - 0.01, 1.85)), Vector((-2.55, BACK - 0.01, 1.85)), "mirror")
    # shower tray in the corner, curtain on a rod round the two open sides
    sx, sy = WEST + 1.0, BACK - 1.0
    p.box((WEST, sy, 0), (sx, BACK, 0.08), {"+z": "shower_floor", "+x": "porcelain", "-y": "porcelain"})
    for a, b in (((WEST, sy, 0.25), (sx - 0.1, sy, 0.25)), ((sx, sy + 0.1, 0.25), (sx, BACK, 0.25))):
        a, b = Vector(a), Vector(b)
        h = Vector((0, 0, 1.75))
        p.quad(b, a, a + h, b + h, "curtain")
        p.quad(a, b, b + h, a + h, "curtain", flip_u=True)
    p.box((WEST, sy - 0.02, 2.0), (sx + 0.02, sy + 0.02, 2.03), {s: "steel" for s in ALL})
    p.box((sx - 0.02, sy, 2.0), (sx + 0.02, BACK, 2.03), {s: "steel" for s in ALL})
    p.box((WEST, BACK - 0.55, 1.85), (WEST + 0.18, BACK - 0.45, 1.92), {s: "steel" for s in ALL})
    lamp(p, -2.95, 0.5)
    return p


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


def main():
    reset_scene()
    mat = atlas_material("apartment", os.path.join(ROOT, "models", "env", "apartment_atlas.png"))
    parts = [build_interior()] + [build_box(i, *b) for i, b in enumerate(BOXES)]
    export(parts, mat, os.path.join(ROOT, "models", "env", "apartment.glb"))


main()
