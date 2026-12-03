class_name FleeingDriver
extends CharacterBody3D
## A traffic car's driver who has had enough (you took the car, shot at it or
## wrecked it): climbs out of a front door and runs off away from you, then
## fades into the fog. Also builds the seated driver you can see at the wheel
## of the open-top convertible.

const ATLASES := [preload("res://models/hero/motorist_a_atlas.png"), preload("res://models/hero/motorist_b_atlas.png")]
const RUN_SPEED := 5.6
const RUN_ANIM_SPEED := 6.5        # the run clip's stride speed (player.gd)
const LIFETIME := 9.0

var _body: Dictionary
var _dir := Vector3.FORWARD
var _t := 0.0
var _atlas: Texture2D


## The driver at the wheel, sat in the car's driver's seat (open-top cars).
static func seated(car: Car, atlas: Texture2D) -> Node3D:
	var holder := Node3D.new()
	holder.position = Car.SEAT
	holder.rotation.y = PI                # the body faces -Z: turn it to the front
	car.add_child(holder)
	var body := Humanoid.build(holder, atlas)
	var root: Node3D = body.root
	root.rotation.y = 0.0
	body.anim.play("car_sit", 0.0)
	return holder


static func random_atlas() -> Texture2D:
	return ATLASES[randi() % ATLASES.size()]


static func spawn(car: Car, passenger: bool, threat: Node3D) -> void:
	var d := FleeingDriver.new()
	d._atlas = car.driver_atlas if car.driver_atlas else random_atlas()
	var door := car.door_position(passenger)
	var away := door - car.global_position
	if threat:
		var t := door - threat.global_position
		t.y = 0.0
		if t.length() > 0.5:
			away = away.normalized() + t.normalized() * 1.5
	away.y = 0.0
	d._dir = away.normalized()
	car.get_parent().add_child(d)
	d.global_position = door
	car.clear_seated_driver()
	car.swing_door(true, passenger)
	car.get_tree().create_timer(0.9, false).timeout.connect(func():
		if is_instance_valid(car) and car.driver == null:
			car.swing_door(false, passenger))


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD
	add_to_group("pedestrians")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	_body = Humanoid.build(self, _atlas)
	(_body.root as Node3D).rotation.y = atan2(-_dir.x, -_dir.z)
	_body.anim.play("run", 0.1)
	_body.anim.speed_scale = RUN_SPEED / RUN_ANIM_SPEED


func _physics_process(delta: float) -> void:
	_t += delta
	velocity = _dir * RUN_SPEED * minf(1.0, _t * 3.0)
	velocity.y = -4.0
	move_and_slide()
	# run along walls rather than into them
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		n.y = 0.0
		if n.length() > 0.1 and _dir.dot(n) < -0.2:
			_dir = (_dir - n * _dir.dot(n)).normalized()
			if _dir.length() < 0.1:
				_dir = n.normalized()
	var root: Node3D = _body.root
	root.rotation.y = lerp_angle(root.rotation.y, atan2(-_dir.x, -_dir.z), minf(1.0, delta * 8.0))
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if _t > LIFETIME or (p and _t > 3.0 and p.global_position.distance_to(global_position) > 60.0):
		queue_free()
