"""Builds a Harbor neighbourhood NPC in Blender from code and exports
models/npc/<name>/<name>.glb.

Each NPC has its own mesh and atlas on the hero's skeleton and animation set
(bone names, rest pose and actions come from tools/hero/build_hero.py), like
the gangster, so every shared animation drives them unchanged. Colours and
face settings live in npc_specs.py; the atlas is painted by make_npc_atlas.py.

Run with Blender's Python (the `bpy` module or `blender -b -P`):
    python3 make_npc_atlas.py <name> <repo>/models/npc/<name>/<name>_atlas.png
    python build_npc.py <repo_root> <name> [--render <out_dir>]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "hero"))
from npc_specs import NPCS  # noqa: E402
import palette  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
NAME = ARGV[1]
SPEC = NPCS[NAME]
palette.use_swatches(SPEC["swatches"])
import build_hero as bh  # noqa: E402
from build_hero import BONE_POS, box, loft, ribbon  # noqa: E402
from mathutils import Vector  # noqa: E402
from palette import tile_rect, HEAD_Z0, HEAD_Z1  # noqa: E402

OUT_DIR = os.path.join(bh.ROOT, "models", "npc", NAME)
ATLAS_PATH = os.path.join(OUT_DIR, f"{NAME}_atlas.png")
OUT_PATH = os.path.join(OUT_DIR, f"{NAME}.glb")

WAIST = {"hips": 0.5, "spine": 0.5}
RIBS = {"spine": 0.5, "chest": 0.5}
L, R = 1, -1

# ------------------------------------------------------------------ the kit
# Torso profile entries: (z, half-width, half-depth, forward offset, swatch of
# the band above this ring). The character faces -Y; the front surface sits
# at y = offset - depth.
PROFILE = []


def _ring_at(z):
    prof = PROFILE
    for a, b in zip(prof, prof[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(a[i] + (b[i] - a[i]) * t for i in range(1, 4))
    a = prof[0] if z < prof[0][0] else prof[-1]
    return a[1:4]


def front_y(z):
    hw, hd, c = _ring_at(z)
    return c - hd


def back_y(z):
    hw, hd, c = _ring_at(z)
    return c + hd


def side_x(z):
    return _ring_at(z)[0]


def hem_rings(t, hw, hd, cy, thick, up_t):
    """Two rings that turn an open edge into cloth with thickness: an inner
    ring up inside the garment (the lining) and one at the edge (the lip).
    Put them before the edge ring of a loft that runs away from the edge;
    the winding then makes the lip face down and the lining face inward."""
    return [(t + up_t, hw - thick, hd - thick, 0, cy), (t, hw - thick, hd - thick, 0, cy)]


def torso(prof, sides=10, top_cap=None, bottom_cap=None, hem=None, hem_thick=0.012, hem_up=0.10):
    """Hips / spine / chest lofts from one profile that must contain z = 1.0
    and z = 1.2 (the bone seams), blended across the seams. hem=<swatch>
    leaves the bottom open with a turned hem and a lining of that swatch, so
    a jacket or jersey hangs over what's under it like real cloth."""
    PROFILE[:] = prof
    zs = [p[0] for p in prof]
    i1, i2 = zs.index(1.0), zs.index(1.2)
    for bone, part, z0, z1, rw in (
        ("hips", prof[:i1 + 1], prof[0][0], 1.0, {i1: WAIST}),
        ("spine", prof[i1:i2 + 1], 1.0, 1.2, {0: WAIST, i2 - i1: RIBS}),
        ("chest", prof[i2:], 1.2, prof[-1][0], {0: RIBS}),
    ):
        if len(part) < 2:
            continue
        rings = [((p[0] - z0) / (z1 - z0), p[1], p[2], 0, p[3]) for p in part]
        bands = [p[4] for p in part[:-1]]
        caps = {}
        if bone == "hips" and hem:
            p = part[0]
            rings = hem_rings(0.0, p[1], p[2], p[3], hem_thick, hem_up / (z1 - z0)) + rings
            bands = [hem, hem] + bands
            rw = {i + 2: v for i, v in rw.items()}
        elif bone == "hips" and bottom_cap:
            caps["cap0"] = bottom_cap
        if bone == "chest" and top_cap:
            caps["cap1"] = top_cap
        loft(bone, (0, 0, z0), (0, 0, z1), rings, sides=sides, bands=bands, ring_weights=rw, **caps)


def skirt(rings, bands, sides=12, cap0=None, follow=0.6, lining=None, thick=0.012, up=0.14, step=0.06):
    """A coat skirt or dress hanging from the hips: rings (z, hw, hd, cy) from
    the hem up, bands one swatch per interval.

    Every vertex is weighted smoothly between the hips and both thighs: the
    lower it hangs the more it follows the legs, and a vertex on the left
    follows the left thigh more (the centre front/back half and half). So the
    cloth stretches between the legs in a stride instead of tearing, and the
    rings are subdivided so the bend is gradual.
    lining=<swatch> leaves the hem open, turned under, with a darker lining
    inside, so it reads as a separate layer of cloth over the legs."""
    # subdivide so no interval is taller than `step`
    fine, fband = [], []
    for (a, b), sw in zip(zip(rings, rings[1:]), bands):
        n = max(1, math.ceil((b[0] - a[0]) / step))
        for i in range(n):
            t = i / n
            fine.append(tuple(a[k] + (b[k] - a[k]) * t for k in range(4)))
            fband.append(sw)
    fine.append(rings[-1])
    z0, z1 = fine[0][0], fine[-1][0]
    hip_z = 0.92

    full = [((z - z0) / (z1 - z0), hw, hd, 0, cy) for z, hw, hd, cy in fine]
    if lining:
        # the lining follows the taper of the cloth above the hem, so its top
        # edge never pokes out through a narrowing coat
        zt = min(z1, z0 + up)
        a = max(i for i, r in enumerate(fine) if r[0] <= zt)
        b = min(a + 1, len(fine) - 1)
        t = 0.0 if a == b else (zt - fine[a][0]) / (fine[b][0] - fine[a][0])
        top = [fine[a][k] + (fine[b][k] - fine[a][k]) * t for k in range(4)]
        full = [((zt - z0) / (z1 - z0), top[1] - thick, top[2] - thick, 0, top[3]),
                (0.0, fine[0][1] - thick, fine[0][2] - thick, 0, fine[0][3])] + full
        fband = [lining, lining] + fband
    zs = [z0 + r[0] * (z1 - z0) for r in full]

    def w(phi, ri):
        z = zs[ri]
        # ramps up from the hip joint and fully follows from mid-thigh down
        k = follow * min(1.0, max(0.0, (hip_z - z) / (hip_z - max(z0, 0.74))))
        if k <= 0.02:
            return None
        # each side of the cloth follows its own leg; the vertices nearest the
        # centre line still lean clearly to their side, so the forward knee
        # pushes its half of the skirt ahead instead of poking through it
        s = math.sin(phi)
        wl = 0.5 + 0.5 * math.copysign(min(1.0, abs(s) * 3.2), s)
        return {"hips": 1 - k, "thigh.L": k * wl, "thigh.R": k * (1 - wl)}
    # half-step phase: no vertex sits exactly on the front/back centre line
    loft("hips", (0, 0, z0), (0, 0, z1), full, sides=sides, bands=fband, wfun=w,
         cap0=None if lining else cap0, phase=math.pi / sides)


