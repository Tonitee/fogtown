"""Builds the Harbor neighbours' props and exports models/env/neighbors.glb.

    python3 tools/env/build_neighbors.py <repo_root> [--render <dir>]

Blender coordinates (Z up), the front of every piece faces -Y (= +Z in
Godot). Unless noted, the origin is the middle of the footprint on the
ground. The sitting heights match the "sit" and "sit_bar" clips in
tools/hero/build_hero.py: a person sitting has the hips joint 0.49 m up
(bench seat 0.42 m) or 0.68 m up (bar stool seat 0.60 m).

Objects:
  bench          1.8 m slatted bench on concrete feet, seat 0.42 m; a sitter's
                 root goes at (x, 0, 0) facing -Y
  bar_stool      round stool, seat 0.60 m, foot ring 0.20 m; sitter at origin
  kiosk          Rita's boteco: 2.6 x 1.8 m, counter top 1.0 m along the
                 front (-Y), sign board on the roof, shelves inside; Rita
                 stands at (0, 0.25)
  kiosk_awning   striped awning over the counter (cut-out scallops)
  kiosk_shutter  roll-down shutter over the counter opening; origin at its
                 top (z 2.3, y -0.92): scale Z down to roll it up
  bar_table      square plastic table 0.7 m, top 0.72 m
  bar_chair      plastic chair, seat 0.45 m, back toward +Y
  crates         three beer crates stacked
  bollard        quay bollard, 0.42 m (Biel sits on it at night)
  rod            2.4 m fishing rod with reel; origin at the butt, along +Y
                 (the game points it from the right hand through the left)
  fold_stool     Tanaka's folding stool
  bucket         bait bucket
  cooler         polystyrene fish box (Tanaka sells from it)
  trolley        Celeste's two-wheeled shopping trolley, handle 0.95 m
  thermos        red thermos, 0.30 m
  bike_frame     Biel's delivery bike without wheels/crank: saddle top
                 0.80 m over the rider's root, bars at y -0.47, crate on
                 the rear rack
  wheel_bike     0.66 m wheel (not "..._wheel": Godot would make that a VehicleWheel3D), origin at the hub, spins about X
  bike_crank     cranks and pedals, origin at the bottom bracket, spins
                 about X (left arm up at angle 0, like the "bike" clip)
  cane           Valdir's cane, origin at the grip, 0.86 m down -Z
  bottle         beer bottle, 0.23 m (also the held "beer")
  fish_smoked    one smoked fish held by the tail (the held "fish")
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

import bpy  # noqa: E402,F401
from mathutils import Vector  # noqa: E402

from layout import NEIGHBORS, NEIGHBORS_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402

UP = Vector((0, 0, 1))
SIDES4 = ("-y", "+y", "+x", "-x")
ALL = ("-y", "+y", "+x", "-x", "+z", "-z")

# bike geometry (Blender, rider's root at the origin, front -Y); matches
# BIKE_BB / BIKE_CRANK in build_hero.py
BB = Vector((0, -0.17, 0.30))
CRANK = 0.17
WHEEL_R = 0.33
AXLE_F = Vector((0, -0.66, WHEEL_R))
AXLE_R = Vector((0, 0.40, WHEEL_R))


def new(name):
    return Part(name, NEIGHBORS, NEIGHBORS_SIZE)


def face_out(p, pts, tile, out, sub=None):
    a, b, c, d = [Vector(q) for q in pts]
    n = (b - a).cross(d - a)
    if n.dot(Vector(out)) < 0:
        a, b, c, d = b, a, d, c
    p.quad(a, b, c, d, tile, sub=sub)


def both(p, pts, tile, sub=None):
    """Double-sided quad."""
    a, b, c, d = [Vector(q) for q in pts]
    p.quad(a, b, c, d, tile, sub=sub)
    p.quad(b, a, d, c, tile, sub=sub)


def beam(p, a, b, w, tile, h=None, ends=True):
    """Square beam from a to b, w wide (h deep)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    ref = UP if abs(d.dot(UP)) < 0.9 else Vector((1, 0, 0))
    s = d.cross(ref).normalized() * (w / 2)
    t = d.cross(s).normalized() * ((h or w) / 2)
    corners = [s + t, -s + t, -s - t, s - t]
    for i in range(4):
        c0, c1 = corners[i], corners[(i + 1) % 4]
        face_out(p, (a + c0, a + c1, b + c1, b + c0), tile, (c0 + c1) * 0.5)
    if ends:
        u0, v0, u1, v1 = p.rect(tile, sub=(0, 0, 0.2, 0.2))
        uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        ca = [a + c for c in corners]
        cb = [b + c for c in corners]
        if (ca[1] - ca[0]).cross(ca[2] - ca[0]).dot(d) > 0:
            ca.reverse()
        if (cb[1] - cb[0]).cross(cb[2] - cb[0]).dot(d) < 0:
            cb.reverse()
        p.face(ca, uv)
        p.face(cb, uv)


