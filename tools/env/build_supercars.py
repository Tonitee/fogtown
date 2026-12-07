"""Builds the supercar store's three cars (original designs, no real make,
no badges; Antonio's reference photos only set the type of car) and exports
models/env/<kit>.glb for each:

  hyper   a low mid-engine hypercar: cab-forward glass bubble, long engine
          deck, side intakes, fixed rear wing (two doors)
  aero    a sleek electric fastback saloon: smooth nose with a full-width
          light bar, long sloping glass roof, short tail
  gt      a modern sport saloon: wedge nose, split LED lamps, big intakes,
          notchback boot with a lip spoiler

    python3 tools/env/build_supercars.py <repo_root> [kit ...]

Same layout as the saloon (tools/env/build_car.py) so the game drives them
with the same Car code and get-in animations: wheelbase 2.62 m, driver on +X,
front door hinge at y -0.69. Front faces -Y in Blender (+Z in Godot). Body
panels use the atlas paint mask (alpha 0), so the game picks the colour.

Objects: car, door_l / door_r (origin on the hinge), trunk (lid, origin on
its hinge), wheel_fl / fr / rl / rr (origin at the hub).
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
KITS_WANTED = ARGS[1:]
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

try:
    import bpy  # noqa: E402,F401
    from mathutils import Vector  # noqa: E402
except ImportError:
    from glbkit import Vector  # noqa: E402

from layout import SUPER, SUPER_SIZE  # noqa: E402
from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402

AXLE_Y = 1.31
HINGE_Y = -0.69

# Per car: half length, body stations (y, half width, top z, bottom z),
# greenhouse (y, half width, z) = windscreen base, roof front, roof rear,
# rear glass base; door rear edge; chrome/feature line; wheel radius / outer x;
# roof tile; cabin: beltline + bench or buckets; extras.
SPECS = {
    "hyper": {
        "L": 2.32,
        "stations": [(-2.32, 0.78, 0.42, 0.27), (-2.22, 0.88, 0.52, 0.22), (-1.95, 0.94, 0.64, 0.20), (-1.31, 0.97, 0.75, 0.20),
                     (-0.95, 0.96, 0.79, 0.20), (0.45, 0.96, 0.84, 0.20), (1.31, 0.99, 0.91, 0.20),
                     (2.16, 0.97, 0.90, 0.24), (2.32, 0.92, 0.84, 0.30)],
        "cabin": [(-0.95, 0.82, 0.79), (-0.18, 0.64, 1.17), (0.50, 0.62, 1.16), (1.42, 0.82, 0.88)],
        "door": 0.42, "line": 0.50, "wheel_r": 0.35, "wheel_x": 0.98,
        "roof": "paint", "belt": 0.80, "rear_bench": False, "wing": True, "lip": False,
    },
    "aero": {
        # after Antonio's side photo: low pointed nose, beltline rising to a
        # high tail, long black roof running into a fastback, short ducktail
        "L": 2.45,
        "stations": [(-2.45, 0.80, 0.50, 0.30), (-2.34, 0.89, 0.62, 0.24), (-2.05, 0.94, 0.72, 0.22), (-1.31, 0.95, 0.80, 0.22),
                     (-0.95, 0.95, 0.83, 0.22), (0.4, 0.96, 0.90, 0.22), (1.31, 0.96, 0.96, 0.22), (2.2, 0.94, 1.00, 0.26),
                     (2.45, 0.90, 0.98, 0.36)],
        "cabin": [(-0.95, 0.83, 0.83), (-0.12, 0.70, 1.40), (0.95, 0.69, 1.40), (2.08, 0.80, 1.00)],
        "door": 0.26, "line": 0.50, "wheel_r": 0.37, "wheel_x": 0.95,
        "roof": "under", "belt": 0.86, "rear_bench": True, "wing": False, "lip": True,
    },
    "gt": {
        "L": 2.36,
        "stations": [(-2.36, 0.84, 0.64, 0.30), (-2.26, 0.91, 0.78, 0.23), (-1.95, 0.93, 0.86, 0.22), (-1.31, 0.93, 0.88, 0.22),
                     (-0.80, 0.93, 0.92, 0.22), (1.25, 0.93, 0.95, 0.22), (2.24, 0.91, 0.94, 0.25),
                     (2.36, 0.86, 0.90, 0.32)],
        "cabin": [(-0.80, 0.82, 0.92), (-0.10, 0.70, 1.40), (0.76, 0.69, 1.39), (1.52, 0.82, 0.95)],
        "door": 0.22, "line": 0.56, "wheel_r": 0.35, "wheel_x": 0.95,
        "roof": "paint", "belt": 0.92, "rear_bench": True, "wing": False, "lip": True,
    },
}


def raked_back(p, x0, x1, z0, z1, yb, yt, tile="seat"):
    """Seat back leaning rearward: (front, rear) y at the bottom (yb) and top (yt)."""
    P = Vector
    fb0, fb1 = P((x0, yb[0], z0)), P((x1, yb[0], z0))
    ft0, ft1 = P((x0, yt[0], z1)), P((x1, yt[0], z1))
    rb0, rb1 = P((x0, yb[1], z0)), P((x1, yb[1], z0))
    rt0, rt1 = P((x0, yt[1], z1)), P((x1, yt[1], z1))
    p.quad(fb0, fb1, ft1, ft0, tile)
    p.quad(rb1, rb0, rt0, rt1, tile)
    p.quad(ft0, ft1, rt1, rt0, tile)
    p.quad(fb1, rb1, rt1, ft1, tile)
    p.quad(rb0, fb0, ft0, rt0, tile)


def bucket(p, cx, zf, zc, low):
    """A sports bucket seat: cushion with raised side bolsters, a raked back
    with wings, and a headrest. Hips sit over y 0.06 (Car.SEAT)."""
    hw = 0.25
    seat = {"-y": "seat", "+z": "seat", "+x": "seat", "-x": "seat"}
    p.box((cx - hw, -0.32, zf), (cx + hw, 0.2, zc), seat)                      # cushion
    for sx in (-1, 1):                                                          # side bolsters
        x0, x1 = sorted((cx + sx * hw, cx + sx * (hw - 0.07)))
        p.box((x0, -0.28, zc), (x1, 0.18, zc + 0.07), seat)
    top = zc + (0.52 if low else 0.56)
    raked_back(p, cx - hw, cx + hw, zc, top, (0.18, 0.32), (0.34, 0.46))      # back
    for sx in (-1, 1):                                                          # back wings
        xa, xb = sorted((cx + sx * hw, cx + sx * (hw - 0.06)))
        raked_back(p, xa, xb, zc + 0.05, top - 0.08, (0.12, 0.2), (0.27, 0.36))
    p.box((cx - 0.12, 0.36, top), (cx + 0.12, 0.47, top + 0.17), {k: "seat" for k in ("-y", "+y", "+z", "+x", "-x")})  # headrest


class Car:
    def __init__(self, kit):
        self.kit = kit
        s = SPECS[kit]
        self.s = s
        self.L = s["L"]
        self.cab = s["cabin"]
        self.door_y = (HINGE_Y, s["door"])
        zt = max(st[2] for st in s["stations"])
        self.side = ("side", (1, -self.L, self.L), (2, 0.2, 1.0))
        self.map = {
            "+x": self.side, "-x": self.side,
            "+z": ("paint", (0, -0.95, 0.95), (1, -self.L, self.L)),
            "-z": ("under", (0, -0.95, 0.95), (1, -self.L, self.L)),
            "-y": ("front", (0, -0.95, 0.95), (2, 0.2, zt)),
            "+y": ("rear", (0, 0.95, -0.95), (2, 0.2, zt)),
        }
        c0, c3 = self.cab[0], self.cab[3]
        self.glass = ("glass_s", (1, c0[0], c3[0]), (2, min(c0[2], c3[2]), max(self.cab[1][2], self.cab[2][2])))
        self.trunk_y = c3[0]

    # --- shape helpers
    def section(self, y, hw, zt, zb):
        zl = min(self.s["line"], zt - 0.08)
        return [Vector(p) for p in (
            (-hw * 0.95, y, zb), (hw * 0.95, y, zb), (hw, y, zl),
            (hw * 0.97, y, zt - 0.04), (hw * 0.88, y, zt), (-hw * 0.88, y, zt),
            (-hw * 0.97, y, zt - 0.04), (-hw, y, zl))]

    def station_at(self, y):
        st = self.s["stations"]
        for a, b in zip(st, st[1:]):
            if a[0] - 1e-6 <= y <= b[0] + 1e-6:
                t = (y - a[0]) / (b[0] - a[0])
                return tuple(a[k] + (b[k] - a[k]) * t for k in range(4))
        raise ValueError(y)

    def stations(self):
        ys = sorted(set([st[0] for st in self.s["stations"]] + list(self.door_y) + [self.trunk_y]))
        return [self.station_at(y) for y in ys]

    def cabin_x(self, y):
        a, b = self.cab[0], self.cab[3]
        return a[1] + (b[1] - a[1]) * (y - a[0]) / (b[0] - a[0])

    def glass_z(self, y):
        a, b = self.cab[0], self.cab[3]
        return a[2] + (b[2] - a[2]) * (y - a[0]) / (b[0] - a[0])

    def roof_x(self, y):
        return self.cab[1][1] + (self.cab[2][1] - self.cab[1][1]) * (y - self.cab[1][0]) / (self.cab[2][0] - self.cab[1][0])

    def roof_z(self, y):
        a, b = self.cab[1], self.cab[2]
        if y <= a[0]:
            # on the windscreen
            t = (y - self.cab[0][0]) / (a[0] - self.cab[0][0])
            return self.cab[0][2] + (a[2] - self.cab[0][2]) * t
        if y >= b[0]:
            t = (y - b[0]) / (self.cab[3][0] - b[0])
            return b[2] + (self.cab[3][2] - b[2]) * t
        return a[2] + (b[2] - a[2]) * (y - a[0]) / (b[0] - a[0])

    def top_x(self, y):
        """Half width of the greenhouse top edge at y (roof or sloping glass)."""
        a, b = self.cab[1], self.cab[2]
        if y <= a[0]:
            t = (y - self.cab[0][0]) / (a[0] - self.cab[0][0])
            return self.cab[0][1] + (a[1] - self.cab[0][1]) * t
        if y >= b[0]:
            t = (y - b[0]) / (self.cab[3][0] - b[0])
            return b[1] + (self.cab[3][1] - b[1]) * t
        return self.roof_x(y)

    # --- parts
    def body(self):
        p = Part("car", SUPER, SUPER_SIZE)
        st = self.stations()
        rings = [self.section(*s) for s in st]
        n = len(rings[0])
        for k, (a, b) in enumerate(zip(rings, rings[1:])):
            y0, y1 = st[k][0], st[k + 1][0]
            door = y0 >= self.door_y[0] - 1e-6 and y1 <= self.door_y[1] + 1e-6
            for i in range(n):
                j = (i + 1) % n
                if door and i in (1, 2, 3, 5, 6, 7):
                    continue
                if y0 >= self.trunk_y - 1e-6 and i == 4:
                    continue
                if i == 4 and y0 >= self.cab[0][0] - 1e-6 and y1 <= self.cab[3][0] + 1e-6:
                    continue        # under the greenhouse: open, so the seats show
                p.projected([a[j], a[i], b[i], b[j]], self.map)
        p.projected(rings[0], self.map)
        p.projected(list(reversed(rings[-1])), self.map)

        c = [(Vector((-hw, y, z)), Vector((hw, y, z))) for y, hw, z in self.cab]
        roof = self.s["roof"]
        p.quad(c[0][0], c[0][1], c[1][1], c[1][0], "glass_f")
        p.quad(c[1][0], c[1][1], c[2][1], c[2][0], roof)
        p.quad(c[3][1], c[3][0], c[2][0], c[2][1], "glass_r")
        # rear side glass from the door's rear edge back to the rear glass
        y1 = self.door_y[1]
        for s in (1, -1):
            pts = [Vector((s * self.cabin_x(y1), y1, self.glass_z(y1)))]
            pts.append(Vector((s * self.top_x(y1), y1, self.roof_z(y1))))
            if y1 < self.cab[2][0]:
                pts.append(c[2][s > 0])
            pts.append(c[3][s > 0])
            pts = list(reversed(pts)) if s > 0 else pts
            p.projected(pts, {"+x": self.glass, "-x": self.glass})
            p.projected(list(reversed(pts)), {"+x": self.glass, "-x": self.glass})
        # the fixed corner of side glass between the windscreen and the door
        y0 = self.door_y[0]
        for s in (1, -1):
            pts = [c[0][s > 0], Vector((s * self.cabin_x(y0), y0, self.glass_z(y0))),
                   Vector((s * self.top_x(y0), y0, self.roof_z(y0)))]
            if self.cab[1][0] < y0:
                pts.append(c[1][s > 0])
            pts = pts if s > 0 else list(reversed(pts))
            p.projected(pts, {"+x": self.glass, "-x": self.glass})
            p.projected(list(reversed(pts)), {"+x": self.glass, "-x": self.glass})
        # inside of the greenhouse, seen through an open door
        p.quad(c[1][0], c[1][1], c[0][1], c[0][0], "glass_f", flip_u=True)
        p.quad(c[2][0], c[2][1], c[1][1], c[1][0], "cabin")
        p.quad(c[2][1], c[2][0], c[3][0], c[3][1], "glass_r", flip_u=True)

        L = self.L
        trim = {k: "bumper" for k in ("-y", "+y", "+x", "-x", "+z", "-z")}
        # front splitter and rear diffuser blades (gloss black)
        p.box((-0.86, -L - 0.04, 0.20), (0.86, -L + 0.22, 0.24), trim)
        p.box((-0.84, L - 0.24, 0.22), (0.84, L + 0.03, 0.27), trim)
        # side skirts between the wheels
        for s in (1, -1):
            x0, x1 = sorted((s * 0.9, s * (self.station_at(0)[1] + 0.02)))
            p.box((x0, -0.92, 0.19), (x1, 0.92, 0.25), trim)
        # mirrors on stalks, at the front of the door
        for s in (1, -1):
            x0, x1 = sorted((s * (self.cabin_x(-0.6) + 0.02), s * (self.cabin_x(-0.6) + 0.2)))
            z = self.glass_z(-0.6) + 0.06
            p.box((x0, -0.62, z), (x1, -0.5, z + 0.09), {k: "paint" for k in ("-y", "+y", "+x", "-x", "+z")})
        if self.s["wing"]:
            self.rear_wing(p)
        if self.s["lip"]:
            zt = self.station_at(L - 0.1)[2]
            p.box((-0.78, L - 0.22, zt), (0.78, L - 0.08, zt + 0.04), trim)
        self.interior(p)
        zb = 0.42
        self.trunk_well(p, self.trunk_y + 0.05, L - 0.16, 0.74, zb, self.station_at(self.trunk_y)[2] - 0.04)
        return p

    def rear_wing(self, p):
        L = self.L
        # two swan-neck posts off the engine deck, a wide plane on top
        for x in (-0.5, 0.5):
            zt = self.station_at(L - 0.4)[2]
            p.box((x - 0.03, L - 0.42, zt - 0.02), (x + 0.03, L - 0.30, 1.12), {k: "chrome" for k in ("-y", "+y", "+x", "-x")})
        wing = {"+z": "paint", "-z": "under", "-y": "bumper", "+y": "bumper", "+x": "bumper", "-x": "bumper"}
        p.box((-0.9, L - 0.5, 1.12), (0.9, L - 0.18, 1.16), wing)
        for s in (1, -1):        # end plates
            x0, x1 = sorted((s * 0.9, s * 0.93))
            p.box((x0, L - 0.52, 1.04), (x1, L - 0.14, 1.22), {k: "bumper" for k in ("-y", "+y", "+x", "-x", "+z")})

    def interior(self, p):
        X, YF, YR, ZF, ZR = 0.82, -0.78, 1.25 if self.s["rear_bench"] else 0.55, 0.30, self.s["belt"]
        P = Vector

        def inward(a, b, c, d, tile):
            p.quad(b, a, d, c, tile)

        inward(P((-X, YR, ZF)), P((X, YR, ZF)), P((X, YF, ZF)), P((-X, YF, ZF)), "carpet")
        # side walls only ahead of and behind the front doors: the prop shader
        # draws both faces, so a wall across the door opening would hide the
        # seats when the door is open
        for ya, yb in ((YF, self.door_y[0]), (self.door_y[1], YR)):
            if yb > ya:
                inward(P((X, ya, ZF)), P((X, yb, ZF)), P((X, yb, ZR)), P((X, ya, ZR)), "cabin")
                inward(P((-X, yb, ZF)), P((-X, ya, ZF)), P((-X, ya, ZR)), P((-X, yb, ZR)), "cabin")
        inward(P((X, YR, ZF)), P((-X, YR, ZF)), P((-X, YR, ZR)), P((X, YR, ZR)), "cabin")
        inward(P((-X, YF, ZF)), P((X, YF, ZF)), P((X, YF, 0.6)), P((-X, YF, 0.6)), "under")
        p.box((-X, YF, 0.6), (X, -0.5, ZR + 0.02), {"+y": "dash", "+z": "under", "+x": "under", "-x": "under"})
        p.box((-0.1, -0.5, ZF), (0.1, 0.25, 0.5), {"+z": "under", "+x": "under", "-x": "under", "+y": "under"})  # console
        low = not self.s["rear_bench"]          # the hypercar sits lower
        for cx in (0.38, -0.38):           # front buckets, driver's hips at y 0.06
            bucket(p, cx, ZF, 0.40 if low else 0.46, low)
        if self.s["rear_bench"]:
            p.box((-0.72, 0.72, ZF), (0.72, 1.1, 0.48), {"-y": "seat", "+z": "seat", "+x": "seat", "-x": "seat"})
            raked_back(p, -0.72, 0.72, 0.48, 1.0, (1.0, 1.16), (1.1, 1.24))
        cx, cy, cz, r = 0.38, -0.40, min(0.84, ZR - 0.02), 0.18
        tilt = 0.45
        pts = []
        for i in range(8):
            a = 2 * math.pi * (i + 0.5) / 8
            dx, dz = math.cos(a) * r, math.sin(a) * r
            pts.append(P((cx + dx, cy + dz * math.sin(tilt), cz + dz * math.cos(tilt))))
        u0, v0, u1, v1 = p.rect("steering")
        uv = lambda q: (u0 + (u1 - u0) * (0.5 + (q.x - cx) / r / 2), v0 + (v1 - v0) * (0.5 + (q.z - cz) / r / 2))  # noqa: E731
        p.face(list(reversed(pts)), [uv(q) for q in reversed(pts)])
        p.face(pts, [uv(q) for q in pts])
        p.box((cx - 0.03, -0.52, cz - 0.03), (cx + 0.03, cy, cz + 0.03), {k: "under" for k in ("+x", "-x", "+z", "-z")})

    def trunk_well(self, p, y0, y1, hw, zb, ztop):
        P = Vector

        def inward(a, b, c, d, tile):
            p.quad(b, a, d, c, tile)

        inward(P((-hw, y1, zb)), P((hw, y1, zb)), P((hw, y0, zb)), P((-hw, y0, zb)), "carpet")
        inward(P((hw, y0, zb)), P((hw, y1, zb)), P((hw, y1, ztop)), P((hw, y0, ztop)), "under")
        inward(P((-hw, y1, zb)), P((-hw, y0, zb)), P((-hw, y0, ztop)), P((-hw, y1, ztop)), "under")
        inward(P((-hw, y0, zb)), P((hw, y0, zb)), P((hw, y0, ztop)), P((-hw, y0, ztop)), "carpet")
        inward(P((hw, y1, zb)), P((-hw, y1, zb)), P((-hw, y1, ztop)), P((hw, y1, ztop)), "under")

    def trunk(self):
        st = [s for s in self.stations() if s[0] >= self.trunk_y - 1e-6]
        rings = [self.section(*s) for s in st]
        p = Part("trunk", SUPER, SUPER_SIZE)
        under = {k: ("under", (0, -0.9, 0.9), (1, -3, 3)) for k in ("-z", "+z", "-y", "+y", "+x", "-x")}
        drop = Vector((0, 0, -0.03))
        for a, b in zip(rings, rings[1:]):
            top = [a[5], a[4], b[4], b[5]]
            p.projected(top, self.map)
            p.projected([q + drop for q in reversed(top)], under)
            for i in (4, 5):
                e = [a[i], b[i], b[i] + drop, a[i] + drop]
                p.projected(e, under)
                p.projected(list(reversed(e)), under)
        last = rings[-1]
        e = [last[5], last[4], last[4] + drop, last[5] + drop]
        p.projected(e, under)
        p.projected(list(reversed(e)), under)
        hinge = Vector((0, st[0][0], st[0][2]))
        p.verts = [v - hinge for v in p.verts]
        p.origin = hinge
        return p

    def door(self, s):
        name = "door_l" if s > 0 else "door_r"
        p = Part(name, SUPER, SUPER_SIZE)
        y0, y1 = self.door_y
        a = self.section(*self.station_at(y0))
        b = self.section(*self.station_at(y1))
        idx = (1, 2, 3, 4) if s > 0 else (0, 7, 6, 5)   # sill, flank, shoulder and the window sill strip
        fa = [a[i] for i in idx]
        fb = [b[i] for i in idx]
        DOOR_IN = 0.06
        for k in range(3):
            q = [fa[k + 1], fa[k], fb[k], fb[k + 1]] if s > 0 else [fa[k], fa[k + 1], fb[k + 1], fb[k]]
            p.projected(q, self.map)
        zb, zt = max(fa[0].z, fb[0].z), min(fa[3].z, fb[3].z)
        xi = fa[1].x - s * DOOR_IN
        corners = [Vector((xi, y0, zb)), Vector((xi, y1, zb)), Vector((xi, y1, zt)), Vector((xi, y0, zt))]
        if s > 0:
            p.quad(corners[1], corners[0], corners[3], corners[2], "door_in", flip_u=True)
        else:
            p.quad(corners[0], corners[1], corners[2], corners[3], "door_in")
        for e0, e1, tile in ((fa[0], fb[0], "under"), (fb[0], fb[3], "paint"), (fa[3], fa[0], "paint"), (fb[3], fa[3], "paint")):
            i0, i1 = Vector((xi, e0.y, e0.z)), Vector((xi, e1.y, e1.z))
            q = [e0, e1, i1, i0]
            if s > 0:
                q.reverse()
            u0, v0, u1, v1 = p.rect(tile)
            p.face(q, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
        # door glass: windscreen base, roof front, roof over the door's rear edge, belt there
        c0, c1 = self.cab[0], self.cab[1]
        w = [Vector((s * self.cabin_x(y0), y0, self.glass_z(y0))),
             Vector((s * self.top_x(y0), y0, self.roof_z(y0)))]
        if y1 > c1[0] > y0:
            w.append(Vector((s * c1[1], c1[0], c1[2])))
        w.append(Vector((s * self.top_x(y1), y1, self.roof_z(y1))))
        w.append(Vector((s * self.cabin_x(y1), y1, self.glass_z(y1))))
        outer = list(reversed(w)) if s > 0 else w
        p.projected(outer, {"+x": self.glass, "-x": self.glass})
        inner = [q + Vector((-s * 0.03, 0, 0)) for q in reversed(outer)]
        p.projected(inner, {"+x": self.glass, "-x": self.glass})
        hinge = Vector((s * 0.88, y0, 0.0))
        p.verts = [v - hinge for v in p.verts]
        p.origin = hinge
        return p

    def wheel(self, front, s):
        name = "wheel_%s%s" % ("f" if front else "r", "l" if s > 0 else "r")
        p = Part(name, SUPER, SUPER_SIZE)
        R = self.s["wheel_r"]
        Z = R
        wy = -AXLE_Y if front else AXLE_Y
        k = 10
        xo, xi = s * self.s["wheel_x"], s * (self.s["wheel_x"] - 0.24)
        pts = lambda x: [Vector((x, wy + math.cos(2 * math.pi * (i + 0.5) / k) * R,  # noqa: E731
                                 Z + math.sin(2 * math.pi * (i + 0.5) / k) * R)) for i in range(k)]
        outer, inner = pts(xo), pts(xi)
        u0, v0, u1, v1 = p.rect("tyre")
        cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
        face = outer if s > 0 else list(reversed(outer))
        p.face(face, [(cu + (q.y - wy) / R * (u1 - u0) / 2 * (1 if s > 0 else -1) * -1,
                       cv + (q.z - Z) / R * (v1 - v0) / 2) for q in face])
        for i in range(k):
            j = (i + 1) % k
            quad = [outer[i], outer[j], inner[j], inner[i]]
            if s > 0:
                quad.reverse()
            p.quad(*quad, "tread")
        hub = Vector((s * (self.s["wheel_x"] - 0.1), wy, Z))
        p.verts = [v - hub for v in p.verts]
        p.origin = hub
        return p

    def build(self):
        parts = [self.body(), self.door(1), self.door(-1), self.trunk()]
        parts += [self.wheel(f, s) for f in (True, False) for s in (1, -1)]
        return parts


def main():
    for kit in KITS_WANTED or list(SPECS):
        reset_scene()
        mat = atlas_material(kit, os.path.join(ROOT, "models", "env", kit + "_atlas.png"))
        export(Car(kit).build(), mat, os.path.join(ROOT, "models", "env", kit + ".glb"))


if __name__ == "__main__":
    main()
