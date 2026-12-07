"""Builds hideout 5, Edifício Aurora (a 60s downtown block: betting shop,
stash and garage on the ground floor, the crew's barracks on the 1st, the
card den and packing room on the 2nd, O Doutor's penthouse on the 3rd, a
roof with a marksman), and exports models/env/aurora.glb. Also writes
scripts/raid/aurora_spots.gd with every door, prop and loot spot.

    python3 tools/env/build_aurora.py <repo_root>

Plan: /mnt/project-files/raids/hideout5_edificio_aurora_v1.png (approved
2026-12-07). Plan metres: px 0..20 along the street front (Avenida), py 0..12
from the back wall (py 0, the courtyard side) to the street front (py 12); the
courtyard is py -4..0, the back lane and the lower neighbour px -5..0.
Blender: x = px - 10, y = 4 - py, so the front faces -Y (Godot +Z).

The stairs are a dog-leg in the stairwell (px 8..10.6, py 0..4.85): a west
flight up to a half landing at the back, an east flight up to the next floor,
a spine wall between them. The ramps under the steps are collision only.

Meshes are split per level (aurora_<part>_<level>) so each level's lights
stay within the renderer's 8 lights per mesh.
"""
import math
import os
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

try:
    import bpy  # noqa: F401
    from mathutils import Vector
except ImportError:
    bpy = None
    from glbkit import Vector

import build_hideout as bh  # noqa: E402
from layout import AURORA, AURORA_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402

LV = [0.08, 3.38, 6.68, 9.98]   # floor tops: ground, 1st, 2nd, 3rd
ROOF = 13.28                    # roof top
SLAB = 0.3
PARAPET = ROOF + 1.0
NB_ROOF = ROOF - 1.0            # the neighbour's roof, a metre lower
OUT_T = 0.25
IN_T = 0.15
DOOR_H = 2.1
YARD = 3.0                      # courtyard wall height
SW = (8.0, 10.6)                # stairwell px
SPINE = 9.3
LAND = (0.0, 1.05)              # half landing py
STEP_TOP = 4.85                 # the flights end here (py)
FE = (12.8, 18.8)               # fire escape px
FE_IN, FE_OUT = -1.2, -2.2      # walkway / flight strips (py)
NAMES = ["g", "1", "2", "3", "r"]

SPOTS = {}
DOORS = []


def ceil_z(i):
    return (LV[i + 1] if i < 3 else ROOF) - SLAB


def B(px, py, z=0.0):
    return Vector((px - 10.0, 4.0 - py, z))


def G(px, py, z=0.0):
    """Plan point -> Godot local (x, y, z)."""
    return (round(px - 10.0, 3), round(z, 3), round(py - 4.0, 3))


bh.B = B
bh.G = G
pbox, wall, cyl, wall_card = bh.pbox, bh.wall, bh.cyl, bh.wall_card


def spot(name, px, py, z, yaw=None):
    SPOTS[name] = G(px, py, z) if yaw is None else [G(px, py, z), round(yaw, 4)]


# ------------------------------------------------------------------ bands
def PL(z0, z1):
    return [(z0, z1, "plaster")]


def TI(z0, z1):
    return [(z0, z0 + 1.6, "wtile"), (z0 + 1.6, z1, "plaster")]


def WD(z0, z1):
    return [(z0, z0 + 1.0, "wainscot"), (z0 + 1.0, z0 + 1.1, "trim"), (z0 + 1.1, z1, "plaster")]


def WP(z0, z1):
    return [(z0, z0 + 1.0, "wainscot"), (z0 + 1.0, z0 + 1.1, "trim"), (z0 + 1.1, z1, "wallpaper")]


def CO(z0, z1):
    return [(z0, z1, "concrete")]


def LB(z0, z1):
    return [(z0, z0 + 1.2, "ext_base"), (z0 + 1.2, z1, "plaster")]


def BR(z0, z1):
    return [(z0, z1, "brick")]


def EXT(z0, z1):
    out = []
    if z0 < 0.8:
        out.append((z0, min(z1, 0.8), "ext_base"))
    if z1 > 0.8:
        out.append((max(z0, 0.8), z1, "ext"))
    return out


def door(name, kind, axis, line, a, b, z, swing=1.6, open_dir=1, locked=False, height=DOOR_H):
    """Doorway a..b along the run at floor z; leaf hinged at a (see build_hideout.door)."""
    if axis == "x":
        hinge, yaw = G(a, line, z), 0.0
    else:
        hinge, yaw = G(line, a, z), -math.pi / 2
    DOORS.append({"name": name, "kind": kind, "hinge": hinge, "yaw": round(yaw, 4), "width": round(b - a, 3),
                  "height": height, "open": open_dir * swing, "locked": locked})
    return (a, b, z - 0.01, z + height)


def win(a, b, z, sill=0.9, top=2.4):
    return (a, b, z + sill, z + top)


def pane(p, axis, line, a, b, z0, z1, tile, t=0.04):
    if axis == "x":
        pbox(p, a, line - t / 2, b, line + t / 2, z0, z1, {"n": tile, "s": tile}, split=False)
    else:
        pbox(p, line - t / 2, a, line + t / 2, b, z0, z1, {"w": tile, "e": tile}, split=False)


# ------------------------------------------------------------------ shell, per level
def outer(p, axis, line, u0, u1, z0, z1, inner, openings=(), outside=1, panes=(), jamb="ext"):
    """Outside wall segment: outside=+1 when the outside is on the hi side."""
    t0, t1 = (0.0, OUT_T) if outside > 0 else (-OUT_T, 0.0)
    lo, hi = (inner, EXT(z0, z1)) if outside > 0 else (EXT(z0, z1), inner)
    wall(p, axis, line, u0, u1, z0, z1, lo, hi, openings, t0, t1, jamb=jamb)
    for (a, b, w0, w1), tile in panes:
        off = (OUT_T * 0.5) * outside
        pane(p, axis, line + off, a, b, w0, w1, tile)


def slabs(p, i, rooms):
    """Floor slab of level i: rooms = [(px0, py0, px1, py1, tile)]."""
    z = LV[i]
    for px0, py0, px1, py1, tile in rooms:
        if i == 0:
            pbox(p, px0, py0, px1, py1, 0.0, z, {"t": tile})
        else:
            pbox(p, px0, py0, px1, py1, z - SLAB, z, {"t": tile, "b": "ceiling"})


def upq(rp, a, b, c, d, tile="dark"):
    """A ramp quad wound to face up, whatever order the corners come in
    (a quad facing down is a hole for the navmesh and for one-sided
    collision)."""
    ux, uy = b[0] - a[0], b[1] - a[1]
    vx, vy = c[0] - b[0], c[1] - b[1]
    if ux * vy - uy * vx < 0:
        a, b, c, d = d, c, b, a
    rp.quad(a, b, c, d, tile)


def stair_core(p, dc, rp, i):
    """Stairwell walls of level i, the dead lift, the spine, the flights up
    to the next level (i = 3: up to the roof)."""
    z0 = LV[i]
    z1 = LV[i + 1] if i < 3 else ROOF
    zc = ceil_z(i)
    # west wall px 8 (rooms on the other side) and the lift / stub wall px 10.6
    wall(p, "y", SW[0], 0, 5, z0, z1, PL(z0, zc) + [(zc, z1, "dark")], CO(z0, z1))
    wall(p, "y", SW[1], 2.2, STEP_TOP, z0, z1, CO(z0, z1), CO(z0, z1))
    # the dead lift: a solid shaft with its doors on the stub side
    pbox(p, SW[1], 0, 12, 2.2, z0, z1, {"s": "metal", "w": "concrete", "t": "concrete" if i == 3 else None})
    # spine wall between the two flights
    pbox(p, SPINE - 0.05, LAND[1], SPINE + 0.05, STEP_TOP, z0, z1, {"w": "concrete", "e": "concrete", "s": "concrete"})
    # half landing at the back
    zl = z0 + (z1 - z0) * 0.5
    pbox(p, SW[0], 0, SW[1], LAND[1], zl - 0.2, zl, {"t": "concrete", "b": "concrete", "s": "concrete"})
    # flights: steps (decor), ramps (collision)
    n = 10
    run = (STEP_TOP - LAND[1]) / n
    for k in range(n):
        # west flight: up from py STEP_TOP (z0) to the landing (zl)
        pyA1 = STEP_TOP - k * run
        zA = z0 + (k + 1) * (zl - z0) / n
        pbox(dc, SW[0] + 0.02, pyA1 - run, SPINE - 0.05, pyA1, zA - 0.04, zA, {"t": "concrete", "s": "concrete"}, split=False)
        pbox(dc, SW[0] + 0.02, pyA1 - run, SPINE - 0.05, pyA1, zA - (zl - z0) / n - 0.04, zA - 0.04, {"s": "dark"}, split=False)
        # east flight: up from the landing (zl) at py LAND[1] to STEP_TOP (z1)
        pyB0 = LAND[1] + k * run
        zB = zl + (k + 1) * (z1 - zl) / n
        pbox(dc, SPINE + 0.05, pyB0, SW[1] - 0.02, pyB0 + run, zB - 0.04, zB, {"t": "concrete", "n": "concrete"}, split=False)
        pbox(dc, SPINE + 0.05, pyB0, SW[1] - 0.02, pyB0 + run, zB - (z1 - zl) / n - 0.04, zB - 0.04, {"n": "dark"}, split=False)
    # undersides of the flights, seen from below
    dc.quad(B(SW[0], LAND[1], zl - 0.25), B(SPINE, LAND[1], zl - 0.25), B(SPINE, STEP_TOP, z0 - 0.05), B(SW[0], STEP_TOP, z0 - 0.05), "concrete")
    dc.quad(B(SPINE, LAND[1], zl - 0.25), B(SW[1], LAND[1], zl - 0.25), B(SW[1], STEP_TOP, z1 - 0.25), B(SPINE, STEP_TOP, z1 - 0.25), "concrete")
    # ramps: reach the landing / next floor a little early and run on flat
    e = 0.004
    upq(rp, B(SPINE, STEP_TOP + 0.3, z0 + e), B(SW[0], STEP_TOP + 0.3, z0 + e), B(SW[0], STEP_TOP, z0 + e), B(SPINE, STEP_TOP, z0 + e))
    upq(rp, B(SPINE, STEP_TOP, z0 + e), B(SW[0], STEP_TOP, z0 + e), B(SW[0], LAND[1] + 0.15, zl + e), B(SPINE, LAND[1] + 0.15, zl + e))
    upq(rp, B(SPINE, LAND[1] + 0.15, zl + e), B(SW[0], LAND[1] + 0.15, zl + e), B(SW[0], LAND[0] + 0.3, zl + e), B(SPINE, LAND[0] + 0.3, zl + e))
    upq(rp, B(SW[1], LAND[0] + 0.3, zl + e), B(SPINE, LAND[0] + 0.3, zl + e), B(SPINE, LAND[1] - 0.15, zl + e), B(SW[1], LAND[1] - 0.15, zl + e))
    upq(rp, B(SW[1], LAND[1] - 0.15, zl + e), B(SPINE, LAND[1] - 0.15, zl + e), B(SPINE, STEP_TOP - 0.2, z1 + e), B(SW[1], STEP_TOP - 0.2, z1 + e))
    upq(rp, B(SW[1], STEP_TOP - 0.2, z1 + e), B(SPINE, STEP_TOP - 0.2, z1 + e), B(SPINE, 5.3, z1 + e), B(SW[1], 5.3, z1 + e))
    bh.bulb(dc, 9.3, 0.5, zc, 0.35)
    SPOTS["stair_%s_bottom" % NAMES[i]] = G(8.7, 5.4, z0)
    SPOTS["stair_%s_landing" % NAMES[i]] = G(9.3, 0.55, zl)


