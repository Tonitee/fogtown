"""Direction A: Clean overlay. Barlow Condensed caps, white 80%, yellow = active only, no boxes."""
import sys
from common import *

OUT = sys.argv[1]
W80 = a(WHITE, 0.82)
W50 = a(WHITE, 0.5)
W35 = a(WHITE, 0.35)
Y = YEL + (255,)


def hud(frame, touch=False):
    im = frame.copy()
    Wd, Hd = im.size
    # soft legibility shading only where text sits
    vgrad(im, Hd - 300, Hd, 0.0, 0.55)
    radial(im, 150, 150, 330, 330, 0.35)
    minimap(im, 150 if not touch else 170, 150 if not touch else 160, 112 if not touch else 100)
    # low health: heart + thin line, bottom left
    x0, yb = (64, Hd - 70) if not touch else (300, Hd - 54)
    if not touch:
        icon(im, 'heart', x0 + 14, yb, 28, a(RED, 0.95), 1.8)
        rrect(im, (x0 + 40, yb - 2, x0 + 40 + 220, yb + 2), 2, fill=a(WHITE, 0.18))
        rrect(im, (x0 + 40, yb - 2, x0 + 40 + 220 * 0.24, yb + 2), 2, fill=a(RED, 0.95))
        text(im, (x0 + 272, yb), '24', barlow(26, 500), a(RED, 0.95), anchor='lm')
    # ammo, bottom right
    if not touch:
        rx = Wd - 64
        w = text(im, (rx, Hd - 52), '48', barlow(34, 500), W50, anchor='rs')
        text(im, (rx - w - 10, Hd - 52), '/', barlow(34, 400), W35, anchor='rs')
        w2 = text(im, (rx - w - 30, Hd - 50), '12', barlow(76, 600), a(WHITE, 0.92), anchor='rs')
        icon(im, 'pistol', rx - w - 30 - w2 - 44, Hd - 78, 52, W80, 1.4)
    else:
        rx = Wd - 70
        w = text(im, (rx, 70), '48', barlow(30, 500), W50, anchor='rs')
        w2 = text(im, (rx - w - 14, 72), '12', barlow(58, 600), a(WHITE, 0.92), anchor='rs')
        icon(im, 'pistol', rx - w - 14 - w2 - 36, 50, 42, W80, 1.4)
    # subtitle: speaker in yellow small caps, line in regular, no box
    sy = Hd - 225 if not touch else Hd - 200
    cx = Wd / 2
    text(im, (cx, sy), 'CONTRACTOR', barlow(24, 600), Y, anchor='ms', spacing=3, shadow=0.6)
    text(im, (cx, sy + 44), 'Hey, detective. Got work if you want it.', barlow(40, 400), a(WHITE, 0.95), anchor='ms', shadow=0.7)
    # prompt near the car: key cap + verb
    py = Hd - 100 if not touch else Hd - 120
    if not touch:
        f = barlow(26, 600)
        tw = text_w('GET IN', f, 2)
        x = cx - (40 + 14 + tw) / 2
        keycap(im, x, py - 20, 'E', f)
        text(im, (x + 54, py), 'GET IN', f, W80, anchor='lm', spacing=2, shadow=0.5)
    return im


