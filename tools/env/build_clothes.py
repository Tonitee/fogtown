"""Builds the clothes store interior and the display garments, and exports
models/env/clothes.glb.

    python3 tools/env/build_clothes.py <repo_root>      (bpy, or plain Python via glbkit)

The interior fits inside the ground floor of the "tenement_deli" building
shell (same origin, shop front facing -Y in Blender = +Z in Godot), but uses
the whole ground floor: x -4.8..4.8, y -4.8..4.8, 3.7 m high. Oak floor with a
runner from the door, green panelling under plaster, a walnut counter with a
brass register in front of shelves of folded stock, a tall mirror, a
curtained fitting room in the back right corner, and three displays:

  TOPS   face-out hooks along the left wall (x -4.8), five hangers
  PANTS  a walnut table, centre right, five folded stacks on it
  SHOES  a shelf unit on the right wall (x 4.8), three pairs on its middle shelf

plus three mannequin plinths (window, front right, middle left) and a sign board that
covers the shell's own sign. scripts/world/clothes_store.gd places the
garments on the spots listed in SPOTS below and dresses the mannequins.

Objects:
  clothes_interior   room, furniture, hangers, plinths, sign (clothes_atlas.png)
  display_jacket     a top on a hanger, origin at the hanger hook, front -Y
  display_pants      three folded trousers, origin under the stack, front -Y
  display_shoes      a pair of shoes, origin between them on the floor, toes -Y
The display_* objects are UV-mapped into the hero atlas layout
(tools/hero/palette.py), so each one can be drawn with the atlas of the piece
it shows: same colours, panels, seams and folds as on the body.
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))
sys.path.insert(0, os.path.join(ROOT, "tools", "hero"))

try:
    import bpy  # noqa: F401  (registers mathutils)
    from mathutils import Vector
except ImportError:
    bpy = None
    from glbkit import Vector

from layout import CLOTHES, CLOTHES_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402
import palette  # noqa: E402

X0, X1 = -4.8, 4.8         # room extent (inner wall faces)
Y0, Y1 = -4.8, 4.8
CEIL = 3.7
FLOOR_Z = 0.02
DOOR = (-0.75, 0.75, 2.3)          # doorway in the front wall (x0, x1, top)
WINDOW = (-4.6, -1.8, 0.9, 3.0)    # inside of the shop window (x0, x1, z0, z1)
UP = Vector((0, 0, 1))
SIDES4 = ("-y", "+y", "+x", "-x")

# Display spots (Blender coords). Keep in step with scripts/world/clothes_store.gd.
HOOK_X, HOOK_Z = -4.62, 1.98
HOOK_YS = (-3.1, -2.4, -1.7, -1.0, -0.3)
TABLE = (1.0, 0.25, 3.0, 1.35, 0.78)              # x0, y0, x1, y1, top
STACK_XS = (1.18, 1.51, 1.84, 2.17, 2.5, 2.83)
STACK_Y = 0.55                                     # legacy PANTS row; SHORTS row behind it
STACK_Y2 = 1.05
SHELF = (4.38, -2.5, 4.8, -0.5)                    # x0, y0, x1, y1
SHELF_ZS = (0.12, 0.55, 1.0, 1.45, 1.9)
SHOE_YS = (-2.05, -1.5, -0.95)
SHOE_Z = 1.0
PLINTHS = ((-3.3, -4.05), (3.75, -3.75), (-3.0, 2.2))
FITTING = (3.7, 3.7)                              # curtain front: x from here to X1, at y
# Freestanding double rail (T-SHIRTS on its +x side, SWEATS & HOODIES on -x)
GONDOLA_X = -1.75
GONDOLA_YS = (0.6, 0.04, -0.52, -1.08, -1.64)
GONDOLA_ARM = 0.30
# Second freestanding rail across the right of the room, along x
# (JACKETS & COATS facing the door, -y; WAISTCOATS & WORKWEAR facing the table)
RAIL2_Y = -1.9
RAIL2_XS = (1.1, 1.65, 2.2, 2.75, 3.3)
# Wall rail on the back wall left of the stock shelves (SUITS & SHIRTS)
BACK_XS = (-4.0, -3.35, -2.7, -2.05)
BACK_ARM = 0.30
# Hat stands and glasses on the counter (HATS & GLASSES)
HAT_XS = (-1.30, -1.0, -0.7, -0.4, -0.1)      # cap, cap, beanie, bucket (box), flat cap
HAT_Y = 3.95
HAT_FORM_Z = 1.20                                  # widest ring of the head form


# ---------------------------------------------------------------- room
def grid(p, x0, x1, y0, y1, z, nx, ny, tile, down=False):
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


def inner_wall(p, a, b, z0, z1, tile, segs=1):
    """Wall strip from a to b (seen from inside the room: a on the left)."""
    a, b = Vector(a), Vector(b)
    for k in range(segs):
        pa = a + (b - a) * (k / segs)
        pb = a + (b - a) * ((k + 1) / segs)
        p.quad(pb + UP * z0, pa + UP * z0, pa + UP * z1, pb + UP * z1, tile)


def layered_wall(p, a, b, segs):
    inner_wall(p, a, b, 0.0, 1.0, "wainscot", segs)
    inner_wall(p, a, b, 1.0, 1.1, "trim", segs)
    inner_wall(p, a, b, 1.1, CEIL, "wall", segs)


def build_room(p):
    grid(p, X0, X1, Y0, Y1, FLOOR_Z, 6, 6, "floor")
    grid(p, X0, X1, Y0, Y1, CEIL, 6, 6, "ceiling", down=True)
    layered_wall(p, (X0, Y1, 0), (X0, Y0, 0), 7)            # left
    layered_wall(p, (X1, Y1, 0), (X0, Y1, 0), 7)            # back
    layered_wall(p, (X1, Y0, 0), (X1, Y1, 0), 7)            # right
    dx0, dx1, dtop = DOOR
    wx0, wx1, wz0, wz1 = WINDOW
    fy = Y0
    for x0, x1, n in ((X0, wx0, 1), (wx1, dx0, 1), (dx1, X1, 3)):
        layered_wall(p, (x0, fy, 0), (x1, fy, 0), n)
    inner_wall(p, (wx0, fy, 0), (wx1, fy, 0), 0.0, wz0, "wainscot", 2)
    inner_wall(p, (wx0, fy, 0), (wx1, fy, 0), wz1, CEIL, "wall", 2)
    inner_wall(p, (wx0, fy, 0), (wx1, fy, 0), wz0, wz1, "window_in", 1)
    inner_wall(p, (dx0, fy, 0), (dx1, fy, 0), dtop, CEIL, "wall", 1)
    for x in (dx0 - 0.08, dx1):
        p.box((x, fy, 0), (x + 0.08, fy + 0.06, dtop + 0.08), {"+y": "frame", "+x": "frame", "-x": "frame"})
    p.box((dx0 - 0.08, fy, dtop), (dx1 + 0.08, fy + 0.06, dtop + 0.08), {"+y": "frame", "-z": "frame"})
    # window sill and display platform behind the glass
    p.box((wx0, fy, 0), (wx1, fy + 0.5, 0.3), {"-y": "wood", "+y": "wood", "+x": "wood", "-x": "wood", "+z": "wood"})
    # runner from the door to the counter
    z = FLOOR_Z + 0.015
    # in 1 m pieces (one long quad wobbles under the vertex snap), one rug tile stretched over them
    ra, rb, n = Y0 + 0.1, 3.35, 8
    for j in range(n):
        ya, yb = ra + (rb - ra) * j / n, ra + (rb - ra) * (j + 1) / n
        p.quad(Vector((-0.6, ya, z)), Vector((0.6, ya, z)), Vector((0.6, yb, z)), Vector((-0.6, yb, z)), "rug",
               sub=(0, j / n, 1, (j + 1) / n))


def build_tops(p):
    """Walnut backboard with a chrome bar and five face-out hooks + hangers."""
    y0, y1 = HOOK_YS[0] - 0.45, HOOK_YS[-1] + 0.45
    p.box((X0, y0, 1.1), (X0 + 0.03, y1, 2.55), {"+x": "wood", "-y": "wood", "+y": "wood", "+z": "wood"})
    p.box((X0 + 0.03, y0, HOOK_Z + 0.12), (X0 + 0.06, y1, HOOK_Z + 0.15),
          {"+x": "chrome", "+z": "chrome", "-z": "chrome"})
    for hy in HOOK_YS:
        # hook arm out from the bar, then the hanger: hook, wooden bar across the shoulders
        p.box((X0 + 0.06, hy - 0.01, HOOK_Z + 0.12), (HOOK_X, hy + 0.01, HOOK_Z + 0.14),
              {s: "chrome" for s in ("-y", "+y", "+z", "-z", "+x")})
        p.box((HOOK_X - 0.01, hy - 0.01, HOOK_Z + 0.02), (HOOK_X + 0.01, hy + 0.01, HOOK_Z + 0.14),
              {s: "chrome" for s in SIDES4})
        p.box((HOOK_X - 0.012, hy - 0.2, HOOK_Z - 0.005), (HOOK_X + 0.012, hy + 0.2, HOOK_Z + 0.02),
              {s: "wood" for s in ("-y", "+y", "+x", "-x", "+z")})


def _hanger(p, hx, hy, along_x):
    """Hook down from an arm end, wooden bar across the shoulders."""
    p.box((hx - 0.01, hy - 0.01, HOOK_Z + 0.02), (hx + 0.01, hy + 0.01, HOOK_Z + 0.14),
          {s: "chrome" for s in SIDES4})
    if along_x:
        p.box((hx - 0.2, hy - 0.012, HOOK_Z - 0.005), (hx + 0.2, hy + 0.012, HOOK_Z + 0.02),
              {s: "wood" for s in ("-y", "+y", "+x", "-x", "+z")})
    else:
        p.box((hx - 0.012, hy - 0.2, HOOK_Z - 0.005), (hx + 0.012, hy + 0.2, HOOK_Z + 0.02),
              {s: "wood" for s in ("-y", "+y", "+x", "-x", "+z")})


def build_gondola(p):
    """Freestanding chrome double rail: a bar on two uprights with feet, and
    face-out arms on both sides."""
    x = GONDOLA_X
    y0, y1 = GONDOLA_YS[-1] - 0.35, GONDOLA_YS[0] + 0.35
    bz = HOOK_Z + 0.12
    p.box((x - 0.015, y0, bz), (x + 0.015, y1, bz + 0.03), {s: "chrome" for s in ("-y", "+y", "+x", "-x", "+z", "-z")})
    for y in (y0, y1 - 0.03):
        p.box((x - 0.015, y, 0.03), (x + 0.015, y + 0.03, bz + 0.03), {s: "chrome" for s in SIDES4})
        p.box((x - 0.35, y - 0.02, 0.0), (x + 0.35, y + 0.05, 0.03), {s: "chrome" for s in ("-y", "+y", "+x", "-x", "+z")})
    for hy in GONDOLA_YS:
        for e in (1, -1):
            hx = x + e * GONDOLA_ARM
            p.box((min(x, hx), hy - 0.01, HOOK_Z + 0.12), (max(x, hx), hy + 0.01, HOOK_Z + 0.14),
                  {s: "chrome" for s in ("-y", "+y", "+z", "-z", "+x", "-x")})
            _hanger(p, hx, hy, False)


def build_rail2(p):
    """The second chrome double rail: the bar runs along x, face-out arms
    toward the door (-y) and toward the pants table (+y)."""
    y = RAIL2_Y
    x0, x1 = RAIL2_XS[0] - 0.35, RAIL2_XS[-1] + 0.35
    bz = HOOK_Z + 0.12
    p.box((x0, y - 0.015, bz), (x1, y + 0.015, bz + 0.03), {s: "chrome" for s in ("-y", "+y", "+x", "-x", "+z", "-z")})
    for x in (x0, x1 - 0.03):
        p.box((x, y - 0.015, 0.03), (x + 0.03, y + 0.015, bz + 0.03), {s: "chrome" for s in SIDES4})
        p.box((x - 0.02, y - 0.35, 0.0), (x + 0.05, y + 0.35, 0.03), {s: "chrome" for s in ("-y", "+y", "+x", "-x", "+z")})
    for i, hx in enumerate(RAIL2_XS):
        for e in ((-1, 1) if i < 4 else (-1,)):
            hy = y + e * GONDOLA_ARM
            p.box((hx - 0.01, min(y, hy), HOOK_Z + 0.12), (hx + 0.01, max(y, hy), HOOK_Z + 0.14),
                  {s: "chrome" for s in ("-y", "+y", "+z", "-z", "+x", "-x")})
            _hanger(p, hx, hy, True)


def build_back_rail(p):
    """Walnut backboard on the back wall with a chrome bar and arms toward
    the room: suits and dress shirts."""
    x0, x1 = BACK_XS[0] - 0.45, BACK_XS[-1] + 0.33
    p.box((x0, Y1 - 0.03, 1.1), (x1, Y1, 2.55), {"-y": "wood", "-x": "wood", "+x": "wood", "+z": "wood"})
    p.box((x0, Y1 - 0.06, HOOK_Z + 0.12), (x1, Y1 - 0.03, HOOK_Z + 0.15),
          {"-y": "chrome", "+z": "chrome", "-z": "chrome"})
    hy = Y1 - BACK_ARM
    for hx in BACK_XS:
        p.box((hx - 0.01, hy, HOOK_Z + 0.12), (hx + 0.01, Y1 - 0.06, HOOK_Z + 0.14),
              {s: "chrome" for s in ("-x", "+x", "+z", "-z", "-y")})
        _hanger(p, hx, hy, True)


def build_hat_stands(p):
    """Chrome stems with black head forms on the counter top (0.95)."""
    for hx in HAT_XS[:3] + HAT_XS[4:]:
        p.loft([ring((hx, HAT_Y, 0.95), 0.05, 0.05, 8), ring((hx, HAT_Y, 0.965), 0.05, 0.05, 8)], "wood", cap_top="wood")
        p.box((hx - 0.008, HAT_Y - 0.008, 0.965), (hx + 0.008, HAT_Y + 0.008, 1.13), {s: "chrome" for s in SIDES4})
        z = HAT_FORM_Z
        p.loft([ring((hx, HAT_Y, z - 0.08), 0.02, 0.02, 8), ring((hx, HAT_Y, z - 0.05), 0.066, 0.080, 8),
                ring((hx, HAT_Y, z), 0.080, 0.098, 8), ring((hx, HAT_Y, z + 0.05), 0.075, 0.092, 8),
                ring((hx, HAT_Y, z + 0.09), 0.048, 0.058, 8), ring((hx, HAT_Y, z + 0.105), 0.015, 0.018, 8)],
               "plinth", cap_top="plinth", cap_bottom="plinth")
    # the bucket hat sits on a low round box at the end
    hx = HAT_XS[3]
    p.loft([ring((hx, HAT_Y, 0.95), 0.11, 0.11, 8), ring((hx, HAT_Y, 1.13), 0.10, 0.10, 8)], "wood", cap_top="wood")
    z = HAT_FORM_Z
    p.loft([ring((hx, HAT_Y, 1.13), 0.07, 0.085, 8), ring((hx, HAT_Y, z + 0.05), 0.075, 0.092, 8),
            ring((hx, HAT_Y, z + 0.09), 0.048, 0.058, 8), ring((hx, HAT_Y, z + 0.105), 0.015, 0.018, 8)],
           "plinth", cap_top="plinth")


def build_table(p):
    x0, y0, x1, y1, top = TABLE
    p.box((x0, y0, top - 0.06), (x1, y1, top), {s: "wood" for s in ("-y", "+y", "+x", "-x", "+z", "-z")})
    for lx in (x0 + 0.06, x1 - 0.12):
        for ly in (y0 + 0.06, y1 - 0.12):
            p.box((lx, ly, 0), (lx + 0.06, ly + 0.06, top - 0.06), {s: "wood" for s in SIDES4})
    p.box((x0 + 0.1, y0 + 0.1, 0.18), (x1 - 0.1, y1 - 0.1, 0.22), {s: "wood" for s in ("-y", "+y", "+x", "-x", "+z")})
    # a few shoe boxes on the lower shelf
    for i in range(4):
        bx = x0 + 0.2 + i * 0.44
        p.box((bx, y0 + 0.25, 0.22), (bx + 0.34, y1 - 0.25, 0.34), {s: "shoebox" for s in ("-y", "+y", "+x", "-x", "+z")})


def build_shoe_shelf(p):
    x0, y0, x1, y1 = SHELF
    top = SHELF_ZS[-1] + 0.35
    for y in (y0, y1 - 0.04):                                   # side panels
        p.box((x0, y, 0), (x1, y + 0.04, top), {"-y": "wood", "+y": "wood", "-x": "wood", "+z": "wood"})
    p.box((x1 - 0.02, y0, 0), (x1, y1, top), {"-x": "wood"})    # back panel
    for z in SHELF_ZS:
        p.box((x0, y0 + 0.04, z - 0.03), (x1 - 0.02, y1 - 0.04, z), {"-x": "wood", "+z": "wood", "-z": "wood"})
    # shoe boxes on the lower shelves (pairs on display at 1.0 and 1.45)
    for z in (SHELF_ZS[0], SHELF_ZS[1]):
        for k in range(4):
            by = y0 + 0.1 + k * 0.46
            p.box((x0 + 0.04, by, z), (x1 - 0.06, by + 0.36, z + 0.13 + 0.12 * (k % 2 if z < 1 else 0)),
                  {s: "shoebox" for s in ("-x", "-y", "+y", "+z")})
    # fitting stool in front
    p.loft([ring((3.65, -1.5, 0.0), 0.24, 0.24, 8), ring((3.65, -1.5, 0.42), 0.24, 0.24, 8)],
           "pouf", cap_top="pouf")


def build_counter(p):
    cy = Y1 - 0.85                                   # middle of the counter
    p.box((-1.4, cy - 0.3, 0), (1.4, cy + 0.3, 0.95),
          {"-y": "counter", "+z": "counter_top", "+x": "wood", "-x": "wood"})
    p.box((0.45, cy - 0.2, 0.95), (1.0, cy + 0.2, 1.2), {"-y": "register", "+z": "wood", "+x": "wood", "-x": "wood"})
    p.box((0.5, cy - 0.15, 1.2), (0.95, cy + 0.15, 1.34), {"-y": "register", "+z": "wood", "+x": "wood", "-x": "wood"})
    # stock shelves on the back wall behind the counter
    p.quad(Vector((-1.6, Y1 - 0.02, 1.15)), Vector((1.6, Y1 - 0.02, 1.15)),
           Vector((1.6, Y1 - 0.02, 2.75)), Vector((-1.6, Y1 - 0.02, 2.75)), "stock")
    for z in (1.12, 1.66, 2.2, 2.74):
        p.box((-1.6, Y1 - 0.32, z), (1.6, Y1 - 0.02, z + 0.04), {"-y": "wood", "+z": "wood", "-z": "wood"})
    for x in (-1.64, 1.6):
        p.box((x, Y1 - 0.32, 1.1), (x + 0.04, Y1 - 0.02, 2.8), {"-y": "wood", "+x": "wood", "-x": "wood"})


def build_mirror_and_fitting(p):
    # tall mirror on the back wall, walnut frame painted in the tile
    p.quad(Vector((2.2, Y1 - 0.03, 0.15)), Vector((3.3, Y1 - 0.03, 0.15)),
           Vector((3.3, Y1 - 0.03, 2.35)), Vector((2.2, Y1 - 0.03, 2.35)), "mirror")
    # a pouf in front of the mirror
    p.loft([ring((2.75, 2.9, 0.0), 0.24, 0.24, 8), ring((2.75, 2.9, 0.42), 0.24, 0.24, 8)],
           "pouf", cap_top="pouf")
    fx, fy = FITTING
    # partition wall on its left, curtain across the front on a brass rail
    p.box((fx - 0.08, fy, 0), (fx, Y1, 2.4), {"-x": "wall", "+x": "wall", "-y": "wood", "+z": "wood"})
    p.box((fx - 0.08, fy, 0), (fx, Y1, 1.0), {"-x": "wainscot"})
    p.box((fx, fy - 0.03, 2.3), (X1, fy, 2.33), {"-y": "chrome", "-z": "chrome", "+z": "chrome"})
    # curtain: a few folds, hanging to just above the floor, a gap at the right
    n = 6
    xs = [fx + (X1 - 0.25 - fx) * i / n for i in range(n + 1)]
    for i in range(n):
        ya = fy - (0.04 if i % 2 else 0.0)
        yb = fy - (0.0 if i % 2 else 0.04)
        a, b = Vector((xs[i], ya, 0.06)), Vector((xs[i + 1], yb, 0.06))
        p.quad(a, b, b + UP * 2.24, a + UP * 2.24, "curtain", sub=(i / n, 0, (i + 1) / n, 1))
        p.quad(b, a, a + UP * 2.24, b + UP * 2.24, "curtain", sub=(i / n, 0, (i + 1) / n, 1))


def build_plinths(p):
    for px, py in PLINTHS:
        p.loft([ring((px, py, 0.0), 0.34, 0.34, 8), ring((px, py, 0.1), 0.34, 0.34, 8)],
               "plinth", cap_top="plinth")


def build_lamps(p):
    for lx, ly in ((-2.9, -2.4), (0.0, -2.9), (2.3, -2.4), (-2.6, 1.2), (0.0, 0.6), (2.0, 0.8), (0.0, 3.0), (-2.9, 3.4)):
        p.box((lx - 0.01, ly - 0.01, CEIL - 0.7), (lx + 0.01, ly + 0.01, CEIL), {s: "chrome" for s in SIDES4})
        p.loft([ring((lx, ly, CEIL - 0.95), 0.26, 0.26, 8), ring((lx, ly, CEIL - 0.7), 0.1, 0.1, 8)],
               "lamp", cap_bottom="lamp")


def build_sign(p):
    """Board in front of the shell's own sign (that one says DELI): the
    building's board spans x -4.5..1.17, z 3.35..3.95 at y -5.12."""
    x0, x1, z0, z1, y = -4.56, 1.23, 3.31, 3.99, -5.2
    yb = -5.0
    mid = (x0 + x1) / 2
    tw = (z1 - z0) * 4.0                         # the lettering tile is 4:1
    a, b = mid - tw / 2, mid + tw / 2
    for xa, xb, sub in ((x0, a, (0.001, 0.3, 0.005, 0.7)), (a, b, None), (b, x1, (0.001, 0.3, 0.005, 0.7))):
        p.quad(Vector((xa, y, z0)), Vector((xb, y, z0)), Vector((xb, y, z1)), Vector((xa, y, z1)), "sign", sub=sub)
    p.box((x0, y, z1), (x1, yb, z1 + 0.02), {"+z": "frame", "-y": "frame"})
    p.box((x0, y, z0 - 0.02), (x1, yb, z0), {"-z": "frame", "-y": "frame"})
    p.box((x0 - 0.02, y, z0 - 0.02), (x0, yb, z1 + 0.02), {"-x": "frame", "-y": "frame"})
    p.box((x1, y, z0 - 0.02), (x1 + 0.02, yb, z1 + 0.02), {"+x": "frame", "-y": "frame"})


