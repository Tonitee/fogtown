"""Builds the parked car (a boxy late-70s four-door saloon, original design)
and exports models/env/car.glb.

    python3 tools/env/build_car.py <repo_root>

4.4 m long, 1.76 m wide, 1.36 m tall. Front of the car faces -Y in Blender
(+Z in Godot). Body panels use the atlas paint mask, so the game picks the
colour per car. The driver sits on +X (left-hand drive).

Objects (the game animates the moving ones about their origins):
  car                 body, glass, bumpers, mirrors and the cabin interior
                      (seats, dash, steering wheel) seen through an open door
  door_l / door_r     front doors, origin on the front hinge line (+X / -X)
  trunk               boot lid, origin on its hinge under the rear window
                      (the boot well under it is part of the body)
  wheel_fl, wheel_fr,
  wheel_rl, wheel_rr  wheels, origin at the hub (l = +X, f = front)

Runs in Blender's Python (bpy) or plain Python 3 (meshkit then writes the
.glb itself through glbkit.py).
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

try:
    import bpy  # noqa: E402,F401  (registers mathutils)
    from mathutils import Vector  # noqa: E402
except ImportError:  # plain Python: meshkit writes the .glb itself
    from glbkit import Vector  # noqa: E402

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


DOOR_Y = (-0.69, 0.21)   # front door, front (hinge) and rear edge; matches the seams painted on "side"
DOOR_IN = 0.06           # door skin thickness
GLASS = ("glass_s", (1, CABIN[0][0], CABIN[3][0]), (2, 0.94, 1.36))


def lerp_station(a, b, y):
    t = (y - a[0]) / (b[0] - a[0])
    return tuple(a[k] + (b[k] - a[k]) * t for k in range(4))


def stations():
    """Body stations with two extra rings at the front door's edges."""
    out = list(STATIONS[:3])
    a, b = STATIONS[2], STATIONS[3]
    out += [lerp_station(a, b, DOOR_Y[0]), lerp_station(a, b, DOOR_Y[1])]
    return out + list(STATIONS[3:])


def cabin_x(y):
    """Half width of the glass line (z ~0.94) at y, between CABIN[0] and [3]."""
    a, b = CABIN[0], CABIN[3]
    return a[1] + (b[1] - a[1]) * (y - a[0]) / (b[0] - a[0])


def roof_x(y):
    return CABIN[1][1]


def glass_z(y):
    a, b = CABIN[0], CABIN[3]
    return a[2] + (b[2] - a[2]) * (y - a[0]) / (b[0] - a[0])


def build_body():
    p = Part("car", CAR, CAR_SIZE)
    st = stations()
    rings = [section(*s) for s in st]
    n = len(rings[0])
    door_seg = st.index(lerp_station(STATIONS[2], STATIONS[3], DOOR_Y[0]))
    for k, (a, b) in enumerate(zip(rings, rings[1:])):
        for i in range(n):
            j = (i + 1) % n
            if k == door_seg and i in (1, 2, 3, 5, 6, 7):
                continue                    # the front doors fill these
            if st[k][0] >= TRUNK_Y - 1e-6 and i == 4:
                continue                    # the boot lid fills these
            if i == 4 and st[k][0] >= CABIN[0][0] - 1e-6 and st[k + 1][0] <= CABIN[3][0] + 1e-6:
                continue                    # under the greenhouse: open, so the seats show
            p.projected([a[j], a[i], b[i], b[j]], BODY_MAP)
    p.projected(rings[0], BODY_MAP)                    # nose
    p.projected(list(reversed(rings[-1])), BODY_MAP)   # tail

    # greenhouse: windscreen, roof, rear window, rear side glass
    c = [(Vector((-hw, y, z)), Vector((hw, y, z))) for y, hw, z in CABIN]
    p.quad(c[0][0], c[0][1], c[1][1], c[1][0], "glass_f")
    p.quad(c[1][0], c[1][1], c[2][1], c[2][0], "paint")
    p.quad(c[3][1], c[3][0], c[2][0], c[2][1], "glass_r")
    y1 = DOOR_Y[1]
    for s in (1, -1):
        top = Vector((s * roof_x(y1), y1, 1.36))
        bot = Vector((s * cabin_x(y1), y1, glass_z(y1)))
        pts = [c[3][s > 0], c[2][s > 0], top, bot]
        pts = pts if s > 0 else list(reversed(pts))
        p.projected(pts, {"+x": GLASS, "-x": GLASS})
        p.projected(list(reversed(pts)), {"+x": GLASS, "-x": GLASS})   # inside
    # the greenhouse seen from inside, through an open door
    p.quad(c[1][0], c[1][1], c[0][1], c[0][0], "glass_f", flip_u=True)
    p.quad(c[2][0], c[2][1], c[1][1], c[1][0], "cabin")
    p.quad(c[2][1], c[2][0], c[3][0], c[3][1], "glass_r", flip_u=True)

    # chrome bumpers that stick out a little past the body
    chrome = {s: "bumper" for s in ("-y", "+y", "+x", "-x", "+z")}
    p.box((-0.9, -L - 0.07, 0.30), (0.9, -L + 0.08, 0.44), chrome)
    p.box((-0.9, L - 0.08, 0.31), (0.9, L + 0.07, 0.45), chrome)
    interior(p)
    trunk_well(p, TRUNK_Y + 0.05, L - 0.14, 0.74, 0.42, 0.9)
    return p