def build_level_g(p, dc, rp):
    z, zc, z1 = LV[0], ceil_z(0), LV[1]
    slabs(p, 0, [(0, 0, 8, 6, "concrete"), (0, 6, 8, 12, "checker"), (8, 0, 12, 12, "lobby"), (12, 0, 20, 12, "concrete")])
    # ---- front (py 12)
    bet_door = door("bet_front", "wood", "x", 12, 3.0, 4.2, z, 1.6, 1)
    lobby_door = door("lobby_front", "wood", "x", 12, 9.2, 10.4, z, 1.6, 1)
    w1, w2 = win(0.4, 2.6, z, 0.7, 2.6), win(4.6, 7.6, z, 0.7, 2.6)
    outer(p, "x", 12, -OUT_T, 8, z, z1, WD(z, zc) + [(zc, z1, "dark")], [w1, bet_door, w2], 1,
          [(w1, "window"), (w2, "window")])
    outer(p, "x", 12, 8, 12, z, z1, LB(z, zc) + [(zc, z1, "dark")], [lobby_door, win(10.8, 11.6, z, 0.9, 2.6)], 1,
          [(win(10.8, 11.6, z, 0.9, 2.6), "window")])
    shutter = (13.8, 18.4, z - 0.01, z + 3.0)
    outer(p, "x", 12, 12, 20 + OUT_T, z, z1, CO(z, zc) + [(zc, z1, "dark")], [shutter], 1)
    SPOTS["shutter"] = [G(16.1, 12.0, z), 4.6, 3.0]
    # ---- back (py 0) on the courtyard
    stash_door = door("stash_yard", "metal", "x", 0, 2.0, 3.2, z, 1.6, -1, locked=True)
    garage_door = door("garage_yard", "metal", "x", 0, 18.6, 19.7, z, 1.6, -1, locked=True)
    outer(p, "x", 0, -OUT_T, 8, z, z1, CO(z, zc) + [(zc, z1, "dark")], [stash_door], -1)
    outer(p, "x", 0, 8, 12, z, z1, CO(z, z1), [], -1)
    outer(p, "x", 0, 12, 20 + OUT_T, z, z1, CO(z, zc) + [(zc, z1, "dark")], [win(13.2, 14.4, z, 1.6, 2.5), garage_door], -1,
          [(win(13.2, 14.4, z, 1.6, 2.5), "window_dk")])
    # ---- sides
    outer(p, "y", 0, 0, 12, z, z1, CO(z, zc) + [(zc, z1, "dark")], [], -1)
    outer(p, "y", 20, 0, 12, z, z1, CO(z, zc) + [(zc, z1, "dark")], [], 1)
    # ---- inner walls
    s_bet = door("stash_bet", "wood", "x", 6, 5.0, 6.0, z, 1.6, -1, locked=True)
    wall(p, "x", 6, 0, 8, z, zc, CO(z, zc), WD(z, zc), [s_bet])
    s_lob = door("stash_lobby", "wood", "y", 8, 5.1, 5.9, z, 1.6, -1)
    wall(p, "y", 8, 5, 6, z, zc, CO(z, zc), LB(z, zc), [s_lob])
    b_lob = door("bet_lobby", "wood", "y", 8, 9.0, 10.0, z, 1.6, -1, locked=True)
    wall(p, "y", 8, 6, 12, z, zc, WD(z, zc), LB(z, zc), [b_lob])
    g_lob = door("garage_lobby", "metal", "y", 12, 6.4, 7.4, z, 1.6, 1)
    wall(p, "y", 12, 2.2, 12, z, zc, LB(z, zc), CO(z, zc), [g_lob])
    wall(p, "y", 12, 0, 2.2, z, zc, CO(z, zc), CO(z, zc))
    # gap between ceiling and the 1st floor slab, not over the stairwell
    for a, b, c, d in [(0, 0, 8, 12), (8, STEP_TOP, 12, 12), (SW[1], 0, 12, STEP_TOP), (12, 0, 20, 12)]:
        pbox(p, a, b, c, d, zc, LV[1] - SLAB, {"b": "ceiling"})
    stair_core(p, dc, rp, 0)


