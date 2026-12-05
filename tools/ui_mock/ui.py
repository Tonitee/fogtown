"""Shared helpers for the modern-UI mockups: fonts, text, gradients, line icons, map styling."""
import math, json
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

BAR = '/tmp/fonts/package/files/barlow-condensed-latin-%d-normal.woff'
INTER = '/usr/share/fonts/opentype/inter/Inter-%s.otf'
CAP = '/tmp/cap'

WHITE = (255, 255, 255)
YEL = (242, 193, 78)
RED = (230, 72, 60)


def barlow(size, w=500):
    return ImageFont.truetype(BAR % w, size)


def inter(size, w='Regular'):
    return ImageFont.truetype(INTER % w, size)


def a(col, alpha):
    return (col[0], col[1], col[2], int(255 * alpha))


def upscale(path, k=4):
    im = Image.open(path).convert('RGBA')
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def text(im, xy, s, font, fill, anchor='la', spacing=0, shadow=0.0):
    """Draw text on an RGBA image via an overlay (proper alpha). spacing = letter spacing px."""
    lay = Image.new('RGBA', im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    if spacing:
        w = text_w(s, font, spacing)
        x, y = xy
        if anchor[0] == 'm':
            x -= w / 2
        elif anchor[0] == 'r':
            x -= w
        for ch in s:
            d.text((x, y), ch, font=font, fill=fill, anchor='l' + anchor[1])
            x += font.getlength(ch) + spacing
    else:
        d.text(xy, s, font=font, fill=fill, anchor=anchor)
    if shadow:
        sh = Image.new('RGBA', im.size, (0, 0, 0, 0))
        sh.putalpha(lay.getchannel('A').point(lambda v: int(v * shadow)))
        sh = sh.filter(ImageFilter.GaussianBlur(3))
        im.alpha_composite(sh)
    im.alpha_composite(lay)
    return text_w(s, font, spacing)


def text_w(s, font, spacing=0):
    return font.getlength(s) + spacing * max(len(s) - 1, 0)


def overlay(im, fn):
    lay = Image.new('RGBA', im.size, (0, 0, 0, 0))
    fn(ImageDraw.Draw(lay))
    im.alpha_composite(lay)


def vgrad(im, y0, y1, a0, a1, x0=0, x1=None, col=(0, 0, 0)):
    """Vertical soft gradient band."""
    x1 = im.width if x1 is None else x1
    h = y1 - y0
    g = np.linspace(a0, a1, h)[:, None] * np.ones((1, x1 - x0))
    arr = np.zeros((h, x1 - x0, 4), np.uint8)
    arr[..., :3] = col
    arr[..., 3] = (g * 255).astype(np.uint8)
    im.alpha_composite(Image.fromarray(arr, 'RGBA'), (x0, y0))


def radial(im, cx, cy, rx, ry, alpha, col=(0, 0, 0)):
    """Soft dark ellipse, fading to nothing at the edge (for corner legibility)."""
    W, H = im.size
    y, x = np.mgrid[0:H, 0:W]
    d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
    g = np.clip(1 - d, 0, 1) ** 1.6 * alpha
    arr = np.zeros((H, W, 4), np.uint8)
    arr[..., :3] = col
    arr[..., 3] = (g * 255).astype(np.uint8)
    im.alpha_composite(Image.fromarray(arr, 'RGBA'))


def blur_dark(im, r=14, dark=0.55, tint=(8, 10, 14)):
    b = im.convert('RGB').filter(ImageFilter.GaussianBlur(r)).convert('RGBA')
    b.alpha_composite(Image.new('RGBA', im.size, tint + (int(255 * dark),)))
    return b


# ---------------------------------------------------------------- line icons
def _heart():
    pts = []
    for i in range(41):
        t = i / 40 * 2 * math.pi
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((12 + x * 0.62, 11.5 - y * 0.62))
    return [('line', pts)]


def _arcpts(cx, cy, r, a0, a1, n=24):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


ICONS = {
    'heart': _heart(),
    'bowl': [('line', _arcpts(12, 11, 8, 0, 180) + [(4, 11), (20, 11)]), ('line', [(9, 3), (9, 7)]), ('line', [(13, 3), (13, 7)])],
    'pistol': [('line', [(2, 7), (21, 7), (21, 11), (11, 11), (10, 13), (9.5, 19), (4.5, 19), (6, 11), (2, 11), (2, 7)]), ('line', [(10, 13), (13, 13), (13, 11)])],
    'car': [('line', [(2, 16), (2, 12), (5, 11), (8, 6), (16, 6), (19, 11), (22, 12), (22, 16), (19, 16)]), ('line', [(9.5, 16), (14.5, 16)]), ('line', [(5, 16), (2, 16)]), ('circle', 7.2, 16.5, 2.3), ('circle', 16.8, 16.5, 2.3), ('line', [(5, 11), (19, 11)])],
    'pin': [('line', _arcpts(12, 9.5, 6.5, 145, 395) + [(12, 21)] + _arcpts(12, 9.5, 6.5, 145, 146)[:1]), ('circle', 12, 9.5, 2.2)],
    'jobs': [('rrect', 3, 8, 21, 19, 2), ('line', [(9, 8), (9, 5), (15, 5), (15, 8)]), ('line', [(3, 13), (21, 13)])],
    'user': [('circle', 12, 8, 4), ('line', _arcpts(12, 21, 8, 180, 360))],
    'home': [('line', [(3, 11), (12, 3.5), (21, 11)]), ('line', [(5.5, 9.5), (5.5, 20), (18.5, 20), (18.5, 9.5)]), ('line', [(10, 20), (10, 14), (14, 14), (14, 20)])],
    'cup': [('line', [(5, 8), (6.5, 20), (14.5, 20), (16, 8), (5, 8)]), ('line', _arcpts(16.5, 12, 3, -80, 80)), ('line', [(9, 3), (9, 5.5)]), ('line', [(12, 3), (12, 5.5)])],
    'gas': [('rrect', 4, 4, 14, 20, 1.5), ('line', [(6.5, 7), (11.5, 7), (11.5, 11), (6.5, 11), (6.5, 7)]), ('line', [(14, 9), (17.5, 9), (19, 11), (19, 17), (17, 17)])],
    'police': [('line', [(12, 3), (20, 6), (19, 13), (12, 21), (5, 13), (4, 6), (12, 3)]), ('line', [(12, 8), (13.2, 11), (16, 11), (13.8, 13), (14.6, 16), (12, 14.3), (9.4, 16), (10.2, 13), (8, 11), (10.8, 11), (12, 8)])],
    'market': [('line', [(3, 9), (5, 4), (19, 4), (21, 9)]), ('line', [(3, 9), (21, 9)]), ('line', [(5, 9), (5, 20), (19, 20), (19, 9)]), ('line', [(10, 20), (10, 14), (14, 14), (14, 20)])],
    'ferry': [('line', [(3, 14), (21, 14), (18, 19), (6, 19), (3, 14)]), ('line', [(7, 14), (7, 9), (17, 9), (17, 14)]), ('line', [(11, 9), (11, 5)])],
    'ship': [('line', [(2, 13), (22, 13), (19, 19), (5, 19), (2, 13)]), ('line', [(14, 13), (14, 6), (19, 6), (19, 13)]), ('line', [(5, 13), (5, 10), (11, 10), (11, 13)])],
    'power': [('line', [(13, 2.5), (6, 13.5), (11.5, 13.5), (10.5, 21.5), (18, 10.5), (12.5, 10.5), (13, 2.5)])],
    'bar': [('line', [(5, 4), (19, 4), (12, 12), (5, 4)]), ('line', [(12, 12), (12, 20)]), ('line', [(8, 20), (16, 20)])],
    'chat': [('line', [(4, 5), (20, 5), (20, 16), (11, 16), (6, 20), (7, 16), (4, 16), (4, 5)])],
    'map': [('line', [(3, 6), (9, 4), (15, 6), (21, 4), (21, 18), (15, 20), (9, 18), (3, 20), (3, 6)]), ('line', [(9, 4), (9, 18)]), ('line', [(15, 6), (15, 20)])],
    'gear': [('circle', 12, 12, 3.2), ('circle', 12, 12, 7.5)],
    'jump': [('line', [(12, 18), (12, 4)]), ('line', [(6.5, 9.5), (12, 4), (17.5, 9.5)]), ('line', [(5, 21), (19, 21)])],
    'crouch': [('line', [(12, 3), (12, 15)]), ('line', [(6.5, 9.5), (12, 15), (17.5, 9.5)]), ('line', [(5, 20), (19, 20)])],
    'reload': [('line', _arcpts(12, 12, 7.5, -60, 230)), ('line', [(19.5, 3.5), (15.8, 5.6), (19.4, 9)])],
    'aim': [('circle', 12, 12, 7.5), ('line', [(12, 1.5), (12, 7)]), ('line', [(12, 17), (12, 22.5)]), ('line', [(1.5, 12), (7, 12)]), ('line', [(17, 12), (22.5, 12)])],
    'fire': [('circle', 12, 12, 8.5), ('dot', 12, 12, 2.8)],
    'hand': [('line', [(8, 13), (8, 5.5), (10.5, 5.5), (10.5, 11), (10.5, 3.5), (13, 3.5), (13, 11), (13, 4.5), (15.5, 4.5), (15.5, 11.5), (15.5, 7), (18, 7), (18, 15), (15, 21), (10, 21), (5, 15.5), (5.5, 12.5), (8, 14)])],
    'pause': [('line', [(9, 5), (9, 19)]), ('line', [(15, 5), (15, 19)])],
    'phone': [('rrect', 6.5, 2.5, 17.5, 21.5, 2.5), ('line', [(10.5, 18.5), (13.5, 18.5)])],
    'swap': [('line', [(4, 8), (20, 8)]), ('line', [(16, 4), (20, 8), (16, 12)]), ('line', [(20, 16), (4, 16)]), ('line', [(8, 12), (4, 16), (8, 20)])],
    'run': [('line', [(5, 12), (19, 12)]), ('line', [(13, 6), (19, 12), (13, 18)])],
}


def icon(im, name, cx, cy, size, col, stroke=1.6):
    """Draw a 24-grid line icon centred at (cx,cy), `size` px wide, antialiased."""
    S = 4
    px = size * S
    k = px / 24.0
    lay = Image.new('RGBA', (int(px) + 8 * S, int(px) + 8 * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    o = 4 * S
    w = max(1, int(round(stroke * k)))
    for p in ICONS[name]:
        t = p[0]
        if t == 'line':
            pts = [(o + x * k, o + y * k) for x, y in p[1]]
            d.line(pts, fill=col, width=w, joint='curve')
            for q in (pts[0], pts[-1]):
                d.ellipse([q[0] - w / 2, q[1] - w / 2, q[0] + w / 2, q[1] + w / 2], fill=col)
        elif t == 'circle':
            _, x, y, r = p
            d.ellipse([o + (x - r) * k, o + (y - r) * k, o + (x + r) * k, o + (y + r) * k], outline=col, width=w)
        elif t == 'dot':
            _, x, y, r = p
            d.ellipse([o + (x - r) * k, o + (y - r) * k, o + (x + r) * k, o + (y + r) * k], fill=col)
        elif t == 'rrect':
            _, x0, y0, x1, y1, r = p
            d.rounded_rectangle([o + x0 * k, o + y0 * k, o + x1 * k, o + y1 * k], radius=r * k, outline=col, width=w)
    if name == 'gear':
        for i in range(8):
            ang = i * math.pi / 4
            x0, y0 = 12 + 7.5 * math.cos(ang), 12 + 7.5 * math.sin(ang)
            x1, y1 = 12 + 10.5 * math.cos(ang), 12 + 10.5 * math.sin(ang)
            d.line([(o + x0 * k, o + y0 * k), (o + x1 * k, o + y1 * k)], fill=col, width=w)
    sm = lay.resize((lay.width // S, lay.height // S), Image.LANCZOS)
    im.alpha_composite(sm, (int(round(cx - sm.width / 2)), int(round(cy - sm.height / 2))))


def circle(im, cx, cy, r, fill=None, outline=None, width=2):
    S = 4
    lay = Image.new('RGBA', (int(2 * r + 8) * S, int(2 * r + 8) * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    o = 4 * S
    d.ellipse([o, o, o + 2 * r * S, o + 2 * r * S], fill=fill, outline=outline, width=int(width * S))
    sm = lay.resize((lay.width // S, lay.height // S), Image.LANCZOS)
    im.alpha_composite(sm, (int(round(cx - r - 4)), int(round(cy - r - 4))))


def rrect(im, box, r, fill=None, outline=None, width=2):
    S = 4
    x0, y0, x1, y1 = box
    lay = Image.new('RGBA', (int(x1 - x0 + 8) * S, int(y1 - y0 + 8) * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    o = 4 * S
    d.rounded_rectangle([o, o, o + (x1 - x0) * S, o + (y1 - y0) * S], radius=r * S, fill=fill, outline=outline, width=int(width * S))
    sm = lay.resize((lay.width // S, lay.height // S), Image.LANCZOS)
    im.alpha_composite(sm, (int(x0 - 4), int(y0 - 4)))


def poly(im, pts, fill):
    S = 4
    lay = Image.new('RGBA', (im.width * 1, im.height * 1), (0, 0, 0, 0))
    ImageDraw.Draw(lay).polygon(pts, fill=fill)
    im.alpha_composite(lay)


# ---------------------------------------------------------------- map
META = json.load(open(CAP + '/a/citymap.json'))
_raw = np.array(Image.open(CAP + '/a/citymap.png').convert('RGBA'))
KIND = np.round(_raw[..., 0] / 16).astype(int)
HEIGHT = _raw[..., 1] / 5.0


def to_map(wx, wz):
    return wx - META['origin'][0], wz - META['origin'][1]


PAL_DARK = {0: (14, 16, 19), 1: (24, 34, 44), 2: (52, 50, 46), 3: (30, 32, 34), 4: (44, 46, 49), 5: (62, 64, 68), 6: (34, 44, 36), 7: (78, 80, 84)}


def styled_map(k=4, pal=PAL_DARK):
    """Flat, modern dark map at k px per metre, with soft building shadows."""
    H, W = KIND.shape
    rgb = np.zeros((H, W, 3), np.float32)
    for kind, c in pal.items():
        rgb[KIND == kind] = c
    b = KIND == 7
    lift = np.clip(HEIGHT / 30.0, 0, 1)[..., None] * 34
    rgb = np.where(b[..., None], rgb + lift, rgb)
    im = Image.fromarray(rgb.clip(0, 255).astype(np.uint8), 'RGB').resize((W * k, H * k), Image.NEAREST).convert('RGBA')
    # drop shadow for buildings: shift mask
    mask = Image.fromarray((b * 255).astype(np.uint8)).resize((W * k, H * k), Image.NEAREST)
    sh = Image.new('RGBA', im.size, (0, 0, 0, 0))
    sh.putalpha(mask.point(lambda v: int(v * 0.55)))
    sh = sh.filter(ImageFilter.GaussianBlur(k * 0.8))
    base = im.copy()
    base.alpha_composite(sh, (int(k * 0.8), int(k * 1.2)))
    # put buildings back on top of their own shadow
    base.paste(im, (0, 0), mask)
    # roof edge highlight
    edge = mask.filter(ImageFilter.FIND_EDGES)
    hl = Image.new('RGBA', im.size, (255, 255, 255, 0))
    hl.putalpha(edge.point(lambda v: 40 if v > 0 else 0))
    base.alpha_composite(hl)
    va = Image.fromarray(((KIND != 0) * 255).astype(np.uint8)).resize((W * k, H * k), Image.NEAREST)
    base.putalpha(va)
    return base


SPOT_ICON = {'home': 'home', 'deli': 'cup', 'jobs': 'jobs', 'gas': 'gas', 'police': 'police', 'market': 'market',
             'ferry': 'ferry', 'ship': 'ship', 'power': 'power', 'bar': 'bar'}
SPOT_NAME = {'home': 'Home', 'deli': 'Deli', 'jobs': 'Jobs', 'gas': 'Gas and repairs', 'police': 'Police post',
             'market': 'Old market', 'ferry': 'Ferry', 'ship': 'Freighter', 'power': 'Power station', 'bar': "Rita's bar"}


def player_arrow(im, cx, cy, size, col, heading=0.0):
    pts = [(0, -1), (0.62, 0.75), (0, 0.42), (-0.62, 0.75)]
    c, s = math.cos(heading), math.sin(heading)
    P = [(cx + (x * c - y * s) * size, cy + (x * s + y * c) * size) for x, y in pts]
    S = 4
    lay = Image.new('RGBA', (im.width * S // S, im.height), (0, 0, 0, 0))
    big = Image.new('RGBA', (int(size * 4 + 8) * S, int(size * 4 + 8) * S), (0, 0, 0, 0))
    o = (size * 2 + 4) * S
    ImageDraw.Draw(big).polygon([(o + (x - cx) * S, o + (y - cy) * S) for x, y in P], fill=col, outline=(0, 0, 0, 160))
    sm = big.resize((big.width // S, big.height // S), Image.LANCZOS)
    im.alpha_composite(sm, (int(cx - sm.width / 2), int(cy - sm.height / 2)))


def keycap(im, x, y, key, font, col=(255, 255, 255, 220), h=40, anchor='l'):
    """A thin outlined key with its letter; returns width."""
    w = max(h, text_w(key, font) + 22)
    if anchor == 'm':
        x -= w / 2
    rrect(im, (x, y, x + w, y + h), max(2, h * 0.18), outline=col, width=max(1, round(h / 20)))
    text(im, (x + w / 2, y + h / 2), key, font, col, anchor='mm')
    return w