def box(p, lo, hi, tile, sides=ALL):
    p.box(lo, hi, tile if isinstance(tile, dict) else {s: tile for s in sides})


def cyl(p, c, r, z0, z1, tile, n=8, top=None, bottom=None, r1=None):
    c = Vector(c)
    p.loft([ring((c.x, c.y, z0), r, r, n), ring((c.x, c.y, z1), r1 or r, r1 or r, n)], tile,
           cap_top=top, cap_bottom=bottom)


def disc_x(p, c, r, w, tile, n=10, side_tile=None):
    """Cylinder lying along X (a wheel, a reel), centre c, width w."""
    c = Vector(c)
    pts = [Vector((0, math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r)) for i in range(n)]
    a = [c + q + Vector((-w / 2, 0, 0)) for q in pts]
    b = [c + q + Vector((w / 2, 0, 0)) for q in pts]
    for i in range(n):
        j = (i + 1) % n
        face_out(p, (a[i], a[j], b[j], b[i]), side_tile or tile, (pts[i] + pts[j]) * 0.5)
    u0, v0, u1, v1 = p.rect(tile)
    uv_of = lambda q: (u0 + (u1 - u0) * (0.5 + q.y / r / 2), v0 + (v1 - v0) * (0.5 + q.z / r / 2))  # noqa: E731
    p.face(list(reversed(a)), [uv_of(q) for q in reversed(pts)])
    p.face(b, [uv_of(q) for q in pts])


# ===================================================================== seating
def bench():
    p = new("bench")
    for x in (-0.68, 0.68):                       # concrete feet
        box(p, (x - 0.06, -0.20, 0.0), (x + 0.06, 0.20, 0.36), "concrete")
        beam(p, (x, 0.18, 0.36), (x, 0.27, 0.86), 0.05, "iron")      # back support
    for i in range(4):                            # seat slats
        y0 = -0.25 + i * 0.105
        box(p, (-0.9, y0, 0.37), (0.9, y0 + 0.085, 0.42),
            {"+z": "bench_wood", "-y": "bench_wood", "+y": "bench_wood", "-z": "bench_wood",
             "+x": "iron", "-x": "iron"})
    for i in range(3):                            # back slats, leaning back
        t = 0.25 + i * 0.27
        a = Vector((0, 0.20 + 0.09 * t, 0.46 + 0.40 * t))
        both(p, [(-0.9, a.y, a.z - 0.045), (0.9, a.y, a.z - 0.045), (0.9, a.y + 0.012, a.z + 0.045),
                 (-0.9, a.y + 0.012, a.z + 0.045)], "bench_wood")
    return p


