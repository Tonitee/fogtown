"""Builds the yurei, a vengeful ghost in a white burial kimono (original
design after Japanese folklore), and exports models/spirits/yurei.glb.

    python3 tools/spirits/make_yurei_atlas.py <repo_root>
    python3 tools/spirits/build_yurei.py <repo_root>

About 1.95 m from the frayed hem to the crown; the game floats her ~25 cm
off the street. No feet: the hem dissolves (the shader dithers it away).
Faces -Y in Blender (+Z in Godot). One 128 px atlas (make_yurei_atlas.py).

Objects (the game animates them about their origins, no skeleton):
  body          robe, sash, collar, neck, head, hair cap, back hair, headband
  hair_front    strands hanging over the face, origin at the crown (sways)
  arm_l / arm_r arm held out in front, long sleeve hanging under it, limp
                hand; origin at the shoulder (+X = her left)
  flame         a hitodama soul flame, origin at its round core

Runs in Blender's Python (bpy) or plain Python 3 (meshkit then writes the
.glb itself through glbkit.py).
"""
import math
import os
import random
import sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "env"))
sys.path.insert(0, os.path.join(ROOT, "tools", "spirits"))

try:
    import bpy  # noqa: E402,F401  (registers mathutils)
    from mathutils import Vector  # noqa: E402
except ImportError:
    from glbkit import Vector  # noqa: E402

from meshkit import Part, reset_scene, atlas_material, export  # noqa: E402
from make_yurei_atlas import TILES, SIZE  # noqa: E402

SEGS = 10
SHOULDER = Vector((0.2, 0.0, 1.42))
HEAD = Vector((0.0, -0.01, 1.80))
# robe profile, hem to shoulders: (z, radius x, radius y)
ROBE = [(0.04, 0.37, 0.34), (0.55, 0.30, 0.27), (1.10, 0.235, 0.20),
        (1.30, 0.22, 0.18), (1.42, 0.17, 0.14), (1.47, 0.09, 0.08)]
# head profile, chin to crown: (z offset from HEAD.z, radius)
HEAD_RINGS = [(-0.14, 0.04), (-0.11, 0.085), (-0.04, 0.115), (0.04, 0.12), (0.11, 0.10), (0.15, 0.06)]


def ring_pts(cx, cy, z, rx, ry, n=SEGS, zj=None):
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        pts.append(Vector((cx + math.cos(a) * rx, cy + math.sin(a) * ry, z + (zj[i] if zj else 0))))
    return pts


def part(name):
    return Part(name, TILES, SIZE)


def pivot(p, at):
    p.verts = [v - at for v in p.verts]
    p.origin = Vector(at)


def robe_radius(z):
    for (za, ra, _), (zb, rb, _) in zip(ROBE, ROBE[1:]):
        if za <= z <= zb:
            return ra + (rb - ra) * (z - za) / (zb - za)
    return ROBE[-1][1]


def build_body():
    p = part("body")
    rnd = random.Random(3)
    # frayed hem: every other vertex trails lower
    hem_j = [-(0.16 + rnd.uniform(0, 0.12)) if i % 2 else -rnd.uniform(0, 0.05) for i in range(SEGS)]
    rings = [ring_pts(0, 0, ROBE[0][0], ROBE[0][1], ROBE[0][2], zj=hem_j)]
    rings += [ring_pts(0, 0, z, rx, ry) for z, rx, ry in ROBE[1:]]
    p.loft(rings, "kimono", u_repeat=2)
    # inside of the robe, so you don't see through the open hem
    p.loft([list(reversed(r)) for r in rings[:3]], "collar", u_repeat=2)
    # sash
    p.loft([ring_pts(0, 0, 1.13, 0.245, 0.21), ring_pts(0, 0, 1.25, 0.232, 0.195)], "obi")
    # left-over-right collar strips down the chest (a V)
    for s in (-1, 1):
        def at(x, z):
            r = robe_radius(z)
            return Vector((x, -math.sqrt(max(r * r - x * x, 0.0001)) * (0.18 / 0.22) - 0.006, z))
        a, b = at(0.0, 1.20), at(0.035 * s, 1.20)
        c, d = at(0.125 * s, 1.44), at(0.09 * s, 1.44)
        quad = [a, b, c, d] if s > 0 else [b, a, d, c]
        p.quad(*quad, "collar")
    # neck
    p.loft([ring_pts(0, 0, 1.45, 0.055, 0.05, 6), ring_pts(0, -0.005, 1.68, 0.05, 0.048, 6)], "skin")
    # head: the face is painted at u = 0.75, the front (-Y) of the unwrap
    hr = [ring_pts(HEAD.x, HEAD.y, HEAD.z + dz, r * 0.9, r) for dz, r in HEAD_RINGS]
    p.loft(hr, "face", cap_top="hair", cap_bottom="skin")
    # hair cap over the crown, a little bigger than the skull
    cap = [ring_pts(HEAD.x, HEAD.y + 0.01, HEAD.z + dz, r * 0.98 + 0.012, r * 1.06 + 0.012)
           for dz, r in HEAD_RINGS[2:]]
    p.loft(cap, "hair", cap_top="hair")
    # long hair down the back to the waist, flaring a little
    back = [ring_pts(0, 0.11, 1.0, 0.19, 0.06, 8), ring_pts(0, 0.10, 1.45, 0.16, 0.07, 8),
            ring_pts(0, 0.06, 1.86, 0.13, 0.08, 8)]
    p.loft(back, "hair", cap_bottom="hair")
    # triangular paper headband on the forehead
    tri = [Vector((-0.045, -0.158, 1.885)), Vector((0.045, -0.158, 1.885)), Vector((0.0, -0.162, 1.955))]
    u0, v0, u1, v1 = p.rect("paper")
    p.face(tri, [(u0, v0), (u1, v0), ((u0 + u1) / 2, v1)])
    return p


