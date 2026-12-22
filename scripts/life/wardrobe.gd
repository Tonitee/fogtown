class_name Wardrobe
## The clothes you own and the ones you have on. Every piece is a separate
## wearable for one slot (top, legs, feet, head, eyes) and can be bought in
## the clothes store (scripts/world/clothes_store.gd).
##
## How a piece is worn: hero.glb holds the body (head, hands, watch) plus one
## mesh per clothing cut ("wear_<cut>", tools/hero/wear.py), all on the same
## rig. Dressing shows the cuts of the outfit and hides the rest.
##  - The hero's own cuts (jacket, jeans, sneakers) are painted on the hero
##    atlas: their pieces are the atlas tiles of the character they were
##    painted for (tools/hero/make_atlas.py <variant>), copied into the
##    wearer's atlas.
##  - Every other cut has its own texture per piece (models/hero/clothes/
##    <id>.png, tools/hero/paint_wear.py), drawn on the cut's cloth surface.
##    Bare skin a cut shows (arms, legs) stays on the wearer's atlas.
## Prices and names are first guesses for review.

const PATH := "user://wardrobe.cfg"
const SLOTS := ["top", "legs", "feet", "head", "eyes"]
const SLOT_TITLE := {"top": "TOPS", "legs": "PANTS", "feet": "SHOES", "head": "HATS", "eyes": "GLASSES"}

## Material names in tools/hero/palette.py SWATCHES order (index = atlas slot).
const SWATCH_ORDER := ["skin", "skin_shadow", "hair", "beard", "jacket", "jacket_panel", "accent", "denim",
	"denim_dark", "shoe", "sole", "watch_band", "watch_face", "zipper", "jacket_dark", "lip"]
## Which atlas materials each atlas cut owns.
const SLOT_MATERIALS := {
	"top": ["jacket", "jacket_panel", "jacket_dark", "accent", "zipper"],
	"legs": ["denim", "denim_dark"],
	"feet": ["shoe", "sole"],
}
## The cuts painted on the hero atlas, per slot.
const ATLAS_CUTS := {"top": "jacket", "legs": "jeans", "feet": "sneakers"}
## Atlases the atlas pieces come from (all painted by tools/hero/make_atlas.py).
const ATLASES := {
	"hero": preload("res://models/hero/hero_atlas.png"),
	"clerk": preload("res://models/hero/clerk_atlas.png"),
	"contractor": preload("res://models/hero/contractor_atlas.png"),
	"motorist_a": preload("res://models/hero/motorist_a_atlas.png"),
	"motorist_b": preload("res://models/hero/motorist_b_atlas.png"),
	# raid crew faces (scripts/raid/crew_looks.gd); a and b also give the leather jackets
	"crew_a": preload("res://models/hero/crew_a_atlas.png"),
	"crew_b": preload("res://models/hero/crew_b_atlas.png"),
	"crew_c": preload("res://models/hero/crew_c_atlas.png"),
	"crew_d": preload("res://models/hero/crew_d_atlas.png"),
	"crew_e": preload("res://models/hero/crew_e_atlas.png"),
	"crew_f": preload("res://models/hero/crew_f_atlas.png"),
}
## The protagonist's own face, hair, hands and watch (mesh "hero_skin",
## tools/hero/hero_v2.py). Everyone else on this rig wears "hero_body".
const OWN_MESHES := ["hero_skin", "hero_hair", "hero_hair_hat"]
const HERO_SKIN := preload("res://models/hero/hero_skin.png")
const CLOTH_DIR := "res://models/hero/clothes/"

