"""Builds hideout 1, Bar Gaivota (a harbour bar with the gang's cellar under
it), and exports models/env/hideout.glb. Also writes
scripts/raid/bar_gaivota_spots.gd with every door, prop and loot spot, so the
game and the model can't drift apart.

    python3 tools/env/build_hideout.py <repo_root>      (bpy, or plain Python via glbkit)

Floor plan: /mnt/project-files/raids/hideout1_bar_gaivota_v1.png (approved
2026-12-07). Plan metres: px 0..16 along the street front, py 0..11 from the
back wall (py 0) to the street front (py 11). Blender: x = px - 8,
y = 5.5 - py, so the front faces -Y (Godot +Z, yaw 0) like every other kit.

  ground floor (z 0.08 .. 3.3): bar, WC, storeroom, stairwell, office,
                                back corridor, kitchen
  cellar       (z -2.6 .. -0.3): card room, counting room, armory cage,
                                old wine cellar, boiler room, corridor
  upper storey and roof: facade only (solid in the game)

Objects:
  hideout_shell   walls, floors, ceilings, facade, roof         (collides)
  hideout_props   furniture and big clutter                      (collides)
  hideout_decor   small clutter, stair steps, lamps, chairs      (no collision)
  hideout_cut     chain-link cage and awning fringe (cutout material, collides)
  hideout_ramp    invisible ramp over the cellar stairs          (collision only)
  door_wood / door_metal / door_gate   door leaves, origin at the bottom of the
                  hinge, leaf along +X, 1 m wide (scaled per doorway)
  loot_cash / loot_brick / loot_ammo / loot_ledger   pick-ups, origin on the floor
  alarm_bell / fuse_box / phone_box   interactables, origin at their wall
                  mount, front -Y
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

from layout import HIDEOUT, HIDEOUT_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402

FLOOR = 0.08          # ground floor top
CEIL = 3.3            # ground floor ceiling
C0 = -2.6             # cellar floor
C1 = -0.3             # cellar ceiling
TOP = 6.8             # facade top (cornice), parapet above
PARAPET = 7.4
OUT_T = 0.25          # outer wall thickness (outside the plan lines)
IN_T = 0.15           # inner walls, centred on the plan lines
DOOR_H = 2.1
CDOOR_H = 1.95        # cellar doors (low ceiling)
MAXLEN = 1.6          # longest quad edge (vertex snap wobble)

SPOTS = {}            # name -> data, written to bar_gaivota_spots.gd
DOORS = []


def B(px, py, z=0.0):
    return Vector((px - 8.0, 5.5 - py, z))


def G(px, py, z=0.0):
    """Plan point -> Godot local (x, y, z)."""
    return (round(px - 8.0, 3), round(z, 3), round(py - 5.5, 3))


# ------------------------------------------------------------------ boxes
# sides in plan terms: n = back (py-), s = street (py+), w = px-, e = px+, t, b
SIDE = {"n": "+y", "s": "-y", "w": "-x", "e": "+x", "t": "+z", "b": "-z"}


def pbox(p, px0, py0, px1, py1, z0, z1, tiles, split=True):
    """Box between plan corners; tiles: dict n/s/w/e/t/b -> tile, or one tile
    name for every side. Long boxes are cut into MAXLEN pieces (only the outer
    faces are emitted)."""
    if isinstance(tiles, str):
        tiles = {k: tiles for k in SIDE}
    lo = B(px0, py1, z0)
    hi = B(px1, py0, z1)
    # small-patterned tiles (brick courses, chain-link) in smaller pieces so
    # the pattern keeps a believable size
    used = set(tiles.values())
    mh, mv = MAXLEN, 2.4
    if "brick" in used:
        mh, mv = 0.8, 0.8
    if "chain" in used:
        mh, mv = 0.45, 0.45
    nx = max(1, math.ceil((hi.x - lo.x) / mh - 1e-6)) if split else 1
    ny = max(1, math.ceil((hi.y - lo.y) / mh - 1e-6)) if split else 1
    nz = max(1, math.ceil((hi.z - lo.z) / mv - 1e-6)) if split else 1
    bt = {SIDE[k]: v for k, v in tiles.items() if v}
    for i in range(nx):
        for j in range(ny):
            for k in range(nz):
                a = Vector((lo.x + (hi.x - lo.x) * i / nx, lo.y + (hi.y - lo.y) * j / ny, lo.z + (hi.z - lo.z) * k / nz))
                b = Vector((lo.x + (hi.x - lo.x) * (i + 1) / nx, lo.y + (hi.y - lo.y) * (j + 1) / ny,
                            lo.z + (hi.z - lo.z) * (k + 1) / nz))
                t = {}
                for s, tile in bt.items():
                    edge = {"-x": i == 0, "+x": i == nx - 1, "-y": j == 0, "+y": j == ny - 1,
                            "-z": k == 0, "+z": k == nz - 1}[s]
                    if edge:
                        t[s] = tile
                p.box(tuple(a), tuple(b), t)


def cyl(p, px, py, z0, z1, r, tile, n=8, top=None, bottom=None):
    c = B(px, py)
    rings = [ring((c.x, c.y, z0), r, r, n), ring((c.x, c.y, z1), r, r, n)]
    p.loft(rings, tile, cap_top=top, cap_bottom=bottom)


def wall_card(p, px0, py0, px1, py1, z0, z1, tile, off=0.02):
    """Flat picture on a wall, seen from the side the normal points to.
    The wall runs px0,py0 -> px1,py1 as seen from the viewer (left to right)."""
    a, b = B(px0, py0), B(px1, py1)
    d = b - a
    nrm = Vector((d.y, -d.x, 0))
    nrm = nrm / max(1e-6, math.hypot(nrm.x, nrm.y)) * off
    a, b = a + nrm, b + nrm
    up = Vector((0, 0, 1))
    p.quad(a + up * z0, b + up * z0, b + up * z1, a + up * z1, tile)


# ------------------------------------------------------------------ walls
def bands(*spec):
    return list(spec)


def BAR(z0=FLOOR, z1=CEIL):
    return [(z0, z0 + 1.0, "wainscot"), (z0 + 1.0, z0 + 1.1, "trim"), (z0 + 1.1, z1, "plaster")]


def PLAST(z0=FLOOR, z1=CEIL):
    return [(z0, z1, "plaster")]


def TILED(z0=FLOOR, z1=CEIL):
    return [(z0, z0 + 1.6, "wtile"), (z0 + 1.6, z1, "plaster")]


def BRICK(z0=C0, z1=C1):
    return [(z0, z1, "brick")]


def EXT(z0=0.0, z1=TOP):
    return [(C0, 0.0, "brick"), (0.0, 0.8, "ext_base"), (0.8, z1, "ext")]


def _cut(bnds, z0, z1):
    out = []
    for a, b, t in bnds:
        lo, hi = max(a, z0), min(b, z1)
        if hi - lo > 1e-4:
            out.append((lo, hi, t))
    return out


def wall(p, axis, line, u0, u1, z0, z1, lo_bands, hi_bands, openings=(), t0=-IN_T / 2, t1=IN_T / 2,
         jamb="wood"):
    """Axis-aligned wall. axis 'x': runs along px at py = line (lo side = py-),
    axis 'y': runs along py at px = line (lo side = px-). openings: (a, b, oz0, oz1)
    along the run. t0/t1: thickness offsets from the line toward hi."""
    cuts = sorted({u0, u1} | {o[0] for o in openings} | {o[1] for o in openings})
    cuts = [c for c in cuts if u0 <= c <= u1]
    for a, b in zip(cuts, cuts[1:]):
        mid = (a + b) / 2
        holes = [o for o in openings if o[0] <= mid <= o[1]]
        solid = [(z0, z1)]
        for o in holes:
            nxt = []
            for s0, s1 in solid:
                if o[2] > s0:
                    nxt.append((s0, min(s1, o[2])))
                if o[3] < s1:
                    nxt.append((max(s0, o[3]), s1))
            solid = [(s0, s1) for s0, s1 in nxt if s1 - s0 > 1e-4]
        at_end_a = a == u0 or any(abs(o[1] - a) < 1e-6 for o in openings)
        at_end_b = b == u1 or any(abs(o[0] - b) < 1e-6 for o in openings)
        for s0, s1 in solid:
            zs = sorted({s0, s1} | {x for bb in lo_bands + hi_bands for x in bb[:2] if s0 < x < s1})
            for za, zb in zip(zs, zs[1:]):
                lt = next((t for q0, q1, t in lo_bands if q0 <= (za + zb) / 2 <= q1), "dark")
                ht = next((t for q0, q1, t in hi_bands if q0 <= (za + zb) / 2 <= q1), "dark")
                bottom_open = any(abs(o[3] - za) < 1e-6 for o in holes) and za == s0
                top_open = any(abs(o[2] - zb) < 1e-6 for o in holes) and zb == s1
                if axis == "x":
                    tiles = {"n": lt, "s": ht, "w": jamb if at_end_a else None, "e": jamb if at_end_b else None,
                             "b": jamb if bottom_open else None, "t": jamb if top_open else None}
                    pbox(p, a, line + t0, b, line + t1, za, zb, tiles)
                else:
                    tiles = {"w": lt, "e": ht, "n": jamb if at_end_a else None, "s": jamb if at_end_b else None,
                             "b": jamb if bottom_open else None, "t": jamb if top_open else None}
                    pbox(p, line + t0, a, line + t1, b, za, zb, tiles)


def door(name, kind, axis, line, a, b, height, swing, open_dir=1, locked=False, cellar=False):
    """Doorway (a..b along the run). Leaf hinged at a; open_dir picks the
    swing (+1: toward plan py- for x walls, px+ for y walls). Every door swings
    into the room it serves, never into a corridor. Recorded for the game."""
    if axis == "x":
        hinge = G(a, line, C0 if cellar else FLOOR)
        yaw = 0.0                # leaf along +X in Godot when closed
    else:
        hinge = G(line, a, C0 if cellar else FLOOR)
        yaw = -math.pi / 2       # leaf along +Z (plan +py)
    DOORS.append({"name": name, "kind": kind, "hinge": hinge, "yaw": round(yaw, 4), "width": round(b - a, 3),
                  "height": height, "open": open_dir * swing, "locked": locked})
    return (a, b, (C0 if cellar else FLOOR) - 0.01, (C0 if cellar else FLOOR) + height)


# ------------------------------------------------------------------ shell
def build_shell():
    p = Part("hideout_shell", HIDEOUT, HIDEOUT_SIZE)
    F, Cg = FLOOR, CEIL

    # ---- floors (ground floor slab: floor tile on top, cellar ceiling below)
    def slab(px0, py0, px1, py1, top_tile, under="ceiling"):
        pbox(p, px0, py0, px1, py1, C1, F, {"t": top_tile, "b": under})
    slab(0, 4, 10, 11, "boards")                     # bar
    slab(0, 0, 3, 4, "checker")                      # WC
    slab(3, 0, 10, 4, "concrete")                    # storeroom
    slab(12, 0, 16, 4, "boards")                     # office
    slab(10, 4, 16, 6, "boards")                     # back corridor
    slab(10, 6, 16, 11, "checker")                   # kitchen
    # cellar floor (one slab) and the stair landing
    pbox(p, 0, 0, 16, 11, C0 - 0.3, C0, {"t": "concrete"})
    # ground floor ceiling and the upper storey's floor (not walkable)
    pbox(p, 0, 0, 16, 11, Cg, Cg + 0.2, {"b": "ceiling"})
    # roof with a parapet
    pbox(p, -OUT_T, -OUT_T, 16 + OUT_T, 11 + OUT_T, TOP - 0.1, TOP, {"t": "concrete"})

    # ---- outer walls: brick in the cellar, rooms on the ground floor,
    # faded ochre plaster outside
    def outer(axis, line, u0, u1, inner, openings=(), outward=1, raw=False):
        t0, t1 = (0.0, OUT_T) if outward > 0 else (-OUT_T, 0.0)
        ib = (inner if raw else BRICK(C0, C1) + [(C1, F, "dark")] + inner) + [(Cg, TOP, "dark")]
        lo, hi = (ib, EXT()) if outward > 0 else (EXT(), ib)
        wall(p, axis, line, u0, u1, C0, TOP, lo, hi, openings, t0, t1, jamb="ext")

    # front (py 11): bar windows and door, kitchen window; upper storey windows
    win = lambda a, b, z0=1.0, z1=2.5: (a, b, z0, z1)  # noqa: E731
    upper = [win(1.0, 2.6, 4.2, 5.9), win(4.0, 5.6, 4.2, 5.9), win(7.0, 8.6, 4.2, 5.9), win(10.4, 12.0, 4.2, 5.9),
             win(13.4, 15.0, 4.2, 5.9)]
    front_door = door("front", "wood", "x", 11, 4.0, 5.2, DOOR_H + 0.15, 1.75, -1)
    fronts = [win(0.6, 3.6, 0.9, 2.6), front_door, win(6.0, 9.4, 0.9, 2.6)] + upper
    outer("x", 11, -OUT_T, 10, BAR(), [o for o in fronts if o[1] <= 10.01])
    outer("x", 11, 10, 16 + OUT_T, TILED(), [win(12.0, 14.5, 1.3, 2.4)] + [o for o in upper if o[0] >= 10])
    # back (py 0)
    back_up = [win(1.5, 3.1, 4.2, 5.9), win(6.4, 8.0, 4.2, 5.9), win(12.6, 14.2, 4.2, 5.9)]
    outer("x", 0, -OUT_T, 3, TILED(), [o for o in back_up if o[1] <= 3], -1)
    outer("x", 0, 3, 10, PLAST(), [win(5.0, 6.2, 2.0, 2.7)] + [o for o in back_up if 3 <= o[0] < 10], -1)
    outer("x", 0, 10, 12, BRICK(C0, F) + PLAST(), [], -1, raw=True)
    outer("x", 0, 12, 16 + OUT_T, PLAST(), [win(13.4, 15.0, 1.7, 2.5)] + [o for o in back_up if o[0] >= 12], -1)
    # north party wall (px 0): blind
    outer("y", 0, 0, 4, TILED(), [], -1)
    outer("y", 0, 4, 11, BAR(), [], -1)
    # south side (px 16) on the street: back door, kitchen window, coal chute
    back_door = door("back", "metal", "y", 16, 4.3, 5.4, DOOR_H, 1.6, 1, locked=True)
    chute = (2.2, 3.0, -0.95, 0.55)
    outer("y", 16, 0, 4, PLAST(), [chute, win(1.2, 2.0, 4.2, 5.9)])
    outer("y", 16, 4, 6, PLAST(), [back_door])
    outer("y", 16, 6, 11, TILED(), [win(7.4, 9.0, 1.2, 2.4), win(8.0, 9.6, 4.2, 5.9)])
    SPOTS["chute"] = G(16.35, 2.6, 0.0)
    SPOTS["chute_in"] = G(14.6, 3.3, C0)

    # cornice and parapet
    pbox(p, -OUT_T - 0.15, 11 + OUT_T, 16 + OUT_T + 0.15, 11 + OUT_T + 0.15, TOP - 0.25, TOP, "trim")
    pbox(p, -OUT_T, 11, 16 + OUT_T, 11 + OUT_T, TOP, PARAPET, {"s": "ext", "n": "ext", "t": "trim", "w": "ext", "e": "ext"})
    pbox(p, -OUT_T, -OUT_T, 16 + OUT_T, 0, TOP, PARAPET, {"s": "ext", "n": "ext", "t": "trim", "w": "ext", "e": "ext"})
    pbox(p, 16, 0, 16 + OUT_T, 11, TOP, PARAPET, {"w": "ext", "e": "ext", "t": "trim"})
    pbox(p, -OUT_T, 0, 0, 11, TOP, PARAPET, {"w": "ext", "e": "ext", "t": "trim"})
    # string course between the storeys
    pbox(p, -OUT_T - 0.08, 11 + OUT_T, 16 + OUT_T + 0.08, 11 + OUT_T + 0.08, 3.4, 3.6, {"s": "trim", "t": "trim", "b": "trim", "w": "trim", "e": "trim"})
    pbox(p, 16 + OUT_T, -OUT_T, 16 + OUT_T + 0.08, 11 + OUT_T, 3.4, 3.6, {"e": "trim", "t": "trim", "b": "trim", "n": "trim", "s": "trim"})
    # front door step
    pbox(p, 3.8, 11 + OUT_T, 5.4, 11 + OUT_T + 0.35, 0.0, F, {"t": "ext_base", "s": "ext_base", "w": "ext_base", "e": "ext_base"})

    # ---- ground floor inner walls
    wc_door = door("wc", "wood", "x", 4, 1.0, 1.85, DOOR_H, 1.6, 1)
    store_door = door("store", "wood", "x", 4, 7.0, 7.9, DOOR_H, 1.6, 1)
    wall(p, "x", 4, 0, 3, F, Cg, TILED(), BAR(), [wc_door])
    wall(p, "x", 4, 3, 10, F, Cg, PLAST(), BAR(), [store_door])
    office_door = door("office", "wood", "x", 4, 13.0, 13.9, DOOR_H, 1.6, 1, locked=True)
    wall(p, "x", 4, 12, 16, F, Cg, PLAST(), PLAST(), [office_door])
    wall(p, "y", 3, 0, 4, F, Cg, TILED(), PLAST())
    # stairwell walls, cellar floor to ground ceiling, open to the cellar at the bottom
    bottom = (0.08, 0.98, C0 - 0.01, C0 + CDOOR_H)
    wall(p, "y", 10, 0, 4, C0, Cg, BRICK() + [(C1, F, "dark")] + PLAST(), BRICK(C0, F) + PLAST(), [bottom])
    wall(p, "y", 12, 0, 4, C0, Cg, BRICK(C0, F) + PLAST(), BRICK() + [(C1, F, "dark")] + PLAST(), [bottom])
    staff = door("staff", "wood", "y", 10, 4.4, 5.35, DOOR_H, 1.6, -1)
    swing = door("swing", "wood", "y", 10, 8.4, 9.3, DOOR_H, 1.6, 1)
    wall(p, "y", 10, 4, 11, F, Cg, BAR(), TILED(), [staff, swing])
    kdoor = door("kitchen", "wood", "x", 6, 14.0, 14.9, DOOR_H, 1.6, -1)
    wall(p, "x", 6, 10, 16, F, Cg, PLAST(), TILED(), [kdoor])

    # ---- cellar walls
    cz0, cz1 = C0, C1
    counting = door("counting", "wood", "x", 6, 2.5, 3.4, CDOOR_H, 1.6, -1, locked=True, cellar=True)
    wall(p, "x", 6, 0, 7, cz0, cz1, BRICK(), BRICK(), [counting])
    wall(p, "x", 6, 10, 11, cz0, cz1, BRICK(), BRICK(),
         [door("armory", "gate", "x", 6, 10.04, 10.96, CDOOR_H, 1.6, -1, locked=True, cellar=True)])
    wine_door = door("wine", "wood", "x", 6, 13.0, 13.9, CDOOR_H, 1.6, -1, cellar=True)
    wall(p, "x", 6, 11, 16, cz0, cz1, BRICK(), BRICK(), [wine_door])
    wall(p, "y", 7, 6, 11, cz0, cz1, BRICK(), BRICK())
    wall(p, "y", 11, 6, 11, cz0, cz1, BRICK(), BRICK())
    card_door = door("card", "wood", "y", 10, 4.5, 5.4, CDOOR_H, 1.6, -1, cellar=True)
    wall(p, "y", 10, 4, 6, cz0, cz1, BRICK(), BRICK(), [card_door])
    wall(p, "x", 4, 10, 12, cz0, F, BRICK(C0, F), BRICK())
    boiler_door = door("boiler", "metal", "x", 4, 13.0, 13.9, CDOOR_H, 1.6, 1, cellar=True)
    wall(p, "x", 4, 12, 16, cz0, cz1, BRICK(), BRICK(), [boiler_door])
    # a brick pillar in the card room holding up the bar floor
    pbox(p, 6.6, 2.7, 7.0, 3.1, C0, C1, "brick")
    # joists under the ground floor
    for py in (1.0, 2.5, 4.0, 5.5):
        pbox(p, 0, py - 0.08, 10, py + 0.08, C1 - 0.18, C1, {"s": "wood", "n": "wood", "b": "wood"})
    return p


# ------------------------------------------------------------------ furniture helpers
def table(p, px, py, w, d, h, top="wood", z=FLOOR, legs="wood"):
    pbox(p, px - w / 2, py - d / 2, px + w / 2, py + d / 2, z + h - 0.05, z + h,
         {"t": top, "n": legs, "s": legs, "w": legs, "e": legs, "b": legs}, split=False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = px + sx * (w / 2 - 0.06), py + sy * (d / 2 - 0.06)
            pbox(p, x - 0.03, y - 0.03, x + 0.03, y + 0.03, z, z + h - 0.05, legs, split=False)


def chair(p, px, py, face, z=FLOOR, seat="wood"):
    """face: direction the sitter looks, 'n','s','w','e'."""
    pbox(p, px - 0.2, py - 0.2, px + 0.2, py + 0.2, z + 0.42, z + 0.46, {"t": seat, "n": "wood", "s": "wood", "w": "wood", "e": "wood"}, split=False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = px + sx * 0.17, py + sy * 0.17
            pbox(p, x - 0.02, y - 0.02, x + 0.02, y + 0.02, z, z + 0.42, "wood", split=False)
    back = {"n": (px - 0.2, py + 0.17, px + 0.2, py + 0.2), "s": (px - 0.2, py - 0.2, px + 0.2, py - 0.17),
            "w": (px + 0.17, py - 0.2, px + 0.2, py + 0.2), "e": (px - 0.2, py - 0.2, px - 0.17, py + 0.2)}[face]
    pbox(p, *back, z + 0.46, z + 0.9, "wood", split=False)


def stool(p, px, py, z=FLOOR):
    cyl(p, px, py, z + 0.7, z + 0.76, 0.18, "leather", 8, top="leather")
    cyl(p, px, py, z, z + 0.7, 0.025, "chrome", 4)
    cyl(p, px, py, z + 0.28, z + 0.3, 0.14, "chrome", 6)


def crate(p, px, py, z, s=0.5, h=None, tile="crate"):
    pbox(p, px - s / 2, py - s / 2, px + s / 2, py + s / 2, z, z + (h or s), tile, split=False)


def keg(p, px, py, z, r=0.22, h=0.58):
    cyl(p, px, py, z, z + h, r, "keg", 8, top="metal")


def lamp_pendant(p, px, py, z_ceil, drop=0.6, r=0.18):
    cyl(p, px, py, z_ceil - drop, z_ceil, 0.01, "dark", 3)
    c = B(px, py)
    p.loft([ring((c.x, c.y, z_ceil - drop - 0.18), r, r, 8), ring((c.x, c.y, z_ceil - drop), r * 0.35, r * 0.35, 8)],
           "lamp", cap_bottom="lamp")


def bulb(p, px, py, z_ceil, drop=0.35):
    cyl(p, px, py, z_ceil - drop, z_ceil, 0.008, "dark", 3)
    cyl(p, px, py, z_ceil - drop - 0.1, z_ceil - drop, 0.045, "lamp", 6, bottom="lamp")


def bottles_row(p, px0, px1, py, z, n, axis="x"):
    for i in range(n):
        t = (i + 0.5) / n
        x, y = (px0 + (px1 - px0) * t, py) if axis == "x" else (py, px0 + (px1 - px0) * t)
        cyl(p, x, y, z, z + 0.26 + 0.04 * (i % 3), 0.035, "bottles", 5, top="dark")


def shelf_unit(p, px0, py0, px1, py1, z, h, levels, tile="wood"):
    pbox(p, px0, py0, px0 + 0.04 if px1 - px0 < py1 - py0 else px1, py1 if px1 - px0 < py1 - py0 else py0 + 0.04,
         z, z + h, tile, split=False)
    for k in range(levels):
        zz = z + 0.1 + (h - 0.1) * k / max(1, levels - 1)
        pbox(p, px0, py0, px1, py1, zz - 0.025, zz, tile, split=False)
    for x, y in ((px0, py0), (px1 - 0.04, py0), (px0, py1 - 0.04), (px1 - 0.04, py1 - 0.04)):
        pbox(p, x, y, x + 0.04, y + 0.04, z, z + h, tile, split=False)


def sofa(p, px0, py0, px1, py1, back_side, z=FLOOR, tile="fabric"):
    pbox(p, px0, py0, px1, py1, z, z + 0.42, tile, split=False)
    t = 0.2
    b = {"w": (px0, py0, px0 + t, py1), "e": (px1 - t, py0, px1, py1), "n": (px0, py0, px1, py0 + t),
         "s": (px0, py1 - t, px1, py1)}[back_side]
    pbox(p, *b, z + 0.42, z + 0.85, tile, split=False)
    if back_side in "we":
        for y in (py0, py1 - t):
            pbox(p, px0, y, px1, y + t, z + 0.42, z + 0.6, tile, split=False)
    else:
        for x in (px0, px1 - t):
            pbox(p, x, py0, x + t, py1, z + 0.42, z + 0.6, tile, split=False)


def fan(p, px, py, z_ceil):
    cyl(p, px, py, z_ceil - 0.45, z_ceil, 0.02, "brass", 4)
    cyl(p, px, py, z_ceil - 0.55, z_ceil - 0.45, 0.1, "brass", 6, top="brass", bottom="brass")
    c = B(px, py)
    for k in range(4):
        a = k * math.pi / 2 + 0.4
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0)) * 0.07
        z = z_ceil - 0.5
        q0 = c + d * 0.1 + Vector((0, 0, z))
        q1 = c + d * 0.7 + Vector((0, 0, z))
        p.quad(q0 - s, q1 - s, q1 + s, q0 + s, "wood")
        p.quad(q0 + s, q1 + s, q1 - s, q0 - s, "wood")


# ------------------------------------------------------------------ ground floor
def build_ground(pr, dc):
    F = FLOOR
    # ---- the bar: counter along px 6.6 with a flap gap by the staff door
    pbox(pr, 6.35, 5.5, 6.85, 9.8, F, F + 1.0, {"w": "bar_front", "s": "bar_front", "e": "wainscot", "n": "wainscot"})
    pbox(pr, 6.25, 5.45, 6.95, 9.9, F + 1.0, F + 1.08, "wood")
    pbox(pr, 6.85, 9.4, 8.2, 9.9, F, F + 1.08, {"s": "bar_front", "t": "wood", "e": "wood", "n": "wainscot"})
    cyl(dc, 6.28, 5.7, F + 0.12, F + 0.16, 0.025, "brass", 4)       # foot rail ends
    pbox(dc, 6.2, 5.6, 6.24, 9.8, F + 0.12, F + 0.16, "brass", split=False)
    # back bar cabinet, bottle shelves, mirror, clock
    pbox(pr, 9.45, 5.6, 10 - IN_T / 2, 8.25, F, F + 0.95, {"w": "wainscot", "t": "wood", "n": "wood", "s": "wood"})
    wall_card(dc, 10 - IN_T / 2, 5.7, 10 - IN_T / 2, 8.2, F + 1.2, F + 2.45, "bottles")
    wall_card(dc, 10 - IN_T / 2, 9.45, 10 - IN_T / 2, 10.9, F + 1.2, F + 2.3, "mirror")
    for z in (F + 1.18, F + 1.8):
        pbox(dc, 9.7, 5.7, 10 - IN_T / 2, 8.2, z - 0.03, z, "wood", split=False)
    bottles_row(dc, 5.8, 8.1, 9.68, F + 0.95, 12, axis="y")
    wall_card(dc, 10 - IN_T / 2, 6.6, 10 - IN_T / 2, 7.1, F + 2.55, F + 3.05, "clock")
    wall_card(dc, 10 - IN_T / 2, 10.9, 10 - IN_T / 2, 11.0, F + 1.4, F + 2.0, "calendar")
    # things on the counter: beer taps, register, glasses
    for py in (6.6, 6.9, 7.2):
        cyl(dc, 6.6, py, F + 1.08, F + 1.4, 0.022, "chrome", 4, top="red")
    pbox(dc, 6.4, 8.6, 6.85, 9.05, F + 1.08, F + 1.3, {"t": "metal", "w": "metal", "e": "metal", "n": "metal", "s": "metal"}, split=False)
    for k, py in enumerate((5.8, 7.8, 8.2, 9.3)):
        cyl(dc, 6.5, py, F + 1.08, F + 1.2, 0.04, "chrome", 5, top="dark")
    # beer crates behind the counter
    for k, (px, py) in enumerate(((9.5, 9.55), (9.5, 10.1), (9.0, 10.6), (9.55, 10.6))):
        crate(pr, px, py, F, 0.42, 0.3, "crate")
        if k < 2:
            crate(pr, px, py, F + 0.3, 0.42, 0.3, "crate")
    SPOTS["barman"] = G(7.6, 7.4, F)
    # bar stools
    for py in (6.0, 6.75, 7.5, 8.25, 9.0):
        stool(dc, 5.85, py)
    SPOTS["lookout"] = G(5.85, 8.25, F)
    # tables and chairs
    for (tx, ty) in ((1.4, 5.7), (4.1, 6.4), (1.4, 8.3), (2.4, 10.2)):
        table(pr, tx, ty, 0.8, 0.8, 0.75)
        cyl(dc, tx + 0.15, ty - 0.1, F + 0.75, F + 0.79, 0.07, "chrome", 6, top="dark")   # ashtray
        chair(dc, tx - 0.62, ty, "e")
        chair(dc, tx + 0.62, ty, "w")
        if ty < 10:
            chair(dc, tx, ty + 0.62, "n")
        lamp_pendant(dc, tx, ty, CEIL, 0.9)
    # jukebox, pinball and a slot machine against the WC/store wall
    pbox(pr, 3.6, 4.08, 4.4, 4.62, F, F + 1.55, {"s": "jukebox", "t": "wood", "w": "wood", "e": "wood"})
    pbox(pr, 4.8, 4.1, 5.45, 5.45, F + 0.75, F + 0.95, {"t": "pinball", "w": "dark", "e": "dark", "s": "dark", "n": "dark"})
    pbox(pr, 4.8, 4.1, 5.45, 4.25, F + 0.95, F + 1.75, {"s": "pinball", "w": "dark", "e": "dark", "t": "dark"})
    for x, y in ((4.85, 5.35), (5.4, 5.35), (4.85, 4.2), (5.4, 4.2)):
        pbox(pr, x - 0.03, y - 0.03, x + 0.03, y + 0.03, F, F + 0.75, "chrome", split=False)
    pbox(pr, 5.75, 4.08, 6.3, 4.55, F, F + 1.6, {"s": "slot", "w": "metal", "e": "metal", "t": "metal"})
    # TV on a bracket, high on the party wall
    pbox(pr, 0.05, 7.1, 0.55, 7.9, F + 2.15, F + 2.7, {"e": "tv", "n": "dark", "s": "dark", "t": "dark", "b": "dark"})
    # wall pictures
    wall_card(dc, 0, 9.5, 0, 8.7, F + 1.35, F + 2.15, "poster_a")
    wall_card(dc, 2.2, 4.0 + IN_T / 2, 2.9, 4.0 + IN_T / 2, F + 1.3, F + 2.1, "poster_b")
    wall_card(dc, 0, 5.4, 0, 4.9, F + 1.45, F + 1.95, "dartboard")
    wall_card(dc, 0, 10.7, 0, 10.0, F + 1.4, F + 1.95, "photo")
    wall_card(dc, 0, 9.0, 0, 5.0, F + 2.75, F + 3.05, "pennants")
    wall_card(dc, 6.8, 4.0 + IN_T / 2, 7.4, 4.0 + IN_T / 2, F + 2.3, F + 2.7, "news")
    fan(dc, 3.0, 7.4, CEIL)
    # coat stand by the door
    cyl(dc, 3.4, 10.6, F, F + 1.75, 0.025, "wood", 4)
    cyl(dc, 3.4, 10.6, F + 1.6, F + 1.7, 0.12, "dark", 4)
    # shutters over the front windows, upper storey (outside)
    for a, b in ((1.0, 2.6), (4.0, 5.6), (7.0, 8.6), (10.4, 12.0), (13.4, 15.0)):
        wall_card(dc, a, 11 + OUT_T - 0.05, b, 11 + OUT_T - 0.05, 4.2, 5.9, "shutter", 0.0)
    for a, b in ((1.5, 3.1), (6.4, 8.0), (12.6, 14.2)):
        wall_card(dc, b, -OUT_T + 0.05, a, -OUT_T + 0.05, 4.2, 5.9, "shutter", 0.0)
    for a, b in ((1.2, 2.0), (8.0, 9.6)):
        wall_card(dc, 16 + OUT_T - 0.05, b, 16 + OUT_T - 0.05, a, 4.2, 5.9, "shutter", 0.0)
    # lit windows (ground floor), seen from both sides
    for a, b, z0, z1 in ((0.6, 3.6, 0.9, 2.6), (6.0, 9.4, 0.9, 2.6), (12.0, 14.5, 1.3, 2.4)):
        wall_card(dc, a, 11 + 0.12, b, 11 + 0.12, z0, z1, "window", 0.0)
        wall_card(dc, b, 11 + 0.12, a, 11 + 0.12, z0, z1, "window", 0.0)
    for a, b, z0, z1 in ((7.4, 9.0, 1.2, 2.4),):
        wall_card(dc, 16.12, a, 16.12, b, z0, z1, "window", 0.0)
        wall_card(dc, 16.12, b, 16.12, a, z0, z1, "window", 0.0)
    for a, b, z0, z1 in ((5.0, 6.2, 2.0, 2.7), (13.4, 15.0, 1.7, 2.5)):
        wall_card(dc, b, -0.12, a, -0.12, z0, z1, "window", 0.0)
        wall_card(dc, a, -0.12, b, -0.12, z0, z1, "window", 0.0)
    # the sign and the awning
    wall_card(dc, 0.8, 11 + OUT_T, 9.2, 11 + OUT_T, 2.75, 3.35, "sign", 0.03)
    for (a, b) in ((0.3, 3.9), (5.7, 9.7)):
        q0, q1 = B(a, 11 + OUT_T, 2.7), B(b, 11 + OUT_T, 2.7)
        out = Vector((0, -1.0, -0.45))
        dc.quad(q0 + out, q1 + out, q1, q0, "awning")
        dc.quad(q1 + out, q0 + out, q0, q1, "awning")
    # street lamp bracket over the door
    lamp_pendant(dc, 4.6, 11.55, 3.05, 0.25, 0.14)
    SPOTS["lamp_door"] = G(4.6, 11.55, 2.6)

    # ---- WC: one cubicle, a basin, a mirror
    pbox(pr, 0.15, 0.15, 0.6, 0.55, F, F + 0.42, {"t": "porcelain", "s": "porcelain", "e": "porcelain", "w": "porcelain"})
    pbox(pr, 0.1, 0.0, 0.7, 0.18, F + 0.42, F + 0.85, "porcelain", split=False)
    pbox(pr, 2.1, 0.0, 2.7, 0.4, F + 0.75, F + 0.88, {"t": "sink", "s": "porcelain", "w": "porcelain", "e": "porcelain", "b": "porcelain"}, split=False)
    wall_card(dc, 2.15, 0.0, 2.65, 0.0, F + 1.2, F + 1.75, "mirror")
    wall_card(dc, 1.1, 0.0, 1.5, 0.0, F + 1.3, F + 1.8, "poster_b")
    pbox(pr, 0.9, 0.0, 0.95, 1.35, F, F + 2.0, "wood", split=False)   # cubicle partition
    bulb(dc, 1.5, 2.0, CEIL)

    # ---- storeroom: shelves of stock, kegs, crates, gas bottles
    shelf_unit(pr, 3.2, 0.05, 9.8, 0.6, F, 2.2, 4)
    for k in range(4):
        z = F + 0.1 + 2.1 * k / 3
        x = 3.3
        while x < 9.6:
            w = 0.35 + 0.1 * ((int(x * 7) + k) % 3)
            if (int(x * 3) + k) % 5:
                crate(dc, x + w / 2, 0.33, z, w * 0.9, 0.3, "carton" if (int(x * 5) + k) % 2 else "crate")
            x += w + 0.08
    for (x, y) in ((8.6, 1.4), (9.1, 1.4), (9.6, 1.4), (8.85, 1.85), (9.35, 1.85), (9.6, 2.4)):
        keg(pr, x, y, F)
    keg(pr, 8.85, 1.4, F + 0.58)
    keg(pr, 9.35, 1.4, F + 0.58)
    for (x, y) in ((3.4, 3.5), (3.75, 3.5)):
        cyl(pr, x, y, F, F + 1.0, 0.14, "keg", 8, top="metal")   # gas bottles
    for (x, y, h) in ((4.6, 2.2, 0.5), (5.2, 2.2, 0.5), (4.9, 2.2, 0.5)):
        crate(pr, x, y, F, 0.55, h)
    crate(pr, 4.9, 2.2, F + 0.5, 0.55, 0.45, "carton")
    SPOTS["loot_store_ammo"] = G(4.9, 2.2, F + 0.95)
    bulb(dc, 6.5, 2.0, CEIL)

    # ---- office: desk, safe, sofa, city map with pins
    table(pr, 14.2, 1.3, 1.5, 0.75, 0.76, "wood", F, "wood")
    pbox(pr, 14.6, 0.95, 14.95, 1.65, F, F + 0.7, "wood", split=False)       # drawers
    chair(dc, 14.2, 0.65, "s", F, "leather")
    pbox(dc, 13.65, 1.1, 13.95, 1.4, F + 0.76, F + 0.95, {"t": "radio", "s": "radio", "w": "dark", "e": "dark", "n": "dark"}, split=False)
    pbox(dc, 14.3, 1.2, 14.65, 1.45, F + 0.76, F + 0.79, "papers", split=False)
    cyl(dc, 14.85, 1.1, F + 0.76, F + 1.1, 0.015, "brass", 3)
    cyl(dc, 14.85, 1.1, F + 1.05, F + 1.15, 0.08, "lamp", 6, top="brass")
    pbox(pr, 15.35, 0.05, 15.95, 0.65, F, F + 0.9, {"s": "safe", "w": "metal", "e": "metal", "t": "metal", "n": "metal"})
    SPOTS["loot_office_cash"] = G(14.0, 1.35, F + 0.76)
    SPOTS["safe_office"] = G(15.65, 0.95, F)
    sofa(pr, 12.05, 1.0, 12.9, 3.2, "w", F, "leather")
    pbox(pr, 15.4, 3.0, 15.95, 3.9, F, F + 1.3, {"w": "metal", "t": "metal", "n": "metal", "s": "metal"})   # filing cabinet
    wall_card(dc, 12.5, 0.0, 13.3, 0.0, F + 1.3, F + 1.9, "calendar")
    wall_card(dc, 16, 1.2, 16, 2.6, F + 1.4, F + 2.1, "citymap")
    wall_card(dc, 12.0 + IN_T / 2, 3.3, 12.0 + IN_T / 2, 2.5, F + 1.4, F + 2.0, "photo")
    pbox(dc, 13.0, 2.4, 14.6, 3.6, F, F + 0.012, "rug", split=False)
    lamp_pendant(dc, 14.0, 2.0, CEIL, 0.6)

    # ---- back corridor: the alarm bell, coat hooks, a mop
    SPOTS["bell_ground"] = G(15.2, 4.0 + IN_T / 2, F + 2.45)
    wall_card(dc, 12.2, 6.0 - IN_T / 2, 11.0, 6.0 - IN_T / 2, F + 1.5, F + 1.7, "wood")
    cyl(dc, 15.6, 5.6, F, F + 0.3, 0.15, "metal", 8, top="dark")
    cyl(dc, 15.6, 5.6, F + 0.2, F + 1.3, 0.012, "wood", 3)
    bulb(dc, 13.0, 5.0, CEIL)

    # ---- kitchen: worktop along the front, stove, fridge, prep table, shelves
    pbox(pr, 10.1, 10.35, 16, 11, F, F + 0.9, {"n": "steel", "t": "steel", "w": "steel"})
    pbox(dc, 12.5, 10.45, 13.3, 10.95, F + 0.9, F + 0.91, "sink", split=False)
    pbox(pr, 15.35, 6.9, 16, 8.2, F, F + 0.9, {"w": "metal", "t": "stove", "n": "metal", "s": "metal"})
    pbox(dc, 15.6, 6.9, 16, 8.2, F + 1.7, F + 2.2, {"w": "steel", "b": "steel", "n": "steel", "s": "steel"})  # hood
    cyl(dc, 15.6, 7.2, F + 0.9, F + 1.12, 0.14, "steel", 8, top="dark")        # pot
    cyl(dc, 15.65, 7.85, F + 0.9, F + 1.0, 0.16, "dark", 8, top="dark")         # frying pan
    SPOTS["cook"] = G(14.9, 7.55, F)
    pbox(pr, 15.2, 8.6, 16, 9.4, F, F + 1.85, {"w": "fridge", "t": "porcelain", "n": "porcelain", "s": "porcelain"})
    table(pr, 12.8, 8.2, 1.6, 0.8, 0.88, "steel", F, "steel")
    for k, x in enumerate((12.3, 12.7, 13.1)):
        cyl(dc, x, 8.1, F + 0.88, F + 0.95 + 0.05 * k, 0.09, "steel", 6, top="dark")
    pbox(dc, 13.3, 8.0, 13.6, 8.35, F + 0.88, F + 0.9, "wood", split=False)
    shelf_unit(pr, 10.1, 6.1, 10.45, 8.0, F + 1.4, 0.8, 3, "steel")
    for k in range(5):
        cyl(dc, 10.27, 6.3 + k * 0.35, F + 1.45 + 0.4 * (k % 2), F + 1.6 + 0.4 * (k % 2), 0.1, "steel", 6, top="dark")
    wall_card(dc, 11.8, 11.0, 11.0, 11.0, F + 1.35, F + 2.0, "calendar")
    crate(pr, 11.0, 9.6, F, 0.45, 0.35, "carton")
    lamp_pendant(dc, 13.0, 8.4, CEIL, 0.5)
    # the street side: phone line junction box, bins
    SPOTS["phone_box"] = G(16 + OUT_T, 9.8, 1.6)
    for (x, y) in ((16.7, 6.6), (16.7, 7.4)):
        cyl(pr, x, y, 0.0, 0.95, 0.3, "metal", 8, top="dark")


# ------------------------------------------------------------------ cellar
def build_cellar(pr, dc, cut):
    Z = C0
    # ---- card room: the card table under a lamp, sofa, bar cart, dartboard
    pbox(dc, 3.2, 1.6, 5.8, 4.0, Z, Z + 0.012, "rug", split=False)
    table(pr, 4.5, 2.8, 1.3, 1.3, 0.76, "felt", Z, "wood")
    for (x, y, f) in ((3.6, 2.8, "e"), (5.4, 2.8, "w"), (4.5, 1.9, "s"), (4.5, 3.7, "n")):
        chair(dc, x, y, f, Z)
    for (x, y) in ((4.2, 2.6), (4.8, 3.0), (4.5, 2.4)):
        pbox(dc, x - 0.1, y - 0.07, x + 0.1, y + 0.07, Z + 0.76, Z + 0.78, "cream", split=False)   # cards
    pbox(dc, 4.35, 2.7, 4.65, 2.95, Z + 0.76, Z + 0.82, "cash", split=False)
    cyl(dc, 4.9, 2.5, Z + 0.76, Z + 1.04, 0.035, "bottles", 5, top="dark")
    lamp_pendant(dc, 4.5, 2.8, C1, 0.75, 0.25)
    SPOTS["cards"] = [G(3.6, 2.8, Z), G(5.4, 2.8, Z), G(4.5, 1.9, Z)]
    SPOTS["loot_card_cash"] = G(4.5, 2.82, Z + 0.76)
    sofa(pr, 0.05, 0.6, 0.95, 3.0, "w", Z, "fabric")
    table(pr, 1.6, 1.8, 0.6, 0.9, 0.42, "wood", Z, "wood")
    pbox(dc, 1.4, 1.5, 1.8, 1.8, Z + 0.42, Z + 0.45, "news", split=False)
    wall_card(dc, 0, 5.3, 0, 4.4, Z + 1.1, Z + 1.9, "poster_a")
    wall_card(dc, 2.0, 0.0, 2.5, 0.0, Z + 1.2, Z + 1.7, "dartboard")
    wall_card(dc, 6.0, 0.0, 7.2, 0.0, Z + 1.1, Z + 1.9, "poster_b")
    wall_card(dc, 0, 1.6, 0, 0.8, Z + 1.3, Z + 1.75, "clock")
    shelf_unit(pr, 8.0, 0.05, 9.8, 0.45, Z, 1.8, 3)
    bottles_row(dc, 8.1, 9.7, 0.25, Z + 0.95, 8)
    bottles_row(dc, 8.1, 9.7, 0.25, Z + 1.8, 6)
    pbox(pr, 8.2, 0.08, 8.9, 0.42, Z + 0.1, Z + 0.55, {"s": "tv", "t": "dark", "w": "dark", "e": "dark"}, split=False)
    for (x, y) in ((8.8, 5.4), (9.4, 5.4), (9.4, 4.9)):
        crate(pr, x, y, Z, 0.5)
    crate(pr, 9.1, 5.4, Z + 0.5, 0.5)
    SPOTS["loot_card_ammo"] = G(9.4, 4.9, Z + 0.5)
    cyl(pr, 0.6, 5.3, Z, Z + 0.85, 0.28, "keg", 8, top="metal")      # oil drum table
    bulb(dc, 7.8, 4.4, C1)

    # ---- counting room: desk with the counting machine, cash, safe, ledger
    pbox(dc, 1.8, 7.6, 4.8, 9.8, Z, Z + 0.012, "rug", split=False)
    table(pr, 3.3, 8.6, 1.8, 0.85, 0.76, "wood", Z, "wood")
    pbox(pr, 3.9, 8.25, 4.15, 8.95, Z, Z + 0.7, "wood", split=False)
    chair(dc, 3.3, 9.35, "n", Z, "leather")
    pbox(dc, 2.6, 8.35, 3.0, 8.7, Z + 0.76, Z + 0.98, {"n": "counter_mc", "t": "metal", "w": "metal", "e": "metal", "s": "metal"}, split=False)
    cyl(dc, 4.0, 8.4, Z + 0.76, Z + 1.18, 0.012, "brass", 3)
    cyl(dc, 4.0, 8.4, Z + 1.12, Z + 1.22, 0.09, "lamp", 6, top="brass")
    SPOTS["tio"] = G(3.3, 9.3, Z)
    SPOTS["enforcer"] = G(2.95, 5.2, Z)
    SPOTS["loot_count_cash"] = [G(3.3, 8.5, Z + 0.76), G(3.7, 8.7, Z + 0.76)]
    SPOTS["loot_ledger"] = G(2.3, 8.75, Z + 0.76)
    pbox(pr, 0.05, 10.2, 0.75, 10.95, Z, Z + 1.1, {"e": "safe", "n": "metal", "t": "metal"})
    SPOTS["loot_count_brick"] = G(0.4, 9.85, Z)
    pbox(pr, 6.2, 6.1, 6.95, 6.6, Z, Z + 1.3, {"s": "metal", "t": "metal", "w": "metal"})
    wall_card(dc, 0, 9.4, 0, 7.6, Z + 1.0, Z + 1.9, "citymap")
    wall_card(dc, 6.0, 11.0, 5.0, 11.0, Z + 1.2, Z + 1.9, "photo")
    for (x, y) in ((5.8, 10.3), (6.4, 10.3), (6.1, 9.7)):
        crate(pr, x, y, Z, 0.5, 0.4, "carton")
    lamp_pendant(dc, 3.3, 8.6, C1, 0.5)

    # ---- armory cage: chain-link front to the card room, rack of guns
    pbox(cut, 7.0, 6.0 - 0.02, 10.0, 6.0 + 0.02, Z, C1, {"n": "chain", "s": "chain"})
    for px in (7.05, 8.5, 9.95):
        pbox(pr, px - 0.04, 5.96, px + 0.04, 6.04, Z, C1, "metal", split=False)
    pbox(pr, 7.0, 5.97, 10.0, 6.03, Z + 1.0, Z + 1.05, "metal", split=False)
    wall_card(dc, 10.8, 11.0, 7.2, 11.0, Z + 0.6, Z + 2.0, "gunrack")
    pbox(pr, 7.15, 10.7, 10.85, 11.0, Z + 0.55, Z + 0.6, "wood", split=False)
    for k in range(6):                          # long guns on the rack (decor, the pickups sit on the bench)
        x = 7.5 + k * 0.55
        pbox(dc, x - 0.03, 10.85, x + 0.03, 10.95, Z + 0.6, Z + 1.75, "dark", split=False)
        pbox(dc, x - 0.05, 10.82, x + 0.05, 10.95, Z + 0.6, Z + 0.9, "wood", split=False)
    table(pr, 8.6, 8.6, 1.8, 0.7, 0.85, "wood", Z, "metal")
    SPOTS["loot_armory_guns"] = [G(8.1, 8.6, Z + 0.85), G(9.1, 8.6, Z + 0.85)]
    for (x, y) in ((7.4, 6.5), (7.4, 7.0), (7.4, 7.5)):
        pbox(pr, x - 0.25, y - 0.2, x + 0.25, y + 0.2, Z, Z + 0.3, "ammo", split=False)
    pbox(pr, 7.15, 6.3, 7.65, 6.7, Z + 0.3, Z + 0.6, "ammo", split=False)
    SPOTS["loot_armory_ammo"] = [G(7.4, 7.5, Z + 0.3), G(10.4, 7.0, Z)]
    bulb(dc, 9.0, 8.5, C1)

    # ---- old wine cellar: racks, mattresses, the sleeper
    for (a, b) in ((6.2, 8.4), (8.6, 10.9)):
        pbox(pr, 15.55, a, 16, b, Z, Z + 1.9, {"w": "wine", "t": "wood", "n": "wood", "s": "wood"})
    pbox(pr, 11.1, 10.55, 13.0, 11, Z, Z + 1.9, {"s": "wine", "t": "wood", "w": "wood", "e": "wood"})
    pbox(pr, 11.6, 7.2, 12.5, 9.2, Z, Z + 0.18, {"t": "mattress", "w": "mattress", "e": "mattress", "n": "mattress", "s": "mattress"}, split=False)
    pbox(pr, 13.2, 8.6, 14.9, 9.5, Z, Z + 0.18, {"t": "mattress", "w": "mattress", "e": "mattress", "n": "mattress", "s": "mattress"}, split=False)
    pbox(dc, 11.65, 7.25, 12.0, 7.55, Z + 0.18, Z + 0.28, "cream", split=False)     # pillow
    SPOTS["sleeper"] = G(12.05, 8.2, Z + 0.18)
    chair(dc, 14.5, 7.0, "w", Z)
    pbox(dc, 14.32, 6.85, 14.7, 7.15, Z + 0.46, Z + 0.5, "fabric", split=False)
    crate(pr, 13.6, 10.4, Z, 0.5, 0.45)
    SPOTS["loot_wine_cash"] = G(13.6, 10.4, Z + 0.45)
    cyl(dc, 14.2, 7.6, Z, Z + 0.3, 0.035, "bottles", 5, top="dark")
    bulb(dc, 13.5, 8.5, C1)

    # ---- boiler room: boiler, pipes, coal heap under the chute, the fuse box
    cyl(pr, 14.3, 1.4, Z, Z + 1.7, 0.62, "boiler", 10, top="metal")
    cyl(dc, 14.3, 1.4, Z + 1.7, C1, 0.1, "metal", 6)
    pbox(dc, 12.3, 0.05, 16, 0.18, C1 - 0.3, C1 - 0.18, "metal", split=False)
    pbox(dc, 12.3, 0.05, 12.42, 4.0, C1 - 0.3, C1 - 0.18, "metal", split=False)
    c = B(15.4, 2.8)
    pr.blob((c.x, c.y, Z), 0.75, "coal", seed=3, squash=0.6)
    SPOTS["fuse_box"] = G(12.0 + IN_T / 2, 2.6, Z + 1.35)
    pbox(dc, 15.3, 2.2, 16.0, 3.0, C1 - 0.55, C1 - 0.5, "metal", split=False)       # chute mouth
    pbox(dc, 13.2, 3.4, 13.5, 3.9, Z, Z + 1.2, "wood", split=False)                 # shovel handle (leaning board)
    bulb(dc, 13.4, 2.6, C1)
    # ---- cellar corridor
    SPOTS["bell_cellar"] = G(11.2, 6.0 - IN_T / 2, Z + 1.75)
    bulb(dc, 13.0, 5.0, C1)
    # ---- the stairs: 15 steps from py 4.0 (ground) to py 1.0 (cellar)
    n = 15
    rise = (FLOOR - C0) / n
    run = 3.0 / n
    for k in range(n):
        py1 = 4.0 - k * run
        py0 = py1 - run
        z = FLOOR - (k + 1) * rise
        pbox(dc, 10.08, py0, 11.92, py1, z - 0.04, z + 0.0, {"t": "wood", "s": "wood", "b": "dark"}, split=False)
        pbox(dc, 10.08, py0, 11.92, py1, C0, z - 0.04, {"s": "dark"}, split=False)
    for px in (10.12, 11.88):
        a = B(px, 4.0, FLOOR + 0.9)
        b = B(px, 1.0, C0 + 0.9)
        d = Vector((0.03, 0, 0))
        dc.quad(a - d, b - d, b + d + Vector((0, 0, 0.05)), a + d + Vector((0, 0, 0.05)), "wood")
        dc.quad(b - d, a - d, a + d + Vector((0, 0, 0.05)), b + d + Vector((0, 0, 0.05)), "wood")
    bulb(dc, 11.0, 2.0, CEIL, 0.6)
    SPOTS["stair_top"] = G(11.0, 4.6, FLOOR)
    SPOTS["stair_bottom"] = G(11.0, 0.5, C0)


def build_ramp():
    p = Part("hideout_ramp", HIDEOUT, HIDEOUT_SIZE)
    # The ramp reaches the floor a little before the top step and runs on
    # flat over the corridor slab's edge: that edge stands a few cm into
    # the stairwell, and a lip on a 42-degree slope stops the player dead.
    a0, a1 = B(10.05, 3.9, FLOOR + 0.004), B(11.95, 3.9, FLOOR + 0.004)
    b0, b1 = B(10.05, 0.85, C0), B(11.95, 0.85, C0)
    c0, c1 = B(10.05, 4.3, FLOOR + 0.004), B(11.95, 4.3, FLOOR + 0.004)
    p.quad(b1, b0, a0, a1, "dark")   # faces up
    p.quad(a1, a0, c0, c1, "dark")
    return p


# ------------------------------------------------------------------ movable parts
def build_door(name, tile, gate=False):
    p = Part(name, HIDEOUT, HIDEOUT_SIZE)
    p.origin = (0, 0, 0)
    t = 0.045
    if gate:
        p.box((0.0, -0.02, 0.0), (1.0, 0.02, 1.0), {"-y": "chain", "+y": "chain"})
        p.box((0.0, -0.02, 1.0), (1.0, 0.02, 1.95), {"-y": "chain", "+y": "chain"})
        for x0 in (0.0, 0.96):
            p.box((x0, -0.03, 0), (x0 + 0.04, 0.03, 1.95), {s: "metal" for s in ("-y", "+y", "+x", "-x", "+z")})
        for z0 in (0.0, 0.95, 1.91):
            p.box((0, -0.03, z0), (1.0, 0.03, z0 + 0.04), {s: "metal" for s in ("-y", "+y", "+z", "-z")})
        return p
    p.box((0.0, -t / 2, 0.0), (1.0, t / 2, 1.0), {"-y": tile, "+y": tile, "+x": "dark", "-x": "dark", "+z": "dark"})
    return p


def build_loot():
    out = []
    p = Part("loot_cash", HIDEOUT, HIDEOUT_SIZE)        # a few bundles of notes
    for k, (x, y, z) in enumerate(((0, 0, 0), (0.07, 0.02, 0), (0.03, -0.01, 0.035))):
        p.box((x - 0.08, y - 0.035, z), (x + 0.08, y + 0.035, z + 0.035), {s: "cash" for s in ("-y", "+y", "+x", "-x", "+z")})
    out.append(p)
    p = Part("loot_brick", HIDEOUT, HIDEOUT_SIZE)       # a taped brick of cash
    p.box((-0.16, -0.09, 0), (0.16, 0.09, 0.12), {s: "cash" for s in ("-y", "+y", "+x", "-x")} | {"+z": "carton"})
    out.append(p)
    p = Part("loot_ammo", HIDEOUT, HIDEOUT_SIZE)        # olive ammo can
    p.box((-0.14, -0.07, 0), (0.14, 0.07, 0.17), {s: "ammo" for s in ("-y", "+y", "+x", "-x", "+z")})
    p.box((-0.05, -0.012, 0.17), (0.05, 0.012, 0.2), {s: "metal" for s in ("-y", "+y", "+x", "-x", "+z")})
    out.append(p)
    p = Part("loot_ledger", HIDEOUT, HIDEOUT_SIZE)      # the gang's book
    p.box((-0.12, -0.16, 0), (0.12, 0.16, 0.04), {"+z": "ledger", "-y": "papers", "+y": "leather", "+x": "papers", "-x": "leather"})
    out.append(p)
    return out


def build_mounts():
    out = []
    p = Part("alarm_bell", HIDEOUT, HIDEOUT_SIZE)
    p.box((-0.1, 0.0, -0.1), (0.1, 0.04, 0.1), {s: "metal" for s in ("-y", "+x", "-x", "+z", "-z")})
    rings = []
    for k, (r, dy) in enumerate(((0.15, 0.04), (0.14, -0.06), (0.08, -0.12))):
        rr = ring((0, 0, 0), r, r, 10)
        rings.append([Vector((v.x, dy, v.y)) for v in rr])
    p.loft(rings, "bell", cap_top="bell")
    out.append(p)
    p = Part("fuse_box", HIDEOUT, HIDEOUT_SIZE)
    p.box((-0.25, -0.14, -0.35), (0.25, 0.0, 0.35), {"-y": "fusebox", "+x": "metal", "-x": "metal", "+z": "metal", "-z": "metal"})
    p.box((0.25, -0.1, 0.0), (0.3, -0.06, 0.18), {s: "red" for s in ("-y", "+x", "-x", "+z")})   # lever
    out.append(p)
    p = Part("phone_box", HIDEOUT, HIDEOUT_SIZE)
    p.box((-0.18, -0.1, -0.25), (0.18, 0.0, 0.25), {"-y": "phonebox", "+x": "metal", "-x": "metal", "+z": "metal", "-z": "metal"})
    p.box((-0.02, -0.04, -1.6), (0.02, 0.0, -0.25), {"-y": "dark", "+x": "dark", "-x": "dark"})     # cable down the wall
    out.append(p)
    return out


def _fix(b):
    """Recenters mount parts: built around the origin already (Blender -y = out of the wall)."""
    return b


def write_spots():
    path = os.path.join(ROOT, "scripts", "raid", "bar_gaivota_spots.gd")
    os.makedirs(os.path.dirname(path), exist_ok=True)

    def v(t):
        return "Vector3(%s, %s, %s)" % t

    def val(x):
        if isinstance(x, tuple):
            return v(x)
        if isinstance(x, list):
            return "[" + ", ".join(val(i) for i in x) + "]"
        if isinstance(x, bool):
            return "true" if x else "false"
        if isinstance(x, (int, float)):
            return repr(round(x, 4))
        if isinstance(x, dict):
            return "{" + ", ".join('"%s": %s' % (k, val(i)) for k, i in x.items()) + "}"
        return '"%s"' % x
    lines = ["class_name BarGaivotaSpots",
             "## Written by tools/env/build_hideout.py: do not edit by hand.",
             "## Godot local space of the hideout node (front door to +Z, plan px 0 at x -8).",
             "",
             "const FLOOR := %s" % FLOOR, "const CEIL := %s" % CEIL, "const CELLAR := %s" % C0,
             "const CELLAR_CEIL := %s" % C1, ""]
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
    mat = atlas_material("hideout", os.path.join(ROOT, "models", "env", "hideout_atlas.png"))
    shell = build_shell()
    props = Part("hideout_props", HIDEOUT, HIDEOUT_SIZE)
    decor = Part("hideout_decor", HIDEOUT, HIDEOUT_SIZE)
    cut = Part("hideout_cut", HIDEOUT, HIDEOUT_SIZE)
    build_ground(props, decor)
    build_cellar(props, decor, cut)
    parts = [shell, props, decor, cut, build_ramp(), build_door("door_wood", "door_wood"),
             build_door("door_metal", "door_metal"), build_door("door_gate", None, gate=True)]
    parts += build_loot() + build_mounts()
    export(parts, mat, os.path.join(ROOT, "models", "env", "hideout.glb"))
    write_spots()


if __name__ == "__main__":
    main()
