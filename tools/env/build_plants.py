"""Builds the street plants and trees and exports models/env/plants.glb.

    python3 tools/env/build_plants.py <repo_root>

Objects (origin at ground level, Blender Z up):
  tree_street  broadleaf street tree, ~6 m: lumpy canopy + cut-out leaf cards
  tree_dead    bare twisted tree, ~5 m (vacant lots, haunted corners)
  tree_pine    three-tier conifer, ~6 m (parks, yards)
  bush         rounded shrub, ~1 m
  planter      concrete sidewalk trough with a clipped shrub
  pot_plant    terracotta pot with a small shrub (shop doorways)
  weeds        cut-out grass tuft for kerbs and cracks
  tree_pit     iron grate around a street tree's base
"""
import math
import os
import random
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))

import bpy  # noqa: E402,F401  (registers mathutils)
from mathutils import Vector  # noqa: E402

from layout import PLANTS, PLANTS_SIZE  # noqa: E402
from meshkit import Part, ring, reset_scene, atlas_material, export  # noqa: E402


def part(name):
    return Part(name, PLANTS, PLANTS_SIZE)


def limb(p, path, r0, r1, tile, sides=5, seed=0):
    """Tapered branch along a polyline of points."""
    rnd = random.Random(seed)
    rings = []
    for i, pt in enumerate(path):
        t = i / (len(path) - 1)
        r = r0 + (r1 - r0) * t
        pt = Vector(pt)
        if i < len(path) - 1:
            d = (Vector(path[i + 1]) - pt).normalized()
        else:
            d = (pt - Vector(path[i - 1])).normalized()
        ex = Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0))
        ex = (ex - d * ex.dot(d)).normalized()
        ey = d.cross(ex)
        rings.append([pt + (ex * math.cos(a) + ey * math.sin(a)) * r * (1 + rnd.uniform(-0.1, 0.1))
                      for a in (2 * math.pi * k / sides for k in range(sides))])
    p.loft(rings, tile)


def tree_street():
    p = part("tree_street")
    # trunk with a slight lean and a root flare
    path = [(0, 0, 0), (0.02, 0, 0.6), (0.05, 0.02, 1.5), (0.06, 0.04, 2.5)]
    rings = []
    for i, (x, y, z) in enumerate(path):
        r = [0.22, 0.15, 0.13, 0.11][i]
        rings.append(ring((x, y, z), r, r, 6, phase=i * 0.3))
    p.loft(rings, "bark")
    # main forks up into the crown
    limb(p, [(0.06, 0.04, 2.4), (-0.4, 0.2, 3.2), (-0.8, 0.3, 3.9)], 0.09, 0.04, "bark", 4, 1)
    limb(p, [(0.06, 0.04, 2.4), (0.5, -0.2, 3.3), (0.9, -0.2, 4.0)], 0.09, 0.04, "bark", 4, 2)
    limb(p, [(0.06, 0.04, 2.4), (0.1, 0.3, 3.4), (0.0, 0.5, 4.3)], 0.08, 0.04, "bark", 4, 3)
    # crown: overlapping lumps, wider than tall, sagging a little at the edges
    lumps = [((0, 0.1, 4.3), 1.35), ((-1.0, 0.3, 3.8), 1.0), ((1.0, -0.3, 3.9), 1.0),
             ((0.2, -0.9, 4.0), 0.95), ((-0.3, 1.0, 4.0), 0.95), ((0.3, -0.2, 5.1), 0.85),
             ((-0.6, -0.5, 4.8), 0.75), ((0.7, 0.6, 4.7), 0.8)]
    for i, (c, r) in enumerate(lumps):
        p.blob(c, r, "leaf_blob", seed=i + 10, squash=0.75, segs=7, rows=4, jitter=0.25)
    # cut-out leaf cards half buried in the crown give it a ragged outline
    rnd = random.Random(4)
    for i in range(10):
        a = i / 10 * 2 * math.pi + rnd.uniform(-0.3, 0.3)
        rr = rnd.uniform(1.1, 1.5)
        z = rnd.uniform(3.1, 4.9)
        p.card((math.cos(a) * rr, math.sin(a) * rr, z - 0.5), 1.3, 1.2,
               a + math.pi / 2 + rnd.uniform(-0.3, 0.3), "leaf_card")
    return p


