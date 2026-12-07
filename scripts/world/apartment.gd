class_name Apartment
extends Node3D
## The player's home: the apartment block on the corner across from the deli,
## with the starter flat on its first floor (layout approved as
## apartment_layout_v1: empty main room with a big window and three moving
## boxes, a kitchen and a bathroom). The game starts here.
##
## Put this node where the building goes (position + yaw, front facing +Z).
## It adds the building, the flat (models/env/apartment.glb, built by
## tools/env/build_apartment.py), lights and collision, plus two doors:
## E at the lobby door takes you up to the flat, E at the flat's front door
## takes you back down to the street. The stairs aren't modelled, so both
## doors fade to black and move you.

const FLOOR_Y := 3.6                 # the flat's floor (top of the building's ground floor)
const CEIL := 2.7
## Building space, Godot axes (Blender y flips to -z). Facing yaw 0 = toward +Z (the window).
const SPAWN := Vector3(0.15, FLOOR_Y + 0.05, 1.3)
const FLAT_DOOR := Vector3(0.15, FLOOR_Y + 1.0, -2.1)
const LOBBY_DOOR := Vector3(0, 1.0, 5.4)
const STREET := Vector3(0, 0.1, 6.5)
## Same numbers as BOXES in build_apartment.py: centre (Blender x, y), size x, y, height, yaw.
const BOXES := [
	[3.84, -0.1, 0.75, 0.6, 0.5, 8.0],
	[3.6, 0.8, 0.85, 0.65, 0.55, -6.0],
	[2.74, 0.25, 0.6, 0.55, 0.45, -14.0],
]
## The bed (BED in build_apartment.py, Godot axes): middle of its footprint,
## headboard toward +X, you get in from the -Z side. Nightstand by its head.
const BED_POS := Vector3(3.76, 0, 3.56)
const BED_SIZE := Vector3(2.08, 0.56, 1.48)
const NIGHTSTAND_POS := Vector3(4.57, 0, 2.54)
const LAMPS := [Vector3(1.95, 0, 1.3), Vector3(-2.95, 0.5, 3.2), Vector3(-2.8, 0.5, -0.6)]

var stucco := Color("8c8270")
var _fade: ColorRect
var _busy := false


func _ready() -> void:
	EnvProps.add(self, "residential", "residential", Vector3.ZERO, 0.0, EnvProps.material("residential", false, stucco))
	EnvProps.add(self, "residential", "residential_rails", Vector3.ZERO, 0.0, EnvProps.material("residential", true))
	var floor_pos := Vector3(0, FLOOR_Y, 0)
	# floorboards in the main room, tiles in the kitchen and bathroom
	Footsteps.add_zone(self, Vector3(1.95, FLOOR_Y, 1.35), Vector3(5.9, 1.2, 7.1), "wood")
	Footsteps.add_zone(self, Vector3(-2.95, FLOOR_Y, 1.35), Vector3(3.9, 1.2, 7.1), "tile")
	Mixer.add_room(self, Vector3(0, FLOOR_Y + CEIL / 2.0, 1.35), Vector3(9.8, CEIL, 7.1), 0.0, 0.45)
	EnvProps.add(self, "apartment", "apartment_interior", floor_pos)
	for i in BOXES.size():
		var part := "apartment_box_%d" % (i + 1)
		EnvProps.add(self, "apartment", part, floor_pos + EnvProps.part_origin("apartment", part))
	for part in ["apartment_bed", "apartment_nightstand"]:
		EnvProps.add(self, "apartment", part, floor_pos + EnvProps.part_origin("apartment", part))
	_add_collision()
	var board := CaseBoard.new()      # the case on the back wall: opens the CASES page
	board.name = "CaseBoard"
	board.position = floor_pos + Vector3(2.6, 1.5, -2.15)
	add_child(board)
	var bed := Bed.new()
	bed.name = "Bed"
	bed.position = BED_POS + floor_pos
	add_child(bed)
	for i in LAMPS.size():
		var lamp := OmniLight3D.new()
		# bare bulbs are warm; the kitchen's downlights are a cleaner white
		lamp.light_color = Color(1.0, 0.95, 0.88) if i > 0 else Color(1.0, 0.84, 0.62)
		lamp.light_energy = 1.3 if i < 2 else 0.6   # white tiles: the bathroom needs less
		lamp.omni_range = 5.5 if i < 2 else 3.5
		lamp.position = LAMPS[i] + Vector3(0, FLOOR_Y + CEIL - 0.7, 0)
		add_child(lamp)
	_add_shower_glass()
	_add_door(FLAT_DOOR, "E  LEAVE", 1.6, _go_out)
	_add_door(LOBBY_DOOR, "E  GO HOME", 1.8, _go_home)
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)