def build_level(i, p, dc, rp):
    z, zc = LV[i], ceil_z(i)
    z1 = LV[i + 1] if i < 3 else ROOF
    hall = "lobby" if i == 3 else "concrete"
    # floor slabs (not over the stairwell)
    common = [(8, STEP_TOP, 12, 12, hall), (SW[1], 2.2, 12, STEP_TOP, hall)]
    if i == 1:
        rooms = [(0, 0, 8, 6, "boards"), (0, 6, 5, 12, "lino"), (5, 6, 8, 12, "checker"),
                 (12, 0, 20, 6, "boards"), (12, 6, 20, 12, "carpet")]
    elif i == 2:
        rooms = [(0, 0, 4, 5, "checker"), (4, 0, 8, 5, "concrete"), (0, 5, 8, 12, "carpet"),
                 (12, 0, 20, 6, "concrete"), (12, 6, 20, 12, "boards")]
    else:
        rooms = [(0, 0, 5, 4, "carpet"), (5, 0, 8, 4, "checker"), (0, 4, 8, 12, "boards"),
                 (12, 0, 20, 6, "carpet"), (12, 6, 20, 12, "terrace")]
    slabs(p, i, rooms + common)
    top = [(zc, z1, "dark")]
    # ---- front (py 12)
    if i == 1:
        ws = [win(0.8, 3.8, z), win(8.6, 11.4, z), win(13.0, 15.8, z), win(16.2, 19.0, z)]
        outer(p, "x", 12, -OUT_T, 5, z, z1, TI(z, zc) + top, [ws[0]], 1, [(ws[0], "window")])
        outer(p, "x", 12, 5, 8, z, z1, TI(z, zc) + top, [win(6.0, 7.2, z, 1.5, 2.3)], 1, [(win(6.0, 7.2, z, 1.5, 2.3), "window_dk")])
        outer(p, "x", 12, 8, 12, z, z1, CO(z, zc) + top, [ws[1]], 1, [(ws[1], "window_dk")])
        outer(p, "x", 12, 12, 20 + OUT_T, z, z1, PL(z, zc) + top, ws[2:], 1, [(ws[2], "window"), (ws[3], "window")])
    elif i == 2:
        ws = [win(0.8, 3.6, z), win(4.2, 7.0, z), win(8.6, 11.4, z), win(13.0, 15.8, z), win(16.2, 19.0, z)]
        outer(p, "x", 12, -OUT_T, 8, z, z1, WD(z, zc) + top, ws[:2], 1, [(ws[0], "window"), (ws[1], "window")])
        outer(p, "x", 12, 8, 12, z, z1, CO(z, zc) + top, [ws[2]], 1, [(ws[2], "window_dk")])
        outer(p, "x", 12, 12, 20 + OUT_T, z, z1, PL(z, zc) + top, ws[3:], 1, [(ws[3], "window"), (ws[4], "window")])
    else:
        ws = [win(0.8, 3.8, z, 0.5), win(4.2, 7.2, z, 0.5), win(8.6, 11.4, z)]
        outer(p, "x", 12, -OUT_T, 8, z, z1, WP(z, zc) + top, ws[:2], 1, [(ws[0], "window"), (ws[1], "window")])
        outer(p, "x", 12, 8, 12, z, z1, LB(z, zc) + top, [ws[2]], 1, [(ws[2], "window_dk")])
        # terrace: a parapet with a rail over the street
        pbox(p, 12, 12, 20 + OUT_T, 12 + OUT_T, z, z + 1.0, {"n": "ext", "s": "ext", "t": "trim", "e": "ext"})
    # ---- back (py 0): fire escape window px 15.4..17.8
    few = win(15.4, 17.8, z, 0.8)
    if i == 1:
        bw = [win(1.0, 3.0, z), win(4.8, 6.8, z)]
        outer(p, "x", 0, -OUT_T, 8, z, z1, PL(z, zc) + top, bw, -1, [(bw[0], "window_dk"), (bw[1], "window_dk")])
        outer(p, "x", 0, 12, 20 + OUT_T, z, z1, PL(z, zc) + top, [few], -1, [(few, "window_dk")])
    elif i == 2:
        outer(p, "x", 0, -OUT_T, 4, z, z1, TI(z, zc) + top, [win(1.2, 2.4, z, 1.6, 2.3)], -1, [(win(1.2, 2.4, z, 1.6, 2.3), "window_dk")])
        outer(p, "x", 0, 4, 8, z, z1, CO(z, zc) + top, [], -1)
        outer(p, "x", 0, 12, 20 + OUT_T, z, z1, CO(z, zc) + top, [few], -1, [(few, "window_dk")])
    else:
        bw = win(1.0, 3.2, z)
        outer(p, "x", 0, -OUT_T, 5, z, z1, WP(z, zc) + top, [bw], -1, [(bw, "window_dk")])
        outer(p, "x", 0, 5, 8, z, z1, TI(z, zc) + top, [], -1)
        outer(p, "x", 0, 12, 20 + OUT_T, z, z1, WP(z, zc) + top, [few], -1, [(few, "window_dk")])
        for k in range(7):                    # bars on the office window
            x = 15.55 + k * 0.33
            pbox(p, x - 0.02, -OUT_T - 0.08, x + 0.02, -OUT_T - 0.04, few[2], few[3], "metal", split=False)
    outer(p, "x", 0, 8, 12, z, z1, CO(z, z1), [], -1)
    # ---- sides
    inner_w = {1: TI, 2: TI, 3: WP}[i]
    outer(p, "y", 0, 0, 6 if i == 1 else 5, z, z1, (PL if i != 3 else WP)(z, zc) + top, [], -1)
    outer(p, "y", 0, 6 if i == 1 else 5, 12, z, z1, (inner_w if i == 1 else WD if i == 2 else WD)(z, zc) + top, [], -1)
    if i == 3:
        outer(p, "y", 20, 0, 6, z, z1, WP(z, zc) + top, [], 1)
        pbox(p, 20, 6, 20 + OUT_T, 12, z, z + 1.0, {"w": "ext", "e": "ext", "t": "trim"})
    else:
        outer(p, "y", 20, 0, 12, z, z1, PL(z, zc) + top, [], 1)
    # ---- inner walls
    if i == 1:
        dA = door("dormA", "wood", "y", 8, 5.0, 5.9, z, 1.6, -1)
        wall(p, "y", 8, 5, 6, z, zc, PL(z, zc), CO(z, zc), [dA])
        wall(p, "x", 6, 0, 8, z, zc, PL(z, zc), TI(z, zc))
        dK = door("kitchen", "wood", "y", 5, 10.8, 11.8, z, 1.6, -1)
        wall(p, "y", 5, 6, 12, z, zc, TI(z, zc), TI(z, zc), [dK])
        wall(p, "x", 8, 5, 8, z, zc, TI(z, zc), TI(z, zc), [(5.9, 7.1, z - 0.01, z + DOOR_H)])
        dL = door("laundry", "wood", "y", 8, 6.2, 7.2, z, 1.6, -1)
        dBa = door("bath", "wood", "y", 8, 9.0, 10.0, z, 1.6, -1)
        wall(p, "y", 8, 6, 12, z, zc, TI(z, zc), CO(z, zc), [dL, dBa])
        dB = door("dormB", "wood", "y", 12, 3.6, 4.6, z, 1.6, 1)
        wall(p, "y", 12, 2.2, 6, z, zc, CO(z, zc), PL(z, zc), [dB])
        dLo = door("lounge", "wood", "y", 12, 7.2, 8.2, z, 1.6, 1)
        wall(p, "y", 12, 6, 12, z, zc, CO(z, zc), PL(z, zc), [dLo])
        wall(p, "x", 6, 12, 20, z, zc, PL(z, zc), PL(z, zc))
    elif i == 2:
        dW = door("wc", "wood", "x", 5, 1.0, 2.0, z, 1.6, -1)
        dS = door("barstore", "wood", "x", 5, 6.0, 7.0, z, 1.6, -1, locked=True)
        wall(p, "x", 5, 0, 8, z, zc, CO(z, zc), WD(z, zc), [dW, dS])
        wall(p, "y", 4, 0, 5, z, zc, TI(z, zc), CO(z, zc))
        dC = door("den", "wood", "y", 8, 6.0, 7.0, z, 1.6, -1)
        wall(p, "y", 8, 5, 12, z, zc, WD(z, zc), CO(z, zc), [dC])
        dP = door("packing", "metal", "y", 12, 4.0, 5.0, z, 1.6, 1, locked=True)
        wall(p, "y", 12, 2.2, 6, z, zc, CO(z, zc), CO(z, zc), [dP])
        dR = door("radio", "wood", "y", 12, 9.0, 10.0, z, 1.6, 1)
        wall(p, "y", 12, 6, 12, z, zc, CO(z, zc), PL(z, zc), [dR])
        wall(p, "x", 6, 12, 20, z, zc, CO(z, zc), PL(z, zc))
    else:
        dBe = door("bedroom", "wood", "x", 4, 2.0, 3.0, z, 1.6, -1)
        dEn = door("ensuite", "wood", "x", 4, 6.0, 7.0, z, 1.6, -1)
        wall(p, "x", 4, 0, 8, z, zc, WP(z, zc), WP(z, zc), [dBe, dEn])
        wall(p, "y", 5, 0, 4, z, zc, WP(z, zc), TI(z, zc))
        dLg = door("penthouse", "wood", "y", 8, 6.5, 7.7, z, 1.6, -1, locked=True)
        wall(p, "y", 8, 5, 12, z, zc, WP(z, zc), LB(z, zc), [dLg])
        dT = door("terrace", "wood", "y", 12, 6.6, 7.6, z, 1.6, 1)
        wall(p, "y", 12, 6, 12, z, zc, LB(z, zc), EXT(z, zc), [dT])
        wall(p, "y", 12, 2.2, 6, z, zc, LB(z, zc), WP(z, zc))
        dO = door("office", "metal", "x", 6, 13.0, 14.0, z, 1.6, -1, locked=True)
        wall(p, "x", 6, 12, 20, z, zc, WP(z, zc), EXT(z, zc), [dO])
    # gap between ceiling and the slab above, not over the stairwell (or the terrace)
    over = [(0, 0, 8, 12), (8, STEP_TOP, 12, 12), (SW[1], 0, 12, STEP_TOP)]
    over.append((12, 0, 20, 6) if i == 3 else (12, 0, 20, 12))
    for a, b, c, d in over:
        pbox(p, a, b, c, d, zc, z1 - SLAB, {"b": "ceiling"})
    stair_core(p, dc, rp, i)


def build_roof(p, dc, rp):
    z = ROOF
    # roof slab, not over the stairwell (its hut) or the terrace
    for a, b, c, d in [(0, 0, 8, 12), (8, 5.2, 12, 12), (SW[1], 0, 12, 5.2), (12, 0, 20, 6)]:
        pbox(p, a, b, c, d, z - SLAB, z, {"t": "roof", "b": "ceiling"})
    # parapet round the edge (gap for the plank on the west side, the fire escape at the back)
    pbox(p, -OUT_T, 12, 12, 12 + OUT_T, z, PARAPET, {"n": "ext", "s": "ext", "t": "trim", "w": "ext"})
    pbox(p, 12, 6, 20 + OUT_T, 6 + 0.2, z, PARAPET, {"n": "ext", "s": "ext", "t": "trim", "e": "ext"})
    pbox(p, -OUT_T, -OUT_T, 17.8, 0, z, PARAPET, {"n": "ext", "s": "ext", "t": "trim", "w": "ext"})
    pbox(p, 18.7, -OUT_T, 20 + OUT_T, 0, z, PARAPET, {"n": "ext", "s": "ext", "t": "trim", "e": "ext"})
    pbox(p, 20, 0, 20 + OUT_T, 6, z, PARAPET, {"w": "ext", "e": "ext", "t": "trim"})
    pbox(p, -OUT_T, 0, 0, 6.3, z, PARAPET, {"w": "ext", "e": "ext", "t": "trim"})
    pbox(p, -OUT_T, 7.3, 0, 12, z, PARAPET, {"w": "ext", "e": "ext", "t": "trim"})
    # the stair hut over the stairwell: door at py 5.2 on the east half
    hz = z + 2.6
    wall(p, "y", SW[0] - 0.0, 0, 5.2, z, hz, CO(z, hz), EXT(z, hz), [], -IN_T, 0.0)
    wall(p, "y", 12, 0, 5.2, z, hz, CO(z, hz), EXT(z, hz), [], 0.0, IN_T)
    wall(p, "x", 0, SW[0] - IN_T, 12 + IN_T, z, hz, EXT(z, hz), CO(z, hz), [], -IN_T, 0.0)
    hut_door = door("roof", "metal", "x", 5.2, 9.4, 10.4, z, 1.6, 1)
    wall(p, "x", 5.2, SW[0] - IN_T, 12 + IN_T, z, hz, CO(z, hz), EXT(z, hz), [hut_door], 0.0, IN_T)
    pbox(p, SW[0] - IN_T, -IN_T, 12 + IN_T, 5.2 + IN_T, hz, hz + 0.2, {"t": "roof", "b": "ceiling", "n": "ext", "s": "ext", "w": "ext", "e": "ext"})
    pbox(p, SW[0], STEP_TOP - 0.2, SW[1], 5.2, z - SLAB, z, {"t": "concrete"})     # top landing in the hut
    pbox(p, SW[1], 2.2, 12, 5.2, z - SLAB, z, {"t": "concrete"})
    pbox(p, SW[1], 0, 12, 2.2, z, z + 1.6, {"t": "metal", "s": "metal", "w": "metal"})    # lift motor room
    # a rail round the stair shaft's west half (no floor over the top flight)
    pbox(p, SW[0], STEP_TOP - 0.25, SPINE, STEP_TOP - 0.2, z, z + 1.0, "metal", split=False)
    # top of the stairwell walls (spine to the hut ceiling)
    pbox(p, SPINE - 0.05, LAND[1], SPINE + 0.05, STEP_TOP - 0.25, z, hz, {"w": "concrete", "e": "concrete"})
    SPOTS["roof_hut"] = G(9.9, 5.8, z)


