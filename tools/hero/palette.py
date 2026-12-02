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
# Recoloured outfits for NPCs that reuse the hero's mesh and rig.
VARIANTS = {
    # 1930s-style gangster: dark brown pinstripe suit, charcoal trousers,
    # blood-red tie/accents, dark stubble instead of the blond beard.
    "gangster": {
        "jacket":       (0.20, 0.16, 0.13),
        "jacket_panel": (0.33, 0.28, 0.23),
        "jacket_dark":  (0.12, 0.10, 0.08),
        "accent":       (0.55, 0.09, 0.08),
        "zipper":       (0.70, 0.64, 0.50),
        "denim":        (0.22, 0.22, 0.24),
        "denim_dark":   (0.14, 0.14, 0.16),
        "beard":        (0.20, 0.15, 0.12),
        "skin":         (0.80, 0.62, 0.50),
        "skin_shadow":  (0.66, 0.50, 0.40),
        "shoe":         (0.20, 0.12, 0.07),
    },
    # Deli counter clerk: white short-order shirt, maroon trim (matches the
    # coffee cups), charcoal work trousers, greying hair and moustache.
    # His apron and paper cap are separate props (scripts/world/deli_shop.gd).
    "clerk": {
        "jacket":       (0.80, 0.79, 0.74),
        "jacket_panel": (0.86, 0.85, 0.80),
        "jacket_dark":  (0.62, 0.61, 0.57),
        "accent":       (0.50, 0.15, 0.14),
        "zipper":       (0.70, 0.70, 0.66),
        "denim":        (0.24, 0.23, 0.22),
        "denim_dark":   (0.16, 0.16, 0.15),
        "hair":         (0.36, 0.34, 0.32),
        "beard":        (0.52, 0.50, 0.47),
        "skin":         (0.78, 0.58, 0.46),
        "skin_shadow":  (0.64, 0.46, 0.36),
        "watch_band":   (0.78, 0.58, 0.46),
        "watch_face":   (0.78, 0.58, 0.46),
        "shoe":         (0.10, 0.09, 0.08),
    },
}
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
