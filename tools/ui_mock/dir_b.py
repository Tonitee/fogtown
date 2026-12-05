"""Direction B: The detective's phone. Inter, sentence case, compass strip instead of a minimap,
map / jobs / messages / character live on a phone he pulls out."""
import sys
from common import *
import dir_a

OUT = sys.argv[1]
W80 = a(WHITE, 0.82)
W50 = a(WHITE, 0.5)
Y = YEL + (255,)


def compass(im, cx, y, w, small=False):
    vgrad(im, 0, 170, 0.45, 0.0)
    half = w / 2
    fov = math.radians(200)          # degrees of heading shown across the strip
    rrect(im, (cx - half, y, cx + half, y + 1.5), 0.5, fill=a(WHITE, 0.25))
    letters = {0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW'}
    for deg in range(0, 360, 15):
        ang = math.radians(deg)
        rel = (ang + math.pi) % (2 * math.pi) - math.pi
        if abs(rel) > fov / 2:
            continue
        x = cx + rel / (fov / 2) * half
        fade = 1 - (abs(rel) / (fov / 2)) ** 3
        if deg in letters:
            text(im, (x, y - 12), letters[deg], inter(22 if len(letters[deg]) == 1 else 17, 'SemiBold'), a(WHITE, 0.9 * fade), anchor='ms', shadow=0.5)
        else:
            rrect(im, (x - 0.75, y - 8, x + 0.75, y), 0.5, fill=a(WHITE, 0.35 * fade))
    # places: icon over the strip, distance under
    marks = [(s['kind'], s['pos']) for s in META['spots'] if s['kind'] in ('home', 'deli', 'jobs', 'gas')]
    marks.append(('marker', (-152, 31)))
    for kind, (wx, wz) in marks:
        rel, dist = bearing(wx, wz)
        if abs(rel) > fov / 2:
            continue
        x = cx + rel / (fov / 2) * half
        col = Y if kind == 'marker' else a(WHITE, 0.9)
        icon(im, 'pin' if kind == 'marker' else SPOT_ICON[kind], x, y + 30, 26, col, 1.7)
        text(im, (x, y + 66), f'{int(dist)} m', inter(16, 'Medium'), a(col[:3], 0.8 if kind != 'marker' else 1), anchor='ms', shadow=0.6)


def hud(frame, touch=False):
    im = frame.copy()
    Wd, Hd = im.size
    vgrad(im, Hd - 260, Hd, 0.0, 0.5)
    compass(im, Wd / 2, 64, 820 if not touch else 760)
    cx = Wd / 2
    if not touch:
        # low health: hairline only, bottom left
        icon(im, 'heart', 78, Hd - 70, 26, a(RED, 0.95), 1.8)
        rrect(im, (104, Hd - 71.5, 324, Hd - 68.5), 1.5, fill=a(WHITE, 0.18))
        rrect(im, (104, Hd - 71.5, 104 + 220 * 0.24, Hd - 68.5), 1.5, fill=a(RED, 0.95))
        rx = Wd - 70
        w = text(im, (rx, Hd - 56), '48', inter(28, 'Medium'), W50, anchor='rs')
        w2 = text(im, (rx - w - 12, Hd - 54), '12', inter(64, 'SemiBold'), a(WHITE, 0.92), anchor='rs')
        icon(im, 'pistol', rx - w - 12 - w2 - 40, Hd - 78, 46, W80, 1.5)
    else:
        rx = Wd - 70
        w = text(im, (rx, 80), '48', inter(26, 'Medium'), W50, anchor='rs')
        w2 = text(im, (rx - w - 12, 82), '12', inter(52, 'SemiBold'), a(WHITE, 0.92), anchor='rs')
        icon(im, 'pistol', rx - w - 12 - w2 - 36, 62, 40, W80, 1.5)
    # subtitle on one line: name in yellow, then the line
    sy = Hd - 170 if not touch else Hd - 175
    f1, f2 = inter(30, 'SemiBold'), inter(30, 'Regular')
    line = 'Hey, detective. Got work if you want it.'
    w = text_w('Contractor   ', f1) + text_w(line, f2)
    x = cx - w / 2
    x += text(im, (x, sy), 'Contractor   ', f1, Y, anchor='ls', shadow=0.6)
    text(im, (x, sy), line, f2, a(WHITE, 0.95), anchor='ls', shadow=0.7)
    if not touch:
        f = inter(24, 'Medium')
        tw = text_w('Get in', f)
        x = cx - (40 + 14 + tw) / 2
        keycap(im, x, Hd - 120, 'E', inter(22, 'SemiBold'))
        text(im, (x + 54, Hd - 100), 'Get in', f, W80, anchor='lm', shadow=0.5)
    # a message arrives on his phone: small toast, top right
    tx, ty = (Wd - 70, 150) if not touch else (Wd - 70, 140)
    icon(im, 'phone', tx - 300, ty + 4, 30, Y, 1.7)
    text(im, (tx - 276, ty - 6), 'Rita', inter(22, 'SemiBold'), a(WHITE, 0.95), anchor='ls', shadow=0.6)
    text(im, (tx - 276, ty + 24), 'Come by the bar after dark.', inter(20, 'Regular'), a(WHITE, 0.7), anchor='ls', shadow=0.6)
    return im


def pause(frame):
    im = blur_dark(frame, 16, 0.5)
    Wd, Hd = im.size
    arr = np.zeros((Hd, 900, 4), np.uint8)
    arr[..., 3] = (np.linspace(0.45, 0, 900)[None, :] * 255).astype(np.uint8)
    im.alpha_composite(Image.fromarray(arr, 'RGBA'))
    x = 150
    text(im, (x, 250), 'Paused', inter(26, 'SemiBold'), Y, anchor='ls')
    y = 350
    for i, s in enumerate(['Resume', 'Settings', 'Controls', 'Restart']):
        if i == 0:
            rrect(im, (x - 26, y - 40, x - 22, y + 4), 2, fill=Y)
        text(im, (x, y), s, inter(54, 'SemiBold' if i == 0 else 'Medium'), a(WHITE, 0.98 if i == 0 else 0.45), anchor='ls')
        y += 86
    text(im, (x, y + 40), 'Quit to title', inter(26, 'Medium'), a(WHITE, 0.3), anchor='ls')
    text(im, (Wd - 150, 250), 'Day 1 · 08:03', inter(26, 'Medium'), W80, anchor='rs')
    text(im, (Wd - 150, 290), 'Downtown', inter(22, 'Regular'), W50, anchor='rs')
    text(im, (Wd - 150, 340), '$340', inter(38, 'SemiBold'), W80, anchor='rs')
    hf = inter(20, 'Medium')
    xx = x
    for k, lab in [('Esc', 'Resume'), ('W S', 'Choose'), ('Enter', 'Select')]:
        xx += keycap(im, xx, Hd - 130, k, hf, a(WHITE, 0.6), 38) + 12
        xx += text(im, (xx, Hd - 111), lab, hf, a(WHITE, 0.6), anchor='lm') + 40
    return im


PW, PH = 520, 980          # phone, portrait


def phone(im, cx, cy, screen_fn, tab):
    x0, y0 = cx - PW / 2, cy - PH / 2
    # shadow + body
    sh = Image.new('RGBA', im.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([x0 + 10, y0 + 20, x0 + PW + 10, y0 + PH + 20], 64, fill=(0, 0, 0, 150))
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(24)))
    rrect(im, (x0, y0, x0 + PW, y0 + PH), 62, fill=(16, 17, 19, 255), outline=(70, 72, 76, 255), width=2)
    sx0, sy0, sx1, sy1 = x0 + 16, y0 + 16, x0 + PW - 16, y0 + PH - 16
    scr = Image.new('RGBA', (int(sx1 - sx0), int(sy1 - sy0)), (10, 11, 13, 255))
    screen_fn(scr)
    # status bar
    text(scr, (34, 40), '08:03', inter(20, 'SemiBold'), a(WHITE, 0.9), anchor='ls')
    for i in range(4):
        rrect(scr, (scr.width - 92 + i * 9, 36 - 4 - i * 3, scr.width - 86 + i * 9, 36), 1, fill=a(WHITE, 0.9 if i < 3 else 0.35))
    rrect(scr, (scr.width - 48, 22, scr.width - 22, 36), 3, outline=a(WHITE, 0.8), width=1.5)
    rrect(scr, (scr.width - 46, 24, scr.width - 34, 34), 2, fill=a(WHITE, 0.8))
    # tab bar
    vgrad(scr, scr.height - 130, scr.height, 0.0, 0.0)
    tb = Image.new('RGBA', (scr.width, 110), (14, 15, 17, 235))
    scr.alpha_composite(tb, (0, scr.height - 110))
    tabs = [('map', 'Map'), ('jobs', 'Jobs'), ('chat', 'Messages'), ('user', 'Me')]
    tw = scr.width / 4
    for i, (ic, lab) in enumerate(tabs):
        col = Y if i == tab else a(WHITE, 0.55)
        tx = tw * i + tw / 2
        icon(scr, ic, tx, scr.height - 72, 30, col, 1.7)
        text(scr, (tx, scr.height - 32), lab, inter(15, 'Medium'), col, anchor='ms')
        if ic == 'chat':
            circle(scr, tx + 16, scr.height - 86, 9, fill=a(RED, 1))
            text(scr, (tx + 16, scr.height - 86), '1', inter(13, 'Bold'), a(WHITE, 1), anchor='mm')
    rrect(scr, (scr.width / 2 - 70, scr.height - 12, scr.width / 2 + 70, scr.height - 7), 2.5, fill=a(WHITE, 0.5))
    # round screen corners
    m = Image.new('L', scr.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, scr.width - 1, scr.height - 1], 48, fill=255)
    scr.putalpha(ImageChops_mul(scr.getchannel('A'), m))
    im.alpha_composite(scr, (int(sx0), int(sy0)))


