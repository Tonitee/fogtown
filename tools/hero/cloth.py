"""Layout of a clothing piece's own texture (128x128), shared by the mesh
builder (tools/hero/wear.py) and the painter (tools/hero/paint_wear.py).

Every new cut (tee, hoodie, shorts, boots, cap...) is a separate mesh in
hero.glb whose cloth faces are UV-mapped into this layout. A piece is one
texture in this layout (models/hero/clothes/<piece>.png), so a cut can come
in any number of colourways without touching the mesh. Bare skin that a cut
shows (forearms under a tee, shins under shorts) stays on the hero atlas, so
it always matches the wearer's skin.

    x 0-63    y 0-63   body    main panel (torso, legs, shoe upper, crown)
    x 64-95   y 0-63   sleeve  sleeves (or a second big part)
    x 96-127  y 0-63   body2   hood, collar, seat, brim...
    y 64-95, 16x32 each: rib dark trim x1 x2 x3 x4 x5
    y 96-103, 8x8 each: flat swatches in TILES order (caps, tiny parts)
"""
SIZE = 128
TILES = {
    "body": (0, 0, 64, 64),
    "sleeve": (64, 0, 32, 64),
    "body2": (96, 0, 32, 64),
    "rib": (0, 64, 16, 32),
    "dark": (16, 64, 16, 32),
    "trim": (32, 64, 16, 32),
    "x1": (48, 64, 16, 32),
    "x2": (64, 64, 16, 32),
    "x3": (80, 64, 16, 32),
    "x4": (96, 64, 16, 32),
    "x5": (112, 64, 16, 32),
}
ORDER = list(TILES)
SWATCH_Y = 96


def tile_rect(name):
    """(u0, v_top, u1, v_bottom) in Blender UV space, half a texel inset."""
    x, y, w, h = TILES[name]
    return ((x + 0.5) / SIZE, 1 - (y + 0.5) / SIZE, (x + w - 0.5) / SIZE, 1 - (y + h - 0.5) / SIZE)


def swatch_px(name):
    i = ORDER.index(name)
    return (i % 16) * 8, SWATCH_Y + (i // 16) * 8


def swatch_uv(name):
    x, y = swatch_px(name)
    return ((x + 4) / SIZE, 1 - (y + 4) / SIZE)


# Height range (z, metres, Blender) each torso / leg loft spans: the painter
# maps tile rows to heights with these (row 0 = top), so pockets, plackets,
# lapels and stripes land where they belong on the body.
TOP_Z = {          # cut: (hem, top of the shoulders)
    "tee": (0.83, 1.50), "tank": (0.83, 1.50), "sweat": (0.85, 1.50), "hoodie": (0.84, 1.50),
    "shirt": (0.82, 1.50), "suit": (0.78, 1.50),
    "waistcoat": (0.82, 1.50), "plate": (0.83, 1.50), "coat": (0.60, 1.50), "apron": (0.83, 1.50),
    "shell": (0.84, 1.50),
}