def interior(p):
    """Inward-facing cabin shell, benches, dash and wheel. Only ever seen
    through an open door (the glass is opaque)."""
    # Walls stop at the beltline: above it the glass and roof close the
    # cabin (the prop shader draws both sides of every face, so anything
    # poking out above the body would show from outside).
    X, YF, YR, ZF, ZR = 0.8, -0.72, 1.2, 0.3, 0.92
    P = Vector

    def inward(a, b, c, d, tile):
        p.quad(b, a, d, c, tile)       # listed as seen from outside, so flip

    inward(P((-X, YR, ZF)), P((X, YR, ZF)), P((X, YF, ZF)), P((-X, YF, ZF)), "carpet")        # floor
    # side walls ahead of and behind the front doors only: every face is drawn
    # from both sides, so a wall across the door opening hid the seats
    for ya, yb in ((YF, DOOR_Y[0]), (DOOR_Y[1], YR)):
        inward(P((X, ya, ZF)), P((X, yb, ZF)), P((X, yb, ZR)), P((X, ya, ZR)), "cabin")
        inward(P((-X, yb, ZF)), P((-X, ya, ZF)), P((-X, ya, ZR)), P((-X, yb, ZR)), "cabin")
    inward(P((X, YR, ZF)), P((-X, YR, ZF)), P((-X, YR, ZR)), P((X, YR, ZR)), "cabin")        # rear
    inward(P((-X, YF, ZF)), P((X, YF, ZF)), P((X, YF, 0.62)), P((-X, YF, 0.62)), "under")   # footwell
    # dash: a slab across the front, face toward the seats and its top
    p.box((-X, YF, 0.62), (X, -0.48, 0.95), {"+y": "dash", "+z": "under", "+x": "under", "-x": "under"})
    # benches: cushion + backrest, front (driver at y 0.1) and rear
    # benches: a thick cushion and a back that leans rearward, front (the
    # driver's hips over y 0.06, Car.SEAT) and rear; headrests up front
    for yc, yb in ((-0.3, 0.22), (0.66, 1.0)):
        p.box((-0.74, yc, ZF), (0.74, yb, 0.52), {"-y": "seat", "+z": "seat", "+x": "seat", "-x": "seat"})
        raked_back(p, -0.74, 0.74, 0.52, 1.0, (yb - 0.06, yb + 0.08), (yb + 0.1, yb + 0.22))
    for cx in (0.38, -0.38):
        p.box((cx - 0.13, 0.33, 1.0), (cx + 0.13, 0.42, 1.16), {k: "seat" for k in ("-y", "+y", "+z", "+x", "-x")})
    # steering wheel: an octagon facing the driver, column into the dash
    cx, cy, cz, r = 0.38, -0.36, 0.86, 0.19
    tilt = 0.45                                  # leans back toward the driver
    pts = []
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        dx, dz = math.cos(a) * r, math.sin(a) * r
        pts.append(P((cx + dx, cy + dz * math.sin(tilt), cz + dz * math.cos(tilt))))
    u0, v0, u1, v1 = p.rect("steering")
    uv = lambda q: (u0 + (u1 - u0) * (0.5 + (q.x - cx) / r / 2), v0 + (v1 - v0) * (0.5 + (q.z - cz) / r / 2))  # noqa: E731
    p.face(list(reversed(pts)), [uv(q) for q in reversed(pts)])   # seen from the seat (+y)
    p.face(pts, [uv(q) for q in pts])
    p.box((cx - 0.03, cy - 0.12, cz - 0.03), (cx + 0.03, cy, cz + 0.03), {k: "under" for k in ("+x", "-x", "+z", "-z")})


def raked_back(p, x0, x1, z0, z1, yb, yt):
    """Seat back leaning rearward: (front, rear) y at the bottom (yb) and top (yt)."""
    P = Vector
    fb0, fb1 = P((x0, yb[0], z0)), P((x1, yb[0], z0))
    ft0, ft1 = P((x0, yt[0], z1)), P((x1, yt[0], z1))
    rb0, rb1 = P((x0, yb[1], z0)), P((x1, yb[1], z0))
    rt0, rt1 = P((x0, yt[1], z1)), P((x1, yt[1], z1))
    p.quad(fb0, fb1, ft1, ft0, "seat")
    p.quad(rb1, rb0, rt0, rt1, "seat")
    p.quad(ft0, ft1, rt1, rt0, "seat")
    p.quad(fb1, rb1, rt1, ft1, "seat")
    p.quad(rb0, fb0, ft0, rt0, "seat")


