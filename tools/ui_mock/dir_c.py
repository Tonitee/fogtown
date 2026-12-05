"""Direction C: Crisp pixel. Same rules (one font, no boxes, one accent, line icons), but every
UI edge is a hard pixel at 2x the game's own pixel size (960x540), so it keeps the PS1 grain
while staying readable. Scaled x2 to 1080p for viewing."""
import sys
from common import *
import dir_a

OUT = sys.argv[1]
Y = YEL + (255,)
MAP2 = styled_map(2)


def F(size, w=600):
    return barlow(size, w)


def crisp(lay, cut=90):
    lay.putalpha(lay.getchannel('A').point(lambda v: 255 if v > cut else 0))
    return lay


def compose(base, draw_fn):
    lay = Image.new('RGBA', base.size, (0, 0, 0, 0))
    draw_fn(lay)
    lay = crisp(lay)
    out = base.copy()
    sh = Image.new('RGBA', base.size, (0, 0, 0, 0))
    sh.putalpha(lay.getchannel('A').point(lambda v: 140 if v else 0))
    out.alpha_composite(sh, (1, 1))
    out.alpha_composite(lay)
    return out


def up(im):
    return im.resize((im.width * 2, im.height * 2), Image.NEAREST).convert('RGB')


def frame2(name):
    return upscale(f'{CAP}/{name}/clean.png', 2)


def hline(l, x, y, w, col, h=2):
    l.alpha_composite(Image.new('RGBA', (max(1, int(w)), h), col), (int(x), int(y)))


def mini(im, cx, cy, R):
    from PIL import ImageChops
    px, py = to_map(*PLAYER_W)
    px, py = px * 2, py * 2
    crop = MAP2.crop((int(px - R), int(py - R), int(px + R), int(py + R)))
    m = Image.new('L', crop.size, 0)
    ImageDraw.Draw(m).ellipse([0, 0, 2 * R - 1, 2 * R - 1], fill=225)
    crop.putalpha(ImageChops.multiply(crop.getchannel('A'), m))
    im.alpha_composite(crop, (cx - R, cy - R))


def hud(fr, touch=False):
    im = fr.copy()
    Wd, Hd = im.size
    vgrad(im, Hd - 150, Hd, 0.0, 0.5)
    mc = (74, 76) if not touch else (78, 74)
    mini(im, *mc, 54)

    def d(l):
        cx0, cy0 = mc
        circle(l, cx0, cy0, 54, outline=a(WHITE, 0.55), width=2)
        text(l, (cx0, cy0 - 60), 'N', F(18), a(WHITE, 0.9), anchor='ms')
        px, py = to_map(*PLAYER_W)
        for s in META['spots']:
            mx, my = to_map(*s['pos'])
            sx, sy = cx0 + (mx - px) * 2, cy0 + (my - py) * 2
            if math.hypot(sx - cx0, sy - cy0) < 46:
                circle(l, sx, sy, 8, fill=(12, 14, 17, 255))
                icon(l, SPOT_ICON[s['kind']], sx, sy, 12, a(WHITE, 1), 2.4)
        player_arrow(l, cx0, cy0 + 1, 8, Y)
        cx = Wd / 2
        sy = Hd - 112 if not touch else Hd - 100
        text(l, (cx, sy), 'CONTRACTOR', F(16), Y, anchor='ms', spacing=2)
        text(l, (cx, sy + 24), 'Hey, detective. Got work if you want it.', F(24, 500), a(WHITE, 1), anchor='ms')
        if not touch:
            f = F(17)
            kw = keycap(l, cx - 50, Hd - 64, 'E', f, a(WHITE, 0.9), 22)
            text(l, (cx - 50 + kw + 8, Hd - 53), 'GET IN', f, a(WHITE, 0.9), anchor='lm', spacing=2)
            icon(l, 'heart', 32, Hd - 34, 16, a(RED, 1), 2.2)
            hline(l, 48, Hd - 35, 110, a(WHITE, 0.3))
            hline(l, 48, Hd - 35, 26, a(RED, 1))
            rx = Wd - 30
            w = text(l, (rx, Hd - 24), '48', F(20, 500), a(WHITE, 0.6), anchor='rs')
            w2 = text(l, (rx - w - 6, Hd - 22), '12', F(44), a(WHITE, 1), anchor='rs')
            icon(l, 'pistol', rx - w - 6 - w2 - 20, Hd - 38, 26, a(WHITE, 0.95), 2.0)
        else:
            rx = Wd - 34
            w = text(l, (rx, 40), '48', F(20, 500), a(WHITE, 0.6), anchor='rs')
            w2 = text(l, (rx - w - 6, 42), '12', F(38), a(WHITE, 1), anchor='rs')
            icon(l, 'pistol', rx - w - 6 - w2 - 18, 28, 24, a(WHITE, 0.95), 2.0)
    return compose(im, d)