def ImageChops_mul(a1, a2):
    from PIL import ImageChops
    return ImageChops.multiply(a1, a2)


def map_app(scr):
    W, H = scr.size
    k = 2.6
    c = to_map(-72, 14)
    mv, to = map_view(W, H, 4, center=(c[0] * k, c[1] * k), scale=k / 4)
    scr.alpha_composite(mv)
    # route: along the avenue then down to the market (yellow = the active thing)
    route = [PLAYER_W, (3, 0), (-140, 0), (-140, 31), (-152, 31)]
    pts = [to(*p) for p in route]
    lay = Image.new('RGBA', (W * 4, H * 4), (0, 0, 0, 0))
    ImageDraw.Draw(lay).line([(x * 4, y * 4) for x, y in pts], fill=Y, width=20, joint='curve')
    scr.alpha_composite(lay.resize((W, H), Image.LANCZOS))
    for gx, gz in gangster_dots():
        circle(scr, *to(gx, gz), 4, fill=a(RED, 0.95))
    for s in META['spots']:
        sx, sy = to(*s['pos'])
        if 0 < sx < W and 0 < sy < H:
            circle(scr, sx, sy, 15, fill=(14, 15, 17, 235))
            icon(scr, SPOT_ICON[s['kind']], sx, sy, 17, a(WHITE, 0.92), 1.8)
    sx, sy = to(-152, 31)
    circle(scr, sx, sy, 19, fill=Y)
    icon(scr, 'market', sx, sy, 20, (20, 18, 12, 255), 2.0)
    player_arrow(scr, *to(*PLAYER_W), 12, (255, 255, 255, 255))
    # header + search card
    vgrad(scr, 0, 220, 0.95, 0.0, col=(10, 11, 13))
    text(scr, (34, 108), 'Map', inter(44, 'Bold'), a(WHITE, 0.98), anchor='ls')
    rrect(scr, (24, H - 250, W - 24, H - 140), 22, fill=(20, 21, 24, 240))
    icon(scr, 'market', 70, H - 195, 30, Y, 1.8)
    text(scr, (104, H - 202), 'Old market', inter(24, 'SemiBold'), a(WHITE, 0.95), anchor='ls')
    text(scr, (104, H - 170), 'Food stalls · open 06–18', inter(18, 'Regular'), a(WHITE, 0.55), anchor='ls')
    text(scr, (W - 50, H - 186), '160 m', inter(24, 'SemiBold'), Y, anchor='rs')


