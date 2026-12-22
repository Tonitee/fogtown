class_name ClothesStore
extends Node3D
## The clothes store: a walk-in outfitter on the ground floor of a tenement
## (the deli's building shell with a new interior, tools/env/build_clothes.py).
## Every piece in Wardrobe.CATALOG is on display by category:
##   TOPS on face-out hangers along the left wall,
##   T-SHIRTS and SWEATS & HOODIES on the two sides of a freestanding rail,
##   SUITS & SHIRTS on a rail on the back wall,
##   PANTS folded on the table (front row), SHORTS & SUIT TROUSERS (back row),
##   SHOES on the shelf by the right wall (two shelves),
##   HATS & GLASSES on head forms and the glass top of the counter,
## plus three mannequins in full outfits. Walk up to a display and press E: a
## menu lists only that category; moving through it tries the piece on (the
## camera turns round to face you), buying it puts it on for good.
##
## Place this node like a tenement: 10 m x 10 m footprint, shop front +Z.
## Building space here = Blender coords of build_clothes.py as (x, z, -y).
## Guesses for review: the shop sign (CLOTHING), the mannequins' outfits,
## the layout, prices (scripts/life/wardrobe.gd).

## Display spots, from tools/env/build_clothes.py (Blender -> Godot: x, z, -y).
const HOOK := Vector2(-4.62, 1.96)                       # x, height of the hanger hook
const HOOK_ZS := [3.1, 2.4, 1.7, 1.0, 0.3]
const STACKS := [1.18, 1.51, 1.84, 2.17, 2.5, 2.83]      # x along the table, on top 0.78
const STACK_Z := -0.55                                   # PANTS row (legacy folded jeans and trousers)
const STACK_Z2 := -1.05                                  # SHORTS & SUIT TROUSERS row
const SHOE_ZS := [2.05, 1.5, 0.95]                       # along the right-wall shelf at x 4.6, height 1.0
const SHOE_ZS2 := [0.74, 1.12, 1.5, 1.88, 2.26]          # the shelf above, height 1.45
## Freestanding rail (tools/env/build_clothes.py GONDOLA_*): hangers at
## x -1.45 (T-SHIRTS, face +x) and -2.05 (SWEATS & HOODIES, face -x).
const GONDOLA_ZS := [-0.6, -0.04, 0.52, 1.08, 1.64]
## Back wall rail: hangers at z -4.5, facing the room.
const BACK_XS := [-4.0, -3.35, -2.7, -2.05]
## Hanger bar height (top); the shoulders of a hung top rest on it.
const HANGER_TOP := 2.0
## Head forms on the counter (head form widest at 1.20), glasses on the glass.
const HAT_XS := [-1.30, -1.0, -0.7, -0.4, -0.1]
const GLASSES_XS := [0.2, 0.4]
const COUNTER_TOP := 0.95

const TEES := ["team_shirt", "tee_white", "tee_black", "tank_white", "tank_grey"]
const SWEATS := ["sweat_grey", "sweat_navy", "hoodie_black", "hoodie_grey", "hoodie_olive"]
const SUITS := ["suit_charcoal", "suit_navy", "shirt_white", "shirt_blue"]
const SHORTS := ["shorts_khaki", "shorts_team", "shorts_denim", "trousers_charcoal", "trousers_navy", "trackpants_navy"]
## Second freestanding rail (tools/env/build_clothes.py RAIL2_*), along x at
## z 1.9: JACKETS & COATS face the door, WAISTCOATS & WORKWEAR the table.
const JACKETS := ["leather_black", "leather_brown", "coat_charcoal", "track_navy", "cardigan_brown"]
const WORKWEAR := ["waistcoat_black", "waistcoat_wine", "plate_black", "apron_white"]
const RAIL2_Z := 1.9
const RAIL2_XS := [1.1, 1.65, 2.2, 2.75, 3.3]
const NEW_SHOES := ["runners_grey", "court_white", "skate_black", "boots_brown", "oxfords_black"]
const HATS := ["cap_navy", "cap_team", "beanie_charcoal", "bucket_khaki", "flatcap_tweed"]
const GLASSES := ["sunglasses_black", "glasses_tortoise"]

