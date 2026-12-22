"""Builds the Fogtown protagonist in Blender from code and exports models/hero/hero.glb.

Low-poly (PS1-era) rigid-skinned character, 1.75 m tall, one 128x128 atlas texture.
Every body part is a small loft weighted 100% to one bone, the way late-90s
characters were built, so there is no weight painting to maintain.

Run with Blender's Python (the `bpy` module or `blender -b -P`):
    python build_hero.py <repo_root> [--render <out_dir>]
    blender -b -P build_hero.py -- <repo_root> [--render <out_dir>]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(ARGS[0] if ARGS and not ARGS[0].startswith("--") else ".")
sys.path.insert(0, os.path.join(ROOT, "tools", "hero"))
import gait  # noqa: E402
from palette import swatch_uv, tile_rect, ATLAS, HEAD_Z0, HEAD_Z1  # noqa: E402
import cloth  # noqa: E402

ATLAS_PATH = os.path.join(ROOT, "models", "hero", "hero_atlas.png")
OUT_PATH = os.path.join(ROOT, "models", "hero", "hero.glb")
FPS = 30

# Character faces -Y (Blender "front"); character's left is +X.
# ---------------------------------------------------------------- skeleton
BONES = [
    # name, head, tail, parent
    ("hips", (0, 0, 0.92), (0, 0, 1.02), None),
    ("spine", (0, 0, 1.02), (0, 0, 1.20), "hips"),
    ("chest", (0, 0, 1.20), (0, 0, 1.44), "spine"),
    ("neck", (0, 0, 1.44), (0, 0, 1.54), "chest"),
    ("head", (0, 0, 1.54), (0, 0, 1.77), "neck"),
]
for side, s in (("L", 1), ("R", -1)):
    BONES += [
        (f"upper_arm.{side}", (0.222 * s, 0, 1.40), (0.258 * s, 0, 1.15), "chest"),
        (f"forearm.{side}", (0.258 * s, 0, 1.15), (0.272 * s, -0.005, 0.93), f"upper_arm.{side}"),
        (f"hand.{side}", (0.272 * s, -0.005, 0.93), (0.274 * s, -0.01, 0.81), f"forearm.{side}"),
        (f"thigh.{side}", (0.095 * s, 0, 0.90), (0.10 * s, 0, 0.49), "hips"),
        (f"shin.{side}", (0.10 * s, 0, 0.49), (0.10 * s, 0, 0.09), f"thigh.{side}"),
        (f"foot.{side}", (0.10 * s, 0, 0.09), (0.10 * s, -0.13, 0.09), f"shin.{side}"),
    ]
BONE_POS = {b[0]: (Vector(b[1]), Vector(b[2])) for b in BONES}

# ---------------------------------------------------------------- geometry
verts, vbone, faces, fuv, fsmooth, fmat = [], [], [], [], [], []
# Geometry goes into named parts, one mesh object each: "body" (head, hands,
# watch) and one "wear_<cut>" per clothing cut (see tools/hero/wear.py).
PARTS = {}


# Fabric is Gouraud (smooth) shaded like PS1 clothes, so it reads soft
# instead of faceted; skin, hands and the face stay flat. Hard creases
# (hems, lips, collars) are kept sharp by angle in make_mesh.
SOFT_PARTS = {"wear_tee", "wear_tank", "wear_sweat", "wear_hoodie", "wear_shirt", "wear_suit",
              "wear_jeans", "wear_shorts", "wear_trousers", "wear_jacket", "wear_cap", "wear_beanie", "wear_bucket",
              "wear_shell", "wear_denim", "wear_hitop", "wear_waistcoat", "wear_plate", "wear_coat", "wear_apron", "wear_flatcap"}
_PART = "body"


def _soft(band):
    return _PART in SOFT_PARTS and bool(band) and not band.startswith("skin")


def part(name):
    """Everything built after this call goes into mesh object `name`."""
    global verts, vbone, faces, fuv, fsmooth, fmat, _PART
    _PART = name
    if name not in PARTS:
        PARTS[name] = ([], [], [], [], [], [])
    verts, vbone, faces, fuv, fsmooth, fmat = PARTS[name]


part("body")


def _mat(name):
    """Material slot of a band/cap name: 'c:<tile>' = the piece's own cloth
    texture (tools/hero/cloth.py), anything else = the hero atlas."""
    return 1 if name.startswith("c:") else 0


def _tile(name):
    return cloth.tile_rect(name[2:]) if name.startswith("c:") else tile_rect(name)


def _swatch(name):
    return cloth.swatch_uv(name[2:]) if name.startswith("c:") else swatch_uv(name)


def _frame(p0, p1):
    d = (p1 - p0).normalized()
    ex = Vector((1, 0, 0))
    if abs(d.dot(ex)) > 0.9:
        ex = Vector((0, 1, 0))
    ex = (ex - d * ex.dot(d)).normalized()
    ey = d.cross(ex)
    return d, ex, ey


def loft(bone, p0, p1, rings, sides=6, bands=None, cap0=None, cap1=None,
         phase=0.0, uv=None, smooth=False, zfun=None, rfun=None, ring_weights=None, wfun=None,
         bandfun=None):
    """Lofts rings along p0->p1.

    rings: list of (t, rx, ry[, cx, cy]) with t along the segment (0..1) and
           rx/ry radii on the local side/front axes. cx/cy offset the ring.
    bands: swatch name per ring interval (len(rings)-1), or None with uv=...
    cap0/cap1: swatch name for the end caps (None leaves the end open).
    uv: (u0, v0, u1, v1) atlas rect for a cylindrical unwrap instead of swatches;
        u runs around (front of the part at the middle), v along the rings.
    zfun: optional f(phi, ring_index) -> extra offset along the axis.
    wfun: optional f(phi, ring_index) -> {bone: weight} (or None) per vertex,
          e.g. a coat skirt whose hem follows the thighs.
    bandfun: optional f(phi, ring_index) -> band name per face (phi at the
          face's middle), e.g. tank-top straps over bare shoulders.
    """
    p0, p1 = Vector(p0), Vector(p1)
    d, ex, ey = _frame(p0, p1)
    length = (p1 - p0).length
    base = len(verts)
    ring_z = [(p0 + d * (r[0] * length)).z for r in rings]
    for ri, ring in enumerate(rings):
        t, rx, ry = ring[:3]
        cx, cy = (ring[3], ring[4]) if len(ring) > 3 else (0.0, 0.0)
        for s in range(sides):
            phi = 2 * math.pi * s / sides + phase
            off = zfun(phi, ri) if zfun else 0.0
            k = rfun(phi, ri) if rfun else 1.0
            # phi = 0 points to +ey (the back for upright parts)
            pos = p0 + d * (t * length + off) + ex * (cx + k * rx * math.sin(phi)) + ey * (cy + k * ry * math.cos(phi))
            verts.append(pos)
            # ring_weights {ring index: {bone: weight}} blends a seam ring
            # between two bones so neighbouring parts stay joined when bent
            w = wfun(phi, ri) if wfun else None
            vbone.append(w or (ring_weights or {}).get(ri, bone))

    def vid(ri, s):
        return base + ri * sides + (s % sides)

    for ri in range(len(rings) - 1):
        for s in range(sides):
            faces.append([vid(ri, s), vid(ri + 1, s), vid(ri + 1, s + 1), vid(ri, s + 1)])
            band = None if uv else (bandfun(2 * math.pi * (s + 0.5) / sides + phase, ri) if bandfun else bands[ri])
            fmat.append(0 if uv else _mat(band))
            if uv:
                u0, v0, u1, v1 = uv
                us = lambda k: u0 + (u1 - u0) * (k / sides)  # noqa: E731
                vr = lambda r: v0 + (v1 - v0) * rings[r][0]  # noqa: E731
                fuv.append([(us(s), vr(ri)), (us(s), vr(ri + 1)), (us(s + 1), vr(ri + 1)), (us(s + 1), vr(ri))])
            else:
                # painted tile: u wraps around the part, v runs top->bottom of
                # each band so every segment carries its own baked shading
                u0, vt, u1, vb = _tile(band)
                zlo, zhi = min(ring_z), max(ring_z)
                hgt = lambda r: (ring_z[r] - zlo) / max(1e-6, zhi - zlo)  # noqa: E731
                # shading runs over the whole part: lit at its top, dark at its bottom
                va = vb + (vt - vb) * hgt(ri)
                vb2 = vb + (vt - vb) * hgt(ri + 1)
                ua = u0 + (u1 - u0) * (s / sides)
                ub = u0 + (u1 - u0) * ((s + 1) / sides)
                fuv.append([(ua, va), (ua, vb2), (ub, vb2), (ub, va)])
            fsmooth.append(smooth or _soft(band if not uv else None))
    if cap0:
        faces.append([vid(0, s) for s in range(sides)])
        fuv.append([_swatch(cap0)] * sides)
        fsmooth.append(False)
        fmat.append(_mat(cap0))
    if cap1:
        last = len(rings) - 1
        faces.append([vid(last, s) for s in reversed(range(sides))])
        fuv.append([_swatch(cap1)] * sides)
        fsmooth.append(False)
        fmat.append(_mat(cap1))


def box(bone, p0, p1, rings, bands, cap0=None, cap1=None, ring_weights=None):
    """A loft with 4 sides: ring entries give half-width and half-depth."""
    r = [(t, hw * math.sqrt(2), hd * math.sqrt(2)) + tuple(rest) for (t, hw, hd, *rest) in rings]
    loft(bone, p0, p1, r, sides=4, bands=bands, cap0=cap0, cap1=cap1, phase=math.pi / 4, smooth=False,
         ring_weights=ring_weights)


def atlas_rect(px0, py0, px1, py1):
    """Pixel rect (top-left origin) -> Blender UV rect (u0, v0, u1, v1)."""
    return (px0 / ATLAS, 1 - py0 / ATLAS, px1 / ATLAS, 1 - py1 / ATLAS)


def ribbon(bone, centers, widths, thick, side_dirs, normals, uv_rect, tip_cap=True):
    """A 4-sided strip following a curved centerline (used for hair locks).
    widths/thick per ring; side_dirs/normals give the ring orientation."""
    base = len(verts)
    n = len(centers)
    for c, w, t, sd, nm in zip(centers, widths, thick, side_dirs, normals):
        for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            verts.append(c + sd * (a * w) + nm * (b * t))
            vbone.append(bone)
    u0, v0, u1, v1 = uv_rect
    for r in range(n - 1):
        for k in range(4):
            a, b = base + r * 4 + k, base + r * 4 + (k + 1) % 4
            c2, d2 = a + 4, b + 4
            faces.append([a, b, d2, c2])
            ua, ub = u0 + (u1 - u0) * k / 4, u0 + (u1 - u0) * (k + 1) / 4
            va, vb = v0 + (v1 - v0) * r / (n - 1), v0 + (v1 - v0) * (r + 1) / (n - 1)
            fuv.append([(ua, va), (ub, va), (ub, vb), (ua, vb)])
            fsmooth.append(False)
            fmat.append(0)
    if tip_cap:
        last = base + (n - 1) * 4
        faces.append([last + 3, last + 2, last + 1, last])
        fuv.append([(u0, v1)] * 4)
        fsmooth.append(False)
        fmat.append(0)
    first = base
    faces.append([first, first + 1, first + 2, first + 3])
    fuv.append([(u0, v0)] * 4)
    fsmooth.append(False)
    fmat.append(0)


def build_hair():
    """Medium-length brushed hair made of separate locks. Locks start at a
    real middle parting and fall to each side over the skull; a second set
    falls down the back to the nape. Gaps between locks show the painted
    hair on the scalp, so it reads as hair instead of a helmet."""
    C = Vector((0.0, 0.004, 1.668))          # centre of the hair volume
    RX, RY, RZ = 0.091, 0.110, 0.116         # just outside the skull

    def surf(x, y, z, lift=0.0):
        p = Vector((x / RX, (y - C.y) / RY, (z - C.z) / RZ))
        p.normalize()
        pos = Vector((p.x * RX, C.y + p.y * RY, C.z + p.z * RZ))
        nrm = Vector((pos.x / RX ** 2, (pos.y - C.y) / RY ** 2, (pos.z - C.z) / RZ ** 2)).normalized()
        return pos + nrm * lift, nrm

    def lock(path, w_root, w_tip, idx, total):
        pts, nrms = [], []
        for i, (x, y, z) in enumerate(path):
            lift = 0.004 + 0.010 * math.sin(math.pi * i / (len(path) - 1))  # bulge mid-lock
            p, nm = surf(x, y, z, lift)
            pts.append(p)
            nrms.append(nm)
        sides_ = []
        for i in range(len(pts)):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            sides_.append(nrms[i].cross(d).normalized())
        n = len(pts)
        widths = [w_root + (w_tip - w_root) * (i / (n - 1)) ** 1.5 for i in range(n)]
        thick = [0.010 * (1 - 0.6 * i / (n - 1)) for i in range(n)]
        u0 = (idx % 16) * 8 / ATLAS
        ribbon("head", pts, widths, thick, sides_, nrms,
               (u0, 1 - 128.5 / ATLAS, u0 + 7 / ATLAS, 1 - 159.5 / ATLAS))

    k = 0
    # side-swept locks from the parting; front ones are shorter (temples),
    # rear ones longer (over the ears to ear-lobe level)
    ys = [-0.100, -0.075, -0.048, -0.020, 0.010, 0.040]
    ends = [1.672, 1.650, 1.620, 1.605, 1.605, 1.615]
    for s in (1, -1):
        for y, z_end in zip(ys, ends):
            path = []
            steps = 5
            for i in range(steps):
                t = i / (steps - 1)
                ang = t * math.radians(100 if y > -0.06 else 80)
                x = s * (0.016 + math.sin(ang) * 0.085)
                z = C.z + math.cos(ang) * 0.12
                z = z if t < 0.75 else z + (z_end - z) * (t - 0.75) / 0.25
                path.append((x, y + 0.012 * t, z))   # swept slightly back
            lock(path, 0.024, 0.007, k, 0)
            k += 1
    # back locks from the crown down to the nape, flicking out at the ends
    for x in (-0.068, -0.034, 0.0, 0.034, 0.068):
        path = []
        for i in range(5):
            t = i / 4
            ang = math.radians(25 + 110 * t)
            path.append((x * (0.6 + 0.4 * t), C.y + math.sin(ang) * 0.11, C.z + math.cos(ang) * 0.12))
        lock(path, 0.026, 0.008, k, 0)
        k += 1
    # crown fillers so the top has volume without a hat-like rim
    for x, y in ((0.03, 0.06), (-0.03, 0.06), (0.045, 0.0), (-0.045, 0.0)):
        path = [(x * 0.3, y - 0.03, C.z + 0.12), (x * 0.8, y, C.z + 0.10), (x * 1.2, y + 0.03, C.z + 0.06)]
        lock(path, 0.030, 0.012, k, 0)
        k += 1


WAIST = {"hips": 0.5, "spine": 0.5}   # seam between jacket hem and midriff
RIBS = {"spine": 0.5, "chest": 0.5}   # seam between midriff and chest


def build_body():
    # --- head (cylindrical unwrap so the face lives in the texture)
    hz = lambda z: (z - HEAD_Z0) / (HEAD_Z1 - HEAD_Z0)  # noqa: E731
    head_rings = [
        (hz(1.545), 0.022, 0.022, 0, -0.066),   # pointed chin
        (hz(1.556), 0.040, 0.050, 0, -0.050),
        (hz(1.574), 0.071, 0.080, 0, -0.020),   # hard jaw corners
        (hz(1.60), 0.077, 0.090, 0, -0.006),
        (hz(1.635), 0.083, 0.098, 0, 0.0),      # cheekbones
        (hz(1.665), 0.080, 0.100, 0, 0.0),
        (hz(1.69), 0.081, 0.104, 0, -0.003),    # brow ridge
        (hz(1.72), 0.077, 0.097, 0, 0.0),
        (hz(1.755), 0.060, 0.080, 0, 0.002),
        (1.0, 0.030, 0.040, 0, 0.004),
    ]
    # u: back of head at both edges, face in the middle (phi=pi is the front)
    loft("head", (0, 0, HEAD_Z0), (0, 0, HEAD_Z1), head_rings, sides=12,
         uv=atlas_rect(0, 128, 256, 0), cap1="hair", cap0="beard")

    build_hair()

    # ears and nose
    for s in (1, -1):
        box("head", (0.081 * s, 0.005, 1.635), (0.081 * s, 0.005, 1.685),
            [(0, 0.012, 0.018), (1, 0.012, 0.022)], ["skin_shadow"], "skin_shadow", "skin_shadow")
    box("head", (0, -0.100, 1.641), (0, -0.098, 1.675),
        [(0, 0.014, 0.014, 0, -0.016), (1, 0.008, 0.006, 0, -0.002)], ["skin"], "skin_shadow", "skin")

    # --- neck and funnel collar
    # a real neck leans forward out of the shoulders: thick at the base, the
    # back running up under the skull, the throat dropping from the jaw
    # toward the collarbones. Its base bends with the chest, its top with the head.
    loft("neck", (0, 0.016, 1.42), (0, -0.010, 1.60), [
        (0.00, 0.080, 0.070), (0.22, 0.069, 0.064), (0.45, 0.066, 0.062, 0, 0.002),
        (0.70, 0.064, 0.061, 0, 0.004), (1.00, 0.060, 0.059, 0, 0.006),
    ], sides=10, bands=["skin", "skin", "skin_shadow", "skin_shadow"],
        ring_weights={0: "chest", 1: {"chest": 0.6, "neck": 0.4}, 4: {"neck": 0.4, "head": 0.6}})
    build_arms_body()
    if os.environ.get("HERO_WEAR", "1") == "1":
        import wear
        wear.H = sys.modules[__name__]
        import hero_v2
        hero_v2.build_all(sys.modules[__name__], wear)
        wear.build_all(sys.modules[__name__])
    part("wear_jacket")
    loft("chest", (0, 0.005, 1.43), (0, 0.005, 1.545), [
        (0.0, 0.10, 0.088), (0.55, 0.092, 0.082), (1.0, 0.098, 0.088), (1.0, 0.070, 0.064), (0.5, 0.066, 0.060),
    ], sides=8, bands=["jacket", "jacket", "jacket_dark", "jacket_dark"])

    # --- torso: jacket over the jeans
    # jeans seat and waistband, a separate layer inside the jacket
    part("wear_jeans")
    loft("hips", (0, 0, 0.78), (0, 0, 0.97), [
        (0.0, 0.146, 0.094), (0.30, 0.166, 0.108), (1.0, 0.180, 0.122),
    ], sides=10, bands=["denim", "denim"], cap0="denim_dark")
    part("wear_jacket")
    # jacket skirt: an open hem turned under, with a dark lining inside. The
    # lower edge follows the thighs a little (each side its own leg, smoothly)
    # so a long stride swings the hem instead of the thighs poking through.
    hem_z, hip_z = 0.84, 0.92

    def jacket_w(phi, ri):
        z = (0.928, 0.84, 0.84, 0.904, 1.0)[ri]
        k = 0.6 * min(1.0, max(0.0, (hip_z - z) / (hip_z - hem_z)))
        if k <= 0.02:
            return None
        sn = math.sin(phi)
        wl = 0.5 + 0.5 * math.copysign(min(1.0, abs(sn) * 3.2), sn)
        return {"hips": 1 - k, "thigh.L": k * wl, "thigh.R": k * (1 - wl)}
    loft("hips", (0, 0, hem_z), (0, 0, 1.0), [
        (0.55, 0.188, 0.128), (0.0, 0.190, 0.130),             # lining, then the turned lip
        (0.0, 0.204, 0.144), (0.40, 0.199, 0.141), (1.0, 0.198, 0.140),
    ], sides=10, bands=["jacket_dark", "jacket_dark", "jacket_dark", "jacket"],
       ring_weights={4: WAIST}, wfun=jacket_w)
    loft("spine", (0, 0, 1.0), (0, 0, 1.20), [(0, 0.198, 0.140), (0.5, 0.202, 0.143, 0, -0.002),
                                             (1, 0.205, 0.145, 0, -0.004)],
         sides=10, bands=["jacket", "jacket"], ring_weights={0: WAIST, 2: RIBS})
    # V-shaped upper body: chest pushed forward, broad sloping shoulders
    # the shoulders rise as a trapezius slope up the neck into the funnel
    # collar, the front dipping toward the collarbones (as wear.shoulder_rings)
    cz = [(1.20, 0.205, 0.145, -0.004), (1.30, 0.222, 0.152, -0.010), (1.38, 0.234, 0.144, -0.006),
          (1.43, 0.222, 0.126, 0.0), (1.455, 0.196, 0.114, 0.003), (1.48, 0.150, 0.100, 0.005), (1.50, 0.100, 0.084, 0.005)]
    loft("chest", (0, 0, 1.20), (0, 0, 1.50), [((z - 1.20) / 0.30, rx, ry, 0, cy) for z, rx, ry, cy in cz],
         sides=10, bands=["jacket", "jacket_panel", "jacket_panel", "jacket_panel", "jacket_panel", "jacket_panel"],
         cap1="jacket_panel", ring_weights={0: RIBS},
         zfun=lambda phi, ri: -0.022 * min(1.0, max(0.0, (cz[ri][0] - 1.44) / 0.06)) * max(0.0, -math.cos(phi)) ** 1.5)
    # zipper down the front, orange pull at the top, chest pocket on the left
    box("chest", (0, -0.150, 1.20), (0, -0.150, 1.49),
        [(0, 0.007, 0.006), (0.62, 0.007, 0.006, 0, 0.008), (0.86, 0.007, 0.006, 0, 0.026),
         (1, 0.007, 0.006, 0, 0.06)], ["zipper", "zipper", "zipper"], ring_weights={0: RIBS})
    box("hips", (0, -0.148, 0.84), (0, -0.148, 1.20), [(0, 0.007, 0.006), (0.444, 0.007, 0.006), (1, 0.007, 0.006)],
        ["zipper", "zipper"], ring_weights={1: WAIST, 2: RIBS})
    box("chest", (0, -0.155, 1.36), (0, -0.155, 1.41), [(0, 0.008, 0.008), (1, 0.008, 0.006)],
        ["accent"], "accent", "accent")
    box("chest", (0.09, -0.152, 1.27), (0.09, -0.152, 1.35), [(0, 0.040, 0.008), (1, 0.040, 0.008)],
        ["jacket_panel"], "jacket_panel", "accent")

    for side, s in (("L", 1), ("R", -1)):
        sh, el = BONE_POS[f"upper_arm.{side}"]
        _, wr = BONE_POS[f"forearm.{side}"]
        _, hn = BONE_POS[f"hand.{side}"]
        # sleeve: slate shoulder yoke, orange piping, then charcoal
        loft(f"upper_arm.{side}", sh, el, [
            (-0.23, 0.028, 0.030), (-0.175, 0.058, 0.061), (-0.095, 0.076, 0.079),   # padded cap over the deltoid
            (0.0, 0.082, 0.085), (0.12, 0.085, 0.087), (0.30, 0.080, 0.082),
            (0.34, 0.080, 0.082), (0.55, 0.078, 0.084, 0, 0.004), (0.85, 0.068, 0.070),  # bicep
            (1.0, 0.066, 0.068),
        ], sides=8, bands=["jacket_panel"] * 5 + ["accent", "jacket", "jacket", "jacket"],
           cap0="jacket_panel")
        loft(f"forearm.{side}", el + (el - wr) * 0.06, wr, [
            (0.0, 0.068, 0.070), (0.25, 0.073, 0.076, 0, -0.004), (0.80, 0.058, 0.060),
            (0.80, 0.064, 0.066), (0.90, 0.063, 0.065), (0.90, 0.052, 0.054), (0.74, 0.052, 0.054),
        ], sides=8, bands=["jacket", "jacket", "jacket_dark", "jacket_dark", "jacket_dark", "jacket_dark"])
        # (open cuff: the lip turns in and a lining runs back up the sleeve)
        # elbow plug, so a bent arm has no hole at the joint
        dn = (wr - el).normalized()
        loft(f"forearm.{side}", el - dn * 0.055, el + dn * 0.05, [
            (0.0, 0.052, 0.054), (0.45, 0.068, 0.070), (1.0, 0.066, 0.068),
        ], sides=8, bands=["jacket", "jacket"], cap0="jacket")
        # bare wrist
        loft(f"forearm.{side}", el + (wr - el) * 0.85, wr + (wr - el) * 0.02,
             [(0, 0.032, 0.034), (1, 0.030, 0.032)], sides=6, bands=["skin"])

    for side, s in (("L", 1), ("R", -1)):
        # legs: straight blue jeans, slightly wider hem
        part("wear_jeans")
        hp, kn = BONE_POS[f"thigh.{side}"]
        _, an = BONE_POS[f"shin.{side}"]
        loft(f"thigh.{side}", hp + Vector((0, 0, 0.02)), kn + Vector((0, 0, -0.03)), [
            # top of the thigh slimmer: it sits inside the jacket hem, and a wide
            # hip would poke out through the jacket's sides in a long stride
            (0.0, 0.082, 0.094), (0.2, 0.090, 0.106, 0, 0.004), (0.5, 0.106, 0.104, 0, 0.004),  # quads
            (0.8, 0.094, 0.094), (1.0, 0.088, 0.090, 0, 0.006),
        ], sides=8, bands=["denim", "denim", "denim", "denim"])
        loft(f"shin.{side}", kn + Vector((0, 0, 0.03)), an + Vector((0, 0, -0.025)), [
            (0.0, 0.088, 0.092, 0, 0.008), (0.08, 0.091, 0.095, 0, 0.011),         # knee
            (0.16, 0.087, 0.091, 0, 0.004),                                        # crease behind the knee
            (0.30, 0.087, 0.094, 0, -0.007), (0.60, 0.080, 0.082),                # calf
            # the hem stacks on the shoe in a few soft rolls
            (0.78, 0.082, 0.084), (0.84, 0.087, 0.089, 0, 0.003), (0.89, 0.083, 0.085),
            (0.94, 0.089, 0.091, 0, -0.003), (1.0, 0.090, 0.093),
            (1.0, 0.080, 0.083), (0.82, 0.079, 0.082),       # open hem: lip turns in, lining up inside
        ], sides=10, bands=["denim"] * 9 + ["denim_dark", "denim_dark"])
        # knee plug: a rounded block that fills the gap when the knee bends
        loft(f"shin.{side}", kn + Vector((0, 0, 0.06)), kn + Vector((0, 0, -0.05)), [
            (0.0, 0.070, 0.070), (0.45, 0.090, 0.094, 0, 0.004), (1.0, 0.084, 0.088),
        ], sides=8, bands=["denim", "denim"], cap0="denim")
        # black shoes with a dark grey sole; toe points -Y
        part("wear_sneakers")
        x = an.x
        # chunky shoe: thick sole, a rounded toe box stepping down, high collar
        box(f"foot.{side}", (x, 0, 0.0), (x, 0, 0.115), [
            (0.00, 0.060, 0.150, 0, -0.054), (0.28, 0.063, 0.153, 0, -0.054),
            (0.28, 0.058, 0.146, 0, -0.052), (0.55, 0.059, 0.138, 0, -0.048),
            (0.80, 0.055, 0.100, 0, -0.020), (1.00, 0.050, 0.075, 0, 0.002),
        ], ["sole", "shoe", "shoe", "shoe", "shoe"], "sole", "shoe")
    part("body")


def build_arms_body():
    """Watch and hands: always there, whatever he wears."""
    part("body")
    for side, s in (("L", 1), ("R", -1)):
        sh, el = BONE_POS[f"upper_arm.{side}"]
        _, wr = BONE_POS[f"forearm.{side}"]
        _, hn = BONE_POS[f"hand.{side}"]
        if side == "L":  # the watch
            wa, wb = el + (wr - el) * 0.915, el + (wr - el) * 0.975
            loft("forearm.L", wa, wb, [(0, 0.037, 0.039), (1, 0.037, 0.039)], sides=6,
                 bands=["watch_band"], cap0="watch_band", cap1="watch_band")
            mid = (wa + wb) / 2
            box("forearm.L", mid + Vector((0.034, 0, 0)), mid + Vector((0.046, 0, 0)),
                [(0, 0.014, 0.014), (1, 0.013, 0.013)], ["watch_band"], None, "watch_face")
        # hand: a slim palm facing the thigh, four fingers in two joints each,
        # relaxed and curling in toward the palm, and a thumb in front
        pe = wr + Vector((0, -0.004, -0.082))
        box(f"hand.{side}", wr + Vector((0, 0, 0.01)), pe, [
            (0.0, 0.017, 0.038), (0.55, 0.019, 0.044), (1.0, 0.017, 0.043),
        ], ["skin", "skin"], None, "skin_shadow")
        for fy, l1, l2 in ((-0.029, 0.040, 0.032), (-0.010, 0.044, 0.035), (0.009, 0.041, 0.032), (0.027, 0.032, 0.026)):
            f0 = pe + Vector((0, fy, 0.004))
            f1 = f0 + Vector((-0.005 * s, -0.002, -l1))
            f2 = f1 + Vector((-0.020 * s, -0.003, -l2 * 0.85))
            box(f"hand.{side}", f0, f1, [(0, 0.0085, 0.0085), (1, 0.0080, 0.0080)], ["skin"], None, None)
            box(f"hand.{side}", f1 + (f0 - f1).normalized() * 0.006, f2, [(0, 0.0080, 0.0080), (1, 0.0068, 0.0070)],
                ["skin"], None, "skin_shadow")
        tb = wr + Vector((-0.012 * s, -0.034, -0.020))
        loft(f"hand.{side}", tb, tb + Vector((-0.012 * s, -0.016, -0.050)),
             [(0, 0.013, 0.013), (1, 0.009, 0.009)], sides=4, bands=["skin"], cap1="skin_shadow")


def make_mesh(atlas_path=None, char="hero", cloth_path=None):
    """One mesh object per part (PARTS): "body" becomes <char>_body, the rest
    keep their names (wear_<cut>). Returns the objects, body first."""
    mat = bpy.data.materials.new(f"{char}_mat")
    _image_material(mat, atlas_path or ATLAS_PATH)
    cmat = None
    objs = []
    for pname, (pverts, pvbone, pfaces, pfuv, pfsmooth, pfmat) in PARTS.items():
        if not pfaces:
            continue
        me = bpy.data.meshes.new(f"{pname}_mesh")
        me.from_pydata([tuple(v) for v in pverts], [], pfaces)
        me.update()
        uvl = me.uv_layers.new(name="UVMap")
        me.materials.append(mat)
        if 1 in pfmat:
            if cmat is None:
                # the piece's own texture; the game swaps in each colourway
                cmat = bpy.data.materials.new("cloth_mat")
                _image_material(cmat, cloth_path or os.path.join(ROOT, "models", "hero", "clothes", "team_shirt.png"))
            me.materials.append(cmat)
        if 2 in pfmat:
            # the protagonist's own skin, hair and watch (tools/hero/paint_hero.py)
            skin = bpy.data.materials.new("skin_mat")
            _image_material(skin, os.path.join(ROOT, "models", "hero", "hero_skin.png"))
            me.materials.clear()
            me.materials.append(skin)
            pfmat = [0] * len(pfmat)
        for poly, uvs, sm, mi in zip(me.polygons, pfuv, pfsmooth, pfmat):
            poly.use_smooth = sm
            poly.material_index = mi
            for li, uv in zip(poly.loop_indices, uvs):
                uvl.data[li].uv = uv
        if any(pfsmooth):
            # keep hems, lips and folds over ~60 degrees crisp
            me.set_sharp_from_angle(angle=math.radians(60))
        obj = bpy.data.objects.new(f"{char}_body" if pname == "body" else pname, me)
        bpy.context.scene.collection.objects.link(obj)
        for bn_ in BONES:
            obj.vertex_groups.new(name=bn_[0])
        for i, bn in enumerate(pvbone):
            for name, w in (bn.items() if isinstance(bn, dict) else ((bn, 1.0),)):
                obj.vertex_groups[name].add([i], w, "REPLACE")

        # sanity check: normals should point away from the bone they ride on
        inward = 0
        for poly in me.polygons:
            bn = pvbone[poly.vertices[0]]
            h, t = BONE_POS[max(bn, key=bn.get) if isinstance(bn, dict) else bn]
            axis = (t - h)
            c = poly.center
            rel = c - h
            radial = rel - axis.normalized() * rel.dot(axis.normalized())
            if radial.length > 0.02 and poly.normal.dot(radial) < -0.2:
                inward += 1
        print(f"{obj.name} mesh: {len(me.vertices)} verts, {sum(len(p.vertices) - 2 for p in me.polygons)} tris, "
              f"{inward} faces pointing inward")
        objs.append(obj)
    return objs


def _image_material(mat, path):
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    if os.path.exists(path):
        tex.image = bpy.data.images.load(path)
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0


def make_armature(name="hero"):
    arm = bpy.data.armatures.new(f"{name}_rig")
    rig = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, parent in BONES:
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail = h, t
        # Z axis toward the front (or up, for the feet) so +X rotation = swing forward
        eb.align_roll(Vector((0, 0, 1)) if name.startswith("foot") else Vector((0, -1, 0)))
        if parent:
            eb.parent = arm.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


# ---------------------------------------------------------------- animation
# Sign conventions (checked against renders): +X on a limb swings it forward
# (shins: -X bends the knee), +Z on upper_arm.L / -Z on upper_arm.R lifts the
# arm out to the side, +X on a foot lifts the toe. hips "loc" is (side, up, fwd).
def pose_idle(p):
    """Standing at ease: weight on the right leg (left knee soft, hip
    dropped), slow breathing, a slow sway over the standing foot and the
    head looking round now and then. Arms hang relaxed, the elbows a touch
    bent, not mirrored."""
    s = math.sin(p)                       # one breath per loop (2.4 s)
    sway = math.sin(p * 0.5)              # slower sway: one per two loops? kept loopable
    look = math.sin(p * 0.5) * math.sin(p * 0.5)
    return {
        "hips": {"loc": (-0.025 - 0.006 * sway, 0.002 * s - 0.006, 0), "rot": (0.0, 0.03, -0.045)},
        "spine": {"rot": (0.012 * s, -0.01, 0.03)},
        "chest": {"rot": (0.02 * s, -0.02, 0.02)},
        "neck": {"rot": (0.0, 0.0, -0.01)},
        "head": {"rot": (-0.02 * s, 0.10 * look - 0.02, -0.02)},
        "upper_arm.L": {"rot": (0.02 + 0.015 * s, 0, 0.06)},
        "upper_arm.R": {"rot": (0.05 + 0.015 * s, 0, -0.08)},
        "forearm.L": {"rot": (0.18 + 0.02 * s, 0, 0)},
        "forearm.R": {"rot": (0.26 + 0.02 * s, 0, 0)},
        "hand.L": {"rot": (0.05, 0, 0.05)},
        "hand.R": {"rot": (0.08, 0, -0.05)},
        "_ik": {
            "R": {"ankle": (-0.115, 0.0, gait.ANKLE_H), "pitch": 0.0, "yaw": -0.08},   # standing leg
            "L": {"ankle": (0.13, 0.07, gait.ANKLE_H), "pitch": 0.0, "yaw": 0.15},     # relaxed leg, a bit forward
        },
    }


def _arm_swing(out, ph, amp, elbow, pump, out_z, lag=0.04, across=0.0):
    """Arms swing opposite the legs, trailing them slightly. ph = 0 when the
    left foot lands (right arm then furthest forward)."""
    for side, k, off in (("L", 1, 0.5), ("R", -1, 0.0)):
        sw = math.cos(2 * math.pi * (ph - off - lag))          # +1 = arm forward
        out[f"upper_arm.{side}"] = {"rot": (amp * sw, across * max(0.0, sw) * k, out_z * k)}
        out[f"forearm.{side}"] = {"rot": (elbow + pump * max(0.0, sw), 0, 0)}
        out[f"hand.{side}"] = {"rot": (0.05, 0, 0)}


def _trunk(out, g, p, chest_yaw=1.4, head_steady=True):
    """Pelvis from the gait, spine and chest counter-rotating against it so
    the shoulders turn the other way, head kept level and looking ahead."""
    h = gait.hips(g, p)
    out["hips"] = h
    yaw, tilt = h["rot"][1], h["rot"][2]
    out["spine"] = {"rot": (0.0, -0.45 * yaw, -0.6 * tilt)}
    out["chest"] = {"rot": (0.0, -chest_yaw * yaw * 0.65, -0.3 * tilt)}
    net_yaw = yaw * (1 - 0.45 - chest_yaw * 0.65)
    out["neck"] = {"rot": (0.0, -0.5 * net_yaw if head_steady else 0.0, 0.4 * tilt)}
    out["head"] = {"rot": (-g.lean * 0.9, -0.5 * net_yaw if head_steady else 0.0, 0.3 * tilt)}
    out["_ik"] = gait.legs(g, p)
    return out


def pose_walk(p):
    """Brisk city walk: heel strike, roll through, push off the ball."""
    out = _trunk({}, gait.WALK, p)
    _arm_swing(out, p / (2 * math.pi), amp=0.30, elbow=0.20, pump=0.22, out_z=0.07)
    return out


def pose_walk_slow(p):
    """Older neighbours' stroll: short steps, small arm swing, a slight stoop."""
    out = _trunk({}, gait.STROLL, p)
    _arm_swing(out, p / (2 * math.pi), amp=0.16, elbow=0.24, pump=0.10, out_z=0.08)
    return out


def pose_run(p):
    """Running stride: short ground contact, a flight phase, heel drawn up
    high behind after push-off (Antonio's street-run reference), elbows
    bent near 90 deg and driving back."""
    out = _trunk({}, gait.RUN, p, chest_yaw=1.5)
    _arm_swing(out, p / (2 * math.pi), amp=0.60, elbow=1.25, pump=0.30, out_z=0.18,
               lag=0.02, across=0.15)
    return out


def _armed(out, twist_keep, arm_keep):
    """Gait with a gun in hand: the shoulders stay square so the gun points
    where he is going, and the arm swing is smaller. The game holds the gun
    with IK on top (scripts/actors/carry_arms.gd): both arms for two-handed
    guns, only the right one for the pistol, so the left arm keeps this swing."""
    hx, hy, hz = out["hips"]["rot"]
    out["hips"]["rot"] = (hx, hy * twist_keep, hz)
    cx, cy, cz = out["chest"]["rot"]
    out["chest"]["rot"] = (cx, cy * twist_keep, cz * twist_keep)
    hx, hy, hz = out["head"]["rot"]
    out["head"]["rot"] = (hx, 0.0, hz)
    for side in ("L", "R"):
        ax, ay, az = out[f"upper_arm.{side}"]["rot"]
        out[f"upper_arm.{side}"]["rot"] = (ax * arm_keep, ay * arm_keep, az)
    return out


def pose_walk_armed(p):
    return _armed(pose_walk(p), twist_keep=0.3, arm_keep=0.7)


def pose_jog_armed(p):
    return _armed(pose_jog(p), twist_keep=0.3, arm_keep=0.75)


def pose_run_armed(p):
    out = _armed(pose_run(p), twist_keep=0.3, arm_keep=0.8)
    # a slightly lower, more forward combat jog
    out["spine"]["rot"] = (0.10, 0, 0)
    out["head"]["rot"] = (-0.16, 0, 0)
    return out


def pose_jog(p):
    """Easy jog: short flight phase, relaxed arms bent about 75 deg swinging
    from the shoulder, trunk a touch forward."""
    out = _trunk({}, gait.JOG, p, chest_yaw=1.4)
    _arm_swing(out, p / (2 * math.pi), amp=0.45, elbow=1.10, pump=0.22, out_z=0.14,
               lag=0.03, across=0.10)
    return out


def pose_strafe(direction_deg, turn_deg=0.0):
    """Combat footwork in any direction while the upper body stays on the
    target (the game's aim IK takes over the arms)."""
    g = gait.with_direction(gait.STRAFE, direction_deg, turn_deg)

    def fn(p):
        out = _trunk({}, g, p, chest_yaw=1.2)
        # the pelvis (and so the legs) turns toward the way he's stepping;
        # spine, chest and neck wind back the other way to stay square on
        turn = g.turn
        sp, ch, nk = out["spine"]["rot"], out["chest"]["rot"], out["neck"]["rot"]
        out["spine"]["rot"] = (0.02, sp[1] - 0.45 * turn, sp[2])
        out["chest"]["rot"] = (0.02, ch[1] - 0.40 * turn, ch[2])
        out["neck"]["rot"] = (nk[0], nk[1] - 0.15 * turn, nk[2])
        _arm_swing(out, p / (2 * math.pi), amp=0.10, elbow=0.55, pump=0.08, out_z=0.10)
        return out
    return fn


def reverse(fn):
    """Same motion played backwards: walking forward becomes backing up."""
    return lambda p: fn(2 * math.pi - p)


def mirrored(fn):
    return lambda p: mirror_pose(fn(p))


HUNCH_PELVIS = 0.36   # forward pelvis tilt; the jacket hem rides on the pelvis


def _crouch(walk_p=None):
    """Sneaking half-crouch: knees half bent, back hunched well forward, head
    up to watch ahead, arms hanging loose in front. Feet stay flat."""
    out = {
        "hips": {"loc": (0, -0.16, -0.10), "rot": (HUNCH_PELVIS, 0, 0)},
        "spine": {"rot": (0.22, 0, 0)},
        "chest": {"rot": (0.22, 0, 0)},
        "neck": {"rot": (-0.30, 0, 0)},
        "head": {"rot": (-0.32, 0, 0)},
        "upper_arm.L": {"rot": (0.95, 0, 0.12)},
        "upper_arm.R": {"rot": (0.95, 0, -0.12)},
        "forearm.L": {"rot": (0.30, 0, 0)},
        "forearm.R": {"rot": (0.30, 0, 0)},
    }
    for side, k in (("L", 1), ("R", -1)):
        th, kn = 0.75, 1.15
        if walk_p is not None:
            ph = math.sin(walk_p) * k
            th += 0.34 * ph
            kn += 0.45 * max(0.0, math.cos(walk_p) * k)       # lift the foot as it swings
        # the pelvis tilt swings the legs back, so add it back on the thighs
        out[f"thigh.{side}"] = {"rot": (th + HUNCH_PELVIS, 0, 0.10 * k)}  # slightly wide stance
        out[f"shin.{side}"] = {"rot": (-kn, 0, 0)}
        out[f"foot.{side}"] = {"rot": (kn - th - 0.05, 0, 0)}
    if walk_p is not None:
        sp = math.sin(walk_p)
        out["hips"]["loc"] = (0, -0.16 + 0.015 * math.cos(2 * walk_p), -0.10)
        out["hips"]["rot"] = (HUNCH_PELVIS, 0.06 * sp, 0.03 * math.cos(walk_p))
        out["chest"]["rot"] = (0.22, -0.06 * sp, 0)
        for side, k in (("L", 1), ("R", -1)):
            # loose arms that swing a little, opposite to the legs
            out[f"upper_arm.{side}"]["rot"] = (0.95 - 0.18 * sp * k, 0, 0.12 * k)
            out[f"forearm.{side}"]["rot"] = (0.30 + 0.12 * max(0.0, sp * k), 0, 0)
    return out


def pose_crouch_idle(p):
    out = _crouch()
    out["chest"]["rot"] = (0.22 + 0.02 * math.sin(p), 0, 0)
    out["hips"]["loc"] = (0, -0.16 + 0.004 * math.sin(p), -0.10)
    return out


def pose_crouch_walk(p):
    """Sneaking walk: the crouch's hunched upper body over planted,
    unhurried steps."""
    g = gait.CROUCH
    out = {k: v for k, v in _crouch().items() if not k.startswith(("thigh", "shin", "foot"))}
    h = gait.hips(g, p)
    out["hips"] = {"loc": (h["loc"][0], h["loc"][1], -0.10),
                   "rot": (HUNCH_PELVIS, h["rot"][1], h["rot"][2])}
    sp = math.cos(2 * math.pi * p / (2 * math.pi))
    out["chest"]["rot"] = (0.22, -0.9 * h["rot"][1], 0)
    for side, k in (("L", 1), ("R", -1)):
        # loose arms that swing a little, opposite to the legs
        out[f"upper_arm.{side}"]["rot"] = (0.95 + 0.12 * sp * k, 0, 0.12 * k)
        out[f"forearm.{side}"]["rot"] = (0.30 + 0.10 * max(0.0, sp * k), 0, 0)
    out["_ik"] = gait.legs(g, p)
    return out


def pose_jump(p):
    """Take-off and rise: legs fully extended off the toes, arms driven up to
    chest height, then the knees draw up a little as he rises."""
    t = p / (2 * math.pi)
    u = math.sin(min(1.0, t / 0.7) * math.pi / 2) ** 2           # 0 push-off -> 1 tucked
    out = {
        "spine": {"rot": (0.04 * u, 0, 0)},
        "chest": {"rot": (-0.04 + 0.06 * u, 0, 0)},
        "head": {"rot": (-0.05 * (1 - u), 0, 0)},
    }
    for side, k, lead in (("L", 1, 1.0), ("R", -1, 0.65)):
        out[f"thigh.{side}"] = {"rot": (-0.08 + 0.62 * lead * u, 0, 0.04 * k)}
        out[f"shin.{side}"] = {"rot": (-0.08 - 0.95 * lead * u, 0, 0)}
        out[f"foot.{side}"] = {"rot": (-0.55 + 0.45 * u, 0, 0)}         # toes pointed off the ground
        out[f"upper_arm.{side}"] = {"rot": (0.85 - 0.30 * u, 0, (0.12 + 0.08 * u) * k)}
        out[f"forearm.{side}"] = {"rot": (0.45 + 0.15 * u, 0, 0)}
    return out


def pose_fall(p):
    """Coming down: legs reach for the ground with soft knees, arms a little
    out and forward for balance, small corrections, no flailing."""
    s = math.sin(p)
    out = {
        "spine": {"rot": (0.06, 0, 0)},
        "head": {"rot": (0.08, 0, 0)},
    }
    for side, k, lead in (("L", 1, 1.0), ("R", -1, 0.6)):
        out[f"thigh.{side}"] = {"rot": (0.15 + 0.22 * lead + 0.03 * s * k, 0, 0.06 * k)}
        out[f"shin.{side}"] = {"rot": (-0.30 - 0.20 * lead, 0, 0)}
        out[f"foot.{side}"] = {"rot": (0.12, 0, 0)}
        out[f"upper_arm.{side}"] = {"rot": (0.35 + 0.04 * s * k, 0, (0.40 + 0.04 * s) * k)}
        out[f"forearm.{side}"] = {"rot": (0.40, 0, 0)}
    return out


def pose_land(p):
    # one-shot: absorb the impact in a squat, then rise back to standing
    t = p / (2 * math.pi)
    if t < 0.2:
        d = t / 0.2                                                   # quick drop
    else:
        d = math.cos((t - 0.2) / 0.8 * math.pi / 2) ** 2               # slow rise
    out = {
        "hips": {"loc": (0, -0.22 * d, -0.04 * d), "rot": (0.18 * d, 0, 0)},
        "spine": {"rot": (0.17 * d, 0, 0)},
        "head": {"rot": (-0.25 * d, 0, 0)},
        "upper_arm.L": {"rot": (0.35 * d, 0, 0.30 * d + 0.07)},
        "upper_arm.R": {"rot": (0.35 * d, 0, -0.30 * d - 0.07)},
        "forearm.L": {"rot": (0.2 + 0.5 * d, 0, 0)}, "forearm.R": {"rot": (0.2 + 0.5 * d, 0, 0)},
    }
    for side, k in (("L", 1), ("R", -1)):
        th, kn = 0.78 * d, 1.30 * d
        out[f"thigh.{side}"] = {"rot": (th + 0.18 * d, 0, 0.06 * k)}
        out[f"shin.{side}"] = {"rot": (-kn, 0, 0)}
        out[f"foot.{side}"] = {"rot": (kn - th, 0, 0)}
    return out


# ---------------------------------------------------------------- cars
# Getting in and out of the car (scripts/player.gd drives these). The game
# moves and turns the whole body; these only pose it, so every key below is in
# the hero's own frame. car_in starts standing at the driver's door facing the
# front of the car (the car is on his right), steps the right leg in, ducks
# under the roof, sits, then swings the left leg in. car_out is car_in played
# backwards. car_in_p is the mirror, for climbing in through the passenger door.
SIT_HIPS = (0, -0.42, 0)   # hips sink into the cushion so his head clears the low roof
SIT_RECLINE = -0.30


def pose_car_sit(p):
    s = math.sin(p)
    out = {
        "hips": {"loc": SIT_HIPS, "rot": (SIT_RECLINE, 0, 0)},
        "spine": {"rot": (0.02, 0, 0)},
        "chest": {"rot": (0.06 + 0.01 * s, 0, 0)},
        "neck": {"rot": (0.10, 0, 0)},
        "head": {"rot": (0.14, 0.05 * math.sin(p * 0.5), 0)},
    }
    for side, k in (("L", 1), ("R", -1)):
        out[f"thigh.{side}"] = {"rot": (1.62 - SIT_RECLINE, 0, 0.06 * k)}
        out[f"shin.{side}"] = {"rot": (-1.05, 0, 0)}
        out[f"foot.{side}"] = {"rot": (-0.35, 0, 0)}
        # hands on the wheel, at ten to two
        out[f"upper_arm.{side}"] = {"rot": (1.30, 0, -0.10 * k)}
        out[f"forearm.{side}"] = {"rot": (0.45, 0, 0)}
        out[f"hand.{side}"] = {"rot": (0.0, 0, 0.15 * k)}
    return out


# ------------------------------------------------- neighbourhood life poses
# Used by the Harbor's neighbours (tools/npc): sitting on a bench or a bar
# stool, holding a fishing rod, riding a bike. Slow breathing and small
# shifts keep them alive; feet are placed by IK so they stay planted.
SIT_DROP = 0.43        # hips joint 0.92 -> 0.49: a 0.43 m bench seat


def _sit_base(p, drop, recline, feet_f, feet_u, look_amp=0.12):
    s = math.sin(p)
    look = math.sin(p * 0.5)
    out = {
        "hips": {"loc": (0, -drop, 0), "rot": (recline, 0, 0)},
        "spine": {"rot": (0.03 + 0.01 * s, 0, 0)},
        "chest": {"rot": (0.05 + 0.012 * s, 0, 0)},
        "neck": {"rot": (0.02, 0, 0)},
        "head": {"rot": (0.05 - 0.02 * s, look_amp * look, 0)},
        "_ik": {
            "L": {"ankle": (0.13, feet_f, feet_u), "pitch": 0.0, "yaw": 0.12},
            "R": {"ankle": (-0.12, feet_f - 0.04, feet_u), "pitch": 0.0, "yaw": -0.10},
        },
    }
    return out, s


def pose_sit(p):
    """Sitting on a bench, leaning back a little, hands resting on the thighs,
    feet flat on the ground; breathing and a slow look around."""
    out, s = _sit_base(p, SIT_DROP, -0.05, 0.40, gait.ANKLE_H)
    for side, k in (("L", 1), ("R", -1)):
        out[f"upper_arm.{side}"] = {"rot": (0.12 + 0.01 * s, 0, 0.12 * k)}
        out[f"forearm.{side}"] = {"rot": (1.05, 0, 0)}
        out[f"hand.{side}"] = {"rot": (-0.15, 0, -0.10 * k)}
    return out


def pose_sit_bar(p):
    """On a bar stool: right forearm on the counter with a drink, left hand on
    the thigh, feet on the stool's rung."""
    out, s = _sit_base(p, 0.24, 0.0, 0.24, 0.30, look_amp=0.08)
    out["chest"]["rot"] = (0.10 + 0.012 * s, -0.10, 0)
    out["upper_arm.R"] = {"rot": (0.95, 0, -0.18)}
    out["forearm.R"] = {"rot": (0.85 + 0.03 * s, 0, 0)}
    out["hand.R"] = {"rot": (0.0, 0, 0)}
    out["upper_arm.L"] = {"rot": (0.35, 0, 0.12)}
    out["forearm.L"] = {"rot": (0.75, 0, 0)}
    out["hand.L"] = {"rot": (0.25, 0, 0.1)}
    return out


def pose_fish(p):
    """Standing at the quay edge with a rod: right hand on the butt at the
    hip, left hand up the rod, feet staggered, weight back; the rod tip
    bobs a little as he works the line."""
    s = math.sin(p)
    bob = math.sin(p * 2.0)
    out = {
        "hips": {"loc": (-0.01, -0.012 + 0.002 * s, 0), "rot": (0.04, -0.12, 0)},
        "spine": {"rot": (0.04 + 0.01 * s, 0.05, 0)},
        "chest": {"rot": (0.06 + 0.01 * s, 0.07, 0)},
        "neck": {"rot": (0.02, 0, 0)},
        "head": {"rot": (0.10, 0.0, 0)},
        # hands on the rod (solved for wrists at R (-0.13, fwd 0.22, 1.0) and
        # L (0.06, fwd 0.38, 1.10)): the game lays the rod from hand to hand
        "upper_arm.R": {"rot": (0.24, -0.42, 0.11)},
        "forearm.R": {"rot": (0.80 + 0.02 * bob, 0, 0)},
        "hand.R": {"rot": (0.0, 0, -0.1)},
        "upper_arm.L": {"rot": (0.85 + 0.02 * bob, 0.28, -0.25)},
        "forearm.L": {"rot": (0.30, 0, 0)},
        "hand.L": {"rot": (0.1, 0, 0.2)},
        "_ik": {
            "R": {"ankle": (-0.14, -0.06, gait.ANKLE_H), "pitch": 0.0, "yaw": -0.25},
            "L": {"ankle": (0.12, 0.16, gait.ANKLE_H), "pitch": 0.0, "yaw": 0.05},
        },
    }
    return out


BIKE_BB = (0.17, 0.30)     # bottom bracket (forward, up) from the hips' rest spot
BIKE_CRANK = 0.17


def pose_bike(p):
    """Riding a bike: seated, leaning to the bars, hands on the grips, feet
    on the pedals going round (one turn per loop, ~70 rpm)."""
    out = {
        "hips": {"loc": (0, -0.03, 0), "rot": (0.30, 0, 0)},
        "spine": {"rot": (0.14, 0, 0)},
        "chest": {"rot": (0.16, 0, 0)},
        "neck": {"rot": (-0.20, 0, 0)},
        "head": {"rot": (-0.25, 0, 0)},
        "_ik": {},
    }
    for side, k in (("L", 1), ("R", -1)):
        out[f"upper_arm.{side}"] = {"rot": (0.95, 0, 0.12 * k)}
        out[f"forearm.{side}"] = {"rot": (0.30, 0, 0)}
        out[f"hand.{side}"] = {"rot": (-0.2, 0, 0.0)}
        th = p + (0.0 if side == "L" else math.pi)
        f = BIKE_BB[0] + BIKE_CRANK * math.sin(th)
        u = BIKE_BB[1] + BIKE_CRANK * math.cos(th) + 0.08
        out["_ik"][side] = {"ankle": (0.13 * k, f, u), "pitch": -0.25 + 0.20 * math.cos(th), "yaw": 0.0}
    return out


def _stand():
    return {
        "upper_arm.L": {"rot": (0, 0, 0.07)}, "upper_arm.R": {"rot": (0, 0, -0.07)},
        "forearm.L": {"rot": (0.16, 0, 0)}, "forearm.R": {"rot": (0.16, 0, 0)},
        "thigh.L": {"rot": (0, 0, 0.03)}, "thigh.R": {"rot": (0, 0, -0.03)},
    }


# ---------------------------------------------------------------- deaths
# Shot dead, the body doesn't topple like a plank: the legs give way first,
# the knees fold, the hips drop and only then does the trunk go over, limp.
# die_back: hit from the front, a stagger back, sits down hard and falls flat
# on his back. die_fwd: hit from behind, pitches forward onto his knees and
# then face down. One-shot clips; the game holds the last frame.
DOWN = 0.80          # hips drop to lie on the street (hips joint 0.92 -> ~0.12)


def _limp_arms(out, fwd, out_l, out_r, elbow=0.35):
    out["upper_arm.L"] = {"rot": (fwd, 0, out_l)}
    out["upper_arm.R"] = {"rot": (fwd, 0, -out_r)}
    out["forearm.L"] = {"rot": (elbow, 0, 0)}
    out["forearm.R"] = {"rot": (elbow + 0.15, 0, 0)}
    return out


DIE_BACK_KEYS = [
    (0.0, _stand()),
    # the hit: chest and head snap back, arms jerk up and out
    (0.08, _limp_arms({
        "hips": {"loc": (0, -0.01, -0.03), "rot": (-0.06, 0, 0)},
        "spine": {"rot": (-0.12, 0, 0)}, "chest": {"rot": (-0.18, 0.05, 0)},
        "neck": {"rot": (-0.15, 0, 0)}, "head": {"rot": (-0.25, 0, 0)},
        "thigh.L": {"rot": (0.06, 0, 0.03)}, "thigh.R": {"rot": (0.06, 0, -0.03)},
    }, 0.35, 0.35, 0.30)),
    # staggers half a step back on the right foot
    (0.26, _limp_arms({
        "hips": {"loc": (0, -0.06, -0.12), "rot": (-0.04, 0.05, 0.03)},
        "spine": {"rot": (-0.05, 0, 0)}, "chest": {"rot": (-0.10, 0.08, 0)},
        "neck": {"rot": (-0.05, 0, 0)}, "head": {"rot": (-0.12, 0.10, 0.05)},
        "thigh.L": {"rot": (0.30, 0, 0.04)}, "shin.L": {"rot": (-0.35, 0, 0)}, "foot.L": {"rot": (0.0, 0, 0)},
        "thigh.R": {"rot": (-0.28, 0, -0.04)}, "shin.R": {"rot": (-0.30, 0, 0)}, "foot.R": {"rot": (0.45, 0, 0)},
    }, 0.20, 0.30, 0.25)),
    # legs give way: knees fold, he drops straight down into a squat
    (0.50, _limp_arms({
        "hips": {"loc": (0.02, -0.46, -0.16), "rot": (0.10, 0.06, 0.05)},
        "spine": {"rot": (0.12, 0, 0)}, "chest": {"rot": (0.10, 0.05, 0.04)},
        "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.20, 0.15, 0.10)},
        "thigh.L": {"rot": (1.30, 0, 0.18)}, "shin.L": {"rot": (-1.85, 0, 0)}, "foot.L": {"rot": (0.45, 0, 0)},
        "thigh.R": {"rot": (1.05, 0, -0.20)}, "shin.R": {"rot": (-1.70, 0, 0)}, "foot.R": {"rot": (0.55, 0, 0)},
    }, 0.30, 0.25, 0.20, 0.4)),
    # sat down hard on the street, trunk starting to go back
    (0.68, _limp_arms({
        "hips": {"loc": (0.02, -0.74, -0.34), "rot": (-0.35, 0.06, 0.06)},
        "spine": {"rot": (0.05, 0, 0)}, "chest": {"rot": (0.0, 0.05, 0.04)},
        "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.15, 0.20, 0.10)},
        "thigh.L": {"rot": (0.95, 0, 0.25)}, "shin.L": {"rot": (-1.10, 0, 0)}, "foot.L": {"rot": (0.25, 0, 0)},
        "thigh.R": {"rot": (0.75, 0, -0.25)}, "shin.R": {"rot": (-0.95, 0, 0)}, "foot.R": {"rot": (0.20, 0, 0)},
    }, 0.10, 0.45, 0.40, 0.3)),
    # back hits the ground, the head knocks back last
    (0.86, _limp_arms({
        "hips": {"loc": (0.02, -DOWN, -0.40), "rot": (-1.40, 0.04, 0.06)},
        "spine": {"rot": (-0.05, 0, 0)}, "chest": {"rot": (-0.08, 0.04, 0.03)},
        "neck": {"rot": (-0.10, 0, 0)}, "head": {"rot": (-0.25, 0.35, 0.10)},
        "thigh.L": {"rot": (0.20 - 1.40 + 1.57, 0, 0.22)}, "shin.L": {"rot": (-0.65, 0, 0)}, "foot.L": {"rot": (0.20, 0, 0)},
        "thigh.R": {"rot": (0.05 - 1.40 + 1.57, 0, -0.22)}, "shin.R": {"rot": (-0.40, 0, 0)}, "foot.R": {"rot": (0.15, 0, 0)},
    }, -0.20, 0.85, 0.65, 0.35)),
    # settles: limp, knees sag, head rolls to the side
    (1.0, _limp_arms({
        "hips": {"loc": (0.02, -DOWN - 0.01, -0.41), "rot": (-1.52, 0.03, 0.05)},
        "spine": {"rot": (-0.02, 0, 0)}, "chest": {"rot": (-0.04, 0.03, 0.02)},
        "neck": {"rot": (0.05, 0, 0)}, "head": {"rot": (0.0, 0.75, 0.12)},
        "thigh.L": {"rot": (0.12 - 1.52 + 1.57, 0, 0.20)}, "shin.L": {"rot": (-0.30, 0, 0)}, "foot.L": {"rot": (0.35, 0.1, 0)},
        "thigh.R": {"rot": (0.22 - 1.52 + 1.57, 0, -0.26)}, "shin.R": {"rot": (-0.55, 0, 0)}, "foot.R": {"rot": (0.40, -0.1, 0)},
    }, -0.25, 1.00, 0.70, 0.25)),
]

DIE_FWD_KEYS = [
    (0.0, _stand()),
    # hit from behind: chest and head thrown forward, arms fly back
    (0.08, _limp_arms({
        "hips": {"loc": (0, -0.01, 0.04), "rot": (0.05, 0, 0)},
        "spine": {"rot": (0.15, 0, 0)}, "chest": {"rot": (0.20, -0.05, 0)},
        "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.25, 0, 0)},
    }, -0.30, 0.25, 0.25)),
    # stumbles forward a step
    (0.25, _limp_arms({
        "hips": {"loc": (0, -0.08, 0.14), "rot": (0.15, -0.05, 0)},
        "spine": {"rot": (0.20, 0, 0)}, "chest": {"rot": (0.15, -0.06, 0)},
        "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.15, -0.1, 0)},
        "thigh.L": {"rot": (0.55 + 0.15, 0, 0.04)}, "shin.L": {"rot": (-0.45, 0, 0)}, "foot.L": {"rot": (-0.1, 0, 0)},
        "thigh.R": {"rot": (-0.25 + 0.15, 0, -0.04)}, "shin.R": {"rot": (-0.35, 0, 0)}, "foot.R": {"rot": (0.45, 0, 0)},
    }, -0.10, 0.15, 0.15, 0.3)),
    # knees buckle and hit the street
    (0.52, _limp_arms({
        "hips": {"loc": (0, -0.40, 0.10), "rot": (0.30, -0.04, 0.03)},
        "spine": {"rot": (0.25, 0, 0)}, "chest": {"rot": (0.20, -0.05, 0)},
        "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.25, -0.1, 0)},
        "thigh.L": {"rot": (0.10 + 0.30, 0, 0.10)}, "shin.L": {"rot": (-1.60, 0, 0)}, "foot.L": {"rot": (-0.35, 0, 0)},
        "thigh.R": {"rot": (0.05 + 0.30, 0, -0.10)}, "shin.R": {"rot": (-1.55, 0, 0)}, "foot.R": {"rot": (-0.40, 0, 0)},
    }, 0.05, 0.15, 0.15, 0.3)),
    # trunk goes over forward from the knees
    (0.78, _limp_arms({
        "hips": {"loc": (0, -0.58, 0.22), "rot": (0.95, -0.04, 0.05)},
        "spine": {"rot": (0.15, 0, 0)}, "chest": {"rot": (0.10, -0.05, 0)},
        "neck": {"rot": (-0.10, 0, 0)}, "head": {"rot": (-0.15, -0.3, 0)},
        "thigh.L": {"rot": (-0.35 + 0.95, 0, 0.10)}, "shin.L": {"rot": (-1.00, 0, 0)}, "foot.L": {"rot": (-0.45, 0, 0)},
        "thigh.R": {"rot": (-0.40 + 0.95, 0, -0.10)}, "shin.R": {"rot": (-0.90, 0, 0)}, "foot.R": {"rot": (-0.45, 0, 0)},
    }, 0.45, 0.30, 0.25, 0.4)),
    # face down, legs slid back straight, head turned to the side
    (1.0, _limp_arms({
        "hips": {"loc": (0.02, -DOWN - 0.02, 0.36), "rot": (1.50, -0.03, 0.05)},
        "spine": {"rot": (0.02, 0, 0)}, "chest": {"rot": (0.02, -0.03, 0.02)},
        "neck": {"rot": (-0.20, 0, 0)}, "head": {"rot": (-0.10, -0.85, 0.10)},
        "thigh.L": {"rot": (-1.57 + 1.50 + 0.04, 0, 0.12)}, "shin.L": {"rot": (-0.20, 0, 0)}, "foot.L": {"rot": (-0.75, 0, 0)},
        "thigh.R": {"rot": (-1.57 + 1.50 + 0.10, 0, -0.16)}, "shin.R": {"rot": (-0.35, 0, 0)}, "foot.R": {"rot": (-0.70, 0, 0)},
    }, 0.15, 0.35, 0.55, 0.30)),
]


def pose_die_back(p):
    return _blend_keys(DIE_BACK_KEYS, p / (2 * math.pi))


def pose_die_fwd(p):
    return _blend_keys(DIE_FWD_KEYS, p / (2 * math.pi))


CAR_IN_KEYS = [
    (0.0, _stand()),
    # weight onto the left foot, right knee comes up, head starts to duck
    (0.22, {
        "hips": {"loc": (0.04, -0.03, 0), "rot": (0.05, 0, 0.04)},
        "spine": {"rot": (0.15, 0, -0.05)}, "chest": {"rot": (0.10, 0, -0.08)},
        "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.05, 0, 0)},
        "thigh.L": {"rot": (0.08, 0, 0.04)}, "shin.L": {"rot": (-0.20, 0, 0)}, "foot.L": {"rot": (0.10, 0, 0)},
        "thigh.R": {"rot": (1.10, 0, -0.45)}, "shin.R": {"rot": (-1.45, 0, 0)}, "foot.R": {"rot": (0.25, 0, 0)},
        "upper_arm.L": {"rot": (0.30, 0, 0.25)}, "forearm.L": {"rot": (0.40, 0, 0)},
        "upper_arm.R": {"rot": (0.55, 0, -0.20)}, "forearm.R": {"rot": (0.50, 0, 0)},
    }),
    # right foot in the footwell, ducking under the roof, left hand on the door frame
    (0.45, {
        "hips": {"loc": (0.02, -0.32, -0.04), "rot": (0.15, 0, 0.06)},
        "spine": {"rot": (0.38, 0, -0.10)}, "chest": {"rot": (0.28, 0, -0.12)},
        "neck": {"rot": (0.25, 0, 0)}, "head": {"rot": (-0.10, 0, 0)},
        "thigh.L": {"rot": (0.85, 0, 0.35)}, "shin.L": {"rot": (-1.30, 0, 0)}, "foot.L": {"rot": (0.45, 0, 0)},
        "thigh.R": {"rot": (1.45, 0, -0.10)}, "shin.R": {"rot": (-1.30, 0, 0)}, "foot.R": {"rot": (0.0, 0, 0)},
        "upper_arm.L": {"rot": (1.10, 0, 0.60)}, "forearm.L": {"rot": (0.60, 0, 0)},
        "upper_arm.R": {"rot": (0.90, 0, -0.10)}, "forearm.R": {"rot": (0.50, 0, 0)},
    }),
    # sat down, left foot still out on the road
    (0.66, {
        "hips": {"loc": SIT_HIPS, "rot": (SIT_RECLINE + 0.10, 0, 0.03)},
        "spine": {"rot": (0.15, 0, -0.04)}, "chest": {"rot": (0.10, 0, -0.04)},
        "neck": {"rot": (0.12, 0, 0)}, "head": {"rot": (0.05, 0, 0)},
        "thigh.L": {"rot": (0.55 - SIT_RECLINE, 0, 0.85)}, "shin.L": {"rot": (-0.75, 0, 0)}, "foot.L": {"rot": (0.25, 0, 0)},
        "thigh.R": {"rot": (1.62 - SIT_RECLINE, 0, -0.06)}, "shin.R": {"rot": (-1.05, 0, 0)}, "foot.R": {"rot": (-0.35, 0, 0)},
        "upper_arm.L": {"rot": (0.60, 0, 0.40)}, "forearm.L": {"rot": (0.50, 0, 0)},
        "upper_arm.R": {"rot": (1.20, 0, 0.0)}, "forearm.R": {"rot": (0.45, 0, 0)},
    }),
    # left knee pulled up and swung in over the sill
    (0.84, {
        "hips": {"loc": SIT_HIPS, "rot": (SIT_RECLINE, 0, 0)},
        "spine": {"rot": (0.06, 0, 0)}, "chest": {"rot": (0.06, 0, 0)},
        "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.10, 0, 0)},
        "thigh.L": {"rot": (2.05 - SIT_RECLINE, 0, 0.30)}, "shin.L": {"rot": (-1.75, 0, 0)}, "foot.L": {"rot": (-0.10, 0, 0)},
        "thigh.R": {"rot": (1.62 - SIT_RECLINE, 0, -0.06)}, "shin.R": {"rot": (-1.05, 0, 0)}, "foot.R": {"rot": (-0.35, 0, 0)},
        "upper_arm.L": {"rot": (1.00, 0, 0.10)}, "forearm.L": {"rot": (0.50, 0, 0)},
        "upper_arm.R": {"rot": (1.30, 0, 0.10)}, "forearm.R": {"rot": (0.45, 0, 0)},
    }),
    (1.0, pose_car_sit(0.0)),
]


def _blend_keys(keys, t):
    """Smoothstep between key poses; bones missing from a key are at rest."""
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            break
    u = min(1.0, max(0.0, (t - t0) / (t1 - t0)))
    u = u * u * (3 - 2 * u)
    out = {}
    for bone in set(a) | set(b):
        out[bone] = {}
        for ch in ("rot", "loc"):
            va = a.get(bone, {}).get(ch, (0, 0, 0))
            vb = b.get(bone, {}).get(ch, (0, 0, 0))
            out[bone][ch] = tuple(x + (y - x) * u for x, y in zip(va, vb))
    return out


def mirror_pose(pose):
    """Left <-> right: swap sides, flip the side-to-side axes."""
    out = {}
    for bone, spec in pose.items():
        if bone == "_ik":
            continue
        name = bone.replace(".L", ".tmp").replace(".R", ".L").replace(".tmp", ".R")
        m = {}
        if "rot" in spec:
            x, y, z = spec["rot"]
            m["rot"] = (x, -y, -z)
        if "loc" in spec:
            x, y, z = spec["loc"]
            m["loc"] = (-x, y, z)
        out[name] = m
    if "_ik" in pose:
        out["_ik"] = {("R" if s == "L" else "L"): {"ankle": (-t["ankle"][0], t["ankle"][1], t["ankle"][2]),
                                                    "pitch": t["pitch"], "yaw": -t.get("yaw", 0.0)}
                      for s, t in pose["_ik"].items()}
    return out


# ---------------------------------------------------------------- bed
# Getting into bed, the way people do it: stand with your back to the bed,
# sit down on its edge, lean back onto the right elbow toward the pillows
# while both legs swing up onto the mattress, then roll flat onto the back
# and settle. The bed is behind him with the pillows to his right; the game
# plays bed_in backwards to get up. Heights match the apartment bed
# (tools/env/build_apartment.py BED): seat edge ~0.56 m, lying on the duvet
# ~0.58 m. BED_BACK is how far behind his feet the hips end up (the game
# stands him that far out from his sleeping line).
BED_SIT = (0, -0.34, -0.25)      # hips on the edge: seat 0.56 m, a hand's width in
BED_LIE_Y = -0.25                # hips joint over the duvet when flat on the back
BED_BACK = 0.51
BED_RECLINE = -1.50
ARM_TWIST = 1.2                  # turns the left upper arm so the elbow folds the hand onto the stomach


def _bed_lie(breath=0.0):
    """Flat on the back along the bed, head on the pillow (to his right),
    left hand resting on the stomach, right arm by his side, knees a touch soft."""
    out = {
        "hips": {"loc": (0, BED_LIE_Y, -BED_BACK), "rot": (BED_RECLINE, math.pi / 2, 0)},
        "spine": {"rot": (-0.03 + 0.012 * breath, 0, 0)},
        "chest": {"rot": (-0.02 + 0.018 * breath, 0, 0)},
        "neck": {"rot": (0.18, 0, 0)},
        "head": {"rot": (0.12, 0.30, 0.04)},
        "thigh.L": {"rot": (0.10 - BED_RECLINE - 1.57, 0, 0.07)},
        "thigh.R": {"rot": (0.06 - BED_RECLINE - 1.57, 0, -0.09)},
        "shin.L": {"rot": (-0.14, 0, 0)}, "shin.R": {"rot": (-0.08, 0, 0)},
        "foot.L": {"rot": (-0.55, 0.15, 0)}, "foot.R": {"rot": (-0.50, -0.2, 0)},
        "upper_arm.L": {"rot": (0.22, ARM_TWIST, 0.16)}, "forearm.L": {"rot": (1.35, 0, 0)},
        "hand.L": {"rot": (0, 0, -0.2)},
        "upper_arm.R": {"rot": (0.04, 0, -0.16)}, "forearm.R": {"rot": (0.22, 0, 0)},
        "hand.R": {"rot": (0, 0, 0.1)},
    }
    return out


BED_IN_KEYS = [
    (0.0, _stand()),
    # knees bend, the trunk tips forward to balance, a hand goes back for the edge
    (0.15, {
        "hips": {"loc": (0, -0.16, -0.08), "rot": (0.30, 0, 0)},
        "spine": {"rot": (0.12, 0, 0)}, "chest": {"rot": (0.06, 0, 0)},
        "neck": {"rot": (-0.10, 0, 0)}, "head": {"rot": (-0.15, 0, 0)},
        "thigh.L": {"rot": (0.55, 0, 0.06)}, "thigh.R": {"rot": (0.55, 0, -0.06)},
        "shin.L": {"rot": (-1.05, 0, 0)}, "shin.R": {"rot": (-1.05, 0, 0)},
        "foot.L": {"rot": (0.20, 0, 0)}, "foot.R": {"rot": (0.20, 0, 0)},
        "upper_arm.L": {"rot": (-0.35, 0, 0.18)}, "forearm.L": {"rot": (0.20, 0, 0)},
        "upper_arm.R": {"rot": (-0.45, 0, -0.20)}, "forearm.R": {"rot": (0.15, 0, 0)},
    }),
    # sat on the edge, palms on the mattress beside the hips
    (0.30, {
        "hips": {"loc": BED_SIT, "rot": (0.02, 0, 0)},
        "spine": {"rot": (0.06, 0, 0)}, "chest": {"rot": (0.04, 0, 0)},
        "neck": {"rot": (0.0, 0, 0)}, "head": {"rot": (0.05, 0, 0)},
        "thigh.L": {"rot": (1.42, 0, 0.08)}, "thigh.R": {"rot": (1.42, 0, -0.08)},
        "shin.L": {"rot": (-1.40, 0, 0)}, "shin.R": {"rot": (-1.40, 0, 0)},
        "foot.L": {"rot": (-0.02, 0, 0)}, "foot.R": {"rot": (-0.02, 0, 0)},
        "upper_arm.L": {"rot": (-0.30, 0, 0.22)}, "forearm.L": {"rot": (0.10, 0, 0)},
        "upper_arm.R": {"rot": (-0.30, 0, -0.22)}, "forearm.R": {"rot": (0.10, 0, 0)},
    }),
    # leans back and to the right onto the forearm; the legs start to come up
    (0.48, {
        "hips": {"loc": (0, -0.32, -0.30), "rot": (-0.45, 0.55, 0)},
        "spine": {"rot": (0.10, 0, -0.10)}, "chest": {"rot": (0.12, 0.05, -0.08)},
        "neck": {"rot": (0.20, 0, 0)}, "head": {"rot": (0.15, 0.1, 0)},
        "thigh.L": {"rot": (1.75, 0, 0.10)}, "thigh.R": {"rot": (1.70, 0, -0.06)},
        "shin.L": {"rot": (-1.35, 0, 0)}, "shin.R": {"rot": (-1.30, 0, 0)},
        "foot.L": {"rot": (-0.20, 0, 0)}, "foot.R": {"rot": (-0.20, 0, 0)},
        "upper_arm.L": {"rot": (0.50, 0, 0.20)}, "forearm.L": {"rot": (0.70, 0, 0)},
        "upper_arm.R": {"rot": (-0.20, 0, -0.75)}, "forearm.R": {"rot": (1.20, 0, 0)},
    }),
    # propped on the right elbow, legs swung up onto the bed, knees bent
    (0.66, {
        "hips": {"loc": (0, -0.28, -0.44), "rot": (-1.00, 1.30, 0)},
        "spine": {"rot": (0.12, 0, -0.08)}, "chest": {"rot": (0.14, 0.05, -0.06)},
        "neck": {"rot": (0.28, 0, 0)}, "head": {"rot": (0.20, 0.15, 0)},
        "thigh.L": {"rot": (1.10, 0, 0.10)}, "thigh.R": {"rot": (1.00, 0, -0.08)},
        "shin.L": {"rot": (-1.05, 0, 0)}, "shin.R": {"rot": (-0.95, 0, 0)},
        "foot.L": {"rot": (-0.40, 0, 0)}, "foot.R": {"rot": (-0.35, 0, 0)},
        "upper_arm.L": {"rot": (0.55, 0, 0.15)}, "forearm.L": {"rot": (0.80, 0, 0)},
        "upper_arm.R": {"rot": (-0.30, 0, -0.60)}, "forearm.R": {"rot": (1.30, 0, 0)},
    }),
    # rolls flat onto the back, the elbow slides out, legs stretch
    (0.84, {
        "hips": {"loc": (0, BED_LIE_Y + 0.01, -BED_BACK + 0.02), "rot": (BED_RECLINE + 0.1, math.pi / 2 - 0.05, 0)},
        "spine": {"rot": (0.0, 0, 0)}, "chest": {"rot": (0.02, 0, 0)},
        "neck": {"rot": (0.25, 0, 0)}, "head": {"rot": (0.15, 0.2, 0)},
        "thigh.L": {"rot": (0.55 - BED_RECLINE - 1.57, 0, 0.08)}, "thigh.R": {"rot": (0.35 - BED_RECLINE - 1.57, 0, -0.08)},
        "shin.L": {"rot": (-0.70, 0, 0)}, "shin.R": {"rot": (-0.45, 0, 0)},
        "foot.L": {"rot": (-0.45, 0, 0)}, "foot.R": {"rot": (-0.45, 0, 0)},
        "upper_arm.L": {"rot": (0.30, 0.8, 0.20)}, "forearm.L": {"rot": (1.20, 0, 0)},
        "upper_arm.R": {"rot": (-0.05, 0, -0.30)}, "forearm.R": {"rot": (0.30, 0, 0)},
    }),
    (1.0, _bed_lie()),
]


def pose_bed_in(p):
    return _blend_keys(BED_IN_KEYS, p / (2 * math.pi))


def pose_sleep(p):
    """Asleep on the back: slow, deep breathing (about 12 breaths a minute)."""
    return _bed_lie(math.sin(p))


def pose_car_in(p):
    return _blend_keys(CAR_IN_KEYS, p / (2 * math.pi))


def pose_car_in_p(p):
    return mirror_pose(pose_car_in(p))


def pose_car_door(p):
    """Standing side-on at the door: right hand reaches for the handle and
    pulls the door open (the game swings the door from about halfway)."""
    t = p / (2 * math.pi)
    reach = math.sin(min(1.0, t / 0.45) * math.pi / 2) ** 2
    pull = 0.0 if t < 0.45 else math.sin(min(1.0, (t - 0.45) / 0.35) * math.pi / 2) ** 2
    back = 0.0 if t < 0.8 else (t - 0.8) / 0.2
    out = _stand()
    a = reach * (1 - back)
    out["spine"] = {"rot": (0.12 * a, 0, 0)}
    out["chest"] = {"rot": (0.06 * a, -0.25 * pull * (1 - back), 0)}
    out["upper_arm.R"] = {"rot": (0.85 * a - 0.35 * pull * (1 - back), 0, -0.07 + 0.30 * a)}
    out["forearm.R"] = {"rot": (0.16 + 0.30 * a + 0.4 * pull * (1 - back), 0, 0)}
    out["hand.R"] = {"rot": (0, 0, 0.3 * a)}
    out["thigh.R"] = {"rot": (0.10 * a, 0, -0.03)}
    return out


def turn_progress(t):
    """How far round the body is (0..1) at clip time t (0..1). The game
    turns the character by the same curve (scripts/player.gd
    _turn_progress), so the planted feet stay put on the street."""
    return gait._ease((t - 0.08) / 0.80)


def pose_turn(theta, steps):
    """Turning on the spot by theta (rad, + = left) in a few planted steps.
    The eyes lead, then the chest, then the pelvis; the foot on the turning
    side steps first, the other follows. A foot on the ground stays fixed on
    the street (the game rotates the whole body), pivoting a little on its
    ball. steps = [(foot side, start, end, angle the foot ends up facing as
    a fraction of theta)], times as fractions of the clip."""
    w = 0.11

    def place(k, phi, a):
        # foot k (+1 left, -1 right) set square to heading phi, seen from a
        # body turned a; x = left, f = forward
        x, f = k * w * math.cos(phi), -k * w * math.sin(phi)
        return x * math.cos(a) - f * math.sin(a), x * math.sin(a) + f * math.cos(a)

    def fn(p):
        t = p / (2 * math.pi)
        a = theta * turn_progress(t)
        out = pose_idle(0.0)
        ik = {}
        lifting = None
        for side, k in (("L", 1), ("R", -1)):
            phi = 0.0                      # heading the foot was last set to
            x, f, up, pitch, yaw = None, None, gait.ANKLE_H, 0.0, None
            for s_side, t0, t1, frac in steps:
                if s_side != side or t < t0:
                    continue
                if t >= t1:
                    phi = theta * frac
                    continue
                u = gait._ease((t - t0) / (t1 - t0))
                cur = phi + (theta * frac - phi) * u
                x, f = place(k, cur, a)
                up = gait.ANKLE_H + 0.075 * math.sin(math.pi * u)
                pitch = -0.25 * math.sin(math.pi * u)
                yaw = cur - a
                lifting = k
                break
            if x is None:
                # planted: fixed on the ground, heel swinging a little round the ball
                x, f = place(k, phi, a)
                yaw = phi + 0.3 * (a - phi) - a
            ik[side] = {"ankle": (x, f, up), "pitch": pitch, "yaw": yaw}
        out["_ik"] = ik
        # eyes, chest and pelvis lead the turn by decreasing amounts
        lead_head = theta * gait._ease(t / 0.45) - a
        lead_chest = theta * gait._ease((t - 0.03) / 0.6) - a
        lead_hips = theta * gait._ease((t - 0.05) / 0.7) - a
        dip = math.sin(math.pi * min(1.0, t / 0.95))
        side = 0.0 if lifting is None else -0.02 * lifting     # weight over the planted foot
        out["hips"] = {"loc": (side, -0.015 * dip - 0.006, 0.0),
                       "rot": (0.02 * dip, 0.55 * lead_hips, 0.0)}
        out["spine"] = {"rot": (0.02, 0.25 * (lead_chest - 0.55 * lead_hips), 0.0)}
        out["chest"] = {"rot": (0.0, 0.35 * (lead_chest - 0.55 * lead_hips), 0.0)}
        rest = lead_head - lead_chest
        out["neck"] = {"rot": (0.0, 0.45 * rest + 0.2 * lead_chest, 0.0)}
        out["head"] = {"rot": (-0.02, 0.45 * rest + 0.2 * lead_chest, 0.0)}
        # arms swing a little with the shoulders, the outside arm across
        sw = 0.18 * math.sin(math.pi * min(1.0, t / 0.9)) * (1 if theta > 0 else -1)
        ua_l, ua_r = out["upper_arm.L"]["rot"], out["upper_arm.R"]["rot"]
        out["upper_arm.L"] = {"rot": (ua_l[0] - sw, ua_l[1], ua_l[2])}
        out["upper_arm.R"] = {"rot": (ua_r[0] + sw, ua_r[1], ua_r[2])}
        return out
    return fn


# quarter turn: the foot on the turning side opens out, the other closes in
_TURN_L90 = pose_turn(math.pi / 2, [("L", 0.08, 0.48, 1.0), ("R", 0.42, 0.86, 1.0)])
# about-turn: three steps, the first foot swinging round a long way
_TURN_L180 = pose_turn(math.pi, [("L", 0.05, 0.38, 0.5), ("R", 0.30, 0.66, 1.0), ("L", 0.60, 0.92, 1.0)])
TURN_90_SECS = 0.65
TURN_180_SECS = 0.9

def pose_hang(p):
    """Not for people: the pose a garment hangs in on a store hanger or rail
    (scripts/life/wardrobe.gd ghost displays). Arms straight down by the sides,
    legs straight and together."""
    return {
        "upper_arm.L": {"rot": (0.0, 0, -0.09)},
        "upper_arm.R": {"rot": (0.0, 0, 0.09)},
        "thigh.L": {"rot": (0.0, 0, -0.01)},
        "thigh.R": {"rot": (0.0, 0, 0.01)},
    }


_STRAFE_F = pose_strafe(0)
_STRAFE_FL = pose_strafe(45, 15)
_STRAFE_L = pose_strafe(90, 45)
_STRAFE_SECS = round(gait.STRAFE.period, 3)

ANIMS = [
    ("idle", pose_idle, 2.4),
    ("walk", pose_walk, round(gait.WALK.period, 3)),
    ("walk_slow", pose_walk_slow, round(gait.STROLL.period, 3)),
    ("run", pose_run, round(gait.RUN.period, 3)),
    ("jog", pose_jog, round(gait.JOG.period, 3)),
    ("walk_armed", pose_walk_armed, round(gait.WALK.period, 3)),
    ("jog_armed", pose_jog_armed, round(gait.JOG.period, 3)),
    ("run_armed", pose_run_armed, round(gait.RUN.period, 3)),
    ("crouch_idle", pose_crouch_idle, 2.4),
    ("crouch_walk", pose_crouch_walk, round(gait.CROUCH.period, 3)),
    # combat footwork while aiming, eight directions (f = forward, l = left)
    ("strafe_f", _STRAFE_F, _STRAFE_SECS),
    ("strafe_fl", _STRAFE_FL, _STRAFE_SECS),
    ("strafe_l", _STRAFE_L, _STRAFE_SECS),
    ("strafe_bl", reverse(mirrored(_STRAFE_FL)), _STRAFE_SECS),
    ("strafe_b", reverse(_STRAFE_F), _STRAFE_SECS),
    ("strafe_br", reverse(_STRAFE_FL), _STRAFE_SECS),
    ("strafe_r", mirrored(_STRAFE_L), _STRAFE_SECS),
    ("strafe_fr", mirrored(_STRAFE_FL), _STRAFE_SECS),
    # turning on the spot (the game rotates the body by turn_progress)
    ("turn_l90", _TURN_L90, TURN_90_SECS), ("turn_r90", mirrored(_TURN_L90), TURN_90_SECS),
    ("turn_l180", _TURN_L180, TURN_180_SECS), ("turn_r180", mirrored(_TURN_L180), TURN_180_SECS),
    ("jump", pose_jump, 0.5), ("fall", pose_fall, 0.8), ("land", pose_land, 0.4),
    ("die_back", pose_die_back, 1.5), ("die_fwd", pose_die_fwd, 1.5),
    ("car_door", pose_car_door, 0.7), ("car_in", pose_car_in, 1.4), ("car_in_p", pose_car_in_p, 1.4),
    ("car_sit", pose_car_sit, 2.4),
    ("sit", pose_sit, 4.0), ("sit_bar", pose_sit_bar, 4.0), ("fish", pose_fish, 4.0),
    ("bike", pose_bike, 0.86),
    ("bed_in", pose_bed_in, 4.2), ("sleep", pose_sleep, 5.0),
    ("hang", pose_hang, 0.2),
]
# hideout raids: pick-ups, takedown, arrests, lockpick, guard routines
import raid_anims  # noqa: E402
ANIMS += raid_anims.make(sys.modules[__name__])


def _solve_leg(rig, side, target):
    """Two-bone IK in the leg's own frame: thigh swings forward (X) and out
    (Z), the knee folds back, then the foot is turned to the wanted pitch."""
    bones = rig.data.bones
    pb = rig.pose.bones
    th, sh, ft = (f"thigh.{side}", f"shin.{side}", f"foot.{side}")
    x, f, u = target["ankle"]
    goal = Vector((x, -f, u))
    w0 = pb["hips"].matrix @ bones["hips"].matrix_local.inverted() @ bones[th].matrix_local
    v = w0.to_3x3().inverted() @ (goal - w0.translation)
    l1 = bones[th].length
    l2 = (bones[ft].head_local - bones[sh].head_local).length
    dd = math.hypot(v.x, v.y)
    d = math.hypot(dd, v.z)
    if d > (l1 + l2) * 0.9995 and os.environ.get("IK_DEBUG"):
        print("IK reach", side, round(d / (l1 + l2), 3), target)
    d = min(d, (l1 + l2) * 0.9995)
    gamma = math.atan2(-v.x, v.y)
    phi = math.atan2(v.z, dd)
    alpha = math.acos(max(-1.0, min(1.0, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d))))
    beta = math.acos(max(-1.0, min(1.0, (l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2))))
    pb[th].rotation_euler = (phi + alpha, 0, gamma)
    pb[sh].rotation_euler = (-(math.pi - beta), 0, 0)
    return ft, target["pitch"], target.get("yaw", 0.0)


