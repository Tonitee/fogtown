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

Batch 2 (river + old town):
  freighter             60 x 11 m rusted cargo ship; origin on the waterline
                        at mid-ship, deck at 4.5 m, bow toward -Y
  ferry                 22 x 7 m island ferry (catamaran), origin on the waterline
  pier                  5 x 16 m timber pier, deck at 0, piles down to -3 m
  market                40 x 32 m old market: two-storey wings round a
                        26 x 18 m courtyard, walk-in arches mid-front and
                        mid-sides, corner towers with slate mansards
  colonial_a / _b / _c  8 x 10 m old town houses: two storeys, three storeys,
                        two storeys with a tiled front; tinted per house
  town_hall             24 x 14 m old town hall with the police post door
  church                hilltop church, 16 m front with two bell towers

Quay furniture (from Antonio's Cais reference photo):
  quay_rail             4 m of low pipe railing: posts at each end, two
                        galvanised rails (0.5 and 1.0 m), along X
  quay_lamp             8 m street lamp: plain pole, arm reaching out to -Y,
                        flat lantern head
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
        if tile is None:
            continue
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
    p.box(lo, hi, tile if isinstance(tile, dict) else {s: tile for s in sides})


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


# =================================================================== batch 2 helpers
class Wall:
    """A vertical wall plane: starts at a (x, y), runs along unit `d`, faces
    outward to the right of d. Local coords (u along the wall, z up)."""

    def __init__(self, p, a, b):
        self.p = p
        self.a = Vector((a[0], a[1], 0))
        self.b = Vector((b[0], b[1], 0))
        self.len = (self.b - self.a).length
        self.d = (self.b - self.a).normalized()
        self.n = Vector((self.d.y, -self.d.x, 0))

    def w(self, u, z, off=0.0):
        return self.a + self.d * u + UP * z + self.n * off

    def piece(self, pts_uz, tile, box_uz, off=0.0):
        """Polygon given in (u, z), ccw seen from outside; UVs map box_uz
        (u0, z0, u1, z1) onto the whole tile."""
        u0, v0, u1, v1 = self.p.rect(tile)
        bu0, bz0, bu1, bz1 = box_uz
        uvs = [(u0 + (u1 - u0) * (u - bu0) / (bu1 - bu0), v0 + (v1 - v0) * (z - bz0) / (bz1 - bz0)) for u, z in pts_uz]
        self.p.face([self.w(u, z, off) for u, z in pts_uz], uvs)

    def bays(self, z0, z1, tiles, u0=0.0, u1=None, sub=None):
        u1 = self.len if u1 is None else u1
        n = len(tiles)
        for k, t in enumerate(tiles):
            if t is None:
                continue
            ua = u0 + (u1 - u0) * k / n
            ub = u0 + (u1 - u0) * (k + 1) / n
            self.p.quad(self.w(ua, z0), self.w(ub, z0), self.w(ub, z1), self.w(ua, z1), t, sub=sub)

    def arch_bay(self, ua, ub, z0, z1, tile, half, spring, segs=8):
        """Bay ua..ub with an arched opening (half-width `half`, centred)."""
        c = (ua + ub) / 2
        box_ = (ua, z0, ub, z1)
        self.piece([(ua, z0), (c - half, z0), (c - half, spring), (ua, spring)], tile, box_)
        self.piece([(c + half, z0), (ub, z0), (ub, spring), (c + half, spring)], tile, box_)
        self.piece([(ua, spring), (c - half, spring), (c - half, z1), (ua, z1)], tile, box_)
        self.piece([(c + half, spring), (ub, spring), (ub, z1), (c + half, z1)], tile, box_)
        pts = [(c - math.cos(math.pi * i / segs) * half, spring + math.sin(math.pi * i / segs) * half) for i in range(segs + 1)]
        for i in range(segs):
            (au, az), (bu, bz) = pts[i], pts[i + 1]
            self.piece([(au, az), (bu, bz), (bu, z1), (au, z1)], tile, box_)
        for i in range(segs):   # stone arch ring
            (au, az), (bu, bz) = pts[i], pts[i + 1]
            ka = Vector((au - c, az - spring, 0)).normalized() * 0.4
            kb = Vector((bu - c, bz - spring, 0)).normalized() * 0.4
            self.piece([(au, az), (bu, bz), (bu + kb.x, bz + kb.y), (au + ka.x, az + ka.y)], "stone", (au, az, bu + 0.1, az + 0.5), off=0.05)
        return pts


def passage(p, wall, uc, half, spring, depth, tile, segs=8):
    """Arched tunnel through a wall: from `wall` inward for `depth` metres."""
    inward = -wall.n
    pts = [(uc - math.cos(math.pi * i / segs) * half, spring + math.sin(math.pi * i / segs) * half) for i in range(segs + 1)]
    def W(u, z, t):
        return wall.w(u, z) + inward * t
    steps = max(1, round(depth / 4))
    for k in range(steps):
        ta, tb = depth * k / steps, depth * (k + 1) / steps
        face_out(p, [W(uc - half, 0, ta), W(uc - half, 0, tb), W(uc - half, spring, tb), W(uc - half, spring, ta)], tile, wall.d)
        face_out(p, [W(uc + half, 0, tb), W(uc + half, 0, ta), W(uc + half, spring, ta), W(uc + half, spring, tb)], tile, -wall.d)
        for i in range(segs):
            (au, az), (bu, bz) = pts[i], pts[i + 1]
            mid_u, mid_z = (au + bu) / 2, (az + bz) / 2
            toward = wall.d * (uc - mid_u) + UP * (spring - mid_z)
            face_out(p, [W(au, az, ta), W(au, az, tb), W(bu, bz, tb), W(bu, bz, ta)], tile, toward)


def gable_roof(p, x0, x1, y0, y1, z_eave, z_ridge, tile, ov=0.4, along_x=True, seg=4.0):
    """Pitched roof, ridge along X (or Y), split into `seg` m strips."""
    if along_x:
        n = max(1, round((x1 - x0 + 2 * ov) / seg))
        ym = (y0 + y1) / 2
        for k in range(n):
            xa = x0 - ov + (x1 - x0 + 2 * ov) * k / n
            xb = x0 - ov + (x1 - x0 + 2 * ov) * (k + 1) / n
            p.quad(Vector((xa, y0 - ov, z_eave - 0.2)), Vector((xb, y0 - ov, z_eave - 0.2)), Vector((xb, ym, z_ridge)), Vector((xa, ym, z_ridge)), tile)
            p.quad(Vector((xb, y1 + ov, z_eave - 0.2)), Vector((xa, y1 + ov, z_eave - 0.2)), Vector((xa, ym, z_ridge)), Vector((xb, ym, z_ridge)), tile)
        tri(p, [(x1, y0, z_eave), (x1, y1, z_eave), (x1, ym, z_ridge)], "col_win", (0.05, 0.85, 0.95, 0.97))
        tri(p, [(x0, y1, z_eave), (x0, y0, z_eave), (x0, ym, z_ridge)], "col_win", (0.05, 0.85, 0.95, 0.97))
    else:
        n = max(1, round((y1 - y0 + 2 * ov) / seg))
        xm = (x0 + x1) / 2
        for k in range(n):
            ya = y0 - ov + (y1 - y0 + 2 * ov) * k / n
            yb = y0 - ov + (y1 - y0 + 2 * ov) * (k + 1) / n
            p.quad(Vector((x0 - ov, yb, z_eave - 0.2)), Vector((x0 - ov, ya, z_eave - 0.2)), Vector((xm, ya, z_ridge)), Vector((xm, yb, z_ridge)), tile)
            p.quad(Vector((x1 + ov, ya, z_eave - 0.2)), Vector((x1 + ov, yb, z_eave - 0.2)), Vector((xm, yb, z_ridge)), Vector((xm, ya, z_ridge)), tile)


def pyramid(p, cx, cy, half, z0, z1, tile):
    top = Vector((cx, cy, z1))
    c = [Vector((cx - half, cy - half, z0)), Vector((cx + half, cy - half, z0)),
         Vector((cx + half, cy + half, z0)), Vector((cx - half, cy + half, z0))]
    for i in range(4):
        tri(p, [c[i], c[(i + 1) % 4], top], tile)


def flat(p, x0, y0, x1, y1, z, tile, seg=4.0):
    nx = max(1, round((x1 - x0) / seg)); ny = max(1, round((y1 - y0) / seg))
    for i in range(nx):
        for j in range(ny):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            ya, yb = y0 + (y1 - y0) * j / ny, y0 + (y1 - y0) * (j + 1) / ny
            p.quad(Vector((xa, ya, z)), Vector((xb, ya, z)), Vector((xb, yb, z)), Vector((xa, yb, z)), tile)


# =================================================================== freighter
def hull_halfwidth(y):
    if y > -16:
        return 5.5 if y < 27 else 5.5 - (y - 27) * 0.35        # slight tuck at the stern
    t = (-16 - y) / 14.5                                       # bow: 0 at y=-16, 1 at the stem
    return max(0.05, 5.5 * (1 - t ** 1.6))


def freighter():
    p = new("freighter")
    ys = [-30.5, -29, -27, -25, -22, -19, -16] + [-12 + 4 * k for k in range(10)] + [30.0]
    DECK, KEEL = 4.5, -2.5
    for i in range(len(ys) - 1):
        ya, yb = ys[i], ys[i + 1]
        wa, wb = hull_halfwidth(ya), hull_halfwidth(yb)
        ka, kb = wa * 0.85, wb * 0.85
        # sides (+x and -x), bulwark 1 m above the deck, deck
        face_out(p, [(ka, ya, KEEL), (kb, yb, KEEL), (wb, yb, DECK + 1.0), (wa, ya, DECK + 1.0)], "hull", (1, 0, 0))
        face_out(p, [(-kb, yb, KEEL), (-ka, ya, KEEL), (-wa, ya, DECK + 1.0), (-wb, yb, DECK + 1.0)], "hull", (-1, 0, 0))
        face_out(p, [(-wa + 0.2, ya, DECK), (-wb + 0.2, yb, DECK), (-wb + 0.2, yb, DECK + 1.0), (-wa + 0.2, ya, DECK + 1.0)], "deck", (1, 0, 0))
        face_out(p, [(wb - 0.2, yb, DECK), (wa - 0.2, ya, DECK), (wa - 0.2, ya, DECK + 1.0), (wb - 0.2, yb, DECK + 1.0)], "deck", (-1, 0, 0))
        for sx0, sx1 in ((-1, 0), (0, 1)):
            face_out(p, [(wa * sx0, ya, DECK), (wa * sx1, ya, DECK), (wb * sx1, yb, DECK), (wb * sx0, yb, DECK)], "deck", (0, 0, 1))
    # transom (stern)
    w = hull_halfwidth(30.0)
    face_out(p, [(-w, 30, DECK + 1.0), (w, 30, DECK + 1.0), (w * 0.85, 30, KEEL), (-w * 0.85, 30, KEEL)], "hull", (0, 1, 0))
    # hatch covers
    for yc in (-19.5, -10.5, -1.5, 7.5):
        box(p, (-3.6, yc - 3.5, DECK), (3.6, yc + 3.5, DECK + 1.3), "hatch")
    # derrick posts and booms between the hatches
    for yc in (-15.0, -6.0, 3.0):
        for sx in (-1.2, 1.2):
            beam(p, (sx, yc, DECK), (sx, yc, DECK + 9.0), 0.45, "ferry_top")
        beam(p, (-1.2, yc, DECK + 8.0), (1.2, yc, DECK + 8.0), 0.3, "ferry_top")
        beam(p, (0, yc, DECK + 1.5), (0, yc - 6.5, DECK + 7.5), 0.25, "crane_dark")
        beam(p, (-1.2, yc, DECK + 9.0), (0, yc - 6.5, DECK + 7.5), 0.06, "crane_dark", ends=False)
    beam(p, (0, -25.5, DECK + 1.0), (0, -25.5, DECK + 11.0), 0.35, "ferry_top")     # foremast
    box(p, (-1.6, -28.0, DECK), (1.6, -24.0, DECK + 1.6), "deck")                      # forecastle locker
    # bridge house aft
    box(p, (-4.6, 18.5, DECK), (4.6, 27.5, DECK + 4.0), {"-y": "bridge_wall", "+y": "bridge_wall", "+x": "bridge_wall", "-x": "bridge_wall", "+z": "deck"})
    box(p, (-4.0, 19.0, DECK + 4.0), (4.0, 26.5, DECK + 7.0), {"-y": "bridge_win", "+y": "bridge_wall", "+x": "bridge_wall", "-x": "bridge_wall", "+z": "deck"})
    box(p, (-3.2, 19.3, DECK + 7.0), (3.2, 24.0, DECK + 9.6), {"-y": "bridge_win", "+y": "bridge_wall", "+x": "bridge_win", "-x": "bridge_win", "+z": "deck"})
    box(p, (-5.6, 19.3, DECK + 7.0), (5.6, 21.0, DECK + 7.25), "deck", ("-y", "+y", "+x", "-x", "+z", "-z"))   # bridge wings
    box(p, (-1.3, 23.0, DECK + 7.0), (1.3, 26.2, DECK + 12.5), {"-y": "funnel", "+y": "funnel", "+x": "funnel", "-x": "funnel", "+z": "crane_dark"})
    beam(p, (0, 21.5, DECK + 9.6), (0, 21.5, DECK + 13.5), 0.15, "crane_dark")           # radar mast
    box(p, (-0.9, 21.3, DECK + 13.0), (0.9, 21.7, DECK + 13.2), "crane_dark", ("-y", "+y", "+x", "-x", "+z", "-z"))
    # lifeboat on davits, port side
    box(p, (-5.4, 22.0, DECK + 4.5), (-4.4, 26.0, DECK + 5.4), {"-y": "funnel", "+y": "funnel", "+x": "ferry_top", "-x": "ferry_top", "+z": "ferry_top"})
    return p


# =================================================================== ferry + pier
def ferry():
    p = new("ferry")
    for sx in (-2.6, 2.6):
        x0, x1 = sx - 0.9, sx + 0.9
        box(p, (x0, -9.0, -0.8), (x1, 11.0, 1.3), {"+y": "ferry_side", "+x": "ferry_side", "-x": "ferry_side"})
        # pointed bow
        tip = Vector((sx, -11.5, 1.3)); tipb = Vector((sx, -10.5, -0.8))
        face_out(p, [(x0, -9.0, -0.8), tipb, tip, (x0, -9.0, 1.3)], "ferry_side", (-1, -0.5, 0))
        face_out(p, [tipb, (x1, -9.0, -0.8), (x1, -9.0, 1.3), tip], "ferry_side", (1, -0.5, 0))
        tri(p, [(x1, -9.0, 1.3), (x0, -9.0, 1.3), tip], "ferry_top")
    box(p, (-3.6, -9.0, 1.3), (3.6, 11.0, 1.7), "ferry_top", ("-y", "+y", "+x", "-x", "+z", "-z"))
    box(p, (-3.2, -6.5, 1.7), (3.2, 8.5, 4.3), {"-y": "ferry_side", "+y": "ferry_side", "+x": "ferry_side", "-x": "ferry_side", "+z": "ferry_top"})
    box(p, (-1.7, -6.0, 4.3), (1.7, -2.0, 6.0), {"-y": "bridge_win", "+y": "bridge_wall", "+x": "bridge_win", "-x": "bridge_win", "+z": "ferry_top"})
    beam(p, (0, -3.0, 6.0), (0, -3.0, 7.5), 0.1, "crane_dark")
    return p


def pier():
    p = new("pier")
    flat(p, -2.5, -8, 2.5, 8, 0.0, "planks", seg=2.5)
    for sx in (-2.5, 2.5):
        face_out(p, [(sx, -8, -0.4), (sx, 8, -0.4), (sx, 8, 0.0), (sx, -8, 0.0)], "planks", (sx, 0, 0))
    face_out(p, [(-2.5, -8, -0.4), (2.5, -8, -0.4), (2.5, -8, 0), (-2.5, -8, 0)], "planks", (0, -1, 0))
    for y in range(-7, 9, 4):
        for sx in (-2.2, 2.2):
            beam(p, (sx, y, -3.0), (sx, y, 0.9 if y == -7 else -0.4), 0.35, "pile")
    for y in (-4, 4):
        beam(p, (2.25, y, 0.0), (2.25, y, 0.5), 0.3, "crane_dark")
    return p


# =================================================================== market
MK_X, MK_Y, MK_CX, MK_CY, MK_H = 20.0, 16.0, 13.0, 9.0, 8.0
TW = 6.0          # corner towers are 6 x 6 m


def market():
    p = new("market")
    X, Y, H = MK_X, MK_Y, MK_H
    half, spring = 1.6, 3.6
    # outer walls between the towers: 7 bays front/back (door in the middle), 5 on the sides
    for a, b, nb in (((-X + TW, -Y), (X - TW, -Y), 7), ((X - TW, Y), (-X + TW, Y), 7),
                     ((X, -Y + TW), (X, Y - TW), 5), ((-X, Y - TW), (-X, -Y + TW), 5)):
        w = Wall(p, a, b)
        bw = w.len / nb
        mid = nb // 2
        for k in range(nb):
            if k == mid:
                w.arch_bay(k * bw, (k + 1) * bw, 0, H, "mk_door", half, spring)
            else:
                w.bays(0, H, ["mk_arch"], k * bw, (k + 1) * bw)
        # market sign over the entrance
        uc = (mid + 0.5) * bw
        w.piece([(uc - 1.6, 5.65), (uc + 1.6, 5.65), (uc + 1.6, 6.45), (uc - 1.6, 6.45)], "sign_market", (uc - 1.6, 5.65, uc + 1.6, 6.45), off=0.06)
        depth = (X - MK_CX) if abs(a[0] - b[0]) < 1e-6 else (Y - MK_CY)
        passage(p, w, uc, half, spring, depth, "gh_pass")
        # cornice on top
        w.bays(H, H + 0.6, ["gh_cornice"] * (nb * 1))
    # courtyard walls, seen from the courtyard (outside = toward the centre)
    for a, b, nb in (((MK_CX, -MK_CY), (-MK_CX, -MK_CY), 7), ((-MK_CX, MK_CY), (MK_CX, MK_CY), 7),
                     ((-MK_CX, -MK_CY), (-MK_CX, MK_CY), 5), ((MK_CX, MK_CY), (MK_CX, -MK_CY), 5)):
        w = Wall(p, a, b)
        bw = w.len / nb
        mid = nb // 2
        for k in range(nb):
            if k == mid:
                w.arch_bay(k * bw, (k + 1) * bw, 0, H, "mk_arch", half, spring)
                continue
            w.bays(0, 4.0, ["mk_inner"], k * bw, (k + 1) * bw)
            w.bays(4.0, H, ["mk_arch"], k * bw, (k + 1) * bw, sub=(0, 0.5, 1, 1))
        w.bays(H, H + 0.6, ["gh_cornice"] * nb)
    # wing roofs (flat, behind the cornice) between outer and courtyard walls
    for (x0, y0, x1, y1) in ((-X, -Y, X, -MK_CY), (-X, MK_CY, X, Y), (-X, -MK_CY, -MK_CX, MK_CY), (MK_CX, -MK_CY, X, MK_CY)):
        flat(p, x0, y0, x1, y1, H + 0.6, "ps_roof")
    # corner towers: 12 m, slate mansard to 15.5 m
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, x1 = sorted((sx * X, sx * (X - TW)))
            y0, y1 = sorted((sy * Y, sy * (Y - TW)))
            ring_walls(p, x0, y0, x1, y1, 0, 8, ["mk_tower"], ["mk_tower"], ["mk_tower"], ["mk_tower"])
            ring_walls(p, x0, y0, x1, y1, 8, 11.4, ["mk_tower"], ["mk_tower"], ["mk_tower"], ["mk_tower"], sub=(0, 0.52, 1, 0.95))
            ring_walls(p, x0 - 0.3, y0 - 0.3, x1 + 0.3, y1 + 0.3, 11.4, 12.0, ["gh_cornice"], ["gh_cornice"], ["gh_cornice"], ["gh_cornice"])
            flat(p, x0 - 0.3, y0 - 0.3, x1 + 0.3, y1 + 0.3, 12.0, "mansard", seg=6.6)
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            # mansard: steep lower slope then a low pyramid
            lo = [Vector((x0 - 0.1, y0 - 0.1, 12.0)), Vector((x1 + 0.1, y0 - 0.1, 12.0)), Vector((x1 + 0.1, y1 + 0.1, 12.0)), Vector((x0 - 0.1, y1 + 0.1, 12.0))]
            hi = [Vector((cx + (v.x - cx) * 0.7, cy + (v.y - cy) * 0.7, 14.6)) for v in lo]
            for i in range(4):
                j = (i + 1) % 4
                p.quad(lo[i], lo[j], hi[j], hi[i], "mansard")
            pyramid(p, cx, cy, (x1 - x0 + 0.2) * 0.35, 14.6, 15.6, "mansard")
            beam(p, (cx, cy, 15.4), (cx, cy, 16.6), 0.12, "crane_dark")
    return p


# =================================================================== old town
def colonial(name, floors, upper_tile, ground=("col_shop", "col_shop_b")):
    p = new(name)
    x0, x1, y0, y1 = -4.0, 4.0, -5.0, 5.0
    fh = 4.0
    H = fh * floors
    w = Wall(p, (x0, y0), (x1, y0))
    w.bays(0, fh, list(ground))
    for f in range(1, floors):
        w.bays(fh * f, fh * (f + 1), [upper_tile, upper_tile])
    w.bays(H, H + 0.5, ["col_cornice", "col_cornice"])
    back = Wall(p, (x1, y1), (x0, y1))
    back.bays(0, fh, ["col_shop_b", "col_win"], sub=None)
    for f in range(1, floors):
        back.bays(fh * f, fh * (f + 1), ["col_win", "col_win"])
    back.bays(H, H + 0.5, ["col_cornice", "col_cornice"])
    # party walls (plain, they're hidden in a row; shown at the row ends)
    for a, b in (((x1, y0), (x1, y1)), ((x0, y1), (x0, y0))):
        sw = Wall(p, a, b)
        for f in range(floors):
            sw.bays(fh * f, fh * (f + 1), ["col_win"] * 2, sub=(0.0, 0.02, 0.3, 0.2))
        sw.bays(H, H + 0.5, ["col_cornice", "col_cornice"])
    gable_roof(p, x0, x1, y0, y1, H + 0.5, H + 3.0, "tile_roof", ov=0.35, along_x=True)
    return p


def town_hall():
    p = new("town_hall")
    x0, x1, y0, y1 = -12.0, 12.0, -7.0, 7.0
    front = Wall(p, (x0, y0), (x1, y0))
    front.bays(0, 8, ["gh_win", "gh_win", None, None, "gh_win", "gh_win"])
    front.bays(0, 8, ["wh_end", "wh_end"], -4.0 - x0, 4.0 - x0)
    front.piece([(10.2, 5.7), (13.8, 5.7), (13.8, 6.6), (10.2, 6.6)], "police", (10.2, 5.7, 13.8, 6.6), off=0.07)
    ring_walls(p, x0, y0, x1, y1, 0, 8, [None] * 6, ["gh_plain", "gh_win", "gh_plain"], ["gh_win"] * 6, ["gh_plain", "gh_win", "gh_plain"])
    c = 0.35
    ring_walls(p, x0 - c, y0 - c, x1 + c, y1 + c, 8, 8.6, ["gh_cornice"] * 6, ["gh_cornice"] * 3, ["gh_cornice"] * 6, ["gh_cornice"] * 3)
    ring_walls(p, x0, y0, x1, y1, 8.6, 10.4, ["gh_plain"] * 6, ["gh_plain"] * 3, ["gh_plain"] * 6, ["gh_plain"] * 3, sub=(0, 0.55, 1, 0.75))
    ring_walls(p, x0 - 0.15, y0 - 0.15, x1 + 0.15, y1 + 0.15, 10.4, 10.7, ["stone"] * 6, ["stone"] * 3, ["stone"] * 6, ["stone"] * 3)
    flat(p, x0 - 0.15, y0 - 0.15, x1 + 0.15, y1 + 0.15, 10.7, "gh_roof", seg=6)
    # pediment over the middle, flag pole
    tri(p, [(-6.5, y0 - 0.2, 10.7), (6.5, y0 - 0.2, 10.7), (0, y0 - 0.2, 13.2)], "gh_plain", (0.05, 0.6, 0.95, 0.72))
    face_out(p, [(-6.7, y0 - 0.25, 10.55), (6.7, y0 - 0.25, 10.55), (6.7, y0 - 0.25, 10.75), (-6.7, y0 - 0.25, 10.75)], "stone", (0, -1, 0))
    beam(p, (0, y0 + 0.5, 10.7), (0, y0 + 0.5, 15.5), 0.1, "crane_dark")
    # steps up to the door
    for k in range(3):
        box(p, (-4.0 + k * 0.1, y0 - 1.2 + k * 0.4, k * 0.18), (4.0 - k * 0.1, y0, (k + 1) * 0.18), "stone", ("-y", "+x", "-x", "+z"))
    return p


def church():
    p = new("church")
    # front: towers x -8..-4 and 4..8 (y -2..2), centre x -4..4 at y = -2
    for tx0 in (-8.0, 4.0):
        tx1 = tx0 + 4.0
        ring_walls(p, tx0, -2.0, tx1, 2.0, 0, 8, ["gh_plain"], ["gh_plain"], ["gh_plain"], ["gh_plain"])
        ring_walls(p, tx0, -2.0, tx1, 2.0, 8, 16, ["ch_tower"], ["ch_tower"], ["ch_tower"], ["ch_tower"])
        ring_walls(p, tx0 - 0.25, -2.25, tx1 + 0.25, 2.25, 16, 16.5, ["gh_cornice"], ["gh_cornice"], ["gh_cornice"], ["gh_cornice"])
        flat(p, tx0 - 0.25, -2.25, tx1 + 0.25, 2.25, 16.5, "stone")
        pyramid(p, tx0 + 2.0, 0.0, 1.9, 16.5, 20.0, "azulejo_cap")
        beam(p, (tx0 + 2.0, 0, 19.8), (tx0 + 2.0, 0, 21.0), 0.1, "crane_dark")
        beam(p, (tx0 + 1.6, 0, 20.6), (tx0 + 2.4, 0, 20.6), 0.08, "crane_dark")
    front = Wall(p, (-4.0, -2.0), (4.0, -2.0))
    front.bays(0, 8, ["ch_front"])
    front.bays(8, 10.5, ["gh_plain"], sub=(0, 0.55, 1, 0.75))
    tri(p, [(-4.3, -2.05, 10.5), (4.3, -2.05, 10.5), (0, -2.05, 13.0)], "gh_plain", (0.05, 0.6, 0.95, 0.72))
    face_out(p, [(-4.5, -2.1, 10.3), (4.5, -2.1, 10.3), (4.5, -2.1, 10.55), (-4.5, -2.1, 10.55)], "stone", (0, -1, 0))
    beam(p, (0, -2.1, 13.0), (0, -2.1, 14.4), 0.12, "crane_dark")
    beam(p, (-0.5, -2.1, 13.9), (0.5, -2.1, 13.9), 0.1, "crane_dark")
    # nave behind
    ring_walls(p, -6.0, 2.0, 6.0, 26.0, 0, 8, [], ["wh_win"] * 6, ["wh_plain"] * 3, ["wh_win"] * 6)
    gable_roof(p, -6.0, 6.0, 2.0, 26.0, 8.0, 12.0, "tile_roof", ov=0.4, along_x=False)
    tri(p, [(6.0, 26.0, 8.0), (-6.0, 26.0, 8.0), (0, 26.0, 12.0)], "wh_plain", (0.1, 0.5, 0.9, 0.85))
    face_out(p, [(-4.0, 2.0, 8.0), (4.0, 2.0, 8.0), (4.0, 2.0, 10.5), (-4.0, 2.0, 10.5)], "wh_plain", (0, -1, 0))
    return p


# =================================================================== quay furniture
def quay_rail():
    p = new("quay_rail")
    for x in (-2.0, 2.0):
        beam(p, (x, 0, 0), (x, 0, 1.05), 0.09, "wall_top")
        box(p, (x - 0.1, -0.1, 0), (x + 0.1, 0.1, 0.06), "stone")
    for z in (0.5, 1.0):
        beam(p, (-2.0, 0, z), (2.0, 0, z), 0.07, "wall_top")
    return p


def quay_lamp():
    p = new("quay_lamp")
    box(p, (-0.18, -0.18, 0), (0.18, 0.18, 0.5), "crane_dark")
    beam(p, (0, 0, 0.5), (0, 0, 8.0), 0.14, "crane_dark")
    beam(p, (0, 0, 7.6), (0, -0.9, 8.15), 0.08, "crane_dark")
    beam(p, (0, -0.9, 8.15), (0, -1.5, 8.15), 0.08, "crane_dark")
    # flat lantern head, light glass underneath
    box(p, (-0.35, -2.1, 7.95), (0.35, -1.3, 8.2), "crane_dark", ("-y", "+y", "+x", "-x", "+z"))
    p.quad(Vector((-0.3, -1.35, 7.95)), Vector((0.3, -1.35, 7.95)), Vector((0.3, -2.05, 7.95)), Vector((-0.3, -2.05, 7.95)), "wall_top")
    return p


def build():
    parts = [warehouse(i) for i in range(1, 5)]
    parts += [gatehouse(), floodwall("floodwall", "wall"), floodwall("floodwall_graf_a", "wall_graf_a"),
              floodwall("floodwall_graf_b", "wall_graf_b"), floodwall_post(),
              gate_leaf("floodwall_gate_8m", 8.0), gate_leaf("floodwall_gate_4m", 4.0),
              crane_portal(), crane_top(), power_station(), chimney(),
              freighter(), ferry(), pier(), market(),
              colonial("colonial_a", 2, "col_win"), colonial("colonial_b", 3, "col_win", ("col_shop_b", "col_shop")),
              colonial("colonial_c", 2, "col_azulejo"), town_hall(), church(), quay_rail(), quay_lamp()]
    return parts


if __name__ == "__main__":
    reset_scene()
    mat = atlas_material("harbor_atlas", os.path.join(ROOT, "models", "env", "harbor_atlas.png"))
    export(build(), mat, os.path.join(ROOT, "models", "env", "harbor.glb"))
