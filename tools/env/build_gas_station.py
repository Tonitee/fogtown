"""Builds the gas station kit and exports models/env/gas.glb.

    python3 tools/env/build_gas_station.py <repo_root>

A small late-70s roadside station, original design (no real brand).
Blender coordinates (Z up), front of every piece toward -Y (= +Z in Godot),
origin at the middle of the footprint on the ground.

Objects:
  gas_pump      0.62 x 0.42 m dispenser, 1.87 m tall with its lit GAS box;
                dials on both faces (-Y and +Y), a hose and holstered nozzle
                on the +X side
  gas_island    6 x 1.4 m concrete island, 0.18 m high, hazard-striped ends;
                the pumps stand on it at x = -1.3 and +1.3
  gas_canopy    10 x 9 m flat canopy, underside at 4.4 m, on two columns
                standing on the island (x = -2.6 and +2.6)
  gas_sign      price sign on a pole: 2.4 x 1.8 m board, top at 7 m
  gas_kiosk     3.2 x 2.8 m cashier booth, 3 m tall plus roof; cashier
                window and door on the front, REPAIRS / OIL sign on the sides

Runs in Blender's Python (bpy) or plain Python 3 (glbkit writes the .glb).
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
except ImportError:
    from glbkit import Vector  # noqa: E402

from layout import GAS, GAS_SIZE  # noqa: E402
from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402

PUMP_W, PUMP_D, PUMP_H = 0.62, 0.42, 1.55
ISLAND_H = 0.18


def new(name):
    return Part(name, GAS, GAS_SIZE)


def tube(p, pts, r, tile):
    """Square tube along a polyline (hoses). Four sides per segment."""
    pts = [Vector(q) for q in pts]
    for a, b in zip(pts, pts[1:]):
        d = b - a
        ln = math.sqrt(d.dot(d)) or 1.0
        d = d / ln
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        u = d.cross(ref)
        u = u / math.sqrt(u.dot(u))
        v = d.cross(u)
        ring = [u * r, v * r, -u * r, -v * r]
        for i in range(4):
            j = (i + 1) % 4
            p.quad(a + ring[j], a + ring[i], b + ring[i], b + ring[j], tile)


def build_pump():
    p = new("gas_pump")
    hw, hd = PUMP_W / 2, PUMP_D / 2
    p.box((-hw, -hd, 0), (hw, hd, PUMP_H), {"-y": "pump_front", "+y": "pump_front",
                                          "+x": "pump_side", "-x": "pump_side", "+z": "metal"})
    # lit sign box on a short neck
    p.box((-0.05, -0.05, PUMP_H), (0.05, 0.05, PUMP_H + 0.04), {s: "metal" for s in ("-y", "+y", "+x", "-x")})
    sw, sd = 0.33, 0.1
    z0, z1 = PUMP_H + 0.04, PUMP_H + 0.36
    p.box((-sw, -sd, z0), (sw, sd, z1), {"-y": "pump_sign", "+y": "pump_sign",
                                         "+x": "sign_end", "-x": "sign_end", "+z": "metal", "-z": "metal"})
    # holster on the +X side, nozzle hanging in it
    x = hw
    p.box((x, -0.08, 0.9), (x + 0.1, 0.08, 1.12), {"-y": "metal", "+y": "metal", "+x": "nozzle",
                                                  "+z": "metal", "-z": "metal"})
    p.box((x + 0.02, -0.03, 1.12), (x + 0.08, 0.03, 1.22), {s: "hose" for s in ("-y", "+y", "+x", "-x", "+z")})
    # hose: out of the side port, a loop down toward the ground, up into the nozzle
    tube(p, [(x, 0.0, 1.30), (x + 0.12, 0.0, 1.22), (x + 0.2, 0.02, 0.8), (x + 0.18, 0.04, 0.42),
             (x + 0.1, 0.04, 0.34), (x + 0.06, 0.02, 0.5), (x + 0.05, 0.0, 0.9)], 0.022, "hose")
    return p


def build_island():
    p = new("gas_island")
    L, W = 3.0, 0.7
    p.box((-L, -W, 0), (L, W, ISLAND_H), {"+z": "concrete", "-y": "concrete", "+y": "concrete",
                                         "+x": "hazard", "-x": "hazard"})
    # bumper posts at both ends, so a sloppy driver hits steel, not the pump
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * (L - 0.25), sy * (W - 0.2)
            p.box((cx - 0.06, cy - 0.06, ISLAND_H), (cx + 0.06, cy + 0.06, 1.0),
                  {"-y": "hazard", "+y": "hazard", "+x": "hazard", "-x": "hazard", "+z": "metal"})
    return p


def build_canopy():
    p = new("gas_canopy")
    for cx in (-2.6, 2.6):
        p.box((cx - 0.15, -0.15, ISLAND_H), (cx + 0.15, 0.15, 4.4),
              {"-y": "column", "+y": "column", "+x": "column", "-x": "column"})
    X, Y, Z0, Z1 = 5.0, 4.5, 4.4, 5.2
    # long sides carry the lettering, short ends the plain band; split into
    # 2.5 m bays so the band isn't stretched
    def band(a, b, tile):
        n = max(1, round(math.dist((a[0], a[1]), (b[0], b[1])) / 5.0))
        for k in range(n):
            pa = [a[i] + (b[i] - a[i]) * k / n for i in range(2)]
            pb = [a[i] + (b[i] - a[i]) * (k + 1) / n for i in range(2)]
            p.quad(Vector((pa[0], pa[1], Z0)), Vector((pb[0], pb[1], Z0)),
                   Vector((pb[0], pb[1], Z1)), Vector((pa[0], pa[1], Z1)), tile)
    band((-X, -Y), (X, -Y), "fascia_text")
    band((X, Y), (-X, Y), "fascia_text")
    band((X, -Y), (X, Y), "fascia")
    band((-X, Y), (-X, -Y), "fascia")
    # underside in 4 x 4-ish panels (PS1-style tessellation), roof on top
    nx, ny = 3, 2
    for i in range(nx):
        for j in range(ny):
            x0, x1 = -X + 2 * X * i / nx, -X + 2 * X * (i + 1) / nx
            y0, y1 = -Y + 2 * Y * j / ny, -Y + 2 * Y * (j + 1) / ny
            p.quad(Vector((x0, y1, Z0)), Vector((x1, y1, Z0)), Vector((x1, y0, Z0)), Vector((x0, y0, Z0)),
                   "canopy_under")
            p.quad(Vector((x0, y0, Z1)), Vector((x1, y0, Z1)), Vector((x1, y1, Z1)), Vector((x0, y1, Z1)), "roof")
    return p


def build_sign():
    p = new("gas_sign")
    p.box((-0.12, -0.12, 0), (0.12, 0.12, 5.2), {"-y": "pole", "+y": "pole", "+x": "pole", "-x": "pole"})
    p.box((-1.2, -0.15, 5.2), (1.2, 0.15, 7.0), {"-y": "board", "+y": "board", "+x": "red", "-x": "red",
                                               "+z": "red", "-z": "red"})
    return p


def build_kiosk():
    p = new("gas_kiosk")
    X, Y, H = 1.6, 1.4, 3.0
    UPV = Vector((0, 0, H))

    def wall(a, b, tile):
        a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
        p.quad(a, b, b + UPV, a + UPV, tile)

    wall((-X, -Y), (0, -Y), "kiosk_win")
    wall((0, -Y), (X, -Y), "kiosk_door")
    wall((X, -Y), (X, Y), "kiosk_side")
    wall((X, Y), (-X, Y), "kiosk_side")
    wall((-X, Y), (-X, -Y), "kiosk_side")
    o = 0.25
    p.box((-X - o, -Y - o, H), (X + o, Y + o, H + 0.3),
          {"-y": "kiosk_trim", "+y": "kiosk_trim", "+x": "kiosk_trim", "-x": "kiosk_trim",
           "+z": "kiosk_roof", "-z": "kiosk_roof"})
    return p


def build():
    return [build_pump(), build_island(), build_canopy(), build_sign(), build_kiosk()]


def main():
    reset_scene()
    mat = atlas_material("gas", os.path.join(ROOT, "models", "env", "gas_atlas.png"))
    export(build(), mat, os.path.join(ROOT, "models", "env", "gas.glb"))


main()
