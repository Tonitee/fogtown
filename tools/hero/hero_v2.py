"""The protagonist's own body and starting clothes (second model).

Meshes, all on the shared rig of build_hero.py:
  hero_skin   head, hands and watch, textured by hero_skin.png
              (paint_hero.py). Only the protagonist wears it; everyone else
              who shares hero.glb keeps "hero_body".
  hero_hair   his hair; hero_hair_hat is the same hair pressed flat at the
              top, shown under a hat
  wear_shell  the tech-street jacket     (clothes/tech_jacket.png)
  wear_denim  the loose blue jeans       (clothes/blue_jeans.png)
  wear_hitop  the black sneakers         (clothes/black_sneakers.png)
The three clothes are ordinary wardrobe cuts (tools/hero/wear.py), sold in
the store like any other. Character faces -Y, his left is +X, z up.
"""
import math
import random

from mathutils import Vector

import head_shape as hs
from cloth import TOP_Z

H = None
W = None
SKIN = 2        # material slot of the hero_skin texture


def build_all(h, wear):
    global H, W
    H, W = h, wear
    H.part("hero_skin")
    head()
    ears()
    neck()
    for side in ("L", "R"):
        hand(side)
    watch()
    H.part("hero_hair")
    hair()
    H.part("hero_hair_hat")
    hair(hat=True)
    shell()
    denim()
    hitop()
    H.part("body")


# ---------------------------------------------------------------- mesh helpers
def grid(points, uvs, weights, mat, closed=False, flip=False, smooth=True):
    """Quads over a grid points[row][col]; uvs has one more column when
    `closed` (the loop's seam). weights: bone, or f(row, col)."""
    base, n = len(H.verts), len(points[0])
    for r, row in enumerate(points):
        for c, p in enumerate(row):
            H.verts.append(Vector(p))
            H.vbone.append(weights(r, c) if callable(weights) else weights)
    for r in range(len(points) - 1):
        for c in range(n if closed else n - 1):
            d = (c + 1) % n
            quad = [(r, c, c), (r + 1, c, c), (r + 1, d, c + 1), (r, d, c + 1)]
            if flip:
                quad.reverse()
            H.faces.append([base + a * n + b for a, b, _ in quad])
            H.fuv.append([uvs[a][k] for a, _, k in quad])
            H.fsmooth.append(smooth)
            H.fmat.append(mat)
    return base


def fan(ring_base, n, uv, mat, flip=False):
    """Closes a ring of n vertices (starting at ring_base) with one face."""
    idx = [ring_base + i for i in range(n)]
    H.faces.append(idx[::-1] if flip else idx)
    H.fuv.append([uv] * n)
    H.fsmooth.append(False)
    H.fmat.append(mat)


def tube(points, radii, sides, uvf, weights, mat=SKIN, cap=True, squash=1.0, ref=(0, 1, 0)):
    """A tube through `points`. radii per point (r or (rx, ry)); uvf(u, v)."""
    pts = [Vector(p) for p in points]
    rows, uvs = [], []
    ref = Vector(ref)
    ln = [0.0]
    for a, b in zip(pts, pts[1:]):
        ln.append(ln[-1] + (b - a).length)
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        ex = (ref - d * ref.dot(d)).normalized()
        ey = d.cross(ex)
        r = radii[i]
        rx, ry = r if isinstance(r, tuple) else (r, r * squash)
        rows.append([p + ex * (rx * math.cos(2 * math.pi * k / sides)) + ey * (ry * math.sin(2 * math.pi * k / sides))
                     for k in range(sides)])
        uvs.append([uvf(k / sides, ln[i] / ln[-1]) for k in range(sides + 1)])
    base = grid(rows, uvs, weights, mat, closed=True, flip=True)
    if cap:
        fan(base + (len(pts) - 1) * sides, sides, uvf(0.5, 1.0), mat)
    return base


def cloth_uv(tile):
    u0, vt, u1, vb = H._tile("c:" + tile)
    return lambda u, v: (u0 + (u1 - u0) * u, vt + (vb - vt) * v)


# ---------------------------------------------------------------- head
HALF = [0, .075, .15, .235, .325, .415, .51, .63, .80, 1.02, 1.28, 1.58, 1.95, 2.35, 2.75]
HEAD_Z = [1.7655, 1.757, 1.740, 1.718, 1.700, 1.689, 1.681, 1.6735, 1.666, 1.656, 1.645, 1.635, 1.6275, 1.6215, 1.6155,
          1.6085, 1.6025, 1.5965, 1.5885, 1.578, 1.567, 1.557, 1.549]


def head():
    th = [-math.pi] + [-t for t in HALF[:0:-1]] + HALF
    vs = [hs.v_of_z(z) for z in HEAD_Z] + [1.0]
    rows = [[Vector([float(c) for c in hs.surface(t, v)]) for t in th] for v in vs]
    us = th + [math.pi]
    uvs = [[hs.rect_uv("head", float(hs.u_of_theta(t)), v) for t in us] for v in vs]
    base = grid(rows, uvs, "head", SKIN, closed=True)
    n = len(th)
    fan(base, n, hs.rect_uv("hair", 0.05, 0.5), SKIN, flip=False)
    fan(base + (len(vs) - 1) * n, n, hs.rect_uv("head", 0.02, 0.99), SKIN, flip=True)


