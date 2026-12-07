"""The clothing cuts beyond the hero's own jacket, jeans and sneakers. Each cut
is its own mesh object in hero.glb ("wear_<cut>"), skinned to the same rig,
so the game shows the cuts someone wears and hides the rest
(scripts/life/wardrobe.gd). Built by build_hero.py (build_all).

Faces banded "c:<tile>" use the piece's own texture (layout in cloth.py), so
one cut comes in many colourways. Bare skin a cut shows (arms under a tee,
legs under shorts) uses the hero atlas, so it is always the wearer's skin.

Cuts:
  tops  tee, tank, sweat, hoodie, shirt (dress shirt), suit (suit jacket),
        waistcoat (over a dress shirt), plate (armour vest over a tee),
        coat (three-quarter overcoat), apron (cook's apron over a tee)
  legs  shorts, trousers (suit trousers)
  feet  runners, court (sport shoes), skate, boots, oxfords
  head  cap, beanie, bucket, flatcap
  eyes  sunglasses, glasses
Character faces -Y, his left is +X, z up (Blender).
"""
import math

from mathutils import Vector

from cloth import TOP_Z

H = None   # the build_hero module (loft, box, part, BONE_POS, WAIST, RIBS)


def build_all(h):
    global H
    H = h
    tee()
    tank()
    sweat()
    hoodie()
    shirt()
    suit()
    waistcoat()
    plate()
    coat()
    apron()
    shorts()
    trousers()
    shoes()
    hats()
    _flatcap()
    glasses()
    H.part("body")


# ---------------------------------------------------------------- helpers
def _thigh_follow(zs, hem, hip_z=0.92, follow=0.6):
    """Weights for the hem rings: the lower edge follows each thigh a little,
    so a long stride swings the hem instead of the leg poking through."""
    def f(phi, ri):
        z = zs[ri]
        k = follow * min(1.0, max(0.0, (hip_z - z) / (hip_z - hem)))
        if k <= 0.02:
            return None
        sn = math.sin(phi)
        wl = 0.5 + 0.5 * math.copysign(min(1.0, abs(sn) * 3.2), sn)
        return {"hips": 1 - k, "thigh.L": k * wl, "thigh.R": k * (1 - wl)}
    return f


# Shoulders, measured off Antonio's reference: broad and fairly level, the
# trapezius rising gently (~4 cm) from the shoulder tips to the base of a
# thick neck; the deltoids (arm lofts) cap the corners. In front the line
# dips a little toward the collarbones. Every top ends on these rings
# (cloth.TOP_Z tops = 1.50).
def shoulder_rings(g=0.0, wide=0.0):
    return [
        (1.43, 0.214 + g + wide, 0.120 + g), (1.455, 0.192 + g + wide * 0.6, 0.112 + g, 0.003),
        (1.48, 0.148 + g + wide * 0.2, 0.098 + g, 0.005), (1.50, 0.092 + g * 0.5, 0.080 + g * 0.5, 0.005),
    ]


def neck_dip(z, phi):
    """How far the front of a ring at height z drops (the neckline dips)."""
    d = 0.022 * min(1.0, max(0.0, (z - 1.44) / 0.06))
    return -d * max(0.0, -math.cos(phi)) ** 1.5


def _trunk_weight(z):
    if z <= 0.95:
        return "hips"
    if z < 1.05:
        return H.WAIST
    if z < 1.15:
        return "spine"
    if z < 1.25:
        return H.RIBS
    return "chest"


def torso(cut, rings, sides=10, band_at=None, bandfun=None, cap="c:body", zfun=None, follow=0.6):
    """One loft from the hem to the shoulders, skinned hips -> chest.
    rings: (z, rx, ry[, cy]) from the hem up (outside surface). A turned hem
    with a dark lining is added inside. band_at(z_mid) picks each band
    (default c:body); bandfun(phi, z_lo, z_hi) can override per face."""
    hem, top = TOP_Z[cut]
    assert abs(rings[0][0] - hem) < 1e-6 and abs(rings[-1][0] - top) < 1e-6
    r0 = rings[0]
    full = [(hem + 0.045, r0[1] - 0.010, r0[2] - 0.010), (hem, r0[1] - 0.006, r0[2] - 0.006)] + list(rings)
    zs = [r[0] for r in full]
    lr = [((z - hem) / (top - hem), rx, ry, 0.0, r[3] if len(r) > 3 else 0.0) for r in full for z, rx, ry in [r[:3]]]
    bands = ["c:dark", "c:dark"]
    for a, b in zip(rings, rings[1:]):
        bands.append(band_at((a[0] + b[0]) / 2) if band_at else "c:body")
    weights = {i: _trunk_weight(z) for i, z in enumerate(zs) if z > 0.95}
    bf = None
    if bandfun:
        def bf(phi, ri):
            return bandfun(phi, zs[ri], zs[ri + 1]) or bands[ri]
    def zf(phi, ri):
        return (zfun(phi, ri) if zfun else 0.0) + neck_dip(zs[ri], phi)
    H.loft("hips", (0, 0, hem), (0, 0, top), lr, sides=sides, bands=bands, cap1=cap,
           ring_weights=weights, wfun=_thigh_follow(zs, hem, follow=follow), bandfun=bf, zfun=zf)


def _arm(side):
    sh, el = H.BONE_POS[f"upper_arm.{side}"]
    _, wr = H.BONE_POS[f"forearm.{side}"]
    return sh, el, wr


def _limb_weights(t, t_el=0.52):
    """One loft runs shoulder -> wrist; rings near the elbow are shared by
    both bones (and the top ring with the chest) so the arm bends in one
    piece, like the waist does, instead of two blocks meeting at a plug."""
    if t <= 0.001:
        return {"chest": 0.35, "upper_arm": 0.65}
    k = (t - (t_el - 0.09)) / 0.18           # 0 above the elbow zone, 1 below it
    if k <= 0.0:
        return "upper_arm"
    if k >= 1.0:
        return "forearm"
    k = k * k * (3 - 2 * k)
    return {"upper_arm": 1 - k, "forearm": k}