def bar_stool():
    p = new("bar_stool")
    cyl(p, (0, 0, 0), 0.20, 0.0, 0.025, "chrome", n=8, top="chrome")
    cyl(p, (0, 0, 0), 0.025, 0.025, 0.55, "chrome", n=6)
    cyl(p, (0, 0, 0), 0.17, 0.19, 0.21, "chrome", n=10)                   # foot ring
    for a in (0, math.pi / 2, math.pi, 1.5 * math.pi):
        beam(p, (0, 0, 0.20), (math.cos(a) * 0.17, math.sin(a) * 0.17, 0.20), 0.012, "chrome")
    cyl(p, (0, 0, 0), 0.17, 0.54, 0.60, "plastic_red", n=10, top="plastic_red", bottom="chrome")
    return p


def bar_table():
    p = new("bar_table")
    box(p, (-0.36, -0.36, 0.69), (0.36, 0.36, 0.72),
        {"+z": "table_top", "-z": "plastic_red", **{s: "plastic_red" for s in SIDES4}})
    for sx in (-1, 1):
        for sy in (-1, 1):
            beam(p, (sx * 0.30, sy * 0.30, 0.69), (sx * 0.34, sy * 0.34, 0.0), 0.04, "plastic_red")
    return p


def bar_chair():
    p = new("bar_chair")
    box(p, (-0.22, -0.22, 0.42), (0.22, 0.20, 0.45), "plastic_red")
    for sx in (-1, 1):
        for sy in (-1, 1):
            beam(p, (sx * 0.19, sy * 0.18, 0.43), (sx * 0.23, sy * 0.23, 0.0), 0.035, "plastic_red")
    for i in range(3):
        z = 0.56 + i * 0.12
        y = 0.21 + 0.05 * (z - 0.45)
        both(p, [(-0.21, y, z), (0.21, y, z), (0.21, y + 0.005, z + 0.07), (-0.21, y + 0.005, z + 0.07)],
             "plastic_red")
    for sx in (-1, 1):
        beam(p, (sx * 0.19, 0.20, 0.45), (sx * 0.20, 0.235, 0.86), 0.035, "plastic_red")
    return p


def crates():
    p = new("crates")
    for i, (dx, dy, yaw) in enumerate(((0, 0, 0), (0.02, -0.01, 0), (-0.03, 0.02, 0))):
        z = i * 0.29
        box(p, (-0.22 + dx, -0.17 + dy, z), (0.22 + dx, 0.17 + dy, z + 0.28),
            {"-y": "crate", "+y": "crate", "+x": "crate", "-x": "crate", "+z": "crate"})
    return p


def bollard():
    p = new("bollard")
    rings = [ring((0, 0, 0), 0.16, 0.16, 8), ring((0, 0, 0.06), 0.16, 0.16, 8),
             ring((0, 0, 0.08), 0.12, 0.12, 8), ring((0, 0, 0.34), 0.11, 0.11, 8),
             ring((0, 0, 0.36), 0.17, 0.17, 8), ring((0, 0, 0.42), 0.16, 0.16, 8)]
    p.loft(rings, "bollard", cap_top="bollard")
    return p


# ======================================================================= kiosk
KW, KD, KH = 1.3, 0.9, 2.5        # half width, half depth, wall height
COUNTER = 1.0
OPEN_TOP = 2.3