## Pieces. "atlas" = a hero-atlas piece (cut from ATLAS_CUTS); otherwise
## "cut" names the mesh and the texture is CLOTH_DIR/<id>.png. "with" = a
## piece that comes along (a suit's trousers). cut "" = nothing in that slot.
const CATALOG := {
	# tops
	"tech_jacket": {"name": "TECH JACKET", "slot": "top", "price": 90, "cut": "shell",
		"detail": "Loose technical shell, charcoal and slate, orange pulls"},
	"wool_jacket": {"name": "WOOL JACKET", "slot": "top", "price": 80, "atlas": "motorist_b",
		"detail": "Burgundy wool, grey trim"},
	"car_coat": {"name": "CAR COAT", "slot": "top", "price": 85, "atlas": "motorist_a",
		"detail": "Tan, brown trim"},
	"work_coat": {"name": "WAXED WORK COAT", "slot": "top", "price": 75, "atlas": "contractor",
		"detail": "Olive wax cotton, brass zip"},
	"work_shirt": {"name": "WORK SHIRT", "slot": "top", "price": 35, "atlas": "clerk",
		"detail": "White cotton, maroon trim"},
	"team_shirt": {"name": "TEAM SHIRT", "slot": "top", "price": 70, "cut": "tee",
		"detail": "Home kit: sky blue and black stripes, white pinstripes"},
	"tee_white": {"name": "WHITE T-SHIRT", "slot": "top", "price": 15, "cut": "tee",
		"detail": "Plain cotton crew neck"},
	"tee_black": {"name": "BLACK T-SHIRT", "slot": "top", "price": 15, "cut": "tee",
		"detail": "Plain cotton crew neck"},
	"tank_white": {"name": "WHITE TANK TOP", "slot": "top", "price": 12, "cut": "tank",
		"detail": "Ribbed cotton"},
	"tank_grey": {"name": "GREY TANK TOP", "slot": "top", "price": 12, "cut": "tank",
		"detail": "Ribbed cotton"},
	"sweat_grey": {"name": "GREY SWEATSHIRT", "slot": "top", "price": 35, "cut": "sweat",
		"detail": "Heather fleece, ribbed cuffs and hem"},
	"sweat_navy": {"name": "NAVY SWEATSHIRT", "slot": "top", "price": 35, "cut": "sweat",
		"detail": "Fleece, ribbed cuffs and hem"},
	"hoodie_black": {"name": "BLACK HOODIE", "slot": "top", "price": 45, "cut": "hoodie",
		"detail": "Pullover, kangaroo pocket"},
	"hoodie_grey": {"name": "GREY HOODIE", "slot": "top", "price": 45, "cut": "hoodie",
		"detail": "Pullover, kangaroo pocket"},
	"hoodie_olive": {"name": "OLIVE HOODIE", "slot": "top", "price": 45, "cut": "hoodie",
		"detail": "Pullover, kangaroo pocket"},
	"shirt_white": {"name": "WHITE DRESS SHIRT", "slot": "top", "price": 40, "cut": "shirt",
		"detail": "Cotton poplin, button cuffs"},
	"shirt_blue": {"name": "BLUE DRESS SHIRT", "slot": "top", "price": 40, "cut": "shirt",
		"detail": "Cotton oxford, button cuffs"},
	"suit_charcoal": {"name": "CHARCOAL SUIT", "slot": "top", "price": 260, "cut": "suit",
		"with": "trousers_charcoal", "detail": "Jacket and trousers, white shirt, wine tie"},
	"suit_navy": {"name": "NAVY SUIT", "slot": "top", "price": 260, "cut": "suit",
		"with": "trousers_navy", "detail": "Jacket and trousers, white shirt, silver tie"},
	"leather_black": {"name": "BLACK LEATHER JACKET", "slot": "top", "price": 140, "atlas": "crew_a",
		"detail": "Black leather, steel zip"},
	"leather_brown": {"name": "BROWN LEATHER JACKET", "slot": "top", "price": 140, "atlas": "crew_b",
		"detail": "Brown leather, brass zip"},
	"waistcoat_black": {"name": "WAISTCOAT AND SHIRT", "slot": "top", "price": 95, "cut": "waistcoat",
		"detail": "Black waistcoat, blue shirt, navy tie"},
	"waistcoat_wine": {"name": "DEALER'S WAISTCOAT", "slot": "top", "price": 95, "cut": "waistcoat",
		"detail": "Wine waistcoat, white shirt, bow tie"},
	"plate_black": {"name": "PLATE CARRIER", "slot": "top", "price": 220, "cut": "plate",
		"detail": "Black armour vest over an olive T-shirt"},
	"coat_charcoal": {"name": "CHARCOAL OVERCOAT", "slot": "top", "price": 190, "cut": "coat",
		"detail": "Double-breasted wool, three-quarter length"},
	"apron_white": {"name": "COOK'S APRON", "slot": "top", "price": 25, "cut": "apron",
		"detail": "Canvas bib apron over a white T-shirt"},
	"track_navy": {"name": "TRACK JACKET", "slot": "top", "price": 55, "cut": "sweat",
		"detail": "Navy, white stripes, full zip"},
	"cardigan_brown": {"name": "CARDIGAN", "slot": "top", "price": 50, "cut": "sweat",
		"detail": "Brown knit over a shirt and tie"},
	# legs
	"blue_jeans": {"name": "BLUE JEANS", "slot": "legs", "price": 45, "cut": "denim",
		"detail": "Loose straight leg, mid blue, worn in"},
	"black_trousers": {"name": "BLACK TROUSERS", "slot": "legs", "price": 50, "atlas": "motorist_b",
		"detail": "Wool blend"},
	"grey_slacks": {"name": "GREY SLACKS", "slot": "legs", "price": 50, "atlas": "motorist_a",
		"detail": "Light wool"},
	"canvas_trousers": {"name": "CANVAS WORK TROUSERS", "slot": "legs", "price": 40, "atlas": "contractor",
		"detail": "Brown duck canvas"},
	"charcoal_trousers": {"name": "CHARCOAL TROUSERS", "slot": "legs", "price": 40, "atlas": "clerk",
		"detail": "Hard-wearing twill"},
	"shorts_khaki": {"name": "KHAKI SHORTS", "slot": "legs", "price": 30, "cut": "shorts",
		"detail": "Cotton chino, knee length"},
	"shorts_team": {"name": "TEAM SHORTS", "slot": "legs", "price": 35, "cut": "shorts",
		"detail": "Home kit: black, white side stripes"},
	"shorts_denim": {"name": "DENIM SHORTS", "slot": "legs", "price": 30, "cut": "shorts",
		"detail": "Cut-off jeans"},
	"trousers_charcoal": {"name": "CHARCOAL SUIT TROUSERS", "slot": "legs", "price": 90, "cut": "trousers",
		"detail": "Pressed crease, black belt"},
	"trousers_navy": {"name": "NAVY SUIT TROUSERS", "slot": "legs", "price": 90, "cut": "trousers",
		"detail": "Pressed crease, black belt"},
	"trackpants_navy": {"name": "TRACK PANTS", "slot": "legs", "price": 40, "cut": "trousers",
		"detail": "Navy, white side stripes"},
	# feet
	"black_sneakers": {"name": "BLACK SNEAKERS", "slot": "feet", "price": 55, "cut": "hitop",
		"detail": "Black mesh and leather, sculpted sole"},
	"brown_shoes": {"name": "BROWN LEATHER SHOES", "slot": "feet", "price": 60, "atlas": "motorist_a",
		"detail": "Dark sole"},
	"tan_boots": {"name": "TAN WORK BOOTS", "slot": "feet", "price": 65, "atlas": "contractor",
		"detail": "Oiled leather"},
	"runners_grey": {"name": "RUNNING SHOES", "slot": "feet", "price": 80, "cut": "runners",
		"detail": "Grey mesh, foam sole, orange flash"},
	"court_white": {"name": "SPORT SHOES", "slot": "feet", "price": 70, "cut": "court",
		"detail": "White leather court trainers"},
	"skate_black": {"name": "SKATE SHOES", "slot": "feet", "price": 60, "cut": "skate",
		"detail": "Black suede, gum sole"},
	"boots_brown": {"name": "LEATHER BOOTS", "slot": "feet", "price": 95, "cut": "boots",
		"detail": "Lace-up, lug sole"},
	"oxfords_black": {"name": "BLACK OXFORDS", "slot": "feet", "price": 85, "cut": "oxfords",
		"detail": "Polished leather dress shoes"},
	# head
	"no_hat": {"name": "NO HAT", "slot": "head", "price": 0, "cut": "", "detail": "Take it off"},
	"cap_navy": {"name": "NAVY CAP", "slot": "head", "price": 20, "cut": "cap",
		"detail": "Six panels, curved peak"},
	"cap_team": {"name": "TEAM CAP", "slot": "head", "price": 25, "cut": "cap",
		"detail": "Black, sky blue peak"},
	"beanie_charcoal": {"name": "BEANIE", "slot": "head", "price": 15, "cut": "beanie",
		"detail": "Charcoal rib knit"},
	"bucket_khaki": {"name": "BUCKET HAT", "slot": "head", "price": 20, "cut": "bucket",
		"detail": "Khaki canvas"},
	"flatcap_tweed": {"name": "FLAT CAP", "slot": "head", "price": 30, "cut": "flatcap",
		"detail": "Brown tweed"},
	# eyes
	"no_glasses": {"name": "NO GLASSES", "slot": "eyes", "price": 0, "cut": "", "detail": "Take them off"},
	"sunglasses_black": {"name": "SUNGLASSES", "slot": "eyes", "price": 40, "cut": "sunglasses",
		"detail": "Black frames, dark lenses"},
	"glasses_tortoise": {"name": "GLASSES", "slot": "eyes", "price": 50, "cut": "glasses",
		"detail": "Tortoiseshell frames"},
}
## Display order per slot (the legacy store displays use top/legs/feet).
const ORDER := {
	"top": ["tech_jacket", "wool_jacket", "car_coat", "work_coat", "work_shirt"],
	"legs": ["blue_jeans", "black_trousers", "grey_slacks", "canvas_trousers", "charcoal_trousers"],
	"feet": ["black_sneakers", "brown_shoes", "tan_boots"],
}
## What he owns and wears on a new game.
const START := {"top": "tech_jacket", "legs": "blue_jeans", "feet": "black_sneakers", "head": "no_hat",
	"eyes": "no_glasses"}