## Mannequins: [x, z, facing yaw, outfit]
const MANNEQUINS := [
	[-3.2, 3.7, -1.9, {"top": "team_shirt", "legs": "shorts_team", "feet": "court_white", "head": "cap_team"}],
	[3.75, 3.75, PI / 2 + 0.28, {"top": "suit_navy", "legs": "trousers_navy", "feet": "oxfords_black",
		"eyes": "sunglasses_black"}],
	[-3.0, -2.2, -2.5, {"top": "hoodie_grey", "legs": "blue_jeans", "feet": "runners_grey", "head": "beanie_charcoal"}],
]
## Open floor where the try-on camera may go (building space x, z).
const ROOM_MIN := Vector2(-4.4, -4.4)
const ROOM_MAX := Vector2(4.4, 4.5)
const ROOM_CENTRE := Vector3(0.0, 0.0, 0.5)
const CAM_DISTANCE := 2.7

var brick := Color(0.42, 0.3, 0.24)
var camera: Camera3D


func _ready() -> void:
	add_to_group("clothes_store")
	_build_shell()
	var shell := get_child_count()
	_build_displays()
	_build_mannequins()
	# everything on show inside is drawn only with the camera near the shop
	var inside := InsideCull.new()
	inside.name = "Inside"
	inside.box = AABB(Vector3(-5, 0, -5), Vector3(10, 4, 10))
	add_child(inside)
	for c in get_children().slice(shell, get_child_count() - 1):
		c.reparent(inside, false)
	camera = Camera3D.new()
	camera.fov = 46.0
	camera.near = 0.1
	camera.far = 60.0
	add_child(camera)


func _build_shell() -> void:
	EnvProps.add(self, "building", "tenement_deli", Vector3.ZERO, 0.0, EnvProps.material("building", false, brick))
	EnvProps.add(self, "building", "tenement_escape", Vector3.ZERO, 0.0, EnvProps.material("building", true))
	EnvProps.add(self, "clothes", "clothes_interior", Vector3.ZERO, 0.0, EnvProps.material("clothes"))
	Footsteps.add_zone(self, Vector3(0, 0, 0), Vector3(9.6, 1.4, 9.6), "wood")
	Mixer.add_room(self, Vector3(0, 1.9, 0), Vector3(9.6, 3.8, 9.6), 0.0, 0.55)
	for p in [Vector3(-2.4, 2.9, 2.4), Vector3(2.2, 2.9, 2.4), Vector3(-2.4, 2.9, -2.0), Vector3(2.2, 2.9, -2.0)]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.86, 0.68)
		lamp.light_energy = 1.3
		lamp.omni_range = 6.5
		lamp.position = p
		add_child(lamp)
	# hollow ground floor, the whole depth of the shell, solid above
	EnvProps.add_collider(self, Vector3.ZERO, 0.0, [
		[Vector3(10, 9.8, 10), Vector3(0, 8.9, 0)],
		[Vector3(10, 4, 0.2), Vector3(0, 2, -4.9)],
		[Vector3(0.2, 4, 10), Vector3(-4.9, 2, 0)],
		[Vector3(0.2, 4, 10), Vector3(4.9, 2, 0)],
		[Vector3(4.25, 4, 0.2), Vector3(-2.875, 2, 4.9)],
		[Vector3(4.25, 4, 0.2), Vector3(2.875, 2, 4.9)],
		[Vector3(1.5, 1.7, 0.2), Vector3(0, 3.15, 4.9)],
		[Vector3(2.8, 0.3, 0.5), Vector3(-3.2, 0.15, 4.55)],      # window platform
		[Vector3(0.5, 2.1, 3.7), Vector3(-4.55, 1.05, 1.7)],      # hanging tops
		[Vector3(2.0, 0.95, 1.1), Vector3(2.0, 0.475, -0.8)],     # pants table
		[Vector3(0.42, 2.25, 2.0), Vector3(4.59, 1.125, 1.5)],    # shoe shelf
		[Vector3(0.48, 0.42, 0.48), Vector3(3.65, 0.21, 1.5)],    # fitting stool
		[Vector3(2.8, 1.4, 0.6), Vector3(0, 0.7, -3.95)],         # counter and register
		[Vector3(1.6, 1.5, 0.8), Vector3(-0.7, 0.75, -3.85)],      # hats on their stands (keeps the try-on camera off them)
		[Vector3(0.08, 2.4, 1.1), Vector3(3.66, 1.2, -4.25)],     # fitting room partition
		[Vector3(1.1, 2.3, 0.1), Vector3(4.25, 1.15, -3.7)],      # its curtain
		[Vector3(0.6, 1.9, 0.6), Vector3(-3.2, 0.95, 3.7)],       # mannequins
		[Vector3(0.6, 1.9, 0.6), Vector3(3.75, 0.95, 3.75)],
		[Vector3(0.6, 1.9, 0.6), Vector3(-3.0, 0.95, -2.2)],
		[Vector3(0.48, 0.42, 0.48), Vector3(2.75, 0.21, -2.9)],   # pouf by the mirror
		[Vector3(0.9, 2.2, 2.9), Vector3(-1.75, 1.1, 0.52)],      # freestanding rail and its garments
		[Vector3(2.8, 2.2, 0.5), Vector3(-3.0, 1.1, -4.55)],      # back wall rail
		[Vector3(3.0, 2.2, 0.9), Vector3(2.2, 1.1, 1.9)],         # second rail and its garments
	])


