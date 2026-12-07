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
# (The gangster has his own mesh now: see GANGSTER_SWATCHES below.)
VARIANTS = {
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
    # The contractor (job giver on the corner): waxed olive work coat with
    # brass zip and poppers, brown canvas work trousers, tan leather boots,
    # salt-and-pepper hair and stubble, weathered skin. His tweed flat cap and
    # clipboard are props (scripts/world/contractor.gd).
    "contractor": {
        "jacket":       (0.29, 0.30, 0.21),
        "jacket_panel": (0.36, 0.37, 0.27),
        "jacket_dark":  (0.20, 0.21, 0.15),
        "accent":       (0.62, 0.50, 0.26),
        "zipper":       (0.66, 0.56, 0.32),
        "denim":        (0.33, 0.26, 0.19),
        "denim_dark":   (0.24, 0.19, 0.14),
        "hair":         (0.30, 0.29, 0.28),
        "beard":        (0.50, 0.48, 0.45),
        "skin":         (0.76, 0.56, 0.43),
        "skin_shadow":  (0.62, 0.44, 0.34),
        "lip":          (0.58, 0.38, 0.32),
        "watch_band":   (0.30, 0.20, 0.12),
        "watch_face":   (0.70, 0.62, 0.42),
        "shoe":         (0.36, 0.24, 0.13),
        "sole":         (0.14, 0.12, 0.10),
    },
    # Traffic drivers (scripts/vehicles/fleeing_driver.gd, and the one you see
    # at the wheel of the convertible): ordinary townsfolk, two looks.
    # A: tan car coat, grey slacks, brown shoes, dark hair, darker skin.
    "motorist_a": {
        "jacket":       (0.55, 0.45, 0.31),
        "jacket_panel": (0.62, 0.52, 0.37),
        "jacket_dark":  (0.40, 0.32, 0.22),
        "accent":       (0.30, 0.22, 0.15),
        "zipper":       (0.44, 0.36, 0.25),
        "denim":        (0.34, 0.34, 0.33),
        "denim_dark":   (0.24, 0.24, 0.23),
        "hair":         (0.07, 0.06, 0.05),
        "beard":        (0.12, 0.10, 0.08),
        "skin":         (0.55, 0.38, 0.27),
        "skin_shadow":  (0.44, 0.30, 0.21),
        "lip":          (0.42, 0.27, 0.22),
        "watch_band":   (0.30, 0.20, 0.12),
        "watch_face":   (0.80, 0.72, 0.48),
        "shoe":         (0.28, 0.17, 0.09),
        "sole":         (0.12, 0.10, 0.08),
    },
    # B: burgundy wool jacket, black trousers, brown hair, fair skin.
    "motorist_b": {
        "jacket":       (0.34, 0.12, 0.13),
        "jacket_panel": (0.42, 0.17, 0.17),
        "jacket_dark":  (0.22, 0.08, 0.09),
        "accent":       (0.60, 0.58, 0.52),
        "zipper":       (0.55, 0.55, 0.52),
        "denim":        (0.12, 0.12, 0.13),
        "denim_dark":   (0.08, 0.08, 0.09),
        "hair":         (0.30, 0.20, 0.12),
        "beard":        (0.36, 0.25, 0.16),
        "skin":         (0.88, 0.70, 0.58),
        "skin_shadow":  (0.76, 0.58, 0.48),
        "watch_band":   (0.08, 0.08, 0.09),
        "watch_face":   (0.72, 0.74, 0.77),
        "shoe":         (0.06, 0.06, 0.07),
    },
}

# Raid crews (scripts/raid/crew_looks.gd): faces for the gang, worn with
# wardrobe pieces. crew_a / crew_b also give the black and brown leather
# jackets (atlas pieces, sold in the clothes store).
def _stubble(skin, hair, k=0.30):
    return tuple(s * (1 - k) + h * k for s, h in zip(skin, hair))


