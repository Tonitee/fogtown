class_name Wardrobe
## The clothes you own and the ones you have on. Every piece is a separate
## wearable for one slot of the hero's outfit (top, legs, feet) and can be
## bought in the clothes store (scripts/world/clothes_store.gd).
##
## How a piece is worn: the hero mesh is the same for every outfit; each
## clothing material (jacket, jacket_panel, denim, shoe, ...) has its own
## painted tile and flat swatch in the 256 px atlas (tools/hero/palette.py).
## A piece is those tiles taken from the atlas it was painted for
## (tools/hero/make_atlas.py <variant>), so wearing one copies them into the
## player's atlas. Same cut, same seams and folds, no clipping.
## Prices and names are first guesses for review.

const PATH := "user://wardrobe.cfg"
const SLOTS := ["top", "legs", "feet"]
const SLOT_TITLE := {"top": "TOPS", "legs": "PANTS", "feet": "SHOES"}

## Material names in tools/hero/palette.py SWATCHES order (index = atlas slot).
const SWATCH_ORDER := ["skin", "skin_shadow", "hair", "beard", "jacket", "jacket_panel", "accent", "denim",
	"denim_dark", "shoe", "sole", "watch_band", "watch_face", "zipper", "jacket_dark", "lip"]
## Which materials each slot owns.
const SLOT_MATERIALS := {
	"top": ["jacket", "jacket_panel", "jacket_dark", "accent", "zipper"],
	"legs": ["denim", "denim_dark"],
	"feet": ["shoe", "sole"],
}
## Atlases the pieces come from (all painted by tools/hero/make_atlas.py).
const ATLASES := {
	"hero": preload("res://models/hero/hero_atlas.png"),
	"clerk": preload("res://models/hero/clerk_atlas.png"),
	"contractor": preload("res://models/hero/contractor_atlas.png"),
	"motorist_a": preload("res://models/hero/motorist_a_atlas.png"),
	"motorist_b": preload("res://models/hero/motorist_b_atlas.png"),
}

const CATALOG := {
	# tops
	"tech_jacket": {"name": "TECH JACKET", "slot": "top", "price": 90, "atlas": "hero",
		"detail": "Charcoal and slate, orange piping"},
	"wool_jacket": {"name": "WOOL JACKET", "slot": "top", "price": 80, "atlas": "motorist_b",
		"detail": "Burgundy wool, grey trim"},
	"car_coat": {"name": "CAR COAT", "slot": "top", "price": 85, "atlas": "motorist_a",
		"detail": "Tan, brown trim"},
	"work_coat": {"name": "WAXED WORK COAT", "slot": "top", "price": 75, "atlas": "contractor",
		"detail": "Olive wax cotton, brass zip"},
	"work_shirt": {"name": "WORK SHIRT", "slot": "top", "price": 35, "atlas": "clerk",
		"detail": "White cotton, maroon trim"},
	# legs
	"blue_jeans": {"name": "BLUE JEANS", "slot": "legs", "price": 45, "atlas": "hero",
		"detail": "Straight leg, mid blue"},
	"black_trousers": {"name": "BLACK TROUSERS", "slot": "legs", "price": 50, "atlas": "motorist_b",
		"detail": "Wool blend"},
	"grey_slacks": {"name": "GREY SLACKS", "slot": "legs", "price": 50, "atlas": "motorist_a",
		"detail": "Light wool"},
	"canvas_trousers": {"name": "CANVAS WORK TROUSERS", "slot": "legs", "price": 40, "atlas": "contractor",
		"detail": "Brown duck canvas"},
	"charcoal_trousers": {"name": "CHARCOAL TROUSERS", "slot": "legs", "price": 40, "atlas": "clerk",
		"detail": "Hard-wearing twill"},
	# feet
	"black_sneakers": {"name": "BLACK SNEAKERS", "slot": "feet", "price": 55, "atlas": "hero",
		"detail": "Chunky sole"},
	"brown_shoes": {"name": "BROWN LEATHER SHOES", "slot": "feet", "price": 60, "atlas": "motorist_a",
		"detail": "Dark sole"},
	"tan_boots": {"name": "TAN WORK BOOTS", "slot": "feet", "price": 65, "atlas": "contractor",
		"detail": "Oiled leather"},
}
## Display order per slot (store shelves and menus).
const ORDER := {
	"top": ["tech_jacket", "wool_jacket", "car_coat", "work_coat", "work_shirt"],
	"legs": ["blue_jeans", "black_trousers", "grey_slacks", "canvas_trousers", "charcoal_trousers"],
	"feet": ["black_sneakers", "brown_shoes", "tan_boots"],
}
## What he owns and wears on a new game.
const START := {"top": "tech_jacket", "legs": "blue_jeans", "feet": "black_sneakers"}

## Mannequin: matte off-white body; the clothes are real pieces.
const MANNEQUIN := Color(0.80, 0.78, 0.74)
const MANNEQUIN_SHADOW := Color(0.66, 0.64, 0.60)

static var owned: Array = []
static var worn := {}
static var _loaded := false
static var _images := {}         # atlas key -> Image (RGBA8)
static var _textures := {}       # outfit key -> Texture2D
static var _mannequin_base: Image