def kiosk():
    p = new("kiosk")
    y0, y1 = -KD, KD
    # counter front: two plank panels, then the zinc top with an overhang
    for x0 in (-KW, 0.0):
        p.quad(Vector((x0, y0, 0)), Vector((x0 + KW, y0, 0)), Vector((x0 + KW, y0, COUNTER)),
               Vector((x0, y0, COUNTER)), "kiosk_front")
    box(p, (-KW - 0.05, y0 - 0.18, COUNTER), (KW + 0.05, y0 + 0.30, COUNTER + 0.04),
        {"+z": "zinc", "-y": "zinc", "+x": "zinc", "-x": "zinc", "-z": "kiosk_wall"})
    # side walls (outside and inside faces), back wall
    for sx in (-1, 1):
        x = sx * KW
        for z0, z1 in ((0, 1.25), (1.25, KH)):
            for ya, yb in ((y0, 0.0), (0.0, y1)):
                face_out(p, ((x, ya, z0), (x, yb, z0), (x, yb, z1), (x, ya, z1)), "kiosk_wall", (sx, 0, 0))
                face_out(p, ((x - sx * 0.02, ya, z0), (x - sx * 0.02, yb, z0), (x - sx * 0.02, yb, z1),
                             (x - sx * 0.02, ya, z1)), "kiosk_wall", (-sx, 0, 0))
    for xa, xb in ((-KW, 0.0), (0.0, KW)):
        for z0, z1 in ((0, 1.25), (1.25, KH)):
            face_out(p, ((xa, y1, z0), (xb, y1, z0), (xb, y1, z1), (xa, y1, z1)), "kiosk_wall", (0, 1, 0))
        # inside of the back wall: shelves above a plain lower part
        face_out(p, ((xa, y1 - 0.02, 0), (xb, y1 - 0.02, 0), (xb, y1 - 0.02, 1.0), (xa, y1 - 0.02, 1.0)),
                 "kiosk_wall", (0, -1, 0))
        face_out(p, ((xa, y1 - 0.02, 1.0), (xb, y1 - 0.02, 1.0), (xb, y1 - 0.02, 2.2), (xa, y1 - 0.02, 2.2)),
                 "shelves", (0, -1, 0))
        face_out(p, ((xa, y1 - 0.02, 2.2), (xb, y1 - 0.02, 2.2), (xb, y1 - 0.02, KH), (xa, y1 - 0.02, KH)),
                 "kiosk_wall", (0, -1, 0))
    # the shelf boards stick out of the back wall
    for z in (1.0, 1.36, 1.8):
        box(p, (-KW + 0.05, y1 - 0.22, z - 0.02), (KW - 0.05, y1 - 0.02, z), "floor", sides=("-y", "+z", "-z"))
    # wall above the opening on the front, sign board on it
    for xa, xb in ((-KW, 0.0), (0.0, KW)):
        face_out(p, ((xa, y0, OPEN_TOP), (xb, y0, OPEN_TOP), (xb, y0, KH), (xa, y0, KH)), "kiosk_wall", (0, -1, 0))
        face_out(p, ((xa, y0 + 0.02, OPEN_TOP), (xb, y0 + 0.02, OPEN_TOP), (xb, y0 + 0.02, KH),
                     (xa, y0 + 0.02, KH)), "kiosk_wall", (0, 1, 0))
        face_out(p, ((xa, y0 + 0.02, 0), (xb, y0 + 0.02, 0), (xb, y0 + 0.02, COUNTER),
                     (xa, y0 + 0.02, COUNTER)), "kiosk_wall", (0, 1, 0))
    # sign board standing on the roof's front edge
    for side, yy in ((-1, y0 - 0.06), (1, y0 - 0.04)):
        face_out(p, ((-1.1, yy, KH + 0.08), (1.1, yy, KH + 0.08), (1.1, yy, KH + 0.63), (-1.1, yy, KH + 0.63)),
                 "sign" if side < 0 else "kiosk_wall", (0, side, 0))
    for x in (-0.9, 0.9):
        beam(p, (x, y0 + 0.05, KH + 0.08), (x, y0 - 0.03, KH + 0.5), 0.03, "zinc")
    # floor, ceiling, roof with an overhang
    face_out(p, ((-KW, y0, 0.03), (KW, y0, 0.03), (KW, y1, 0.03), (-KW, y1, 0.03)), "floor", (0, 0, 1))
    face_out(p, ((-KW, y0, KH - 0.02), (KW, y0, KH - 0.02), (KW, y1, KH - 0.02), (-KW, y1, KH - 0.02)),
             "kiosk_wall", (0, 0, -1))
    box(p, (-KW - 0.12, y0 - 0.12, KH), (KW + 0.12, y1 + 0.12, KH + 0.08), {"+z": "rust", **{s: "zinc" for s in ALL[:4]},
                                                                           "-z": "zinc"})
    # the shutter's housing box above the opening
    box(p, (-KW, y0 - 0.14, OPEN_TOP - 0.02), (KW, y0, OPEN_TOP + 0.14), {s: "zinc" for s in ("-y", "-z", "+x", "-x")})
    return p