def build_hair_front():
    p = part("hair_front")
    # strands hang from the crown in front of the face; the gap at x ~ +0.05
    # shows one eye
    for x, low in [(-0.105, 1.30), (-0.078, 1.18), (-0.05, 1.32), (-0.02, 1.22),
                   (0.088, 1.25), (0.112, 1.34)]:
        y = -0.128 - 0.012 * (1 - abs(x) / 0.12)
        p.box((x - 0.012, y - 0.016, low), (x + 0.012, y, 1.93 - abs(x) * 0.35),
              {k: "hair" for k in ("-y", "+y", "+x", "-x", "-z")})
    pivot(p, Vector((0, -0.12, 1.95)))
    return p


def build_arm(s):
    p = part("arm_l" if s > 0 else "arm_r")
    sx = SHOULDER.x * s
    z = SHOULDER.z
    # arm straight out in front, in a white sleeve
    p.box((sx - 0.05, -0.43, z - 0.05), (sx + 0.05, 0.03, z + 0.05),
          {k: "sleeve" for k in ("-y", "+x", "-x", "+z", "-z")})
    # long sleeve hanging under the arm, narrowing at the bottom
    for x in (sx - 0.035, sx + 0.035):
        side = [Vector((x, 0.02, z - 0.04)), Vector((x, -0.36, z - 0.04)),
                Vector((x, -0.30, z - 0.42)), Vector((x, -0.02, z - 0.36))]
        if (x < sx) == (s > 0):
            side.reverse()
        u0, v0, u1, v1 = p.rect("sleeve")
        p.face(side, [(u0, v1), (u1, v1), (u1, v0), (u0, v0)])
        p.face(list(reversed(side)), [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    bottom = [Vector((sx - 0.035, -0.02, z - 0.36)), Vector((sx + 0.035, -0.02, z - 0.36)),
              Vector((sx + 0.035, -0.30, z - 0.42)), Vector((sx - 0.035, -0.30, z - 0.42))]
    p.quad(*bottom, "sleeve")
    # limp hand drooping from the wrist, long fingers
    p.box((sx - 0.032, -0.47, z - 0.15), (sx + 0.032, -0.43, z + 0.02),
          {k: "skin" for k in ("-y", "+y", "+x", "-x", "-z")})
    for f in (-1, 0, 1):
        fx = sx + f * 0.02
        p.box((fx - 0.008, -0.465, z - 0.26), (fx + 0.008, -0.45, z - 0.15),
              {k: "skin" for k in ("-y", "+y", "+x", "-x", "-z")})
    pivot(p, Vector((sx, 0, z)))
    return p


def build_flame():
    p = part("flame")
    prof = [(-0.09, 0.025), (-0.06, 0.07), (0.0, 0.085), (0.07, 0.06), (0.15, 0.03)]
    rings = [ring_pts(0, 0, z, r, r, 6) for z, r in prof]
    p.loft(rings, "flame", cap_bottom="flame")
    u0, v0, u1, v1 = p.rect("flame")
    tip = Vector((0, 0.03, 0.28))
    for i in range(6):
        j = (i + 1) % 6
        p.face([rings[-1][i], rings[-1][j], tip], [(u0, v1 * 0.9), (u1, v1 * 0.9), ((u0 + u1) / 2, v1)])
    return p


def main():
    reset_scene()
    atlas = os.path.join(ROOT, "models", "spirits", "yurei_atlas.png")
    parts = [build_body(), build_hair_front(), build_arm(1), build_arm(-1), build_flame()]
    export(parts, atlas_material("yurei", atlas), os.path.join(ROOT, "models", "spirits", "yurei.glb"))
    return parts


if __name__ == "__main__":
    main()