def _solve_feet(rig, feet):
    from mathutils import Matrix
    bones = rig.data.bones
    pb = rig.pose.bones
    for ft, pitch, yaw in feet:
        sh = bones[ft].parent.name
        f0 = (pb[sh].matrix @ bones[sh].matrix_local.inverted() @ bones[ft].matrix_local).to_3x3()
        want = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(-pitch, 3, "X") @ bones[ft].matrix_local.to_3x3()
        pb[ft].rotation_euler = (f0.inverted() @ want).to_euler("XYZ")


def apply_pose(rig, pose):
    """Poses the rig from a pose dict; '_ik' entries place the feet."""
    for pb in rig.pose.bones:
        spec = pose.get(pb.name, {})
        pb.rotation_euler = spec.get("rot", (0, 0, 0))
        pb.location = spec.get("loc", (0, 0, 0))
    if "_ik" not in pose:
        return
    bpy.context.view_layer.update()
    feet = [_solve_leg(rig, side, t) for side, t in pose["_ik"].items()]
    bpy.context.view_layer.update()
    _solve_feet(rig, feet)


def make_actions(rig):
    rig.animation_data_create()
    for pb in rig.pose.bones:
        pb.rotation_mode = "XYZ"
    for name, fn, seconds in ANIMS:
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        rig.animation_data.action = act
        frames = int(round(seconds * FPS))
        step = 1
        # frame 0 is keyed again at the end: the very first insert on a new
        # action picks up the previous clip's last pose (a one-frame pop).
        keys = list(range(0, frames, step)) + [frames, 0]
        for f in keys:
            apply_pose(rig, fn(2 * math.pi * f / frames))
            for pb in rig.pose.bones:
                pb.keyframe_insert("rotation_euler", frame=f)
                pb.keyframe_insert("location", frame=f)
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, act)
        rig.animation_data.action = None