def plate(bone, pts, widths, swatch, thick=0.005, side=Vector((1, 0, 0)), normal=Vector((0, -1, 0))):
    """A flat strip lying on the body (lapels, straps, apron)."""
    pts = [Vector(p) for p in pts]
    sides_ = []
    for i in range(len(pts)):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        sides_.append(normal.cross(d).normalized() if side is None else side)
    ribbon(bone, pts, widths, [thick] * len(pts), sides_, [normal] * len(pts), tile_rect(swatch))


def sash(x_top, z_top, x_bot, z_bot, width, swatch, steps=6, lift=0.008, back=True):
    """A strap across the body (bag strap, apron neck strap), front and back."""
    for face, fy, nrm in (("front", front_y, Vector((0, -1, 0))), ("back", back_y, Vector((0, 1, 0)))):
        if face == "back" and not back:
            continue
        pts = []
        for i in range(steps + 1):
            t = i / steps
            z = z_top + (z_bot - z_top) * t
            x = x_top + (x_bot - x_top) * t
            y = fy(z) + (-lift if face == "front" else lift)
            pts.append((x, y, z))
        plate("chest", pts, [width] * len(pts), swatch, side=None, normal=nrm)


HERO_HEAD = [
    (1.545, 0.022, 0.022, -0.066), (1.556, 0.040, 0.050, -0.050), (1.574, 0.071, 0.080, -0.020),
    (1.60, 0.077, 0.090, -0.006), (1.635, 0.083, 0.098, 0.0), (1.665, 0.080, 0.100, 0.0),
    (1.69, 0.081, 0.104, -0.003), (1.72, 0.077, 0.097, 0.0), (1.755, 0.060, 0.080, 0.002),
    (1.775, 0.030, 0.040, 0.004),
]


def head(wx=1.0, jaw=1.0, chin=1.0, depth=1.0, nose=1.0, ears=1.0, cap1="hair", cap0="skin_shadow"):
    """The hero's head shape, reshaped: wx = overall width, jaw = width of the
    lower face, chin = how wide/round the chin is."""
    hz = lambda z: (z - HEAD_Z0) / (HEAD_Z1 - HEAD_Z0)  # noqa: E731
    rings = []
    for i, (z, rx, ry, cy) in enumerate(HERO_HEAD):
        k = wx * (jaw if i in (1, 2, 3) else 1.0) * (chin if i in (0, 1) else 1.0)
        rings.append((hz(z), rx * k, ry * depth, 0, cy))
    loft("head", (0, 0, HEAD_Z0), (0, 0, HEAD_Z1), rings, sides=12,
         uv=bh.atlas_rect(0, 128, 256, 0), cap1=cap1, cap0=cap0)
    for s in (1, -1):
        box("head", (0.081 * wx * s, 0.005, 1.635), (0.081 * wx * s, 0.005, 1.685),
            [(0, 0.012 * ears, 0.018 * ears), (1, 0.012 * ears, 0.022 * ears)],
            ["skin_shadow"], "skin_shadow", "skin_shadow")
    box("head", (0, -0.100 * depth, 1.641), (0, -0.098 * depth, 1.675),
        [(0, 0.014 * nose, 0.014 * nose, 0, -0.016 * nose), (1, 0.008 * nose, 0.006, 0, -0.002)],
        ["skin"], "skin_shadow", "skin")


def neck(r=0.060, sw="skin_shadow", z0=1.43):
    loft("neck", (0, 0.005, z0), (0, 0.005, 1.56), [(0, r * 1.07, r), (1, r * 0.93, r * 0.93)],
         sides=8, bands=[sw])


def hand(side, sw="skin", k=1.0, wrist_sw=None):
    s = 1 if side == "L" else -1
    _, wr = BONE_POS[f"forearm.{side}"]
    _, hn = BONE_POS[f"hand.{side}"]
    el = BONE_POS[f"forearm.{side}"][0]
    loft(f"forearm.{side}", el + (wr - el) * 0.86, wr + (wr - el) * 0.02,
         [(0, 0.032 * k, 0.034 * k), (1, 0.030 * k, 0.032 * k)], sides=6, bands=[wrist_sw or sw])
    pe = wr + Vector((0, -0.004, -0.065 * k))
    box(f"hand.{side}", wr + Vector((0, 0, 0.01)), pe, [(0.0, 0.024 * k, 0.046 * k), (1.0, 0.029 * k, 0.055 * k)],
        [sw], None, None)
    box(f"hand.{side}", pe, hn + Vector((-0.014 * s, -0.014, 0.006)), [(0.0, 0.026 * k, 0.054 * k),
                                                                       (1.0, 0.019 * k, 0.045 * k)],
        [sw], sw, "skin_shadow")
    tb = wr + Vector((-0.014 * s, -0.036 * k, -0.018))
    loft(f"hand.{side}", tb, tb + Vector((-0.012 * s, -0.014, -0.050 * k)),
         [(0, 0.015 * k, 0.015 * k), (1, 0.011 * k, 0.011 * k)], sides=4, bands=[sw], cap1="skin_shadow")