def build_courtyard(p, dc):
    # paving, the walls (3 m), the gate to the back lane
    pbox(p, 0, -4.0, 20, 0, -0.1, 0.0, {"t": "concrete"})
    gate = door("yard_gate", "metal", "y", 0, -2.6, -1.4, 0.0, 1.6, 1, locked=True)
    wall(p, "y", 0, -4.0, 0, 0.0, YARD, EXT(0, YARD), BR(0, YARD), [gate], -OUT_T, 0.0, jamb="brick")
    wall(p, "y", 20, -4.0, 0, 0.0, YARD, BR(0, YARD), EXT(0, YARD), [], 0.0, OUT_T, jamb="brick")
    wall(p, "x", -4.0, -OUT_T, 20 + OUT_T, 0.0, YARD, EXT(0, YARD), BR(0, YARD), [], -OUT_T, 0.0, jamb="brick")
    for x in (-OUT_T, 20):
        pbox(p, x, -4.0 - OUT_T, x + OUT_T, 0, YARD, YARD + 0.08, {"t": "trim"})
    pbox(p, -OUT_T, -4.0 - OUT_T, 20 + OUT_T, -4.0, YARD, YARD + 0.08, {"t": "trim"})
    # back lane and the lower neighbour (px -5..0): its roof is the way to the plank
    pbox(p, -5.0, -4.0, 0.0 - OUT_T, 12 + OUT_T + 2.0, -0.1, 0.0, {"t": "concrete"})
    nb = (-5.0, 0.0, -OUT_T, 12.0)
    pbox(p, nb[0], nb[1], nb[2], nb[3], 0.0, NB_ROOF, {"n": "brick", "s": "ext", "w": "ext", "t": "roof"})
    pbox(p, nb[0], nb[3] - 0.25, nb[2], nb[3], NB_ROOF, NB_ROOF + 0.4, {"t": "trim", "n": "ext", "s": "ext"})
    for k in range(4):                         # neighbour windows on the street side (shut)
        pane(p, "x", nb[3] + 0.01, -4.6, -0.6, 1.0 + k * 3.2, 2.6 + k * 3.2, "window_dk")
    # steel ladder up the neighbour's back wall
    for x in (-3.3, -2.8):
        pbox(dc, x - 0.03, -0.08, x + 0.03, -0.02, 0.3, NB_ROOF + 0.9, "metal", split=False)
    for k in range(int(NB_ROOF / 0.3)):
        pbox(dc, -3.3, -0.07, -2.8, -0.04, 0.3 + k * 0.3, 0.33 + k * 0.3, "metal", split=False)
    SPOTS["nb_ladder"] = G(-3.05, -0.45, 0.0)
    SPOTS["nb_roof"] = G(-3.05, 0.9, NB_ROOF)
    # the plank from the neighbour's roof up through the parapet gap
    a0, a1 = B(-2.2, 6.4, NB_ROOF + 0.02), B(-2.2, 7.2, NB_ROOF + 0.02)
    b0, b1 = B(0.6, 6.4, ROOF + 0.02), B(0.6, 7.2, ROOF + 0.02)
    for pp in (p, dc):
        pp.quad(a1, a0, b0, b1, "wood")
    SPOTS["plank"] = G(-0.8, 6.8, ROOF - 0.5)


def build_fire_escape(p, dc, rp):
    """Steel balconies at the 1st..3rd floors and the roof, flights between
    them on the outer strip (all rising east), a drop ladder that's pulled up."""
    x0, x1 = FE
    for i in (1, 2, 3):
        z = LV[i]
        # walkway (inner strip), a little platform at the east end where the flight arrives
        pbox(p, x0, FE_IN, x1, -OUT_T, z - 0.06, z, {"t": "metal", "b": "metal", "n": "metal", "w": "metal", "e": "metal"}, split=False)
        pbox(p, x1 - 0.7, FE_OUT, x1, FE_IN, z - 0.06, z, {"t": "metal", "b": "metal", "n": "metal", "e": "metal"}, split=False)
        # and one at the west end where the next flight starts (step off the walkway onto it)
        pbox(p, x0, FE_OUT, x0 + 0.75, FE_IN, z - 0.06, z, {"t": "metal", "b": "metal", "n": "metal", "w": "metal"}, split=False)
        # rails
        pbox(p, x0 - 0.05, FE_OUT, x0, -OUT_T, z, z + 1.0, "metal", split=False)
        pbox(p, x1, FE_OUT, x1 + 0.05, -OUT_T, z, z + 1.0, "metal", split=False)
        pbox(p, x0, FE_OUT - 0.05, x1, FE_OUT, z + 0.95, z + 1.0, "metal", split=False)
        SPOTS["fe_%d" % i] = G(15.6, -0.75, z)
        SPOTS["fe_win_%d" % i] = G(16.6, -0.35, z)
        SPOTS["fe_in_%d" % i] = G(16.6, 0.8, z)
    # roof landing outside the parapet gap
    pbox(p, 17.6, FE_IN, x1, -OUT_T, ROOF - 0.06, ROOF, {"t": "metal", "b": "metal", "w": "metal", "n": "metal"}, split=False)
    pbox(p, 17.6, -OUT_T, 18.7, 0.0, ROOF - 0.06, ROOF, {"t": "metal"}, split=False)
    pbox(p, x1 - 0.75, FE_OUT, x1, FE_IN, ROOF - 0.06, ROOF, {"t": "metal", "b": "metal", "n": "metal", "e": "metal"}, split=False)
    # flights 1->2, 2->3, 3->roof on the outer strip, rising east
    for za, zb in ((LV[1], LV[2]), (LV[2], LV[3]), (LV[3], ROOF)):
        n = 14
        xa, xb = x0 + 0.75, x1 - 0.75
        for k in range(n):
            xs = xa + (xb - xa) * k / n
            zs = za + (zb - za) * (k + 1) / n
            pbox(dc, xs, FE_OUT + 0.05, xs + (xb - xa) / n, FE_IN, zs - 0.03, zs, {"t": "metal", "w": "metal", "b": "metal"}, split=False)
        for py in (FE_OUT + 0.05, FE_IN - 0.04):
            dc.quad(B(xa, py, za), B(xb, py, zb), B(xb, py, zb + 0.9), B(xa, py, za + 0.9), "metal")
        e = 0.004
        upq(rp, B(x0, FE_IN, za + e), B(x0, FE_OUT, za + e), B(xa, FE_OUT, za + e), B(xa, FE_IN, za + e))
        upq(rp, B(xa, FE_IN, za + e), B(xa, FE_OUT, za + e), B(xb, FE_OUT, zb + e), B(xb, FE_IN, zb + e))
        upq(rp, B(xb, FE_IN, zb + e), B(xb, FE_OUT, zb + e), B(x1, FE_OUT, zb + e), B(x1, FE_IN, zb + e))
    # the drop ladder, pulled up under the 1st floor balcony
    for x in (16.5, 17.0):
        pbox(dc, x - 0.03, FE_IN + 0.3, x + 0.03, FE_IN + 0.36, LV[1] - 2.2, LV[1], "metal", split=False)
    for k in range(7):
        pbox(dc, 16.5, FE_IN + 0.31, 17.0, FE_IN + 0.35, LV[1] - 2.1 + k * 0.3, LV[1] - 2.07 + k * 0.3, "metal", split=False)
    SPOTS["fe_ladder"] = G(16.75, -1.5, 0.0)


def build_facade(p, dc):
    # floor bands, cornice, the signs
    for z in LV[1:] + [ROOF]:
        pbox(p, -OUT_T - 0.06, 12 + OUT_T, 20 + OUT_T + 0.06, 12 + OUT_T + 0.06, z - 0.32, z - 0.02, {"s": "trim", "t": "trim", "b": "trim", "w": "trim", "e": "trim"})
    pbox(p, -OUT_T - 0.15, 12 + OUT_T, 20 + OUT_T + 0.15, 12 + OUT_T + 0.2, PARAPET - 0.2, PARAPET, "trim")
    # entrance canopy over the lobby door
    pbox(p, 8.6, 12 + OUT_T, 11.0, 12 + OUT_T + 1.2, 2.75, 2.85, {"t": "concrete", "b": "ceiling", "s": "trim", "w": "trim", "e": "trim"})
    wall_card(dc, 8.2, 12 + OUT_T + 0.01, 11.8, 12 + OUT_T + 0.01, 2.95, 3.25, "sign")
    wall_card(dc, 0.6, 12 + OUT_T + 0.01, 7.4, 12 + OUT_T + 0.01, 2.75, 3.15, "sign_bet")
    # the garage roller shutter (its own mesh, raised in the game)
    sh = Part("aurora_shutter", AURORA, AURORA_SIZE)
    pbox(sh, 13.8, 12 + OUT_T * 0.5 - 0.03, 18.4, 12 + OUT_T * 0.5 + 0.03, LV[0], LV[0] + 2.95, {"n": "rolldoor", "s": "rolldoor"})
    pbox(p, 13.6, 12 + OUT_T, 18.6, 12 + OUT_T + 0.3, 3.0, 3.35, {"s": "metal", "b": "metal", "t": "metal", "w": "metal", "e": "metal"})
    return sh