def arm_loft(side, rings, bands, cap0=None):
    """Loft along the whole arm (shoulder to just past the wrist) with
    blended elbow weights. rings: (t, rx, ry[, cx, cy]) along that line."""
    sh, el, wr = _arm(side)
    end = wr + (wr - el) * 0.03
    t_el = (el - sh).length / (end - sh).length
    sd = f".{side}"
    weights = {}
    for i, r in enumerate(rings):
        w = _limb_weights(r[0], t_el)
        if isinstance(w, dict):
            w = {(k + sd if k != "chest" else k): v for k, v in w.items()}
        else:
            w = w + sd
        weights[i] = w
    H.loft(f"upper_arm{sd}", sh, end, rings, sides=8, bands=bands, cap0=cap0, ring_weights=weights)


# Bare arm, shoulder to wrist: deltoid, bicep, a narrow elbow, the forearm
# full just below the elbow and tapering to a slim wrist.
BARE_ARM = [
    (-0.105, 0.020, 0.022), (-0.08, 0.040, 0.043), (-0.045, 0.053, 0.056),   # deltoid capping the shoulder
    (0.0, 0.058, 0.060), (0.06, 0.057, 0.059), (0.20, 0.050, 0.053), (0.34, 0.046, 0.050, 0, 0.004),
    (0.45, 0.040, 0.042), (0.52, 0.036, 0.039), (0.58, 0.038, 0.040), (0.66, 0.042, 0.043, 0, -0.003),
    (0.80, 0.036, 0.037), (0.94, 0.029, 0.031), (1.0, 0.028, 0.030),
]


def bare_arm(side, upper_from=None):
    """Skin from `upper_from` (0..1 of the whole arm; 0 = from the shoulder,
    None = forearm only, under a long sleeve's cuff) to the wrist."""
    start = -1.0 if upper_from == 0 else (upper_from or 0.0)
    rings = [r for r in BARE_ARM if r[0] >= start - 1e-6]
    if start >= 0 and rings[0][0] > start + 1e-6:
        rings = [(start, 0.047, 0.050)] + rings
    arm_loft(side, rings, ["skin"] * (len(rings) - 1), cap0="skin" if start < 0 else None)


def short_sleeve(side, end=0.52, width=1.0):
    sh, el, _ = _arm(side)
    k = width
    H.loft(f"upper_arm.{side}", sh, el, [
        (-0.23, 0.024 * k, 0.026 * k), (-0.175, 0.052 * k, 0.055 * k), (-0.095, 0.068 * k, 0.072 * k),  # over the deltoid
        (0.0, 0.074 * k, 0.077 * k), (0.12, 0.077 * k, 0.080 * k), (0.35, 0.076 * k, 0.079 * k),
        (end, 0.076 * k, 0.079 * k), (end, 0.068 * k, 0.071 * k), (end - 0.12, 0.068 * k, 0.071 * k),
    ], sides=8, bands=["c:sleeve"] * 6 + ["c:dark", "c:dark"], cap0="c:sleeve")


def long_sleeve(side, cuff="rib", width=1.0, end=0.88):
    """cuff: 'rib' (knit cuff, sweats), 'shirt' (buttoned cuff), 'suit'
    (tailored sleeve with the shirt cuff showing past it). One loft from the
    shoulder to the cuff, the elbow blended like the bare arm."""
    sh, el, wr = _arm(side)
    k = width
    tip = wr + (wr - el) * 0.03
    te = (el - sh).length / (tip - sh).length

    def up(f):
        return f * te

    def lo(f):
        return te + f / 1.03 * (1 - te)
    rings = [
        (-0.11, 0.024 * k, 0.026 * k), (-0.085, 0.052 * k, 0.055 * k), (-0.045, 0.068 * k, 0.072 * k),
        (up(0.0), 0.074 * k, 0.077 * k), (up(0.12), 0.078 * k, 0.081 * k), (up(0.35), 0.078 * k, 0.081 * k),
        (up(0.6), 0.075 * k, 0.079 * k, 0, 0.004), (up(0.85), 0.068 * k, 0.070 * k), (te, 0.066 * k, 0.068 * k),
        (lo(0.25), 0.069 * k, 0.072 * k, 0, -0.004),
    ]
    bands = ["c:sleeve"] * 9
    if cuff == "rib":
        rings += [(lo(0.70), 0.056, 0.058), (lo(0.74), 0.046, 0.048), (lo(end), 0.043, 0.045),
                  (lo(end), 0.038, 0.040), (lo(end - 0.08), 0.038, 0.040)]
        bands += ["c:sleeve", "c:sleeve", "c:rib", "c:dark", "c:dark"]
    elif cuff == "shirt":
        rings += [(lo(0.76), 0.052, 0.054), (lo(0.78), 0.047, 0.049), (lo(end), 0.046, 0.048),
                  (lo(end), 0.040, 0.042), (lo(end - 0.08), 0.040, 0.042)]
        bands += ["c:sleeve", "c:sleeve", "c:rib", "c:dark", "c:dark"]
    else:   # suit
        rings += [(lo(0.80), 0.057, 0.059), (lo(0.80), 0.052, 0.054), (lo(0.68), 0.052, 0.054)]
        bands += ["c:sleeve", "c:dark", "c:dark"]
    arm_loft(side, rings, bands, cap0="c:sleeve")
    if cuff == "suit":
        # the shirt's cuff, a finger's width past the jacket sleeve
        H.loft(f"forearm.{side}", el + (wr - el) * 0.76, el + (wr - el) * 0.885,
               [(0, 0.047, 0.049), (1, 0.046, 0.048), (1, 0.040, 0.042)], sides=8, bands=["c:x1", "c:x1"])
    # bare wrist under the cuff
    H.loft(f"forearm.{side}", el + (wr - el) * 0.80, wr + (wr - el) * 0.02,
           [(0, 0.031, 0.033), (1, 0.028, 0.030)], sides=6, bands=["skin"])