def hints(l, x, y, items, f):
    for k, lab in items:
        x += keycap(l, x, y, k, f, a(WHITE, 0.75), 22) + 8
        x += text(l, (x, y + 11), lab, f, a(WHITE, 0.75), anchor='lm', spacing=2) + 26


def pause(fr):
    im = blur_dark(fr, 8, 0.5)
    Wd, Hd = im.size
    arr = np.zeros((Hd, 450, 4), np.uint8)
    arr[..., 3] = (np.linspace(0.45, 0, 450)[None, :] * 255).astype(np.uint8)
    im.alpha_composite(Image.fromarray(arr, 'RGBA'))

    def d(l):
        x = 76
        text(l, (x, 126), 'PAUSED', F(17), Y, anchor='ls', spacing=4)
        y = 182
        for i, s in enumerate(['RESUME', 'SETTINGS', 'CONTROLS', 'RESTART']):
            if i == 0:
                l.alpha_composite(Image.new('RGBA', (2, 24), Y), (x - 14, y - 24))
            text(l, (x, y), s, F(34, 500), a(WHITE, 1 if i == 0 else 0.5), anchor='ls', spacing=2)
            y += 46
        text(l, (x, y + 20), 'QUIT TO TITLE', F(17), a(WHITE, 0.35), anchor='ls', spacing=2)
        text(l, (Wd - 76, 126), 'DAY 1   08:03', F(18), a(WHITE, 0.9), anchor='rs', spacing=2)
        text(l, (Wd - 76, 150), 'DOWNTOWN', F(16), a(WHITE, 0.55), anchor='rs', spacing=2)
        text(l, (Wd - 76, 184), '$340', F(28), a(WHITE, 0.9), anchor='rs')
        hints(l, x, Hd - 70, [('ESC', 'RESUME'), ('W S', 'CHOOSE'), ('ENTER', 'SELECT')], F(16))
    return compose(im, d)


def tabs(l, active, Wd):
    x = 76
    for i, s in enumerate(['MAP', 'CHARACTER']):
        w = text(l, (x, 56), s, F(22), a(WHITE, 1 if i == active else 0.5), anchor='ls', spacing=2)
        if i == active:
            hline(l, x, 63, w, Y)
        x += w + 30
    text(l, (Wd - 76, 56), 'DAY 1   08:03', F(18), a(WHITE, 0.9), anchor='rs', spacing=2)


def map_screen(fr):
    im = blur_dark(fr, 10, 0.72)
    Wd, Hd = im.size
    k = 1.75
    mp = MAP2.resize((int(MAP2.width * k / 2), int(MAP2.height * k / 2)), Image.NEAREST)
    ox, oy = 230, 78
    im.alpha_composite(mp, (ox, oy))
    to = lambda wx, wz: (ox + (wx - META['origin'][0]) * k, oy + (wz - META['origin'][1]) * k)

    def d(l):
        for t in META['labels']:
            text(l, to(*t['pos']), t['text'], F(17), a(WHITE, 0.55), anchor='mm', spacing=5)
        for gx, gz in gangster_dots():
            x, y = to(gx, gz)
            l.alpha_composite(Image.new('RGBA', (4, 4), a(RED, 1)), (int(x) - 2, int(y) - 2))
        for s in META['spots']:
            x, y = to(*s['pos'])
            circle(l, x, y, 10, fill=(12, 14, 17, 255), outline=a(WHITE, 0.55), width=1)
            icon(l, SPOT_ICON[s['kind']], x, y, 13, a(WHITE, 1), 2.4)
        x, y = to(-152, 31)
        circle(l, x, y, 12, fill=(12, 14, 17, 255), outline=Y, width=2)
        icon(l, 'market', x, y, 15, Y, 2.3)
        text(l, (x + 20, y - 2), 'OLD MARKET', F(18), a(WHITE, 1), anchor='ls', spacing=2)
        text(l, (x + 20, y + 16), '160 M', F(15, 500), a(WHITE, 0.7), anchor='ls', spacing=2)
        player_arrow(l, *to(*PLAYER_W), 9, Y)
        tabs(l, 0, Wd)
        y = 150
        text(l, (40, y - 22), 'PLACES', F(15), a(WHITE, 0.5), anchor='ls', spacing=3)
        for s in META['spots']:
            icon(l, SPOT_ICON[s['kind']], 48, y - 6, 13, a(WHITE, 0.9), 2.4)
            text(l, (62, y), SPOT_NAME[s['kind']].upper(), F(15), a(WHITE, 0.8), anchor='ls', spacing=1)
            y += 22
        hints(l, 76, Hd - 46, [('WASD', 'MOVE'), ('WHEEL', 'ZOOM'), ('CLICK', 'MARKER'), ('TAB', 'CLOSE')], F(16))
    return compose(im, d)