def ears():
    """A shell with a rolled rim, set back at an angle; hair covers its top."""
    outline = [(0.4, -1.0), (0.95, -0.55), (1.0, 0.05), (0.85, 0.65), (0.30, 1.0), (-0.40, 0.90), (-0.75, 0.35), (-0.55, -0.45), (-0.15, -0.92)]
    for s in (1, -1):
        c = Vector((0.0755 * s, 0.013, 1.651))
        out, back = Vector((0.90 * s, 0.42, 0)).normalized(), Vector((-0.30 * s, 0.95, 0)).normalized()
        rows, uvs = [], []
        for k, (scale, lift, v) in enumerate(((0.80, -0.006, 0.9), (1.0, 0.007, 0.35), (0.92, 0.0125, 0.0), (0.62, 0.0065, 0.75), (0.2, 0.004, 0.95))):
            rows.append([c + back * (a * 0.0165 * scale) + Vector((0, 0, b * 0.031 * scale - a * 0.003)) + out * lift for a, b in outline])
            uvs.append([hs.rect_uv("skin", i / len(outline), v) for i in range(len(outline) + 1)])
        base = grid(rows, uvs, "head", SKIN, closed=True, flip=s < 0)
        fan(base + 4 * len(outline), len(outline), hs.rect_uv("skin", 0.5, 0.97), SKIN)


def neck():
    """Leans forward out of the shoulders like the shared body's neck (every
    collar is cut for it), with the two throat muscles and an Adam's apple."""
    prof = [(1.420, 0.080, 0.070, 0.0160), (1.455, 0.070, 0.0640, 0.0110), (1.490, 0.0635, 0.0600, 0.0080),
            (1.530, 0.0600, 0.0585, 0.0070), (1.565, 0.0590, 0.0590, 0.0080), (1.605, 0.0580, 0.0600, 0.0120)]
    wt = ["chest", {"chest": 0.6, "neck": 0.4}, {"chest": 0.15, "neck": 0.85}, "neck", {"neck": 0.6, "head": 0.4}, {"neck": 0.2, "head": 0.8}]
    n = 14
    rows, uvs = [], []
    for i, (z, rx, ry, cy) in enumerate(prof):
        row = []
        for k in range(n):
            a = 2 * math.pi * k / n                    # 0 = front
            f = math.cos(a)
            r = 1 + 0.05 * math.exp(-((abs(math.atan2(math.sin(a), f)) - 0.75) / 0.3) ** 2)
            apple = 0.005 * max(0.0, f) ** 14 * math.exp(-((z - 1.525) / 0.02) ** 2)
            row.append((rx * r * math.sin(a), cy - (ry * r + apple) * f, z))
        rows.append(row)
        uvs.append([hs.rect_uv("skin", k / n, 0.55 + 0.40 * i / 5) for k in range(n + 1)])
    grid(rows, uvs, lambda r, c: wt[r], SKIN, closed=True, flip=True)


# ---------------------------------------------------------------- hair
HC = Vector((0.0, 0.005, 1.675))
HR = Vector((0.0825, 0.1035, 0.0965))        # just outside the skull


_press = False        # building the under-a-hat version


def _hair_path(a, n, lift, s, drop=0.0, flick=0.0):
    """One strand on side s: a 0 = at the forehead, 0.5 = the crown, 1 = down
    the back. It leaves the middle parting, lies over the skull and hangs
    from the widest point on. Returns n points and outward normals."""
    k = min(1.0, a / 0.5)
    root = Vector((0.05, -0.80 + 1.02 * k, 0.72 + 0.30 * math.sin(k * math.pi * 0.62)))
    if a > 0.5:
        root = Vector((0.05 * (1 - (a - 0.5) * 2) + 0.004, 0.22 + 0.10 * (a - 0.5), 0.99))
    root.normalize()
    az = math.radians(_lerp(a, [(0, 60), (0.25, 82), (0.5, 108), (0.75, 145), (1.0, 178)]))
    z1 = _lerp(a, [(0, 1.655), (0.12, 1.645), (0.30, 1.632), (0.5, 1.618), (0.75, 1.580), (1.0, 1.566)]) - drop
    end = Vector((math.sin(az), -math.cos(az), 0.0))
    ang = root.angle(end)
    arc, fall = ang * 0.095, HC.z - z1
    pts, nrm = [], []
    for i in range(n):
        t = i / (n - 1)
        q = t * (arc + fall)
        if q <= arc:
            f = q / arc
            d = (root * math.sin((1 - f) * ang) + end * math.sin(f * ang)) / math.sin(ang)
            hang = 0.0
        else:
            d, hang = end, q - arc
        p = Vector((HC.x + d.x * HR.x, HC.y + d.y * HR.y, HC.z + d.z * HR.z - hang))
        nn = Vector((d.x / HR.x, d.y / HR.y, d.z / HR.z)).normalized()
        # volume: springs up from the parting, tucks in at the nape, tips flick out
        vol = lift * (0.12 + 0.88 * math.sin(min(1.0, t * 2.0) * math.pi / 2)) - (0.16 * a * hang) + flick * max(0.0, t - 0.72) ** 1.4 * 5
        if _press:
            vol *= 0.22 + 0.78 * hs.smooth(1.695 - p.z, 0.0, 0.035)
        p = p + nn * float(vol)
        # brushed back a little as it falls
        p.y += 0.020 * t * t * (1 - a)
        p.x *= s
        nn.x *= s
        pts.append(p)
        nrm.append(nn)
    return pts, nrm


