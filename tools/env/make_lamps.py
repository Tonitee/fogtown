"""Car lamp masks for shaders/psx_env.gdshader (headlights, tail/brake, reverse).

Finds the painted lamp lenses in the car atlases by their exact paint colours
(tools/env/make_textures.py for the saloon, paint_sports.py for the
convertible) and writes models/env/<kit>_lamps.png, same size as the atlas:
  R = headlight (255 lens, 110 chrome bezel/ring: a faint spill)
  G = red tail lamp, which is also the brake lamp (255 bright lens, 190 deep
      red lens, 150 rear side marker)
  B = reverse lamp (255)
Scripts/vehicles/car.gd sets how bright each group burns.

Run after repainting a car atlas:  python3 tools/env/make_lamps.py
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

# kit -> {paint colour: (R, G, B) mask value}
KITS = {
    "car": {
        (226, 222, 196): (255, 0, 0),    # headlight lens
        (140, 140, 132): (110, 0, 0),    # its bezel
        (190, 46, 38): (0, 255, 0),      # tail lamp, bright strip
        (120, 24, 22): (0, 190, 0),      # tail lamp, deep red
        (150, 30, 26): (0, 150, 0),      # rear side marker
        (210, 206, 200): (0, 0, 255),    # reverse lamp
    },
    "sports": {
        (230, 226, 200): (255, 0, 0),    # round headlamp lens
        (200, 200, 186): (110, 0, 0),    # its inner ring
        (200, 50, 40): (0, 255, 0),      # round tail lamp
    },
}
# The supercar store's cars (paint_supercars.py): LED and TAIL/TAIL_HI colours.
for _k in ("hyper", "aero", "gt"):
    KITS[_k] = {
        (236, 240, 246): (255, 0, 0),    # LED lamp
        (150, 160, 172): (110, 0, 0),    # dim LED segment
        (196, 24, 26): (0, 190, 0),      # tail lamp
        (246, 70, 60): (0, 255, 0),      # tail lamp, bright edge
    }
# Only look inside these tiles (x, y, w, h), plus the side tiles for markers,
# so a matching colour elsewhere in the atlas never lights up.
TILES = {
    "car": [(0, 48, 128, 24), (0, 0, 128, 32)],
    "sports": [(0, 48, 128, 24)],
    "hyper": [(0, 96, 256, 48)], "aero": [(0, 96, 256, 48)], "gt": [(0, 96, 256, 48)],
}


def main():
    for kit, colours in KITS.items():
        atlas = Image.open(os.path.join(ROOT, "models", "env", kit + "_atlas.png")).convert("RGBA")
        out = Image.new("RGB", atlas.size, (0, 0, 0))
        n = 0
        for x0, y0, w, h in TILES[kit]:
            for y in range(y0, y0 + h):
                for x in range(x0, x0 + w):
                    px = atlas.getpixel((x, y))
                    if px[3] >= 128 and px[:3] in colours:
                        out.putpixel((x, y), colours[px[:3]])
                        n += 1
        path = os.path.join(ROOT, "models", "env", kit + "_lamps.png")
        out.save(path)
        print(path, n, "lamp pixels")


if __name__ == "__main__":
    main()