def me_app(scr):
    W, H = scr.size
    text(scr, (34, 108), 'Me', inter(44, 'Bold'), a(WHITE, 0.98), anchor='ls')
    # ID card with the hero
    rrect(scr, (24, 140, W - 24, 380), 22, fill=(22, 23, 26, 255))
    hero = Image.open(CAP + '/a/hero.png').convert('RGBA')
    hero = hero.crop(hero.getbbox())
    hero = hero.resize((hero.width * 1, hero.height * 1), Image.NEAREST)
    hero = hero.resize((int(hero.width * 1.05), int(hero.height * 1.05)), Image.NEAREST)
    im2 = hero.crop((0, 0, hero.width, 210))
    scr.alpha_composite(im2, (60, 160))
    text(scr, (220, 205), 'Detective', inter(28, 'SemiBold'), a(WHITE, 0.95), anchor='ls')
    text(scr, (220, 238), 'Fogtown PD', inter(17, 'Regular'), a(WHITE, 0.5), anchor='ls')
    for i, (lab, f, col) in enumerate([('Health', 0.6, RED), ('Fullness', 0.6, (230, 160, 70))]):
        yy = 290 + i * 40
        text(scr, (220, yy), lab, inter(16, 'Medium'), a(WHITE, 0.6), anchor='ls')
        rrect(scr, (220, yy + 10, W - 56, yy + 12), 1, fill=a(WHITE, 0.15))
        rrect(scr, (220, yy + 10, 220 + (W - 276) * f, yy + 12), 1, fill=a(col, 0.95))
    y = 440
    text(scr, (34, y - 16), 'Stats', inter(18, 'SemiBold'), a(WHITE, 0.5), anchor='ls')
    for i, (name, eff, v) in enumerate(dir_a.STATS):
        name = name.capitalize()
        hi = i == 1
        y += 54
        text(scr, (34, y), name, inter(24, 'SemiBold'), a(WHITE, 0.95), anchor='ls')
        text(scr, (W - 34, y), str(v), inter(24, 'SemiBold'), Y if hi else a(WHITE, 0.95), anchor='rs')
        text(scr, (34, y + 24), eff, inter(16, 'Regular'), a(WHITE, 0.45), anchor='ls')
        rrect(scr, (190, y - 9, W - 80, y - 7), 1, fill=a(WHITE, 0.12))
        rrect(scr, (190, y - 9, 190 + (W - 270) * v / 100, y - 7), 1, fill=Y if hi else a(WHITE, 0.7))
        y += 4


