"""Builds the residential apartment block and exports models/env/residential.glb.

    python3 tools/env/build_residential.py <repo_root>

A six-storey stucco apartment building (ground-floor lobby + five floors of
flats) on the same 10 x 10 m lot as the tenement, about 19.5 m tall. Balconies
with steel railings run up the middle of the front, air conditioners hang off
some windows. Front faces -Y in Blender (+Z in Godot). Stucco uses the atlas
paint mask, so each copy can be painted a different colour. Objects:
  residential        walls, lobby, balconies, bands, roof, stair hut, AC units
  residential_rails  balcony railings (cut-out, alpha-tested)
"""
import os
import random
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

import bpy  # noqa: E402,F401  (registers mathutils)
from mathutils import Vector  # noqa: E402

from layout import RESIDENTIAL, RESIDENTIAL_SIZE  # noqa: E402
from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402

H = 5.0
GROUND = 3.6
FLOOR = 2.9
UPPER = 5
EAVE = GROUND + UPPER * FLOOR        # 18.1
PARAPET = 0.9
BAYS = 3
UP = Vector((0, 0, 1))
FACES = {
    "front": (Vector((-H, -H, 0)), Vector((1, 0, 0))),
    "right": (Vector((H, -H, 0)), Vector((0, 1, 0))),
    "back":  (Vector((H, H, 0)), Vector((-1, 0, 0))),
    "left":  (Vector((-H, H, 0)), Vector((0, -1, 0))),
}
ALL = ("-y", "+y", "+x", "-x", "+z", "-z")


def part(name):
    return Part(name, RESIDENTIAL, RESIDENTIAL_SIZE)


def wall(p, face, z0, z1, tiles, out=0.0):
    o, r = FACES[face]
    n = r.cross(UP)
    bw = 2 * H / len(tiles)
    for i, t in enumerate(tiles):
        a = o + r * (i * bw) + n * out
        b = a + r * bw
        p.quad(a + UP * z0, b + UP * z0, b + UP * z1, a + UP * z1, t)


def band(p, z0, z1, tile, out):
    for face, (o, r) in FACES.items():
        n = r.cross(UP)
        a = o + n * out - r * out
        b = a + r * (2 * (H + out))
        p.quad(a + UP * z0, b + UP * z0, b + UP * z1, a + UP * z1, tile)
        ia, ib = a - n * out + r * out, b - n * out - r * out
        p.quad(a + UP * z1, b + UP * z1, ib + UP * z1, ia + UP * z1, tile, sub=(0, 0.8, 1, 1))
        p.quad(ia + UP * z0, ib + UP * z0, b + UP * z0, a + UP * z0, tile, sub=(0, 0, 1, 0.2))