def _crew(skin, hair, beard, lip=None, **kw):
    d = {"skin": skin, "skin_shadow": tuple(c * 0.84 for c in skin), "hair": hair, "beard": beard,
         "lip": lip or tuple(c * 0.78 for c in skin), "watch_band": (0.08, 0.08, 0.09)}
    d.update(kw)
    return d


VARIANTS.update({
    "crew_a": _crew((0.80, 0.60, 0.48), (0.06, 0.05, 0.05), _stubble((0.80, 0.60, 0.48), (0.06, 0.05, 0.05), 0.35),
                    jacket=(0.08, 0.07, 0.07), jacket_panel=(0.14, 0.13, 0.12), jacket_dark=(0.04, 0.04, 0.04),
                    accent=(0.22, 0.21, 0.20), zipper=(0.58, 0.58, 0.56)),
    "crew_b": _crew((0.42, 0.28, 0.20), (0.05, 0.04, 0.04), _stubble((0.42, 0.28, 0.20), (0.05, 0.04, 0.04), 0.25),
                    jacket=(0.30, 0.18, 0.11), jacket_panel=(0.36, 0.23, 0.14), jacket_dark=(0.20, 0.12, 0.07),
                    accent=(0.16, 0.10, 0.06), zipper=(0.62, 0.52, 0.34)),
    "crew_c": _crew((0.66, 0.47, 0.35), (0.18, 0.12, 0.08), (0.22, 0.16, 0.11)),
    "crew_d": _crew((0.90, 0.72, 0.60), (0.42, 0.22, 0.12), _stubble((0.90, 0.72, 0.60), (0.42, 0.22, 0.12), 0.35)),
    "crew_e": _crew((0.34, 0.22, 0.16), (0.04, 0.04, 0.04), _stubble((0.34, 0.22, 0.16), (0.04, 0.04, 0.04), 0.15)),
    "crew_f": _crew((0.84, 0.66, 0.56), (0.55, 0.55, 0.53), (0.64, 0.63, 0.60)),
})
INDEX = {name: i for i, (name, _) in enumerate(SWATCHES)}

# The gangster has his own mesh (tools/hero/build_gangster.py) and atlas
# (make_gangster_atlas.py) in the same 256 px layout: 16 painted tiles.
GANGSTER_SWATCHES = [
    ("skin",         (0.80, 0.64, 0.54)),
    ("skin_shadow",  (0.64, 0.49, 0.42)),
    ("hair",         (0.07, 0.06, 0.06)),   # slicked back with pomade
    ("stubble",      (0.50, 0.43, 0.40)),   # blue-grey five o'clock shadow
    ("suit",         (0.17, 0.17, 0.19)),   # charcoal pinstripe, double-breasted
    ("suit_light",   (0.25, 0.25, 0.27)),   # shoulders / chest catch the light
    ("suit_dark",    (0.10, 0.10, 0.11)),   # lapels, undersides
    ("shirt",        (0.84, 0.81, 0.72)),   # cream shirt
    ("tie",          (0.45, 0.07, 0.08)),   # oxblood silk tie
    ("hat",          (0.09, 0.09, 0.10)),   # black felt fedora
    ("hat_band",     (0.40, 0.07, 0.08)),   # oxblood band, matches the tie
    ("shoe",         (0.05, 0.05, 0.05)),   # black leather spectators
    ("spat",         (0.80, 0.77, 0.69)),   # cream spats over the shoes
    ("accent",       (0.45, 0.85, 0.55)),   # sickly green carnation: the spirit pact
    ("lip",          (0.56, 0.38, 0.35)),
    ("button",       (0.62, 0.55, 0.40)),   # brass buttons, tie pin, ring
]


def use_swatches(swatches):
    """Switch tile_rect/swatch_uv to another character's swatch list."""
    INDEX.clear()
    INDEX.update({name: i for i, (name, _) in enumerate(swatches)})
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