def kiosk_awning():
    p = new("kiosk_awning")
    a, b = Vector((0, -KD - 0.14, 2.47)), Vector((0, -KD - 1.0, 2.20))
    for x0 in (-KW, 0.0):
        both(p, [(x0, b.y, b.z), (x0 + KW, b.y, b.z), (x0 + KW, a.y, a.z), (x0, a.y, a.z)], "awning")
    for sx in (-1, 1):                                       # side arms
        beam(p, (sx * (KW - 0.05), a.y, a.z - 0.05), (sx * (KW - 0.05), b.y, b.z - 0.02), 0.025, "zinc")
    return p


def kiosk_shutter():
    p = new("kiosk_shutter")
    # origin at the top of the opening, front face; hangs down to the counter
    h = OPEN_TOP - COUNTER - 0.04
    for x0 in (-KW, 0.0):
        face_out(p, ((x0, -0.07, -h), (x0 + KW, -0.07, -h), (x0 + KW, -0.07, 0), (x0, -0.07, 0)), "shutter", (0, -1, 0))
        face_out(p, ((x0, -0.05, -h), (x0 + KW, -0.05, -h), (x0 + KW, -0.05, 0), (x0, -0.05, 0)), "shutter", (0, 1, 0))
    box(p, (-KW, -0.09, -h - 0.03), (KW, -0.03, -h), "zinc")
    p.origin = Vector((0, -KD, OPEN_TOP))
    return p


# ===================================================================== Tanaka
def rod():
    p = new("rod")
    L = 2.4
    cyl_y(p, 0.0, 0.32, 0.018, 0.016, "cork")                   # grip
    cyl_y(p, 0.32, 0.36, 0.014, 0.012, "chrome")
    cyl_y(p, 0.36, L, 0.011, 0.004, "rod", n=5)
    for t in (0.6, 1.0, 1.4, 1.8, 2.2):                          # line guides
        beam(p, (0, t, 0), (0, t, -0.035), 0.006, "chrome", ends=False)
    disc_x(p, (0, 0.20, -0.06), 0.045, 0.04, "chrome", n=8)     # reel under the grip
    beam(p, (0, 0.20, -0.015), (0, 0.20, -0.04), 0.012, "chrome")
    return p


def cyl_y(p, y0, y1, r0, r1, tile, n=6):
    a = [Vector((math.cos(2 * math.pi * i / n) * r0, y0, math.sin(2 * math.pi * i / n) * r0)) for i in range(n)]
    b = [Vector((math.cos(2 * math.pi * i / n) * r1, y1, math.sin(2 * math.pi * i / n) * r1)) for i in range(n)]
    for i in range(n):
        j = (i + 1) % n
        mid = Vector((math.cos(2 * math.pi * (i + 0.5) / n), 0, math.sin(2 * math.pi * (i + 0.5) / n)))
        face_out(p, (a[i], a[j], b[j], b[i]), tile, mid)


def fold_stool():
    p = new("fold_stool")
    for sx in (-1, 1):
        beam(p, (sx * 0.15, -0.16, 0.0), (sx * 0.15, 0.16, 0.38), 0.02, "iron")
        beam(p, (sx * 0.17, 0.16, 0.0), (sx * 0.17, -0.16, 0.38), 0.02, "iron")
    both(p, [(-0.16, -0.16, 0.37), (0.16, -0.16, 0.37), (0.16, 0.16, 0.37), (-0.16, 0.16, 0.37)], "canvas")
    return p