def arm(side, upper, fore, r=1.0, rf=None, plug=None, cap0=None, cuff=None, hand_k=1.0, hand_sw="skin",
        short=None, lining=None):
    """upper: 5 swatches shoulder->elbow. fore: 3 swatches elbow->wrist
    (the last one is the cuff band). rf scales the forearm (bare arms are
    thinner than sleeves)."""
    rf = rf or r
    sh, el = BONE_POS[f"upper_arm.{side}"]
    _, wr = BONE_POS[f"forearm.{side}"]
    rings = [
        (0.0, 0.072 * r, 0.076 * r), (0.12, 0.084 * r, 0.086 * r), (0.30, 0.080 * r, 0.082 * r),
        (0.55, 0.078 * r, 0.084 * r, 0, 0.004), (0.85, 0.068 * r, 0.070 * r), (1.0, 0.066 * r, 0.068 * r),
    ]
    bands = list(upper)
    if short:
        # short sleeve: open, turned-in edge at `short`, the bare arm inside
        rings = [rg for rg in rings if rg[0] < short] + [(short, 0.080 * r, 0.084 * r)]
        bands = bands[:len(rings) - 1]
        ri = 0.080 * r - 0.012
        rings += [(short, ri, ri), (short - 0.2, ri, ri)]
        bands += [bands[-1], lining or bands[-1]]
    loft(f"upper_arm.{side}", sh, el, rings, sides=8, bands=bands, cap0=cap0 or upper[0])
    cu = cuff if cuff is not None else 0.064 * rf
    loft(f"forearm.{side}", el + (el - wr) * 0.06, wr, [
        (0.0, 0.068 * rf, 0.070 * rf), (0.25, 0.073 * rf, 0.076 * rf, 0, -0.004), (0.80, 0.058 * rf, 0.060 * rf),
        (0.80, cu, cu * 1.03), (0.90, cu, cu * 1.03), (0.90, 0.030, 0.030),
    ], sides=8, bands=[fore[0], fore[1], fore[2], fore[2], fore[2]])
    dn = (wr - el).normalized()
    p = plug or fore[0]
    loft(f"forearm.{side}", el - dn * 0.055, el + dn * 0.05, [
        (0.0, 0.052 * rf, 0.054 * rf), (0.45, 0.068 * rf, 0.070 * rf), (1.0, 0.066 * rf, 0.068 * rf),
    ], sides=8, bands=[p, p], cap0=p)
    hand(side, hand_sw, hand_k)


def leg(side, thigh, shin, rt=1.0, rs=None, knee=None, hem=None, ring_hem=None, lining=None):
    """thigh: 4 swatches hip->knee; shin: 5 swatches knee->ankle (last = hem).
    lining=<swatch>: the trouser hem is open and turned in (shoe inside)."""
    rs = rs or rt
    hp, kn = BONE_POS[f"thigh.{side}"]
    _, an = BONE_POS[f"shin.{side}"]
    loft(f"thigh.{side}", hp + Vector((0, 0, 0.02)), kn + Vector((0, 0, -0.03)), [
        (0.0, 0.110 * rt, 0.108 * rt), (0.2, 0.114 * rt, 0.112 * rt, 0, 0.004), (0.5, 0.106 * rt, 0.104 * rt, 0, 0.004),
        (0.8, 0.094 * rt, 0.094 * rt), (1.0, 0.088 * rt, 0.090 * rt, 0, 0.006),
    ], sides=8, bands=thigh)
    hr = ring_hem or (0.086 * rs, 0.088 * rs)
    rings = [
        (0.0, 0.088 * rs, 0.092 * rs, 0, 0.008), (0.08, 0.090 * rs, 0.094 * rs, 0, 0.011),
        (0.30, 0.086 * rs, 0.094 * rs, 0, -0.007), (0.60, 0.080 * rs, 0.082 * rs),
        (0.93, hr[0], hr[1]), (1.0, hr[0] * 1.03, hr[1] * 1.03),
    ]
    bands = list(shin)
    if lining:
        # continue past the edge: lip turning in, then lining back up inside
        th = 0.010
        rings += [(1.0, hr[0] * 1.03 - th, hr[1] * 1.03 - th), (0.80, hr[0] * 1.03 - th, hr[1] * 1.03 - th)]
        bands += [shin[-1], lining]
    loft(f"shin.{side}", kn + Vector((0, 0, 0.03)), an + Vector((0, 0, -0.025)), rings,
         sides=8, bands=bands, cap1=None if lining else (hem or shin[-1]))
    k = knee or shin[0]
    loft(f"shin.{side}", kn + Vector((0, 0, 0.06)), kn + Vector((0, 0, -0.05)), [
        (0.0, 0.070 * rs, 0.070 * rs), (0.45, 0.090 * rs, 0.094 * rs, 0, 0.004), (1.0, 0.084 * rs, 0.088 * rs),
    ], sides=8, bands=[k, k], cap0=k)


def shoe(side, upper, sole, k=1.0, h=1.0):
    x = BONE_POS[f"shin.{side}"][1].x
    box(f"foot.{side}", (x, 0, 0.0), (x, 0, 0.115 * h), [
        (0.00, 0.060 * k, 0.150 * k, 0, -0.054), (0.28, 0.063 * k, 0.153 * k, 0, -0.054),
        (0.28, 0.058 * k, 0.146 * k, 0, -0.052), (0.55, 0.059 * k, 0.138 * k, 0, -0.048),
        (0.80, 0.055 * k, 0.100 * k, 0, -0.020), (1.00, 0.050 * k, 0.075 * k, 0, 0.002),
    ], [sole, upper, upper, upper, upper], sole, upper)


def flat_shoe(side, upper, k=1.0):
    """A low lady's shoe: slim, with a small block heel."""
    x = BONE_POS[f"shin.{side}"][1].x
    box(f"foot.{side}", (x, 0, 0.0), (x, 0, 0.085), [
        (0.00, 0.050 * k, 0.130 * k, 0, -0.050), (0.30, 0.052 * k, 0.132 * k, 0, -0.050),
        (0.70, 0.050 * k, 0.110 * k, 0, -0.030), (1.00, 0.044 * k, 0.070 * k, 0, 0.004),
    ], [upper, "stocking", "stocking"], upper, "stocking")
    box(f"foot.{side}", (x, 0.05, 0.0), (x, 0.05, 0.03), [(0, 0.030, 0.026), (1, 0.030, 0.026)],
        [upper], upper, upper)