def crew_collar(band="c:rib", h=0.03, r=(0.080, 0.075)):
    """Knit collar band on the neckline: high at the back, dipping in front."""
    z0 = 1.485
    H.loft("chest", (0, 0.004, z0), (0, 0.004, z0 + h), [
        (0.0, r[0] + 0.006, r[1] + 0.006), (1.0, r[0], r[1]), (1.0, r[0] - 0.007, r[1] - 0.007), (0.3, r[0] - 0.007, r[1] - 0.007),
    ], sides=10, bands=[band, band, "c:dark"], zfun=lambda phi, ri: neck_dip(1.50, phi))


def shirt_collar(band):
    """Turn-down shirt collar: a stand round the neck and two points in front."""
    H.loft("chest", (0, 0.005, 1.475), (0, 0.005, 1.545), [
        (0.0, 0.086, 0.081), (0.55, 0.081, 0.077), (1.0, 0.079, 0.076), (1.0, 0.073, 0.070), (0.4, 0.072, 0.069),
    ], sides=10, bands=[band, band, band, "c:dark"], phase=math.pi / 10,
        zfun=lambda phi, ri: neck_dip(1.50, phi))
    for s in (1, -1):
        H.box("chest", (0.026 * s, -0.073, 1.505), (0.050 * s, -0.090, 1.452),
              [(0, 0.017, 0.004), (1, 0.012, 0.004)], [band], band, band)


# ---------------------------------------------------------------- tops
def tee():
    """Crew-neck T-shirt (the team shirt is one): straight, loose cotton,
    short sleeves to mid upper arm."""
    H.part("wear_tee")
    torso("tee", [
        (0.83, 0.206, 0.146), (0.90, 0.200, 0.140), (1.0, 0.194, 0.135), (1.1, 0.193, 0.134, -0.002),
        (1.2, 0.198, 0.139, -0.004), (1.30, 0.214, 0.146, -0.010), (1.38, 0.226, 0.138, -0.006),
    ] + shoulder_rings())
    crew_collar(h=0.03)
    for side in ("L", "R"):
        short_sleeve(side)
        bare_arm(side, upper_from=0.22)


def tank():
    """Tank top (after Antonio's reference): ribbed cotton, a deep U scoop in
    front and a shallower one behind, straps over the middle of the
    trapezius, and deep curved armholes that leave the deltoid and the side
    of the chest bare. Ring vertices next to an edge are snapped onto it so
    the neckline and armholes are smooth curves, not stair steps."""
    H.part("wear_tank")
    zs_up = [1.27 + 0.015 * i for i in range(11)] + [1.42]          # 1.27 .. 1.42, even steps
    w = lambda z: 0.207 + 0.013 * min(1.0, (z - 1.27) / 0.11)       # noqa: E731
    d = lambda z: 0.141 - 0.018 * max(0.0, (z - 1.36) / 0.06)       # noqa: E731
    cyf = lambda z: -0.008 + 0.008 * max(0.0, (z - 1.30) / 0.12)    # noqa: E731
    rings = [
        (0.83, 0.192, 0.132), (0.90, 0.190, 0.130), (1.0, 0.188, 0.130), (1.1, 0.190, 0.132, -0.002),
        (1.2, 0.196, 0.137, -0.004),
    ] + [(z, w(z), d(z), cyf(z)) for z in zs_up] + shoulder_rings(-0.002)
    # straps: two columns (~6 cm) out toward the shoulder, running straight down
    S_IN, S_OUT = math.sin(math.radians(33.75)), math.sin(math.radians(56.25))

    def edge(phi):
        """Height of the cut edge at this angle (None inside the strap)."""
        sn, front = abs(math.sin(phi)), math.cos(phi) < 0
        if sn > S_OUT + 1e-6:                                        # armhole
            k = (1 - sn) / (1 - S_OUT)
            return 1.30 + 0.10 * k ** 1.5
        if sn < S_IN - 1e-6:                                         # neckline
            u = sn / S_IN
            return (1.365 + 0.06 * u ** 2.5) if front else (1.375 + 0.05 * u ** 2.5)
        return None

    full_z = [rings[0][0] + 0.045, rings[0][0]] + [r[0] for r in rings]
    LO, RZ, HI = 1.27, 1.36, 1.43      # rings in LO..HI are re-spaced per column so ring RZ lies on the edge

    def col_edge(phi):
        zb = edge(phi)
        if zb is None:      # strap border vertices take the cut edge beside them
            zb = min([e for e in (edge(phi - 0.02), edge(phi + 0.02)) if e is not None] or [STRAP_Z + 0.012])
        return min(zb, HI - 0.012)

    def snap(phi, ri):
        z = full_z[ri]
        if z <= LO or z >= HI:
            return 0.0
        zb = col_edge(phi)
        nz = LO + (z - LO) / (RZ - LO) * (zb - LO) if z <= RZ else zb + (z - RZ) / (HI - RZ) * (HI - zb)
        return nz - z

    def cut(phi, z0, z1):
        return "skin" if z0 >= RZ - 1e-6 else None
    torso("tank", rings, sides=32, bandfun=cut, cap="skin", zfun=snap)
    # the straps: real bands of fabric lying over the top of each shoulder,
    # joining the front panel to the back one
    x0, x1 = S_IN * 0.219, S_OUT * 0.219
    for sx in (1, -1):
        _strap(rings, sx * x0, sx * x1, z_from=STRAP_Z)
    for side in ("L", "R"):
        bare_arm(side, upper_from=0.0)


STRAP_Z = 1.372    # the straps start from the panels at this height (front and back)


def _ring_at(rings, z):
    """(rx, ry, cy) of the trunk at height z, interpolated between rings."""
    for a, b in zip(rings, rings[1:]):
        if a[0] <= z <= b[0]:
            k = (z - a[0]) / (b[0] - a[0])
            ca, cb = (a[3] if len(a) > 3 else 0.0), (b[3] if len(b) > 3 else 0.0)
            return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, ca + (cb - ca) * k
    return None


