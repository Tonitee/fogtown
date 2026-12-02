extends Node3D
## Test scene: a foggy patch of city with a walkable player, plus a
## combat test: cover props, gangsters, a wraith, pickups and the HUD.
## Everything is built in code for now, so the scene file stays tiny
## while we figure out the real level pipeline.

const PSX_SHADER := preload("res://shaders/psx.gdshader")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const PickupScript := preload("res://scripts/combat/pickup.gd")

const RESPAWN_DELAY := 3.0

const FOG_COLOR := Color(0.42, 0.44, 0.47)
const GROUND_SIZE := 200.0

var _player: CharacterBody3D
var _hud: Control
var _respawn_left := 0.0


func _ready() -> void:
	_setup_input()
	_add_environment()
	_add_ground()
	_add_buildings()
	_add_cover()
	_add_player()
	_add_enemies()
	_add_pickups()
	_add_hud()


func _process(delta: float) -> void:
	if _respawn_left > 0.0:
		_respawn_left -= delta
		_hud.respawn_in = _respawn_left
		if _respawn_left <= 0.0:
			_player.respawn()
			for e in get_tree().get_nodes_in_group("enemies"):
				e.reset()


func _setup_input() -> void:
	var bindings := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"run": [KEY_SHIFT],
		"reload": [KEY_R],
		"weapon_1": [KEY_1],
		"weapon_2": [KEY_2],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	var mouse := {
		"fire": MOUSE_BUTTON_LEFT,
		"aim": MOUSE_BUTTON_RIGHT,
		"weapon_next": MOUSE_BUTTON_WHEEL_DOWN,
		"weapon_prev": MOUSE_BUTTON_WHEEL_UP,
	}
	for action in mouse:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mev := InputEventMouseButton.new()
		mev.button_index = mouse[action]
		InputMap.action_add_event(action, mev)


func _add_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FOG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = FOG_COLOR
	env.fog_density = 0.045
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_color = Color(0.9, 0.85, 0.75)
	sun.light_energy = 0.8
	add_child(sun)


func _psx_material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PSX_SHADER
	mat.set_shader_parameter("albedo", color)
	return mat