TRUNK_Y = CABIN[3][0]    # the boot lid's hinge line, at the foot of the rear window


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
    st = [s_ for s_ in stations() if s_[0] >= TRUNK_Y - 1e-6]
    rings = [section(*s_) for s_ in st]
    return trunk_lid("trunk", rings, [s_[0] for s_ in st], BODY_MAP, st[0][2], (CAR, CAR_SIZE))


def build_door(s):
    """Front door on side s (+1 = driver, +X). Outer skin reuses the body's
    side projection so the paint, chrome strip and handle line up exactly."""
    name = "door_l" if s > 0 else "door_r"
    p = Part(name, CAR, CAR_SIZE)
    a = section(*lerp_station(STATIONS[2], STATIONS[3], DOOR_Y[0]))
    b = section(*lerp_station(STATIONS[2], STATIONS[3], DOOR_Y[1]))
    idx = (1, 2, 3, 4) if s > 0 else (0, 7, 6, 5)   # sill, flank, shoulder and the window sill strip          # bottom, chrome line, shoulder
    fa = [a[i] for i in idx]
    fb = [b[i] for i in idx]
    inset = Vector((-s * DOOR_IN, 0, 0))
    for k in range(3):
        q = [fa[k + 1], fa[k], fb[k], fb[k + 1]] if s > 0 else [fa[k], fa[k + 1], fb[k + 1], fb[k]]
        p.projected(q, BODY_MAP)
    # inner door card, facing into the car
    y0, y1 = DOOR_Y
    zb, zt = fa[0].z, fa[3].z
    xi = fa[1].x + inset.x
    corners = [Vector((xi, y0, zb)), Vector((xi, y1, zb)), Vector((xi, y1, zt)), Vector((xi, y0, zt))]
    if s > 0:
        p.quad(corners[1], corners[0], corners[3], corners[2], "door_in", flip_u=True)  # handle at the front
    else:
        p.quad(corners[0], corners[1], corners[2], corners[3], "door_in")
    # edges: bottom, rear (shut face) and front, plus the window sill on top
    for e0, e1, tile in ((fa[0], fb[0], "under"), (fb[0], fb[3], "paint"), (fa[3], fa[0], "paint"), (fb[3], fa[3], "paint")):
        i0, i1 = Vector((xi, e0.y, e0.z)), Vector((xi, e1.y, e1.z))
        q = [e0, e1, i1, i0]
        if s > 0:
            q.reverse()
        u0, v0, u1, v1 = p.rect(tile)
        p.face(q, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    # window: from the A-pillar back to the B-pillar, glass both sides
    yb = y1
    w = [Vector((s * cabin_x(CABIN[0][0]), CABIN[0][0], CABIN[0][2])),
         Vector((s * CABIN[1][1], CABIN[1][0], CABIN[1][2])),
         Vector((s * roof_x(yb), yb, 1.36)),
         Vector((s * cabin_x(yb), yb, glass_z(yb)))]
    outer = list(reversed(w)) if s > 0 else w
    p.projected(outer, {"+x": GLASS, "-x": GLASS})
    inner = [q + inset * 0.5 for q in reversed(outer)]
    p.projected(inner, {"+x": GLASS, "-x": GLASS})
    # door mirror, on the front corner of the door
    x0, x1 = sorted((s * 0.86, s * 1.0))
    p.box((x0, -0.62, 0.98), (x1, -0.54, 1.06), {k: "chrome" for k in ("-y", "+y", "+x", "-x", "+z")})
    # pivot on the hinge line: front edge, at the outer skin
    hinge = Vector((s * 0.88, y0, 0.0))
    p.verts = [v - hinge for v in p.verts]
    p.origin = hinge
    return p


def build_wheel(front, s):
    name = "wheel_%s%s" % ("f" if front else "r", "l" if s > 0 else "r")
    p = Part(name, CAR, CAR_SIZE)
    wy = -AXLE_Y if front else AXLE_Y
    k = 8
    xo, xi = s * 0.92, s * 0.72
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
    hub = Vector((s * 0.82, wy, WHEEL_Z))
    p.verts = [v - hub for v in p.verts]
    p.origin = hub
    return p


def build():
    parts = [build_body(), build_door(1), build_door(-1), build_trunk()]
    parts += [build_wheel(f, s) for f in (True, False) for s in (1, -1)]
    return parts


def main():
    reset_scene()
    mat = atlas_material("car", os.path.join(ROOT, "models", "env", "car_atlas.png"))
    export(build(), mat, os.path.join(ROOT, "models", "env", "car.glb"))


main()