def build_interior():
    p = Part("clothes_interior", CLOTHES, CLOTHES_SIZE)
    build_room(p)
    build_tops(p)
    build_table(p)
    build_shoe_shelf(p)
    build_counter(p)
    build_gondola(p)
    build_rail2(p)
    build_back_rail(p)
    build_hat_stands(p)
    build_mirror_and_fitting(p)
    build_plinths(p)
    build_lamps(p)
    build_sign(p)
    return p


# ---------------------------------------------------------------- garments
# hero atlas: every material is a painted 16x32 tile (palette.tile_px)
HERO_TILES = {name: (*palette.tile_px(name), 16, 32) for name, _ in palette.SWATCHES}


def build_jacket():
    """A top on its hanger: flattened body, shoulder yoke, piping and cuffs the
    way the hero's jacket has them, sleeves hanging at the sides."""
    p = Part("display_jacket", HERO_TILES, palette.ATLAS)
    hw, hd = 0.215, 0.055

    def body_ring(z, w, d, dy=0.0):
        return ring((0, dy, z), w, d, 10)
    # yoke, chest, body; the hem band turned in at the bottom
    p.loft([body_ring(-0.02, 0.16, 0.045), body_ring(-0.06, hw, hd), body_ring(-0.16, hw, hd)],
           "jacket_panel", cap_top="jacket_panel")
    p.loft([body_ring(-0.16, hw, hd), body_ring(-0.38, hw - 0.005, hd)], "jacket_panel")
    p.loft([body_ring(-0.38, hw - 0.005, hd), body_ring(-0.62, hw - 0.01, hd - 0.004)], "jacket")
    p.loft([body_ring(-0.62, hw - 0.01, hd - 0.004), body_ring(-0.66, hw - 0.008, hd - 0.002)], "jacket_dark")
    p.loft([body_ring(-0.66, hw - 0.008, hd - 0.002), body_ring(-0.62, hw - 0.02, hd - 0.014)], "jacket_dark")
    # funnel collar
    p.loft([ring((0, 0.0, -0.03), 0.075, 0.05, 8), ring((0, 0.0, 0.04), 0.07, 0.048, 8)], "jacket_dark",
           cap_top=None)
    p.loft([ring((0, 0.0, 0.04), 0.07, 0.048, 8), ring((0, 0.0, 0.035), 0.06, 0.04, 8)], "jacket_dark")
    # zip down the front, pull at the top, chest pocket
    p.box((-0.006, -hd - 0.004, -0.64), (0.006, -hd + 0.002, 0.03), {"-y": "zipper", "+x": "zipper", "-x": "zipper"})
    p.box((-0.008, -hd - 0.012, -0.08), (0.008, -hd - 0.004, -0.04), {"-y": "accent", "+x": "accent", "-x": "accent"})
    p.box((0.06, -hd - 0.006, -0.25), (0.13, -hd + 0.002, -0.17), {"-y": "jacket_panel", "+z": "accent"})
    # sleeves: shoulder panel, orange piping, then the plain sleeve and a dark cuff
    for s in (1, -1):
        top = Vector((s * 0.215, 0.0, -0.05))
        bot = Vector((s * 0.262, -0.01, -0.64))

        def at(t, r):
            c = top + (bot - top) * t
            return ring(c, r * 0.92, r, 8)
        p.loft([at(0.0, 0.066), at(0.14, 0.066)], "jacket_panel", cap_top="jacket_panel")
        p.loft([at(0.14, 0.066), at(0.18, 0.065)], "accent")
        p.loft([at(0.18, 0.065), at(0.86, 0.056)], "jacket")
        p.loft([at(0.86, 0.056), at(1.0, 0.054)], "jacket_dark")
        p.loft([at(1.0, 0.054), at(0.93, 0.044)], "jacket_dark")
    return p