def tree_tall(name, seed, height, fork, limbs, reach, lean=0.0):
    """Tall city street tree (think plane / tipuana): a long bare trunk that
    forks high up into a few long limbs, with broad flat leaf clusters on the
    limb tips. The crown leans toward -Y (the road side, +Z in Godot) so the
    canopy can arch over the street.

    height: approx. top of crown; fork: trunk fork height;
    limbs: list of (azimuth_deg, length_factor) for the main limbs, 0 deg = road side;
    reach: horizontal spread of the limbs (m); lean: trunk lean toward the road (m).
    Limbs pointing back toward the buildings (|azimuth| > 90) are kept short
    so the crown doesn't push into the facades behind the sidewalk."""
    p = part(name)
    rnd = random.Random(seed)
    # trunk: slight S-curve, leaning toward the road, root flare at the base
    tpath = []
    for i in range(5):
        t = i / 4
        tpath.append(Vector((math.sin(t * 2.4 + seed) * 0.12, -lean * t * t, fork * t)))
    rings = []
    for i, c in enumerate(tpath):
        r = [0.46, 0.33, 0.3, 0.27, 0.25][i]
        rings.append(ring(c, r, r * 0.92, 7, phase=i * 0.4))
    p.loft(rings, "bark", u_repeat=1)
    top = tpath[-1]
    tips = []
    for li, (az, lf) in enumerate(limbs):
        a = math.radians(az + rnd.uniform(-12, 12)) - math.pi / 2   # 0 deg -> -Y
        horiz = Vector((math.cos(a), math.sin(a), 0))
        length = reach * lf
        rise = (height - fork) * rnd.uniform(0.55, 0.8)
        pts = [top]
        for k in range(1, 4):
            t = k / 3
            # limbs leave steeply, then flatten out toward the tip
            pts.append(top + horiz * length * (t ** 1.3) + Vector((0, 0, rise * math.sin(t * math.pi * 0.5))))
            pts[-1] += Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.2, 0.2)))
        limb(p, pts, 0.22, 0.07, "bark", 5, seed * 10 + li)
        tips.append((pts[-1], 1.0))
        tips.append(((pts[2] + pts[3]) * 0.5 + Vector((0, 0, 0.6)), 0.8))   # fill along the limb
        # one or two side branches from partway along the limb
        for sb in range(rnd.randint(1, 2)):
            base = pts[1 + sb]
            sa = a + rnd.choice((-1, 1)) * rnd.uniform(0.6, 1.2)
            sd = Vector((math.cos(sa), math.sin(sa), rnd.uniform(0.3, 0.7))).normalized()
            sl = length * rnd.uniform(0.35, 0.55)
            end = base + sd * sl
            limb(p, [base, base + sd * sl * 0.5 + Vector((0, 0, 0.3)), end], 0.08, 0.035, "bark", 4,
                 seed * 100 + li * 7 + sb)
            tips.append((end, 0.75))
    # leaf clusters: broad layered masses around every tip, overlapping so
    # the crown reads as one canopy rather than separate pads
    for ti, (tip, size) in enumerate(tips):
        for k in range(3):
            off = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.4, 0.6))) * 1.3 * size
            r = rnd.uniform(1.7, 2.5) * size
            p.blob(tip + off, r, "leaf_blob", seed=seed * 1000 + ti * 10 + k,
                   squash=0.62, segs=8, rows=3, jitter=0.3, u_repeat=2)
        # ragged hanging cards around the cluster rim
        for k in range(4):
            ca = rnd.uniform(0, 2 * math.pi)
            cr = rnd.uniform(1.6, 2.4) * size
            c = tip + Vector((math.cos(ca) * cr, math.sin(ca) * cr, -1.3 * size))
            p.card(c, 2.2 * size, 2.0 * size, ca + math.pi / 2 + rnd.uniform(-0.4, 0.4), "leaf_card")
    return p


TALL_TREES = [
    # name, seed, height, fork, limbs (azimuth from the road side, length), reach, lean
    ("tree_tall_a", 3, 14.0, 5.5, [(-35, 1.0), (40, 0.9), (180, 0.35)], 5.5, 0.4),   # vase, two big limbs
    ("tree_tall_b", 7, 15.0, 6.5, [(0, 1.2), (60, 0.6), (-90, 0.5)], 6.5, 1.0),       # leans far over the road
    ("tree_tall_c", 11, 12.5, 4.5, [(-60, 0.9), (20, 1.0), (115, 0.5), (200, 0.3)], 5.0, 0.2),  # wide umbrella
    ("tree_tall_d", 19, 11.0, 5.0, [(-20, 0.8), (150, 0.35)], 3.8, 0.5),               # younger, narrower
]


def tree_dead():
    p = part("tree_dead")
    rnd = random.Random(9)
    trunk = [(0, 0, 0), (0.08, 0.02, 0.8), (-0.05, 0.08, 1.6), (0.1, 0.05, 2.4), (0.02, -0.05, 3.1)]
    rings = []
    for i, (x, y, z) in enumerate(trunk):
        r = 0.24 - i * 0.04
        wob = [rnd.uniform(-0.18, 0.18) for _ in range(6)]
        rings.append(ring((x, y, z), r, r * 0.85, 6, phase=i * 0.5, wobble=wob))
    p.loft(rings, "bark_dead")
    seed = [20]

    def branch(start, direction, length, r, depth):
        seed[0] += 1
        r_ = random.Random(seed[0])
        pts = [Vector(start)]
        d = Vector(direction).normalized()
        for _ in range(3):
            d = (d + Vector((r_.uniform(-0.35, 0.35), r_.uniform(-0.35, 0.35), r_.uniform(-0.1, 0.25)))).normalized()
            pts.append(pts[-1] + d * length / 3)
        limb(p, pts, r, r * 0.35, "bark_dead", 4 if depth else 5, seed[0])
        if depth < 2:
            for k in range(2):
                a = r_.uniform(0, 2 * math.pi)
                nd = (d + Vector((math.cos(a), math.sin(a), 0.4)) * 0.9).normalized()
                branch(pts[2 + k % 2], nd, length * 0.55, r * 0.45, depth + 1)

    for i, (dx, dy, dz, ln) in enumerate([(1, 0.2, 0.9, 1.9), (-0.9, 0.5, 1.0, 1.7),
                                          (0.1, -1, 0.8, 1.6), (-0.2, 0.1, 1.0, 1.5)]):
        start = Vector(trunk[2 + min(i, 2)])
        branch(start, (dx, dy, dz), ln, 0.1 - i * 0.012, 0)
    return p


