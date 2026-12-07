"""Tile layout of the dog's 64 px atlas (shared by build_dog.py and paint_dog.py)."""
SIZE = 64
_NAMES = ["black", "tan", "collar", "muzzle_top", "nose", "eye", "mouth", "pad", "claw"]
TILES = {n: ((i % 4) * 16, (i // 4) * 16, 16, 16) for i, n in enumerate(_NAMES)}
