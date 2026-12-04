import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from ui import *

MAP3 = styled_map(3)
MAP4 = styled_map(4)
PLAYER_W = META['player']


def bearing(wx, wz):
    dx, dz = wx - PLAYER_W[0], wz - PLAYER_W[1]
    return math.atan2(dx, -dz), math.hypot(dx, dz)


def minimap(im, cx, cy, R, k=3, ring=True, accent=YEL, icons=True, fade=True):
    src = MAP3 if k == 3 else MAP4
    px, py = to_map(*PLAYER_W)
    px, py = px * k, py * k
    crop = src.crop((int(px - R), int(py - R), int(px + R), int(py + R)))
    # soft circular mask
    y, x = np.mgrid[0:2 * R, 0:2 * R]
    d = np.sqrt((x - R + 0.5) ** 2 + (y - R + 0.5) ** 2) / R
    if fade:
        m = np.clip((1 - d) / 0.18, 0, 1) * 0.92
    else:
        m = (d <= 1).astype(float)
    crop.putalpha(Image.fromarray((m * 255).astype(np.uint8)))
    im.alpha_composite(crop, (int(cx - R), int(cy - R)))
    if ring:
        circle(im, cx, cy, R - 1, outline=(255, 255, 255, 60), width=1.5)
        text(im, (cx, cy - R - 4), 'N', barlow(20, 600), a(WHITE, 0.8), anchor='ms')
    if icons:
        for s in META['spots']:
            mx, my = to_map(*s['pos'])
            sx, sy = cx + mx * k - px, cy + my * k - py
            if math.hypot(sx - cx, sy - cy) < R - 16:
                circle(im, sx, sy, 13, fill=(12, 14, 17, 210))
                icon(im, SPOT_ICON[s['kind']], sx, sy, 16, a(WHITE, 0.9), 1.8)
    player_arrow(im, cx, cy, 11, accent + (255,))


def game_frame(name='a', which='clean'):
    return upscale(f'{CAP}/{name}/{which}.png', 4)


def map_view(W, H, k=4, center=None, scale=1.0):
    """The modern map cropped to W x H around center (map px at k)."""
    src = MAP4 if k == 4 else styled_map(k)
    if scale != 1.0:
        src = src.resize((int(src.width * scale), int(src.height * scale)), Image.LANCZOS)
        k = k * scale
    if center is None:
        center = (src.width / 2, src.height / 2)
    x0, y0 = int(center[0] - W / 2), int(center[1] - H / 2)
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    out.alpha_composite(src, (-x0, -y0))
    return out, (lambda wx, wz: ((wx - META['origin'][0]) * k - x0, (wz - META['origin'][1]) * k - y0))


def gangster_dots():
    # positions of the street gangsters from the current map (red marks), approximated in world metres
    return [(14, -6), (12, 2), (4, -12), (-3, 2), (-8, 12)]