def pause(frame):
    im = blur_dark(frame, 16, 0.5)
    Wd, Hd = im.size
    # left gradient so the list reads
    arr = np.zeros((Hd, 900, 4), np.uint8)
    arr[..., 3] = (np.linspace(0.45, 0, 900)[None, :] * 255).astype(np.uint8)
    im.alpha_composite(Image.fromarray(arr, 'RGBA'))
    x = 150
    text(im, (x, 250), 'PAUSED', barlow(26, 600), Y, anchor='ls', spacing=5)
    items = ['RESUME', 'SETTINGS', 'CONTROLS', 'RESTART']
    y = 360
    for i, s in enumerate(items):
        if i == 0:
            rrect(im, (x - 26, y - 46, x - 22, y + 2), 2, fill=Y)
            text(im, (x, y), s, barlow(64, 500), a(WHITE, 0.98), anchor='ls', spacing=2)
        else:
            text(im, (x, y), s, barlow(64, 500), a(WHITE, 0.45), anchor='ls', spacing=2)
        y += 92
    # quit
    text(im, (x, y + 40), 'QUIT TO TITLE', barlow(30, 500), a(WHITE, 0.3), anchor='ls', spacing=2)
    # top right context
    f = barlow(28, 500)
    text(im, (Wd - 150, 250), 'DAY 1   08:03', f, W80, anchor='rs', spacing=2)
    text(im, (Wd - 150, 292), 'DOWNTOWN', barlow(24, 500), W50, anchor='rs', spacing=3)
    text(im, (Wd - 150, 340), '$340', barlow(40, 600), W80, anchor='rs')
    # bottom hints
    hf = barlow(24, 500)
    xx = x
    for k, lab in [('ESC', 'RESUME'), ('W S', 'CHOOSE'), ('ENTER', 'SELECT')]:
        xx += keycap(im, xx, Hd - 130, k, hf, a(WHITE, 0.6), 38) + 12
        xx += text(im, (xx, Hd - 111), lab, hf, a(WHITE, 0.6), anchor='lm', spacing=2) + 44
    return im


def tabs(im, active, Wd):
    x = 150
    f = barlow(34, 600)
    for i, s in enumerate(['MAP', 'CHARACTER']):
        col = a(WHITE, 0.98) if i == active else a(WHITE, 0.42)
        w = text(im, (x, 110), s, f, col, anchor='ls', spacing=3)
        if i == active:
            rrect(im, (x, 124, x + w, 127), 1.5, fill=Y)
        x += w + 56
    text(im, (Wd - 150, 110), 'DAY 1   08:03', barlow(28, 500), W80, anchor='rs', spacing=2)