def export(out_path=None):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path or OUT_PATH,
        export_format="GLB",
        export_yup=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_frame_step=1,
        export_image_format="NONE",
        export_def_bones=False,
        export_apply=False,
    )
    print("exported", out_path or OUT_PATH)


def _print_reach(rig):
    """Where the left hand closes on the item in each pick-up clip
    (character space: x right, forward, up), for scripts/raid/loot.gd."""
    for name, t in raid_anims.REACH.items():
        act = bpy.data.actions.get(name)
        if not act:
            continue
        rig.animation_data.action = act
        f0, f1 = act.frame_range
        bpy.context.scene.frame_set(int(round(f0 + (f1 - f0) * t)))
        bpy.context.view_layer.update()
        for side in ("L", "R"):
            pb = rig.pose.bones[f"hand.{side}"]
            tip = rig.matrix_world @ ((pb.head + pb.tail) * 0.5)
            print(f"REACH {name} {side}: x {tip.x:.3f} fwd {-tip.y:.3f} up {tip.z:.3f}")


def main(build=None, atlas_path=None, out_path=None, name="hero"):
    """Builds a character on the shared skeleton and animation set.
    Other characters (tools/hero/build_gangster.py) pass their own build
    function, atlas and output path; bone names and actions stay identical,
    so the game's aim/reload arm code works on every body."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    (build or build_body)()
    objs = make_mesh(atlas_path, name)
    body = objs[0]
    rig = make_armature(name)
    for o in objs:
        o.parent = rig
        mod = o.modifiers.new("rig", "ARMATURE")
        mod.object = rig
    make_actions(rig)
    _print_reach(rig)
    export(out_path)
    if "--render" in ARGS:
        import render_sheet
        render_sheet.render(rig, body, ARGS[ARGS.index("--render") + 1])
    if "--anims" in ARGS:
        import render_sheet
        if "--render" not in ARGS:
            render_sheet.render(rig, body, ARGS[ARGS.index("--anims") + 1] + "/sheet")
        render_sheet.render_anims(rig, ARGS[ARGS.index("--anims") + 1])


if __name__ == "__main__":
    main()