def _shoulder_profile(rings, x, z_from, n=14, out=0.005):
    """Points over the top of the shoulder at a fixed x, from the front at
    z_from, up over the trapezius, and down the back to z_from: rays from a
    centre below, cut where they leave the trunk, pushed `out` off it."""
    cz = 1.33
    def inside(y, z):
        r = _ring_at(rings, z)
        if r is None:
            return False
        rx, ry, cy = r
        if abs(x) >= rx:
            return False
        half = ry * math.sqrt(1 - (x / rx) ** 2)
        return cy - half <= y <= cy + half
    pts = []
    # the rays sweep front (-y) to back (+y)
    a0 = None
    for i in range(n + 1):
        a = math.radians(-89.5 + 179.0 * i / n)
        dy, dz = math.sin(a), math.cos(a)
        lo, hi = 0.0, 0.5
        for _ in range(40):
            mid = (lo + hi) / 2
            if inside(0.0 + dy * mid, cz + dz * mid):
                lo = mid
            else:
                hi = mid
        pts.append(Vector((x, dy * (lo + out), cz + dz * (lo + out))))
    return [p for p in pts if p.z >= z_from]


def _strap(rings, xa, xb, z_from, band="c:body"):
    a = _shoulder_profile(rings, xa, z_from)
    b = _shoulder_profile(rings, xb, z_from)
    m = min(len(a), len(b))
    # resample both edges to the same count by arc length
    def resample(pts, k):
        dl = [0.0]
        for p, q in zip(pts, pts[1:]):
            dl.append(dl[-1] + (q - p).length)
        out = []
        for i in range(k):
            t = dl[-1] * i / (k - 1)
            j = max(0, min(len(pts) - 2, next((j for j in range(len(dl) - 1) if dl[j + 1] >= t), len(pts) - 2)))
            f = (t - dl[j]) / max(1e-9, dl[j + 1] - dl[j])
            out.append(pts[j].lerp(pts[j + 1], f))
        return out
    k = max(m, 8)
    a, b = resample(a, k), resample(b, k)
    base = len(H.verts)
    for p, q in zip(a, b):
        H.verts += [p, q]
        H.vbone += ["chest", "chest"]
    u0, vt, u1, vb = H._tile(band)
    vt, vb = vt + (vb - vt) * 0.3, vt + (vb - vt) * 0.55     # a mid-torso strip of the cloth: no hem shading
    u0, u1 = u0 + (u1 - u0) * 0.42, u0 + (u1 - u0) * 0.58
    for i in range(k - 1):
        i0, i1 = base + 2 * i, base + 2 * (i + 1)
        H.faces.append([i0, i1, i1 + 1, i0 + 1])
        va, vb2 = vt + (vb - vt) * i / (k - 1), vt + (vb - vt) * (i + 1) / (k - 1)
        H.fuv.append([(u0, va), (u0, vb2), (u1, vb2), (u1, va)])
        H.fsmooth.append(False)
        H.fmat.append(H._mat(band))


def _sweat_rings(cut, grow=0.0):
    hem = TOP_Z[cut][0]
    g = grow
    return [
        (hem, 0.186 + g, 0.126 + g), (0.92, 0.188 + g, 0.128 + g), (0.95, 0.200 + g, 0.140 + g),
        (1.0, 0.203 + g, 0.143 + g), (1.1, 0.205 + g, 0.145 + g, -0.002), (1.2, 0.208 + g, 0.148 + g, -0.004),
        (1.30, 0.222 + g, 0.152 + g, -0.010), (1.38, 0.234 + g, 0.142 + g, -0.006),
    ] + shoulder_rings(0.004 + g, 0.004)


def sweat():
    """Crew-neck sweatshirt: fleece-backed, knit band at the hem that the
    body blouses over, ribbed cuffs and collar."""
    H.part("wear_sweat")
    torso("sweat", _sweat_rings("sweat"), band_at=lambda z: "c:rib" if z < 0.92 else "c:body")
    crew_collar(h=0.035)
    for side in ("L", "R"):
        long_sleeve(side, "rib", width=1.02)


def hoodie():
    """Pullover hoodie: like the sweatshirt, roomier, with the hood down on
    the back, drawstrings and a kangaroo pocket (painted)."""
    H.part("wear_hoodie")
    torso("hoodie", _sweat_rings("hoodie", 0.006), band_at=lambda z: "c:rib" if z < 0.92 else "c:body")
    # hood down: a thick roll of fabric round the neck, deepest at the back,
    # dipping to a V where the two sides cross in front
    H.loft("chest", (0, 0.012, 1.44), (0, 0.012, 1.555), [
        (0.0, 0.112, 0.100), (0.45, 0.118, 0.108), (1.0, 0.098, 0.090), (1.0, 0.080, 0.074), (0.3, 0.076, 0.070),
    ], sides=10, bands=["c:body2", "c:body2", "c:body2", "c:dark"],
        rfun=lambda phi, ri: 1.0 + 0.30 * max(0.0, math.cos(phi)) if ri < 3 else 1.0,
        zfun=lambda phi, ri: -0.045 * max(0.0, -math.cos(phi)) ** 2 if ri >= 1 else 0.0)
    # the empty hood lying on the upper back
    H.box("chest", (0, 0.166, 1.50), (0, 0.178, 1.29), [
        (0.0, 0.085, 0.030), (0.35, 0.110, 0.034), (0.80, 0.090, 0.024), (1.0, 0.050, 0.014),
    ], ["c:body2", "c:body2", "c:body2"], "c:body2", "c:body2")
    # drawstrings
    for s in (1, -1):
        H.box("chest", (0.034 * s, -0.138, 1.462), (0.040 * s, -0.196, 1.30),
              [(0, 0.004, 0.004), (1, 0.004, 0.004)], ["c:trim"], "c:trim", "c:trim")
    for side in ("L", "R"):
        long_sleeve(side, "rib", width=1.05)


def shirt():
    """Dress shirt: slim, long sleeves with buttoned cuffs, turn-down
    collar, worn out with a curved shirt tail. Placket and buttons painted."""
    H.part("wear_shirt")
    torso("shirt", [
        (0.82, 0.192, 0.132), (0.90, 0.188, 0.128), (1.0, 0.186, 0.128), (1.1, 0.188, 0.130, -0.002),
        (1.2, 0.195, 0.136, -0.004), (1.30, 0.212, 0.143, -0.010), (1.38, 0.224, 0.136, -0.006),
    ] + shoulder_rings(-0.002), zfun=lambda phi, ri: 0.035 * math.sin(phi) ** 2 if ri <= 2 else 0.0)
    shirt_collar("c:body2")
    for side in ("L", "R"):
        long_sleeve(side, "shirt", width=0.98)


