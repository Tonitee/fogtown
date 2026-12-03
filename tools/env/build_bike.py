"""Builds the city's shared bike and its docking station, exports
models/env/bike.glb.

    python3 tools/env/build_bike.py <repo_root>

The bike is an upright step-through city bike (the kind a bike-share fleet
uses): 26-inch wheels, a low swooping down tube so you step through instead
of swinging a leg over, swept-back bars, a sprung saddle, full fenders, a
chain guard, a frame-mounted wire basket and a rear rack. 1.75 m long,
1.10 m wheelbase, saddle top 0.90 m. Original design, no real brand.

Blender coordinates: front of the bike toward -Y, Z up, the rider's left
on +X (Godot: front +Z, left +X). The origin is on the ground on the
centre line, about midway between the hubs.

Objects (the game moves the animated ones about their origins):
  bike_frame     frame, saddle, rack, rear fender, chain guard, lamps (paint mask)
  bike_basket    wire basket on the head tube (cut-out)
  bike_steer     fork, front fender, stem, bars and grips; origin on the
                 steering axis at the bottom of the head tube. Turns about
                 the head-tube axis (STEER_AXIS below).
  bike_whl       one wheel (tyre, rim, spokes, hub), origin at the hub,
                 rolls about X. Used front and back. (Not "*_wheel":
                 Godot would import that as a VehicleWheel3D.)
  bike_crank     chainring and both crank arms, origin at the bottom
                 bracket, spins about X. At angle 0 the left arm (+X)
                 points straight up and the right arm (-X, chain side) down.
  bike_pedal     one pedal, origin at its spindle; the game hangs one on
                 each crank end and keeps it level.
  bike_kick      side stand on the left, origin at its pivot; folds up
                 along the chain stay when you ride.
  dock_post      one docking bollard, origin on the ground at its foot,
                 face toward -Y (the bike's front wheel rolls up to it)
  dock_plinth    the concrete strip with a wheel channel in front of a post
  dock_totem     station totem with the map, pay screen and roof sign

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
    import bpy  # noqa: E402,F401
    from mathutils import Vector  # noqa: E402
except ImportError:
    from glbkit import Vector  # noqa: E402

from layout import BIKE, BIKE_SIZE  # noqa: E402
from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402

# ---------------------------------------------------------------- geometry
# (all Blender coordinates, metres). Keep in sync with scripts/vehicles/bike.gd.
WHEEL_R = 0.34                 # tyre outer radius (26 x 1.75)
REAR_HUB = Vector((0, 0.56, WHEEL_R))
FRONT_HUB = Vector((0, -0.54, WHEEL_R))
BB = Vector((0, 0.10, 0.29))   # bottom bracket
CRANK = 0.17                   # crank length
PEDAL_X = 0.155                # pedal spindle centre, either side
SADDLE = Vector((0, 0.32, 0.90))
HEAD_LO = Vector((0, -0.405, 0.66))    # head tube bottom = steering pivot
HEAD_HI = Vector((0, -0.355, 0.80))
STEER_AXIS = (HEAD_HI - HEAD_LO).normalized()
GRIP = Vector((0.27, -0.17, 1.03))     # left grip centre (+X); right is mirrored
KICK_PIVOT = Vector((0.07, 0.24, 0.30))


def P(x, y, z):
    return Vector((x, y, z))


def _perp(d):
    a = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    u = d.cross(a).normalized()
    return u, d.cross(u).normalized()


def tube(part, pts, r, tile, sides=6, caps=True):
    """A round tube along a polyline (rings follow the bends)."""
    pts = [Vector(p) for p in pts]
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            d = (pts[1] - p).normalized()
        elif i == len(pts) - 1:
            d = (p - pts[i - 1]).normalized()
        else:
            d = ((p - pts[i - 1]).normalized() + (pts[i + 1] - p).normalized()).normalized()
        u, v = _perp(d)
        rings.append([p + (u * math.cos(2 * math.pi * k / sides) + v * math.sin(2 * math.pi * k / sides)) * r
                      for k in range(sides)])
    # keep successive rings from twisting: rotate each to best match the last
    for i in range(1, len(rings)):
        prev = rings[i - 1][0]
        best = min(range(sides), key=lambda k: (rings[i][k] - prev).length)
        rings[i] = rings[i][best:] + rings[i][:best]
    part.loft(rings, tile, cap_top=tile if caps else None, cap_bottom=tile if caps else None)


def bezier(a, b, c, n=6):
    a, b, c = Vector(a), Vector(b), Vector(c)
    return [a * (1 - t) ** 2 + b * (2 * t * (1 - t)) + c * t * t for t in (i / n for i in range(n + 1))]


def box(part, center, size, tile):
    c, s = Vector(center), Vector(size) * 0.5
    part.box(c - s, c + s, {k: tile for k in ("+x", "-x", "+y", "-y", "+z", "-z")})


def arc(cx, cy, cz, r, a0, a1, n):
    """Points on a circle in the Y-Z plane (a = 0 points back +Y, up is +pi/2)."""
    return [P(cx, cy + math.cos(a) * r, cz + math.sin(a) * r)
            for a in (a0 + (a1 - a0) * i / n for i in range(n + 1))]


def fender(part, hub, a0, a1, tile):
    """Curved mudguard over a wheel: a shallow U channel."""
    rings = []
    for p in arc(0, hub.y, hub.z, WHEEL_R + 0.035, a0, a1, 8):
        out = (p - P(0, hub.y, hub.z)).normalized()
        rings.append([p + P(-0.035, 0, 0) - out * 0.02, p + P(-0.03, 0, 0), p + P(0.03, 0, 0), p + P(0.035, 0, 0) - out * 0.02])
    part.loft(rings, tile, closed=False)
    # underside, so it doesn't vanish when seen from below / the back
    part.loft([list(reversed(r)) for r in rings], tile, closed=False)


def new(name):
    return Part(name, BIKE, BIKE_SIZE)


# ---------------------------------------------------------------- bike
def bike_frame():
    p = new("bike_frame")
    T = "paint"
    seat_top = BB + (SADDLE - BB) * 0.84            # where the seat post enters
    # step-through down tube: head tube, swoop low, into the bottom bracket
    tube(p, bezier(HEAD_LO + STEER_AXIS * 0.04, P(0, -0.20, 0.30), BB + P(0, -0.02, 0.0), 6), 0.024, T)
    # a second, thinner tube above it (classic "mixte"-ish stiffener)
    tube(p, bezier(HEAD_LO + STEER_AXIS * 0.12, P(0, -0.10, 0.50), seat_top + P(0, -0.02, -0.18), 6), 0.016, T)
    tube(p, [HEAD_LO, HEAD_HI], 0.03, T)             # head tube
    tube(p, [BB, seat_top], 0.022, T)                # seat tube
    for s in (1, -1):
        x = 0.06 * s
        tube(p, [BB + P(x * 0.5, 0, 0), REAR_HUB + P(x, 0, 0)], 0.012, T, 5)         # chain stays
        tube(p, [seat_top + P(x * 0.4, 0.0, -0.02), REAR_HUB + P(x, 0, 0)], 0.011, T, 5)   # seat stays
    box(p, BB, (0.09, 0.05, 0.05), "steel")          # bottom bracket shell
    # seat post and the sprung saddle
    tube(p, [seat_top, SADDLE + P(0, 0.0, -0.06)], 0.013, "steel", 5)
    for s in (1, -1):    # coil springs under the back of the saddle
        tube(p, [SADDLE + P(0.05 * s, 0.07, -0.08), SADDLE + P(0.05 * s, 0.07, -0.02)], 0.012, "black", 5)
    rings = []
    for y, hw, dz in ((-0.12, 0.025, 0.0), (-0.04, 0.04, 0.0), (0.04, 0.085, 0.005), (0.1, 0.095, 0.0), (0.12, 0.07, -0.01)):
        c = SADDLE + P(0, y, dz)
        rings.append([c + P(-hw, 0, -0.04), c + P(hw, 0, -0.04), c + P(hw, 0, 0), c + P(-hw, 0, 0)])
    rings2 = [[r[1], r[2], r[3], r[0]] for r in rings]   # rotate so tile wraps nicely
    p.loft(rings2, "saddle", cap_top="saddle", cap_bottom="saddle")
    # rear rack over the back wheel
    rz = 0.76
    for s in (1, -1):
        x = 0.07 * s
        tube(p, [P(x, 0.38, rz), P(x, 0.82, rz)], 0.008, "steel", 4)
        tube(p, [P(x, 0.78, rz), REAR_HUB + P(x, 0.02, 0)], 0.008, "steel", 4)
    for y in (0.46, 0.58, 0.70, 0.82):
        tube(p, [P(-0.07, y, rz), P(0.07, y, rz)], 0.007, "steel", 4, caps=False)
    tube(p, [P(0, 0.38, rz), seat_top + P(0, 0.0, -0.06)], 0.008, "steel", 4)
    box(p, P(0, 0.84, rz - 0.04), (0.08, 0.01, 0.05), "reflector")
    fender(p, REAR_HUB, -0.2, math.pi * 0.75, "paint")
    # chain guard on the right (-X): a flat plate over the chain run
    g0, g1 = BB + P(-0.075, -0.03, 0), REAR_HUB + P(-0.075, 0, 0)
    up = P(0, 0, 0.065)
    p.quad(g1 - up, g0 - up, g0 + up + P(0, -0.05, 0.02), g1 + up, "guard")       # outside (seen from the right)
    p.quad(g0 - up, g1 - up, g1 + up, g0 + up + P(0, -0.05, 0.02), "guard", flip_u=True)
    # front lamp on the basket bracket
    lamp = HEAD_HI + P(0, -0.37, 0.02)     # clipped to the front of the basket
    box(p, lamp, (0.07, 0.06, 0.06), "black")
    p.quad(lamp + P(0.03, -0.031, -0.025), lamp + P(-0.03, -0.031, -0.025), lamp + P(-0.03, -0.031, 0.025), lamp + P(0.03, -0.031, 0.025), "lamp")
    # basket bracket (the basket sits on the frame, not the bars)
    tube(p, [HEAD_HI + P(0, -0.02, 0.0), HEAD_HI + P(0, -0.12, -0.03)], 0.012, "steel", 4)
    return p


def bike_basket():
    p = new("bike_basket")
    c = HEAD_HI + P(0, -0.22, 0.08)
    w, d, h = 0.34, 0.26, 0.22
    x0, x1, y0, y1, z0, z1 = c.x - w / 2, c.x + w / 2, c.y - d / 2, c.y + d / 2, c.z - h / 2, c.z + h / 2
    sides = [
        (P(x0, y0, z0), P(x1, y0, z0), P(x1, y0, z1), P(x0, y0, z1)),
        (P(x1, y1, z0), P(x0, y1, z0), P(x0, y1, z1), P(x1, y1, z1)),
        (P(x1, y0, z0), P(x1, y1, z0), P(x1, y1, z1), P(x1, y0, z1)),
        (P(x0, y1, z0), P(x0, y0, z0), P(x0, y0, z1), P(x0, y1, z1)),
        (P(x0, y1, z0), P(x1, y1, z0), P(x1, y0, z0), P(x0, y0, z0)),
    ]
    for q in sides:    # both faces of every wire panel
        p.quad(*q, "basket")
        p.quad(q[1], q[0], q[3], q[2], "basket")
    return p


def bike_steer():
    p = new("bike_steer")
    o = HEAD_LO
    p.origin = o
    T = "paint"
    # fork: from the crown down to the hub, with a forward rake at the tips
    crown = P(0, 0, 0)
    for s in (1, -1):
        x = 0.05 * s
        tip = FRONT_HUB - o + P(x, 0, 0)
        tube(p, bezier(crown + P(x * 0.6, 0, 0), crown - STEER_AXIS * 0.2 + P(x, 0, 0), tip, 4), 0.013, T, 5)
    box(p, crown + P(0, 0, -0.01), (0.12, 0.05, 0.04), T)
    # stem up through the head tube, then forward and up to the bars
    top = HEAD_HI - o + STEER_AXIS * 0.14
    tube(p, [crown, top], 0.014, "steel", 5)
    clamp = top + P(0, -0.03, 0.03)
    tube(p, [top, clamp], 0.013, "steel", 5)
    # swept-back "north road" bars: out from the clamp, sweep back to the grips
    g = GRIP - o
    for s in (1, -1):
        gs = P(g.x * s, g.y, g.z)
        tube(p, bezier(clamp, clamp + P(0.18 * s, -0.02, 0.0), gs + P(-0.04 * s, -0.06, 0), 4) + [gs + P(-0.04 * s, -0.01, 0)],
             0.011, "steel", 5, caps=False)
        tube(p, [gs + P(-0.05 * s, -0.012, 0), gs + P(0.06 * s, 0.012, 0)], 0.017, "black", 6)   # grip
        # brake lever under the grip
        tube(p, [gs + P(-0.05 * s, -0.03, 0.005), gs + P(0.05 * s, -0.035, -0.02)], 0.006, "black", 4)
    tube(p, [clamp + P(0.06, -0.01, 0.015), clamp + P(0.06, -0.01, 0.035)], 0.016, "steel", 6)   # bell
    fender(p, FRONT_HUB - o, math.pi * 0.25, math.pi * 1.05, "paint")
    return p


def bike_whl():
    p = new("bike_whl")
    p.origin = P(0, 0, 0)
    n = 16
    # tyre: a 16-sided ring with a 4-sided cross-section
    rings = []
    for k in range(5):
        a = 2 * math.pi * k / 4
        rr = WHEEL_R - 0.022 + math.cos(a) * 0.022
        xx = math.sin(a) * 0.022
        rings.append([P(xx, math.cos(2 * math.pi * i / n) * rr, math.sin(2 * math.pi * i / n) * rr) for i in range(n)])
    # loft around the cross-section: rings[k] are hoops; faces between hoops
    for k in range(4):
        a, b = rings[k], rings[k + 1]
        for i in range(n):
            j = (i + 1) % n
            q = (a[i], a[j], b[j], b[i])
            if k % 2 == 0:
                p.quad(q[0], q[1], q[2], q[3], "tread" if k == 0 else "tyre")
            else:
                p.quad(q[0], q[1], q[2], q[3], "tyre")
    # the cut-out face (rim + spokes) on both sides
    R = WHEEL_R
    for x, flip in ((0.012, False), (-0.012, True)):
        a, b, c, d = P(x, R, -R), P(x, -R, -R), P(x, -R, R), P(x, R, R)
        if flip:
            p.quad(b, a, d, c, "spokes")
        else:
            p.quad(a, b, c, d, "spokes")
    tube(p, [P(-0.05, 0, 0), P(0.05, 0, 0)], 0.022, "steel", 6)   # hub + axle nuts
    return p


def bike_crank():
    p = new("bike_crank")
    p.origin = BB
    R = 0.1
    # chainring on the right (-X), cut-out, both faces
    x = -0.06
    a, b, c, d = P(x, R, -R), P(x, -R, -R), P(x, -R, R), P(x, R, R)
    p.quad(b, a, d, c, "chainring")
    p.quad(a, b, c, d, "chainring")
    # crank arms: angle 0 = left arm (+X) straight up, right arm down
    for s, dz in ((1, 1), (-1, -1)):
        xx = 0.075 * s
        tube(p, [P(xx, 0, 0), P(xx + 0.03 * s, 0, CRANK * dz)], 0.012, "steel", 5)
    tube(p, [P(-0.075, 0, 0), P(0.075, 0, 0)], 0.015, "steel", 6, caps=False)
    return p


def bike_pedal():
    p = new("bike_pedal")
    p.origin = P(0, 0, 0)
    box(p, P(0, 0, 0), (0.085, 0.09, 0.022), "black")
    tube(p, [P(-0.05, 0, 0), P(0.05, 0, 0)], 0.007, "steel", 4, caps=False)
    for y in (-0.046, 0.046):
        box(p, P(0, y, 0), (0.07, 0.006, 0.012), "reflector")
    return p


def bike_kick():
    """Side stand, deployed: from the pivot down and back to the ground."""
    p = new("bike_kick")
    p.origin = KICK_PIVOT
    foot = P(0.12, 0.12, -KICK_PIVOT.z + 0.01)
    tube(p, [P(0, 0, 0), foot], 0.011, "steel", 5)
    box(p, foot + P(0, 0, 0.004), (0.05, 0.035, 0.012), "black")
    return p


# ---------------------------------------------------------------- dock
def dock_post():
    """A bollard, 0.25 wide, 0.95 tall, a sloped top facing the bike."""
    p = new("dock_post")
    w, d, h = 0.25, 0.18, 0.95
    x0, x1, y0, y1 = -w / 2, w / 2, -d / 2, d / 2
    hf = h - 0.06    # the front edge is a bit lower: sloped cap
    face = (P(x1, y0, 0), P(x0, y0, 0), P(x0, y0, hf), P(x1, y0, hf))   # faces -Y... see below
    # front (facing -Y, toward the arriving bike)
    p.quad(P(x0, y0, 0), P(x1, y0, 0), P(x1, y0, hf), P(x0, y0, hf), "post")
    p.quad(P(x1, y1, 0), P(x0, y1, 0), P(x0, y1, h), P(x1, y1, h), "post_side")
    p.face([P(x1, y0, 0), P(x1, y1, 0), P(x1, y1, h), P(x1, y0, hf)],
           _uv(p, "post_side", [(0, 0), (1, 0), (1, 1), (0, 0.94)]))
    p.face([P(x0, y1, 0), P(x0, y0, 0), P(x0, y0, hf), P(x0, y1, h)],
           _uv(p, "post_side", [(0, 0), (1, 0), (1, 0.94), (0, 1)]))
    p.quad(P(x0, y0, hf), P(x1, y0, hf), P(x1, y1, h), P(x0, y1, h), "dark")
    del face
    return p


def _uv(part, tile, fr):
    u0, v0, u1, v1 = part.rect(tile)
    return [(u0 + (u1 - u0) * a, v0 + (v1 - v0) * b) for a, b in fr]


def dock_plinth():
    """Concrete strip 0.5 x 2.0 m, 6 cm high, in front of a post (toward -Y)."""
    p = new("dock_plinth")
    y0, y1 = -2.0, -0.05
    hgt = 0.06
    p.quad(P(-0.25, y1, hgt), P(0.25, y1, hgt), P(0.25, y0, hgt), P(-0.25, y0, hgt), "plinth")
    p.box(P(-0.25, y0, 0), P(0.25, y1, hgt), {"+x": "concrete", "-x": "concrete", "-y": "concrete"})
    return p


def dock_totem():
    """Totem 0.62 wide, 0.3 deep, 2.1 tall with a roof sign, face toward -Y."""
    p = new("dock_totem")
    w, d, h = 0.62, 0.3, 2.1
    x0, x1, y0, y1 = -w / 2, w / 2, -d / 2, d / 2
    p.box(P(x0, y0, 0), P(x1, y1, h), {"-y": "totem", "+y": "totem", "+x": "totem_side", "-x": "totem_side", "+z": "dark"})
    # roof sign, cantilevered both ways
    p.box(P(-0.55, -0.06, h), P(0.55, 0.06, h + 0.3), {"-y": "header", "+y": "header", "+x": "dark", "-x": "dark", "+z": "dark", "-z": "dark"})
    p.box(P(-0.4, -0.25, -0.0), P(0.4, 0.25, 0.08), {"+z": "concrete", "+x": "concrete", "-x": "concrete", "+y": "concrete", "-y": "concrete"})
    return p


def main():
    reset_scene()
    atlas = os.path.join(ROOT, "models", "env", "bike_atlas.png")
    mat = atlas_material("bike", atlas)
    parts = [bike_frame(), bike_basket(), bike_steer(), bike_whl(), bike_crank(), bike_pedal(), bike_kick(),
             dock_post(), dock_plinth(), dock_totem()]
    export(parts, mat, os.path.join(ROOT, "models", "env", "bike.glb"))


if __name__ == "__main__":
    main()