## Mannequin: matte off-white body; the clothes are real pieces.
const MANNEQUIN := Color(0.80, 0.78, 0.74)
const MANNEQUIN_SHADOW := Color(0.66, 0.64, 0.60)

static var owned: Array = []
## Goes up whenever what he wears changes (the character screen redresses).
static var version := 0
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
	version += 1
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
	for p in _with(id):
		if not owned.has(p):
			owned.append(p)
	save()


static func wear(id: String) -> void:
	load_wardrobe()
	for p in _with(id):
		worn[CATALOG[p].slot] = p
	version += 1
	save()


## What you have on, with `id` (and what comes with it) swapped in (for
## trying it on).
static func outfit_with(id: String) -> Dictionary:
	load_wardrobe()
	var o := worn.duplicate()
	if id != "":
		for p in _with(id):
			o[CATALOG[p].slot] = p
	return o


## A piece and the pieces that come with it (a suit: jacket and trousers).
static func _with(id: String) -> Array:
	var out := [id]
	if CATALOG[id].has("with"):
		out.append(CATALOG[id].with)
	return out


## The mesh a piece is worn as ("" = nothing).
static func cut(id: String) -> String:
	var info: Dictionary = CATALOG[id]
	if info.has("atlas"):
		return ATLAS_CUTS[info.slot]
	return info.cut


