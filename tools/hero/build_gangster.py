"""Builds the gangster enemy in Blender from code and exports models/gangster/gangster.glb.

His own mesh and atlas, on the hero's skeleton and animation set (bone names,
rest pose and actions come from build_hero.py), so the game's aim, reload and
walk code drive him unchanged. Heavy-set bruiser in a double-breasted
pinstripe suit with padded shoulders, a long jacket skirt, wide trousers with
turn-ups, spats and a snap-brim fedora modelled into the mesh.

Run with Blender's Python (the `bpy` module or `blender -b -P`):
    python3 make_gangster_atlas.py <repo>/models/gangster/gangster_atlas.png
    python build_gangster.py <repo_root> [--render <out_dir>]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import palette  # noqa: E402

palette.use_swatches(palette.GANGSTER_SWATCHES)
import build_hero as bh  # noqa: E402
from build_hero import BONE_POS, box, loft, ribbon  # noqa: E402
from mathutils import Vector  # noqa: E402
from palette import tile_rect, HEAD_Z0, HEAD_Z1  # noqa: E402

ATLAS_PATH = os.path.join(bh.ROOT, "models", "gangster", "gangster_atlas.png")
OUT_PATH = os.path.join(bh.ROOT, "models", "gangster", "gangster.glb")

WAIST = {"hips": 0.5, "spine": 0.5}
RIBS = {"spine": 0.5, "chest": 0.5}

# Torso profile (z, half-width, half-depth, forward offset). Shared by the
# lofts and by front_y(), which places lapels, tie and buttons on the surface.
SPINE_RINGS = [(1.00, 0.215, 0.165, -0.020), (1.10, 0.226, 0.174, -0.032), (1.20, 0.220, 0.166, -0.020)]
CHEST_RINGS = [(1.20, 0.220, 0.166, -0.020), (1.30, 0.240, 0.162, -0.016), (1.37, 0.272, 0.150, -0.008),
               (1.416, 0.270, 0.130, 0.0), (1.443, 0.200, 0.110, 0.0), (1.47, 0.100, 0.088, 0.0)]


def front_y(z):
    """Y of the jacket's front surface at height z (character faces -Y)."""
    prof = SPINE_RINGS + CHEST_RINGS[1:]
    for (z0, _, d0, c0), (z1, _, d1, c1) in zip(prof, prof[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return (c0 - d0) + ((c1 - d1) - (c0 - d0)) * t
    return prof[-1][3] - prof[-1][2]


def _rings(prof, z0, z1):
    return [((z - z0) / (z1 - z0), hw, hd, 0, c) for z, hw, hd, c in prof]


def plate(bone, pts, widths, swatch, thick=0.005, side=Vector((1, 0, 0)), normal=Vector((0, -1, 0))):
    """A flat strip lying on the front of the body (lapels, tie, shirt front)."""
    pts = [Vector(p) for p in pts]
    sides_ = []
    for i in range(len(pts)):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        sides_.append(normal.cross(d).normalized() if side is None else side)
    ribbon(bone, pts, widths, [thick] * len(pts), sides_, [normal] * len(pts), tile_rect(swatch))


def build_head():
    hz = lambda z: (z - HEAD_Z0) / (HEAD_Z1 - HEAD_Z0)  # noqa: E731
    rings = [
        (hz(1.545), 0.040, 0.030, 0, -0.062),   # broad chin
        (hz(1.556), 0.060, 0.052, 0, -0.050),
        (hz(1.574), 0.083, 0.083, 0, -0.022),   # square, heavy jaw
        (hz(1.60), 0.085, 0.091, 0, -0.006),
        (hz(1.635), 0.084, 0.097, 0, 0.0),
        (hz(1.665), 0.080, 0.100, 0, 0.0),
        (hz(1.69), 0.082, 0.104, 0, -0.004),    # thick brow ridge
        (hz(1.72), 0.077, 0.097, 0, 0.0),
        (hz(1.755), 0.060, 0.080, 0, 0.002),
        (1.0, 0.030, 0.040, 0, 0.004),
    ]
    loft("head", (0, 0, HEAD_Z0), (0, 0, HEAD_Z1), rings, sides=12,
         uv=bh.atlas_rect(0, 128, 256, 0), cap1="hair", cap0="stubble")
    # cauliflower-ish ears and a broad, broken nose
    for s in (1, -1):
        box("head", (0.083 * s, 0.006, 1.632), (0.083 * s, 0.006, 1.684),
            [(0, 0.014, 0.019), (1, 0.014, 0.024)], ["skin_shadow"], "skin_shadow", "skin_shadow")
    box("head", (0.002, -0.101, 1.638), (0, -0.099, 1.676),
        [(0, 0.018, 0.017, 0, -0.018), (1, 0.010, 0.007, 0, -0.002)], ["skin"], "skin_shadow", "skin")
    build_hat()


def build_hat():
    """Snap-brim fedora: brim dips at the front and turns up at the back and
    sides, teardrop crown with a centre crease and an oxblood band."""
    def brim_z(phi, ri):
        if ri in (1, 2):
            c, s = math.cos(phi), math.sin(phi)   # phi = 0 is the back
            return -0.024 * max(0.0, -c) ** 2 + 0.016 * max(0.0, c) ** 2 + 0.010 * s * s
        return 0.0
    loft("head", (0, -0.008, 1.712), (0, -0.008, 1.728), [
        (0, 0.098, 0.112), (0, 0.176, 0.194), (1, 0.176, 0.194), (1, 0.098, 0.112),
    ], sides=12, bands=["hat", "hat", "hat"], zfun=brim_z)

    def crown_z(phi, ri):
        flat = 1 - abs(math.sin(phi))             # 1 on the front-back centreline
        return {4: -0.010 * flat, 5: -0.030 * flat}.get(ri, 0.0)

    def crown_r(phi, ri):
        if ri >= 3:                               # pinch the front of the crown
            return 1 - (0.10 if ri == 3 else 0.22) * max(0.0, -math.cos(phi)) ** 2
        return 1.0
    loft("head", (0, -0.004, 1.714), (0, 0.006, 1.862), [
        (0.0, 0.099, 0.113), (0.24, 0.099, 0.113), (0.30, 0.097, 0.111), (0.78, 0.091, 0.106),
        (0.92, 0.074, 0.093), (1.0, 0.040, 0.062),
    ], sides=12, bands=["hat_band", "hat", "hat", "hat", "hat"], cap1="hat", zfun=crown_z, rfun=crown_r)


def build_torso():
    # neck and shirt collar
    loft("neck", (0, 0.006, 1.43), (0, 0.006, 1.57), [(0, 0.074, 0.068), (1, 0.064, 0.062)],
         sides=8, bands=["skin_shadow"])
    loft("chest", (0, 0.004, 1.445), (0, 0.004, 1.50), [(0, 0.082, 0.077), (1, 0.077, 0.073)],
         sides=8, bands=["shirt"], cap0=None)

    # jacket: barrel chest and belly, padded square shoulders
    loft("spine", (0, 0, 1.0), (0, 0, 1.20), _rings(SPINE_RINGS, 1.0, 1.20),
         sides=10, bands=["suit", "suit"], ring_weights={0: WAIST, 2: RIBS})
    loft("chest", (0, 0, 1.20), (0, 0, 1.47), _rings(CHEST_RINGS, 1.20, 1.47), sides=10,
         bands=["suit", "suit_light", "suit_light", "suit_light", "suit_light"], cap1="suit_light",
         ring_weights={0: RIBS})

    # long jacket skirt down to mid-thigh; its hem follows the thighs so a
    # stride doesn't push the legs through the cloth
    def skirt_w(phi, ri):
        s = math.sin(phi)                          # +1 = character's left
        if ri > 1 or abs(s) < 0.35:
            return None
        th = "thigh.L" if s > 0 else "thigh.R"
        k = 0.6 if ri == 0 else 0.25
        return {"hips": 1 - k, th: k}
    loft("hips", (0, 0, 0.70), (0, 0, 1.0), [
        (0.0, 0.212, 0.158, 0, -0.008), (0.45, 0.214, 0.160, 0, -0.012), (1.0, 0.215, 0.165, 0, -0.020),
    ], sides=10, bands=["suit", "suit"], ring_weights={2: WAIST}, wfun=skirt_w)
    # trouser seat under the skirt
    loft("hips", (0, 0, 0.78), (0, 0, 0.96), [(0, 0.150, 0.100), (1, 0.192, 0.135)],
         sides=10, bands=["suit_dark"], cap0="suit_dark")
    # hip pocket flaps
    for s in (1, -1):
        box("hips", (0.150 * s, -0.150, 0.875), (0.150 * s, -0.150, 0.855),
            [(0, 0.055, 0.008), (1, 0.055, 0.008)], ["suit_dark"], "suit_dark", "suit_dark")

    # shirt front in the V, the tie, and peaked lapels
    vz = [1.465, 1.42, 1.36, 1.30]
    plate("chest", [(0, front_y(z) - 0.003, z) for z in vz], [0.060, 0.046, 0.024, 0.004], "shirt")
    plate("chest", [(0, front_y(z) - 0.010, z) for z in (1.47, 1.45)], [0.020, 0.016], "tie", thick=0.008)
    tz = [1.45, 1.38, 1.32, 1.29]
    plate("chest", [(0, front_y(z) - 0.009, z) for z in tz], [0.012, 0.016, 0.018, 0.010], "tie")
    plate("chest", [(0.006, front_y(1.40) - 0.016, 1.40)] * 1 + [(0.006, front_y(1.395) - 0.016, 1.395)],
          [0.008, 0.008], "button", thick=0.004)   # tie pin
    for s in (1, -1):
        lz = [1.468, 1.44, 1.40, 1.35, 1.29]
        lx = [0.066, 0.068, 0.058, 0.040, 0.012]
        lw = [0.020, 0.040, 0.048, 0.034, 0.010]  # widest at the peak, then tapering
        plate("chest", [(s * (x + w * 0.5), front_y(z) - 0.005, z) for x, w, z in zip(lx, lw, lz)],
              lw, "suit_dark", thick=0.006, side=None)
    # green carnation on the left lapel: the mark of a spirit-pact crew
    box("chest", (0.098, front_y(1.40) - 0.02, 1.39), (0.098, front_y(1.40) - 0.02, 1.42),
        [(0, 0.016, 0.016), (0.5, 0.022, 0.022), (1, 0.012, 0.012)], ["accent", "accent"], "accent", "accent")
    # double-breasted: two columns of brass buttons
    for z, bone in ((1.25, "chest"), (1.16, "spine"), (1.07, "spine")):
        for x in (0.058, -0.058):
            y = front_y(z) - 0.002
            box(bone, (x, y, z), (x, y - 0.010, z), [(0, 0.010, 0.010), (1, 0.010, 0.010)],
                ["button"], "button", "button")


def build_limbs():
    for side, s in (("L", 1), ("R", -1)):
        sh, el = BONE_POS[f"upper_arm.{side}"]
        _, wr = BONE_POS[f"forearm.{side}"]
        _, hn = BONE_POS[f"hand.{side}"]
        loft(f"upper_arm.{side}", sh, el, [
            (0.0, 0.082, 0.086), (0.12, 0.094, 0.094), (0.32, 0.090, 0.090),   # padded shoulder
            (0.60, 0.086, 0.088), (1.0, 0.074, 0.076),
        ], sides=8, bands=["suit_light", "suit", "suit", "suit"], cap0="suit_light")
        loft(f"forearm.{side}", el + (el - wr) * 0.06, wr, [
            (0.0, 0.076, 0.078), (0.30, 0.078, 0.080), (0.80, 0.066, 0.068),
            (0.80, 0.044, 0.046), (0.90, 0.044, 0.046), (0.90, 0.032, 0.032),
        ], sides=8, bands=["suit", "suit", "suit_dark", "shirt", "shirt"])   # shirt cuff
        dn = (wr - el).normalized()
        loft(f"forearm.{side}", el - dn * 0.06, el + dn * 0.05, [
            (0.0, 0.058, 0.060), (0.45, 0.076, 0.078), (1.0, 0.074, 0.076),
        ], sides=8, bands=["suit", "suit"], cap0="suit")
        loft(f"forearm.{side}", el + (wr - el) * 0.88, wr + (wr - el) * 0.02,
             [(0, 0.036, 0.038), (1, 0.034, 0.036)], sides=6, bands=["skin"])
        # big meaty hands
        pe = wr + Vector((0, -0.004, -0.068))
        box(f"hand.{side}", wr + Vector((0, 0, 0.01)), pe, [(0.0, 0.027, 0.050), (1.0, 0.032, 0.060)],
            ["skin"], None, None)
        box(f"hand.{side}", pe, hn + Vector((-0.014 * s, -0.014, 0.004)), [(0.0, 0.029, 0.058), (1.0, 0.022, 0.049)],
            ["skin"], "skin", "skin_shadow")
        tb = wr + Vector((-0.015 * s, -0.038, -0.018))
        loft(f"hand.{side}", tb, tb + Vector((-0.012 * s, -0.015, -0.054)),
             [(0, 0.017, 0.017), (1, 0.012, 0.012)], sides=4, bands=["skin"], cap1="skin_shadow")
        if side == "R":                                # gold pinky ring
            rp = hn + Vector((0.012, -0.006, 0.030))
            box("hand.R", rp, rp + Vector((0, 0, -0.010)), [(0, 0.024, 0.040), (1, 0.024, 0.040)],
                ["button"], None, None)

        # wide pleated trousers with turn-ups
        hp, kn = BONE_POS[f"thigh.{side}"]
        _, an = BONE_POS[f"shin.{side}"]
        loft(f"thigh.{side}", hp + Vector((0, 0, 0.02)), kn + Vector((0, 0, -0.03)), [
            (0.0, 0.122, 0.120), (0.3, 0.122, 0.120, 0, -0.004), (0.7, 0.110, 0.108),
            (1.0, 0.102, 0.102, 0, -0.004),
        ], sides=8, bands=["suit", "suit", "suit"])
        loft(f"shin.{side}", kn + Vector((0, 0, 0.03)), an + Vector((0, 0, -0.03)), [
            (0.0, 0.102, 0.104, 0, -0.004), (0.40, 0.098, 0.100), (0.86, 0.094, 0.098),
            (0.86, 0.100, 0.104), (1.0, 0.100, 0.104),
        ], sides=8, bands=["suit", "suit", "suit_dark", "suit_dark"], cap1="suit_dark")
        loft(f"shin.{side}", kn + Vector((0, 0, 0.06)), kn + Vector((0, 0, -0.05)), [
            (0.0, 0.080, 0.080), (0.45, 0.102, 0.104, 0, -0.002), (1.0, 0.098, 0.100),
        ], sides=8, bands=["suit", "suit"], cap0="suit")
        # spectator shoes: black toe box, cream spats over the instep
        x = an.x
        box(f"foot.{side}", (x, 0, 0.0), (x, 0, 0.11), [
            (0.00, 0.060, 0.150, 0, -0.056), (0.25, 0.063, 0.153, 0, -0.056),
            (0.25, 0.058, 0.146, 0, -0.054), (0.55, 0.058, 0.136, 0, -0.048),
            (0.80, 0.056, 0.098, 0, -0.018), (1.00, 0.052, 0.076, 0, 0.002),
        ], ["shoe", "shoe", "shoe", "spat", "spat"], "shoe", "spat")


def build_body():
    build_head()
    build_torso()
    build_limbs()


if __name__ == "__main__":
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    bh.main(build_body, ATLAS_PATH, OUT_PATH, "gangster")