func _add_static_box(size: Vector3, pos: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _psx_material(color)
	mesh.mesh = box
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	add_child(body)


func _add_ground() -> void:
	_add_static_box(Vector3(GROUND_SIZE, 1.0, GROUND_SIZE), Vector3(0, -0.5, 0), Color(0.3, 0.31, 0.28))
	# A cross of darker "streets" so the space reads as a city block.
	_add_static_box(Vector3(GROUND_SIZE, 0.05, 8.0), Vector3(0, 0.02, 0), Color(0.2, 0.2, 0.21))
	_add_static_box(Vector3(8.0, 0.05, GROUND_SIZE), Vector3(0, 0.02, 0), Color(0.2, 0.2, 0.21))


func _add_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1999
	var palette := [
		Color(0.45, 0.38, 0.33), Color(0.36, 0.4, 0.42),
		Color(0.5, 0.46, 0.38), Color(0.33, 0.33, 0.36),
	]
	for gx in range(-5, 6):
		for gz in range(-5, 6):
			if gx == 0 or gz == 0:
				continue  # leave the streets clear
			if rng.randf() < 0.3:
				continue
			var w := rng.randf_range(6.0, 11.0)
			var d := rng.randf_range(6.0, 11.0)
			var h := rng.randf_range(4.0, 18.0)
			var pos := Vector3(gx * 16.0, h * 0.5, gz * 16.0)
			_add_static_box(Vector3(w, h, d), pos, palette[rng.randi() % palette.size()])


## Cover along the north street, where the combat test happens: parked
## cars, crates and barriers between you and the gangsters.
func _add_cover() -> void:
	_add_car(Vector3(-2.2, 0, -6.0), 0.0, Color(0.32, 0.12, 0.1))
	_add_car(Vector3(2.4, 0, -17.0), 0.15, Color(0.15, 0.2, 0.24))
	_add_car(Vector3(-2.0, 0, -29.0), -0.1, Color(0.22, 0.22, 0.18))
	var crate := Color(0.42, 0.33, 0.2)
	for c in [Vector3(1.8, 0.5, -10.5), Vector3(2.8, 0.5, -10.0), Vector3(2.3, 1.5, -10.3),
			Vector3(-2.6, 0.5, -22.0), Vector3(1.0, 0.5, -34.0), Vector3(-9.0, 0.5, -2.6)]:
		_add_static_box(Vector3.ONE, c, crate)
	var barrier := Color(0.5, 0.48, 0.42)
	_add_static_box(Vector3(3.0, 0.9, 0.4), Vector3(0.0, 0.45, -24.5), barrier)
	_add_static_box(Vector3(0.4, 0.9, 3.0), Vector3(-12.0, 0.45, 1.5), barrier)


func _add_car(pos: Vector3, yaw: float, color: Color) -> void:
	var car := Node3D.new()
	car.position = pos
	car.rotation.y = yaw
	add_child(car)
	var body := StaticBody3D.new()
	car.add_child(body)
	for part in [[Vector3(1.8, 0.8, 4.2), Vector3(0, 0.6, 0), color],
			[Vector3(1.6, 0.6, 2.2), Vector3(0, 1.3, 0.2), color.darkened(0.15)],
			[Vector3(1.62, 0.4, 1.9), Vector3(0, 1.32, 0.2), Color(0.12, 0.14, 0.16)]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = _psx_material(part[2])
		mesh.mesh = box
		mesh.position = part[1]
		body.add_child(mesh)
	for shape_def in [[Vector3(1.8, 0.8, 4.2), Vector3(0, 0.6, 0)], [Vector3(1.6, 0.6, 2.2), Vector3(0, 1.3, 0.2)]]:
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = shape_def[0]
		shape.shape = bs
		shape.position = shape_def[1]
		body.add_child(shape)
	for wx in [-0.9, 0.9]:
		for wz in [-1.3, 1.3]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.35
			cyl.bottom_radius = 0.35
			cyl.height = 0.25
			cyl.radial_segments = 6
			cyl.material = _psx_material(Color(0.06, 0.06, 0.06))
			wheel.mesh = cyl
			wheel.rotation.z = PI / 2
			wheel.position = Vector3(wx, 0.35, wz)
			car.add_child(wheel)


func _add_player() -> void:
	_player = CharacterBody3D.new()
	_player.set_script(PlayerScript)
	_player.position = Vector3(0, 1.0, 6.0)
	add_child(_player)
	_player.died.connect(func(): _respawn_left = RESPAWN_DELAY)


func _add_enemies() -> void:
	# [position, facing yaw]
	var gangsters := [
		[Vector3(1.0, 0.1, -27.0), 0.0],
		[Vector3(-1.5, 0.1, -40.0), 0.3],
		[Vector3(-34.0, 0.1, 1.0), -PI / 2],
	]
	for g in gangsters:
		var e := Gangster.new()
		e.position = g[0]
		e.rotation.y = g[1]
		e.player = _player
		add_child(e)
		e.killed.connect(_on_enemy_killed)
	var w := Wraith.new()
	w.position = Vector3(34.0, 0.3, -3.0)
	w.player = _player
	add_child(w)
	w.killed.connect(_on_enemy_killed)


func _add_pickups() -> void:
	for p in [[Vector3(-2.5, 0, 3.0), "ammo"], [Vector3(2.5, 0, 3.0), "health"], [Vector3(-3.0, 0, -14.0), "ammo"]]:
		var pickup := Area3D.new()
		pickup.set_script(PickupScript)
		pickup.set("kind", p[1])
		pickup.position = p[0]
		add_child(pickup)


func _add_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_script(HudScript)
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hud)
	_hud.setup(_player)


func _on_enemy_killed(enemy: Node) -> void:
	_hud.enemy_killed(enemy)
