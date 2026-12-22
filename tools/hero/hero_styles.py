"""Three stylized takes on the protagonist, for Antonio to pick from.

    python tools/hero/hero_styles.py <repo_root> <A|B|C> <out.glb>

  A  angular: late-90s hard planes, heroic V build, eyes under a heavy brow
  B  street:  ink outline, two-tone cel shading, oversized parka, big hair
  C  chunky:  toy-like, big head, hands and shoes, puffer jacket

No painted textures: every polygon is one flat colour, picked from a small
ramp by the way it faces, so the drawing is in the shapes. All three use the
game's rig, so every animation, gun and vehicle pose works on them.
"""
import math
import os
import sys

ROOT, STYLE, OUT = os.path.abspath(sys.argv[1]), sys.argv[2], os.path.abspath(sys.argv[3])
sys.argv = ["x", ROOT]
sys.path.insert(0, os.path.join(ROOT, "tools", "hero"))
import bpy  # noqa: E402,F401
from mathutils import Vector  # noqa: E402
from PIL import Image  # noqa: E402
import build_hero as H  # noqa: E402
import hero_v2 as V2  # noqa: E402
import wear as W  # noqa: E402

W.H = V2.H = H
V2.W = W
V = Vector

# ---------------------------------------------------------------- palette
COL = {
    "skin": (.80, .575, .45), "hair": (.145, .105, .095), "beard": (.60, .44, .26), "lip": (.62, .33, .28),
    "white": (.93, .91, .86), "ink": (.055, .05, .07), "iris": (.33, .20, .11), "denim": (.17, .245, .38), "denim2": (.33, .42, .55),
    "shoe": (.085, .085, .10), "sole": (.27, .27, .30), "steel": (.70, .73, .77), "belt": (.24, .15, .10), "tee": (.13, .13, .15),
    "j1": (.15, .16, .185), "j2": (.25, .285, .32), "j3": (.85, .38, .10), "j4": (.09, .095, .115),
}
if STYLE == "B":
    COL.update(j1=(.13, .13, .16), j2=(.86, .82, .73), j3=(.95, .43, .10), j4=(.075, .075, .09), sole=(.88, .85, .78), denim=(.165, .27, .47))
if STYLE == "C":
    COL.update(j1=(.11, .25, .285), j2=(.145, .32, .355), j3=(.95, .52, .14), j4=(.08, .12, .14), sole=(.80, .77, .70), beard=(.62, .45, .26))
NAMES = list(COL)
RAMP = {"A": (.52, .74, .92, 1.08, 1.24), "B": (.58, .58, 1.0, 1.0, 1.10), "C": (.74, .87, 1.0, 1.07, 1.14)}[STYLE]
SUN = V((-.38, -.62, .69)).normalized()


def ramp_png(path):
    im = Image.new("RGB", (256, 256))
    for i, n in enumerate(NAMES):
        for k, f in enumerate(RAMP):
            cool = max(0.0, 1 - f)
            r, g, b = COL[n]
            c = (r * f * (1 - .10 * cool), g * f, b * f * (1 + .30 * cool) + .012 * cool)
            im.paste(tuple(max(0, min(255, int(v * 255))) for v in c), (i * 10, k * 10, i * 10 + 10, k * 10 + 10))
    im.save(path)


def uv(col, n):
    if isinstance(col, tuple):            # (name, fixed level)
        col, k = col
    else:
        d = n.dot(SUN)
        k = 0 if d < -.45 else 1 if d < -.02 else 2 if d < .42 else 3 if d < .80 else 4
    return ((NAMES.index(col) * 10 + 5) / 256, 1 - (k * 10 + 5) / 256)


# ---------------------------------------------------------------- polygons
def face(pts, w, col, ref=None, smooth=False):
    """One flat polygon, wound to face away from `ref`."""
    pts = [V(p) for p in pts]
    n = V((0, 0, 0))
    for i in range(1, len(pts) - 1):
        n += (pts[i] - pts[0]).cross(pts[i + 1] - pts[0])
    if n.length < 1e-10:
        return
    n.normalize()
    ws = w if isinstance(w, list) else [w] * len(pts)
    c = sum(pts, V((0, 0, 0))) / len(pts)
    if ref is not None and n.dot(c - V(ref)) < 0:
        pts, ws, n = pts[::-1], ws[::-1], -n
    b = len(H.verts)
    H.verts.extend(pts)
    H.vbone.extend(ws)
    H.faces.append(list(range(b, b + len(pts))))
    H.fuv.append([uv(col, n)] * len(pts))
    H.fsmooth.append(smooth)
    H.fmat.append(0)


def loft(rings, w, col, cap0=None, cap1=None, closed=True, tri=False, ref=None):
    """rings of points; w(r, c) weights; col(r, c) colours (or constants)."""
    n = len(rings[0])
    cen = [sum((V(p) for p in r), V((0, 0, 0))) / n for r in rings]
    W_ = w if callable(w) else (lambda r, c: w)
    C_ = col if callable(col) else (lambda r, c: col)
    for r in range(len(rings) - 1):
        ce = ref or (cen[r] + cen[r + 1]) / 2
        for c in range(n if closed else n - 1):
            d = (c + 1) % n
            q = [(r, c), (r + 1, c), (r + 1, d), (r, d)]
            P = [rings[a][b] for a, b in q]
            ws = [W_(a, b) for a, b in q]
            if tri:                       # split across the shorter diagonal: sharper planes
                a = (V(P[0]) - V(P[2])).length <= (V(P[1]) - V(P[3])).length
                for t in (((0, 1, 2), (0, 2, 3)) if a else ((0, 1, 3), (1, 2, 3))):
                    face([P[i] for i in t], [ws[i] for i in t], C_(r, c), ce)
            else:
                face(P, ws, C_(r, c), ce)
    for cap, r, o in ((cap0, 0, 1), (cap1, len(rings) - 1, -2)):
        if cap:
            other = cen[1] if r == 0 else cen[-2]
            face(rings[r], [W_(r, c) for c in range(n)], cap, other)


