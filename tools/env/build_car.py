"""Builds the parked car (a boxy late-70s four-door saloon, original design)
and exports models/env/car.glb.

    python3 tools/env/build_car.py <repo_root>

4.4 m long, 1.76 m wide, 1.36 m tall. Front of the car faces -Y in Blender
(+Z in Godot). Body panels use the atlas paint mask, so the game picks the
colour per car. Objects: car (body, glass, bumpers, mirrors, wheels).
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

import bpy  # noqa: E402,F401  (registers mathutils)
from mathutils import Vector  # noqa: E402

from layout import CAR, CAR_SIZE  # noqa: E402
from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402

L = 2.2          # half length
Z_BOT = 0.28     # sill height
Z_LINE = 0.62    # chrome line
AXLE_Y = 1.31
WHEEL_R = 0.32
WHEEL_Z = 0.32

# lower body stations: (y, half width, top z, bottom z)
STATIONS = [
    (-L, 0.82, 0.80, 0.32),
    (-L + 0.12, 0.87, 0.86, Z_BOT),
    (-0.75, 0.88, 0.94, Z_BOT),
    (1.25, 0.88, 0.95, Z_BOT),
    (L - 0.12, 0.87, 0.92, Z_BOT),
    (L, 0.82, 0.86, 0.33),
]
# cabin stations: (y, half width, z)
CABIN = [(-0.75, 0.82, 0.94), (-0.12, 0.70, 1.36), (0.80, 0.70, 1.36), (1.25, 0.82, 0.95)]

SIDE = ("side", (1, -L, L), (2, 0.2, 1.0))
BODY_MAP = {
    "+x": SIDE, "-x": SIDE,
    "+z": ("paint", (0, -0.9, 0.9), (1, -L, L)),
    "-z": ("under", (0, -0.9, 0.9), (1, -L, L)),
    "-y": ("front", (0, -0.9, 0.9), (2, 0.24, 0.86)),
    "+y": ("rear", (0, 0.9, -0.9), (2, 0.24, 0.96)),
}


def section(y, hw, zt, zb):
    """Cross-section ring (counter-clockwise seen from the front, -Y)."""
    return [Vector(p) for p in (
        (-hw * 0.96, y, zb), (hw * 0.96, y, zb), (hw, y, Z_LINE),
        (hw * 0.97, y, zt - 0.03), (hw * 0.9, y, zt), (-hw * 0.9, y, zt),
        (-hw * 0.97, y, zt - 0.03), (-hw, y, Z_LINE))]


def build():
    p = Part("car", CAR, CAR_SIZE)
    rings = [section(*s) for s in STATIONS]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            p.projected([a[j], a[i], b[i], b[j]], BODY_MAP)
    p.projected(rings[0], BODY_MAP)                    # nose
    p.projected(list(reversed(rings[-1])), BODY_MAP)   # tail

    # greenhouse: windscreen, roof, rear window, side glass
    c = [(Vector((-hw, y, z)), Vector((hw, y, z))) for y, hw, z in CABIN]
    p.quad(c[0][0], c[0][1], c[1][1], c[1][0], "glass_f")
    p.quad(c[1][0], c[1][1], c[2][1], c[2][0], "paint")
    p.quad(c[3][1], c[3][0], c[2][0], c[2][1], "glass_r")
    glass = ("glass_s", (1, CABIN[0][0], CABIN[3][0]), (2, 0.94, 1.36))
    p.projected([c[3][1], c[2][1], c[1][1], c[0][1]], {"+x": glass})
    p.projected([c[0][0], c[1][0], c[2][0], c[3][0]], {"-x": glass})

    # chrome bumpers that stick out a little past the body
    chrome = {s: "bumper" for s in ("-y", "+y", "+x", "-x", "+z")}
    p.box((-0.9, -L - 0.07, 0.30), (0.9, -L + 0.08, 0.44), chrome)
    p.box((-0.9, L - 0.08, 0.31), (0.9, L + 0.07, 0.45), chrome)
    # door mirrors
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.86, s * 1.0))
        p.box((x0, -0.62, 0.98), (x1, -0.54, 1.06), {k: "chrome" for k in ("-y", "+y", "+x", "-x", "+z")})

    # wheels: 8-sided, axis along X, tyre face + tread
    for wy in (-AXLE_Y, AXLE_Y):
        for s in (-1, 1):
            xo, xi = s * 0.92, s * 0.72
            k = 8
            pts = lambda x: [Vector((x, wy + math.cos(2 * math.pi * (i + 0.5) / k) * WHEEL_R,  # noqa: E731
                                     WHEEL_Z + math.sin(2 * math.pi * (i + 0.5) / k) * WHEEL_R)) for i in range(k)]
            outer, inner = pts(xo), pts(xi)
            u0, v0, u1, v1 = p.rect("tyre")
            cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
            face = outer if s > 0 else list(reversed(outer))
            p.face(face, [(cu + (q.y - wy) / WHEEL_R * (u1 - u0) / 2 * (1 if s > 0 else -1) * -1,
                           cv + (q.z - WHEEL_Z) / WHEEL_R * (v1 - v0) / 2) for q in face])
            for i in range(k):
                j = (i + 1) % k
                quad = [outer[i], outer[j], inner[j], inner[i]]
                if s > 0:
                    quad.reverse()
                p.quad(*quad, "tread")
    return p


def main():
    reset_scene()
    mat = atlas_material("car", os.path.join(ROOT, "models", "env", "car_atlas.png"))
    export([build()], mat, os.path.join(ROOT, "models", "env", "car.glb"))


main()
