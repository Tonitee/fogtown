"""Night window masks for the building atlases (used by shaders/psx_env.gdshader).

For every window tile listed below, finds the glass pixels in the painted atlas
and writes models/env/<kit>_glow.png, same size as the atlas:
  R = 0 no glass, 140 dark glass (lights up at night in some windows),
      255 glass already painted lit (always lit at night)
  G, B = offset from the pixel to the centre of its window, in pixels + 128,
      so the shader can give each window its own random on/off.
Panes split by sash bars are merged into one window when their boxes nearly
touch, so a window is lit or dark as a whole.

Run after make_textures.py:  python3 tools/env/make_glow.py
"""
import os
import sys
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
import layout as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

KITS = {
    "building": (L.BUILDING, ["win", "win_lit", "win_shade", "shop", "shop_door", "entry"]),
    "residential": (L.RESIDENTIAL, ["win", "win_lit", "win_shutter", "balc_door", "balc_door_lit", "lobby"]),
    "harbor": (L.HARBOR, [("wh_door", (12, 30, 40, 12)), "wh_win", "gh_win", "ps_win", "mk_arch", "mk_door", "mk_tower",
                          ("ch_tower", None, "cool"), "ch_front", "bridge_win", "col_shop", "col_win", "col_shop_b",
                          "col_azulejo", ("crane_cab", None, "cool")]),
}
MERGE_GAP = 3   # px: panes closer than this belong to one window


def kind(px, lit_tile, cool_only):
    r, g, b, a = px
    if a < 128:              # paint-mask pixels are walls, never glass
        return 0
    if not cool_only and r >= 150 and r - b >= 45 and g >= r * 0.6:
        return 255           # warm lit glass (brick, rust and wood are darker or redder)
    if lit_tile and r >= 100 and r - b >= 50 and g < 90:
        return 255           # the lampshade silhouette drawn on a lit blind
    if b - r >= 5 and b >= g - 6 and b <= 175 and max(r, g, b) - min(r, g, b) <= 70:
        return 140           # cool dark glass
    return 0


def components(mask, w, h):
    seen = [[False] * w for _ in range(h)]
    boxes = []
    for y in range(h):
        for x in range(w):
            if mask[y][x] and not seen[y][x]:
                stack = [(x, y)]
                seen[y][x] = True
                x0 = x1 = x
                y0 = y1 = y
                while stack:
                    cx, cy = stack.pop()
                    x0, x1, y0, y1 = min(x0, cx), max(x1, cx), min(y0, cy), max(y1, cy)
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if 0 <= nx < w and 0 <= ny < h and mask[ny][nx] and not seen[ny][nx]:
                            seen[ny][nx] = True
                            stack.append((nx, ny))
                if (x1 - x0 + 1) * (y1 - y0 + 1) >= 6:
                    boxes.append([x0, y0, x1, y1])
    merged = True
    while merged:            # join panes whose boxes overlap once grown by MERGE_GAP
        merged = False
        for i in range(len(boxes)):
            for j in range(i + 1, len(boxes)):
                a, b = boxes[i], boxes[j]
                if (a[0] - MERGE_GAP <= b[2] and b[0] - MERGE_GAP <= a[2]
                        and a[1] - MERGE_GAP <= b[3] and b[1] - MERGE_GAP <= a[3]):
                    boxes[i] = [min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3])]
                    del boxes[j]
                    merged = True
                    break
            if merged:
                break
    return boxes


def build(kit):
    table, tiles = KITS[kit]
    atlas = Image.open(os.path.join(ROOT, "models", "env", kit + "_atlas.png")).convert("RGBA")
    out = Image.new("RGB", atlas.size, (0, 128, 128))
    src = atlas.load()
    dst = out.load()
    for entry in tiles:
        # a tile name, or (name, sub-rect inside the tile or None, "cool" = no warm glass)
        name, sub, mode = (entry + (None,) * 2)[:3] if isinstance(entry, tuple) else (entry, None, None)
        tx, ty, tw, th = table[name]
        if sub:
            tx, ty, tw, th = tx + sub[0], ty + sub[1], sub[2], sub[3]
        lit_tile = name.endswith("_lit")
        k = [[kind(src[tx + x, ty + y], lit_tile, mode == "cool") for x in range(tw)] for y in range(th)]
        for bx0, by0, bx1, by1 in components(k, tw, th):
            cx, cy = (bx0 + bx1 + 1) * 0.5, (by0 + by1 + 1) * 0.5
            lit = any(k[y][x] == 255 for y in range(by0, by1 + 1) for x in range(bx0, bx1 + 1))
            for y in range(by0, by1 + 1):
                for x in range(bx0, bx1 + 1):
                    if k[y][x]:
                        dx = int(round(cx - (x + 0.5))) + 128
                        dy = int(round(cy - (y + 0.5))) + 128
                        dst[tx + x, ty + y] = (255 if lit else 140, dx, dy)
    path = os.path.join(ROOT, "models", "env", kit + "_glow.png")
    out.save(path)
    print("wrote", path)


if __name__ == "__main__":
    for kit in (sys.argv[1:] or KITS):
        build(kit)