## The shower's two glass walls: faint see-through panes (the black frame is in the model).
func _add_shower_glass() -> void:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.78, 0.92, 0.94, 0.16)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.1
	for g in [[Vector3(1.2, 2.0, 0.01), Vector3(-4.2, FLOOR_Y + 1.05, -1.0)],
			[Vector3(0.01, 2.0, 1.2), Vector3(-3.6, FLOOR_Y + 1.05, -1.6)]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = g[0]
		box.material = mat
		mi.mesh = box
		mi.position = g[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Where the player wakes up, in world space, and the yaw that faces the window.
func spawn_point() -> Vector3:
	return to_global(SPAWN)


func spawn_yaw() -> float:
	return _yaw_facing(Vector3(0, 0, 1))


func _yaw_facing(local_dir: Vector3) -> float:
	var d := global_basis * local_dir
	return atan2(-d.x, -d.z)


func _go_home(p: Node3D) -> void:
	_move(p, spawn_point(), spawn_yaw())


func _go_out(p: Node3D) -> void:
	_move(p, to_global(STREET), _yaw_facing(Vector3(0, 0, 1)))


func _move(p: Node3D, pos: Vector3, yaw: float) -> void:
	if _busy:
		return
	_busy = true
	Sfx.play(self, "door_open", p.global_position, -6.0)
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.25)
	tw.tween_callback(func():
		p.teleport(pos, yaw)
		Sfx.play(self, "car_door", pos, -10.0))
	tw.tween_interval(0.15)
	tw.tween_property(_fade, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _busy = false)


func _add_door(pos: Vector3, prompt: String, reach: float, action: Callable) -> void:
	var door := ApartmentDoor.new()
	door.position = pos
	door.prompt = prompt
	door.reach = reach
	door.action = action
	add_child(door)


## Solid ground floor and upper floors; the flat's floor is hollowed out to
## its walls, partitions and fixtures. Godot building space: x, y up, z = -Blender y.
func _add_collision() -> void:
	var f := FLOOR_Y
	var mid := f + CEIL / 2.0
	var shapes := [
		[Vector3(10, f, 10), Vector3(0, f / 2.0, 0)],                               # ground floor
		[Vector3(10, 19.0 - f - CEIL, 10), Vector3(0, (19.0 + f + CEIL) / 2.0, 0)],  # floors above
		[Vector3(10, CEIL, 2.8), Vector3(0, mid, -3.6)],                             # stairs/hallway behind the flat
		[Vector3(10, CEIL, 0.2), Vector3(0, mid, 4.9)],                              # front wall (windows too)
		[Vector3(0.2, CEIL, 7.0), Vector3(4.9, mid, 1.3)],                           # side walls
		[Vector3(0.2, CEIL, 7.0), Vector3(-4.9, mid, 1.3)],
		# partition between the main room and kitchen/bathroom, with two doorways
		[Vector3(0.2, CEIL, 1.0), Vector3(-1.0, mid, 4.3)],
		[Vector3(0.2, CEIL, 2.0), Vector3(-1.0, mid, 1.2)],
		[Vector3(0.2, CEIL, 1.35), Vector3(-1.0, mid, -1.525)],
		[Vector3(0.2, 0.5, 1.6), Vector3(-1.0, f + 2.45, 3.0)],                      # lintels
		[Vector3(0.2, 0.6, 1.05), Vector3(-1.0, f + 2.4, -0.325)],
		[Vector3(3.7, CEIL, 0.15), Vector3(-2.95, mid, 1.225)],                      # kitchen | bathroom
		# kitchen counters and the tall oven column
		[Vector3(3.7, 0.92, 0.62), Vector3(-2.95, f + 0.46, 4.49)],
		[Vector3(0.62, 0.92, 1.95), Vector3(-4.49, f + 0.46, 3.225)],
		[Vector3(0.65, 2.3, 0.75), Vector3(-4.475, f + 1.15, 1.825)],
		# bathroom: toilet, vanity, the shower's glass walls, open door leaf
		[Vector3(0.55, 0.85, 0.5), Vector3(-4.525, f + 0.425, 0.75)],
		[Vector3(1.54, 0.86, 0.52), Vector3(-2.2, f + 0.43, -1.94)],
		[Vector3(1.2, 2.05, 0.04), Vector3(-4.2, f + 1.025, -1.0)],
		[Vector3(0.04, 2.05, 1.2), Vector3(-3.6, f + 1.025, -1.6)],
		[Vector3(1.01, 2.0, 0.04), Vector3(-1.625, f + 1.0, 0.18)],
		[Vector3(1.6, 0.72, 0.12), Vector3(1.95, f + 0.36, 4.74)],                   # radiator
		# bed (mattress and duvet), its headboard, the nightstand and lamp
		[BED_SIZE, BED_POS + Vector3(0, f + BED_SIZE.y / 2.0, 0)],
		[Vector3(0.06, 1.03, BED_SIZE.z), BED_POS + Vector3(BED_SIZE.x / 2.0 - 0.03, f + 0.515, 0)],
		[Vector3(0.42, 0.88, 0.4), NIGHTSTAND_POS + Vector3(0, f + 0.44, 0)],
	]
	EnvProps.add_collider(self, Vector3.ZERO, 0.0, shapes)
	for b in BOXES:
		var pos := Vector3(b[0], f, -b[1])
		EnvProps.add_collider(self, pos, deg_to_rad(b[5]), [[Vector3(b[2], b[4], b[3]), Vector3(0, b[4] / 2.0, 0)]])


## An E prompt at a door; `action` gets the player.
class ApartmentDoor extends Node3D:
	var prompt := ""
	var reach := 1.6
	var action: Callable

	func _ready() -> void:
		add_to_group("interactables")

	func interact_prompt(p: Node3D) -> String:
		var d := p.global_position + Vector3(0, 1.0, 0) - global_position
		return prompt if d.length() < reach else ""

	func interact(p: Node3D) -> void:
		action.call(p)