static func is_atlas_piece(id: String) -> bool:
	return CATALOG[id].has("atlas")


## Hooks up a freshly instanced hero.glb (Humanoid.build): the body and the
## atlas surfaces of every cut get `mat`, cloth surfaces get a material per
## slot, and only the hero's own cuts (jacket, jeans, sneakers) show, as on
## every NPC that shares the mesh. Returns {wear: {cut: MeshInstance3D},
## cloth_surface: {cut: surface index}, cloth: {slot: ShaderMaterial}}.
static func prepare(hero: Node, mat: ShaderMaterial) -> Dictionary:
	var wear := {}
	var surf := {}
	var cloth := {}
	var skin: ShaderMaterial = null
	var own := {}                         # the protagonist's body: {mesh name: node}
	var shared: MeshInstance3D = null     # everyone else's
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name) in OWN_MESHES:
			if skin == null:
				skin = ShaderMaterial.new()
				skin.shader = Humanoid.PSX_TEXTURED
				skin.set_shader_parameter("albedo_texture", HERO_SKIN)
			m.material_override = skin
			m.visible = false
			own[String(m.name)] = m
			continue
		if not String(m.name).begins_with("wear_"):
			m.material_override = mat
			shared = m
			continue
		var c := String(m.name).trim_prefix("wear_")
		wear[c] = m
		for i in m.mesh.get_surface_count():
			var sm := m.mesh.surface_get_material(i)
			if sm and String(sm.resource_name).begins_with("cloth"):
				surf[c] = i
			else:
				m.set_surface_override_material(i, mat)
		m.visible = c in ATLAS_CUTS.values()
	for slot in SLOTS:
		var cm := ShaderMaterial.new()
		cm.shader = Humanoid.PSX_TEXTURED
		cloth[slot] = cm
	return {"wear": wear, "cloth_surface": surf, "cloth": cloth, "skin_material": skin,
		"own_body": own, "shared_body": shared}


## Puts an outfit ({slot: id}; missing slots = what you wear, or the
## starting outfit on a mannequin) on a body built by Humanoid.build.
## `base` is the atlas the face, hair and skin come from (an NPC's own).
static func dress(body: Dictionary, outfit := {}, mannequin := false, base := "hero") -> void:
	load_wardrobe()
	var o: Dictionary = (START if mannequin else worn).duplicate()
	o.merge(outfit, true)
	(body.material as ShaderMaterial).set_shader_parameter("albedo_texture", texture(o, mannequin, base))
	if not body.has("wear"):
		return
	if not body.own_body.is_empty() and body.shared_body != null:
		var is_hero := base == "hero" and not mannequin
		var hat := cut(o.head) != ""
		for n in body.own_body:
			(body.own_body[n] as MeshInstance3D).visible = is_hero and (n == "hero_skin" or (n == "hero_hair_hat") == hat)
		(body.shared_body as MeshInstance3D).visible = not is_hero
	var cuts := {}
	for slot in SLOTS:
		var id: String = o[slot]
		var c := cut(id)
		cuts[c] = true
		if c != "" and not is_atlas_piece(id) and body.cloth_surface.has(c) and body.wear.has(c):
			var cm: ShaderMaterial = body.cloth[slot]
			cm.set_shader_parameter("albedo_texture", piece_texture(id))
			(body.wear[c] as MeshInstance3D).set_surface_override_material(body.cloth_surface[c], cm)
	for c in body.wear:
		(body.wear[c] as MeshInstance3D).visible = cuts.has(c)