def _lerp(x, table):
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return table[-1][1]


def hair(hat=False):
    """Medium-length brushed hair with a true middle parting: a base layer
    over the scalp with a ragged edge, and tapered locks over it that fall to
    each side (curtains at the forehead, over the ears, layered at the nape)."""
    global _press
    _press = hat
    rnd = random.Random(5)
    for s in (1, -1):
        # base layer: closes the gaps between the locks
        cols, n = 17, 8
        strands = [_hair_path(c / (cols - 1), n, 0.0045, s, drop=-0.014 if c % 2 else -0.024)[0] for c in range(cols)]
        rows = [[strands[c][r] for c in range(cols)] for r in range(n)]
        uvs = [[hs.rect_uv("hair", 0.03 + 0.94 * c / (cols - 1), r / (n - 1)) for c in range(cols)] for r in range(n)]
        grid(rows, uvs, "head", SKIN, flip=s < 0)
        # locks: (place, half width, lift, extra length, tip flick)
        locks = [(0.045, 0.060, 0.0125, 0.004, 0.012), (0.150, 0.068, 0.0135, -0.004, 0.010), (0.265, 0.066, 0.0125, 0.008, 0.006),
                 (0.380, 0.066, 0.0135, 0.000, 0.009), (0.490, 0.060, 0.0120, 0.010, 0.006), (0.590, 0.060, 0.0135, 0.002, 0.008),
                 (0.690, 0.058, 0.0120, 0.012, 0.005), (0.790, 0.056, 0.0135, 0.002, 0.008), (0.885, 0.054, 0.0125, 0.012, 0.006),
                 (0.965, 0.040, 0.0140, 0.004, 0.009),
                 # upper layer: shorter, loose
                 (0.095, 0.036, 0.0175, -0.022, 0.016), (0.320, 0.038, 0.0175, -0.026, 0.012), (0.545, 0.040, 0.0170, -0.030, 0.012),
                 (0.740, 0.038, 0.0170, -0.034, 0.010), (0.920, 0.036, 0.0175, -0.030, 0.012)]
        for i, (a, wa, lift, drop, flick) in enumerate(locks):
            a += rnd.uniform(-0.012, 0.012)
            _lock(a, wa * rnd.uniform(0.92, 1.1), lift + rnd.uniform(-0.001, 0.001), drop + rnd.uniform(-0.004, 0.004),
                  flick, s, (i * 3 + (4 if s < 0 else 0)) % 8, bend=rnd.uniform(-0.025, 0.03))


def _lock(a, wa, lift, drop, flick, s, sheet, bend):
    n = 9
    rows = [[] for _ in range(n)]
    uvs = [[] for _ in range(n)]
    for c, u in enumerate((-1.0, -0.5, 0.0, 0.5, 1.0)):
        for r in range(n):
            t = r / (n - 1)
            taper = (1 - 0.97 * max(0.0, (t - 0.42) / 0.58) ** 1.7) * (0.75 + 0.25 * min(1, t * 4))
            aa = min(1.0, max(0.0, a + bend * t * t + u * wa * taper))
            ridge = lift * (1 - 0.75 * u * u * taper)     # the tip closes to a point
            pts, _ = _hair_path(aa, n, ridge, s, drop, flick)
            rows[r].append(pts[r])
            uvs[r].append(hs.rect_uv("hair", (sheet + 0.5 + u * 0.46) / 8, t))
    grid(rows, uvs, "head", SKIN, flip=s < 0)