def suit():
    """Single-breasted suit jacket: padded shoulders, suppressed waist, hip
    length. The shirt and tie in the V, lapels, buttons and pocket flaps are
    painted; the shirt collar and cuffs are real."""
    H.part("wear_suit")
    torso("suit", [
        (0.78, 0.206, 0.146), (0.86, 0.204, 0.144), (0.95, 0.200, 0.140), (1.05, 0.194, 0.136, -0.002),
        (1.15, 0.198, 0.140, -0.004), (1.22, 0.208, 0.146, -0.006), (1.30, 0.228, 0.152, -0.010),
        (1.38, 0.246, 0.144, -0.006),
    ] + shoulder_rings(0.008, 0.012))
    # jacket collar: stands up behind the neck, folds down into the lapels in front
    H.loft("chest", (0, 0.008, 1.445), (0, 0.008, 1.525), [
        (0.0, 0.100, 0.092), (1.0, 0.090, 0.082), (1.0, 0.082, 0.075), (0.4, 0.080, 0.073),
    ], sides=10, bands=["c:body2", "c:body2", "c:dark"],
        zfun=lambda phi, ri: -0.07 * max(0.0, -math.cos(phi)) ** 1.5)
    shirt_collar("c:x1")
    for side in ("L", "R"):
        long_sleeve(side, "suit", width=1.03)


TEE_RINGS = [
    (0.83, 0.206, 0.146), (0.90, 0.200, 0.140), (1.0, 0.194, 0.135), (1.1, 0.193, 0.134, -0.002),
    (1.2, 0.198, 0.139, -0.004), (1.30, 0.214, 0.146, -0.010), (1.38, 0.226, 0.138, -0.006),
]


def waistcoat():
    """Dress shirt with a buttoned waistcoat over it: the vest is a thin
    shell standing off the shirt (front panels painted with the V, pockets
    and buttons, a satin back), the shirt's collar and sleeves show."""
    H.part("wear_waistcoat")
    torso("waistcoat", [
        (0.82, 0.197, 0.137), (0.90, 0.192, 0.132), (1.0, 0.189, 0.131), (1.1, 0.191, 0.133, -0.002),
        (1.2, 0.198, 0.139, -0.004), (1.30, 0.214, 0.146, -0.010), (1.38, 0.225, 0.138, -0.006),
    ] + shoulder_rings(-0.001))
    shirt_collar("c:body2")
    for side in ("L", "R"):
        long_sleeve(side, "shirt", width=0.98)


def plate():
    """Plate carrier over a T-shirt: front and back plates in a nylon
    carrier, wide shoulder straps and a cummerbund round the ribs. Built
    rigid on the chest so it rides the torso like the real thing."""
    H.part("wear_plate")
    torso("plate", TEE_RINGS + shoulder_rings())
    crew_collar(h=0.03)
    for side in ("L", "R"):
        short_sleeve(side)
        bare_arm(side, upper_from=0.22)
    # plates: thick slabs, a little wider at the chest, tapering at the belly
    for e, y0 in ((-1, 0.152), (1, 0.140)):
        y = e * y0 + e * 0.008
        H.box("chest", (0, y, 1.405), (0, y - e * 0.006, 1.06), [
            (0.0, 0.130, 0.014), (0.12, 0.145, 0.015), (0.75, 0.145, 0.015), (1.0, 0.134, 0.014),
        ], ["c:x2", "c:x2", "c:x2"], "c:x3", "c:x3",
            ring_weights={0: "chest", 1: "chest", 2: H.RIBS, 3: "spine"})
    # cummerbund: a band joining the plates round the sides
    H.loft("spine", (0, -0.004, 1.07), (0, -0.004, 1.19), [
        (0.0, 0.206, 0.156), (1.0, 0.208, 0.158), (1.0, 0.196, 0.146), (0.0, 0.194, 0.144),
    ], sides=10, bands=["c:x3", "c:x3", "c:x3"], ring_weights={0: "spine", 1: H.RIBS, 2: H.RIBS, 3: "spine"})
    # shoulder straps over the trapezius, front plate to back plate
    for s in (1, -1):
        H.loft("chest", (0.105 * s, -0.160, 1.40), (0.105 * s, 0.150, 1.40), [
            (0.0, 0.036, 0.012), (0.25, 0.036, 0.012), (0.5, 0.036, 0.012), (0.75, 0.036, 0.012), (1.0, 0.036, 0.012),
        ], sides=4, bands=["c:x3"] * 4, phase=math.pi / 4,
            zfun=lambda phi, ri: [0.0, 0.07, 0.10, 0.07, 0.0][ri])
    # admin pouch on the front plate
    H.box("chest", (0, -0.182, 1.30), (0, -0.188, 1.20), [(0, 0.065, 0.010), (1, 0.065, 0.010)],
          ["c:x1"], "c:x1", "c:x1")


def coat():
    """Three-quarter wool overcoat to mid-thigh: broad lapels, double
    breasted, the hem swinging with each stride. Worn over trousers."""
    H.part("wear_coat")
    torso("coat", [
        (0.60, 0.232, 0.180), (0.70, 0.224, 0.170), (0.80, 0.216, 0.160), (0.90, 0.212, 0.152),
        (1.0, 0.208, 0.148), (1.1, 0.207, 0.148, -0.002), (1.2, 0.212, 0.152, -0.004),
        (1.30, 0.232, 0.158, -0.010), (1.38, 0.250, 0.150, -0.006),
    ] + shoulder_rings(0.012, 0.016), follow=0.9)
    H.loft("chest", (0, 0.008, 1.445), (0, 0.008, 1.545), [
        (0.0, 0.106, 0.098), (1.0, 0.096, 0.088), (1.0, 0.088, 0.080), (0.4, 0.086, 0.078),
    ], sides=10, bands=["c:body2", "c:body2", "c:dark"],
        zfun=lambda phi, ri: -0.07 * max(0.0, -math.cos(phi)) ** 1.5)
    for side in ("L", "R"):
        long_sleeve(side, "suit", width=1.08)