def build_pants():
    """Three folded trousers in a stack, the fold toward the customer (-Y), the
    waistband and hems at the back."""
    p = Part("display_pants", HERO_TILES, palette.ATLAS)
    w, d, t = 0.15, 0.17, 0.048
    for k in range(3):
        z0 = k * (t + 0.002)
        dx = (-0.006, 0.008, -0.002)[k]
        dy = (0.004, -0.006, 0.0)[k]
        lo, hi = (-w + dx, -d + dy, z0), (w + dx, d + dy, z0 + t)
        p.box(lo, hi, {"+z": "denim", "-y": "denim_dark", "+x": "denim", "-x": "denim", "+y": "denim_dark"})
        # waistband along the back edge, and the outseam line across the top
        p.box((-w + dx + 0.01, d + dy - 0.035, z0 + t), (w + dx - 0.01, d + dy - 0.005, z0 + t + 0.004),
              {"+z": "denim_dark", "-y": "denim_dark"})
    return p


def build_shoes():
    """A pair: dark sole, rounded toe box stepping up to a padded collar."""
    p = Part("display_shoes", HERO_TILES, palette.ATLAS)
    for s in (1, -1):
        x = s * 0.07
        sp = s * 0.06                     # toes splay out a little

        def r(z, dy, rx, ry):
            pts = ring((0, dy, z), rx, ry, 8)
            out = []
            for v in pts:
                xx = v.x * math.cos(sp) - v.y * math.sin(sp)
                yy = v.x * math.sin(sp) + v.y * math.cos(sp)
                out.append(Vector((x + xx, yy, v.z)))
            return out
        p.loft([r(0.0, 0.0, 0.05, 0.142), r(0.03, 0.0, 0.052, 0.145)], "sole", cap_bottom="sole")
        p.loft([r(0.03, 0.0, 0.048, 0.138), r(0.07, 0.02, 0.046, 0.115), r(0.105, 0.06, 0.042, 0.07)],
               "shoe", cap_top="shoe")
        p.loft([r(0.105, 0.06, 0.042, 0.07), r(0.115, 0.07, 0.044, 0.06)], "shoe")
    return p


def main():
    reset_scene()
    mat = atlas_material("clothes", os.path.join(ROOT, "models", "env", "clothes_atlas.png"))
    export([build_interior(), build_jacket(), build_pants(), build_shoes()], mat,
           os.path.join(ROOT, "models", "env", "clothes.glb"))


main()