def tree_pine():
    p = part("tree_pine")
    p.loft([ring((0, 0, 0), 0.16, 0.16, 6), ring((0, 0, 1.6), 0.11, 0.11, 6)], "bark")
    tiers = [(1.3, 2.0, 1.7), (2.4, 1.55, 1.6), (3.4, 1.1, 1.5), (4.3, 0.65, 1.4)]
    for i, (z, r, h) in enumerate(tiers):
        wob = [0.08, -0.06, 0.1, -0.04, 0.05, -0.1, 0.07, -0.02]
        p.loft([ring((0, 0, z), r, r, 8, phase=i * 0.4, wobble=wob),
                ring((0, 0, z + h), 0.06, 0.06, 8, phase=i * 0.4)],
               "pine", cap_bottom="pine", u_repeat=2)
    return p


def bush(name="bush", offset=(0, 0, 0), scale=1.0, cards=True, p=None):
    p = p or part(name)
    o = Vector(offset)
    for i, (c, r) in enumerate([((0, 0, 0.45), 0.55), ((0.45, 0.15, 0.38), 0.4),
                                 ((-0.4, -0.1, 0.4), 0.42), ((0.05, 0.35, 0.6), 0.35)]):
        p.blob(o + Vector(c) * scale, r * scale, "leaf_blob", seed=30 + i, squash=0.85, segs=6, rows=3)
    if cards:
        for i in range(3):
            a = i * 2.1
            p.card(o + Vector((math.cos(a) * 0.35, math.sin(a) * 0.35, 0.05)) * scale,
                   1.0 * scale, 0.9 * scale, a + 1.2, "leaf_card")
    return p


def planter():
    p = part("planter")
    w, d, h, t = 1.4, 0.6, 0.5, 0.08
    sides = {"-y": "concrete", "+y": "concrete", "+x": "concrete", "-x": "concrete"}
    p.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h), sides)
    # inner walls + rim + soil
    p.box((-w / 2 + t, -d / 2 + t, h - 0.12), (w / 2 - t, d / 2 - t, h - 0.12), {"+z": "soil"})
    for lo, hi in [((-w / 2, -d / 2, h), (w / 2, -d / 2 + t, h)), ((-w / 2, d / 2 - t, h), (w / 2, d / 2, h)),
                   ((-w / 2, -d / 2, h), (-w / 2 + t, d / 2, h)), ((w / 2 - t, -d / 2, h), (w / 2, d / 2, h))]:
        p.box(lo, hi, {"+z": "concrete"})
    p.box((-w / 2 + t, -d / 2 + t, h - 0.12), (w / 2 - t, d / 2 - t, h),
          {"+y": "concrete", "-y": "concrete", "+x": "concrete", "-x": "concrete"})
    # boxwood-ish clipped shrub, flipped normals not needed: inner walls face outward
    bush(offset=(-0.3, 0, h - 0.25), scale=0.55, cards=False, p=p)
    bush(offset=(0.32, 0.02, h - 0.25), scale=0.5, cards=False, p=p)
    return p


def pot_plant():
    p = part("pot_plant")
    p.loft([ring((0, 0, 0), 0.16, 0.16, 7), ring((0, 0, 0.42), 0.24, 0.24, 7),
            ring((0, 0, 0.48), 0.26, 0.26, 7)], "pot", cap_top="soil")
    bush(offset=(0, 0, 0.35), scale=0.45, cards=False, p=p)
    p.card((0, 0, 0.45), 0.7, 0.55, 0.4, "leaf_card")
    p.card((0, 0, 0.45), 0.7, 0.55, 2.0, "leaf_card")
    return p


def weeds():
    p = part("weeds")
    for i in range(3):
        p.card((0, 0, 0), 0.7, 0.45, i * math.pi / 3, "weed_card")
    return p


def tree_pit():
    p = part("tree_pit")
    s = 0.7
    p.box((-s, -s, 0.0), (s, s, 0.02), {"+z": "grate"})
    return p


def main():
    reset_scene()
    mat = atlas_material("plants", os.path.join(ROOT, "models", "env", "plants_atlas.png"))
    parts = [tree_tall(*t) for t in TALL_TREES] + [tree_street(), tree_dead(), tree_pine(), bush(), planter(), pot_plant(), weeds(), tree_pit()]
    export(parts, mat, os.path.join(ROOT, "models", "env", "plants.glb"))


main()