static func load_wardrobe() -> void:
	if _loaded:
		return
	_loaded = true
	owned = START.values()
	worn = START.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for id in cfg.get_value("wardrobe", "owned", []):
		if CATALOG.has(id) and not owned.has(id):
			owned.append(id)
	for slot in SLOTS:
		var id: String = cfg.get_value("worn", slot, START[slot])
		if CATALOG.has(id) and CATALOG[id].slot == slot and owned.has(id):
			worn[slot] = id


## New game: back to the starting outfit (SaveGame.new_game deletes the file).
static func reset() -> void:
	_loaded = false
	owned = []
	worn = {}


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("wardrobe", "owned", owned)
	for slot in SLOTS:
		cfg.set_value("worn", slot, worn[slot])
	cfg.save(PATH)


static func owns(id: String) -> bool:
	load_wardrobe()
	return owned.has(id)


static func wearing(id: String) -> bool:
	load_wardrobe()
	return worn.get(CATALOG[id].slot, "") == id


static func add(id: String) -> void:
	load_wardrobe()
	if not owned.has(id):
		owned.append(id)
	save()


static func wear(id: String) -> void:
	load_wardrobe()
	worn[CATALOG[id].slot] = id
	save()


## What you have on, with `id` swapped into its slot (for trying it on).
static func outfit_with(id: String) -> Dictionary:
	load_wardrobe()
	var o := worn.duplicate()
	if id != "":
		o[CATALOG[id].slot] = id
	return o


## Puts an outfit ({slot: id}; missing slots = what you wear) on a body
## material built by Humanoid.build.
static func dress(mat: ShaderMaterial, outfit := {}) -> void:
	load_wardrobe()
	var o := worn.duplicate()
	o.merge(outfit, true)
	mat.set_shader_parameter("albedo_texture", texture(o))


## The hero's atlas wearing `outfit`, made once per combination.
static func texture(outfit: Dictionary, mannequin := false) -> Texture2D:
	var key := "%s|%s|%s|%s" % [mannequin, outfit.top, outfit.legs, outfit.feet]
	if _textures.has(key):
		return _textures[key]
	var tex: Texture2D
	if not mannequin and outfit.top == START.top and outfit.legs == START.legs and outfit.feet == START.feet:
		tex = ATLASES.hero
	else:
		var img: Image = (_mannequin_image() if mannequin else _image("hero")).duplicate()
		for slot in SLOTS:
			var src := _image(CATALOG[outfit[slot]].atlas)
			for m in SLOT_MATERIALS[slot]:
				_copy_material(img, src, m)
		tex = ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


## A piece's own atlas: what the display garments in the store are drawn with.
static func piece_texture(id: String) -> Texture2D:
	return ATLASES[CATALOG[id].atlas]


static func _image(atlas: String) -> Image:
	if not _images.has(atlas):
		var img: Image = (ATLASES[atlas] as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		_images[atlas] = img
	return _images[atlas]


## Painted tile (16x32) and flat swatch (8x8) of one material.
static func _copy_material(dst: Image, src: Image, material: String) -> void:
	var i := SWATCH_ORDER.find(material)
	dst.blit_rect(src, Rect2i(128 + (i % 8) * 16, 128 + (i / 8) * 32, 16, 32), Vector2i(128 + (i % 8) * 16, 128 + (i / 8) * 32))
	dst.blit_rect(src, Rect2i((i % 16) * 8, 160 + (i / 16) * 8, 8, 8), Vector2i((i % 16) * 8, 160 + (i / 16) * 8))


## Hero atlas with the head, hair, beard, skin and watch painted over in
## mannequin white (the hair locks read as a sculpted head).
static func _mannequin_image() -> Image:
	if _mannequin_base:
		return _mannequin_base
	var img := _image("hero").duplicate() as Image
	for y in 128:
		var c := MANNEQUIN.lerp(MANNEQUIN_SHADOW, 0.15 + 0.35 * float(y) / 128.0)
		img.fill_rect(Rect2i(0, y, 256, 1), c)
	for y in range(128, 160):
		img.fill_rect(Rect2i(0, y, 128, 1), MANNEQUIN.lerp(MANNEQUIN_SHADOW, float(y - 128) / 32.0))
	for m in ["skin", "skin_shadow", "hair", "beard", "lip", "watch_band", "watch_face"]:
		var i := SWATCH_ORDER.find(m)
		var base := MANNEQUIN_SHADOW if m in ["skin_shadow", "watch_band"] else MANNEQUIN
		for y in 32:
			var c := base.lerp(MANNEQUIN_SHADOW, 0.4 * float(y) / 31.0) * Color(1.08 - 0.08 * float(y) / 31.0, 1.08 - 0.08 * float(y) / 31.0, 1.08 - 0.08 * float(y) / 31.0)
			img.fill_rect(Rect2i(128 + (i % 8) * 16, 128 + (i / 8) * 32 + y, 16, 1), c)
		img.fill_rect(Rect2i((i % 16) * 8, 160 + (i / 16) * 8, 8, 8), base)
	_mannequin_base = img
	return img