def map_screen(frame):
    Wd, Hd = frame.size
    im = blur_dark(frame, 18, 0.7)
    mv, to = map_view(Wd, Hd, 4, center=(to_map(-115, 8)[0] * 4, to_map(-115, 8)[1] * 4))
    # fade the map into the dark at the edges (no frame)
    y, x = np.mgrid[0:Hd, 0:Wd]
    ex = np.minimum(x, Wd - x) / 260.0
    ey = np.minimum(y, Hd - y) / 200.0
    m = np.clip(np.minimum(ex, ey), 0, 1) ** 0.8
    mv.putalpha(Image.fromarray((np.array(mv.getchannel('A')) / 255.0 * m * 245).astype(np.uint8)))
    im.alpha_composite(mv)
    vgrad(im, 0, 200, 0.6, 0.0)
    vgrad(im, Hd - 160, Hd, 0.0, 0.6)
    # district labels
    for l in META['labels']:
        sx, sy = to(*l['pos'])
        text(im, (sx, sy), l['text'], barlow(30, 500), a(WHITE, 0.45), anchor='mm', spacing=8)
    # route to the marker (yellow = the one active thing)
    mk = (-150, 32)
    for gx, gz in gangster_dots():
        sx, sy = to(gx, gz)
        circle(im, sx, sy, 6, fill=a(RED, 0.95))
    for s in META['spots']:
        sx, sy = to(*s['pos'])
        circle(im, sx, sy, 19, fill=(12, 14, 17, 230), outline=a(WHITE, 0.5), width=1.5)
        icon(im, SPOT_ICON[s['kind']], sx, sy, 22, a(WHITE, 0.92), 1.7)
    # selected spot with name
    sx, sy = to(-152, 31)
    circle(im, sx, sy, 23, fill=(12, 14, 17, 240), outline=Y, width=2.5)
    icon(im, 'market', sx, sy, 24, Y, 1.8)
    text(im, (sx + 36, sy - 8), 'OLD MARKET', barlow(30, 600), a(WHITE, 0.98), anchor='ls', spacing=2, shadow=0.8)
    text(im, (sx + 36, sy + 22), 'Food stalls, open 06:00 to 18:00   ·   160 m', barlow(24, 400), a(WHITE, 0.7), anchor='ls', shadow=0.8)
    px, py = to(*PLAYER_W)
    player_arrow(im, px, py, 16, Y)
    # legend down the left: icon + name, no box
    f = barlow(24, 500)
    y = 330
    text(im, (150, y - 40), 'PLACES', barlow(22, 600), a(WHITE, 0.5), anchor='ls', spacing=4)
    for s in META['spots']:
        icon(im, SPOT_ICON[s['kind']], 162, y - 8, 22, a(WHITE, 0.85), 1.6)
        text(im, (192, y), SPOT_NAME[s['kind']].upper(), f, a(WHITE, 0.75), anchor='ls', spacing=2, shadow=0.6)
        y += 40
    y += 14
    circle(im, 162, y - 9, 6, fill=a(RED, 0.95))
    text(im, (192, y), 'GANGSTER', f, a(WHITE, 0.75), anchor='ls', spacing=2)
    y += 40
    player_arrow(im, 162, y - 9, 10, Y)
    text(im, (192, y), 'YOU', f, a(WHITE, 0.75), anchor='ls', spacing=2)
    tabs(im, 0, Wd)
    hf = barlow(24, 500)
    xx = 150
    for k, lab in [('WASD', 'MOVE'), ('WHEEL', 'ZOOM'), ('CLICK', 'SET MARKER'), ('TAB', 'CLOSE')]:
        xx += keycap(im, xx, Hd - 100, k, hf, a(WHITE, 0.6), 38) + 12
        xx += text(im, (xx, Hd - 81), lab, hf, a(WHITE, 0.6), anchor='lm', spacing=2) + 44
    return im


STATS = [('AGILITY', 'Sprint +6%', 34), ('STRENGTH', 'Punch +12%', 41), ('SHOOTING', 'Spread and kick −9%', 28),
         ('DRIVING', 'Steering and grip +4%', 17), ('CHARM', 'Soon: better prices', 22), ('WITS', 'Soon: sense spirits', 9)]


