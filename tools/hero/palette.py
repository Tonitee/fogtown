"""Shared colour palette for the protagonist (sRGB 0-1). Index = swatch slot in the atlas."""
SWATCHES = [
    ("skin",         (0.86, 0.67, 0.55)),
    ("skin_shadow",  (0.74, 0.55, 0.45)),
    ("hair",         (0.10, 0.08, 0.07)),
    ("beard",        (0.74, 0.59, 0.35)),
    ("jacket",       (0.17, 0.18, 0.20)),
    ("jacket_panel", (0.31, 0.34, 0.37)),
    ("accent",       (0.82, 0.46, 0.16)),
    ("denim",        (0.25, 0.36, 0.56)),
    ("denim_dark",   (0.17, 0.25, 0.40)),
    ("shoe",         (0.06, 0.06, 0.07)),
    ("sole",         (0.22, 0.22, 0.23)),
    ("watch_band",   (0.08, 0.08, 0.09)),
    ("watch_face",   (0.72, 0.74, 0.77)),
    ("zipper",       (0.50, 0.51, 0.53)),
    ("jacket_dark",  (0.11, 0.11, 0.13)),
    ("lip",          (0.62, 0.40, 0.34)),
]
INDEX = {name: i for i, (name, _) in enumerate(SWATCHES)}
ATLAS = 256
HEAD_Z0, HEAD_Z1 = 1.545, 1.775   # head texture covers this height band


def tile_rect(name):
    """Painted 16x32 tile for a material (shading, folds, seams baked in).
    Returns (u0, v_top, u1, v_bottom) in Blender UV space."""
    i = INDEX[name]
    tx, ty = 128 + (i % 8) * 16, 128 + (i // 8) * 32
    return ((tx + 0.5) / ATLAS, 1 - (ty + 0.5) / ATLAS, (tx + 15.5) / ATLAS, 1 - (ty + 31.5) / ATLAS)


def tile_px(name):
    i = INDEX[name]
    return 128 + (i % 8) * 16, 128 + (i // 8) * 32


def swatch_uv(name):
    i = INDEX[name]
    px = (i % 16) * 8 + 4
    py = 160 + (i // 16) * 8 + 4
    return (px / ATLAS, 1.0 - py / ATLAS)  # Blender UV origin is bottom-left


# Atlas layout (256x256):
#   rows   0-127, x 0-255: head, cylindrical unwrap, face centred at x=128
#   rows 128-159, x 0-127: hair strands (8 px slice per lock)
#   rows 160-191, x 0-127: flat swatches (caps, tiny parts)
#   rows 128-191, x 128-255: painted 16x32 material tiles
HEAD_ROWS = 128
HAIR_Y0, HAIR_Y1 = 128, 160
