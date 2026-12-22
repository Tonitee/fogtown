"""Paints models/hero/hero_skin.png (512x512): the protagonist's own face,
hair, hands and watch (mesh "hero_skin", tools/hero/hero_v2.py). The face is
painted in 3D: every texel looks up where it sits on head_shape.surface().
Needs Pillow and numpy:  python3 tools/hero/paint_hero.py <repo_root>
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import head_shape as hs  # noqa: E402

SS = 2                                   # painted at 2x, averaged down
RNG = np.random.default_rng(11)
SKIN = np.array((0.84, 0.645, 0.525))
SKIN_SH = np.array((0.62, 0.41, 0.32))
RED = np.array((0.80, 0.46, 0.38))
HAIR = np.array((0.070, 0.054, 0.046))
HAIR_HI = np.array((0.185, 0.140, 0.112))
BEARD = np.array((0.71, 0.530, 0.315))      # dark blond, lighter at the tips
BEARD_LO = np.array((0.40, 0.265, 0.150))
BEARD_HI = np.array((0.87, 0.700, 0.450))
LIP = np.array((0.66, 0.375, 0.325))


def mix(a, b, m):
    m = np.asarray(m)[..., None]
    return a * (1 - m) + b * m


def strokes(h, w, length, seed, thick=1):
    """Vertical hair strokes: noise smeared down the columns, -1..1."""
    r = np.random.default_rng(seed)
    n = r.random((h + length, w // thick + 1)).repeat(thick, axis=1)[:, :w]
    c = np.cumsum(n, axis=0)
    s = (c[length:] - c[:-length]) / length
    s = (s - s.mean()) / (s.std() + 1e-9)
    return np.clip(s / 2, -1, 1)


def canvas(name):
    _, _, w, h = hs.RECTS[name]
    w, h = w * SS, h * SS
    fx, fy = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    return fx, fy, w, h


def paint_head():
    fx, fy, w, h = canvas("head")
    th = hs.theta_of_u(fx)
    x, y, z = hs.surface(th, fy)
    ax = np.abs(x)
    front = hs.smooth(np.cos(th), 0.0, 0.3)
    B = hs.bump
    col = np.broadcast_to(SKIN, (h, w, 3)).copy()
    grain = RNG.random((h // 4, w // 4)).repeat(4, 0).repeat(4, 1)
    col *= (0.985 + 0.03 * grain)[..., None]
    # blood under the skin: cheeks, nose, ears; paler forehead
    col = mix(col, RED, front * np.clip(0.30 * B(ax, z, 0.045, 1.640, 0.020, 0.014) + 0.34 * B(ax, z, 0, 1.630, 0.016, 0.011), 0, 1))
    col *= (1 + 0.05 * front * B(ax, z, 0, 1.718, 0.050, 0.018))[..., None]
    # painted shadow in the relief
    sh = 0.42 * B(ax, z, 0.0170, 1.6730, 0.0065, 0.0085)            # inner socket, beside the bridge
    sh = sh + 0.30 * B(ax, z, 0.0320, 1.6775, 0.0170, 0.0040)       # under the brow
    sh = sh + 0.16 * B(ax, z, 0.0310, 1.6570, 0.0130, 0.0030)       # bags
    sh = sh + 0.30 * B(ax, z, 0.0175, 1.6300, 0.0035, 0.0070)       # beside the nostrils
    sh = sh + 0.20 * B(ax, z, 0.0120, 1.6480, 0.0035, 0.0140)       # side of the nose
    sh = sh + 0.60 * B(ax, z, 0.0000, 1.6190, 0.0130, 0.0026)       # under the nose
    sh = sh + 0.22 * B(ax, z, 0.0480, 1.6250, 0.0130, 0.0120)       # hollow of the cheek
    sh = sh * front + 0.32 * hs.smooth(ax, 0.060, 0.079) * hs.smooth(z, 1.72, 1.66)
    sh = sh + 0.45 * hs.smooth(fy, 0.955, 1.0)
    col = mix(col, SKIN_SH, np.clip(sh, 0, 0.85))
    col = mix(col, np.array((0.97, 0.82, 0.71)), front * 0.45 * np.clip(B(ax, z, 0, 1.650, 0.0035, 0.018) + 0.6 * B(ax, z, 0.050, 1.6500, 0.010, 0.004), 0, 1))
    # nostrils
    col = mix(col, np.array((0.23, 0.12, 0.09)), front * hs.smooth(B(ax, z, 0.0070, 1.6215, 0.0042, 0.0022), 0.45, 0.8))

    # lips
    up = 1.6075 - 0.0012 * B(ax, 0, 0, 0, 0.0035, 1) - 0.0050 * (ax / 0.0225) ** 2
    lo = 1.5935 + 0.0080 * (ax / 0.0225) ** 2.4
    lip = hs.smooth(up - z, -0.0006, 0.0008) * hs.smooth(z - lo, -0.0006, 0.0010) * hs.smooth(0.0225 - ax, 0, 0.002) * front
    lc = mix(np.broadcast_to(LIP, col.shape), LIP * 1.25, 0.7 * B(ax, z, 0, 1.5975, 0.010, 0.0018))
    lc = mix(lc, LIP * 0.86, hs.smooth(z, 1.6015, 1.6050))
    # beard: short strokes, darker roots under the lip and along the jaw, blond tips
    bm = hs.beard(x, y, z)
    st = strokes(h, w, 14, 3, 2)
    st2 = strokes(h, w, 26, 5, 3)
    calm = 0.35 + 0.65 * hs.smooth(np.cos(th), 0.15, 0.75)       # wide texels on the jaw's side: softer strokes
    st, st2 = st * calm, st2 * calm
    bc = mix(np.broadcast_to(BEARD, col.shape), BEARD_HI, np.clip(st * 0.9, 0, 1))
    bc = mix(bc, BEARD_LO, np.clip(-st2 * 1.0, 0, 1) * 0.75)
    bc = mix(bc, BEARD_LO, 0.45 * front * B(ax, z, 0, 1.5865, 0.016, 0.0035))
    bc = mix(bc, BEARD_LO, 0.40 * hs.smooth(fy, 0.90, 0.99))
    bc = mix(bc, BEARD_HI, 0.28 * front * B(ax, z, 0, 1.566, 0.022, 0.010))
    edge = np.clip(bm * 1.55 + 0.45 * st * (bm < 0.75) * (bm > 0.02), 0, 1)
    col = mix(col, bc, edge * 0.97)
    col = mix(col, lc, lip)
    col = mix(col, np.array((0.22, 0.10, 0.08)), front * hs.smooth(0.0009 - np.abs(z - (1.6019 - 0.0016 * (ax / 0.02) ** 2)), 0, 0.0007) * hs.smooth(0.0235 - ax, 0, 0.004))

    # eyes: almond opening, brown iris, heavy upper lid, a catch light
    dx = (ax - hs.EYE_X) / 0.0150
    # outer corner a little higher than the inner one
    ez = hs.EYE_Z + 0.0010 * dx
    dz = z - ez
    top = 0.0050 * np.clip(1 - np.abs(dx) ** 2.3, 0, 1)
    bot = 0.0045 * np.clip(1 - np.abs(dx) ** 2.0, 0, 1)
    inside = (np.abs(dx) < 1) & (dz < top) & (dz > -bot) & (front > 0.5)
    white = mix(np.broadcast_to(np.array((0.86, 0.83, 0.78)), col.shape), np.array((0.55, 0.43, 0.38)), np.clip(np.abs(dx) ** 3 + hs.smooth(dz, 0.0015, 0.0050) * 0.8, 0, 1))
    ir = np.hypot(ax - hs.EYE_X + 0.0006, dz - 0.0008) / 0.0060
    iris = mix(np.broadcast_to(np.array((0.36, 0.235, 0.145)), col.shape), np.array((0.13, 0.08, 0.055)), hs.smooth(ir, 0.65, 1.0))
    iris = mix(iris, np.array((0.03, 0.025, 0.025)), hs.smooth(-ir, -0.48, -0.36))
    eye = mix(white, iris, hs.smooth(-ir, -1.05, -0.92))
    glint = np.hypot(x - np.sign(x) * hs.EYE_X - 0.0018, dz - 0.0027) < 0.0011
    eye = np.where(glint[..., None], 0.93, eye)
    col = np.where(inside[..., None], eye, col)
    near = (np.abs(dx) < 1.12) & (front > 0.5)
    t2 = 0.0050 * np.clip(1 - np.abs(np.clip(dx, -1, 1)) ** 2.3, 0, 1)
    b2 = 0.0045 * np.clip(1 - np.abs(np.clip(dx, -1, 1)) ** 2.0, 0, 1)
    lash = near * hs.smooth(0.0011 - np.abs(dz - t2 - 0.0004), 0, 0.0007)
    col = mix(col, np.array((0.10, 0.065, 0.055)), lash * 0.95)
    col = mix(col, SKIN_SH * 0.85, near * 0.55 * hs.smooth(0.0008 - np.abs(dz - t2 - 0.0036), 0, 0.0007))   # lid crease
    col = mix(col, SKIN_SH * 0.8, near * 0.6 * hs.smooth(0.0008 - np.abs(dz + b2 + 0.0004), 0, 0.0007))

    # eyebrows: dark, fuller inside, tapering past the outer corner
    t = np.clip((ax - 0.0135) / 0.0365, 0, 1)
    bz = 1.6825 + 0.0036 * np.sin(np.pi * t ** 0.9 * 0.80) - 0.0022 * t ** 3
    bh = 0.0040 * (1 - 0.70 * t ** 1.8) * (0.72 + 0.28 * hs.smooth(t, 0, 0.35))
    br = hs.smooth(bh - np.abs(z - bz), -0.0006, 0.0012) * hs.smooth(ax + 0.35 * (z - bz), 0.0110, 0.0215) * hs.smooth(0.0505 - ax, 0, 0.003) * front
    bs = strokes(h, w, 9, 8, 2)
    col = mix(col, mix(np.broadcast_to(HAIR * 1.25, col.shape), HAIR_HI, np.clip(bs, 0, 1) * 0.5), br * 0.90)

    # scalp, strands running down from the parting; faded edge at the temples
    hl = hs.hairline(th)
    hm = hs.smooth(z - hl, -0.003, 0.004) * hs.smooth(1.45 - np.abs(np.abs(th) - 1.60), -1, 0)
    hs1 = strokes(h, w, 40, 21, 3)
    hc = mix(np.broadcast_to(HAIR, col.shape), HAIR_HI, np.clip(hs1, 0, 1) * 0.5)
    col = mix(col, hc, np.clip(hm, 0, 1))
    return col


def paint_hair():
    """Locks: u across, v root -> tip. Fine strands, a soft sheen a third of
    the way down, darker roots and undersides."""
    fx, fy, w, h = canvas("hair")
    a, b = strokes(h, w, 90, 31, 2), strokes(h, w, 60, 32, 5)
    k = np.clip(0.30 + 0.30 * a + 0.28 * b, 0, 1)
    sheen = 0.55 * np.exp(-((fy - 0.30) / 0.13) ** 2) + 0.20 * np.exp(-((fy - 0.72) / 0.12) ** 2)
    col = mix(np.broadcast_to(HAIR, (h, w, 3)), HAIR_HI, np.clip(k * (0.45 + sheen), 0, 1))
    col = mix(col, HAIR * 0.55, np.clip(-b, 0, 1) * 0.55)
    # lock edges in shadow (8 lock columns across the sheet)
    e = np.abs(((fx * 8) % 1) - 0.5) * 2
    col = mix(col, HAIR * 0.5, 0.65 * hs.smooth(e, 0.70, 1.0))
    col *= (1 - 0.35 * hs.smooth(fy, 0.80, 1.0) - 0.25 * hs.smooth(-fy, -0.08, 0.0))[..., None]
    return col


def paint_skin():
    _, fy, w, h = canvas("skin")
    g = RNG.random((h // 4, w // 4)).repeat(4, 0).repeat(4, 1)
    return mix(np.broadcast_to(SKIN * 0.98, (h, w, 3)), SKIN_SH, 0.12 + 0.50 * hs.smooth(-fy, -0.45, 0.0)) * (0.985 + 0.03 * g)[..., None]


def paint_hand():
    """fy runs wrist -> finger tips; knuckle creases and tendons."""
    fx, fy, w, h = canvas("hand")
    col = np.broadcast_to(SKIN * 0.98, (h, w, 3)).copy()
    col = mix(col, SKIN_SH, 0.22 * hs.smooth(fy, 0.2, 1.0))
    for c in (0.36, 0.68):
        col = mix(col, RED * 0.92, 0.35 * np.exp(-((fy - c) / 0.05) ** 2))
        col = mix(col, SKIN_SH * 0.85, 0.45 * np.exp(-((fy - c) / 0.012) ** 2))
    e = np.abs(((fx * 4) % 1) - 0.5) * 2
    col = mix(col, SKIN_SH, 0.30 * hs.smooth(e, 0.7, 1.0) * hs.smooth(fy, 0.1, 0.3))
    return col


def flat(name, c, noise=0.05):
    _, fy, w, h = canvas(name)
    n = 1 + noise * (RNG.random((h // 2, w // 2)).repeat(2, 0).repeat(2, 1) - 0.5)
    return np.array(c) * ((1.12 - 0.30 * fy) * n)[..., None]


def paint_strap():
    fx, fy, w, h = canvas("strap")
    col = flat("strap", (0.085, 0.085, 0.095))
    col = mix(col, np.array((0.03, 0.03, 0.035)), 0.8 * (np.abs(((fx * 10) % 1) - 0.5) < 0.14) * (np.abs(fy - 0.5) < 0.30))
    return col


def paint_dial():
    """Black dial: steel-white markers, hands at ten past ten, orange seconds."""
    fx, fy, w, h = canvas("dial")
    x, y = fx * 2 - 1, 1 - fy * 2
    r, a = np.hypot(x, y), np.arctan2(x, y)
    col = np.broadcast_to(np.array((0.045, 0.05, 0.06)), (h, w, 3)).copy()
    k = (a / (2 * np.pi) * 12 + 12) % 1
    col = mix(col, np.array((0.92, 0.92, 0.88)), (np.minimum(k, 1 - k) * r < 0.085) * (r > 0.66) * (r < 0.88) * 1.0)
    for ang, ln, wd, c in ((-55, 0.45, 0.075, (0.95, 0.95, 0.92)), (60, 0.66, 0.055, (0.95, 0.95, 0.92)), (200, 0.72, 0.030, (0.95, 0.45, 0.10))):
        t = np.radians(ang)
        al, ac = x * np.sin(t) + y * np.cos(t), x * np.cos(t) - y * np.sin(t)
        col = mix(col, np.array(c), ((al > -0.10) & (al < ln) & (np.abs(ac) < wd)) * 1.0)
    return mix(col, np.array((0.60, 0.62, 0.65)), (r > 0.93) * 1.0)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    out = np.zeros((hs.SIZE, hs.SIZE, 3))
    tiles = {"head": paint_head, "hair": paint_hair, "skin": paint_skin, "hand": paint_hand, "strap": paint_strap,
             "dial": paint_dial, "steel": lambda: flat("steel", (0.62, 0.64, 0.67)),
             "nail": lambda: flat("nail", (0.88, 0.69, 0.61)), "dark": lambda: flat("dark", (0.05, 0.05, 0.055))}
    for name, fn in tiles.items():
        x, y, w, h = hs.RECTS[name]
        c = fn().reshape(h, SS, w, SS, 3).mean(axis=(1, 3))
        out[y:y + h, x:x + w] = c
    path = os.path.join(root, "models", "hero", "hero_skin.png")
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path)
    print("wrote", path)


if __name__ == "__main__":
    main()