# ------------------------------------------------------------------ furniture
N_, S_, E_, W_ = 0.0, math.pi, -math.pi / 2, math.pi / 2     # Godot yaws: facing py-, py+, px+, px-
table, chair, stool, crate, keg = bh.table, bh.chair, bh.stool, bh.crate, bh.keg
lamp_pendant, bulb, bottles_row, shelf_unit, sofa, fan = (bh.lamp_pendant, bh.bulb, bh.bottles_row, bh.shelf_unit,
                                                          bh.sofa, bh.fan)


def bunk(p, px0, py0, px1, py1, z):
    for zz in (z + 0.35, z + 1.35):
        pbox(p, px0, py0, px1, py1, zz, zz + 0.16, {"t": "blanket", "n": "mattress", "s": "mattress", "w": "mattress", "e": "mattress"}, split=False)
        pbox(p, px0, py0, px1, py1, zz - 0.05, zz, "metal", split=False)
    for x, y in ((px0, py0), (px1 - 0.05, py0), (px0, py1 - 0.05), (px1 - 0.05, py1 - 0.05)):
        pbox(p, x, y, x + 0.05, y + 0.05, z, z + 1.8, "metal", split=False)


def bed(p, px0, py0, px1, py1, z, tile="blanket", head=None):
    pbox(p, px0, py0, px1, py1, z, z + 0.25, "wood", split=False)
    pbox(p, px0 + 0.03, py0 + 0.03, px1 - 0.03, py1 - 0.03, z + 0.25, z + 0.45, {"t": tile, "n": "mattress", "s": "mattress", "w": "mattress", "e": "mattress"}, split=False)
    if head:
        h = {"n": (px0, py0, px1, py0 + 0.08), "w": (px0, py0, px0 + 0.08, py1)}[head]
        pbox(p, *h, z, z + 1.0, "wood", split=False)


def mattress(p, px0, py0, px1, py1, z):
    pbox(p, px0, py0, px1, py1, z, z + 0.18, {"t": "mattress", "n": "mattress", "s": "mattress", "w": "mattress", "e": "mattress"}, split=False)


def cabinet(p, px0, py0, px1, py1, z, h, front, tile="wood", top=None):
    t = {k: tile for k in "nswe"}
    t["t"] = top or tile
    t[front] = tile
    pbox(p, px0, py0, px1, py1, z, z + h, t, split=False)


def tv_set(p, px, py, z, face, w=0.6):
    """CRT on whatever is under it, screen facing 'face'."""
    d = 0.45
    x0, x1, y0, y1 = px - w / 2, px + w / 2, py - d / 2, py + d / 2
    if face in "we":
        x0, x1, y0, y1 = px - d / 2, px + d / 2, py - w / 2, py + w / 2
    t = {k: "dark" for k in "nswet"}
    t[face] = "tv"
    pbox(p, x0, y0, x1, y1, z, z + w * 0.8, t, split=False)


def plant(p, px, py, z, s=1.0):
    cyl(p, px, py, z, z + 0.35 * s, 0.18 * s, "terrace", 6, top="dark")
    p.blob(tuple(B(px, py, z + 0.75 * s)), 0.38 * s, "leaves", seed=int(px * 7 + py * 3), squash=1.2)


def poster(p, wall_axis, line, a, z, tile, side=1, w=0.5, h=0.7):
    """A poster on a wall: x walls (line = py), side +1 = seen from py+."""
    if wall_axis == "x":
        off = IN_T / 2 * side
        if side > 0:
            wall_card(p, a + w, line + off, a, line + off, z, z + h, tile)
        else:
            wall_card(p, a, line + off, a + w, line + off, z, z + h, tile)
    else:
        off = IN_T / 2 * side
        if side > 0:
            wall_card(p, line + off, a, line + off, a + w, z, z + h, tile)
        else:
            wall_card(p, line + off, a + w, line + off, a, z, z + h, tile)


def car_body(p, px0, py0, px1, py1, z, paint, h=1.35, cab=0.45):
    """Boxy late-80s saloon / van along py, nose toward py+."""
    pbox(p, px0, py0, px1, py1, z + 0.3, z + 0.95, {k: paint for k in "nswet"}, split=False)
    L = py1 - py0
    if cab > 0.6:   # van: tall box
        pbox(p, px0 + 0.05, py0, px1 - 0.05, py1 - 0.8, z + 0.95, z + h, {"t": paint, "n": paint, "w": paint, "e": paint, "s": "glass"}, split=False)
    else:
        pbox(p, px0 + 0.12, py0 + L * 0.28, px1 - 0.12, py1 - L * 0.32, z + 0.95, z + h, {"t": paint, "n": "glass", "s": "glass", "w": "glass", "e": "glass"}, split=False)
    for y in (py0 + 0.6, py1 - 0.7):
        for x in (px0 - 0.02, px1 - 0.2):
            pbox(p, x, y - 0.32, x + 0.22, y + 0.32, z, z + 0.62, {"t": "tyre", "n": "tyre", "s": "tyre", "w": "tyre", "e": "tyre"}, split=False)


def build_props_g(p, dc):
    z, zc = LV[0], ceil_z(0)
    # ---- stash room: pallets of cigarette cartons, VCRs, TVs, shelves, desk
    for (x, y) in [(0.4, 1.2), (2.0, 1.2), (0.4, 2.9), (2.0, 2.9)]:
        pbox(p, x, y, x + 1.3, y + 1.3, z, z + 0.14, "crate", split=False)
        pbox(p, x + 0.05, y + 0.05, x + 1.25, y + 1.25, z + 0.14, z + 1.1, "carton", split=False)
    pbox(p, 4.2, 1.0, 5.8, 1.9, z, z + 0.9, "carton", split=False)
    pbox(p, 4.2, 2.1, 5.8, 3.0, z, z + 1.2, "carton", split=False)
    for k in range(3):
        tv_set(dc, 4.6 + k * 0.5, 2.55, z + 1.2, "s", 0.4)
    shelf_unit(p, 6.6, 0.15, 7.9, 2.75, z, 2.0, 4, "metal")
    for k in range(4):
        pbox(dc, 6.65, 0.3 + k * 0.6, 7.85, 0.75 + k * 0.6, z + 0.67, z + 0.95, "carton", split=False)
    table(p, 6.2, 4.55, 1.2, 0.7, 0.76, "wood", z)
    chair(dc, 6.2, 5.1, "s", z)
    pbox(dc, 5.9, 4.4, 6.2, 4.65, z + 0.76, z + 0.79, "papers", split=False)
    bulb(dc, 3.0, 2.5, zc, 0.5)
    spot("loot_stash_ammo", 6.3, 3.4, z + 0.94)
    spot("loot_stash_cash", 6.5, 4.5, z + 0.76)
    SPOTS["stash_route"] = [G(4.0, 0.6, z), G(2.6, -1.8, 0.0), G(2.6, 0.9, z), G(4.0, 0.9, z), G(5.0, 3.6, z)]
    # ---- betting shop: counter with a grille, chalkboard, TV, chairs, fan
    pbox(p, 0.3, 7.6, 5.3, 8.2, z, z + 1.05, {"t": "wood", "s": "wainscot", "n": "wood", "e": "wood"}, split=False)
    for k in range(13):
        x = 0.45 + k * 0.38
        pbox(dc, x, 7.88, x + 0.03, 7.92, z + 1.05, z + 2.2, "brass", split=False)
    pbox(dc, 0.3, 7.86, 5.3, 7.94, z + 2.17, z + 2.22, "brass", split=False)
    poster(dc, "x", 6, 0.3, z + 1.2, "chalk", 1, 1.6, 1.0)
    poster(dc, "x", 6, 2.1, z + 1.2, "chalk", 1, 1.6, 1.0)
    tv_set(dc, 6.8, 6.35, z + 2.0, "s", 0.5)
    pbox(dc, 6.4, 6.08, 7.2, 6.6, z + 1.95, z + 2.0, "metal", split=False)
    for x in (1.0, 1.6, 2.2, 5.4, 6.0):
        chair(dc, x, 10.0, "n", z, "red")
    pbox(p, 6.6, 11.0, 7.5, 11.6, z, z + 0.95, {"t": "wood", "w": "wood", "n": "wood", "s": "wood", "e": "wood"}, split=False)   # betting slip desk
    for x in (2.8, 4.6):
        cyl(dc, x, 11.2, z, z + 0.75, 0.06, "chrome", 5, top="dark")
    poster(dc, "y", 0, 9.5, z + 1.2, "poster_a", 1)
    poster(dc, "y", 0, 10.4, z + 1.2, "photo", 1)
    poster(dc, "x", 12, 5.8, z + 1.3, "poster_b", -1)
    fan(dc, 3.0, 9.5, zc)
    spot("clerk", 2.6, 7.15, z, N_)
    SPOTS["punters"] = [[G(1.6, 10.0, z), N_], [G(5.4, 10.0, z), N_]]
    # ---- lobby: mailboxes, porter's booth, rug, plants, broken chandelier
    pbox(p, 8.0 + IN_T / 2, 6.4, 8.35, 8.6, z + 0.9, z + 2.0, {"e": "mailbox", "t": "brass", "n": "brass", "s": "brass"}, split=False)
    pbox(p, 10.5, 8.4, 10.85, 10.4, z, z + 1.1, {"t": "wood", "w": "wainscot", "n": "wainscot", "s": "wainscot", "e": "wood"}, split=False)
    pbox(dc, 10.5, 8.4, 10.56, 10.4, z + 1.1, z + 2.0, {"w": "glass", "e": "glass"}, split=False)
    pbox(dc, 10.5, 8.4, 11.85, 10.4, z + 2.0, z + 2.08, "wood", split=False)
    pbox(dc, 9.2, 9.6, 10.7, 11.2, z, z + 0.01, {"t": "rug"}, split=False)
    plant(p, 8.45, 11.5, z); plant(p, 11.55, 11.5, z)
    c = B(10.0, 7.5)
    dc.loft([ring((c.x, c.y, zc - 0.9), 0.45, 0.45, 8), ring((c.x, c.y, zc - 0.5), 0.25, 0.25, 8)], "gold", cap_bottom="brass")
    cyl(dc, 10.0, 7.5, zc - 0.5, zc, 0.015, "gold", 3)
    spot("porter", 11.35, 9.4, z, W_)
    spot("bell_lobby", 12.0 - IN_T / 2, 8.7, z + 2.2, W_)
    # ---- garage: van, stolen car, workbench, tyres, oil drums, fuse box
    car_body(p, 13.0, 1.4, 15.3, 6.6, z, "van", 2.1, 0.9)
    car_body(p, 16.6, 1.4, 18.7, 6.0, z, "car_red", 1.32, 0.45)
    pbox(p, 19.3, 6.6, 19.95, 9.6, z, z + 0.9, {"t": "wood", "w": "wood", "n": "wood", "s": "wood"}, split=False)
    pbox(dc, 19.85, 6.6, 19.95, 9.6, z + 0.9, z + 2.0, {"w": "metal"}, split=False)
    for (x, y) in [(19.45, 10.3), (19.45, 11.0), (18.75, 11.4)]:
        cyl(p, x, y, z, z + 0.22, 0.32, "tyre", 8, top="tyre")
    for (x, y) in [(12.45, 0.6), (12.45, 1.3)]:
        cyl(p, x, y, z, z + 0.9, 0.3, "keg", 8, top="metal")
    pbox(dc, 15.6, 7.2, 16.4, 8.4, z, z + 0.01, {"t": "dark"}, split=False)         # oil stain
    bulb(dc, 15.0, 5.0, zc, 0.6)
    spot("mechanic", 16.8, 7.4, z, S_)
    spot("fuse_box", 20.0 - 0.02, 11.0, z + 1.6, W_)
    spot("loot_garage_gun", 19.6, 8.1, z + 0.9)
    spot("van", 14.15, 4.0, z)
    # ---- courtyard: bins, laundry line, old furniture, hiding spot
    for x in (17.9, 18.9):
        pbox(p, x, -3.6, x + 0.9, -2.9, 0.0, 1.1, {"t": "dark", "n": "metal", "s": "metal", "w": "metal", "e": "metal"}, split=False)
    pbox(p, 8.6, -3.95, 11.2, -3.0, 0.0, 1.2, {"t": "fabric", "n": "wood", "s": "wood", "w": "wood", "e": "wood"}, split=False)
    pbox(dc, 9.0, -3.9, 10.0, -3.3, 1.2, 1.7, "wood", split=False)
    for x in (1.0, 7.0):
        cyl(dc, x, -3.2, 0.0, 2.1, 0.03, "metal", 4)
    for k in range(5):
        pbox(dc, 1.4 + k * 1.1, -3.22, 2.2 + k * 1.1, -3.18, 1.2, 2.05, {"n": "cream" if k % 2 else "fabric", "s": "cream" if k % 2 else "fabric"}, split=False)
    spot("phone_box", 0.0 + 0.02, -3.4, 1.6, E_)
    spot("bin", 18.35, -3.25, 0.0)
    SPOTS["dog_route"] = [[G(12.5, -2.0, 0.0), 3.0, "idle", 0.0], [G(12.5, -0.7, 0.0), 2.0, "idle", 0.0],
                          [G(6.0, -0.7, 0.0), 3.0, "idle", 0.0], [G(6.0, -2.0, 0.0), 4.0, "smoke", 0.0],
                          [G(9.0, -2.0, 0.0), 2.0, "idle", 0.0]]
    spot("handler", 9.0, -2.0, 0.0, E_)
    spot("yard_out", -1.2, -2.0, 0.0)