def bucket():
    p = new("bucket")
    p.loft([ring((0, 0, 0), 0.11, 0.11, 8), ring((0, 0, 0.28), 0.14, 0.14, 8)], "bucket", cap_bottom="bucket")
    p.loft([ring((0, 0, 0.27), 0.135, 0.135, 8), ring((0, 0, 0.02), 0.105, 0.105, 8)], "bucket",
           cap_bottom="fish")                                        # inside, water/fish at the bottom
    for i in range(6):
        a = math.pi * i / 5
        b = math.pi * (i + 1) / 5 if i < 5 else math.pi
        if i < 5:
            beam(p, (math.cos(a) * 0.14, 0, 0.28 + math.sin(a) * 0.10),
                 (math.cos(b) * 0.14, 0, 0.28 + math.sin(b) * 0.10), 0.006, "chrome", ends=False)
    return p


def cooler():
    p = new("cooler")
    box(p, (-0.30, -0.20, 0.0), (0.30, 0.20, 0.30), "cooler")
    box(p, (-0.31, -0.21, 0.30), (0.31, 0.21, 0.34), "cooler")
    for i in range(3):                                           # smoked fish on the lid
        x = -0.15 + i * 0.15
        rot = 0.3 * (i - 1)
        d = Vector((math.cos(rot), math.sin(rot), 0)) * 0.12
        c = Vector((x, 0, 0.36))
        beam(p, c - d, c + d, 0.05, "fish", h=0.03)
    return p


# ==================================================================== Celeste
def trolley():
    p = new("trolley")
    box(p, (-0.17, -0.12, 0.10), (0.17, 0.12, 0.62), {"-y": "trolley", "+y": "trolley", "+x": "trolley",
                                                     "-x": "trolley", "+z": "trolley"})
    for sx in (-1, 1):
        beam(p, (sx * 0.15, 0.14, 0.06), (sx * 0.15, 0.20, 0.95), 0.02, "chrome")
        disc_x(p, (sx * 0.20, 0.14, 0.09), 0.09, 0.04, "rubber", n=8)
    beam(p, (-0.16, 0.20, 0.95), (0.16, 0.20, 0.95), 0.03, "rubber")
    beam(p, (-0.15, 0.13, 0.06), (0.15, 0.13, 0.06), 0.02, "chrome")
    beam(p, (0, -0.13, 0.0), (0, -0.13, 0.12), 0.02, "chrome")    # front foot
    return p


def thermos():
    p = new("thermos")
    cyl(p, (0, 0, 0), 0.05, 0.0, 0.26, "thermos", n=8, bottom="thermos")
    cyl(p, (0, 0, 0), 0.042, 0.26, 0.31, "plastic_wht", n=8, top="plastic_wht")
    beam(p, (0.05, 0, 0.06), (0.07, 0, 0.13), 0.015, "plastic_wht")
    beam(p, (0.07, 0, 0.13), (0.05, 0, 0.21), 0.015, "plastic_wht")
    return p