def apron():
    """Cook's bib apron over a T-shirt: neck strap, the bib on the chest,
    the skirt to the knee, waist ties knotted at the back. The skirt hangs
    from the hips and is pushed by both thighs."""
    H.part("wear_apron")
    torso("apron", TEE_RINGS + shoulder_rings())
    crew_collar(h=0.03)
    for side in ("L", "R"):
        short_sleeve(side)
        bare_arm(side, upper_from=0.22)
    # bib + skirt: one slightly curved panel down the front
    zs = [1.36, 1.10, 1.00, 0.90, 0.75, 0.60, 0.50]
    ys = [-0.152, -0.150, -0.150, -0.150, -0.152, -0.150, -0.146]
    ws = [0.100, 0.115, 0.180, 0.196, 0.200, 0.200, 0.198]
    rw = {0: "chest", 1: "spine", 2: "hips", 3: "hips",
          4: {"hips": 0.6, "thigh.L": 0.2, "thigh.R": 0.2},
          5: {"hips": 0.4, "thigh.L": 0.3, "thigh.R": 0.3},
          6: {"hips": 0.3, "thigh.L": 0.35, "thigh.R": 0.35}}
    for i in range(len(zs) - 1):
        H.box("hips", (0, ys[i] - 0.012, zs[i]), (0, ys[i + 1] - 0.012, zs[i + 1]),
              [(0.0, ws[i], 0.006), (1.0, ws[i + 1], 0.006)], ["c:body2"], "c:body2", "c:body2",
              ring_weights={0: rw[i], 1: rw[i + 1]})
    # neck strap and waist ties
    for s in (1, -1):
        H.box("chest", (0.08 * s, -0.150, 1.36), (0.07 * s, -0.04, 1.50), [(0, 0.008, 0.004), (1, 0.008, 0.004)],
              ["c:trim"], "c:trim", "c:trim")
    H.loft("hips", (0, 0, 0.98), (0, 0, 1.005), [
        (0.0, 0.200, 0.142), (1.0, 0.200, 0.142), (1.0, 0.194, 0.136), (0.0, 0.194, 0.136),
    ], sides=10, bands=["c:trim", "c:dark", "c:dark"], ring_weights={0: "hips", 1: "hips", 2: "hips", 3: "hips"})
    H.box("hips", (0, 0.150, 0.99), (0, 0.150, 0.86), [(0, 0.02, 0.006), (1, 0.03, 0.006)],
          ["c:trim"], "c:trim", "c:trim")


# ---------------------------------------------------------------- legs
def _seat(band="c:body2"):
    H.loft("hips", (0, 0, 0.78), (0, 0, 0.97), [
        (0.0, 0.146, 0.094), (0.30, 0.166, 0.108), (1.0, 0.180, 0.122),
    ], sides=10, bands=[band, band], cap0="c:dark")


def _leg(side):
    hp, kn = H.BONE_POS[f"thigh.{side}"]
    _, an = H.BONE_POS[f"shin.{side}"]
    return hp, kn, an


def shorts():
    """Knee-length shorts over bare legs, with low socks."""
    H.part("wear_shorts")
    _seat()
    for side in ("L", "R"):
        hp, kn, an = _leg(side)
        H.loft(f"thigh.{side}", hp + Vector((0, 0, 0.02)), hp + (kn - hp) * 0.86, [
            (0.0, 0.084, 0.098), (0.25, 0.092, 0.112, 0, 0.004), (0.6, 0.113, 0.112, 0, 0.004),
            (1.0, 0.111, 0.109), (1.0, 0.103, 0.101), (0.85, 0.103, 0.101),
        ], sides=8, bands=["c:body", "c:body", "c:body", "c:dark", "c:dark"])
        # bare leg: lower thigh, knee, shin and calf
        H.loft(f"thigh.{side}", hp + (kn - hp) * 0.6, kn, [
            (0.0, 0.074, 0.078), (0.6, 0.064, 0.066), (1.0, 0.056, 0.058),
        ], sides=8, bands=["skin", "skin"])
        H.loft(f"shin.{side}", kn + Vector((0, 0, 0.05)), kn + Vector((0, 0, -0.05)), [
            (0.0, 0.050, 0.052), (0.45, 0.058, 0.060, 0, 0.004), (1.0, 0.054, 0.056),
        ], sides=8, bands=["skin", "skin"], cap0="skin")
        H.loft(f"shin.{side}", kn, an + Vector((0, 0, 0.02)), [
            (0.0, 0.054, 0.057, 0, 0.005), (0.08, 0.056, 0.059, 0, 0.007), (0.30, 0.057, 0.065, 0, -0.010),
            (0.60, 0.047, 0.050), (0.90, 0.039, 0.041), (1.0, 0.038, 0.040),
        ], sides=8, bands=["skin"] * 5)
        # low sports sock above the shoe collar
        H.loft(f"shin.{side}", an + Vector((0, 0, 0.075)), an + Vector((0, 0, -0.02)), [
            (0.0, 0.041, 0.043), (0.12, 0.043, 0.045), (1.0, 0.043, 0.045),
        ], sides=8, bands=["c:x1", "c:x1"], cap0="c:x1")


