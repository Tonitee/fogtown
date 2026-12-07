"""Lays out an NPC reference sheet (turnaround, face, atlas, notes) from the
renders made by `build_npc.py <repo> <name> --render <dir>/<name>/r`.
    python3 compose_sheet.py <render_dir> <name> <out.png>
    python3 compose_sheet.py <render_dir> lineup <out.png>   (all five + the hero)"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from npc_specs import NPCS, ORDER  # noqa: E402

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
BG, PANEL, INK, DIM = (30, 32, 36), (90, 95, 102), (232, 226, 210), (170, 170, 168)


def font(size, bold=False):
    return ImageFont.truetype(BOLD if bold else FONT, size)


def make(rdir, name, out):
    spec = NPCS[name]
    d = os.path.join(rdir, name, "r")
    views = [("FRONT", "front"), ("3/4", "three_quarter"), ("SIDE", "side"), ("BACK", "back"), ("WALK", "walk")]
    vw, vh = 360, 1070                      # each view: 300x560 render scaled 2x, cropped to the figure
    face_w = 560
    W = 20 + vw * 5 + 20 + face_w + 20
    notes = spec.get("notes", [])
    wh = 620                                # walk-cycle strip
    H = 70 + vh + 20 + wh + 20 + 34 * len(notes) + 30
    img = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(img)
    dr.text((20, 16), f"{spec['title']}   {spec.get('version', 'v2')}  (for approval)", font=font(30, True), fill=INK)
    x, y = 20, 64
    for label, f in views:
        im = Image.open(os.path.join(d, f"{f}.png")).resize((600, 1120), Image.NEAREST)
        im = im.crop((120, 45, 120 + vw, 45 + vh))
        img.paste(im, (x, y))
        dr.text((x + 10, y + 8), label, font=font(20), fill=INK)
        x += vw
    x += 20
    face = Image.open(os.path.join(d, "face.png")).resize((face_w, face_w), Image.NEAREST)
    img.paste(face, (x, y))
    dr.text((x + 10, y + 8), "FACE", font=font(20), fill=INK)
    ap = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "models", "npc", name,
                      f"{name}_atlas.png")
    atlas = Image.open(ap).resize((400, 400), Image.NEAREST)
    img.paste(atlas, (x, y + face_w + 20))
    dr.text((x + 410, y + face_w + 20), "texture\natlas\n256 px", font=font(18), fill=DIM)
    wy = y + vh + 20
    for i in range(6):
        im = Image.open(os.path.join(d, f"walk_{i}.png")).resize((375, 700), Image.NEAREST)
        im = im.crop((40, 40, 335, 40 + wh))
        img.paste(im, (20 + i * 300, wy))
    dr.text((30, wy + 8), "WALK CYCLE (clothes in motion)", font=font(20), fill=INK)
    ty = wy + wh + 20
    for line in notes:
        dr.text((20, ty), line, font=font(22), fill=INK if not line.startswith("guess") else DIM)
        ty += 34
    img.save(out)
    print("wrote", out)


def lineup(rdir, out):
    names = ["hero"] + ORDER
    labels = {"hero": "the detective (scale)"}
    labels.update({n: NPCS[n]["title"].split("(")[0].strip().title() for n in ORDER})
    cw, chh = 300, 1070
    W, H = 20 + cw * len(names) + 20, 70 + chh + 60
    img = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(img)
    dr.text((20, 16), "HARBOR NEIGHBOURS  line-up, real heights  (for approval)", font=font(30, True), fill=INK)
    x = 20
    for n in names:
        im = Image.open(os.path.join(rdir, n, "r", "three_quarter.png")).resize((600, 1120), Image.NEAREST)
        im = im.crop((150, 45, 150 + cw, 45 + chh))
        img.paste(im, (x, 64))
        dr.text((x + 10, 64 + chh + 12), labels[n], font=font(20), fill=INK)
        x += cw
    img.save(out)
    print("wrote", out)


if __name__ == "__main__":
    rd, nm, op = sys.argv[1:4]
    lineup(rd, op) if nm == "lineup" else make(rd, nm, op)