# ======================================================================= Biel
def bike_frame():
    p = new("bike_frame")
    seat = Vector((0, 0.06, 0.72))
    head_t, head_b = Vector((0, -0.54, 0.86)), Vector((0, -0.58, 0.70))
    tile = "bike"
    w = 0.032
    beam(p, BB, seat, w, tile)                                  # seat tube
    beam(p, seat, head_t + Vector((0, 0, -0.03)), w, tile)      # top tube
    beam(p, BB, head_b, w, tile)                                # down tube
    beam(p, BB + Vector((0, 0.05, 0.03)), head_b + Vector((0, 0.03, 0.02)), w, tile)   # barra forte double tube
    beam(p, head_t, head_b, 0.04, tile)                         # head tube
    for sx in (-1, 1):
        o = Vector((sx * 0.05, 0, 0))
        beam(p, BB + o * 0.5, AXLE_R + o, 0.022, tile)          # chain stays
        beam(p, seat + o * 0.4, AXLE_R + o, 0.020, tile)        # seat stays
        beam(p, head_b + o * 0.4, AXLE_F + o, 0.024, "chrome")  # fork
        beam(p, AXLE_R + o + Vector((0, 0.02, 0.0)), Vector((sx * 0.08, 0.30, 0.80)), 0.012, "chrome")  # rack stays
    # saddle on its post
    beam(p, seat, Vector((0, 0.04, 0.77)), 0.024, "chrome")
    box(p, (-0.09, -0.04, 0.77), (0.09, 0.16, 0.81), "saddle")
    box(p, (-0.03, -0.14, 0.775), (0.03, -0.04, 0.80), "saddle")
    # stem and bars, hands at y -0.44, z 0.91 (wrists) -> grips just ahead
    stem = Vector((0, -0.50, 0.94))
    beam(p, head_t, stem, 0.026, "chrome")
    beam(p, Vector((-0.27, -0.47, 0.92)), Vector((0.27, -0.47, 0.92)), 0.022, "chrome")
    for sx in (-1, 1):
        beam(p, Vector((sx * 0.20, -0.47, 0.92)), Vector((sx * 0.28, -0.47, 0.92)), 0.034, "rubber")
    # mudguards
    for ax in (AXLE_F, AXLE_R):
        n = 7
        for i in range(n):
            a0 = math.radians(-30 + 150 * i / n) if ax is AXLE_F else math.radians(30 + 150 * i / n)
            a1 = math.radians(-30 + 150 * (i + 1) / n) if ax is AXLE_F else math.radians(30 + 150 * (i + 1) / n)
            sgn = -1 if ax is AXLE_F else 1
            q0 = ax + Vector((0, sgn * math.cos(a0) * (WHEEL_R + 0.04), math.sin(a0) * (WHEEL_R + 0.04)))
            q1 = ax + Vector((0, sgn * math.cos(a1) * (WHEEL_R + 0.04), math.sin(a1) * (WHEEL_R + 0.04)))
            both(p, [(-0.03, q0.y, q0.z), (0.03, q0.y, q0.z), (0.03, q1.y, q1.z), (-0.03, q1.y, q1.z)], "bike")
    # rear rack with the orange delivery crate
    box(p, (-0.09, 0.22, 0.79), (0.09, 0.62, 0.81), "chrome")
    box(p, (-0.18, 0.24, 0.81), (0.18, 0.62, 1.06), {"-y": "crate_or", "+y": "crate_or", "+x": "crate_or",
                                                    "-x": "crate_or", "-z": "crate_or"})
    face_out(p, ((-0.17, 0.25, 1.0), (0.17, 0.25, 1.0), (0.17, 0.61, 1.0), (-0.17, 0.61, 1.0)), "cooler", (0, 0, 1))
    # chain ring (fixed to the frame side; the crank turns in front of it)
    disc_x(p, BB + Vector((-0.06, 0, 0)), 0.10, 0.008, "chrome", n=10)
    beam(p, BB + Vector((-0.065, 0, 0.10)), AXLE_R + Vector((-0.065, 0, 0.04)), 0.008, "rubber", ends=False)
    beam(p, BB + Vector((-0.065, 0, -0.10)), AXLE_R + Vector((-0.065, 0, -0.04)), 0.008, "rubber", ends=False)
    # kickstand (folded up along the chain stay)
    beam(p, BB + Vector((0.05, 0.06, -0.02)), BB + Vector((0.06, 0.32, 0.0)), 0.015, "chrome")
    return p