def character(fr):
    im = blur_dark(fr, 10, 0.72)
    Wd, Hd = im.size
    hero = Image.open(CAP + '/a/hero.png').convert('RGBA')
    hero = hero.crop(hero.getbbox())
    hero = hero.resize((int(hero.width * 1.6), int(hero.height * 1.6)), Image.NEAREST)
    radial(im, 230, 418, 90, 14, 0.5)
    im.alpha_composite(hero, (230 - hero.width // 2, 422 - hero.height))

    def d(l):
        tabs(l, 1, Wd)
        text(l, (230, 106), 'THE DETECTIVE', F(16), a(WHITE, 0.6), anchor='ms', spacing=4)
        x0, x1 = 440, Wd - 76
        y = 140
        text(l, (x0, y - 28), 'STATS', F(15), a(WHITE, 0.5), anchor='ls', spacing=3)
        for i, (name, eff, v) in enumerate(dir_a.STATS):
            hi = i == 1
            soon = eff.startswith('Soon')
            text(l, (x0, y), name, F(24, 500), a(WHITE, 1), anchor='ls', spacing=2)
            text(l, (x0 + 130, y), eff.upper(), F(15, 500), a(WHITE, 0.4 if soon else 0.62), anchor='ls', spacing=1)
            text(l, (x1, y), str(v), F(26), Y if hi else a(WHITE, 1), anchor='rs')
            hline(l, x0, y + 8, x1 - x0, a(WHITE, 0.22))
            hline(l, x0, y + 8, (x1 - x0) * v / 100, Y if hi else a(WHITE, 0.85))
            y += 44
        y += 18
        text(l, (x0, y), 'RECORD', F(15), a(WHITE, 0.5), anchor='ls', spacing=3)
        rec = [('ON FOOT', '4.2 KM'), ('DRIVEN', '11.8 KM'), ('ACCURACY', '38%'), ('MEALS', '6'), ('JOBS', '3')]
        cw = (x1 - x0) / 5
        for i, (lab, v) in enumerate(rec):
            text(l, (x0 + i * cw, y + 30), v, F(22, 500), a(WHITE, 0.95), anchor='ls')
            text(l, (x0 + i * cw, y + 48), lab, F(14), a(WHITE, 0.5), anchor='ls', spacing=1)
        for i, (lab, f, col) in enumerate([('HEALTH', 0.6, RED), ('FULLNESS', 0.6, (230, 160, 70))]):
            yy = 448 + i * 18
            text(l, (140, yy + 5), lab, F(14), a(WHITE, 0.6), anchor='ls', spacing=2)
            hline(l, 230, yy, 110, a(WHITE, 0.3))
            hline(l, 230, yy, 66, a(col, 1))
        hints(l, 76, Hd - 46, [('1', 'MAP'), ('A D', 'TURN HIM'), ('TAB', 'CLOSE')], F(16))
    return compose(im, d)


def touch(fr):
    im = hud(fr, touch=True)
    Wd, Hd = im.size
    bx, by = Wd - 116, Hd - 116
    btns = [(bx, by, 46, 'fire', False), (bx - 100, by + 36, 32, 'aim', False), (bx - 76, by - 76, 28, 'jump', False),
            (bx + 6, by - 108, 25, 'reload', False), (bx - 176, by + 56, 25, 'crouch', False),
            (Wd - 50, by - 186, 23, 'swap', False), (bx - 190, by - 36, 30, 'car', True)]
    fill = Image.new('RGBA', im.size, (0, 0, 0, 0))
    circle(fill, 124, Hd - 124, 76, fill=(10, 12, 15, 40))
    for cx, cy, r, n, act in btns:
        circle(fill, cx, cy, r, fill=(10, 12, 15, 70))
    im.alpha_composite(fill)

    def d(l):
        circle(l, 124, Hd - 124, 76, outline=a(WHITE, 0.4), width=2)
        circle(l, 124, Hd - 124, 26, outline=a(WHITE, 0.75), width=2)
        for cx, cy, r, n, act in btns:
            circle(l, cx, cy, r, outline=Y if act else a(WHITE, 0.55), width=2)
            icon(l, n, cx, cy, r * 0.95, Y if act else a(WHITE, 1), 2.0)
        icon(l, 'pause', Wd - 44, 80, 18, a(WHITE, 0.9), 2.4)
    return compose(im, d)


if __name__ == '__main__':
    fr = frame2('a')
    up(hud(fr)).save(f'{OUT}/C1_street_hud.png')
    up(pause(fr)).save(f'{OUT}/C2_pause.png')
    up(map_screen(fr)).save(f'{OUT}/C3_map.png')
    up(character(fr)).save(f'{OUT}/C4_character.png')
    up(touch(frame2('t'))).save(f'{OUT}/C5_phone_touch.png')
