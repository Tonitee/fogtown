"""Builds the harbor district's dock kit and exports models/env/harbor.glb.

    python3 tools/env/build_harbor.py <repo_root>

Batch 1 of the harbor district (layout v1, approved by Antonio): the pieces
along the quay. Blender coordinates (Z up), the front of every piece faces -Y
(= +Z in Godot), origin at the middle of the footprint on the ground.

Objects:
  warehouse_1 .. _4     24 x 16 m warehouse, 8 m walls, pitched roof to 12 m;
                        identical apart from the enamel number plates
  gatehouse             14 x 20 m customs gatehouse, walk-through arch
                        (5 m wide, 6.5 m high) along Y, clock tower to 20.5 m
  floodwall             4 m x 3 m x 0.8 m wall segment (bare concrete)
  floodwall_graf_a/_b   the same with graffiti on the street side (-Y)
  floodwall_post        gate post, 0.9 m square, 3.6 m
  floodwall_gate_8m     sliding steel gate leaf, origin at its bottom middle
  floodwall_gate_4m
  crane_portal          portal crane legs + platform (rails along X, 6 m gauge)
  crane_top             cabin, machinery house and jib; origin = slewing
                        pivot (0, 0, 9), jib reaching out to -Y
  power_station         24 x 28 m brick turbine hall, 16 m walls, roof to 23 m
  chimney               50 m brick chimney on a 6 m square base
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

from layout import HARBOR, HARBOR_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export, Vector  # noqa: E402

UP = Vector((0, 0, 1))


def new(name):
    return Part(name, HARBOR, HARBOR_SIZE)


def facade(p, a, b, z0, z1, tiles, sub=None):
    """Wall strip from a to b, outside on the right when walking a -> b.
    Split into len(tiles) equal bays, each showing its tile."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    n = len(tiles)
    for k, tile in enumerate(tiles):
        pa = a + (b - a) * (k / n)
        pb = a + (b - a) * ((k + 1) / n)
        p.quad(pa + UP * z0, pb + UP * z0, pb + UP * z1, pa + UP * z1, tile, sub=sub)


def ring_walls(p, x0, y0, x1, y1, z0, z1, front, right, back, left, sub=None):
    """Four walls of a box, each a list of bay tiles (front = -Y side)."""
    facade(p, (x0, y0), (x1, y0), z0, z1, front, sub)
    facade(p, (x1, y0), (x1, y1), z0, z1, right, sub)
    facade(p, (x1, y1), (x0, y1), z0, z1, back, sub)
    facade(p, (x0, y1), (x0, y0), z0, z1, left, sub)


def face_out(p, pts, tile, out, sub=None):
    """Quad (bottom-left, bottom-right, top-right, top-left) turned so its
    normal points along `out`."""
    a, b, c, d = [Vector(q) for q in pts]
    n = (b - a).cross(d - a)
    if n.dot(Vector(out)) < 0:
        a, b, c, d = b, a, d, c
    p.quad(a, b, c, d, tile, sub=sub)


def tri(p, pts, tile, sub=(0.1, 0.1, 0.9, 0.9)):
    u0, v0, u1, v1 = p.rect(tile, sub=sub)
    p.face([Vector(q) for q in pts], [(u0, v0), (u1, v0), ((u0 + u1) / 2, v1)])