def trousers():
    """Suit trousers: straight, a little slimmer than the jeans, pressed
    crease (painted), plain hem with a slight break over the shoe."""
    H.part("wear_trousers")
    _seat()
    for side in ("L", "R"):
        hp, kn, an = _leg(side)
        H.loft(f"thigh.{side}", hp + Vector((0, 0, 0.02)), kn + Vector((0, 0, -0.03)), [
            (0.0, 0.082, 0.094), (0.2, 0.089, 0.103, 0, 0.004), (0.5, 0.101, 0.100, 0, 0.004),
            (0.8, 0.091, 0.091), (1.0, 0.087, 0.089, 0, 0.006),
        ], sides=8, bands=["c:body"] * 4)
        H.loft(f"shin.{side}", kn + Vector((0, 0, 0.03)), an + Vector((0, 0, -0.028)), [
            (0.0, 0.087, 0.091, 0, 0.008), (0.08, 0.088, 0.092, 0, 0.010), (0.30, 0.084, 0.090, 0, -0.004),
            (0.60, 0.079, 0.081), (0.93, 0.083, 0.086), (1.0, 0.085, 0.090, 0, -0.004),
            (1.0, 0.077, 0.081), (0.84, 0.077, 0.081),
        ], sides=8, bands=["c:body"] * 4 + ["c:dark"] * 3)
        H.loft(f"shin.{side}", kn + Vector((0, 0, 0.06)), kn + Vector((0, 0, -0.05)), [
            (0.0, 0.070, 0.070), (0.45, 0.089, 0.093, 0, 0.004), (1.0, 0.083, 0.087),
        ], sides=8, bands=["c:body", "c:body"], cap0="c:body")


# ---------------------------------------------------------------- feet
def _shoe(side, height, rings, bands, cap1="c:dark"):
    _, _, an = _leg(side)
    x = an.x
    H.box(f"foot.{side}", (x, 0, 0.0), (x, 0, height), [(z / height,) + tuple(r) for z, *r in rings],
          bands, "c:x2", cap1)


def shoes():
    for side in ("L", "R"):
        # running shoes: thick foam midsole, rubber outsole, mesh upper
        H.part("wear_runners")
        _shoe(side, 0.112, [
            (0.000, 0.056, 0.146, 0, -0.052), (0.010, 0.059, 0.150, 0, -0.052), (0.036, 0.060, 0.150, 0, -0.052),
            (0.036, 0.055, 0.144, 0, -0.050), (0.062, 0.055, 0.135, 0, -0.046), (0.088, 0.050, 0.098, 0, -0.018),
            (0.112, 0.044, 0.072, 0, 0.004),
        ], ["c:x2", "c:x3", "c:x3", "c:body", "c:body", "c:body"])
        # sport shoes: low leather court trainers on a stitched cupsole
        H.part("wear_court")
        _shoe(side, 0.108, [
            (0.000, 0.057, 0.146, 0, -0.052), (0.026, 0.060, 0.150, 0, -0.052),
            (0.026, 0.056, 0.145, 0, -0.051), (0.054, 0.056, 0.136, 0, -0.047), (0.084, 0.052, 0.098, 0, -0.020),
            (0.108, 0.047, 0.074, 0, 0.003),
        ], ["c:x3", "c:x3", "c:body", "c:body", "c:body"])
        # skate shoes: wide, flat vulcanised gum sole with a foxing stripe, suede
        H.part("wear_skate")
        _shoe(side, 0.112, [
            (0.000, 0.062, 0.150, 0, -0.054), (0.018, 0.064, 0.153, 0, -0.054), (0.032, 0.064, 0.153, 0, -0.054),
            (0.032, 0.061, 0.148, 0, -0.052), (0.060, 0.061, 0.141, 0, -0.048), (0.090, 0.058, 0.104, 0, -0.020),
            (0.112, 0.055, 0.080, 0, 0.003),
        ], ["c:x3", "c:trim", "c:trim", "c:body", "c:body", "c:body"])
        # boots: leather lace-up work boots, lug sole, shaft on the shin
        H.part("wear_boots")
        _shoe(side, 0.13, [
            (0.000, 0.060, 0.150, 0, -0.054), (0.026, 0.062, 0.153, 0, -0.054),
            (0.026, 0.058, 0.147, 0, -0.052), (0.065, 0.058, 0.138, 0, -0.048), (0.098, 0.056, 0.104, 0, -0.024),
            (0.130, 0.054, 0.084, 0, -0.004),
        ], ["c:x2", "c:x2", "c:body", "c:body", "c:body"])
        _, _, an = _leg(side)
        H.loft(f"shin.{side}", an + Vector((0, 0, -0.01)), an + Vector((0, 0, 0.15)), [
            (0.0, 0.058, 0.068), (0.5, 0.055, 0.062), (0.92, 0.056, 0.061), (1.0, 0.057, 0.062),
            (1.0, 0.050, 0.055), (0.8, 0.050, 0.055),
        ], sides=8, bands=["c:sleeve", "c:sleeve", "c:trim", "c:dark", "c:dark"])
        # oxfords: black leather dress shoes, thin sole, sleek toe
        H.part("wear_oxfords")
        _shoe(side, 0.096, [
            (0.000, 0.054, 0.150, 0, -0.056), (0.012, 0.055, 0.152, 0, -0.056),
            (0.012, 0.052, 0.148, 0, -0.054), (0.042, 0.052, 0.140, 0, -0.050), (0.072, 0.048, 0.100, 0, -0.022),
            (0.096, 0.044, 0.072, 0, 0.002),
        ], ["c:x2", "c:x2", "c:body", "c:body", "c:body"])


# ---------------------------------------------------------------- head
def _fit_crown(z0, z1, rings, cy=0.004, margin=1.05):
    """Grows a hat's crown rings so the hair locks (built before the clothes,
    in the body part) stay inside it: the hat sits on the hair instead of the
    hair poking through. Rings are (t, rx, ry) along z0 -> z1."""
    hair = [v for v, b in zip(H.PARTS["body"][0], H.PARTS["body"][1]) if b == "head" and v.z > z0 - 0.005]
    top = max(v.z for v in hair)
    out = []
    for r in rings:
        t, rx, ry = r[:3]
        z = z0 + t * (z1 - z0)
        need = 0.0
        for v in hair:
            if v.z >= z - 0.012:
                need = max(need, math.hypot(v.x / rx, (v.y - cy) / ry))
        k = max(1.0, need * margin) if t < 0.999 else 1.0
        out.append((t, rx * k, ry * k) + tuple(r[3:]))
    return out, top