def flipflop(side, strap, sole):
    x = BONE_POS[f"shin.{side}"][1].x
    # bare foot
    box(f"foot.{side}", (x, 0, 0.018), (x, 0, 0.095), [
        (0.00, 0.045, 0.120, 0, -0.050), (0.35, 0.046, 0.118, 0, -0.046),
        (0.75, 0.040, 0.080, 0, -0.016), (1.00, 0.036, 0.050, 0, 0.004),
    ], ["skin", "skin", "skin"], "skin_shadow", "skin")
    # thin rubber sole, longer and wider than the foot
    box(f"foot.{side}", (x, 0, 0.0), (x, 0, 0.018), [(0, 0.052, 0.135, 0, -0.054), (1, 0.052, 0.135, 0, -0.054)],
        [sole], sole, strap)
    # the Y strap from between the toes to both sides of the foot
    for sx in (1, -1):
        plate(f"foot.{side}", [(x, -0.14, 0.030), (x + sx * 0.040, -0.08, 0.050)], [0.010, 0.010], strap,
              thick=0.006, side=None, normal=Vector((0, 0, 1)))


def hair_dome(rings, bottom_front_lift, sides=16, bumps=0.0, sw="hair", cy=0.006):
    """A puffy hairdo shell over the skull. rings: (z, rx, ry) from the bottom
    up; the bottom rings are raised at the front so the face stays clear."""
    z0, z1 = rings[0][0], rings[-1][0]

    def zf(phi, ri):
        front = max(0.0, -math.cos(phi)) ** 1.5
        return bottom_front_lift[ri] * front if ri < len(bottom_front_lift) else 0.0

    def rf(phi, ri):
        if not bumps or ri in (0, len(rings) - 1):
            return 1.0
        return 1.0 + bumps * (1 if (round(phi * sides / (2 * math.pi)) + ri) % 2 else -1)
    loft("head", (0, cy, z0), (0, cy, z1), [((z - z0) / (z1 - z0), rx, ry) for z, rx, ry in rings],
         sides=sides, bands=[sw] * (len(rings) - 1), cap1=sw, cap0=sw, zfun=zf, rfun=rf)


def ball(bone, c, rx, ry, rz, sw, sides=8):
    c = Vector(c)
    loft(bone, c + Vector((0, 0, -rz)), c + Vector((0, 0, rz)), [
        (0.0, rx * 0.30, ry * 0.30), (0.2, rx * 0.85, ry * 0.85), (0.5, rx, ry), (0.8, rx * 0.85, ry * 0.85),
        (1.0, rx * 0.30, ry * 0.30)], sides=sides, bands=[sw] * 4, cap0=sw, cap1=sw)


def cube(bone, c, hx, hy, hz, sw, top=None, bottom=None):
    c = Vector(c)
    box(bone, c + Vector((0, 0, -hz)), c + Vector((0, 0, hz)), [(0, hx, hy), (1, hx, hy)], [sw],
        bottom or sw, top or sw)


def buttons(zs, x=0.0, sw="button", bone_for=None, r=0.009):
    for z in zs:
        y = front_y(z) - 0.002
        bone = bone_for(z) if bone_for else ("chest" if z >= 1.2 else "spine" if z >= 1.0 else "hips")
        box(bone, (x, y, z), (x, y - 0.010, z), [(0, r, r), (1, r, r)], [sw], sw, sw)


# ------------------------------------------------------------- the five NPCs
def build_tanaka():
    """Thin, slightly hunched old fisherman: faded oilskin raincoat to mid
    thigh with patched elbows, navy trousers tucked into black rubber boots,
    a khaki bucket hat, and a styrofoam cooler on a strap."""
    head(wx=0.96, jaw=0.94, chin=1.1, nose=0.9, cap1="hair")
    neck(0.054)
    # bucket hat: soft crown and a downturned brim all round
    loft("head", (0, -0.004, 1.716), (0, -0.004, 1.732), [
        (0, 0.098, 0.114), (0, 0.162, 0.176), (1, 0.162, 0.176), (1, 0.098, 0.114),
    ], sides=12, bands=["hat_dark", "hat", "hat_dark"],
        zfun=lambda phi, ri: -0.040 if ri in (1, 2) else 0.0)
    loft("head", (0, -0.002, 1.718), (0, 0.000, 1.835), [
        (0.0, 0.101, 0.117), (0.15, 0.101, 0.117), (0.75, 0.096, 0.111), (1.0, 0.086, 0.100),
    ], sides=12, bands=["hat_dark", "hat", "hat"], cap1="hat")
    # coat body: narrow old frame, upturned collar
    torso([
        (0.84, 0.175, 0.128, -0.004, "coat"), (1.0, 0.180, 0.132, -0.004, "coat"),
        (1.2, 0.188, 0.138, 0.000, "coat"), (1.30, 0.205, 0.140, 0.000, "coat"),
        (1.38, 0.228, 0.134, 0.006, "coat"), (1.43, 0.205, 0.116, 0.010, "coat_light"),
        (1.46, 0.140, 0.100, 0.012, "coat_light"), (1.48, 0.090, 0.080, 0.012, "coat_light"),
    ], top_cap="coat_light")
    skirt([(0.52, 0.240, 0.182, -0.004), (0.70, 0.226, 0.164, -0.004), (0.86, 0.206, 0.148, -0.004),
           (0.97, 0.186, 0.138, -0.004)],
          ["coat", "coat", "coat"], follow=0.95, lining="lining")
    loft("chest", (0, 0.010, 1.43), (0, 0.010, 1.52), [
        (0.0, 0.098, 0.092), (0.65, 0.096, 0.092), (1.0, 0.104, 0.098), (1.0, 0.070, 0.066),
    ], sides=8, bands=["coat_dark", "coat_dark", "shirt"])
    # front placket and dark toggle buttons
    plate("chest", [(0, front_y(z) - 0.004, z) for z in (1.43, 1.30, 1.20)], [0.026] * 3, "coat_dark")
    plate("spine", [(0, front_y(z) - 0.004, z) for z in (1.2, 1.0)], [0.026] * 2, "coat_dark")
    plate("hips", [(0, -0.142, 1.0), (0, -0.155, 0.86), (0, -0.167, 0.70), (0, -0.189, 0.525)], [0.026] * 4,
          "coat_dark")
    buttons([1.38, 1.26, 1.12, 0.98], sw="button")
    # flap pockets on the hips
    for s in (L, R):
        box("hips", (0.105 * s, -0.152, 0.86), (0.105 * s, -0.156, 0.82),
            [(0, 0.042, 0.007), (1, 0.042, 0.007)], ["coat_dark"], "coat_dark", "coat_dark")
    for side in ("L", "R"):
        arm(side, ["coat", "coat", "coat", "coat", "patch"], ["patch", "coat", "coat_dark"],
            r=0.94, plug="patch", hand_k=0.95)
        # trousers into tall rubber boots
        leg(side, ["trousers"] * 4, ["boot", "boot", "boot", "boot", "boot"], rt=0.84, rs=0.98,
            ring_hem=(0.070, 0.090))
        shoe(side, "boot", "boot", k=1.0)
        kn, _ = BONE_POS[f"shin.{side}"]
        # boot top cuff, a bit wider, below the knee
        loft(f"shin.{side}", kn + Vector((0, 0, -0.10)), kn + Vector((0, 0, -0.06)),
             [(0, 0.095, 0.098), (1, 0.095, 0.098)], sides=8, bands=["boot"], cap1="boot")
    # cooler on a strap: strap over the right shoulder to the left hip
    sash(-0.15, 1.45, 0.17, 1.02, 0.020, "strap")
    cube("hips", (0.235, 0.03, 0.90), 0.055, 0.110, 0.080, "cooler", top="cooler")
    cube("hips", (0.236, 0.03, 0.985), 0.060, 0.115, 0.010, "cooler")      # lid