def beam(p, a, b, w, tile, h=None, ends=True):
    """Square beam from a to b, w wide (h deep, default w)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    ref = UP if abs(d.dot(UP)) < 0.9 else Vector((1, 0, 0))
    s = d.cross(ref).normalized() * (w / 2)
    t = d.cross(s).normalized() * ((h or w) / 2)
    corners = [s + t, -s + t, -s - t, s - t]
    for i in range(4):
        c0, c1 = corners[i], corners[(i + 1) % 4]
        mid = (c0 + c1) * 0.5
        face_out(p, (a + c0, a + c1, b + c1, b + c0), tile, mid)
    if ends:
        u0, v0, u1, v1 = p.rect(tile, sub=(0, 0, 0.2, 0.2))
        uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        cap_a = [a + c for c in corners]
        cap_b = [b + c for c in corners]
        if (cap_a[1] - cap_a[0]).cross(cap_a[2] - cap_a[0]).dot(d) > 0:
            cap_a.reverse()
        if (cap_b[1] - cap_b[0]).cross(cap_b[2] - cap_b[0]).dot(d) < 0:
            cap_b.reverse()
        p.face(cap_a, uv)
        p.face(cap_b, uv)


def box(p, lo, hi, tile, sides=("-y", "+y", "+x", "-x", "+z")):
    p.box(lo, hi, {s: (tile[s] if isinstance(tile, dict) else tile) for s in sides})


# =================================================================== warehouse
WH_L, WH_D, WH_H, WH_PAR, WH_RIDGE = 12.0, 8.0, 8.0, 9.5, 12.0


def warehouse(num):
    p = new(f"warehouse_{num}")
    x0, x1, y0, y1 = -WH_L, WH_L, -WH_D, WH_D
    long_side = ["wh_win", "wh_door", "wh_win", "wh_win", "wh_door", "wh_win"]
    end = ["wh_win", "wh_end", "wh_end", "wh_win"]
    ring_walls(p, x0, y0, x1, y1, 0, WH_H, long_side, end, long_side, end)
    # cornice + parapet band (8 m tiles)
    ring_walls(p, x0, y0, x1, y1, WH_H, WH_PAR, ["wh_parapet"] * 3, ["wh_parapet"] * 2,
               ["wh_parapet"] * 3, ["wh_parapet"] * 2)
    # gable triangles on the ends
    tri(p, [(x1, y0, WH_PAR), (x1, y1, WH_PAR), (x1, 0, WH_RIDGE)], "wh_plain", (0.1, 0.5, 0.9, 0.85))
    tri(p, [(x0, y1, WH_PAR), (x0, y0, WH_PAR), (x0, 0, WH_RIDGE)], "wh_plain", (0.1, 0.5, 0.9, 0.85))
    # corrugated roof, 4 m sheets, a little overhang at the gables
    ov = 0.3
    for k in range(6):
        xa = x0 - ov + (x1 - x0 + 2 * ov) * k / 6
        xb = x0 - ov + (x1 - x0 + 2 * ov) * (k + 1) / 6
        for j in range(2):
            ya, yb = y0 + WH_D * j / 2, y0 + WH_D * (j + 1) / 2
            za = WH_PAR + (WH_RIDGE - WH_PAR) * j / 2
            zb = WH_PAR + (WH_RIDGE - WH_PAR) * (j + 1) / 2
            p.quad(Vector((xa, ya, za)), Vector((xb, ya, za)), Vector((xb, yb, zb)), Vector((xa, yb, zb)), "wh_roof")
            p.quad(Vector((xb, -ya, za)), Vector((xa, -ya, za)), Vector((xa, -yb, zb)), Vector((xb, -yb, zb)), "wh_roof")
    # roof vents along the ridge
    for vx in (-7.0, 0.0, 7.0):
        box(p, (vx - 0.8, -0.8, WH_RIDGE - 0.4), (vx + 0.8, 0.8, WH_RIDGE + 0.9), "wh_roof")
    # number plates: both gables and both long sides
    s = 0.75
    plate = f"num_{num}"
    face_out(p, [(x1 + 0.05, -s, 10.0 - s), (x1 + 0.05, s, 10.0 - s), (x1 + 0.05, s, 10.0 + s), (x1 + 0.05, -s, 10.0 + s)], plate, (1, 0, 0))
    face_out(p, [(x0 - 0.05, s, 10.0 - s), (x0 - 0.05, -s, 10.0 - s), (x0 - 0.05, -s, 10.0 + s), (x0 - 0.05, s, 10.0 + s)], plate, (-1, 0, 0))
    face_out(p, [(-s, y0 - 0.05, 8.75 - s * 0.9), (s, y0 - 0.05, 8.75 - s * 0.9), (s, y0 - 0.05, 8.75 + s * 0.9), (-s, y0 - 0.05, 8.75 + s * 0.9)], plate, (0, -1, 0))
    face_out(p, [(s, y1 + 0.05, 8.75 - s * 0.9), (-s, y1 + 0.05, 8.75 - s * 0.9), (-s, y1 + 0.05, 8.75 + s * 0.9), (s, y1 + 0.05, 8.75 + s * 0.9)], plate, (0, 1, 0))
    return p


# =================================================================== gatehouse
GH_W, GH_D, GH_H = 7.0, 10.0, 8.0
ARCH_R, ARCH_SPRING = 2.5, 4.0


def arch_points(n=8):
    return [Vector((math.cos(math.pi - math.pi * i / n) * ARCH_R, 0,
                    ARCH_SPRING + math.sin(math.pi * i / n) * ARCH_R)) for i in range(n + 1)]


def arch_wall(p, y, out):
    """The centre bay (x -3..3) of a gatehouse front with the arch cut out."""
    m = {"-y": ("gh_plain", (0, -3, 3), (2, 0, GH_H)), "+y": ("gh_plain", (0, 3, -3), (2, 0, GH_H))}
    side = "-y" if out < 0 else "+y"
    quads = [
        [(-3, y, 0), (-ARCH_R, y, 0), (-ARCH_R, y, ARCH_SPRING), (-3, y, ARCH_SPRING)],
        [(ARCH_R, y, 0), (3, y, 0), (3, y, ARCH_SPRING), (ARCH_R, y, ARCH_SPRING)],
        [(-3, y, ARCH_SPRING), (-ARCH_R, y, ARCH_SPRING), (-ARCH_R, y, GH_H), (-3, y, GH_H)],
        [(ARCH_R, y, ARCH_SPRING), (3, y, ARCH_SPRING), (3, y, GH_H), (ARCH_R, y, GH_H)],
    ]
    pts = arch_points()
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        quads.append([(a.x, y, a.z), (b.x, y, b.z), (b.x, y, GH_H), (a.x, y, GH_H)])
    for q in quads:
        if side == "+y":
            q = [q[1], q[0], q[3], q[2]]
        p.projected(q, m)
    # stone voussoirs / keystone ring just proud of the wall
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ka = Vector((a.x, 0, a.z - ARCH_SPRING)).normalized() * 0.45
        kb = Vector((b.x, 0, b.z - ARCH_SPRING)).normalized() * 0.45
        yy = y + 0.06 * (-1 if out < 0 else 1)
        q = [(a.x, yy, a.z), (b.x, yy, b.z), (b.x + kb.x, yy, b.z + kb.z), (a.x + ka.x, yy, a.z + ka.z)]
        face_out(p, q, "stone", (0, out, 0))


def gatehouse():
    p = new("gatehouse")
    x0, x1, y0, y1 = -GH_W, GH_W, -GH_D, GH_D
    facade(p, (x0, y0), (-3, y0), 0, GH_H, ["gh_win"])
    facade(p, (3, y0), (x1, y0), 0, GH_H, ["gh_win"])
    facade(p, (x1, y1), (3, y1), 0, GH_H, ["gh_win"])
    facade(p, (-3, y1), (x0, y1), 0, GH_H, ["gh_win"])
    arch_wall(p, y0, -1)
    arch_wall(p, y1, 1)
    sides = ["gh_plain", "gh_win", "gh_win", "gh_win", "gh_plain"]
    facade(p, (x1, y0), (x1, y1), 0, GH_H, sides)
    facade(p, (x0, y1), (x0, y0), 0, GH_H, sides)
    # passage: side walls and the barrel vault, 4 m bays
    for k in range(5):
        ya, yb = y0 + 4 * k, y0 + 4 * (k + 1)
        face_out(p, [(-ARCH_R, ya, 0), (-ARCH_R, yb, 0), (-ARCH_R, yb, ARCH_SPRING), (-ARCH_R, ya, ARCH_SPRING)], "gh_pass", (1, 0, 0))
        face_out(p, [(ARCH_R, yb, 0), (ARCH_R, ya, 0), (ARCH_R, ya, ARCH_SPRING), (ARCH_R, yb, ARCH_SPRING)], "gh_pass", (-1, 0, 0))
        pts = arch_points()
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            mid = (a + b) * 0.5
            inward = Vector((0, 0, ARCH_SPRING)) - Vector((mid.x, 0, mid.z))
            face_out(p, [(a.x, ya, a.z), (a.x, yb, a.z), (b.x, yb, b.z), (b.x, ya, b.z)], "gh_pass", inward)
    # cornice (slightly proud), attic storey, flat roof
    c = 0.35
    ring_walls(p, x0 - c, y0 - c, x1 + c, y1 + c, GH_H, GH_H + 0.6,
               ["gh_cornice"] * 4, ["gh_cornice"] * 5, ["gh_cornice"] * 4, ["gh_cornice"] * 5)
    p.quad(Vector((x0 - c, y0 - c, GH_H + 0.6)), Vector((x1 + c, y0 - c, GH_H + 0.6)),
           Vector((x1 + c, y0, GH_H + 0.6)), Vector((x0 - c, y0, GH_H + 0.6)), "stone")
    p.quad(Vector((x1 + c, y1 + c, GH_H + 0.6)), Vector((x0 - c, y1 + c, GH_H + 0.6)),
           Vector((x0 - c, y1, GH_H + 0.6)), Vector((x1 + c, y1, GH_H + 0.6)), "stone")
    p.quad(Vector((x1, y0, GH_H + 0.6)), Vector((x1 + c, y0, GH_H + 0.6)),
           Vector((x1 + c, y1, GH_H + 0.6)), Vector((x1, y1, GH_H + 0.6)), "stone")
    p.quad(Vector((x0 - c, y0, GH_H + 0.6)), Vector((x0, y0, GH_H + 0.6)),
           Vector((x0, y1, GH_H + 0.6)), Vector((x0 - c, y1, GH_H + 0.6)), "stone")
    ATT = GH_H + 2.0
    ring_walls(p, x0, y0, x1, y1, GH_H + 0.6, ATT, ["gh_plain"] * 4, ["gh_plain"] * 5,
               ["gh_plain"] * 4, ["gh_plain"] * 5, sub=(0, 0.55, 1, 0.75))
    ring_walls(p, x0 - 0.15, y0 - 0.15, x1 + 0.15, y1 + 0.15, ATT, ATT + 0.3,
               ["stone"] * 4, ["stone"] * 5, ["stone"] * 4, ["stone"] * 5)
    p.quad(Vector((x0 - 0.15, y0 - 0.15, ATT + 0.3)), Vector((x1 + 0.15, y0 - 0.15, ATT + 0.3)),
           Vector((x1 + 0.15, y1 + 0.15, ATT + 0.3)), Vector((x0 - 0.15, y1 + 0.15, ATT + 0.3)), "gh_roof")
    # clock tower
    t, tz0, tz1 = 2.5, ATT + 0.3, ATT + 6.3
    ring_walls(p, -t, -t, t, t, tz0, tz1, ["gh_plain"], ["gh_plain"], ["gh_plain"], ["gh_plain"], sub=(0, 0.52, 1, 1))
    cz, cs = tz0 + 3.6, 1.6
    for out, pts in (((0, -1, 0), [(-cs, -t - 0.06, cz - cs), (cs, -t - 0.06, cz - cs), (cs, -t - 0.06, cz + cs), (-cs, -t - 0.06, cz + cs)]),
                     ((0, 1, 0), [(cs, t + 0.06, cz - cs), (-cs, t + 0.06, cz - cs), (-cs, t + 0.06, cz + cs), (cs, t + 0.06, cz + cs)]),
                     ((1, 0, 0), [(t + 0.06, -cs, cz - cs), (t + 0.06, cs, cz - cs), (t + 0.06, cs, cz + cs), (t + 0.06, -cs, cz + cs)]),
                     ((-1, 0, 0), [(-t - 0.06, cs, cz - cs), (-t - 0.06, -cs, cz - cs), (-t - 0.06, -cs, cz + cs), (-t - 0.06, cs, cz + cs)])):
        face_out(p, pts, "clock", out)
    tc = t + 0.3
    ring_walls(p, -tc, -tc, tc, tc, tz1, tz1 + 0.5, ["gh_cornice"], ["gh_cornice"], ["gh_cornice"], ["gh_cornice"])
    top = Vector((0, 0, tz1 + 3.6))
    corners = [Vector((-tc, -tc, tz1 + 0.5)), Vector((tc, -tc, tz1 + 0.5)), Vector((tc, tc, tz1 + 0.5)), Vector((-tc, tc, tz1 + 0.5))]
    for i in range(4):
        tri(p, [corners[i], corners[(i + 1) % 4], top], "gh_roof")
    beam(p, top - UP * 0.2, top + UP * 1.1, 0.12, "crane_dark")
    return p


# =================================================================== flood wall
def floodwall(name, street_tile):
    p = new(name)
    box(p, (-2, -0.4, 0), (2, 0.4, 3), {"-y": street_tile, "+y": "wall", "+x": "wall_top", "-x": "wall_top", "+z": "wall_top"})
    return p


def floodwall_post():
    p = new("floodwall_post")
    box(p, (-0.45, -0.5, 0), (0.45, 0.5, 3.4), "wall", ("-y", "+y", "+x", "-x"))
    box(p, (-0.55, -0.6, 3.4), (0.55, 0.6, 3.6), "wall_top")
    return p


def gate_leaf(name, length):
    p = new(name)
    n = int(length // 4)
    facade(p, (-length / 2, -0.08), (length / 2, -0.08), 0.05, 3.0, ["gate"] * n)
    facade(p, (length / 2, 0.08), (-length / 2, 0.08), 0.05, 3.0, ["gate"] * n)
    box(p, (-length / 2, -0.08, 3.0), (length / 2, 0.08, 3.1), "crane_dark", ("-y", "+y", "+z", "+x", "-x"))
    for x in (-length / 2, length / 2):
        box(p, (x - 0.06, -0.08, 0.05), (x + 0.06, 0.08, 3.0), "crane_dark", ("+x", "-x"))
    return p


# =================================================================== crane
def crane_portal():
    p = new("crane_portal")
    for sx in (-3, 3):
        for sy in (-3, 3):
            beam(p, (sx, sy, 0.8), (sx * 0.85, sy * 0.85, 7.5), 0.7, "crane_paint")
            box(p, (sx - 1.3, sy - 0.35, 0.15), (sx + 1.3, sy + 0.35, 0.8), "crane_dark")
            for wx in (-0.75, 0.75):
                for wy in (-0.36, 0.36):
                    face_out(p, [(sx + wx - 0.4, sy + wy, 0.0), (sx + wx + 0.4, sy + wy, 0.0),
                                 (sx + wx + 0.4, sy + wy, 0.8), (sx + wx - 0.4, sy + wy, 0.8)], "wheel", (0, wy, 0))
        # cross bracing on the ends (X-shaped, between the legs)
        beam(p, (sx * 0.98, -2.9, 1.5), (sx * 0.88, 2.6, 7.0), 0.3, "crane_paint")
        beam(p, (sx * 0.98, 2.9, 1.5), (sx * 0.88, -2.6, 7.0), 0.3, "crane_paint")
    for sy in (-3, 3):
        beam(p, (-2.6, sy * 0.88, 6.6), (2.6, sy * 0.88, 6.6), 0.45, "crane_paint")
    box(p, (-3.3, -3.3, 7.5), (3.3, 3.3, 8.4), {"-y": "crane_paint", "+y": "crane_paint", "+x": "crane_paint", "-x": "crane_paint", "+z": "crane_rust", "-z": "crane_paint"},
        ("-y", "+y", "+x", "-x", "+z", "-z"))
    p.loft([ring((0, 0, 8.4), 2.0, 2.0, 12), ring((0, 0, 9.0), 2.0, 2.0, 12)], "crane_dark", cap_top="crane_dark")
    return p


def crane_top():
    p = new("crane_top")
    p.origin = Vector((0, 0, 9.0))
    # machinery house behind the pivot, counterweight at the back
    box(p, (-2.0, -1.0, 0), (2.0, 4.0, 3.5), {"-y": "crane_paint", "+y": "crane_paint", "+x": "crane_cab", "-x": "crane_cab", "+z": "crane_rust"})
    box(p, (-1.6, 4.0, 0.4), (1.6, 5.6, 3.0), "crane_dark")
    # driver's cab out front, to one side, so he can see the hook
    box(p, (0.7, -2.6, 0.6), (2.4, -0.9, 3.0), "crane_cab", ("-y", "+x", "-x"))
    box(p, (0.6, -2.7, 3.0), (2.5, -0.8, 3.25), "crane_rust")
    # A-frame and jib
    apex = Vector((0, 1.2, 8.0))
    for sx in (-1.6, 1.6):
        beam(p, (sx, 2.8, 3.5), apex, 0.35, "crane_paint")
        beam(p, (sx * 0.8, -0.6, 3.5), apex, 0.3, "crane_paint")
    tip = Vector((0, -19.0, 13.5))
    beam(p, (0, -0.8, 2.6), tip, 1.0, "crane_truss", h=0.9)
    beam(p, apex, tip + Vector((0, 0.6, 0.4)), 0.12, "crane_dark")      # tie rope
    beam(p, apex, (0, 5.0, 3.0), 0.12, "crane_dark")
    beam(p, tip, tip - UP * 9.0, 0.06, "crane_dark", ends=False)          # hoist rope
    box(p, (-0.35, -19.35, tip.z - 10.0), (0.35, -18.65, tip.z - 9.0), "crane_rust", ("-y", "+y", "+x", "-x", "+z", "-z"))
    box(p, (-0.6, -19.6, 12.9), (0.6, -18.4, 13.6), "crane_dark", ("-y", "+y", "+x", "-x", "+z", "-z"))
    return p


# =================================================================== power station
PS_X, PS_Y, PS_H, PS_EAVE, PS_RIDGE = 12.0, 14.0, 16.0, 17.0, 22.0


def power_station():
    p = new("power_station")
    x0, x1, y0, y1 = -PS_X, PS_X, -PS_Y, PS_Y
    ring_walls(p, x0, y0, x1, y1, 0, 8,
               ["ps_win", "ps_win", "ps_door", "ps_door", "ps_win", "ps_win"],
               ["ps_win"] * 5 + ["ps_door", "ps_win"],
               ["ps_win", "ps_win", "ps_win", "ps_door", "ps_win", "ps_win"],
               ["ps_win"] * 7)
    ring_walls(p, x0, y0, x1, y1, 8, PS_H, ["ps_win"] * 6, ["ps_win"] * 7, ["ps_win"] * 6, ["ps_win"] * 7)
    ring_walls(p, x0, y0, x1, y1, PS_H, PS_EAVE, ["ps_cornice"] * 6, ["ps_cornice"] * 7, ["ps_cornice"] * 6, ["ps_cornice"] * 7)
    # gables front and back
    tri(p, [(x0, y0, PS_EAVE), (x1, y0, PS_EAVE), (0, y0, PS_RIDGE)], "brick", (0, 0, 1, 1))
    tri(p, [(x1, y1, PS_EAVE), (x0, y1, PS_EAVE), (0, y1, PS_RIDGE)], "brick", (0, 0, 1, 1))
    # round vent in each gable
    for y, out in ((y0 - 0.05, -1), (y1 + 0.05, 1)):
        face_out(p, [(-1.2, y, 18.2), (1.2, y, 18.2), (1.2, y, 20.0), (-1.2, y, 20.0)], "glass", (0, out, 0))
    # roof, ridge along Y, slight overhang
    ov = 0.4
    for k in range(7):
        ya = y0 - ov + (y1 - y0 + 2 * ov) * k / 7
        yb = y0 - ov + (y1 - y0 + 2 * ov) * (k + 1) / 7
        for j in range(3):
            xa = x0 - ov + (PS_X + ov) * j / 3
            xb = x0 - ov + (PS_X + ov) * (j + 1) / 3
            za = PS_EAVE - 0.2 + (PS_RIDGE - PS_EAVE + 0.2) * j / 3
            zb = PS_EAVE - 0.2 + (PS_RIDGE - PS_EAVE + 0.2) * (j + 1) / 3
            p.quad(Vector((xa, yb, za)), Vector((xa, ya, za)), Vector((xb, ya, zb)), Vector((xb, yb, zb)), "ps_roof")
            p.quad(Vector((-xa, ya, za)), Vector((-xa, yb, za)), Vector((-xb, yb, zb)), Vector((-xb, ya, zb)), "ps_roof")
    # glazed roof monitor along the ridge
    ring_walls(p, -2.5, -10, 2.5, 10, 20.6, 22.8, ["glass"] * 2, ["glass"] * 6, ["glass"] * 2, ["glass"] * 6)
    p.quad(Vector((-2.8, -10.3, 22.8)), Vector((2.8, -10.3, 22.8)), Vector((2.8, 10.3, 22.8)), Vector((-2.8, 10.3, 22.8)), "ps_roof")
    return p


def chimney():
    p = new("chimney")
    ring_walls(p, -3, -3, 3, 3, 0, 4.5, ["brick"] * 2, ["brick"] * 2, ["brick"] * 2, ["brick"] * 2)
    ring_walls(p, -3.25, -3.25, 3.25, 3.25, 4.5, 5.3, ["ps_cornice"] * 2, ["ps_cornice"] * 2, ["ps_cornice"] * 2, ["ps_cornice"] * 2)
    p.quad(Vector((-3.25, -3.25, 5.3)), Vector((3.25, -3.25, 5.3)), Vector((3.25, 3.25, 5.3)), Vector((-3.25, 3.25, 5.3)), "stone")
    n = 12
    rings = []
    for k in range(12):
        z = 5.3 + (49.0 - 5.3) * k / 11
        r = 2.6 - 1.0 * k / 11
        rings.append(ring((0, 0, z), r, r, n, phase=math.pi / n))
    for k in range(len(rings) - 1):
        p.loft([rings[k], rings[k + 1]], "brick", u_repeat=4)
    crown = [ring((0, 0, 49.0), 1.6, 1.6, n, phase=math.pi / n), ring((0, 0, 49.6), 1.95, 1.95, n, phase=math.pi / n),
             ring((0, 0, 50.4), 1.95, 1.95, n, phase=math.pi / n)]
    p.loft(crown, "soot", u_repeat=4)
    inner = ring((0, 0, 50.4), 1.4, 1.4, n, phase=math.pi / n)
    p.loft([crown[-1], inner], "soot", u_repeat=4)
    p.loft([inner, ring((0, 0, 48.0), 1.4, 1.4, n, phase=math.pi / n)], "crane_dark", u_repeat=4, cap_top=None)
    return p


def build():
    parts = [warehouse(i) for i in range(1, 5)]
    parts += [gatehouse(), floodwall("floodwall", "wall"), floodwall("floodwall_graf_a", "wall_graf_a"),
              floodwall("floodwall_graf_b", "wall_graf_b"), floodwall_post(),
              gate_leaf("floodwall_gate_8m", 8.0), gate_leaf("floodwall_gate_4m", 4.0),
              crane_portal(), crane_top(), power_station(), chimney()]
    return parts


if __name__ == "__main__":
    reset_scene()
    mat = atlas_material("harbor_atlas", os.path.join(ROOT, "models", "env", "harbor_atlas.png"))
    export(build(), mat, os.path.join(ROOT, "models", "env", "harbor.glb"))