def build_props_1(p, dc):
    z, zc = LV[1], ceil_z(1)
    # ---- dorm A: three bunks, lockers, kit bags, posters
    for x in (0.3, 2.7, 5.1):
        bunk(p, x, 0.3, x + 2.0, 1.2, z)
    for k in range(5):
        pbox(p, 0.2, 3.2 + k * 0.52, 0.7, 3.7 + k * 0.52, z, z + 1.9, {"e": "metal", "t": "metal", "n": "metal", "s": "metal"}, split=False)
    for (x, y) in [(3.0, 2.6), (4.4, 3.4), (6.2, 2.4)]:
        pbox(dc, x, y, x + 0.7, y + 0.35, z, z + 0.3, "blanket", split=False)
    poster(dc, "x", 0, 1.2, z + 1.4, "poster_b", 1)
    poster(dc, "x", 0, 3.4, z + 1.4, "poster_a", 1)
    bulb(dc, 4.0, 2.5, zc, 0.4)
    spot("sleepA", 1.3, 0.75, z, W_); spot("sleepA2", 6.1, 0.75, z, W_)
    spot("loot_dormA_cash", 3.7, 0.75, z + 0.51)
    spot("loot_dormA_ammo", 1.0, 4.6, z)
    # ---- kitchen: stove, sink, fridge, table for four, beer crates, gas bottle
    pbox(p, 0.15, 6.2, 0.75, 7.4, z, z + 0.9, {"e": "stove", "t": "stove", "n": "metal", "s": "metal"}, split=False)
    pbox(p, 0.15, 7.4, 0.75, 8.6, z, z + 0.9, {"e": "sink", "t": "steel", "n": "metal", "s": "metal"}, split=False)
    pbox(p, 0.15, 8.6, 0.85, 9.8, z, z + 1.8, {"e": "fridge", "t": "porcelain", "n": "porcelain", "s": "porcelain"}, split=False)
    table(p, 2.6, 8.55, 2.0, 1.1, 0.76, "wood", z)
    for (x, y, f) in [(1.9, 7.7, "s"), (3.3, 7.7, "s"), (1.9, 9.4, "n"), (3.3, 9.4, "n")]:
        chair(dc, x, y, f, z)
    for k in range(3):
        crate(p, 1.3 + k * 0.45, 11.35, z, 0.42, 0.3 + 0.3 * (k == 0), "crate")
    cyl(p, 0.5, 11.4, z, z + 0.6, 0.15, "red", 6, top="metal")
    poster(dc, "y", 5, 7.0, z + 1.3, "calendar", -1)
    pbox(dc, 1.2, 8.2, 2.0, 8.8, z + 0.76, z + 0.8, "steel", split=False)       # pans, plates
    lamp_pendant(dc, 2.6, 8.5, zc, 0.6)
    SPOTS["eaters"] = [[G(1.9, 7.7, z), S_], [G(3.3, 9.4, z), N_]]
    # ---- laundry and bath: washing machine, WC, shower, mirror
    pbox(p, 5.2, 6.2, 6.0, 7.0, z, z + 0.85, {"e": "porcelain", "t": "porcelain", "s": "porcelain", "n": "porcelain"}, split=False)
    pbox(p, 5.2, 8.2, 5.8, 8.7, z, z + 0.42, "porcelain", split=False)
    pbox(p, 7.0, 10.6, 7.9, 11.9, z, z + 0.05, {"t": "porcelain"}, split=False)
    pbox(dc, 6.98, 10.6, 7.02, 11.9, z, z + 2.0, {"w": "glass", "e": "glass"}, split=False)
    pbox(p, 5.2, 9.3, 5.6, 9.9, z + 0.75, z + 0.9, "porcelain", split=False)       # basin
    pbox(dc, 5.0 + IN_T / 2 + 0.01, 9.35, 5.0 + IN_T / 2 + 0.03, 9.85, z + 1.2, z + 1.8, {"e": "glass"}, split=False)
    bulb(dc, 6.5, 9.5, zc, 0.3)
    spot("shaver", 5.75, 9.6, z, W_)
    # ---- dorm B: mattresses, a bunk, wardrobe
    mattress(p, 12.4, 0.4, 14.4, 1.3, z)
    mattress(p, 12.4, 1.6, 14.4, 2.5, z)
    bunk(p, 15.8, 1.2, 17.8, 2.1, z)
    cabinet(p, 18.6, 3.0, 19.8, 5.8, z, 2.0, "w")
    pbox(dc, 13.2, 3.4, 14.0, 4.0, z, z + 0.3, "blanket", split=False)
    poster(dc, "y", 20, 1.0, z + 1.4, "poster_a", -1)
    bulb(dc, 16.0, 3.0, zc, 0.4)
    spot("sleepB", 13.4, 0.85, z, E_)
    spot("loot_dormB_gun", 18.2, 4.8, z + 0.05)
    # ---- lounge: sofa, TV, foosball, weights
    sofa(p, 12.3, 9.3, 14.9, 10.2, "s", z)
    cabinet(p, 12.9, 6.2, 14.5, 6.65, z, 0.6, "s")
    tv_set(dc, 13.7, 6.42, z + 0.6, "s", 0.55)
    pbox(p, 16.0, 7.2, 17.6, 8.1, z, z + 0.9, {"t": "felt", "n": "wood", "s": "wood", "w": "wood", "e": "wood"}, split=False)
    for k in range(4):
        pbox(dc, 15.8, 7.3 + k * 0.22, 17.8, 7.33 + k * 0.22, z + 0.8, z + 0.83, "chrome", split=False)
    pbox(p, 18.4, 9.0, 19.8, 11.6, z, z + 0.45, {"t": "leather", "n": "metal", "s": "metal", "w": "metal", "e": "metal"}, split=False)
    for y in (9.3, 11.3):
        cyl(dc, 19.1, y, z + 0.45, z + 0.65, 0.18, "dark", 8, top="dark")
    pbox(dc, 12.6, 10.4, 14.2, 11.0, z, z + 0.4, "wood", split=False)            # coffee table, cans
    for k in range(5):
        cyl(dc, 12.8 + k * 0.3, 10.7, z + 0.4, z + 0.52, 0.035, "red" if k % 2 else "chrome", 5, top="metal")
    poster(dc, "y", 20, 6.6, z + 1.3, "poster_b", -1, 1.0, 0.4)
    lamp_pendant(dc, 14.0, 8.0, zc, 0.5)
    SPOTS["sofa"] = [G(13.6, 9.85, z), S_]
    # ---- hall
    bulb(dc, 10.0, 8.5, zc, 0.4)
    SPOTS["hall1_route"] = [[G(9.3, 10.8, z), 3.0, "idle", S_], [G(10.8, 10.8, z), 2.0, "idle", W_],
                            [G(10.8, 6.0, z), 3.0, "idle", N_], [G(9.3, 6.0, z), 2.0, "idle", E_]]