def build_celeste():
    """Short, heavyset lady: auburn set curls, navy floral dress to below the
    knee, open oatmeal cardigan, support stockings, low brown shoes, a
    chimarrao gourd in her left hand."""
    head(wx=1.05, jaw=1.06, chin=1.25, depth=0.98, nose=1.05, cap1="hair")
    neck(0.060)
    hair_dome([(1.615, 0.090, 0.104), (1.640, 0.106, 0.120), (1.680, 0.114, 0.128), (1.725, 0.112, 0.128),
               (1.770, 0.094, 0.112), (1.805, 0.052, 0.066)], [0.082, 0.064, 0.030], sides=16, bumps=0.07,
              cy=0.012)
    # earrings
    for s in (L, R):
        ball("head", (0.084 * s, -0.004, 1.622), 0.008, 0.008, 0.008, "silver", sides=6)
    # body: round shoulders, full bust, wide hips under the cardigan
    torso([
        (0.84, 0.235, 0.165, 0.000, "cardigan_dark"), (1.0, 0.230, 0.170, -0.006, "cardigan"),
        (1.10, 0.226, 0.172, -0.014, "cardigan"),
        (1.2, 0.228, 0.168, -0.020, "cardigan"), (1.29, 0.240, 0.174, -0.032, "cardigan"),
        (1.36, 0.238, 0.150, -0.018, "cardigan"), (1.42, 0.212, 0.120, 0.000, "cardigan"),
        (1.46, 0.140, 0.096, 0.006, "cardigan"), (1.48, 0.090, 0.080, 0.008, "cardigan"),
    ], top_cap="cardigan", hem="cardigan_dark")
    # dress skirt from under the cardigan to just below the knee
    skirt([(0.42, 0.262, 0.206, 0.000), (0.62, 0.250, 0.190, 0.000), (0.86, 0.232, 0.166, 0.000)],
          ["dress", "dress"], follow=0.95, lining="dress_dark")
    # the dress shows down the open front of the cardigan
    zs = [1.44, 1.40, 1.34, 1.28, 1.20]
    plate("chest", [(0, front_y(z) - 0.004, z) for z in zs], [0.060, 0.074, 0.084, 0.084, 0.080], "dress")
    zs2 = [1.20, 1.10, 1.0]
    plate("spine", [(0, front_y(z) - 0.004, z) for z in zs2], [0.080, 0.084, 0.090], "dress")
    plate("hips", [(0, front_y(z) - 0.004, z) for z in (1.0, 0.92, 0.86)], [0.090, 0.096, 0.100], "dress")
    # the cardigan's open front edges: thick knit bands lying over the dress
    for s_ in (L, R):
        for bone, zs_ in (("chest", (1.44, 1.38, 1.30, 1.20)), ("spine", (1.2, 1.1, 1.0)),
                          ("hips", (1.0, 0.92, 0.845))):
            plate(bone, [(s_ * 0.066, front_y(z) - 0.008, z) for z in zs_], [0.016] * len(zs_), "cardigan",
                  thick=0.010, side=None)
    # cardigan buttons along its right front edge
    buttons([1.30, 1.18, 1.06, 0.94], x=0.074, sw="button")
    for side in ("L", "R"):
        arm(side, ["cardigan", "cardigan", "cardigan", "cardigan", "cardigan"],
            ["cardigan", "cardigan", "cardigan_dark"], r=1.04, hand_k=0.90)
        leg(side, ["stocking"] * 4, ["stocking"] * 5, rt=0.96, rs=0.92)
        flat_shoe(side, "shoe")
    # chimarrao: gourd (cuia) held in the left hand, silver bomba sticking out
    _, hn = BONE_POS["hand.L"]
    g = hn + Vector((-0.005, -0.050, 0.020))
    loft("hand.L", g + Vector((0, 0, -0.045)), g + Vector((0, 0, 0.040)), [
        (0.0, 0.010, 0.010), (0.15, 0.036, 0.036), (0.55, 0.044, 0.044), (0.88, 0.036, 0.036),
        (1.0, 0.033, 0.033)], sides=8, bands=["gourd", "gourd", "gourd", "silver"], cap0="gourd", cap1="mate")
    box("hand.L", g + Vector((0.008, 0.004, 0.02)), g + Vector((0.020, 0.010, 0.11)),
        [(0, 0.004, 0.004), (1, 0.004, 0.004)], ["silver"], "silver", "silver")


