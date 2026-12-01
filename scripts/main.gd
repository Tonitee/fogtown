extends Node3D
## Test scene: a foggy patch of city with a walkable player.
## Everything is built in code for now, so the scene file stays tiny
## while we figure out the real level pipeline.

const PSX_SHADER := preload("res://shaders/psx.gdshader")
const PlayerScript := preload("res://scripts/player.gd")

const FOG_COLOR := Color(0.42, 0.44, 0.47)
const GROUND_SIZE := 200.0


func _ready() -> void:
	_setup_input()
	_add_environment()
	_add_ground()
	_add_buildings()
	_add_player()


func _setup_input() -> void:
	var bindings := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"run": [KEY_SHIFT],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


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


func _add_player() -> void:
	var player := CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.position = Vector3(0, 1.0, 6.0)
	add_child(player)