def wheel_bike():
    p = new("wheel_bike")
    n = 14
    r_out, r_in = WHEEL_R, WHEEL_R - 0.035
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        o0 = Vector((0, math.cos(a0), math.sin(a0)))
        o1 = Vector((0, math.cos(a1), math.sin(a1)))
        hw = Vector((0.022, 0, 0))
        face_out(p, (o0 * r_out - hw, o1 * r_out - hw, o1 * r_out + hw, o0 * r_out + hw), "rubber", o0 + o1)
        for s in (-1, 1):
            face_out(p, (o0 * r_in + hw * s, o1 * r_in + hw * s, o1 * r_out + hw * s, o0 * r_out + hw * s),
                     "rubber", hw * s)
        face_out(p, (o1 * r_in - hw * 0.6, o0 * r_in - hw * 0.6, o0 * r_in + hw * 0.6, o1 * r_in + hw * 0.6),
                 "chrome", -(o0 + o1))
    for i in range(8):                                           # spokes
        a = 2 * math.pi * i / 8 + 0.2
        d = Vector((0, math.cos(a), math.sin(a)))
        beam(p, d * 0.03 + Vector(((-1) ** i * 0.025, 0, 0)), d * (r_in + 0.005), 0.004, "chrome", ends=False)
    disc_x(p, (0, 0, 0), 0.03, 0.08, "chrome", n=6)
    return p


def bike_crank():
    p = new("bike_crank")
    for sx, up in ((1, 1), (-1, -1)):                           # left arm up, right arm down
        x = sx * 0.085
        end = Vector((x, 0, up * CRANK))
        beam(p, (x, 0, 0), end, 0.022, "chrome", h=0.012)
        box(p, (end.x + sx * 0.01 - 0.05, -0.045, end.z - 0.012), (end.x + sx * 0.01 + 0.05, 0.045, end.z + 0.012),
            "rubber")                                            # pedal
    beam(p, (-0.085, 0, 0), (0.085, 0, 0), 0.02, "chrome")
    p.origin = BB.copy()
    return p


# ===================================================================== Valdir
def cane():
    p = new("cane")
    rings = [ring((0, 0, -0.86), 0.013, 0.013, 6), ring((0, 0, -0.84), 0.013, 0.013, 6),
             ring((0, 0, -0.83), 0.010, 0.010, 6), ring((0, 0, -0.02), 0.011, 0.011, 6)]
    p.loft(rings[:2], "rubber", cap_bottom="rubber")
    p.loft(rings[1:], "cane")
    # crook handle: an arc from the top of the shaft over to the front
    pts = [Vector((0, -0.05 + math.cos(a) * 0.05, -0.02 + math.sin(a) * 0.05))
           for a in [math.pi * k / 5 for k in range(6)]]
    pts = [Vector((0, 0, -0.02))] + [Vector((0, 0.05 - (q.y + 0.05) - 0.05, q.z)) for q in pts]
    for a, b in zip(pts, pts[1:]):
        beam(p, a, b, 0.022, "cane", ends=False)
    return p


def fish_smoked():
    """One smoked fish held up by the tail (origin at the tail, body up +Z)."""
    p = new("fish_smoked")
    rings = [ring((0, 0, 0.0), 0.006, 0.012, 6), ring((0, 0, 0.03), 0.010, 0.020, 6),
             ring((0, 0, 0.12), 0.018, 0.038, 6), ring((0, 0, 0.19), 0.012, 0.028, 6),
             ring((0, 0, 0.22), 0.004, 0.010, 6)]
    p.loft(rings, "fish", cap_top="fish", cap_bottom="fish")
    return p


def bottle():
    p = new("bottle")
    p.loft([ring((0, 0, 0), 0.032, 0.032, 8), ring((0, 0, 0.14), 0.032, 0.032, 8),
            ring((0, 0, 0.18), 0.014, 0.014, 8), ring((0, 0, 0.23), 0.012, 0.012, 8)], "bottle",
           cap_top="bottle", cap_bottom="bottle")
    return p


PARTS = [bench, bar_stool, bar_table, bar_chair, crates, bollard, kiosk, kiosk_awning, kiosk_shutter,
         rod, fold_stool, bucket, cooler, trolley, thermos, bike_frame, wheel_bike, bike_crank, cane, bottle,
         fish_smoked]


def main():
    reset_scene()
    mat = atlas_material("neighbors", os.path.join(ROOT, "models", "env", "neighbors_atlas.png"))
    parts = [f() for f in PARTS]
    export(parts, mat, os.path.join(ROOT, "models", "env", "neighbors.glb"))


if __name__ == "__main__":
    main()
