extends CharacterBody3D
## The protagonist with a third-person orbit camera.
## WASD / arrows to move, Shift to run, Space to jump.
## Click the game to capture the mouse and look around; Esc releases it.
## Model, rig and animations come from tools/hero/build_hero.py.

const WALK_SPEED := 3.0
const RUN_SPEED := 6.5
const JUMP_VELOCITY := 5.0
const MOUSE_SENSITIVITY := 0.003
# Ground speed (m/s) at which each animation plays at 1x, so feet don't skate.
const WALK_ANIM_SPEED := 2.2
const RUN_ANIM_SPEED := 5.0

const HERO_SCENE := preload("res://models/hero/hero.glb")
const HERO_ATLAS := preload("res://models/hero/hero_atlas.png")
const PSX_TEXTURED := preload("res://shaders/psx_textured.gdshader")

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _pivot: Node3D
var _spring: SpringArm3D
var _visual: Node3D
var _anim: AnimationPlayer


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)
	var hero := HERO_SCENE.instantiate()
	hero.rotation.y = PI  # modelled facing +Z; the player moves along -Z
	_visual.add_child(hero)
	_apply_psx_material(hero)
	_anim = hero.find_child("AnimationPlayer", true, false)
	for anim_name in ["idle", "walk", "run"]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.play("idle")

	_pivot = Node3D.new()
	_pivot.position.y = 1.5
	add_child(_pivot)
	# Keep the camera rig independent of the body's rotation.
	_pivot.top_level = true

	_spring = SpringArm3D.new()
	_spring.spring_length = 4.5
	_spring.margin = 0.2
	_spring.rotation.x = deg_to_rad(-15)
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)

	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 120
	_spring.add_child(cam)
	cam.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_pivot.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		_spring.rotation.x = clamp(_spring.rotation.x - event.relative.y * MOUSE_SENSITIVITY, deg_to_rad(-70), deg_to_rad(20))


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (_pivot.global_transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized()
	var speed := RUN_SPEED if Input.is_action_pressed("run") else WALK_SPEED

	if dir != Vector3.ZERO:
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		var target_yaw := atan2(-dir.x, -dir.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 10.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()
	_pivot.global_position = global_position + Vector3(0, 1.5, 0)
	_update_animation()


func _apply_psx_material(node: Node) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = PSX_TEXTURED
	mat.set_shader_parameter("albedo_texture", HERO_ATLAS)
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = mat


func _update_animation() -> void:
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	var anim := "idle"
	var anim_speed := 1.0
	if not is_on_floor():
		anim = "jump"
	elif ground_speed > (WALK_SPEED + RUN_SPEED) * 0.5:
		anim = "run"
		anim_speed = ground_speed / RUN_ANIM_SPEED
	elif ground_speed > 0.3:
		anim = "walk"
		anim_speed = ground_speed / WALK_ANIM_SPEED
	if _anim.current_animation != anim:
		_anim.play(anim, 0.15)
	_anim.speed_scale = anim_speed