def build_biel():
    """Skinny 15-year-old: oversized red football jersey with white trim,
    long black basketball shorts, green flip-flops, orange delivery bag on a
    strap across his chest, a thin fake-gold chain."""
    head(wx=0.95, jaw=0.92, chin=1.0, depth=0.97, nose=1.05, ears=1.1, cap1="hair")
    neck(0.050)
    loft("neck", (0, 0.004, 1.470), (0, 0.004, 1.478), [(0, 0.056, 0.054, 0, -0.004), (1, 0.054, 0.052, 0, -0.004)],
         sides=8, bands=["chain"])
    # baggy jersey: hangs straight off narrow shoulders, past the waistband
    torso([
        (0.76, 0.210, 0.150, 0.000, "jersey"), (1.0, 0.192, 0.140, 0.000, "jersey"),
        (1.2, 0.188, 0.134, 0.000, "jersey"), (1.32, 0.200, 0.128, 0.000, "jersey_light"),
        (1.40, 0.216, 0.118, 0.006, "jersey_light"), (1.445, 0.180, 0.104, 0.008, "jersey_light"),
        (1.47, 0.090, 0.074, 0.008, "jersey_trim"),
    ], hem="jersey_dark", top_cap="jersey_trim")
    # v-neck collar
    plate("chest", [(0, front_y(z) - 0.003, z) for z in (1.465, 1.44, 1.41)], [0.050, 0.030, 0.006],
          "jersey_trim")
    plate("chest", [(0, front_y(z) - 0.002, z) for z in (1.462, 1.442, 1.418)], [0.036, 0.020, 0.003], "skin",
          thick=0.006)
    # wide short sleeves, then bare skinny arms
    for side in ("L", "R"):
        arm(side, ["jersey_light", "jersey", "jersey", "jersey_trim"], ["skin", "skin", "skin"],
            r=1.02, rf=0.78, cuff=0.044, plug="skin", hand_k=0.92, short=0.62, lining="jersey_dark")
        sh, el = BONE_POS[f"upper_arm.{side}"]
        # bare upper arm under the loose sleeve
        loft(f"upper_arm.{side}", sh + (el - sh) * 0.3, el, [(0, 0.054, 0.056), (1, 0.050, 0.052)],
             sides=8, bands=["skin"])
        # shorts to below the knee, skinny shins
        leg(side, ["shorts", "shorts", "shorts", "shorts"], ["skin", "skin", "skin", "skin", "skin"],
            rt=0.90, rs=0.74, knee="shorts", ring_hem=(0.050, 0.052))
        kn, _ = BONE_POS[f"shin.{side}"]
        # shorts leg: open, wide hem over the bare shin (lining turned in)
        loft(f"shin.{side}", kn + Vector((0, 0, 0.03)), kn + Vector((0, 0, -0.09)),
             [(0, 0.100, 0.104), (0.75, 0.100, 0.104), (1, 0.100, 0.104), (1, 0.088, 0.092),
              (0.6, 0.088, 0.092)], sides=8, bands=["shorts", "shorts_trim", "shorts_trim", "shorts_dark"])
        flipflop(side, "flipflop", "sole")
    # delivery bag strap: left shoulder to right hip, the bag on his right hip
    sash(0.15, 1.45, -0.16, 1.00, 0.022, "strap")
    cube("hips", (-0.215, -0.010, 0.88), 0.050, 0.150, 0.110, "bag", top="bag_dark", bottom="bag_dark")
    cube("hips", (-0.268, -0.010, 0.90), 0.004, 0.110, 0.060, "bag_dark")       # front pocket


def build_rita():
    """Bar owner in her 40s: hair pulled back into a bun, hoop earrings,
    charcoal tank top, oxblood canvas bar apron, dark jeans, black work
    sneakers, tattooed forearms, a striped bar towel over her left shoulder."""
    head(wx=0.95, jaw=0.88, chin=0.85, depth=0.97, nose=0.85, ears=0.95, cap1="hair")
    neck(0.052, sw="skin")
    ball("head", (0, 0.078, 1.745), 0.040, 0.036, 0.036, "hair")                # the bun
    hair_dome([(1.655, 0.085, 0.104), (1.700, 0.088, 0.108), (1.745, 0.076, 0.096), (1.778, 0.040, 0.052)],
              [0.066, 0.022], sides=12, cy=0.006)
    for s in (L, R):                                                           # hoop earrings
        c = Vector((0.087 * s, -0.004, 1.604))
        loft("head", c - Vector((0.002 * s, 0, 0)), c + Vector((0.002 * s, 0, 0)),
             [(0, 0.016, 0.016), (0, 0.020, 0.020), (1, 0.020, 0.020), (1, 0.016, 0.016), (0, 0.016, 0.016)],
             sides=8, bands=["gold"] * 4)
    # body: narrow waist, bust, hips; the tank top stops at the collarbones
    torso([
        (0.80, 0.180, 0.124, 0.000, "denim"), (0.92, 0.196, 0.136, 0.000, "denim"),
        (1.0, 0.190, 0.134, 0.000, "tank"), (1.10, 0.172, 0.124, -0.004, "tank"),
        (1.2, 0.178, 0.126, -0.010, "tank"), (1.28, 0.196, 0.146, -0.024, "tank"),
        (1.34, 0.206, 0.140, -0.016, "tank"), (1.39, 0.214, 0.122, 0.000, "skin"),
        (1.44, 0.190, 0.106, 0.004, "skin"), (1.47, 0.100, 0.080, 0.006, "skin"),
    ], bottom_cap="denim_dark", top_cap="skin")
    # the tank top's hem sits over the jeans' waistband as its own layer
    loft("hips", (0, 0, 0.955), (0, 0, 1.0), [(0.0, 0.190, 0.132), (0.0, 0.200, 0.142), (1.0, 0.196, 0.138)],
         sides=10,
         bands=["tank_dark", "tank"], ring_weights={2: WAIST})
    # tank straps over the shoulders
    for s in (L, R):
        plate("chest", [(s * 0.105, front_y(z) - 0.002, z) for z in (1.39, 1.43, 1.46)], [0.022] * 3, "tank",
              side=Vector((1, 0, 0)))
        plate("chest", [(s * 0.105, back_y(z) + 0.002, z) for z in (1.37, 1.43, 1.46)], [0.022] * 3, "tank",
              normal=Vector((0, 1, 0)))
    # bar apron: neck strap, bib, and a skirt to mid thigh
    sash(0.065, 1.47, 0.07, 1.33, 0.010, "strap", steps=2, back=False)
    sash(-0.065, 1.47, -0.07, 1.33, 0.010, "strap", steps=2, back=False)
    plate("chest", [(0, front_y(z) - 0.006, z) for z in (1.33, 1.27, 1.2)], [0.110, 0.110, 0.104], "apron",
          thick=0.006)
    plate("spine", [(0, front_y(z) - 0.006, z) for z in (1.2, 1.1, 1.0)], [0.104, 0.098, 0.110], "apron",
          thick=0.006)
    plate("hips", [(0, -0.142, 1.0), (0, -0.150, 0.90)], [0.120, 0.150], "apron", thick=0.006)
    # below the hips the apron is cut into two panels (a split bar apron),
    # each riding on its own thigh, so a stride swings them instead of the
    # knee pushing through the cloth
    for s_, th in ((L, "thigh.L"), (R, "thigh.R")):
        x = 0.076 * s_
        plate(th, [(x, -0.150, 0.905), (x, -0.160, 0.76), (x, -0.166, 0.62)], [0.074, 0.078, 0.078], "apron",
              thick=0.006)
        plate(th, [(x, -0.166, 0.79), (x, -0.169, 0.71)], [0.062, 0.062], "apron_dark", thick=0.008)
    loft("spine", (0, 0, 1.02), (0, 0, 1.04), [(0, 0.178, 0.130), (1, 0.178, 0.130)], sides=10,
         bands=["strap"])                                                       # waist tie
    for side in ("L", "R"):
        arm(side, ["skin", "skin", "skin", "skin", "skin"], ["tattoo", "tattoo", "skin"], r=0.84, rf=0.82,
            cuff=0.040, plug="skin", hand_k=0.88)
        leg(side, ["denim"] * 4, ["denim", "denim", "denim", "denim", "denim_dark"], rt=0.98, rs=0.90,
            lining="denim_dark")
        shoe(side, "shoe", "sole", k=0.88, h=0.9)
    # bar towel over the left shoulder, hanging down front and back
    for y0, y1 in ((-0.070, -0.118), (0.070, 0.112)):
        plate("chest", [(0.16, y0, 1.475), (0.165, y1, 1.40), (0.17, y1 * 1.05, 1.28)], [0.040, 0.044, 0.044],
              "towel", thick=0.008, normal=Vector((0, -1 if y0 < 0 else 1, 0)))
    cube("chest", (0.16, 0.0, 1.476), 0.042, 0.072, 0.008, "towel")