# ---------------------------------------------------------------- hands and watch
def hand(side):
    """Relaxed hand, palm to the thigh: a shaped palm, four jointed fingers
    curling in, a thumb with its muscle. Same reach as the shared body's hand,
    so guns, tools and the steering wheel still sit in the grip."""
    s = 1 if side == "L" else -1
    wr = H.BONE_POS[f"forearm.{side}"][1]
    b = f"hand.{side}"
    uv = lambda v0, v1: (lambda u, v: hs.rect_uv("hand", u, v0 + (v1 - v0) * v))  # noqa: E731
    # palm: rows of (down, half thickness, half width, y, x)
    prof = [(0.018, 0.0225, 0.0275, 0.0, 0.0), (-0.006, 0.0195, 0.0290, -0.001, 0.0), (-0.030, 0.0185, 0.0375, -0.004, 0.0),
            (-0.058, 0.0175, 0.0425, -0.005, 0.0005), (-0.080, 0.0145, 0.0420, -0.004, 0.0), (-0.090, 0.0085, 0.0385, -0.003, -0.001)]
    n = 10
    rows, uvs = [], []
    for i, (dz, hx, hy, y, x) in enumerate(prof):
        row = []
        for k in range(n):
            a = 2 * math.pi * k / n
            ca, sa = math.cos(a), math.sin(a)
            px = hx * math.copysign(abs(ca) ** 0.75, ca)
            row.append(wr + Vector((s * (x + px), y + hy * math.copysign(abs(sa) ** 0.75, sa), dz)))
        rows.append(row)
        uvs.append([hs.rect_uv("hand", k / n, 0.30 * i / 5) for k in range(n + 1)])
    w = {0: {f"forearm.{side}": 0.8, b: 0.2}, 1: {f"forearm.{side}": 0.35, b: 0.65}}
    base = grid(rows, uvs, lambda r, c: w.get(r, b), SKIN, closed=True, flip=s > 0)
    fan(base + (len(prof) - 1) * n, n, hs.rect_uv("hand", 0.5, 0.3), SKIN, flip=s < 0)
    pe = wr + Vector((0, -0.004, -0.082))
    for fy, l1, l2, r in ((-0.0290, 0.040, 0.032, 0.0092), (-0.0095, 0.044, 0.035, 0.0096), (0.0100, 0.041, 0.032, 0.0092), (0.0280, 0.032, 0.026, 0.0080)):
        f0 = pe + Vector((0.001 * s, fy, 0.006))
        f1 = f0 + Vector((-0.004 * s, -0.002, -l1))
        f2 = f1 + Vector((-0.012 * s, -0.003, -l2 * 0.58))
        f3 = f2 + Vector((-0.011 * s, -0.001, -l2 * 0.36))
        tube([f0, f0.lerp(f1, 0.5), f1, f2, f3], [r, r * 0.93, r * 0.98, r * 0.86, r * 0.52], 6, uv(0.30, 1.0), b)
    t0 = wr + Vector((-0.004 * s, -0.022, -0.016))
    t1 = t0 + Vector((-0.010 * s, -0.018, -0.026))
    t2 = t1 + Vector((-0.006 * s, -0.009, -0.026))
    t3 = t2 + Vector((-0.004 * s, -0.003, -0.018))
    tube([t0, t1, t2, t3], [0.0150, 0.0125, 0.0105, 0.0058], 6, uv(0.15, 1.0), b)


def watch():
    """Steel field watch on his left wrist: black rubber strap with a buckle,
    a real case with bezel and crown, the dial facing out."""
    sh, el = H.BONE_POS["upper_arm.L"]
    wr = H.BONE_POS["forearm.L"][1]
    b = "forearm.L"
    ax = (wr - el).normalized()
    mid = el + (wr - el) * 0.935
    ex = (Vector((1, 0, 0)) - ax * ax.x).normalized()          # out, away from the thigh
    ey = ax.cross(ex)
    n = 14
    rows, uvs = [], []
    for along, r, v in ((-0.0105, 0.0315, 0.0), (-0.0115, 0.0350, 0.1), (0.0115, 0.0350, 0.9), (0.0105, 0.0310, 1.0)):
        rows.append([mid + ax * along + ex * (r * math.cos(2 * math.pi * k / n)) + ey * ((r + 0.0015) * math.sin(2 * math.pi * k / n)) for k in range(n)])
        uvs.append([hs.rect_uv("strap", k / n, v) for k in range(n + 1)])
    grid(rows, uvs, b, SKIN, closed=True, flip=True)
    c0 = mid + ex * 0.0325
    m = 14
    ring = lambda r, h: [c0 + ex * h + ax * (r * math.cos(2 * math.pi * k / m)) + ey * (r * math.sin(2 * math.pi * k / m)) for k in range(m)]  # noqa: E731
    prof = [(0.0195, 0.0, 0.95), (0.0215, 0.003, 0.6), (0.0215, 0.0085, 0.3), (0.0190, 0.0118, 0.0), (0.0172, 0.0108, 0.5)]
    grid([ring(r, h) for r, h, _ in prof], [[hs.rect_uv("steel", k / m, v) for k in range(m + 1)] for _, _, v in prof], b, SKIN, closed=True, flip=False)
    # dial: twelve o'clock points up the arm
    base = len(H.verts)
    for p in ring(0.0174, 0.0109):
        H.verts.append(p)
        H.vbone.append(b)
    H.faces.append([base + k for k in range(m)])
    H.fuv.append([hs.rect_uv("dial", 0.5 + 0.5 * math.sin(2 * math.pi * k / m), 0.5 + 0.5 * math.cos(2 * math.pi * k / m)) for k in range(m)])
    H.fsmooth.append(False)
    H.fmat.append(SKIN)
    # crown
    k0 = c0 + ex * 0.006 - ey * 0.021
    tube([k0, k0 - ey * 0.0055], [0.0036, 0.0036], 6, lambda u, v: hs.rect_uv("steel", u, 0.2), b, ref=ax)


