"""Builds the walk-in deli interior and exports models/env/deli.glb.

    python3 tools/env/build_deli.py <repo_root>

Fits inside the ground floor of the "tenement_deli" building variant (same
origin, shop front facing -Y in Blender = +Z in Godot). The room spans
x -4.8..1.5, y -4.8..0.8 (Blender), 3.7 m high: checkered floor, green tiled
wainscot under cream plaster, pressed-tin ceiling, a marble-topped counter
with a pastry case, a back counter with an espresso machine, shelves of
groceries, a chalk menu board (toast and coffee), a drinks cooler, two small
tables with stools and two hanging lamps.

The clerk stands behind the counter at Blender (-2.9, 0.1), facing the door;
in Godot building space that's (-2.9, 0, -0.1) facing +Z (see env_props.gd).
Objects: deli_interior.
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

import bpy  # noqa: E402,F401  (registers mathutils)
from mathutils import Vector  # noqa: E402

from layout import DELI, DELI_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402

X0, X1 = -4.8, 1.5         # room extent (inner wall faces)
Y0, Y1 = -4.8, 0.8
CEIL = 3.7
FLOOR_Z = 0.02
DOOR = (-0.75, 0.75, 2.3)  # doorway in the front wall (x0, x1, top)
WINDOW = (-4.6, -1.8, 0.9, 3.0)   # inside of the shop window (x0, x1, z0, z1)
UP = Vector((0, 0, 1))
ALL = ("-y", "+y", "+x", "-x", "+z", "-z")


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


def inner_wall(p, a, b, z0, z1, tile, segs=1, skip=None):
    """Wall strip from a to b (seen from inside the room: a on the left)."""
    a, b = Vector(a), Vector(b)
    for k in range(segs):
        pa = a + (b - a) * (k / segs)
        pb = a + (b - a) * ((k + 1) / segs)
        if skip and skip(pa, pb, z0, z1):
            continue
        p.quad(pb + UP * z0, pa + UP * z0, pa + UP * z1, pb + UP * z1, tile)


def layered_wall(p, a, b, segs, skip=None):
    inner_wall(p, a, b, 0.0, 1.0, "wainscot", segs, skip)
    inner_wall(p, a, b, 1.0, 1.1, "trim", segs, skip)
    inner_wall(p, a, b, 1.1, CEIL, "wall", segs, skip)


def build():
    p = Part("deli_interior", DELI, DELI_SIZE)
    grid(p, X0, X1, Y0, Y1, FLOOR_Z, 5, 4, "floor")
    grid(p, X0, X1, Y0, Y1, CEIL, 5, 4, "ceiling", down=True)
    # walls, seen from inside: left (x=X0), back (y=Y1), right (x=X1)
    layered_wall(p, (X0, Y1, 0), (X0, Y0, 0), 4)
    layered_wall(p, (X1, Y1, 0), (X0, Y1, 0), 5)
    layered_wall(p, (X1, Y0, 0), (X1, Y1, 0), 4)
    # front wall with the doorway and the shop window
    dx0, dx1, dtop = DOOR
    wx0, wx1, wz0, wz1 = WINDOW
    fy = Y0
    for x0, x1 in ((X0, wx0), (wx1, dx0), (dx1, X1)):
        layered_wall(p, (x0, fy, 0), (x1, fy, 0), 1)
    inner_wall(p, (wx0, fy, 0), (wx1, fy, 0), 0.0, wz0, "wainscot", 2)
    inner_wall(p, (wx0, fy, 0), (wx1, fy, 0), wz1, CEIL, "wall", 2)
    inner_wall(p, (wx0, fy, 0), (wx1, fy, 0), wz0, wz1, "window_in", 1)
    inner_wall(p, (dx0, fy, 0), (dx1, fy, 0), dtop, CEIL, "wall", 1)
    # door frame on the inside
    for x in (dx0 - 0.08, dx1):
        p.box((x, fy, 0), (x + 0.08, fy + 0.06, dtop + 0.08), {"+y": "frame", "+x": "frame", "-x": "frame"})
    p.box((dx0 - 0.08, fy, dtop), (dx1 + 0.08, fy + 0.06, dtop + 0.08), {"+y": "frame", "-z": "frame"})

    # front counter with pastry case (customer side faces -Y, toward the door)
    p.box((-4.6, -0.9, 0), (-1.2, -0.3, 1.0),
          {"-y": "counter", "+z": "counter_top", "+x": "wood", "-x": "wood", "+y": "wood"})
    # back counter, espresso machine, shelves, menu board
    p.box((-4.6, 0.45, 0), (-1.2, Y1, 0.9), {"-y": "wood", "+z": "counter_top", "+x": "wood"})
    p.box((-2.3, 0.5, 0.9), (-1.5, 0.78, 1.55),
          {"-y": "coffee", "+z": "chrome", "+x": "chrome", "-x": "chrome"})
    p.quad(Vector((-4.6, Y1 - 0.02, 1.2)), Vector((-2.5, Y1 - 0.02, 1.2)),
           Vector((-2.5, Y1 - 0.02, 2.4)), Vector((-4.6, Y1 - 0.02, 2.4)), "shelf")
    p.box((-4.6, Y1 - 0.3, 1.18), (-2.5, Y1 - 0.02, 1.22), {"-y": "wood", "+z": "wood"})
    p.quad(Vector((-2.4, Y1 - 0.03, 1.8)), Vector((-0.4, Y1 - 0.03, 1.8)),
           Vector((-0.4, Y1 - 0.03, 2.8)), Vector((-2.4, Y1 - 0.03, 2.8)), "menu")
    # drinks cooler against the right wall, glass door facing into the room
    p.box((X1 - 0.75, -1.9, 0), (X1, -0.7, 2.0), {"-x": "cooler", "-y": "chrome", "+y": "chrome", "+z": "chrome"})
    # two bistro tables with stools by the window
    for tx, ty in ((-4.0, -3.8), (-4.0, -2.3)):
        top = ring((tx, ty, 0.74), 0.4, 0.4, 8)
        p.loft([top, ring((tx, ty, 0.78), 0.4, 0.4, 8)], "chrome", cap_top="table")
        p.box((tx - 0.04, ty - 0.04, 0), (tx + 0.04, ty + 0.04, 0.74), {s: "chrome" for s in ALL[:4]})
        p.box((tx - 0.25, ty - 0.25, 0), (tx + 0.25, ty + 0.25, 0.03), {s: "chrome" for s in ALL[:5]})
        for sx, sy in ((tx + 0.75, ty), (tx, ty + 0.65)):
            p.loft([ring((sx, sy, 0.42), 0.18, 0.18, 8), ring((sx, sy, 0.5), 0.18, 0.18, 8)],
                   "vinyl", cap_top="vinyl")
            p.box((sx - 0.03, sy - 0.03, 0), (sx + 0.03, sy + 0.03, 0.42), {s: "chrome" for s in ALL[:4]})
    # hanging lamps
    for lx, ly in ((-2.9, -0.6), (-2.9, -2.6), (-0.6, -2.6)):
        p.box((lx - 0.01, ly - 0.01, CEIL - 0.6), (lx + 0.01, ly + 0.01, CEIL), {s: "chrome" for s in ALL[:4]})
        p.loft([ring((lx, ly, CEIL - 0.85), 0.22, 0.22, 6), ring((lx, ly, CEIL - 0.6), 0.08, 0.08, 6)],
               "lamp", cap_bottom="lamp")
    return p


def main():
    reset_scene()
    mat = atlas_material("deli", os.path.join(ROOT, "models", "env", "deli_atlas.png"))
    export([build()], mat, os.path.join(ROOT, "models", "env", "deli.glb"))


main()