def build_props_2(p, dc):
    z, zc = LV[2], ceil_z(2)
    # ---- WC
    pbox(p, 1.6, 0.2, 2.2, 0.9, z, z + 0.42, "porcelain", split=False)
    pbox(p, 0.2, 0.3, 1.0, 0.8, z + 0.75, z + 0.9, "porcelain", split=False)
    bulb(dc, 2.0, 2.5, zc, 0.3)
    # ---- bar store: bottle crates, kegs, ammo
    for k in range(6):
        crate(p, 4.4 + k * 0.58, 0.45, z, 0.5, 0.3 + 0.3 * (k % 2), "crate")
        bottles_row(dc, 4.25 + k * 0.58, 4.55 + k * 0.58, 0.45, z + 0.3 + 0.3 * (k % 2), 3)
    for (x, y) in [(4.5, 1.5), (5.0, 1.5), (4.5, 2.0), (5.0, 2.0)]:
        keg(p, x, y, z)
    shelf_unit(p, 6.0, 1.6, 7.9, 2.4, z, 1.8, 3, "metal")
    spot("loot_barstore_ammo", 6.5, 2.0, z + 0.94)
    # ---- card den: two felt tables, chairs, bar, slots, jukebox, sofa
    for (cx, cy) in [(2.0, 7.2), (5.2, 9.0)]:
        cyl(p, cx, cy, z + 0.72, z + 0.78, 0.85, "felt", 10, top="felt")
        cyl(p, cx, cy, z, z + 0.72, 0.08, "wood", 6)
        lamp_pendant(dc, cx, cy, zc, 0.8, 0.25)
    for (x, y, f) in [(1.0, 7.2, "e"), (3.0, 7.2, "w"), (2.0, 6.2, "s"), (2.0, 8.2, "n"),
                      (4.2, 9.0, "e"), (6.2, 9.0, "w"), (5.2, 8.0, "s"), (5.2, 10.0, "n")]:
        chair(dc, x, y, f, z, "fabric")
    pbox(p, 3.0, 5.2, 5.6, 5.8, z, z + 1.05, {"n": "wainscot", "t": "wood", "w": "wood", "e": "wood"}, split=False)
    bottles_row(dc, 3.1, 5.5, 5.4, z + 1.05, 5)
    for y in (8.6, 9.4, 10.2):
        pbox(p, 7.3, y, 7.85, y + 0.6, z, z + 1.6, {"w": "slot", "t": "dark", "n": "dark", "s": "dark"}, split=False)
    pbox(p, 4.0, 11.2, 4.7, 11.85, z, z + 1.5, {"n": "jukebox", "t": "dark", "w": "dark", "e": "dark"}, split=False)
    sofa(p, 0.2, 9.6, 0.8, 11.8, "w", z, "leather")
    for (cx, cy) in [(2.0, 7.2), (5.2, 9.0)]:
        pbox(dc, cx - 0.25, cy - 0.15, cx + 0.15, cy + 0.12, z + 0.78, z + 0.8, "papers", split=False)
    poster(dc, "y", 0, 7.8, z + 1.3, "poster_b", 1)
    SPOTS["den_seats"] = [[G(1.0, 7.2, z), E_], [G(3.0, 7.2, z), W_], [G(2.0, 8.2, z), N_],
                          [G(4.2, 9.0, z), E_], [G(6.2, 9.0, z), W_]]
    spot("loot_den_cash_a", 2.0, 7.0, z + 0.78)
    spot("loot_den_cash_b", 5.2, 9.0, z + 0.78)
    spot("bell_den", 0.0 + IN_T / 2 + 0.05, 5.6, z + 2.2, E_)
    # ---- hall
    bulb(dc, 10.0, 8.5, zc, 0.4)
    spot("stair_guard", 10.0, 6.0, z, N_)
    # ---- packing room: tables, scales, cartons, fan
    for y in (1.4, 3.4):
        pbox(p, 12.6, y, 17.2, y + 0.9, z + 0.85, z + 0.9, "metal", split=False)
        for x in (12.7, 17.0):
            pbox(p, x, y + 0.05, x + 0.1, y + 0.85, z, z + 0.85, "metal", split=False)
        for k in range(6):
            pbox(dc, 12.9 + k * 0.7, y + 0.2, 13.3 + k * 0.7, y + 0.6, z + 0.9, z + 0.98 + 0.1 * (k % 2), "carton" if k % 3 else "papers", split=False)
    for k in range(5):
        pbox(p, 18.0, 2.2 + k * 0.72, 19.8, 2.9 + k * 0.72, z, z + 0.6 + 0.35 * (k % 3), "carton", split=False)
    cyl(dc, 12.4, 0.5, z, z + 1.4, 0.03, "metal", 4)
    cyl(dc, 12.4, 0.5, z + 1.4, z + 1.5, 0.25, "metal", 8, top="dark", bottom="dark")
    lamp_pendant(dc, 15.0, 2.4, zc, 0.6, 0.3); lamp_pendant(dc, 15.0, 3.9, zc, 0.6, 0.3)
    SPOTS["packers"] = [[G(14.0, 2.6, z), W_], [G(16.0, 2.6, z), E_]]
    spot("packing_guard", 17.4, 4.9, z, S_)
    spot("loot_packing_cash", 18.9, 1.0, z + 0.6)
    # ---- radio room: scanner desk, map, cot, binoculars at the window
    pbox(p, 12.3, 6.3, 15.3, 7.1, z + 0.75, z + 0.8, "wood", split=False)
    for x in (12.35, 15.2):
        pbox(p, x, 6.35, x + 0.05, 7.05, z, z + 0.75, "wood", split=False)
    pbox(dc, 12.6, 6.4, 13.6, 6.75, z + 0.8, z + 1.05, {"s": "scanner", "t": "dark", "w": "dark", "e": "dark", "n": "dark"}, split=False)
    pbox(dc, 13.9, 6.4, 14.6, 6.7, z + 0.8, z + 1.0, {"s": "radio", "t": "dark", "w": "dark", "e": "dark"}, split=False)
    chair(dc, 13.4, 7.5, "n", z)
    poster(dc, "y", 20, 6.4, z + 1.1, "citymap", -1, 3.6, 1.2)
    pbox(p, 17.4, 7.6, 19.2, 8.4, z, z + 0.4, {"t": "blanket", "n": "metal", "s": "metal", "w": "metal", "e": "metal"}, split=False)
    chair(dc, 15.6, 11.2, "s", z)
    pbox(dc, 15.4, 11.5, 15.8, 11.6, z + 1.0, z + 1.06, "dark", split=False)       # binoculars on the sill
    bulb(dc, 14.0, 8.0, zc, 0.5)
    spot("lookout", 15.6, 11.2, z, S_)
    spot("bell_radio", 12.0 + IN_T / 2 + 0.05, 7.8, z + 2.2, E_)
    spot("loot_radio_notes", 14.3, 6.75, z + 0.8)