# ---------------------------------------------------------------- tech jacket
def front_warp(u):
    """Jacket body u -> texture u: the front and the back get 1.5x the
    texels of the sides (undone in paint_hero_wear.py)."""
    return u + 0.5 * math.sin(4 * math.pi * u) / (4 * math.pi)


def _trunk_w(z):
    return W._trunk_weight(z)


def shell():
    """Loose technical shell: blousing over a fitted hem band, dropped
    shoulders, a tall collar worn open over a dark T-shirt, a storm flap over
    the zip, a chest pocket and articulated sleeves with tabbed cuffs."""
    H.part("wear_shell")
    hem, top = TOP_Z["shell"]
    rings = [   # z, half width, half depth, y
        (hem, 0.193, 0.139, 0.0), (0.872, 0.194, 0.140, 0.0), (0.884, 0.204, 0.148, 0.0), (0.915, 0.213, 0.151, 0.0),
        (0.960, 0.214, 0.151, 0.0), (1.02, 0.209, 0.147, 0.0), (1.09, 0.208, 0.147, -0.001), (1.16, 0.211, 0.149, -0.003),
        (1.24, 0.219, 0.152, -0.006), (1.32, 0.230, 0.154, -0.009), (1.385, 0.235, 0.145, -0.006),
    ] + [tuple(r) + ((0.0,) if len(r) < 4 else ()) for r in W.shoulder_rings(0.005, 0.016)]
    n = 24
    inner = [(hem + 0.05, 0.184, 0.130, 0.0), (hem, 0.186, 0.132, 0.0)]
    uv_body, uv_dark = cloth_uv("body"), cloth_uv("dark")

    def ring_pts(z, rx, ry, cy, soft):
        out = []
        for k in range(n):
            a = 2 * math.pi * k / n                      # 0 = the back, pi = the front
            f = 1.0
            if soft:
                # cloth bunching over the hem band and drooping folds at the sides
                low = math.exp(-((z - 0.935) / 0.045) ** 2)
                mid = math.exp(-((z - 1.10) / 0.09) ** 2)
                f += low * 0.022 * math.sin(a * 7 + 0.6) + mid * 0.012 * math.sin(a * 5 + z * 40)
            dz = W.neck_dip(z, a)
            out.append((rx * f * math.sin(a), cy + ry * f * math.cos(a), z + dz))
        return out

    def weights(zs):
        follow = W._thigh_follow(zs, hem, follow=0.5)

        def w(r, k):
            z = zs[r]
            return follow(2 * math.pi * k / n, r) or _trunk_w(z)
        return w
    zs = [r[0] for r in inner] + [rings[0][0]]
    lin = inner + [rings[0]]
    grid([ring_pts(*r, False) for r in lin], [[uv_dark(k / n, i / 2) for k in range(n + 1)] for i in range(3)], weights(zs), 1, closed=True)
    zs2 = [r[0] for r in rings]
    base = grid([ring_pts(*r, 0.89 < r[0] < 1.3) for r in rings],
                [[uv_body(front_warp(k / n), 1 - (r[0] - hem) / (top - hem)) for k in range(n + 1)] for r in rings], weights(zs2), 1, closed=True)
    fan(base + (len(rings) - 1) * n, n, uv_body(0.5, 0.01), 1)

    _collar()
    # storm flap over the zip, open at the throat
    uvx = cloth_uv("x1")
    prof = [(hem + 0.004, 0.140), (0.875, 0.142), (0.915, 0.1525), (1.02, 0.1485), (1.16, 0.1535), (1.24, 0.1595), (1.32, 0.1645), (1.385, 0.1520)]
    rows, uvs = [], []
    for i, (z, y) in enumerate(prof):
        rows.append([(-0.013, -y + 0.002, z), (-0.013, -y - 0.0045, z), (0.015, -y - 0.0045, z), (0.015, -y + 0.002, z)])
        uvs.append([uvx(u, 1 - i / (len(prof) - 1)) for u in (0.0, 0.08, 0.92, 1.0)])
    grid(rows, uvs, lambda r, c: _trunk_w(prof[r][0]), 1, flip=True, smooth=False)
    # zip pull hanging where the zip stops
    H.box("chest", (0.001, -0.158, 1.392), (0.001, -0.170, 1.352), [(0, 0.0045, 0.0025), (1, 0.0060, 0.0030)], ["c:trim"], "c:trim", "c:trim")
    # chest pocket on his left: a flat bellows with a taped, orange-pulled zip
    H.box("chest", (0.105, -0.1405, 1.335), (0.108, -0.1375, 1.225), [(0, 0.040, 0.010), (0.12, 0.043, 0.014), (0.9, 0.043, 0.014), (1, 0.040, 0.009)],
          ["c:x2", "c:x2", "c:x2"], "c:x2", "c:x2")
    H.box("chest", (0.136, -0.1530, 1.318), (0.138, -0.1540, 1.292), [(0, 0.0030, 0.0025), (1, 0.0040, 0.0025)], ["c:trim"], "c:trim", "c:trim")

    for side in ("L", "R"):
        _shell_sleeve(side)


