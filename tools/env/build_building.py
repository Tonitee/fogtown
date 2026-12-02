"""Builds the first building design, a four-storey brick corner tenement with
a deli on the ground floor, and exports models/env/building.glb.

    python3 tools/env/build_building.py <repo_root>

10 x 10 m footprint, 13.8 m to the parapet. Shop front faces -Y in Blender
(+Z in Godot). Brick uses the atlas paint mask, so each copy in the city can
have its own brick colour. Objects:
  tenement         walls, shop front, awning, sign, cornice, roof, water tower
  tenement_escape  fire escape (cut-out railings), drawn with alpha testing
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

import bpy  # noqa: E402,F401  (registers mathutils)
from mathutils import Vector  # noqa: E402

from layout import BUILDING, BUILDING_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402

H = 5.0                      # half footprint
GROUND = 4.0                 # shop floor height
BELT = 0.3
FLOOR = 3.0
UPPER = 3
EAVE = GROUND + BELT + UPPER * FLOOR      # 13.3
CORNICE = 0.5
PARAPET = 0.6
CAP = 0.15
BAYS = 3

UP = Vector((0, 0, 1))
# outside faces: (origin at viewer's bottom-left corner, viewer's right vector)
FACES = {
    "front": (Vector((-H, -H, 0)), Vector((1, 0, 0))),
    "right": (Vector((H, -H, 0)), Vector((0, 1, 0))),
    "back":  (Vector((H, H, 0)), Vector((-1, 0, 0))),
    "left":  (Vector((-H, H, 0)), Vector((0, -1, 0))),
}


def wall(p, face, z0, z1, tiles, x_from=0.0, x_to=2 * H, out=0.0):
    """One row of bays across a face: tiles = list, one per bay."""
    o, r = FACES[face]
    n = r.cross(UP)               # outward normal
    bw = (x_to - x_from) / len(tiles)
    for i, t in enumerate(tiles):
        if t is None:
            continue      # left open for something custom (e.g. the deli doorway)
        a = o + r * (x_from + i * bw) + n * out
        b = a + r * bw
        p.quad(a + UP * z0, b + UP * z0, b + UP * z1, a + UP * z1, t)


def band(p, z0, z1, tile, out):
    """A horizontal band (belt course, cornice, coping) wrapping the building
    and sticking out by `out`, with a top and bottom face."""
    e = H + out
    for face, (o, r) in FACES.items():
        n = r.cross(UP)
        a = o + n * out - r * out
        b = a + r * (2 * e)
        p.quad(a + UP * z0, b + UP * z0, b + UP * z1, a + UP * z1, tile)
        for z, flip in ((z1, False), (z0, True)):
            ia, ib = a - n * out + r * out, b - n * out - r * out   # back on the wall
            quad = [a + UP * z, b + UP * z, ib + UP * z, ia + UP * z]
            if flip:
                quad.reverse()
            p.quad(*quad, tile, sub=(0, 0.8, 1, 1))


def window_tile(face, floor, bay):
    """Deterministic mix of dark, lit and blind windows."""
    h = (floor * 7 + bay * 13 + len(face) * 5) % 11
    return "win_lit" if h in (2, 7) else ("win_shade" if h in (4, 9) else "win")


DOOR_HALF = 0.75     # walk-in deli doorway: 1.5 m wide ...
DOOR_TOP = 2.3       # ... and 2.3 m tall, centred on the middle bay
WALL_T = 0.2         # wall thickness shown in the doorway reveal


def open_door_bay(p):
    """Middle front bay of the walk-in deli: the shop-door tile with a real
    opening cut where the painted door is, plus the reveal (jambs, head)."""
    bw = 2 * H / 3
    bx0 = -bw / 2
    y = -H

    def piece(x0, x1, z0, z1):
        a0, a1 = (x0 - bx0) / bw, (x1 - bx0) / bw
        p.quad(Vector((x0, y, z0)), Vector((x1, y, z0)), Vector((x1, y, z1)), Vector((x0, y, z1)),
               "shop_door", sub=(a0, z0 / GROUND, a1, z1 / GROUND))
    piece(bx0, -DOOR_HALF, 0, GROUND)
    piece(DOOR_HALF, -bx0, 0, GROUND)
    piece(-DOOR_HALF, DOOR_HALF, DOOR_TOP, GROUND)
    yi = y + WALL_T
    for x, n in ((-DOOR_HALF, 1), (DOOR_HALF, -1)):      # jambs face into the opening
        a, b = Vector((x, y, 0)), Vector((x, yi, 0))
        quad = [a, b, b + UP * DOOR_TOP, a + UP * DOOR_TOP]
        if n < 0:
            quad = [b, a, a + UP * DOOR_TOP, b + UP * DOOR_TOP]
        p.quad(*quad, "steel")
    p.quad(Vector((-DOOR_HALF, yi, DOOR_TOP)), Vector((DOOR_HALF, yi, DOOR_TOP)),
           Vector((DOOR_HALF, y, DOOR_TOP)), Vector((-DOOR_HALF, y, DOOR_TOP)), "steel")


def build_main(name="tenement", walk_in=False):
    p = Part(name, BUILDING, BUILDING_SIZE)
    # ground floor
    if walk_in:
        wall(p, "front", 0, GROUND, ["shop", None, "entry"])
        open_door_bay(p)
    else:
        wall(p, "front", 0, GROUND, ["shop", "shop_door", "entry"])
    wall(p, "right", 0, GROUND, ["side_low", "brick", "side_low"])
    wall(p, "back", 0, GROUND, ["side_low", "brick", "side_low"])
    wall(p, "left", 0, GROUND, ["brick", "side_low", "brick"])
    band(p, GROUND, GROUND + BELT, "belt", 0.08)
    # flats
    for f in range(UPPER):
        z0 = GROUND + BELT + f * FLOOR
        for face in FACES:
            tiles = [window_tile(face, f, b) for b in range(BAYS)]
            if face == "left" and f % 2 == 0:
                tiles[1] = "brick"     # a blind bay so the side isn't too regular
            wall(p, face, z0, z0 + FLOOR, tiles)
    band(p, EAVE, EAVE + CORNICE, "cornice", 0.3)
    # parapet (outer face only; the roof is never seen from inside)
    for face in FACES:
        wall(p, face, EAVE + CORNICE, EAVE + CORNICE + PARAPET, ["brick"] * BAYS, out=0.0)
        o, r = FACES[face]
        n = r.cross(UP)
        # inner face of the parapet, so the roof edge isn't see-through from above
        a = o - n * 0.2 + r * 0.2
        b = a + r * (2 * H - 0.4)
        zb, zt = EAVE + CORNICE - 0.1, EAVE + CORNICE + PARAPET
        p.quad(b + UP * zb, a + UP * zb, a + UP * zt, b + UP * zt, "brick", sub=(0, 0, 1, 0.3))
    band(p, EAVE + CORNICE + PARAPET, EAVE + CORNICE + PARAPET + CAP, "cap", 0.05)
    # roof, 3 x 3 tiles of tar and gravel
    zr = EAVE + CORNICE - 0.1
    step = (2 * H - 0.4) / 3
    for i in range(3):
        for j in range(3):
            x0, y0 = -H + 0.2 + i * step, -H + 0.2 + j * step
            p.quad(Vector((x0, y0, zr)), Vector((x0 + step, y0, zr)),
                   Vector((x0 + step, y0 + step, zr)), Vector((x0, y0 + step, zr)), "roof")

    # shop awning over the window and door, with a scalloped valance
    ax0, ax1 = -H + 0.2, -H + 2 * (2 * H / 3) - 0.2
    z_top, z_low, depth = 3.25, 2.55, 1.3
    a, b = Vector((ax0, -H, z_top)), Vector((ax1, -H, z_top))
    c, d = Vector((ax1, -H - depth, z_low)), Vector((ax0, -H - depth, z_low))
    p.quad(d, c, b, a, "awning", sub=(0, 0.2, 1, 1))        # top
    p.quad(a, b, c, d, "awning", sub=(0, 0.2, 1, 1))        # underside
    v = Vector((0, 0, -0.3))
    p.quad(d + v, c + v, c, d, "awning", sub=(0, 0, 1, 0.25))
    p.quad(c + v, d + v, d, c, "awning", sub=(0, 0, 1, 0.25))
    for x, side in ((ax0, -1), (ax1, 1)):   # side cheeks (triangles)
        pa, pb, pc = Vector((x, -H, z_top)), Vector((x, -H - depth, z_low)), Vector((x, -H, z_low))
        u0, v0, u1, v1 = p.rect("awning", sub=(0, 0.2, 0.3, 1))
        tri = [pa, pb, pc] if side > 0 else [pc, pb, pa]
        p.face(tri, [(u1, v1), (u0, v0), (u1, v0)] if side > 0 else [(u1, v0), (u0, v0), (u1, v1)])
        tri.reverse()
        p.face(tri, [(u1, v0), (u0, v0), (u1, v1)] if side > 0 else [(u1, v1), (u0, v0), (u1, v0)])
    # sign board above the awning
    sx0, sx1 = -H + 0.5, -H + 2 * (2 * H / 3) - 0.5
    p.box((sx0, -H - 0.12, 3.35), (sx1, -H, 3.95), {"-y": "sign", "+z": "steel", "-x": "steel", "+x": "steel"})

    # roof door hut, back-left corner
    hx0, hy0 = -H + 1.0, H - 3.2
    p.box((hx0, hy0, zr), (hx0 + 2.0, hy0 + 2.2, zr + 2.4),
          {"-y": "roof_door", "+x": "brick", "-x": "brick", "+y": "brick", "+z": "roof"})
    # water tower on steel legs, back-right
    tx, ty, leg = H - 2.4, H - 2.4, 1.8
    for dx in (-0.9, 0.9):
        for dy in (-0.9, 0.9):
            p.box((tx + dx - 0.08, ty + dy - 0.08, zr), (tx + dx + 0.08, ty + dy + 0.08, zr + leg),
                  {s: "steel" for s in ("-y", "+y", "+x", "-x")})
    p.box((tx - 1.1, ty - 1.1, zr + leg), (tx + 1.1, ty + 1.1, zr + leg + 0.12),
          {s: "steel" for s in ("-y", "+y", "+x", "-x", "+z", "-z")})
    zt = zr + leg + 0.12
    p.loft([ring((tx, ty, zt), 1.2, 1.2, 8), ring((tx, ty, zt + 2.3), 1.2, 1.2, 8)], "tank", u_repeat=2)
    p.loft([ring((tx, ty, zt + 2.3), 1.3, 1.3, 8), ring((tx, ty, zt + 3.2), 0.05, 0.05, 8)],
           "tank_roof", cap_bottom="tank_roof")
    # a couple of rooftop vents
    for vx, vy in ((1.0, -2.0), (-1.5, -1.0)):
        p.box((vx - 0.3, vy - 0.3, zr), (vx + 0.3, vy + 0.3, zr + 0.7),
              {s: "duct" for s in ("-y", "+y", "+x", "-x", "+z")})
    return p


def build_escape():
    """Fire escape on the right-hand (+X) side wall, over the middle and back bays."""
    p = Part("tenement_escape", BUILDING, BUILDING_SIZE)
    x_wall, x_out = H, H + 1.2
    y0, y1 = -H / 3 + 0.2, H - 0.4
    for f in range(UPPER):
        z = GROUND + BELT + f * FLOOR + 0.05
        # landing deck (both sides so it shows from below)
        a, b = Vector((x_wall, y0, z)), Vector((x_out, y0, z))
        c, d = Vector((x_out, y1, z)), Vector((x_wall, y1, z))
        p.quad(a, b, c, d, "steel")
        p.quad(d, c, b, a, "steel")
        # railings: long outer side + two ends, double-sided cut-out cards
        rh = Vector((0, 0, 1.0))
        for pa, pb in ((Vector((x_out, y0, z)), Vector((x_out, y1, z))),
                       (Vector((x_wall, y0, z)), Vector((x_out, y0, z))),
                       (Vector((x_out, y1, z)), Vector((x_wall, y1, z)))):
            p.quad(pa, pb, pb + rh, pa + rh, "escape")
            p.quad(pb, pa, pa + rh, pb + rh, "escape", flip_u=True)
        # stair down to the landing below (or a drop ladder at the bottom)
        zb = z - FLOOR if f > 0 else z - 1.2
        sa, sb = Vector((x_wall + 0.15, y0 + 0.4, zb)), Vector((x_out - 0.15, y0 + 0.4, zb))
        sc, sd = Vector((x_out - 0.15, y0 + 2.6, z)), Vector((x_wall + 0.15, y0 + 2.6, z))
        if f == 0:
            sc, sd = Vector((x_out - 0.15, y0 + 0.6, z)), Vector((x_wall + 0.15, y0 + 0.6, z))
        p.quad(sa, sb, sc, sd, "escape", sub=(0, 0, 1, 0.5))
        p.quad(sd, sc, sb, sa, "escape", sub=(0, 0, 1, 0.5))
    return p


def main():
    reset_scene()
    mat = atlas_material("building", os.path.join(ROOT, "models", "env", "building_atlas.png"))
    export([build_main(), build_main("tenement_deli", walk_in=True), build_escape()], mat, os.path.join(ROOT, "models", "env", "building.glb"))


main()