def build_props_3(p, dc):
    z, zc = LV[3], ceil_z(3)
    # ---- bedroom: big bed, wardrobe
    bed(p, 0.6, 0.3, 2.8, 2.7, z, "fabric", "n")
    cabinet(p, 3.4, 0.15, 4.8, 0.75, z, 2.1, "s")
    pbox(p, 2.85, 0.3, 3.3, 0.75, z, z + 0.5, "wood", split=False)
    poster(dc, "y", 0, 1.0, z + 1.3, "art", 1, 0.9, 0.7)
    lamp_pendant(dc, 1.7, 1.5, zc, 0.4)
    spot("loot_bed_gun", 1.7, 2.6, z + 0.46)
    # ---- ensuite: jacuzzi, WC
    pbox(p, 6.3, 0.2, 7.8, 1.5, z, z + 0.55, {"t": "water", "n": "porcelain", "s": "porcelain", "w": "porcelain", "e": "porcelain"}, split=False)
    pbox(p, 5.2, 2.6, 5.8, 3.2, z, z + 0.42, "porcelain", split=False)
    bulb(dc, 6.5, 2.0, zc, 0.3)
    # ---- lounge: leather L-sofa, glass table, big TV, aquarium, bar, statue, records
    sofa(p, 0.3, 5.0, 1.0, 8.6, "w", z, "leather")
    sofa(p, 1.0, 8.0, 4.0, 8.7, "s", z, "leather")
    pbox(p, 1.6, 5.8, 3.2, 6.8, z + 0.38, z + 0.42, "glass", split=False)
    for x, y in ((1.65, 5.85), (3.1, 5.85), (1.65, 6.7), (3.1, 6.7)):
        pbox(p, x, y, x + 0.05, y + 0.05, z, z + 0.38, "chrome", split=False)
    cabinet(p, 3.4, 4.15, 5.6, 4.6, z, 0.5, "s")
    tv_set(dc, 4.5, 4.38, z + 0.5, "s", 0.8)
    pbox(p, 1.2, 11.2, 3.8, 11.8, z, z + 0.7, "wood", split=False)
    pbox(p, 1.25, 11.25, 3.75, 11.75, z + 0.7, z + 1.4, {"s": "water", "n": "water", "t": "glass", "w": "water", "e": "water"}, split=False)
    pbox(p, 6.8, 8.4, 7.8, 10.8, z, z + 1.05, {"w": "leather", "t": "wood", "n": "wood", "s": "wood"}, split=False)
    bottles_row(dc, 8.5, 10.7, 7.5, z + 1.05, 5, "y")
    cyl(p, 4.8, 10.6, z, z + 0.3, 0.35, "ext_base", 8, top="ext_base")
    p.blob(tuple(B(4.8, 10.6, z + 0.95)), 0.3, "cream", seed=3, squash=2.2)
    pbox(p, 5.0, 9.5, 6.4, 10.2, z, z + 0.9, {"s": "wood", "t": "wood", "w": "wood", "e": "wood", "n": "wood"}, split=False)
    plant(p, 7.4, 11.4, z, 1.2)
    pbox(dc, 1.2, 9.4, 4.2, 11.4, z, z + 0.01, {"t": "rug"}, split=False)
    poster(dc, "y", 0, 9.6, z + 1.2, "poster_a", 1, 0.8, 0.9)
    poster(dc, "x", 12, 1.4, z + 1.5, "art", -1, 1.2, 0.9)
    lamp_pendant(dc, 3.0, 6.5, zc, 0.6, 0.25)
    lamp_pendant(dc, 5.0, 10.0, zc, 0.6, 0.2)
    spot("bodyguard", 4.6, 7.0, z, -0.5)
    spot("loot_lounge_cash", 2.4, 6.3, z + 0.42)
    # ---- landing: two door guards
    SPOTS["door_guards"] = [[G(9.2, 6.4, z), W_], [G(10.8, 6.4, z), W_]]
    bulb(dc, 10.0, 8.5, zc, 0.4)
    # ---- office: desk, safe, gun safe, files, globe bar
    table(p, 15.5, 2.15, 2.6, 1.1, 0.78, "wood", z)
    pbox(p, 14.25, 1.65, 16.75, 2.65, z, z + 0.74, {"s": "wainscot", "n": "wood", "w": "wood", "e": "wood"}, split=False)
    chair(dc, 15.5, 0.9, "s", z, "leather")
    pbox(p, 19.0, 0.2, 19.8, 1.0, z, z + 0.9, {"w": "safe", "t": "dark", "n": "dark", "s": "dark"}, split=False)
    pbox(p, 19.0, 2.6, 19.8, 4.2, z, z + 1.9, {"w": "metal", "t": "dark", "n": "dark", "s": "dark"}, split=False)
    for k in range(3):
        pbox(p, 12.2, 0.2 + k * 0.67, 12.8, 0.85 + k * 0.67, z, z + 1.3, {"e": "metal", "t": "metal", "n": "metal", "s": "metal"}, split=False)
    cyl(p, 19.3, 5.3, z, z + 0.5, 0.3, "wood", 8, top="gold")
    p.blob(tuple(B(19.3, 5.3, z + 0.75)), 0.25, "gold", seed=7)
    poster(dc, "x", 6, 15.0, z + 1.3, "photo", -1, 0.8, 0.6)
    poster(dc, "y", 12, 2.2, z + 1.2, "art", 1, 1.4, 1.0)
    lamp_pendant(dc, 15.4, 2.0, zc, 0.7, 0.22)
    spot("doutor", 15.5, 0.9, z, S_)
    spot("loot_safe_brick", 19.4, 1.4, z + 0.9)
    spot("loot_gunsafe", 18.7, 3.4, z + 0.05)
    spot("loot_ledger", 15.2, 2.3, z + 0.78)
    # ---- terrace: plants, grill, table, chairs
    for (x, y) in [(12.5, 11.5), (19.5, 6.5), (19.5, 11.5), (12.5, 9.4)]:
        plant(p, x, y, z, 1.3)
    pbox(p, 18.2, 8.0, 19.6, 8.9, z, z + 0.9, {"t": "dark", "n": "red", "s": "red", "w": "red", "e": "red"}, split=False)
    table(p, 15.2, 9.3, 1.4, 1.0, 0.74, "cream", z, "chrome")
    for (x, y, f) in [(14.6, 9.3, "e"), (15.8, 9.3, "w")]:
        chair(dc, x, y, f, z, "cream")
    spot("terrace_guard", 16.5, 11.3, z, S_)


def build_props_r(p, dc):
    z = ROOF
    for x in (2.4, 5.4):
        cyl(p, x, 2.0, z, z + 0.5, 1.2, "metal", 10, top="metal")
        cyl(p, x, 2.0, z + 0.5, z + 2.4, 1.2, "keg", 10, top="metal")
    pbox(p, 13.8, 0.4, 17.2, 2.4, z, z + 1.8, {"t": "wood", "s": "pigeon", "n": "wood", "w": "wood", "e": "wood"}, split=False)
    cyl(dc, 13.0, 4.2, z, z + 1.0, 0.04, "metal", 4)
    cyl(dc, 13.0, 4.2, z + 1.0, z + 1.1, 0.5, "cream", 8, top="cream", bottom="metal")
    for y in (4.0, 5.2):
        pbox(p, 18.4, y, 19.6, y + 0.8, z, z + 0.9, {"t": "metal", "w": "metal", "n": "metal", "s": "metal"}, split=False)
    for (x, y) in [(11.6, 6.4), (6.5, 6.0)]:          # TV antennas
        cyl(dc, x, y, z, z + 2.0, 0.02, "metal", 3)
        pbox(dc, x - 0.5, y - 0.02, x + 0.5, y + 0.02, z + 1.9, z + 1.93, "metal", split=False)
    for yy in (6.0, 7.2, 8.4):
        for x in (1.0, 7.0):
            cyl(dc, x, yy, z, z + 1.9, 0.025, "metal", 3)
        pbox(dc, 1.6, yy - 0.02, 3.2, yy + 0.02, z + 0.7, z + 1.85, {"n": "cream", "s": "cream"}, split=False)
        pbox(dc, 4.0, yy - 0.02, 6.2, yy + 0.02, z + 0.9, z + 1.85, {"n": "fabric", "s": "fabric"}, split=False)
    for x in (12.8, 13.6):
        chair(dc, x, 8.6, "s", z, "cream")
    pbox(dc, 14.2, 8.4, 14.8, 8.9, z, z + 0.35, "crate", split=False)
    bottles_row(dc, 14.25, 14.75, 8.65, z + 0.35, 3)
    SPOTS["beer_break"] = [G(13.2, 8.6, z), S_]
    SPOTS["marksman_route"] = [[G(1.5, 11.3, z), 6.0, "idle", S_], [G(11.2, 11.3, z), 6.0, "idle", S_],
                               [G(6.0, 11.3, z), 4.0, "idle", S_]]
    spot("marksman", 6.0, 11.3, z, S_)


# ------------------------------------------------------------------ spots file, main
def write_spots():
    path = os.path.join(ROOT, "scripts", "raid", "aurora_spots.gd")

    def val(x):
        if isinstance(x, tuple):
            return "Vector3(%s, %s, %s)" % x
        if isinstance(x, list):
            return "[" + ", ".join(val(i) for i in x) + "]"
        if isinstance(x, bool):
            return "true" if x else "false"
        if isinstance(x, (int, float)):
            return repr(round(x, 4))
        if isinstance(x, dict):
            return "{" + ", ".join('"%s": %s' % (k, val(i)) for k, i in x.items()) + "}"
        return '"%s"' % x
    lines = ["class_name AuroraSpots",
             "## Written by tools/env/build_aurora.py: do not edit by hand.",
             "## Godot local space of the hideout node (front to +Z, plan px 0 at x -10, py 0 at z -4).",
             "",
             "const LEVELS := %s" % val(LV), "const ROOF := %s" % ROOF, "const NB_ROOF := %s" % NB_ROOF, ""]
    lines.append("const SPOTS := {")
    for k, x in SPOTS.items():
        lines.append('\t"%s": %s,' % (k, val(x)))
    lines.append("}")
    lines.append("")
    lines.append("const DOORS := [")
    for d in DOORS:
        lines.append("\t%s," % val(d))
    lines.append("]")
    open(path, "w").write("\n".join(lines) + "\n")
    print("wrote", path)


def main():
    reset_scene()
    mat = atlas_material("aurora", os.path.join(ROOT, "models", "env", "aurora_atlas.png"))
    rp = Part("aurora_ramps", AURORA, AURORA_SIZE)
    parts = [rp]
    lv = {}
    for n in NAMES:
        lv[n] = (Part("aurora_shell_" + n, AURORA, AURORA_SIZE), Part("aurora_props_" + n, AURORA, AURORA_SIZE),
                 Part("aurora_decor_" + n, AURORA, AURORA_SIZE))
    xs = Part("aurora_shell_x", AURORA, AURORA_SIZE)        # outside: courtyard, neighbour, fire escape, facade
    xd = Part("aurora_decor_x", AURORA, AURORA_SIZE)
    build_level_g(lv["g"][0], lv["g"][2], rp)
    for i in (1, 2, 3):
        build_level(i, lv[NAMES[i]][0], lv[NAMES[i]][2], rp)
    build_roof(lv["r"][0], lv["r"][2], rp)
    build_courtyard(xs, xd)
    build_fire_escape(xs, xd, rp)
    shutter = build_facade(xs, xd)
    build_props_g(lv["g"][1], lv["g"][2])
    build_props_1(lv["1"][1], lv["1"][2])
    build_props_2(lv["2"][1], lv["2"][2])
    build_props_3(lv["3"][1], lv["3"][2])
    build_props_r(lv["r"][1], lv["r"][2])
    for n in NAMES:
        parts += list(lv[n])
    parts += [xs, xd, shutter]
    parts = [q for q in parts if q.tri_count() > 0]
    for q in parts:
        print("%-22s %6d tris" % (q.name, q.tri_count()))
    export(parts, mat, os.path.join(ROOT, "models", "env", "aurora.glb"))
    write_spots()


if __name__ == "__main__":
    main()