def _collar():
    """Tall collar standing off the neck, open in front: rows run outside
    bottom -> rolled lip -> inside bottom; columns from his right front edge
    round the back to his left front edge."""
    uv, uvd = cloth_uv("body2"), cloth_uv("dark")
    n = 19
    gap = math.radians(17)
    prof = [(1.452, 0.119, 0.104, 0), (1.490, 0.106, 0.095, 0), (1.525, 0.101, 0.092, 0), (1.553, 0.104, 0.095, 0),
            (1.557, 0.099, 0.090, 0), (1.550, 0.0935, 0.085, 0), (1.480, 0.090, 0.082, 0), (1.44, 0.088, 0.080, 0)]
    rows, uvs = [], []
    for i, (z, rx, ry, _) in enumerate(prof):
        row, uvr = [], []
        for k in range(n):
            t = k / (n - 1)
            a = -math.pi + gap + t * (2 * math.pi - 2 * gap)      # 0 = the back
            f = max(0.0, -math.cos(a))
            up = max(0.0, min(1.0, (z - 1.45) / 0.10))
            dz = -0.044 * f ** 1.6 * (0.55 + 0.45 * up)            # lower and falling open in front
            open_ = 1 + 0.10 * f ** 3 * up
            row.append((rx * open_ * math.sin(a), 0.006 + ry * (1 + 0.06 * f ** 3 * up) * math.cos(a), z + dz))
            uvr.append(uv(t, 1 - i / 3) if i <= 3 else uvd(t, (i - 3) / 4))
        rows.append(row)
        uvs.append(uvr)
    grid(rows[:4], uvs[:4], "chest", 1)
    lip = [[uvd(k / (n - 1), 0.0) for k in range(n)]] + uvs[4:]
    grid(rows[3:], lip, "chest", 1)
    # the front edges, closed so the collar has thickness
    for c, fl in ((0, False), (n - 1, True)):
        grid([[rows[i][c], rows[j][c]] for i, j in ((0, 7), (1, 6), (2, 5), (3, 4))], [[uvd(0.2, 0.3), uvd(0.8, 0.3)]] * 4, "chest", 1, flip=fl)


def _shell_sleeve(side):
    sh, el, wr = W._arm(side)
    end = wr + (wr - el) * 0.03
    t_el = (el - sh).length / (end - sh).length
    lo = lambda f: t_el + f / 1.03 * (1 - t_el)  # noqa: E731
    d, ex, ey = H._frame(sh, end)
    ln = (end - sh).length
    rings = [   # t along the arm, rx, ry, cy
        (-0.092, 0.030, 0.034, 0), (-0.070, 0.055, 0.060, 0), (-0.035, 0.070, 0.076, 0), (0.0, 0.0765, 0.082, 0),
        (0.07, 0.082, 0.086, 0), (0.18, 0.082, 0.086, 0), (0.30, 0.080, 0.085, 0.003), (0.40, 0.077, 0.082, 0.005),
        (0.46, 0.079, 0.084, 0.006), (0.51, 0.074, 0.079, 0.005), (0.56, 0.077, 0.082, 0.002), (0.64, 0.076, 0.081, -0.004),
        (lo(0.45), 0.071, 0.075, -0.003), (lo(0.58), 0.069, 0.072, 0), (lo(0.66), 0.072, 0.075, 0), (lo(0.72), 0.063, 0.066, 0),
        (lo(0.75), 0.049, 0.052, 0), (lo(0.875), 0.046, 0.049, 0), (lo(0.875), 0.040, 0.043, 0), (lo(0.76), 0.039, 0.042, 0)]
    n = 12
    uv, uvr, uvd = cloth_uv("sleeve"), cloth_uv("rib"), cloth_uv("dark")
    rows, ws = [], []
    for t, rx, ry, cy in rings:
        row = []
        # the sleeve head leans in under the yoke, so the shoulder is one slope
        lean = (-0.026 if side == "L" else 0.026) * max(0.0, min(1.0, (0.02 - t) / 0.11))
        for k in range(n):
            a = 2 * math.pi * k / n
            soft = 0.030 * math.exp(-((t - 0.50) / 0.10) ** 2) + 0.030 * math.exp(-((t - lo(0.62)) / 0.05) ** 2)
            f = 1 + soft * math.sin(a * 4 + t * 45)
            row.append(sh + d * (t * ln) + ex * (lean + rx * f * math.sin(a)) + ey * (cy + ry * f * math.cos(a)))
        rows.append(row)
        w = W._limb_weights(t, t_el)
        ws.append({(q if q == "chest" else f"{q}.{side}"): v for q, v in w.items()} if isinstance(w, dict) else f"{w}.{side}")
    t0, t1 = rings[0][0], lo(0.75)
    us = [k / n for k in range(n + 1)]
    grid(rows[:17], [[uv(u, (r[0] - t0) / (t1 - t0)) for u in us] for r in rings[:17]], lambda r, c: ws[r], 1, closed=True)
    grid(rows[16:18], [[uvr(u, v) for u in us] for v in (0, 1)], lambda r, c: ws[16 + r], 1, closed=True)
    grid(rows[17:], [[uvd(u, v) for u in us] for v in (0, .1, 1)], lambda r, c: ws[17 + r], 1, closed=True)
    base = len(H.verts)
    H.verts.extend(rows[0])
    H.vbone.extend([ws[0]] * n)
    fan(base, n, uv(0.5, 0.0), 1, flip=True)
    # bare wrist up inside the sleeve
    H.loft(f"forearm.{side}", el + (wr - el) * 0.74, wr + (wr - el) * 0.03,
           [(0, 0.0310, 0.0330), (0.6, 0.0285, 0.0305), (1, 0.0235, 0.0285)], sides=10, bands=["skin", "skin"], smooth=True)