def character(frame):
    Wd, Hd = frame.size
    im = blur_dark(frame, 18, 0.72)
    hero = Image.open(CAP + '/a/hero.png').convert('RGBA')
    hero = hero.crop(hero.getbbox())
    hero = hero.resize((hero.width * 3, hero.height * 3), Image.NEAREST)
    radial(im, 520, 840, 200, 34, 0.5)
    im.alpha_composite(hero, (520 - hero.width // 2, 850 - hero.height))
    text(im, (520, 215), 'THE DETECTIVE', barlow(28, 600), a(WHITE, 0.6), anchor='ms', spacing=5)
    # health / food under him
    for i, (lab, f, col) in enumerate([('HEALTH', 0.6, RED), ('FULLNESS', 0.6, (230, 160, 70))]):
        yy = 890 + i * 36
        text(im, (330, yy), lab, barlow(22, 600), a(WHITE, 0.55), anchor='lm', spacing=3)
        rrect(im, (450, yy - 1, 710, yy + 1), 1, fill=a(WHITE, 0.15))
        rrect(im, (450, yy - 1, 450 + 260 * f, yy + 1), 1, fill=a(col, 0.9))
    # stats
    x0, x1 = 900, Wd - 150
    y = 270
    text(im, (x0, y - 60), 'STATS', barlow(22, 600), a(WHITE, 0.5), anchor='ls', spacing=4)
    for i, (name, eff, v) in enumerate(STATS):
        soon = eff.startswith('Soon')
        hi = i == 1
        text(im, (x0, y), name, barlow(40, 500), a(WHITE, 0.98 if hi else 0.85), anchor='ls', spacing=3)
        text(im, (x0 + 230, y), eff, barlow(28, 400), a(WHITE, 0.35 if soon else 0.6), anchor='ls')
        text(im, (x1, y), str(v), barlow(44, 600), Y if hi else a(WHITE, 0.9), anchor='rs')
        rrect(im, (x0, y + 16, x1, y + 18), 1, fill=a(WHITE, 0.14))
        rrect(im, (x0, y + 16, x0 + (x1 - x0) * v / 100, y + 18), 1, fill=Y if hi else a(WHITE, 0.75))
        y += 96
    # record as a single quiet row
    y += 30
    text(im, (x0, y - 10), 'RECORD', barlow(22, 600), a(WHITE, 0.5), anchor='ls', spacing=4)
    rec = [('ON FOOT', '4.2 km'), ('DRIVEN', '11.8 km'), ('ACCURACY', '38%'), ('MEALS', '6'), ('JOBS', '3')]
    cw = (x1 - x0) / len(rec)
    for i, (l, v) in enumerate(rec):
        text(im, (x0 + i * cw, y + 46), v, barlow(40, 500), a(WHITE, 0.9), anchor='ls')
        text(im, (x0 + i * cw, y + 80), l, barlow(20, 600), a(WHITE, 0.45), anchor='ls', spacing=3)
    tabs(im, 1, Wd)
    hf = barlow(24, 500)
    xx = 150
    for k, lab in [('1', 'MAP'), ('A D', 'TURN HIM'), ('TAB', 'CLOSE')]:
        xx += keycap(im, xx, Hd - 100, k, hf, a(WHITE, 0.6), 38) + 12
        xx += text(im, (xx, Hd - 81), lab, hf, a(WHITE, 0.6), anchor='lm', spacing=2) + 44
    return im


def touch_btn(im, cx, cy, r, name, active=False, label=None):
    circle(im, cx, cy, r, fill=(10, 12, 15, 70), outline=a(WHITE, 0.32 if not active else 0.0), width=2)
    if active:
        circle(im, cx, cy, r, outline=Y, width=3)
    icon(im, name, cx, cy, r * 0.95, Y if active else a(WHITE, 0.88), 1.6)


def touch(frame):
    im = hud(frame, touch=True)
    Wd, Hd = im.size
    # stick: just a faint ring and knob, no label
    circle(im, 250, Hd - 250, 150, fill=(10, 12, 15, 40), outline=a(WHITE, 0.22), width=2)
    circle(im, 250, Hd - 250, 54, fill=a(WHITE, 0.2), outline=a(WHITE, 0.5), width=2)
    # right cluster
    bx, by = Wd - 230, Hd - 230
    touch_btn(im, bx, by, 92, 'fire')
    touch_btn(im, bx - 200, by + 70, 62, 'aim')
    touch_btn(im, bx - 150, by - 150, 56, 'jump')
    touch_btn(im, bx + 10, by - 215, 50, 'reload')
    touch_btn(im, bx - 350, by + 110, 50, 'crouch')
    touch_btn(im, Wd - 100, by - 370, 46, 'swap')
    # contextual: only while near the car
    touch_btn(im, bx - 380, by - 70, 58, 'car', active=True)
    # pause
    icon(im, 'pause', Wd - 90, 150, 34, a(WHITE, 0.8), 2.2)
    return im


if __name__ == '__main__':
    fr = game_frame('a')
    hud(fr).convert('RGB').save(f'{OUT}/A1_street_hud.png')
    pause(fr).convert('RGB').save(f'{OUT}/A2_pause.png')
    map_screen(fr).convert('RGB').save(f'{OUT}/A3_map.png')
    character(fr).convert('RGB').save(f'{OUT}/A4_character.png')
    touch(game_frame('t')).convert('RGB').save(f'{OUT}/A5_phone_touch.png')