func _build_displays() -> void:
	var tops := _display("top", Vector3(-3.45, 0, 1.7), Vector2(-4.3, -3.2), Vector2(0.55, 3.5), Vector3(-4.5, 2.35, 1.7))
	for i in Wardrobe.ORDER.top.size():
		var id: String = Wardrobe.ORDER.top[i]
		if Wardrobe.is_atlas_piece(id):
			_garment(tops, "display_jacket", id, Vector3(HOOK.x, HOOK.y, HOOK_ZS[i]), PI / 2)
		else:
			_hung(tops, id, Vector3(HOOK.x, 0, HOOK_ZS[i]), PI / 2)
	var tees := _display("top", Vector3(-0.9, 0, 0.5), Vector2(-1.3, -0.35), Vector2(-0.95, 1.95), Vector3(-1.45, 2.35, 0.52),
			"T-SHIRTS", TEES)
	var sweats := _display("top", Vector3(-2.6, 0, 0.5), Vector2(-3.2, -2.2), Vector2(-0.95, 1.95), Vector3(-2.05, 2.35, 0.52),
			"SWEATS & HOODIES", SWEATS)
	for i in TEES.size():
		_hung(tees, TEES[i], Vector3(-1.45, 0, GONDOLA_ZS[i]), PI / 2)
		_hung(sweats, SWEATS[i], Vector3(-2.05, 0, GONDOLA_ZS[i]), -PI / 2)
	var jackets := _display("top", Vector3(2.2, 0, 2.9), Vector2(0.6, 3.4), Vector2(2.3, 3.4), Vector3(2.2, 2.35, 2.2),
			"JACKETS & COATS", JACKETS)
	var workwear := _display("top", Vector3(1.9, 0, 0.9), Vector2(0.6, 3.4), Vector2(0.4, 1.4), Vector3(1.9, 2.35, 1.6),
			"WAISTCOATS & WORKWEAR", WORKWEAR)
	for i in JACKETS.size():
		var at := Vector3(RAIL2_XS[i], 0, RAIL2_Z + 0.3)
		if Wardrobe.is_atlas_piece(JACKETS[i]):        # the leather jackets are hero-cut recolours
			_garment(jackets, "display_jacket", JACKETS[i], Vector3(at.x, HOOK.y, at.z), 0.0)
		else:
			_hung(jackets, JACKETS[i], at, 0.0)
	for i in WORKWEAR.size():
		_hung(workwear, WORKWEAR[i], Vector3(RAIL2_XS[i], 0, RAIL2_Z - 0.3), PI)
	var suits := _display("suit", Vector3(-3.0, 0, -3.9), Vector2(-4.3, -1.6), Vector2(-4.45, -3.45), Vector3(-3.0, 2.35, -4.5),
			"SUITS & SHIRTS", SUITS)
	for i in SUITS.size():
		_hung(suits, SUITS[i], Vector3(BACK_XS[i], 0, -4.5), 0.0)
	var pants := _display("legs", Vector3(2.0, 0, 0.0), Vector2(0.5, 3.5), Vector2(-0.8, 0.4), Vector3(2.0, 1.25, STACK_Z))
	for i in Wardrobe.ORDER.legs.size():
		var id: String = Wardrobe.ORDER.legs[i]
		if Wardrobe.is_atlas_piece(id):
			_garment(pants, "display_pants", id, Vector3(STACKS[i], 0.78, STACK_Z), 0.0)
		else:
			_folded(pants, id, Vector3(STACKS[i], 0.78, STACK_Z), PI)
	var shorts := _display("legs", Vector3(2.0, 0, -1.6), Vector2(0.5, 3.5), Vector2(-2.0, -0.8), Vector3(2.0, 1.25, STACK_Z2),
			"SHORTS & SUIT TROUSERS", SHORTS)
	for i in SHORTS.size():
		_folded(shorts, SHORTS[i], Vector3(STACKS[i], 0.78, STACK_Z2), PI)
	var shoes := _display("feet", Vector3(3.75, 0, 1.5), Vector2(3.1, 4.38), Vector2(0.4, 2.7), Vector3(4.5, 1.75, 1.5),
			"", Wardrobe.ORDER.feet + NEW_SHOES)
	for i in Wardrobe.ORDER.feet.size():
		var id: String = Wardrobe.ORDER.feet[i]
		if Wardrobe.is_atlas_piece(id):
			_garment(shoes, "display_shoes", id, Vector3(4.6, 1.0, SHOE_ZS[i]), -PI / 2)
		else:
			_ghost(shoes, id, Vector3(4.62, 1.0, SHOE_ZS[i]), -PI / 2)
	for i in NEW_SHOES.size():
		_ghost(shoes, NEW_SHOES[i], Vector3(4.62, 1.45, SHOE_ZS2[i]), -PI / 2)
	var hats := _display("head", Vector3(-0.6, 0, -3.4), Vector2(-1.5, 0.45), Vector2(-3.5, -3.0), Vector3(-0.55, 1.6, -3.95),
			"HATS & GLASSES", ["no_hat"] + HATS + ["no_glasses"] + GLASSES)
	for i in HATS.size():
		_ghost(hats, HATS[i], Vector3(HAT_XS[i], 1.20 - 1.70, -3.95), 0.0)
	for i in GLASSES.size():
		_ghost(hats, GLASSES[i], Vector3(GLASSES_XS[i], COUNTER_TOP - 1.652, -3.94), 0.0)