# ---------------------------------------------------------------- jeans
def denim():
    """Loose straight-leg blue jeans: each leg is one piece from hip to hem,
    the knee blended so it bends as cloth, the hem stacking on the shoe."""
    H.part("wear_denim")
    uvs_ = cloth_uv("body2")
    n = 20
    seat = [(0.795, 0.100, 0.070, 0.004), (0.815, 0.148, 0.098, 0.004), (0.85, 0.166, 0.112, 0.004), (0.90, 0.173, 0.118, 0.003), (0.945, 0.172, 0.114, 0.0), (0.985, 0.170, 0.112, 0.0)]
    rows = [[(rx * math.sin(2 * math.pi * k / n), cy + ry * math.cos(2 * math.pi * k / n), z) for k in range(n)] for z, rx, ry, cy in seat]
    grid(rows, [[uvs_(k / n, 1 - (z - 0.795) / 0.19) for k in range(n + 1)] for z, *_ in seat], "hips", 1, closed=True)
    uv, uvd = cloth_uv("body"), cloth_uv("dark")
    for side in ("L", "R"):
        s = 1 if side == "L" else -1
        x0 = 0.100
        rings = [   # z, rx, ry, cy, dx outward
            (0.915, 0.070, 0.088, 0.003, -0.010), (0.870, 0.076, 0.095, 0.004, -0.008), (0.80, 0.0860, 0.102, 0.004, -0.002), (0.72, 0.0920, 0.104, 0.002, 0),
            (0.63, 0.0900, 0.099, 0.0, 0), (0.565, 0.0870, 0.095, -0.001, 0), (0.525, 0.0890, 0.097, -0.003, 0), (0.49, 0.0860, 0.095, -0.004, 0),
            (0.455, 0.0885, 0.096, -0.001, 0), (0.41, 0.0850, 0.094, 0.004, 0), (0.33, 0.0850, 0.094, 0.005, 0), (0.24, 0.0830, 0.089, 0.002, 0),
            (0.175, 0.0850, 0.090, 0.0, 0), (0.150, 0.0815, 0.087, 0.002, 0), (0.125, 0.0870, 0.092, -0.003, 0), (0.100, 0.0830, 0.089, 0.0, 0),
            (0.078, 0.0885, 0.099, -0.001, 0), (0.050, 0.0900, 0.103, -0.002, 0), (0.050, 0.0820, 0.095, -0.002, 0), (0.12, 0.076, 0.082, 0.0, 0)]
        m = 14
        rows = []
        for z, rx, ry, cy, dx in rings:
            row = []
            for k in range(m):
                a = 2 * math.pi * k / m                  # 0 = the front
                low = math.exp(-((z - 0.12) / 0.045) ** 2) + 0.8 * math.exp(-((z - 0.49) / 0.05) ** 2)
                f = 1 + 0.016 * low * math.sin(a * 3 + z * 70)
                # hem: longer over the heel, breaking over the instep
                dz = (0.016 * math.cos(a) if z < 0.06 else 0.0)
                x = s * (x0 + dx) + rx * f * math.sin(a)
                x = s * max(0.004 if z > 0.6 else 0.008, s * x)      # the legs never cross the middle
                row.append((x, cy - ry * f * math.cos(a), z + dz))
            rows.append(row)

        def w(r, c, side=side):
            z = rings[r][0]
            if z > 0.89:
                return {"hips": 0.75, f"thigh.{side}": 0.25}
            if z > 0.84:
                return {"hips": 0.35, f"thigh.{side}": 0.65}
            t = (0.565 - z) / 0.15
            if t <= 0:
                return f"thigh.{side}"
            if t >= 1:
                return f"shin.{side}"
            t = t * t * (3 - 2 * t)
            return {f"thigh.{side}": 1 - t, f"shin.{side}": t}
        us = [k / m for k in range(m + 1)]
        grid(rows[:18], [[uv(u, (0.915 - r[0]) / 0.865) for u in us] for r in rings[:18]], w, 1, closed=True, flip=True)
        grid(rows[17:], [[uvd(u, v) for u in us] for v in (0, .1, 1)], lambda r, c, w=w: w(17 + r, c), 1, closed=True, flip=True)