def build():
    p = part("residential")
    rails = part("residential_rails")
    rnd = random.Random(5)
    # ground floor: granite-clad lobby front, clad sides
    wall(p, "front", 0, GROUND, ["ground_win", "lobby", "ground_win"])
    for face in ("right", "back", "left"):
        wall(p, face, 0, GROUND, ["ground_win", "cladding", "ground_win"])
    band(p, GROUND - 0.15, GROUND + 0.1, "band", 0.06)
    # lobby canopy over the door
    bw = 2 * H / 3
    p.box((-bw / 2 - 0.3, -H - 1.2, 2.75), (bw / 2 + 0.3, -H, 2.9),
          {"-y": "steel", "+z": "steel", "-z": "steel", "+x": "steel", "-x": "steel"})

    for f in range(UPPER):
        z0 = GROUND + f * FLOOR
        z1 = z0 + FLOOR

        def pick(face, b):
            h = (f * 7 + b * 5 + len(face) * 3) % 9
            return "win_lit" if h in (1, 6) else ("win_shutter" if h == 3 else "win")
        front = [pick("front", 0), "balc_door_lit" if f % 3 == 1 else "balc_door", pick("front", 2)]
        wall(p, "front", z0, z1, front)
        wall(p, "right", z0, z1, [pick("right", 0), "plain", pick("right", 2)])
        wall(p, "back", z0, z1, [pick("back", b) for b in range(3)])
        wall(p, "left", z0, z1, [pick("left", 0), "plain", pick("left", 2)])
        if f < UPPER - 1:
            band(p, z1 - 0.08, z1 + 0.08, "band", 0.05)
        # balcony on the middle bay: slab + railing on three sides
        bx0, bx1, depth = -bw / 2, bw / 2, 1.2
        p.box((bx0, -H - depth, z0 - 0.02), (bx1, -H, z0 + 0.14),
              {"-y": "slab", "+x": "slab", "-x": "slab", "+z": "slab_under", "-z": "slab_under"})
        rh = Vector((0, 0, 1.05))
        for pa, pb in ((Vector((bx0, -H - depth, z0 + 0.14)), Vector((bx1, -H - depth, z0 + 0.14))),
                       (Vector((bx0, -H, z0 + 0.14)), Vector((bx0, -H - depth, z0 + 0.14))),
                       (Vector((bx1, -H - depth, z0 + 0.14)), Vector((bx1, -H, z0 + 0.14)))):
            rails.quad(pa, pb, pb + rh, pa + rh, "rail")
            rails.quad(pb, pa, pa + rh, pb + rh, "rail", flip_u=True)
        # an air conditioner under some side windows
        if rnd.random() < 0.6:
            side = rnd.choice((-1, 1))
            cx = side * (H - bw / 2)
            p.box((cx - 0.4, -H - 0.45, z0 + 0.35), (cx + 0.4, -H, z0 + 0.85),
                  {"-y": "ac", "+x": "ac_side", "-x": "ac_side", "+z": "steel", "-z": "steel"})

    # parapet, coping, roof
    for face in FACES:
        wall(p, face, EAVE, EAVE + PARAPET, ["plain"] * BAYS)
        o, r = FACES[face]
        n = r.cross(UP)
        a = o - n * 0.2 + r * 0.2
        b = a + r * (2 * H - 0.4)
        p.quad(b + UP * (EAVE - 0.05), a + UP * (EAVE - 0.05), a + UP * (EAVE + PARAPET),
               b + UP * (EAVE + PARAPET), "plain", sub=(0, 0, 1, 0.3))
    band(p, EAVE + PARAPET, EAVE + PARAPET + 0.12, "cap", 0.04)
    zr = EAVE - 0.05
    step = (2 * H - 0.4) / 3
    for i in range(3):
        for j in range(3):
            x0, y0 = -H + 0.2 + i * step, -H + 0.2 + j * step
            p.quad(Vector((x0, y0, zr)), Vector((x0 + step, y0, zr)),
                   Vector((x0 + step, y0 + step, zr)), Vector((x0, y0 + step, zr)), "roof")
    # stair hut, rooftop AC units and an antenna mast
    p.box((-H + 1.0, H - 3.4, zr), (-H + 3.6, H - 0.8, zr + 2.6),
          {"-y": "hut", "+x": "plain", "-x": "plain", "+y": "plain", "+z": "roof"})
    for ax, ay in ((1.5, 1.5), (2.8, 1.5), (1.5, -1.0)):
        p.box((ax - 0.45, ay - 0.35, zr), (ax + 0.45, ay + 0.35, zr + 0.7),
              {"-y": "ac", "+y": "ac_side", "+x": "ac_side", "-x": "ac_side", "+z": "steel"})
    p.box((-H + 2.2, H - 2.2, zr + 2.6), (-H + 2.3, H - 2.1, zr + 6.0), {s: "steel" for s in ALL[:4]})
    # TV aerial: short elements at two heights, set off to one side of the mast
    p.box((-H + 2.25, H - 2.9, zr + 5.4), (-H + 2.29, H - 1.6, zr + 5.44), {s: "steel" for s in ALL})
    p.box((-H + 2.25, H - 2.6, zr + 4.6), (-H + 2.29, H - 1.9, zr + 4.64), {s: "steel" for s in ALL})
    return p, rails


def main():
    reset_scene()
    mat = atlas_material("residential", os.path.join(ROOT, "models", "env", "residential_atlas.png"))
    export(list(build()), mat, os.path.join(ROOT, "models", "env", "residential.glb"))


main()
