"""Builds the sports convertible (a long-nosed two-seat roadster with the
soft top folded down, original design, no real make) and exports
models/env/sports.glb.

    python3 tools/env/build_sports.py <repo_root>

4.3 m long, 1.74 m wide, 1.18 m to the top of the windscreen. Same layout as
the saloon (tools/env/build_car.py) so the game drives it with the same Car
code and the same get-in animations: wheelbase 2.62 m, wheels r 0.32, driver
on +X sitting on a cushion 0.55 m up, door hinge at the front edge. Front of
the car faces -Y in Blender (+Z in Godot). Body panels use the atlas paint
mask, so the game picks the colour per car.

Objects (the game animates the moving ones about their origins):
  car                 body, open cockpit (seats, dash, wheel), windscreen,
                      folded top, bumpers
  door_l / door_r     doors, origin on the front hinge line (+X / -X)
  trunk               boot lid behind the folded top, origin on its hinge
  wheel_fl, wheel_fr,
  wheel_rl, wheel_rr  wire wheels, origin at the hub (l = +X, f = front)
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

try:
    import bpy  # noqa: E402,F401
    from mathutils import Vector  # noqa: E402
except ImportError:
    from glbkit import Vector  # noqa: E402

from layout import SPORTS, SPORTS_SIZE  # noqa: E402
from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402

L = 2.15           # half length
Z_LINE = 0.58      # chrome line
AXLE_Y = 1.31
WHEEL_R = 0.32
WHEEL_Z = 0.32
FLOOR = 0.30
DOOR_Y = (-0.60, 0.60)     # door front (hinge) and rear edge
COCKPIT = (-0.60, 0.95)    # open from the windscreen base back to the bulkhead

# body stations: (y, half width, top z, bottom z). Long low bonnet, the
# wings swell over the wheels, a short tail.
STATIONS = [
    (-L, 0.78, 0.66, 0.34),
    (-L + 0.14, 0.84, 0.74, 0.28),
    (-1.31, 0.87, 0.82, 0.27),
    (DOOR_Y[0], 0.86, 0.84, 0.27),
    (DOOR_Y[1], 0.86, 0.84, 0.27),
    (COCKPIT[1], 0.87, 0.85, 0.27),
    (1.31, 0.87, 0.86, 0.27),
    (L - 0.16, 0.84, 0.82, 0.29),
    (L, 0.78, 0.76, 0.35),
]

SIDE = ("side", (1, -L, L), (2, 0.2, 1.0))
BODY_MAP = {
    "+x": SIDE, "-x": SIDE,
    "+z": ("paint", (0, -0.9, 0.9), (1, -L, L)),
    "-z": ("under", (0, -0.9, 0.9), (1, -L, L)),
    "-y": ("front", (0, -0.9, 0.9), (2, 0.24, 0.86)),
    "+y": ("rear", (0, 0.9, -0.9), (2, 0.24, 0.96)),
}
INNER = 0.9        # cockpit wall at this fraction of the half width (the top edge)


def section(y, hw, zt, zb):
    """Cross-section ring (counter-clockwise seen from the front, -Y)."""
    return [Vector(p) for p in (
        (-hw * 0.96, y, zb), (hw * 0.96, y, zb), (hw, y, Z_LINE),
        (hw * 0.97, y, zt - 0.03), (hw * INNER, y, zt), (-hw * INNER, y, zt),
        (-hw * 0.97, y, zt - 0.03), (-hw, y, Z_LINE))]


def station_at(y):
    for a, b in zip(STATIONS, STATIONS[1:]):
        if a[0] <= y <= b[0]:
            t = (y - a[0]) / (b[0] - a[0])
            return tuple(a[k] + (b[k] - a[k]) * t for k in range(4))
    raise ValueError(y)


def build_body():
    p = Part("car", SPORTS, SPORTS_SIZE)
    rings = [section(*s) for s in STATIONS]
    n = len(rings[0])
    for k, (a, b) in enumerate(zip(rings, rings[1:])):
        y0, y1 = STATIONS[k][0], STATIONS[k + 1][0]
        door = abs(y0 - DOOR_Y[0]) < 1e-6
        open_top = y0 >= COCKPIT[0] - 1e-6 and y1 <= COCKPIT[1] + 1e-6
        for i in range(n):
            j = (i + 1) % n
            if door and i in (1, 2, 3, 5, 6, 7):
                continue                    # the doors fill these
            if open_top and i == 4:
                continue                    # the cockpit
            if y0 >= TRUNK_Y - 1e-6 and i == 4:
                continue                    # the boot lid fills these
            p.projected([a[j], a[i], b[i], b[j]], BODY_MAP)
    p.projected(rings[0], BODY_MAP)                    # nose
    p.projected(list(reversed(rings[-1])), BODY_MAP)   # tail

    # slim chrome blade bumpers with small overriders
    chrome = {s: "bumper" for s in ("-y", "+y", "+x", "-x", "+z")}
    p.box((-0.82, -L - 0.06, 0.34), (0.82, -L + 0.06, 0.42), chrome)
    p.box((-0.82, L - 0.06, 0.36), (0.82, L + 0.06, 0.44), chrome)
    for x in (-0.42, 0.36):
        p.box((x, -L - 0.1, 0.30), (x + 0.06, -L, 0.50), {k: "chrome" for k in ("-y", "+x", "-x", "+z")})
        p.box((x, L, 0.32), (x + 0.06, L + 0.1, 0.52), {k: "chrome" for k in ("+y", "+x", "-x", "+z")})
    windscreen(p)
    cockpit(p)
    folded_top(p)
    trunk_well(p, TRUNK_Y + 0.04, L - 0.18, 0.7, 0.42, 0.8)
    return p


def windscreen(p):
    """Raked glass in a chrome frame, two-sided (seen from the seats too)."""
    zt = station_at(COCKPIT[0])[2]
    a, b = Vector((-0.76, -0.60, zt)), Vector((0.76, -0.60, zt))
    c, d = Vector((0.70, -0.32, 1.18)), Vector((-0.70, -0.32, 1.18))
    p.quad(a, b, c, d, "glass_f")
    p.quad(b, a, d, c, "glass_f", flip_u=True)
    # frame posts at the sides, a little proud of the glass
    for s in (1, -1):
        x0, x1 = sorted((s * 0.74, s * 0.79))
        pts = [Vector((x0, -0.62, zt)), Vector((x1, -0.62, zt)), Vector((x1 - s * 0.05, -0.34, 1.19)), Vector((x0 - s * 0.05, -0.34, 1.19))]
        q = pts if s > 0 else [pts[1], pts[0], pts[3], pts[2]]
        p.quad(*q, "chrome")
        p.quad(q[1], q[0], q[3], q[2], "chrome")


def cockpit(p):
    """The open cabin: floor, walls, dash, two bucket seats, the wheel."""
    P = Vector
    y0, y1 = COCKPIT
    hw = station_at(y1)[1] * INNER
    zt = station_at(y1)[2]
    ztf = station_at(y0)[2]
    # floor and footwell (under the dash)
    p.box((-hw, -1.05, FLOOR - 0.02), (hw, y1, FLOOR), {"+z": "carpet"})
    p.box((-hw, -1.07, FLOOR), (hw, -1.05, 0.52), {"+y": "under"})
    # rear bulkhead behind the seats, facing forward
    p.box((-hw, y1, FLOOR), (hw, y1 + 0.02, zt), {"-y": "cabin"})
    # cockpit side walls behind the doors (the doors carry their own card)
    for s in (1, -1):
        x0, x1 = sorted((s * hw, s * (hw + 0.02)))
        p.box((x0, DOOR_Y[1], FLOOR), (x1, y1, zt), {("-x" if s > 0 else "+x"): "cabin"})
        # side walls of the footwell ahead of the door
        p.box((x0, -1.05, FLOOR), (x1, y0, ztf), {("-x" if s > 0 else "+x"): "cabin"})
    # padded leather roll along the top of the bulkhead
    p.box((-hw, y1 - 0.06, zt - 0.02), (hw, y1 + 0.02, zt + 0.04),
          {"-y": "rim", "+z": "rim", "+x": "rim", "-x": "rim"})
    # walnut dash across the front, its underside, and a cowl roll over it
    p.box((-hw, -0.78, 0.52), (hw, y0, ztf), {"+y": "dash", "-z": "under"})
    p.box((-hw, y0 - 0.04, ztf - 0.02), (hw, y0 + 0.06, ztf + 0.04),
          {"+y": "rim", "+z": "rim"})
    # transmission tunnel and console
    p.box((-0.1, -1.05, FLOOR), (0.1, 0.3, 0.46), {"+z": "carpet", "+x": "carpet", "-x": "carpet", "+y": "carpet"})
    p.box((-0.015, -0.2, 0.46), (0.015, -0.17, 0.64), {k: "chrome" for k in ("+x", "-x", "+y", "-y", "+z")})  # gear lever
    # bucket seats: cushion + backrest each, driver on +X
    for cx in (0.38, -0.38):
        x0, x1 = cx - 0.25, cx + 0.25
        seat = {"-y": "seat", "+z": "seat", "+x": "seat", "-x": "seat"}
        p.box((x0, -0.14, FLOOR), (x1, 0.32, 0.55), seat)
        raked_back(p, x0, x1, 0.5, 1.0, (0.30, 0.44), (0.40, 0.52))
    # steering wheel: wood-rimmed octagon facing the driver, column into the dash
    cx, cy, cz, r = 0.38, -0.40, 0.84, 0.19
    tilt = 0.5
    pts = []
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        dx, dz = math.cos(a) * r, math.sin(a) * r
        pts.append(P((cx + dx, cy + dz * math.sin(tilt), cz + dz * math.cos(tilt))))
    u0, v0, u1, v1 = p.rect("steering")
    uv = lambda q: (u0 + (u1 - u0) * (0.5 + (q.x - cx) / r / 2), v0 + (v1 - v0) * (0.5 + (q.z - cz) / r / 2))  # noqa: E731
    p.face(list(reversed(pts)), [uv(q) for q in reversed(pts)])
    p.face(pts, [uv(q) for q in pts])
    p.box((cx - 0.03, -0.62, cz - 0.03), (cx + 0.03, cy, cz + 0.03), {k: "under" for k in ("+x", "-x", "+z", "-z")})


def raked_back(p, x0, x1, z0, z1, yb, yt):
    """Seat back leaning rearward: (front, rear) y at the bottom (yb) and top (yt)."""
    P = Vector
    fb0, fb1 = P((x0, yb[0], z0)), P((x1, yb[0], z0))
    ft0, ft1 = P((x0, yt[0], z1)), P((x1, yt[0], z1))
    rb0, rb1 = P((x0, yb[1], z0)), P((x1, yb[1], z0))
    rt0, rt1 = P((x0, yt[1], z1)), P((x1, yt[1], z1))
    p.quad(fb0, fb1, ft1, ft0, "seat")          # front, toward the dash
    p.quad(rb1, rb0, rt0, rt1, "seat")          # back
    p.quad(ft0, ft1, rt1, rt0, "seat")          # top
    p.quad(fb1, rb1, rt1, ft1, "seat")          # +x side
    p.quad(rb0, fb0, ft0, rt0, "seat")          # -x side


def folded_top(p):
    """The black canvas hood, folded into a soft roll on the rear deck."""
    zt = station_at(COCKPIT[1])[2]
    y0, y1 = COCKPIT[1] + 0.02, COCKPIT[1] + 0.36
    hood = {"+z": "hood", "-y": "hood", "+y": "hood", "+x": "hood", "-x": "hood"}
    p.box((-0.68, y0, zt), (0.68, y1, zt + 0.12), hood)
    p.box((-0.6, y0 + 0.05, zt + 0.12), (0.6, y1 - 0.05, zt + 0.17), {k: "hood" for k in ("+z", "-y", "+y", "+x", "-x")})


TRUNK_Y = 1.31           # the boot lid's hinge, just behind the folded top


def trunk_well(p, y0, y1, hw, zb, ztop):
    """The boot well: floor, walls and the back of the rear seat, facing
    in. Only seen with the lid up."""
    P = Vector

    def inward(a, b, c, d, tile):
        p.quad(b, a, d, c, tile)

    inward(P((-hw, y1, zb)), P((hw, y1, zb)), P((hw, y0, zb)), P((-hw, y0, zb)), "carpet")       # floor
    inward(P((hw, y0, zb)), P((hw, y1, zb)), P((hw, y1, ztop)), P((hw, y0, ztop)), "under")      # sides
    inward(P((-hw, y1, zb)), P((-hw, y0, zb)), P((-hw, y0, ztop)), P((-hw, y1, ztop)), "under")
    inward(P((-hw, y0, zb)), P((hw, y0, zb)), P((hw, y0, ztop)), P((-hw, y0, ztop)), "carpet")   # front (seat back)
    inward(P((hw, y1, zb)), P((-hw, y1, zb)), P((-hw, y1, ztop)), P((hw, y1, ztop)), "under")    # back (tail panel)


def trunk_lid(name, rings, ys, body_map, hinge_z, size):
    """The top panels of the tail behind `ys[0]` as their own part, with an
    underside, pivoting on the hinge line at y = ys[0]."""
    from meshkit import Part as _Part
    p = _Part(name, *size)
    under = {k: ("under", (0, -0.9, 0.9), (1, -3, 3)) for k in ("-z", "+z", "-y", "+y", "+x", "-x")}
    for a, b in zip(rings, rings[1:]):
        top = [a[5], a[4], b[4], b[5]]
        p.projected(top, body_map)
        drop = Vector((0, 0, -0.03))
        p.projected([q + drop for q in reversed(top)], under)
        # side edges of the lid, down to its inner skin (both windings: thin)
        for i in (4, 5):
            e = [a[i], b[i], b[i] + drop, a[i] + drop]
            p.projected(e, under)
            p.projected(list(reversed(e)), under)
    last = rings[-1]
    drop = Vector((0, 0, -0.03))
    e = [last[5], last[4], last[4] + drop, last[5] + drop]
    p.projected(e, under)
    p.projected(list(reversed(e)), under)
    hinge = Vector((0, ys[0], hinge_z))
    p.verts = [v - hinge for v in p.verts]
    p.origin = hinge
    return p


def build_trunk():
    st = [s_ for s_ in STATIONS if s_[0] >= TRUNK_Y - 1e-6]
    rings = [section(*s_) for s_ in st]
    return trunk_lid("trunk", rings, [s_[0] for s_ in st], BODY_MAP, st[0][2], (SPORTS, SPORTS_SIZE))


def build_door(s):
    """Door on side s (+1 = driver, +X): outer skin from the body's side
    projection, the leather sill roll on top, the door card inside."""
    name = "door_l" if s > 0 else "door_r"
    p = Part(name, SPORTS, SPORTS_SIZE)
    a = section(*station_at(DOOR_Y[0]))
    b = section(*station_at(DOOR_Y[1]))
    idx = (1, 2, 3, 4) if s > 0 else (0, 7, 6, 5)   # bottom, chrome line, shoulder, sill edge
    fa = [a[i] for i in idx]
    fb = [b[i] for i in idx]
    for k in range(3):
        q = [fa[k + 1], fa[k], fb[k], fb[k + 1]] if s > 0 else [fa[k], fa[k + 1], fb[k + 1], fb[k]]
        p.projected(q, BODY_MAP)
    # door card facing into the cockpit, at the sill's inner edge
    y0, y1 = DOOR_Y
    xi = fa[3].x
    zb, zt = fa[0].z, fa[3].z
    corners = [Vector((xi, y0, zb)), Vector((xi, y1, zb)), Vector((xi, y1, zt)), Vector((xi, y0, zt))]
    if s > 0:
        p.quad(corners[1], corners[0], corners[3], corners[2], "door_in", flip_u=True)
    else:
        p.quad(corners[0], corners[1], corners[2], corners[3], "door_in")
    # edges: bottom, rear (shut face) and front
    for e0, e1, tile in ((fa[0], fb[0], "under"), (fb[0], fb[3], "paint"), (fa[3], fa[0], "paint")):
        i0, i1 = Vector((xi, e0.y, e0.z)), Vector((xi, e1.y, e1.z))
        q = [e0, e1, i1, i0]
        if s > 0:
            q.reverse()
        if (e0 - i0).length < 1e-4 and (e1 - i1).length < 1e-4:
            continue
        u0, v0, u1, v1 = p.rect(tile)
        p.face(q, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    # chrome wing mirror on a stalk at the front of the door
    x0, x1 = sorted((s * 0.84, s * 0.93))
    p.box((x0, -0.50, 0.93), (x1, -0.45, 0.98), {k: "chrome" for k in ("-y", "+x", "-x", "+z")})
    p.box((x0, -0.45, 0.93), (x1, -0.44, 0.98), {"+y": "under"})                 # mirror glass
    sx0, sx1 = sorted((s * 0.84, s * 0.86))
    p.box((sx0, -0.49, zt), (sx1, -0.46, 0.93), {k: "chrome" for k in ("-y", "+y", "+x", "-x")})
    # pivot on the hinge line: front edge, at the outer skin
    hinge = Vector((s * 0.86, y0, 0.0))
    p.verts = [v - hinge for v in p.verts]
    p.origin = hinge
    return p


def build_wheel(front, s):
    name = "wheel_%s%s" % ("f" if front else "r", "l" if s > 0 else "r")
    p = Part(name, SPORTS, SPORTS_SIZE)
    wy = -AXLE_Y if front else AXLE_Y
    k = 10
    xo, xi = s * 0.90, s * 0.70
    pts = lambda x: [Vector((x, wy + math.cos(2 * math.pi * (i + 0.5) / k) * WHEEL_R,  # noqa: E731
                             WHEEL_Z + math.sin(2 * math.pi * (i + 0.5) / k) * WHEEL_R)) for i in range(k)]
    outer, inner = pts(xo), pts(xi)
    u0, v0, u1, v1 = p.rect("tyre")
    cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
    face = outer if s > 0 else list(reversed(outer))
    p.face(face, [(cu - (q.y - wy) / WHEEL_R * (u1 - u0) / 2 * (1 if s > 0 else -1),
                   cv + (q.z - WHEEL_Z) / WHEEL_R * (v1 - v0) / 2) for q in face])
    for i in range(k):
        j = (i + 1) % k
        quad = [outer[i], outer[j], inner[j], inner[i]]
        if s > 0:
            quad.reverse()
        p.quad(*quad, "tread")
    # knock-off spinner on the hub
    hx0, hx1 = sorted((s * 0.90, s * 0.95))
    p.box((hx0, wy - 0.05, WHEEL_Z - 0.05), (hx1, wy + 0.05, WHEEL_Z + 0.05),
          {k2: "chrome" for k2 in ("+x" if s > 0 else "-x", "+y", "-y", "+z", "-z")})
    hub = Vector((s * 0.80, wy, WHEEL_Z))
    p.verts = [v - hub for v in p.verts]
    p.origin = hub
    return p


def build():
    parts = [build_body(), build_door(1), build_door(-1), build_trunk()]
    parts += [build_wheel(f, s) for f in (True, False) for s in (1, -1)]
    return parts


def main():
    reset_scene()
    mat = atlas_material("sports", os.path.join(ROOT, "models", "env", "sports_atlas.png"))
    export(build(), mat, os.path.join(ROOT, "models", "env", "sports.glb"))


main()