def build_valdir():
    """Retired detective in his late 60s: stained tan trench coat to the knee,
    belted, over an old suit, loose plum tie, scuffed brown brogues, a dark
    wood cane in his right hand. Thinning grey hair, stubble, red nose."""
    head(wx=1.0, jaw=1.04, chin=1.15, nose=1.15, ears=1.08, cap1="hair")
    neck(0.062)
    # side tufts of grey hair above the ears
    for s in (L, R):
        cube("head", (0.080 * s, 0.020, 1.690), 0.012, 0.040, 0.026, "hair")
    torso([
        (0.84, 0.212, 0.160, -0.006, "coat"), (1.0, 0.206, 0.160, -0.012, "coat"),
        (1.10, 0.206, 0.164, -0.016, "coat"), (1.2, 0.214, 0.160, -0.016, "coat"),
        (1.30, 0.232, 0.156, -0.012, "coat"), (1.37, 0.252, 0.146, -0.006, "coat"),
        (1.42, 0.240, 0.128, 0.000, "coat_light"), (1.455, 0.170, 0.106, 0.004, "coat_light"),
        (1.48, 0.100, 0.086, 0.006, "coat_light"),
    ], top_cap="coat_light")
    skirt([(0.44, 0.262, 0.210, -0.006), (0.66, 0.240, 0.190, -0.006), (0.86, 0.216, 0.166, -0.006)],
          ["coat", "coat"], follow=0.95, lining="coat_dark")
    # shirt V, loosened tie, wide lapels
    vz = [1.47, 1.42, 1.36, 1.30]
    plate("chest", [(0, front_y(z) - 0.003, z) for z in vz], [0.060, 0.050, 0.030, 0.006], "shirt")
    plate("chest", [(0.006, front_y(z) - 0.008, z) for z in (1.445, 1.40, 1.34, 1.30)],
          [0.014, 0.018, 0.020, 0.010], "tie")
    for s in (L, R):
        lz = [1.47, 1.44, 1.40, 1.34, 1.27]
        lx = [0.064, 0.070, 0.060, 0.040, 0.012]
        lw = [0.030, 0.050, 0.058, 0.040, 0.010]
        plate("chest", [(s * (x + w * 0.5), front_y(z) - 0.006, z) for x, w, z in zip(lx, lw, lz)],
              lw, "coat_dark", thick=0.007, side=None)
    # turned-up collar
    loft("chest", (0, 0.016, 1.44), (0, 0.016, 1.52), [
        (0.0, 0.110, 0.100), (0.7, 0.108, 0.100), (1.0, 0.118, 0.110), (1.0, 0.074, 0.070),
    ], sides=8, bands=["coat_dark", "coat_dark", "coat_dark"])
    # double-breasted buttons and the belt with its buckle
    for x in (0.062, -0.062):
        buttons([1.27, 1.16], x=x, sw="button")
    loft("spine", (0, 0, 1.03), (0, 0, 1.075), [(0, 0.214, 0.168, 0, -0.014), (1, 0.214, 0.168, 0, -0.015)],
         sides=10, bands=["belt"])
    cube("spine", (0.0, front_y(1.05) - 0.010, 1.052), 0.028, 0.006, 0.024, "button")
    plate("spine", [(0.03, front_y(1.04) - 0.012, 1.04), (0.05, front_y(1.0) - 0.012, 0.95)],
          [0.020, 0.020], "belt")                                               # loose belt end
    for side in ("L", "R"):
        arm(side, ["coat_light", "coat", "coat", "coat", "coat"], ["coat", "coat", "coat_dark"], r=1.0)
        leg(side, ["suit"] * 4, ["suit", "suit", "suit", "suit", "suit_dark"], rt=0.98, rs=1.0,
            lining="suit_dark")
        shoe(side, "shoe", "shoe", k=0.96, h=0.85)
    # his cane is a separate prop (models/env/neighbors, part 'cane') held in
    # hand.R in game, so it can rest against the bench when he sits