## A top on its hanger: the real garment mesh, shoulders on the hanger bar.
func _hung(display: ClothingDisplay, id: String, at: Vector3, yaw: float) -> void:
	_ghost(display, id, Vector3(at.x, HANGER_TOP - 1.47, at.z), yaw)


func _ghost(display: ClothingDisplay, id: String, pos: Vector3, yaw: float) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	add_child(holder)
	Wardrobe.ghost(holder, id)
	display.pieces[id] = holder


## Three folded shorts or trousers in a stack, drawn with the piece's texture.
func _folded(display: ClothingDisplay, id: String, pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _folded_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = Humanoid.PSX_TEXTURED
	mat.set_shader_parameter("albedo_texture", Wardrobe.piece_texture(id))
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw
	mi.visibility_range_end = EnvProps.VIEW_DISTANCE
	add_child(mi)
	display.pieces[id] = mi


static var _fold: ArrayMesh


## Folded stack in the cloth layout (tools/hero/cloth.py): the top shows the
## front of a leg (body tile), the folded edge toward the customer (+z) the
## leg's side, the back edge the waistband (body2 tile, top rows).
static func _folded_mesh() -> ArrayMesh:
	if _fold:
		return _fold
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.15
	var d := 0.17
	var t := 0.046
	# texel rects (x0, y0, x1, y1) of a 128 px texture
	var top := Rect2(2, 10, 28, 36)          # front of the leg, below the hip
	var edge := Rect2(4, 50, 24, 10)         # down the leg
	var band := Rect2(98, 0, 28, 6)          # waistband
	var side := Rect2(18, 20, 12, 30)
	for k in 3:
		var y0 := k * (t + 0.002)
		var o := Vector3([-0.006, 0.008, -0.002][k], y0, [0.004, -0.006, 0.0][k])
		var c := [o + Vector3(-w, 0, -d), o + Vector3(w, 0, -d), o + Vector3(w, 0, d), o + Vector3(-w, 0, d)]
		var u := [c[0] + Vector3(0, t, 0), c[1] + Vector3(0, t, 0), c[2] + Vector3(0, t, 0), c[3] + Vector3(0, t, 0)]
		_quad(st, u[0], u[1], u[2], u[3], top)               # top (+y)
		_quad(st, u[3], u[2], c[2], c[3], edge)              # fold, +z
		_quad(st, u[1], u[0], c[0], c[1], band)              # waistband, -z
		_quad(st, u[2], u[1], c[1], c[2], side)              # +x
		_quad(st, u[0], u[3], c[3], c[0], side)              # -x
	st.generate_normals()
	_fold = st.commit()
	return _fold


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, r: Rect2) -> void:
	var s := 1.0 / 128.0
	var ua := Vector2(r.position.x, r.position.y) * s
	var ub := Vector2(r.end.x, r.position.y) * s
	var uc := Vector2(r.end.x, r.end.y) * s
	var ud := Vector2(r.position.x, r.end.y) * s
	for v in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_uv(v[1])
		st.add_vertex(v[0])