# ---------------------------------------------------------------- sneakers
def hitop():
    """Black technical sneakers: a sculpted sole that rocks up at the toe, a
    rounded toe box, laces over the tongue and a padded ankle collar."""
    H.part("wear_hitop")
    uv, uvs_, uvt = cloth_uv("body"), cloth_uv("x3"), cloth_uv("x2")
    n = 20
    for side in ("L", "R"):
        s = 1 if side == "L" else -1
        cx, b = 0.10, f"foot.{side}"

        def outline(k, grow=0.0):
            """Sole outline: 0 = the toe, going round by his outer side."""
            a = 2 * math.pi * k / n
            ca, sa = math.cos(a), math.sin(a)
            y = -0.058 - 0.146 * ca
            t = (y + 0.204) / 0.300                       # 0 toe .. 1 heel
            w = 0.0535 * (1 - 0.30 * hs.smooth(t, 0.35, 0.62) * (1 - hs.smooth(t, 0.70, 0.92)) * (1.0 if sa < 0 else 0.35))
            x = math.copysign(abs(sa) ** 0.72, sa) * (w if t < 0.6 else w * 0.93) - 0.007 * math.exp(-(t / 0.22) ** 2)
            return x * (1 + grow / 0.055), y + grow * -ca, float(t)

        def lift(t):
            return 0.013 * max(0.0, 1 - t / 0.26) ** 2            # toe spring
        rows, uvr = [], []
        for z, g, v in ((0.0, -0.004, 1.0), (0.007, 0.001, 0.75), (0.026, 0.0035, 0.35), (0.034, 0.002, 0.0)):
            row = []
            for k in range(n):
                x, y, t = outline(k, g)
                row.append((s * (cx + float(x)), y, z + lift(t) + (0.006 * float(hs.smooth(t, 0.75, 1.0)) if z > 0.02 else 0.0)))
            rows.append(row)
            uvr.append([uvs_(k / n, v) for k in range(n + 1)])
        base = grid(rows, uvr, b, 1, closed=True, flip=s > 0)
        fan(base, n, uvt(0.5, 0.5), 1, flip=s < 0)
        # upper: from the welt over the toe box to the ankle collar
        rows, uvr = [], []
        lv = [(0.0, 0.0), (0.18, 0.03), (0.40, 0.11), (0.60, 0.30), (0.78, 0.62), (0.90, 0.90), (1.0, 1.0)]
        for q, pull in lv:
            row = []
            for k in range(n):
                x, y, t = outline(k, -0.001)
                a = 2 * math.pi * k / n
                ox, oy = 0.044 * math.copysign(abs(math.sin(a)) ** 0.9, math.sin(a)), 0.014 - 0.058 * math.cos(a)
                z0, z1 = 0.034 + lift(t), 0.128 + 0.010 * (1 - math.cos(a)) / 2
                # the toe box is low, the wall over the heel straight up
                rise = q ** (0.62 if t > 0.55 else 1.05)
                hump = 0.012 * math.sin(math.pi * min(1.0, q * 1.7)) * max(0.0, 1 - t / 0.40)
                row.append((s * (cx + float(x) * (1 - pull) + ox * pull), y * (1 - pull) + oy * pull, z0 + (z1 - z0) * rise + hump))
            rows.append(row)
            uvr.append([uv(k / n, 1 - q) for k in range(n + 1)])
        base = grid(rows, uvr, b, 1, closed=True, flip=s > 0)
        fan(base + (len(lv) - 1) * n, n, cloth_uv("dark")(0.5, 0.5), 1, flip=s > 0)
        # laces: bars across the instep, following the slope of the upper
        for i in range(5):
            q = 0.50 + 0.095 * i
            pull = _lerp(q, lv)
            y = -0.204 * (1 - pull) - 0.040 * pull
            z = 0.040 + 0.094 * q ** 1.05 + 0.012 * math.sin(math.pi * min(1.0, q * 1.7)) + 0.001
            wd = 0.021 + 0.004 * pull
            H.box(b, (s * (cx - 0.004) - wd, y + 0.004, z), (s * (cx - 0.004) + wd, y + 0.004, z), [(0, 0.003, 0.0034), (0.5, 0.003, 0.0045), (1, 0.003, 0.0034)],
                  ["c:trim", "c:trim"], "c:trim", "c:trim")