def phone_screen(frame, app, tab):
    im = blur_dark(frame, 7, 0.45)
    Wd, Hd = im.size
    phone(im, Wd / 2 + 180, Hd / 2 + 20, app, tab)
    # hints on the left, quiet
    hf = inter(20, 'Medium')
    y = Hd / 2 - 60
    text(im, (150, y - 50), 'Phone', inter(26, 'SemiBold'), Y, anchor='ls')
    for k, lab in [('1–4', 'Switch app'), ('WASD', 'Move map' if tab == 0 else 'Scroll'), ('Click', 'Set marker' if tab == 0 else 'Open'), ('Tab', 'Put phone away')]:
        keycap(im, 150, y, k, hf, a(WHITE, 0.6), 38)
        text(im, (150 + 96, y + 19), lab, hf, a(WHITE, 0.7), anchor='lm')
        y += 58
    return im


def touch(frame):
    im = hud(frame, touch=True)
    Wd, Hd = im.size
    circle(im, 250, Hd - 250, 150, fill=(10, 12, 15, 40), outline=a(WHITE, 0.22), width=2)
    circle(im, 250, Hd - 250, 54, fill=a(WHITE, 0.2), outline=a(WHITE, 0.5), width=2)
    bx, by = Wd - 230, Hd - 230
    dir_a.touch_btn(im, bx, by, 92, 'fire')
    dir_a.touch_btn(im, bx - 200, by + 70, 62, 'aim')
    dir_a.touch_btn(im, bx - 150, by - 150, 56, 'jump')
    dir_a.touch_btn(im, bx + 10, by - 215, 50, 'reload')
    dir_a.touch_btn(im, bx - 350, by + 110, 50, 'crouch')
    dir_a.touch_btn(im, Wd - 100, by - 370, 46, 'swap')
    dir_a.touch_btn(im, bx - 380, by - 70, 58, 'car', active=True)
    # phone replaces the minimap: tap it for map / jobs / messages / me
    dir_a.touch_btn(im, 110, 110, 50, 'phone')
    circle(im, 145, 75, 11, fill=a(RED, 1))
    text(im, (145, 75), '1', inter(14, 'Bold'), a(WHITE, 1), anchor='mm')
    icon(im, 'pause', 110, 230, 34, a(WHITE, 0.8), 2.2)
    return im


if __name__ == '__main__':
    fr = game_frame('a')
    hud(fr).convert('RGB').save(f'{OUT}/B1_street_hud.png')
    pause(fr).convert('RGB').save(f'{OUT}/B2_pause.png')
    phone_screen(fr, map_app, 0).convert('RGB').save(f'{OUT}/B3_map_on_phone.png')
    phone_screen(fr, me_app, 3).convert('RGB').save(f'{OUT}/B4_character_on_phone.png')
    touch(game_frame('t')).convert('RGB').save(f'{OUT}/B5_phone_touch.png')