## Frees the clothing cuts a body isn't wearing (every hero-based body
## carries all ~25 of them, hidden): people who never change clothes keep
## only what they have on. Humanoid.build calls it at the end of the frame
## the body was made in, after it was dressed.
static func trim(body: Dictionary) -> void:
	if not body.has("wear"):
		return
	for n in body.own_body.keys():
		var b: MeshInstance3D = body.own_body[n]
		if is_instance_valid(b) and not b.visible:
			body.own_body.erase(n)
			b.get_parent().remove_child(b)
			b.queue_free()
	for c in body.wear.keys():
		var m: MeshInstance3D = body.wear[c]
		if is_instance_valid(m) and not m.visible:
			body.wear.erase(c)
			m.get_parent().remove_child(m)
			m.queue_free()


## The hero's atlas wearing `outfit`, made once per combination. Only the
## atlas pieces change it; cloth pieces have their own textures.
static func texture(outfit: Dictionary, mannequin := false, base := "hero") -> Texture2D:
	var ids := []
	for slot in SLOT_MATERIALS:
		var id: String = outfit[slot]
		ids.append(id if is_atlas_piece(id) else "")
	var key := "%s|%s|%s" % [mannequin, base, "|".join(ids)]
	if _textures.has(key):
		return _textures[key]
	var tex: Texture2D
	if not mannequin and base == "hero" and ids == ["", "", ""]:
		tex = ATLASES.hero
	else:
		var img: Image = (_mannequin_image() if mannequin else _image(base)).duplicate()
		var i := 0
		for slot in SLOT_MATERIALS:
			var src := _image(CATALOG[ids[i]].atlas if ids[i] != "" else "hero")
			i += 1
			for m in SLOT_MATERIALS[slot]:
				_copy_material(img, src, m)
		tex = ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


## A piece's own texture: its atlas (hero cuts) or its cloth texture.
static func piece_texture(id: String) -> Texture2D:
	if is_atlas_piece(id):
		return ATLASES[CATALOG[id].atlas]
	if not _cloth_textures.has(id):
		_cloth_textures[id] = load(CLOTH_DIR + id + ".png")
	return _cloth_textures[id]


static var _cloth_textures := {}
static var _hidden: ShaderMaterial


## A piece on its own, as it hangs in the store: the garment's real mesh in
## the "hang" pose (arms straight down, legs together) with the wearer's
## skin left out, so a top hangs from its shoulders like on a hanger. The
## node's origin is where the feet would be; the shoulders' top is 1.49 m
## up, a hat sits at 1.70, glasses at 1.67. Cloth pieces only.
static func ghost(parent: Node3D, id: String) -> Node3D:
	var hero: Node3D = Humanoid.HERO_SCENE.instantiate()
	parent.add_child(hero)
	if _hidden == null:
		_hidden = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { discard; }\n"
		_hidden.shader = sh
	var c := cut(id)
	var mat := ShaderMaterial.new()
	mat.shader = Humanoid.PSX_TEXTURED
	mat.set_shader_parameter("albedo_texture", piece_texture(id))
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name) != "wear_" + c:
			m.get_parent().remove_child(m)     # only the piece itself hangs there
			m.queue_free()
			continue
		m.visible = true
		m.visibility_range_end = EnvProps.VIEW_DISTANCE
		for i in m.mesh.get_surface_count():
			var sm := m.mesh.surface_get_material(i)
			var cloth := sm != null and String(sm.resource_name).begins_with("cloth")
			m.set_surface_override_material(i, mat if cloth else _hidden)
	var anim: AnimationPlayer = hero.find_child("AnimationPlayer", true, false)
	anim.play("hang")
	anim.seek(0.0, true)
	anim.pause()
	AnimLod.freeze(hero)              # hangs still: posed once, never again
	return hero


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
