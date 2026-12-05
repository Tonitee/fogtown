class_name ClothesStore
extends Node3D
## The clothes store: a walk-in outfitter on the ground floor of a tenement
## (the deli's building shell with a new interior, tools/env/build_clothes.py).
## Every piece in Wardrobe.CATALOG is on display by category:
##   TOPS on face-out hangers along the left wall,
##   PANTS folded on the table, SHOES on the shelf by the right wall,
## plus two mannequins in full outfits. Walk up to a display and press E: a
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
const STACKS := [1.25, 1.625, 2.0, 2.375, 2.75]          # x along the table, at z 2.4, on top 0.78
const SHOE_ZS := [2.05, 1.5, 0.95]                       # along the right-wall shelf at x 4.6, height 1.0
## Mannequins: [x, z, facing yaw, outfit]
const MANNEQUINS := [
	[-3.2, 3.7, -1.9, {"top": "work_coat", "legs": "grey_slacks", "feet": "brown_shoes"}],
	[3.75, 3.75, PI / 2 + 0.28, {"top": "wool_jacket", "legs": "black_trousers", "feet": "black_sneakers"}],
]
## Open floor where the try-on camera may go (building space x, z).
const ROOM_MIN := Vector2(-4.4, -0.2)
const ROOM_MAX := Vector2(4.4, 4.5)
const ROOM_CENTRE := Vector3(0.0, 0.0, 2.3)
const CAM_DISTANCE := 2.7

var brick := Color(0.42, 0.3, 0.24)
var camera: Camera3D


func _ready() -> void:
	add_to_group("clothes_store")
	_build_shell()
	_build_displays()
	_build_mannequins()
	camera = Camera3D.new()
	camera.fov = 46.0
	camera.near = 0.1
	camera.far = 60.0
	add_child(camera)


func _build_shell() -> void:
	EnvProps.add(self, "building", "tenement_deli", Vector3.ZERO, 0.0, EnvProps.material("building", false, brick))
	EnvProps.add(self, "building", "tenement_escape", Vector3.ZERO, 0.0, EnvProps.material("building", true))
	EnvProps.add(self, "clothes", "clothes_interior", Vector3.ZERO, 0.0, EnvProps.material("clothes"))
	Footsteps.add_zone(self, Vector3(0, 0, 2.0), Vector3(9.6, 1.4, 5.6), "wood")
	Mixer.add_room(self, Vector3(0, 1.9, 2.0), Vector3(9.6, 3.8, 5.6), 0.0, 0.5)
	for p in [Vector3(-2.4, 2.9, 1.9), Vector3(2.2, 2.9, 2.2)]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.86, 0.68)
		lamp.light_energy = 1.3
		lamp.omni_range = 6.5
		lamp.position = p
		add_child(lamp)
	# hollow ground floor (same shell as the deli), solid above and at the back
	EnvProps.add_collider(self, Vector3.ZERO, 0.0, [
		[Vector3(10, 9.8, 10), Vector3(0, 8.9, 0)],
		[Vector3(10, 4, 4.2), Vector3(0, 2, -2.9)],
		[Vector3(0.2, 4, 6), Vector3(-4.9, 2, 2)],
		[Vector3(0.2, 4, 6), Vector3(4.9, 2, 2)],
		[Vector3(4.25, 4, 0.2), Vector3(-2.875, 2, 4.9)],
		[Vector3(4.25, 4, 0.2), Vector3(2.875, 2, 4.9)],
		[Vector3(1.5, 1.7, 0.2), Vector3(0, 3.15, 4.9)],
		[Vector3(2.8, 0.3, 0.5), Vector3(-3.2, 0.15, 4.55)],      # window platform
		[Vector3(0.5, 2.1, 3.7), Vector3(-4.55, 1.05, 1.7)],      # hanging tops
		[Vector3(2.0, 0.95, 1.1), Vector3(2.0, 0.475, 2.4)],      # pants table
		[Vector3(0.42, 2.25, 2.0), Vector3(4.59, 1.125, 1.5)],    # shoe shelf
		[Vector3(0.48, 0.42, 0.48), Vector3(3.65, 0.21, 1.5)],    # fitting stool
		[Vector3(2.8, 1.0, 0.6), Vector3(0, 0.5, 0.05)],          # counter
		[Vector3(0.08, 2.4, 1.1), Vector3(3.66, 1.2, -0.25)],     # fitting room partition
		[Vector3(1.1, 2.3, 0.1), Vector3(4.25, 1.15, 0.3)],       # its curtain
		[Vector3(0.6, 1.9, 0.6), Vector3(-3.2, 0.95, 3.7)],       # mannequins
		[Vector3(0.6, 1.9, 0.6), Vector3(3.75, 0.95, 3.75)],
	])


func _build_displays() -> void:
	var tops := _display("top", Vector3(-3.45, 0, 1.7), Vector2(-4.3, -2.6), Vector2(-0.2, 3.5), Vector3(-4.5, 2.35, 1.7))
	for i in Wardrobe.ORDER.top.size():
		var id: String = Wardrobe.ORDER.top[i]
		_garment(tops, "display_jacket", id, Vector3(HOOK.x, HOOK.y, HOOK_ZS[i]), PI / 2)
	var pants := _display("legs", Vector3(2.0, 0, 2.4), Vector2(0.5, 3.5), Vector2(1.2, 3.6), Vector3(2.0, 1.25, 2.4))
	for i in Wardrobe.ORDER.legs.size():
		var id: String = Wardrobe.ORDER.legs[i]
		_garment(pants, "display_pants", id, Vector3(STACKS[i], 0.78, 2.4), 0.0)
	var shoes := _display("feet", Vector3(3.75, 0, 1.5), Vector2(3.1, 4.38), Vector2(0.4, 2.7), Vector3(4.5, 1.75, 1.5))
	for i in Wardrobe.ORDER.feet.size():
		var id: String = Wardrobe.ORDER.feet[i]
		_garment(shoes, "display_shoes", id, Vector3(4.6, 1.0, SHOE_ZS[i]), -PI / 2)


func _display(slot: String, pos: Vector3, reach_x: Vector2, reach_z: Vector2, anchor: Vector3) -> ClothingDisplay:
	var d := ClothingDisplay.new()
	d.slot = slot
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
		var body := Humanoid.build(holder, Wardrobe.texture(m[3], true))
		var anim: AnimationPlayer = body.anim
		anim.play("idle")
		anim.seek(0.4, true)
		anim.pause()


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