def build_max():
    """Stocky mechanic in his late 50s: navy one-piece work coveralls with a
    zip front, chest pocket and white name patch, sleeves rolled to the
    elbow over bare forearms, a red shop rag hanging from the back pocket,
    worn brown work boots. Short grey hair, thick grey moustache."""
    head(wx=1.04, jaw=1.08, chin=1.0, depth=1.0, nose=1.1, ears=1.04, cap1="hair")
    neck(0.066)
    # a broad, slightly paunchy frame; coverall collar folded open at the throat
    torso([
        (0.80, 0.204, 0.150, 0.000, "coverall"), (0.92, 0.214, 0.160, -0.004, "coverall"),
        (1.0, 0.212, 0.168, -0.014, "coverall"), (1.10, 0.212, 0.172, -0.022, "coverall"),
        (1.2, 0.216, 0.166, -0.020, "coverall"), (1.30, 0.234, 0.158, -0.012, "coverall"),
        (1.38, 0.254, 0.146, -0.004, "coverall_light"), (1.43, 0.236, 0.126, 0.002, "coverall_light"),
        (1.46, 0.160, 0.104, 0.006, "coverall_light"), (1.48, 0.104, 0.088, 0.008, "coverall_dark"),
    ], top_cap="coverall_dark")
    # open collar points and the bit of neck in the V
    plate("chest", [(0, front_y(z) - 0.003, z) for z in (1.475, 1.45, 1.42)], [0.052, 0.034, 0.006], "skin",
          thick=0.006)
    for s in (L, R):
        lz = [1.48, 1.455, 1.425]
        plate("chest", [(s * 0.050, front_y(z) - 0.007, z) for z in lz], [0.040, 0.044, 0.020], "coverall_dark",
              thick=0.007, side=None)
    # zip placket from the collar to the crotch
    plate("chest", [(0, front_y(z) - 0.005, z) for z in (1.42, 1.30, 1.2)], [0.010] * 3, "zip")
    plate("spine", [(0, front_y(z) - 0.005, z) for z in (1.2, 1.0)], [0.010] * 2, "zip")
    plate("hips", [(0, front_y(z) - 0.005, z) for z in (1.0, 0.90, 0.82)], [0.010] * 3, "zip")
    # chest pocket (his right) and the white name patch (his left)
    box("chest", (-0.090, front_y(1.33) - 0.004, 1.27), (-0.090, front_y(1.33) - 0.004, 1.35),
        [(0, 0.044, 0.006), (1, 0.044, 0.006)], ["coverall_dark"], "coverall_dark", "coverall_dark")
    box("chest", (0.090, front_y(1.33) - 0.005, 1.31), (0.090, front_y(1.33) - 0.005, 1.345),
        [(0, 0.040, 0.004), (1, 0.040, 0.004)], ["patch"], "patch", "patch")
    # waist tab belt of the coverall
    loft("spine", (0, 0, 1.02), (0, 0, 1.05), [(0, 0.216, 0.170, 0, -0.016), (1, 0.216, 0.172, 0, -0.018)],
         sides=10, bands=["coverall_dark"])
    # back pocket on the right buttock with the red rag hanging out
    box("hips", (-0.090, 0.150, 0.86), (-0.090, 0.152, 0.94), [(0, 0.050, 0.006), (1, 0.050, 0.006)],
        ["coverall_dark"], "coverall_dark", "coverall_dark")
    plate("hips", [(-0.092, 0.160, 0.945), (-0.096, 0.168, 0.86), (-0.100, 0.172, 0.78)], [0.050, 0.056, 0.050],
          "rag", thick=0.008, normal=Vector((0, 1, 0)))
    for side in ("L", "R"):
        # sleeves rolled to just above the elbow: a fat rolled cuff, bare forearm
        arm(side, ["coverall_light", "coverall", "coverall", "coverall", "coverall"], ["skin", "skin", "skin"],
            r=1.04, rf=0.98, cuff=0.044, plug="skin", hand_k=1.04, short=0.84, lining="lining")
        sh, el = BONE_POS[f"upper_arm.{side}"]
        loft(f"upper_arm.{side}", sh + (el - sh) * 0.72, sh + (el - sh) * 0.86,
             [(0, 0.088, 0.092), (0.5, 0.094, 0.098), (1, 0.090, 0.094)], sides=8,
             bands=["coverall_dark", "coverall_dark"])
        loft(f"upper_arm.{side}", sh + (el - sh) * 0.35, el, [(0, 0.064, 0.066), (1, 0.060, 0.062)],
             sides=8, bands=["skin"])
        # coverall legs straight down over the boot tops
        leg(side, ["coverall"] * 4, ["coverall", "coverall", "coverall", "coverall", "coverall_dark"],
            rt=1.04, rs=1.02, lining="lining")
        shoe(side, "boot", "sole", k=1.04, h=1.05)


BUILDERS = {"tanaka": build_tanaka, "celeste": build_celeste, "biel": build_biel,
            "rita": build_rita, "valdir": build_valdir, "max": build_max}


# ------------------------------------------------------------------ render
def render(rig, out_dir, scale):
    """Turnaround views for the reference sheet (Cycles, CPU), scaled like
    in game so the line-up shows their real heights."""
    import bpy
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.38, 0.41, 1)
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(55), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    rig.scale = (scale, scale, scale)
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    views = [("front", 0, None, 0), ("three_quarter", -40, None, 0), ("side", -90, None, 0),
             ("back", 180, None, 0), ("walk", -35, "walk", 6), ("face", -20, None, 0)]
    for name, yaw, action, frame in views:
        rig.animation_data.action = bpy.data.actions[action] if action else None
        if not action:
            for pb in rig.pose.bones:
                pb.rotation_euler = (0, 0, 0)
                pb.location = (0, 0, 0)
        sc.frame_set(frame)
        a = math.radians(yaw)
        if name == "face":
            cam.data.ortho_scale = 0.42
            target = Vector((0, 0, 1.68 * scale))
            sc.render.resolution_x, sc.render.resolution_y = 300, 300
        else:
            cam.data.ortho_scale = 2.0
            target = Vector((0, 0, 0.92))
            sc.render.resolution_x, sc.render.resolution_y = 300, 560
        offset = Vector((-math.sin(a) * 6, -math.cos(a) * 6, 0.25))
        cam.location = target + offset
        cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, f"{name}.png")
        bpy.ops.render.render(write_still=True)
    # a strip through the walk cycle, to check the clothes in motion
    act = bpy.data.actions["walk"]
    rig.animation_data.action = act
    f0, f1 = (int(v) for v in act.frame_range)
    cam.data.ortho_scale = 2.0
    sc.render.resolution_x, sc.render.resolution_y = 300, 560
    for i in range(6):
        sc.frame_set(f0 + (f1 - f0) * i // 6)
        a = math.radians(-60 if i % 2 == 0 else -120)
        offset = Vector((-math.sin(a) * 6, -math.cos(a) * 6, 0.25))
        cam.location = Vector((0, 0, 0.92)) + offset
        cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, f"walk_{i}.png")
        bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None
    rig.scale = (1, 1, 1)


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    # build_hero.main() exports and handles --render with the hero's own
    # framing; strip our flag so it doesn't, and render here instead
    rdir = ARGV[ARGV.index("--render") + 1] if "--render" in ARGV else None
    for flag in ("--render", "--anims"):
        if flag in bh.ARGS:
            i = bh.ARGS.index(flag)
            del bh.ARGS[i:i + 2]
    bh.main(BUILDERS[NAME], ATLAS_PATH, OUT_PATH, NAME)
    if rdir:
        import bpy
        render(bpy.data.objects[NAME], rdir, SPEC["scale"])
