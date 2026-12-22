"""The protagonist's head as one mathematical surface, shared by the mesh
builder (hero_v2.py) and the painter (paint_hero.py), so every painted
feature (eyes, beard line, lips) lands exactly on its modelled relief.

surface(theta, v): theta 0 = middle of the face, +pi/2 = his left, pi = back
of the head; v 0 = crown, 1 = under the jaw. Numbers and numpy arrays both
work. Metres, Blender axes (he faces -Y, his left is +X, z up).
"""
import numpy as np

Z_TOP, Z_CHIN = 1.766, 1.549
V_CHIN = 0.95
# height, half width, face front (y), back of the skull (y), jaw tilt
ROWS = np.array([
    (1.7660, 0.0160, -0.022, 0.040, 0.00),
    (1.7580, 0.0420, -0.054, 0.070, 0.00),
    (1.7420, 0.0610, -0.077, 0.088, 0.00),
    (1.7200, 0.0725, -0.0895, 0.098, 0.00),
    (1.7000, 0.0765, -0.0945, 0.101, 0.00),
    (1.6880, 0.0775, -0.0965, 0.101, 0.00),
    (1.6780, 0.0772, -0.0935, 0.100, 0.00),
    (1.6680, 0.0768, -0.0910, 0.098, 0.00),
    (1.6550, 0.0765, -0.0915, 0.095, 0.00),
    (1.6400, 0.0745, -0.0930, 0.089, 0.03),
    (1.6240, 0.0712, -0.0945, 0.081, 0.08),
    (1.6120, 0.0690, -0.0955, 0.074, 0.12),
    (1.6030, 0.0670, -0.0945, 0.069, 0.15),
    (1.5940, 0.0648, -0.0945, 0.064, 0.18),
    (1.5820, 0.0605, -0.0915, 0.058, 0.22),
    (1.5680, 0.0530, -0.0935, 0.050, 0.26),
    (1.5560, 0.0420, -0.0905, 0.042, 0.29),
    (1.5490, 0.0290, -0.0800, 0.034, 0.30),
    (1.5530, 0.0180, -0.0500, 0.020, 0.30),
])
ROW_V = np.append((Z_TOP - ROWS[:-1, 0]) / (Z_TOP - Z_CHIN) * V_CHIN, 1.0)
EYE_X, EYE_Z = 0.0315, 1.6680


def v_of_z(z):
    return (Z_TOP - z) / (Z_TOP - Z_CHIN) * V_CHIN


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def bump(x, z, cx, cz, rx, rz):
    return np.exp(-((x - cx) / rx) ** 2 - ((z - cz) / rz) ** 2)


# nose: height and half width down the bridge
NOSE_Z = [1.612, 1.619, 1.6245, 1.632, 1.641, 1.655, 1.670, 1.684]
NOSE_H = [0.000, 0.0040, 0.0195, 0.0270, 0.0225, 0.0135, 0.0060, 0.000]
NOSE_W = [0.012, 0.0150, 0.0175, 0.0170, 0.0140, 0.0115, 0.0105, 0.012]


def beard(x, y, z):
    """0..1 mask of the trimmed full beard and moustache."""
    ax = np.abs(x)
    # cheek line: from the sideburn in front of the ear down to the mouth corner
    line = np.interp(ax, [0.0, 0.020, 0.030, 0.045, 0.060, 0.072, 0.080],
                     [1.6165, 1.6155, 1.6135, 1.6190, 1.6320, 1.6560, 1.6800])
    m = smooth(line - z, -0.0015, 0.0055)
    m = m * smooth(-y, -0.016, -0.004)                         # stops at the ear
    lips = ((x / 0.0215) ** 2 + ((z - 1.6015) / 0.0070) ** 2)
    return m * smooth(lips, 0.75, 1.25)