def ring(cx, cy, z, rx, ry, n, sq=1.0, off=0.0, warp=None):
    """Horizontal ring, 0 = the front, going to his left. sq < 1 = boxier."""
    out = []
    for k in range(n):
        a = 2 * math.pi * (k + off) / n
        s, c = math.sin(a), math.cos(a)
        p = V((cx + rx * math.copysign(abs(s) ** sq, s), cy - ry * math.copysign(abs(c) ** sq, c), z))
        out.append(warp(p, a) if warp else p)
    return out


def box(p0, p1, w0, w1, bone, col, up=(0, 1, 0), cap=True):
    """Tapered bar p0 -> p1; w = (half across, half along `up`)."""
    p0, p1 = V(p0), V(p1)
    d = (p1 - p0).normalized()
    u = (V(up) - d * V(up).dot(d)).normalized()
    s = d.cross(u)
    R = [[p + s * (a * w[0]) + u * (b * w[1]) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for p, w in ((p0, w0), (p1, w1))]
    loft(R, bone, col, col if cap else None, col if cap else None)


# ---------------------------------------------------------------- head
CFG = {
    "A": dict(head=(1.12, 1.10, 1.12), hand=1.22, shoe=(1.20, 1.12, 1.18), n=10, sq=.82),
    "B": dict(head=(1.24, 1.20, 1.22), hand=1.10, shoe=(1.26, 1.14, 1.35), n=12, sq=.92),
    "C": dict(head=(1.50, 1.40, 1.36), hand=1.45, shoe=(1.42, 1.18, 1.45), n=14, sq=.90),
}[STYLE]
PIV = V((0, .005, 1.552))


def hd(p):
    s = CFG["head"]
    return V((PIV.x + (p[0] - PIV.x) * s[0], PIV.y + (p[1] - PIV.y) * s[1], PIV.z + (p[2] - PIV.z) * s[2]))


HROWS = {   # z, half width, front y, back y, jaw tilt
    "A": [(1.772, .036, -.045, .055, 0), (1.746, .066, -.078, .088, 0), (1.703, .077, -.094, .101, 0), (1.686, .079, -.101, .101, 0),
          (1.670, .0755, -.087, .099, 0), (1.642, .078, -.092, .090, .03), (1.614, .073, -.092, .076, .11), (1.586, .066, -.092, .060, .20),
          (1.562, .048, -.097, .046, .28), (1.546, .030, -.088, .036, .30)],
    "B": [(1.772, .036, -.045, .055, 0), (1.746, .066, -.078, .088, 0), (1.700, .078, -.093, .101, 0), (1.670, .078, -.092, .099, 0),
          (1.640, .076, -.091, .090, .03), (1.612, .067, -.089, .076, .12), (1.584, .056, -.087, .060, .20), (1.560, .040, -.085, .044, .27),
          (1.546, .024, -.077, .034, .29)],
    "C": [(1.772, .040, -.048, .058, 0), (1.746, .068, -.080, .090, 0), (1.700, .080, -.094, .101, 0), (1.670, .082, -.094, .099, 0),
          (1.640, .083, -.093, .092, .02), (1.612, .081, -.092, .080, .08), (1.584, .074, -.090, .066, .15), (1.562, .060, -.086, .050, .20),
          (1.546, .042, -.074, .038, .22)],
}[STYLE]
ANG = [0, 24, 50, 76, 104, 142, 180]
ANG = ANG + [-a for a in ANG[-2:0:-1]]


def _row(z):
    R = HROWS
    for a, b in zip(R, R[1:]):
        if b[0] <= z <= a[0]:
            t = (a[0] - z) / (a[0] - b[0])
            return [x + (y - x) * t for x, y in zip(a, b)]
    return list(R[0] if z > R[0][0] else R[-1])


def surf(deg, z, out=0.0):
    """Point on the head (unscaled) at an angle from the face's middle."""
    z0, w, f, b, k = _row(z)
    a = math.radians(deg)
    s, c = math.sin(a), math.cos(a)
    y = -(-f) * c ** .72 if c >= 0 else b * abs(c) ** .9
    x = w * math.copysign(abs(s) ** .92, s)
    r = math.hypot(x, y) + 1e-9
    return V((x + out * x / r, y + out * y / r, z + k * (y - f)))


def fy(x, z):
    """Depth of the face at (x, z)."""
    lo, hi = 0.0, 80.0
    for _ in range(30):
        m = (lo + hi) / 2
        if surf(m, z).x < abs(x):
            lo = m
        else:
            hi = m
    return surf(lo, z).y


def decal(pts, col, off, mirror=True):
    for s in ((1, -1) if mirror else (1,)):
        P = [hd((s * x, fy(x, z) - off, z)) for x, z in pts]
        face(P, "head", col, (0, .05, P[0].z))


def slab(pts, col, off, thick, mirror=True):
    """A raised flat shape on the face (brows, moustache)."""
    for s in ((1, -1) if mirror else (1,)):
        back = [hd((s * x, fy(x, z) - off, z)) for x, z in pts]
        front = [hd((s * x, fy(x, z) - off - thick, z)) for x, z in pts]
        loft([back, front], "head", col, None, col)


def head():
    H.part("body")
    rows = [[hd(surf(a, r[0])) for a in ANG] for r in HROWS]
    loft(rows, "head", lambda r, c: ("hair", 1) if r == 0 or (r == 1 and 2 <= c <= 9) else "skin", ("hair", 1), "skin", tri=STYLE == "A")
    for s in (1, -1):
        e = {"A": 1.0, "B": .95, "C": 1.25}[STYLE]
        c = V((.076 * s, .014, 1.650))
        prof = [(-.012, .020), (.010, .026), (.016, .004), (.002, -.024), (-.012, -.014)]
        inner = [hd(c + V((0, y * e, z * e))) for y, z in prof]
        outer = [hd(c + V((.013 * s * e, y * e * 1.1 + .006, z * e * 1.08))) for y, z in prof]
        loft([inner, outer], "head", "skin", None, ("skin", 1))
    # nose
    z0, z1, hw, dp = {"A": (1.680, 1.622, .0155, .030), "B": (1.664, 1.627, .0095, .020), "C": (1.662, 1.618, .0215, .034)}[STYLE]
    f0, f1 = fy(0, z0), fy(0, z1)
    top, tip, base = V((0, f0 - .002, z0)), V((0, f1 - dp, z1 + (.010 if STYLE != "C" else .014))), V((0, f1 - dp * .35, z1))
    if STYLE == "C":
        loft([[hd(V((hw * k * math.sin(t), fy(0, 1.636) - .004 - y, 1.636 + hw * k * .85 * math.cos(t)))) for t in [i * math.pi / 4 for i in range(8)]]
              for k, y in ((.75, 0), (1.0, .010), (.85, .023), (.40, .031))], "head", "skin", None, "skin", ref=hd((0, -.08, 1.636)))
    else:
        b2 = .006 if STYLE == "A" else .003
        for s in (1, -1):
            wing, brow = V((s * hw, fy(hw, z1) - .002, z1 + .002)), V((s * b2, f0 + .001, z0))
            ref = hd((0, -.05, 1.65))
            face([hd(brow), hd(wing), hd(tip)], "head", "skin", ref)
            face([hd(top), hd(brow), hd(tip)], "head", ("skin", 4), ref)
            face([hd(wing), hd(base), hd(tip)], "head", ("skin", 0), ref)
    eyes()
    beard()


def eyes():
    if STYLE == "A":        # slits in the shadow of the brow
        decal([(.012, 1.681), (.050, 1.681), (.054, 1.668), (.040, 1.660), (.016, 1.661)], ("skin", 0), .0012)
        decal([(.0150, 1.6640), (.020, 1.6725), (.043, 1.6750), (.049, 1.6700), (.040, 1.6625), (.022, 1.6605)], "white", .0036)
        decal([(.0265, 1.6605), (.0265, 1.6735), (.0375, 1.6745), (.0375, 1.6625)], ("ink", 2), .0056)
        slab([(.007, 1.676), (.010, 1.687), (.050, 1.694), (.058, 1.683), (.046, 1.683)], "hair", .001, .0075)
        decal([(.045, 1.652), (.066, 1.650), (.055, 1.628), (.043, 1.618)], ("skin", 1), .0010)     # cheek plane
    elif STYLE == "B":      # sharp drawn eyes, heavy upper lid
        decal([(.0150, 1.655), (.0185, 1.670), (.034, 1.6765), (.0510, 1.672), (.0465, 1.656), (.032, 1.6505)], "white", .0015)
        decal([(.0265, 1.6515), (.0245, 1.6635), (.0265, 1.6755), (.0390, 1.6755), (.0410, 1.6635), (.0390, 1.6525)], "iris", .0026)
        decal([(.0295, 1.6555), (.0295, 1.6715), (.0365, 1.6715), (.0365, 1.6555)], ("ink", 2), .0036)
        decal([(.0355, 1.6665), (.0355, 1.6720), (.0405, 1.6720), (.0405, 1.6665)], ("white", 4), .0046)
        slab([(.0125, 1.6640), (.0170, 1.6745), (.0340, 1.6815), (.0580, 1.6790), (.0530, 1.6710), (.0340, 1.6760), (.0200, 1.6700)], ("ink", 2), .002, .002)
        slab([(.0100, 1.6880), (.0120, 1.6950), (.0400, 1.7030), (.0590, 1.6965), (.0400, 1.6965)], ("hair", 2), .001, .004)
    else:                   # toy: simple dark pupils, half lids, slab brows
        E = lambda rx, rz, cx=.032, cz=1.6640: [(cx + rx * math.sin(i * math.pi / 5), cz + rz * math.cos(i * math.pi / 5)) for i in range(10)]  # noqa: E731
        decal(E(.0160, .0165), "white", .0020)
        decal(E(.0085, .0100, .0300, 1.6610), ("ink", 2), .0032)
        decal(E(.0026, .0030, .0325, 1.6650), ("white", 4), .0042)
        slab([(.0145, 1.6665), (.0165, 1.6780), (.0320, 1.6840), (.0480, 1.6780), (.0505, 1.6665)], ("skin", 1), .0026, .0030)
        slab([(.0100, 1.6840), (.0110, 1.6970), (.0540, 1.7020), (.0600, 1.6880), (.0480, 1.6880)], "hair", .001, .0110)


def beard():
    D = {"A": dict(off=.007, chin=.014, fwd=.006, side=1.668, mid=1.6125, cheek=1.622, corner=1.606),
         "B": dict(off=.008, chin=.008, fwd=.006, side=1.672, mid=1.6085, cheek=1.626, corner=1.604),
         "C": dict(off=.018, chin=.034, fwd=.014, side=1.668, mid=1.6120, cheek=1.632, corner=1.612)}[STYLE]
    degs = [-94, -76, -52, -34, -16, 0, 16, 34, 52, 76, 94]
    top = {94: D["side"] + .004, 76: D["side"] - .008, 52: D["cheek"], 34: D["corner"], 16: D["mid"], 0: D["mid"] - .002}
    zb = HROWS[-1][0]
    rows = []
    for q in (0, .10, .42, .74, 1.0):
        row = []
        for d in degs:
            t = top[abs(d)]
            z = t + (zb - t) * q
            f = max(0, math.cos(math.radians(d)))
            o = D["off"] * (.15 if q == 0 else 1.0 if q < .9 else .55) * (1.0 if abs(d) < 90 else .3)
            p = surf(d, z, o)
            p.z -= D["chin"] * q ** 2 * f ** 2 + (.004 * (1 if degs.index(d) % 2 else -1) * q if STYLE != "C" else 0)
            p.y -= D["fwd"] * q * f ** 3
            row.append(hd(p))
        rows.append(row)
    ref = hd((0, 0, 1.61))
    loft(rows, "head", "beard", closed=False, tri=STYLE == "A", ref=ref)
    # under the chin
    under = hd(V((0, -.030, zb - D["chin"] * .3)))
    for a, b in zip(rows[-1], rows[-1][1:]):
        face([a, b, under], "head", ("beard", 0), ref)
    o = D["off"]
    if STYLE == "A":
        slab([(0, 1.6205), (.015, 1.6185), (.034, 1.6020), (.030, 1.5950), (.014, 1.6085), (0, 1.6090)], "beard", o * .3, .0085)
        decal([(0, 1.6060), (.022, 1.6030), (.018, 1.5985), (0, 1.5985)], ("ink", 2), o + .0010)
        decal([(0, 1.5985), (.015, 1.5985), (.010, 1.5930), (0, 1.5925)], "lip", o + .0014)
    elif STYLE == "B":
        slab([(0, 1.6170), (.014, 1.6165), (.030, 1.6050), (.028, 1.6000), (.012, 1.6095), (0, 1.6100)], "beard", o * .3, .0050)
        decal([(0, 1.6040), (.020, 1.6050), (.018, 1.6020), (0, 1.6010)], ("ink", 2), o + .0020)
    else:
        slab([(0, 1.6215), (.018, 1.6230), (.044, 1.6060), (.040, 1.5960), (.020, 1.6010), (0, 1.6070)], ("beard", 4), o * .4, .0170)
        decal([(0, 1.6040), (.018, 1.6000), (.014, 1.5945), (0, 1.5940)], ("ink", 2), o + .0020)


# ---------------------------------------------------------------- hair
def hair():
    """A few big wedges falling from a middle parting."""
    H.part("body")
    # scalp shell so nothing shows between the wedges
    for s in (1, -1):
        for a0, a1 in [(i / 8, (i + 1) / 8) for i in range(8)]:
            A, _ = V2._hair_path(a0, 5, .003, s, drop=-.030)
            B, _ = V2._hair_path(a1, 5, .003, s, drop=-.030)
            for i in range(4):
                face([hd(A[i]), hd(A[i + 1]), hd(B[i + 1]), hd(B[i])], "head", ("hair", 1), hd((0, .005, 1.66)))
    #        place, half width, lift, extra length, tip flick, bend
    locks = {
        "A": [(.06, .085, .016, -.012, .020, .02), (.21, .095, .017, .002, .010, .03), (.38, .10, .016, .004, .008, .02),
              (.56, .10, .017, .004, .012, 0), (.74, .10, .016, .010, .010, 0), (.92, .10, .017, .002, .014, 0),
              (.12, .055, .024, -.040, .020, .04), (.46, .06, .023, -.034, .016, .02), (.80, .06, .023, -.034, .016, 0)],
        "B": [(.04, .085, .026, .026, .050, .03), (.18, .10, .030, .008, .045, .05), (.36, .11, .028, .022, .040, .03),
              (.55, .11, .032, .006, .050, 0), (.74, .11, .028, .026, .045, 0), (.93, .10, .032, .012, .055, 0),
              (.10, .060, .046, -.030, .060, .06), (.42, .070, .044, -.026, .055, .03), (.66, .070, .044, -.030, .060, 0), (.88, .065, .044, -.026, .060, 0)],
        "C": [(.07, .125, .024, -.022, .020, .03), (.29, .145, .026, -.010, .016, .02), (.54, .15, .025, -.004, .020, 0),
              (.80, .15, .026, .002, .020, 0), (.98, .08, .025, .004, .022, 0)],
    }[STYLE]
    curtains()
    n = 6
    for s in (1, -1):
        for a, wa, lift, drop, flick, bend in locks:
            rows = []
            for r in range(n):
                t = r / (n - 1)
                k = (.75 + .25 * min(1, 3 * t)) * (1 - max(0, (t - .5) / .5) ** 1.5 * .96)
                row = []
                for u, up in ((-1, .10), (-.35, 1.0), (.45, .85), (1, .10), (0, -.3)):
                    aa = min(1.0, max(0.0, a + bend * t * t + u * wa * k))
                    row.append(hd(V2._hair_path(aa, n, max(.0, lift * (up if k > .1 else .5)), s, drop, flick)[0][r]))
                rows.append(row)
            loft(rows, "head", "hair", None, "hair", tri=STYLE == "A")


def sweep(path, widths, thick):
    """A thick curved lock through (angle, z, distance off the head) points."""
    P = [surf(d, min(z, 1.772), o) + V((0, 0, max(0, z - 1.772))) for d, z, o in path]
    for s in (1, -1):
        rows = []
        for i, (p, w) in enumerate(zip(P, widths)):
            t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            out = (p - V((0, .010, 1.665))).normalized()
            out = (out - t * out.dot(t)).normalized()
            sd = t.cross(out)
            th = thick * min(1, w / .012)
            row = [p + sd * w, p + sd * w * .35 + out * th, p - sd * w * .45 + out * th * .8, p - sd * w, p - out * th * .4]
            rows.append([hd((s * q.x, q.y, q.z)) for q in row])
        loft(rows, "head", "hair", "hair", "hair", tri=STYLE == "A")


def curtains():
    """The fringe: parted in the middle and swept down either temple."""
    if STYLE == "A":
        sweep([(3, 1.782, -.004), (12, 1.768, .012), (30, 1.742, .016), (50, 1.708, .015), (63, 1.672, .014), (66, 1.640, .018)], [.012, .024, .027, .023, .014, .001], .011)
        sweep([(3, 1.786, -.022), (30, 1.776, .010), (62, 1.744, .017), (80, 1.700, .015), (88, 1.655, .016), (92, 1.625, .022)], [.014, .028, .030, .025, .016, .001], .012)
        sweep([(4, 1.774, .000), (14, 1.752, .014), (24, 1.728, .015), (30, 1.704, .020)], [.006, .012, .010, .001], .008)
    elif STYLE == "B":
        sweep([(3, 1.790, -.002), (12, 1.792, .020), (30, 1.768, .034), (48, 1.722, .036), (58, 1.672, .032), (56, 1.622, .034)], [.012, .026, .031, .028, .018, .001], .014)
        sweep([(3, 1.794, -.020), (34, 1.796, .020), (66, 1.762, .038), (80, 1.706, .038), (84, 1.650, .036), (78, 1.590, .044)], [.014, .030, .034, .030, .020, .001], .015)
        sweep([(4, 1.782, .004), (14, 1.766, .022), (25, 1.736, .026), (30, 1.692, .026)], [.007, .014, .012, .001], .009)
        sweep([(10, 1.796, -.03), (60, 1.800, .010), (98, 1.764, .038), (108, 1.700, .040), (112, 1.640, .050)], [.014, .030, .034, .026, .001], .014)
    else:
        sweep([(3, 1.786, -.004), (14, 1.780, .016), (34, 1.752, .024), (54, 1.716, .022), (66, 1.682, .018)], [.014, .032, .036, .030, .010], .018)
        sweep([(3, 1.790, -.024), (36, 1.784, .012), (72, 1.746, .024), (90, 1.700, .022), (98, 1.660, .020)], [.016, .034, .038, .032, .012], .018)


# ---------------------------------------------------------------- body
def neck():
    r = {"A": (.074, .068), "B": (.054, .054), "C": (.070, .066)}[STYLE]
    R = [ring(0, .012 - .006 * i, z, r[0] * k, r[1] * k, 8, .9) for i, (z, k) in enumerate(((1.43, 1.15), (1.50, 1.0), (1.60, .95)))]
    loft(R, lambda i, c: ("chest", {"chest": .4, "neck": .6}, "head")[i], "skin")


def tw(z, a=0.0, hem=.80):
    f = W._thigh_follow([z], hem)(a + math.pi, 0) if z < .92 else None
    if f:                                 # ring() starts at the front; _thigh_follow at the back
        f = {"hips": f["hips"], "thigh.L": f["thigh.L"], "thigh.R": f["thigh.R"]}
        if math.sin(a) > 0 and f["thigh.L"] < f["thigh.R"] or math.sin(a) < 0 and f["thigh.R"] < f["thigh.L"]:
            f["thigh.L"], f["thigh.R"] = f["thigh.R"], f["thigh.L"]
        return f
    return W._trunk_weight(z)


def jacket():
    H.part("wear_top")
    T = {
        "A": [(.885, .196, .142, 0), (.925, .198, .143, 0), (.935, .204, .150, 0), (1.02, .178, .132, 0), (1.12, .190, .140, 0),
              (1.22, .226, .164, -.008), (1.315, .262, .186, -.018), (1.385, .262, .164, -.008), (1.445, .212, .122, .002), (1.49, .125, .098, .006)],
        "B": [(.745, .232, .176, 0), (.785, .246, .190, 0), (.90, .244, .188, 0), (1.02, .236, .180, 0), (1.14, .232, .172, -.002),
              (1.25, .238, .170, -.006), (1.345, .250, .164, -.006), (1.42, .240, .140, 0), (1.468, .185, .118, .004), (1.50, .125, .10, .006)],
        "C": [(.855, .196, .150, 0), (.885, .232, .186, 0), (.945, .248, .204, 0), (.990, .216, .172, 0), (1.035, .256, .210, 0), (1.085, .256, .208, 0),
              (1.125, .220, .172, 0), (1.170, .266, .212, -.004), (1.220, .266, .208, -.006), (1.260, .230, .172, -.006), (1.305, .270, .200, -.008),
              (1.365, .262, .180, -.004), (1.425, .225, .146, 0), (1.480, .130, .108, .004)],
    }[STYLE]
    n = {"A": 10, "B": 12, "C": 14}[STYLE]
    off = .5 if STYLE == "A" else 0
    R = [ring(0, cy, z, rx, ry, n, CFG["sq"], off) for z, rx, ry, cy in T]
    hem = T[0][0]
    w = lambda r, c: tw(T[r][0], 2 * math.pi * (c + off) / n, hem)  # noqa: E731

    def col(r, c):
        z = (T[r][0] + T[r + 1][0]) / 2
        a = abs(((c + off + .5) / n * 360 + 180) % 360 - 180)      # 0 front .. 180 back
        if STYLE == "A":
            if z < .93:
                return "j4"
            if z > 1.35 or (z > 1.26 and (a < 40 or a > 130)):
                return "j2"
            return "j4" if 60 < a < 120 and z < 1.27 else "j1"
        if STYLE == "B":
            if z < .78:
                return "j4"
            if 1.19 < z < 1.30:
                return "j2"
            return "j1"
        return "j4" if z < .87 else "j2" if z > 1.27 else "j1"
    loft(R, w, col, None, "j4", tri=STYLE == "A")
    # dark inside of the hem
    IN = [ring(0, 0, hem + dz, T[0][1] - .010, T[0][2] - .010, n, CFG["sq"], off) for dz in (0, .06)]
    loft([R[0], IN[0]], lambda r, c: w(0, c), ("j4", 0), ref=(0, 0, 2))
    loft(IN, lambda r, c: w(0, c), ("j4", 0))
    front = lambda z: min(p.y for t0, t1, r0, r1 in zip(T, T[1:], R, R[1:]) if t0[0] <= z <= t1[0] for p in  # noqa: E731
                          [r0[0].lerp(r1[0], (z - t0[0]) / (t1[0] - t0[0]))])

    def strip(x0, x1, z0, z1, colr, th=.007, m=7):
        """A raised vertical band on the front, following the chest."""
        zs = sorted({z0, z1, *(t[0] for t in T if z0 + .004 < t[0] < z1 - .004)})
        rows = [[V((x0, front(z) + .004, z)), V((x0, front(z) - th, z)), V((x1, front(z) - th, z)), V((x1, front(z) + .004, z))] for z in zs]
        loft(rows, lambda r, c: tw(zs[r], 0, hem), colr, colr, colr)
    if STYLE == "A":
        strip(-.007, .007, .89, 1.42, "j3", .009)
        strip(-.022, -.011, .94, 1.40, "j4", .006)
        # chest rig pouch, shoulder tabs
        for x, z0, z1 in ((.095, 1.20, 1.305),):
            box((x, -.170, z0), (x, -.184, z1), (.040, .016), (.043, .018), "chest", "j2")
            box((x, -.194, z1 - .012), (x, -.195, z1 + .002), (.045, .010), (.045, .010), "chest", "j4")
    elif STYLE == "B":
        strip(-.022, .022, .755, 1.38, "j4", .010)
        strip(-.004, .004, .79, 1.36, "j3", .015)
        for s in (1, -1):                  # big cargo pockets
            box((s * .128, -.162, .835), (s * .128, -.158, .965), (.060, .026), (.060, .026), "hips", "j4")
            box((s * .128, -.186, .950), (s * .128, -.184, .985), (.066, .010), (.064, .008), "hips", "j2")
    else:
        strip(-.012, .012, .870, 1.40, "j3", .006, 12)
    collar(T)
    for side in ("L", "R"):
        sleeve(side)


def collar(T):
    P = {"A": [(1.455, .118, .108), (1.505, .108, .100), (1.560, .118, .112)],
         "B": [(1.460, .125, .112), (1.505, .130, .120), (1.545, .148, .140)],
         "C": [(1.440, .135, .122), (1.475, .165, .152), (1.515, .165, .152), (1.545, .140, .128)]}[STYLE]
    n, gap = 11, math.radians({"A": 24, "B": 30, "C": 16}[STYLE])
    drop = {"A": .060, "B": .075, "C": .040}[STYLE]

    def rr(z, rx, ry, inn=0.0):
        out = []
        for k in range(n):
            a = gap + (2 * math.pi - 2 * gap) * k / (n - 1)
            f = max(0, math.cos(a)) ** 1.5
            out.append(V(((rx - inn) * math.sin(a), .006 - (ry - inn) * math.cos(a), z - drop * f * (z - 1.43) / .1)))
        return out
    outer = [rr(*p) for p in P]
    inner = [rr(*p, .016) for p in P]
    c1 = {"A": "j4", "B": "j1", "C": "j2"}[STYLE]
    ref = (0, 0, 1.48)
    loft(outer, "chest", c1, closed=False, ref=ref)
    lining = "j3" if STYLE != "A" else ("j4", 0)
    for a, b in zip(inner, inner[1:]):
        for k in range(n - 1):
            q = [a[k], b[k], b[k + 1], a[k + 1]]
            c = sum(q, V((0, 0, 0))) / 4
            face(q, "chest", lining, c * 1.5 - V((0, 0, .5 * 1.48)))
    for k in range(n - 1):
        face([outer[-1][k], outer[-1][k + 1], inner[-1][k + 1], inner[-1][k]], "chest", c1, ref)
    for k in (0, n - 1):
        for i in range(len(P) - 1):
            face([outer[i][k], outer[i + 1][k], inner[i + 1][k], inner[i][k]], "chest", lining, (0, .1, 1.48))
    # T-shirt in the opening
    z1 = P[0][0] + .012
    y = -T[-2][2] * .86
    face([(-.040, y + .010, z1), (.040, y + .010, z1), (.022, y - .022, 1.405), (0, y - .030, 1.385), (-.022, y - .022, 1.405)], "chest", "tee", (0, .2, 1.4))
    if STYLE == "B":                      # hood hanging on the back, orange inside
        H0 = [[V((x * k, y0, z0)) for x in (-.125, -.075, 0, .075, .125)] for k, y0, z0 in
              ((1.0, .105, 1.520), (1.15, .175, 1.500), (1.05, .225, 1.420), (.70, .215, 1.300), (.25, .165, 1.250))]
        for r in H0:
            r[0].y -= .055
            r[-1].y -= .055
        loft(H0, "chest", "j1", closed=False, ref=(0, 0, 1.40))
        I0 = [[V((x * .9, y0, z0)) for x in (-.125, -.075, 0, .075, .125)] for y0, z0 in ((.105, 1.535), (.165, 1.512))]
        for r in I0:
            r[0].y -= .055
            r[-1].y -= .055
        loft(I0, "chest", "j3", closed=False, ref=(0, .1, 1.0))


def sleeve(side):
    sh, el, wr = W._arm(side)
    end = wr + (wr - el) * .03
    te = (el - sh).length / (end - sh).length
    d, ex, ey = H._frame(sh, end)
    ln = (end - sh).length
    S = {
        "A": [(-.10, .034, .040), (-.055, .078, .084), (.03, .104, .108), (.16, .098, .102), (.24, .084, .090), (.40, .070, .076), (.52, .062, .068),
              (.60, .074, .080), (.72, .068, .072), (.82, .054, .058), (.84, .060, .064), (.895, .058, .062)],
        "B": [(-.09, .040, .048), (-.04, .082, .090), (.08, .100, .106), (.22, .102, .108), (.30, .102, .108), (.50, .098, .104), (.66, .110, .114), (.79, .108, .112),
              (.835, .066, .070), (.895, .062, .066)],
        "C": [(-.10, .040, .046), (-.05, .092, .100), (.03, .112, .118), (.12, .110, .116), (.18, .082, .088), (.24, .112, .118), (.34, .110, .116), (.40, .080, .086),
              (.46, .106, .112), (.56, .104, .110), (.62, .076, .082), (.68, .100, .106), (.78, .098, .102), (.83, .062, .066), (.885, .060, .064)],
    }[STYLE]
    n = {"A": 8, "B": 10, "C": 12}[STYLE]
    sgn = 1 if side == "L" else -1
    R, ws = [], []
    for t, rx, ry in S:
        lean = -.022 * sgn * max(0, min(1, (.03 - t) / .12))
        R.append([sh + d * (t * ln) + ex * (lean + rx * math.sin(a)) + ey * (ry * math.cos(a)) for a in [2 * math.pi * (k + .5) / n for k in range(n)]])
        w = W._limb_weights(t, te)
        ws.append({(q if q == "chest" else f"{q}.{side}"): v for q, v in w.items()} if isinstance(w, dict) else f"{w}.{side}")

    def col(r, c):
        t = (S[r][0] + S[r + 1][0]) / 2
        if STYLE == "A":
            return "j2" if t < .16 else "j3" if t < .24 else "j4" if t > .83 or .5 < t < .60 else "j1"
        if STYLE == "B":
            return "j2" if .22 < t < .30 else "j4" if t > .82 else "j1"
        return "j2" if t < .16 else "j4" if t > .82 else "j1"
    loft(R, lambda r, c: ws[r], col, col(0, 0), ("j4", 0), tri=STYLE == "A")


def legs():
    H.part("wear_legs")
    n = 10
    P = [(.80, .125, .090), (.83, .160, .118), (.90, .168, .120), (.935, .166, .118), (.965, .164, .116)]
    loft([ring(0, .003, z, a, b, n, .88, .5) for z, a, b in P], "hips", lambda r, c: "belt" if r == 3 else "denim", "denim", "belt")
    if STYLE == "A":
        box((0, -.117, .950), (0, -.127, .950), (.018, .012), (.016, .010), "hips", "steel", up=(0, 0, 1))
    L = {
        "A": [(.925, .070, .092, 0, 0), (.86, .086, .108, 0, .004), (.72, .104, .120, 0, .008), (.60, .092, .102, 0, .004), (.525, .080, .092, 0, 0),
              (.48, .088, .104, -.006, 0), (.44, .084, .096, 0, 0), (.35, .090, .104, .014, .002), (.22, .072, .080, .006, 0), (.115, .068, .078, 0, 0),
              (.110, .078, .088, 0, 0), (.060, .080, .092, -.004, 0)],
        "B": [(.925, .078, .100, 0, 0), (.84, .105, .128, 0, .010), (.70, .120, .134, 0, .018), (.55, .118, .130, -.004, .018), (.47, .112, .126, -.008, .012),
              (.32, .112, .122, .004, .010), (.20, .098, .106, .004, .004), (.150, .108, .114, 0, .004), (.115, .076, .084, 0, 0), (.070, .074, .084, 0, 0)],
        "C": [(.925, .082, .106, 0, 0), (.82, .108, .128, 0, .008), (.65, .118, .130, 0, .016), (.50, .114, .124, -.004, .014), (.32, .114, .124, .002, .014),
              (.185, .118, .134, 0, .024), (.180, .130, .150, 0, .026), (.085, .130, .154, 0, .028)],
    }[STYLE]
    m = {"A": 8, "B": 10, "C": 12}[STYLE]
    for side in ("L", "R"):
        s = 1 if side == "L" else -1

        def warp(p, a):
            p.x = s * max(.005, s * p.x)
            return p
        R = [ring(s * (.10 + dx), cy, z, rx, ry, m, .88, .5, warp) for z, rx, ry, cy, dx in L]

        def w(r, c):
            z = L[r][0]
            if z > .89:
                return {"hips": .75, f"thigh.{side}": .25}
            if z > .81:
                return {"hips": .30, f"thigh.{side}": .70}
            t = max(0, min(1, (.56 - z) / .13))
            t = t * t * (3 - 2 * t)
            return f"thigh.{side}" if t <= 0 else f"shin.{side}" if t >= 1 else {f"thigh.{side}": 1 - t, f"shin.{side}": t}

        def col(r, c):
            z = (L[r][0] + L[r + 1][0]) / 2
            if STYLE == "A":
                return "denim2" if z < .115 else ("denim", 4) if .44 < z < .53 and c in (0, m - 1) else "denim"
            if STYLE == "B":
                return "denim2" if c == (2 if s > 0 else m - 3) or z < .115 else "denim"
            return "denim2" if z < .185 else "denim"
        loft(R, w, col, None, ("denim", 0), tri=STYLE == "A")
        if STYLE == "B":                  # cargo pocket on the thigh
            box((s * .232, 0, .56), (s * .234, 0, .70), (.052, .016), (.052, .016), f"thigh.{side}", "denim", up=(1, 0, 0))


def shoes():
    H.part("wear_feet")
    gx, gy, gz = CFG["shoe"]
    for side in ("L", "R"):
        s, b = (1 if side == "L" else -1), f"foot.{side}"
        cx = .10 + (.016 if STYLE == "C" else .008 if STYLE == "B" else 0)
        Y = lambda t: -.054 + (-.148 + .296 * t) * gy + (.0 if STYLE == "A" else .006)  # noqa: E731
        O = [(0, .62), (.06, .86), (.22, 1.0), (.45, .94), (.70, .84), (.93, .82), (1.0, .60)]
        ol = [(.054 * w * gx, Y(t)) for t, w in O]
        pts = ol + [(-x, y) for x, y in ol[::-1]]
        th = .030 * gz
        lift = lambda y: .014 * max(0, (Y(.18) - y) / (Y(.18) - Y(0)))  # noqa: E731
        R = [[V((s * (cx + x * k), -.054 + (y + .054) * k2, z + (lift(y) if z < .5 else 0))) for x, y in pts] for z, k, k2 in ((0, .92, .97), (th * .35, 1.05, 1.02), (th, 1.05, 1.02))]
        loft(R, b, "sole", ("ink", 1), "sole")
        if STYLE != "A":
            face([p + V((0, 0, .001)) for p in R[2]], b, "shoe", (0, 0, -1))
        U = [(.02, .72, .040), (.12, .92, .060), (.28, .96, .070), (.44, .90, .098), (.60, .82, .128), (.78, .78, .136), (.97, .74, .140)]
        rows = []
        for t, w, h in U:
            hw, y, h = .054 * w * gx, Y(t), th + (h - .028) * gz
            rows.append([V((s * (cx + x * hw), y, z + lift(y))) for x, z in
                         ((-1, th), (-.96, th + (h - th) * .62), (-.55, h), (.55, h), (.96, th + (h - th) * .62), (1, th))])
        loft(rows, b, lambda r, c: "shoe", "shoe", "shoe", tri=STYLE == "A")
        if STYLE == "B":                   # orange pull tab on the heel
            hy, hz = rows[-1][2].y, rows[-1][2].z
            box((s * cx, hy + .004, hz - .050), (s * cx, hy + .004, hz + .006), (.013, .006), (.013, .006), b, "j3")
        for t in (.36, .47, .58):          # laces
            i = next(i for i in range(len(U) - 1) if U[i][0] <= t <= U[i + 1][0])
            q = (t - U[i][0]) / (U[i + 1][0] - U[i][0])
            p, q2 = rows[i][2].lerp(rows[i + 1][2], q), rows[i][3].lerp(rows[i + 1][3], q)
            box(p + V((0, 0, .002)), q2 + V((0, 0, .002)), (.006, .004), (.006, .004), b, "sole", up=(0, 0, 1))


def hands():
    H.part("body")
    k = CFG["hand"]
    for side in ("L", "R"):
        s, b = (1 if side == "L" else -1), f"hand.{side}"
        wr = H.BONE_POS[f"forearm.{side}"][1]
        P = lambda x, y, z: wr + V((x * s * k, y * k, z * k))  # noqa: E731
        el = H.BONE_POS[f"forearm.{side}"][0]
        box(el.lerp(wr, .80), P(0, 0, .004), (.032, .030), (.024 * k, .030 * k), f"forearm.{side}", "skin")
        ol = lambda hx, hy, z, y: [P(x * hx, y + yy * hy, z) for x, yy in ((-1, -.7), (-.5, -1), (.6, -1), (1, -.6), (1, .7), (.6, 1), (-.5, 1), (-1, .7))]  # noqa: E731
        loft([ol(.018, .028, .010, 0), ol(.021, .036, -.030, -.004), ol(.020, .043, -.066, -.004), ol(.016, .041, -.084, -.004)], b, "skin", "skin", "skin")
        fing = {"A": [(-.031, .0105, 1.0), (-.0105, .0105, 1.1), (.0100, .0105, 1.03), (.0300, .0095, .82)],
                "B": [(-.030, .0100, 1.05), (-.0100, .0100, 1.15), (.0100, .0100, 1.08), (.0290, .0090, .88)],
                "C": [(-.026, .0140, .88), (.0030, .0145, .95), (.0310, .0130, .80)]}[STYLE]
        for y, r, l in fing:
            p0, p1, p2 = P(.002, y - .004, -.078), P(-.004, y - .006, -.078 - .040 * l), P(-.022, y - .008, -.078 - .070 * l)
            box(p0, p1, (r * k, r * k * 1.05), (r * k * .95, r * k), b, "skin")
            box(p1.lerp(p0, .12), p2, (r * k * .95, r * k), (r * k * .72, r * k * .75), b, "skin")
        t0, t1, t2 = P(-.004, -.026, -.014), P(-.014, -.052, -.044), P(-.022, -.056, -.074)
        box(t0, t1, (.014 * k, .015 * k), (.012 * k, .012 * k), b, "skin")
        box(t1.lerp(t0, .12), t2, (.012 * k, .012 * k), (.008 * k, .008 * k), b, "skin")
    # the watch: oversized on purpose, so it reads from the game camera
    el, wr = H.BONE_POS["forearm.L"]
    ax = (wr - el).normalized()
    ex = (V((1, 0, 0)) - ax * ax.x).normalized()
    ey = ax.cross(ex)
    g = {"A": 1.12, "B": 1.2, "C": 1.55}[STYLE]
    mid = el.lerp(wr, .955)
    circ = lambda c, r, u, v, m=8, o=.5: [c + u * (r * math.cos(2 * math.pi * (i + o) / m)) + v * (r * math.sin(2 * math.pi * (i + o) / m)) for i in range(m)]  # noqa: E731
    loft([circ(mid + ax * h * g, .037 * (1 + (g - 1) * .55), ex, ey) for h in (-.012, .012)], "forearm.L", "ink", "ink", "ink")
    c0 = mid + ex * .034 * (1 + (g - 1) * .55)
    loft([circ(c0 + ex * h * g, r * g, ax, ey) for h, r in ((0, .021), (.009, .023), (.012, .019))], "forearm.L", "steel", None, ("ink", 2))
    c1 = c0 + ex * .0128 * g
    for v, l in ((ax * -.8 + ey * -.6, .012), (ax * -.3 + ey * .95, .015)):
        v = v.normalized()
        sd = v.cross(ex)
        face([c1 - sd * .0018 * g, c1 + sd * .0018 * g, c1 + v * l * g + sd * .0016 * g, c1 + v * l * g - sd * .0016 * g], "forearm.L", ("j3", 4), c0 - ex)


def outline(width=.0048):
    """Ink outline for B: every part again, merged, pushed out along its
    smooth normals and turned inside out ("ink" meshes, drawn front-culled)."""
    src = {k: v for k, v in H.PARTS.items()}
    for name, (pv, pw, pf, *_r) in src.items():
        key, idx, norm = {}, [], {}
        for p in pv:
            idx.append(key.setdefault((round(p.x, 4), round(p.y, 4), round(p.z, 4)), len(key)))
        pos, wt = {}, {}
        for i, p, w in zip(idx, pv, pw):
            pos.setdefault(i, p)
            wt.setdefault(i, w)
        for f in pf:
            n = (pv[f[1]] - pv[f[0]]).cross(pv[f[2]] - pv[f[0]])
            if n.length > 1e-12:
                n.normalize()
            for v in f:
                norm[idx[v]] = norm.get(idx[v], V((0, 0, 0))) + n
        H.part("ink_" + name)
        for i in range(len(key)):
            n = norm.get(i, V((0, 0, 1)))
            H.verts.append(pos[i] + (n.normalized() if n.length > 1e-6 else n) * width)
            H.vbone.append(wt[i])
        for f in pf:
            g = [idx[v] for v in f][::-1]
            if len(set(g)) == len(g):
                H.faces.append(g)
                H.fuv.append([uv(("ink", 0), V((0, 0, 1)))] * len(g))
                H.fsmooth.append(True)
                H.fmat.append(0)


def build():
    neck()
    head()
    hair()
    hands()
    jacket()
    legs()
    shoes()
    if STYLE == "B":
        outline()


if __name__ == "__main__":
    png = os.path.splitext(OUT)[0] + ".png"
    ramp_png(png)
    keep = os.environ.get("ANIMS", "idle,walk,jog,run,sit").split(",")
    H.ANIMS[:] = [a for a in H.ANIMS if a[0] in keep]
    H._print_reach = lambda rig: None
    H.main(build, png, OUT, "hero")
