extends CharacterBody3D
## Capsule player with a third-person orbit camera.
## WASD / arrows to move, Shift to run, Space to jump.
## Click the game to capture the mouse and look around; Esc releases it.

const WALK_SPEED := 4.5
const RUN_SPEED := 8.0
const JUMP_VELOCITY := 5.0
const MOUSE_SENSITIVITY := 0.003

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _pivot: Node3D
var _spring: SpringArm3D
var _body_mesh: MeshInstance3D


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_body_mesh = MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.4
	mesh.height = 1.8
	mesh.radial_segments = 8  # low-poly on purpose
	mesh.rings = 2
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx.gdshader")
	mat.set_shader_parameter("albedo", Color(0.75, 0.3, 0.2))
	mesh.material = mat
	_body_mesh.mesh = mesh
	_body_mesh.position.y = 0.9
	add_child(_body_mesh)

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
		_body_mesh.rotation.y = lerp_angle(_body_mesh.rotation.y, target_yaw, 10.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()
	_pivot.global_position = global_position + Vector3(0, 1.5, 0)