def hats():
    c = Vector((0, 0.004, 0))
    # baseball cap: six-panel crown, curved peak, button on top
    H.part("wear_cap")
    rings, top = _fit_crown(1.695, 1.83, [
        (0.15, 0.098, 0.116), (0.0, 0.100, 0.118), (0.0, 0.106, 0.124), (0.30, 0.106, 0.124),
        (0.60, 0.094, 0.112), (0.85, 0.066, 0.080), (1.0, 0.022, 0.026),
    ])
    H.loft("head", c + Vector((0, 0, 1.695)), c + Vector((0, 0, 1.83)), rings, sides=12, bands=["c:dark", "c:dark", "c:body", "c:body", "c:body", "c:body"], cap1="c:trim")
    front = rings[2][2] - 0.004
    H.box("head", (0, -front, 1.702), (0, -front - 0.095, 1.686), [
        (0.0, 0.092, 0.006), (0.55, 0.088, 0.006), (1.0, 0.066, 0.005),
    ], ["c:body2", "c:body2"], "c:body2", "c:body2")
    # beanie: ribbed knit, turned-up cuff
    H.part("wear_beanie")
    rings, _ = _fit_crown(1.685, 1.85, [
        (0.12, 0.096, 0.114), (0.0, 0.100, 0.118), (0.0, 0.110, 0.128), (0.24, 0.110, 0.128),
        (0.24, 0.104, 0.122), (0.45, 0.104, 0.122), (0.70, 0.090, 0.106), (0.88, 0.062, 0.074), (1.0, 0.025, 0.030),
    ])
    H.loft("head", c + Vector((0, 0, 1.685)), c + Vector((0, 0, 1.85)), rings, sides=12, bands=["c:dark", "c:rib", "c:rib", "c:rib", "c:body", "c:body", "c:body", "c:body"], cap1="c:body")
    # bucket hat: soft crown, brim sloping down all round
    H.part("wear_bucket")
    rings, _ = _fit_crown(1.715, 1.845, [
        (0.10, 0.100, 0.118), (0.0, 0.104, 0.122), (0.0, 0.108, 0.126), (0.70, 0.105, 0.121),
        (0.88, 0.097, 0.113), (1.0, 0.090, 0.106),
    ])
    H.loft("head", c + Vector((0, 0, 1.715)), c + Vector((0, 0, 1.845)), rings, sides=12, bands=["c:dark", "c:dark", "c:body", "c:body", "c:body"], cap1="c:body")
    bx, by = rings[2][1], rings[2][2]
    H.loft("head", c + Vector((0, 0, 1.718)), c + Vector((0, 0, 1.678)), [
        (0.0, bx, by), (1.0, bx + 0.058, by + 0.058), (1.0, bx + 0.054, by + 0.054), (0.0, bx - 0.004, by - 0.004),
    ], sides=12, bands=["c:body2", "c:body2", "c:dark"])


def _flatcap():
    """Flat cap: a low, soft crown pulled forward over a short stiff peak,
    the top sloping down to the front."""
    c = Vector((0, 0.004, 0))
    H.part("wear_flatcap")
    rings, _ = _fit_crown(1.70, 1.80, [
        (0.10, 0.100, 0.118), (0.0, 0.103, 0.121), (0.0, 0.108, 0.127), (0.45, 0.110, 0.131),
        (0.80, 0.104, 0.124), (1.0, 0.070, 0.086),
    ])
    H.loft("head", c + Vector((0, 0, 1.70)), c + Vector((0, 0, 1.80)), rings, sides=12,
           bands=["c:dark", "c:dark", "c:body", "c:body", "c:body"], cap1="c:body",
           zfun=lambda phi, ri: (-0.035 * max(0.0, -math.cos(phi)) - 0.010) if ri >= 3 else 0.0,
           rfun=lambda phi, ri: 1.0 + (0.10 * max(0.0, -math.cos(phi)) if ri >= 3 else 0.0))
    front = rings[2][2] - 0.002
    H.box("head", (0, -front, 1.708), (0, -front - 0.062, 1.690), [
        (0.0, 0.094, 0.005), (0.6, 0.086, 0.005), (1.0, 0.060, 0.004),
    ], ["c:body2", "c:body2"], "c:body2", "c:body2")


def glasses():
    """Rims round each eye (eyes at x +-0.027, z 1.668), a bridge over the
    nose and temples back to the ears."""
    for cut, lens in (("sunglasses", True), ("glasses", False)):
        H.part(f"wear_{cut}")
        y = -0.113
        for s in (1, -1):
            x = 0.031 * s
            hw, hh, t = 0.023, 0.015, 0.0035
            if lens:
                H.box("head", (x, y, 1.669 - hh), (x, y, 1.669 + hh), [(0, hw, 0.002), (1, hw + 0.002, 0.002)],
                      ["c:x1"], "c:x1", "c:x1")
            # rim: top bar (thicker), bottom bar, outer and inner sides
            H.box("head", (x - hw * s * 1.05, y, 1.669 + hh - 0.001), (x + hw * s * 1.08, y, 1.669 + hh + 0.001),
                  [(0, t, 0.004), (1, t, 0.004)], ["c:body"], "c:body", "c:body")
            H.box("head", (x - hw * s, y, 1.669 - hh), (x + hw * s, y, 1.669 - hh),
                  [(0, 0.0025, 0.0035), (1, 0.0025, 0.0035)], ["c:body"], "c:body", "c:body")
            for e in (-1, 1):
                H.box("head", (x + e * hw, y, 1.669 - hh), (x + e * hw, y, 1.669 + hh),
                      [(0, 0.0025, 0.0035), (1, 0.0025, 0.0035)], ["c:body"], "c:body", "c:body")
            # temple from the hinge back to the ear
            H.box("head", (0.056 * s, y + 0.004, 1.680), (0.087 * s, 0.0, 1.674),
                  [(0, 0.0025, 0.004), (1, 0.0025, 0.0035)], ["c:body"], "c:body", "c:body")
        H.box("head", (-0.009, y, 1.676), (0.009, y, 1.676), [(0, 0.003, 0.003), (1, 0.003, 0.003)],
              ["c:body"], "c:body", "c:body")