func _display(slot: String, pos: Vector3, reach_x: Vector2, reach_z: Vector2, anchor: Vector3,
		title := "", list := []) -> ClothingDisplay:
	var d := ClothingDisplay.new()
	d.slot = slot
	d.title = title
	d.list = list
	d.store = self
	d.position = pos
	d.reach_min = Vector2(reach_x.x, reach_z.x)
	d.reach_max = Vector2(reach_x.y, reach_z.y)
	d.anchor = anchor
	add_child(d)
	return d


## One piece on display, drawn with its own atlas (PS1 character shader).
func _garment(display: ClothingDisplay, part: String, id: String, pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = EnvProps.mesh("clothes", part)
	var mat := ShaderMaterial.new()
	mat.shader = Humanoid.PSX_TEXTURED
	mat.set_shader_parameter("albedo_texture", Wardrobe.piece_texture(id))
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw
	mi.visibility_range_end = EnvProps.VIEW_DISTANCE
	add_child(mi)
	display.pieces[id] = mi


func _build_mannequins() -> void:
	for m in MANNEQUINS:
		var holder := Node3D.new()
		holder.position = Vector3(m[0], 0.1, m[1])
		holder.rotation.y = m[2]
		add_child(holder)
		var body := Humanoid.build(holder, Wardrobe.ATLASES.hero)
		Wardrobe.dress(body, m[3], true)
		var anim: AnimationPlayer = body.anim
		anim.play("idle")
		anim.seek(0.4, true)
		anim.pause()
		AnimLod.freeze(holder)           # stands still: posed once, never again


## Where the try-on camera goes for someone standing at `at` (global): in
## front of him, toward the middle of the shop, inside the room and with
## nothing (the table, a mannequin) between. Returns [camera position, the
## yaw he turns to face it].
func try_on_view(p: CollisionObject3D, cam_height: float) -> Array:
	var local := to_local(p.global_position)
	var to_mid := ROOM_CENTRE - local
	to_mid.y = 0.0
	if to_mid.length() < 0.8:
		to_mid = Vector3(0, 0, 1)
	var base := atan2(to_mid.x, to_mid.z)
	var space := get_world_3d().direct_space_state
	var best := []
	var best_d := -INF
	for k in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.2, -2.2]:
		var dir := Vector3(sin(base + k), 0, cos(base + k))
		var d := CAM_DISTANCE
		# pull in to stay inside the shop
		while d > 0.0:
			var c := local + dir * d
			if c.x > ROOM_MIN.x and c.x < ROOM_MAX.x and c.z > ROOM_MIN.y and c.z < ROOM_MAX.y:
				break
			d -= 0.1
		# and in front of anything in the way (low and high)
		for h in [0.6, cam_height + 0.3]:
			var from := p.global_position + Vector3(0, h, 0)
			var q := PhysicsRayQueryParameters3D.create(from, from + global_basis * dir * d)
			q.exclude = [p.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				d = minf(d, (hit.position as Vector3).distance_to(from) - 0.3)
		# a mannequin right beside the line of sight would fill half the picture
		var score := minf(d, CAM_DISTANCE) - absf(k) * 0.1     # rather toward the middle
		for m in MANNEQUINS:
			var mp := Vector3(m[0], 0, m[1])
			var t := clampf((mp - local).dot(dir), 0.0, d + 0.6)
			if (local + dir * t).distance_to(mp) < 0.9:
				score -= 1.5
		if score > best_d:
			best_d = score
			best = [dir, d]
	var cam: Vector3 = local + (best[0] as Vector3) * maxf(best[1], 0.8)
	cam.y = cam_height
	var gdir := global_basis * (best[0] as Vector3)
	return [to_global(cam), atan2(-gdir.x, -gdir.z)]


## The door, for the city map.
func door() -> Vector3:
	return to_global(Vector3(0, 0, 5.2))