def surface(theta, v, relief=True):
    theta, v = np.asarray(theta, float), np.asarray(v, float)
    z = np.interp(v, ROW_V, ROWS[:, 0])
    w, f, b, k = (np.interp(v, ROW_V, ROWS[:, i]) for i in range(1, 5))
    s, c = np.sin(theta), np.cos(theta)
    x = w * s
    yc = 0.004
    ac = np.abs(c)
    y = np.where(c >= 0, yc - (yc - f) * ac ** 0.78, yc + (b - yc) * ac ** 0.92)
    z = z + k * (y - f)                                        # the jaw line climbs to the ear
    if not relief:
        return x, y, z
    face = smooth(c, 0.05, 0.35)
    ax = np.abs(x)
    h, nw = np.interp(z, NOSE_Z, NOSE_H), np.interp(z, NOSE_Z, NOSE_W)
    nose = h * np.clip(1 - (x / nw) ** 2, 0, 1) ** 1.15
    nose = nose + 0.0055 * bump(ax, z, 0.0125, 1.6265, 0.0050, 0.0060)      # nostril wings
    d = nose
    d = d - 0.0085 * bump(ax, z, 0.0300, 1.6690, 0.0135, 0.0095)            # eye sockets
    d = d - 0.0030 * bump(ax, z, 0.0170, 1.6730, 0.0070, 0.0100)
    d = d + 0.0032 * bump(ax, z, EYE_X, 1.6670, 0.0110, 0.0060)             # the eyeball under the lids
    d = d + 0.0035 * bump(ax, z, 0.0300, 1.6865, 0.0200, 0.0055)            # brow ridge
    d = d + 0.0045 * bump(ax, z, 0.0500, 1.6480, 0.0150, 0.0110)            # cheekbones
    d = d - 0.0045 * bump(ax, z, 0.0480, 1.6150, 0.0130, 0.0160)            # hollow of the cheek
    d = d + 0.0024 * bump(ax, z, 0.0060, 1.6065, 0.0140, 0.0040)            # upper lip
    d = d - 0.0010 * bump(ax, z, 0.0000, 1.6020, 0.0230, 0.0018)            # mouth line
    d = d + 0.0045 * bump(ax, z, 0.0000, 1.5965, 0.0140, 0.0038)            # lower lip
    d = d + 0.0040 * bump(ax, z, 0.0000, 1.5640, 0.0160, 0.0100)            # chin
    d = d + 0.0042 * beard(x, y, z) * (1 - 0.9 * bump(x, z, 0, 1.602, 0.030, 0.012))   # the beard has thickness, thin round the mouth
    r = np.hypot(x, y - yc) + 1e-9
    # features push forward on the face, outward toward the sides
    nx, ny = x / r * 0.55, -(1 - 0.45 * np.abs(x / r))
    x = x + d * face * nx
    y = y + d * face * ny
    # beard volume along the jaw, outside the face part
    side = (1 - face) * 0.0036 * beard(x, y, z)
    return x + side * x / r, y + side * (y - yc) / r, z


def u_of_theta(theta):
    """Texture u: the face gets more texels than the back of the head."""
    t = np.abs(theta) / np.pi
    return 0.5 + 0.5 * np.sign(theta) * (1.75 * t - 0.75 * t * t)


def theta_of_u(u):
    q = np.abs(np.asarray(u, float) - 0.5) * 2
    t = (1.75 - np.sqrt(np.maximum(0.0, 1.75 ** 2 - 3.0 * q))) / 1.5
    return np.sign(np.asarray(u, float) - 0.5) * t * np.pi


# hairline height by |theta| (painted scalp stays under the locks)
HAIR_T = [0.00, 0.30, 0.60, 0.85, 1.02, 1.14, 1.36, 1.50, 1.75, 2.00, 2.60, 3.15]
HAIR_Z = [1.742, 1.737, 1.727, 1.708, 1.690, 1.652, 1.648, 1.668, 1.655, 1.622, 1.596, 1.590]


def hairline(theta):
    return np.interp(np.abs(theta), HAIR_T, HAIR_Z)


# ---------------------------------------------------------------- texture layout (512 x 512)
SIZE = 512
RECTS = {                       # x, y, w, h
    "head": (0, 0, 512, 368),
    "hair": (0, 368, 256, 144),
    "skin": (256, 368, 64, 64),     # neck, ears: lit top to bottom
    "hand": (320, 368, 64, 64),     # back of the hand, knuckles, fingers
    "nail": (384, 368, 16, 16),
    "strap": (400, 368, 48, 32),
    "steel": (448, 368, 32, 32),
    "dial": (256, 432, 64, 64),
    "dark": (384, 384, 16, 16),
}


def rect_uv(name, fx, fy):
    """Fractions inside a rect (fy down) -> Blender UV (v up)."""
    x, y, w, h = RECTS[name]
    return (x + 0.5 + fx * (w - 1)) / SIZE, 1 - (y + 0.5 + fy * (h - 1)) / SIZE
