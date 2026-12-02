class_name Car
extends CharacterBody3D
## A drivable late-70s saloon (the parked-car prop from tools/env/build_car.py).
## Every car on the map is one of these: walk up to it and press E to get in,
## E again (while slow) to get out at the driver's door.
##
## Arcade handling, cheap enough for the single-threaded browser build: no
## rigid body or wheel colliders, just a kinematic body that slides along
## walls, a bicycle-model turn rate, and lateral grip that lets the tail
## step out (more so with the handbrake on Space).
## Driving: W throttle, S brake / reverse, A D steer, Space handbrake,
## mouse looks around (the camera swings back behind the car on its own).
## All tuning numbers are first guesses.

signal crashed(impact: float)

# --- handling (guesses) -------------------------------------------------------
const MAX_SPEED := 22.0          # m/s (about 49 mph) flat out
const MAX_REVERSE := 6.0
const ENGINE_ACCEL := 9.0        # m/s^2 from standstill, fades toward top speed
const BRAKE_DECEL := 16.0
const REVERSE_ACCEL := 5.0
const ROLL_DRAG := 1.2           # m/s^2 coasting
const AIR_DRAG := 0.008          # * v^2
const HANDBRAKE_DECEL := 7.0
const WHEELBASE := 2.62
const WHEEL_RADIUS := 0.32
const MAX_STEER := 0.55          # rad at walking pace
const HIGH_SPEED_STEER := 0.18   # rad at top speed (keeps it twitch-free)
const STEER_RATE := 3.5          # how fast the wheel turns (rad/s)
const GRIP := 26.0               # m/s^2 of sideways slide the tyres cancel
const HANDBRAKE_GRIP := 5.0
const EXIT_SPEED := 3.0          # slower than this and E gets you out

# --- layout, in car space (front = +Z, driver's side = +X, US style) ---------
const SIZE := Vector3(1.76, 1.36, 4.4)
const SEAT := Vector3(0.38, 0.35, -0.1)
const DOOR := Vector3(1.35, 0.0, -0.1)
const PASSENGER_DOOR := Vector3(-1.35, 0.0, -0.1)
const DOOR_OPEN := 1.15                  # rad (about 65 degrees)
const DOOR_TIME := 0.3
const LAMPS := [Vector3(0.58, 0.68, 2.25), Vector3(-0.58, 0.68, 2.25)]

# --- chase camera ---------------------------------------------------------------
const CAM_DIST := Vector2(5.6, 7.0)      # (stopped, flat out)
const CAM_HEIGHT := 1.5
const CAM_PITCH := -0.16
const CAM_FOV := Vector2(64.0, 76.0)
const CAM_RECENTER_DELAY := 1.2          # s after the mouse stops moving

var paint := Color.WHITE
var driver: Node3D                       # the player while driven
var speed := 0.0                         # signed forward speed (m/s), for the HUD
var engine_on := false

var _visual: Node3D
var _mesh: MeshInstance3D
var _doors := {}                         # false = driver's door, true = passenger's -> pivot
var _door_tweens := {}
var _wheels: Array[Node3D] = []          # fl, fr, rl, rr (hub pivots)
var _spin := 0.0                         # wheel roll angle (rad)
var _steer := 0.0
var _lights: Array[SpotLight3D] = []
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _rpm := 0.0
var _gear := 0
var _lean := Vector2.ZERO
var _last_speed_signed := 0.0
var _crash_cool := 0.0

var _pivot: Node3D
var _spring: SpringArm3D
var _cam: Camera3D
var _look := Vector2.ZERO                # mouse offset from the chase view (yaw, pitch)
var _look_idle := 99.0
var _cam_yaw := 0.0
var _cam_blend := 1.0                    # < 1 while easing in from the on-foot camera
var _cam_from: Transform3D
var _shake := 0.0


func _init(p_paint := Color.WHITE) -> void:
	paint = p_paint


func _ready() -> void:
	collision_layer = Layers.WORLD
	collision_mask = Layers.WORLD | Layers.ENEMY
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	add_to_group("interactables")
	add_to_group("cars")

	_visual = Node3D.new()
	add_child(_visual)
	var mat := EnvProps.material("car", false, paint)
	_mesh = EnvProps.add(_visual, "car", "car", Vector3.ZERO, 0.0, mat)
	# Doors and wheels are separate parts, each modelled around its pivot
	# (door hinge, wheel hub) so they can swing and turn.
	for d in [[false, "door_l"], [true, "door_r"]]:
		_doors[d[0]] = _pivot_part(d[1], mat)
	for w in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]:
		_wheels.append(_pivot_part(w, mat))

	# Body + cabin, the same footprint the parked props always had. The body
	# box starts 0.3 m up so the car rolls over kerbs and road edges.
	for s in [[Vector3(1.76, 0.5, 4.4), Vector3(0, 0.55, 0)], [Vector3(1.5, 0.45, 1.8), Vector3(0, 1.15, -0.2)]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s[0]
		cs.shape = box
		cs.position = s[1]
		add_child(cs)

	for p in LAMPS:
		var l := SpotLight3D.new()
		l.position = p
		l.rotation.x = deg_to_rad(-6)
		l.rotate_object_local(Vector3.UP, PI)     # spot lights shine down -Z
		l.light_color = Color(1.0, 0.9, 0.7)
		l.light_energy = 2.2
		l.spot_range = 24.0
		l.spot_angle = 28.0
		l.spot_attenuation = 0.8
		l.shadow_enabled = false
		l.visible = false
		_visual.add_child(l)
		_lights.append(l)


func _pivot_part(part: String, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = EnvProps.part_origin("car", part)
	_visual.add_child(pivot)
	EnvProps.add(pivot, "car", part, Vector3.ZERO, 0.0, mat)
	return pivot


## Swings a front door open or shut. Returns the time it takes.
func swing_door(open: bool, passenger := false) -> float:
	var door: Node3D = _doors[passenger]
	var target := (DOOR_OPEN if passenger else -DOOR_OPEN) if open else 0.0
	if is_equal_approx(door.rotation.y, target):
		return 0.0
	if _door_tweens.has(passenger) and _door_tweens[passenger].is_valid():
		_door_tweens[passenger].kill()
	var t := DOOR_TIME if open else DOOR_TIME * 0.8
	var tw := create_tween()
	_door_tweens[passenger] = tw
	if open:
		Sfx.play(self, "door_open", door.global_position, -6.0, 0.05)
		tw.tween_property(door, "rotation:y", target, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(door, "rotation:y", target, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): Sfx.play(self, "car_door", door.global_position, -4.0, 0.05))
	return t


func is_driven() -> bool:
	return driver != null


# --- E prompt (the player picks the closest interactable that has one) ------
func interact_prompt(p: Node3D) -> String:
	if driver or p.get("vehicle") != null or p.hands.holding():
		return ""
	return "E  GET IN" if _footprint_distance(p.global_position) < 1.1 else ""


func interact(p: Node3D) -> void:
	if driver == null:
		p.enter_vehicle(self)


## Distance from a point to the car's outline on the ground.
func _footprint_distance(world: Vector3) -> float:
	var l := to_local(world)
	var dx := maxf(absf(l.x) - SIZE.x * 0.5, 0.0)
	var dz := maxf(absf(l.z) - SIZE.z * 0.5, 0.0)
	return Vector2(dx, dz).length()


func seat_transform() -> Transform3D:
	return global_transform * Transform3D(Basis(), SEAT)


func door_position(passenger := false) -> Vector3:
	return to_global(PASSENGER_DOOR if passenger else DOOR)


## Where the player can step out: driver's door, else the passenger side.
## Returns null when both are blocked.
func exit_position() -> Variant:
	for side in [false, true]:
		var spot := door_position(side)
		var probe := CapsuleShape3D.new()
		probe.radius = 0.38
		probe.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = probe
		q.transform = Transform3D(Basis(), spot + Vector3(0, 0.95, 0))
		q.collision_mask = Layers.WORLD | Layers.ENEMY
		q.exclude = [get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return spot
	return null


func drive_prompt() -> String:
	if absf(speed) > EXIT_SPEED:
		return ""
	return "E  GET OUT"


# --- getting in and out -----------------------------------------------------------
## Called by the player once they're in. `from` is the on-foot camera's
## transform and `view` its (yaw, pitch): the chase camera keeps looking the
## same way, eases back to its own distance, and only swings round behind the
## car once you drive off.
func start_driving(p: Node3D, from: Transform3D, view: Vector2) -> void:
	driver = p
	_build_camera()
	_cam_yaw = rotation.y
	_look = Vector2(wrapf(view.x - (rotation.y + PI), -PI, PI), clampf(view.y - CAM_PITCH, -0.7, 0.3))
	_look_idle = 0.0
	_cam_from = from
	_cam_blend = 0.0
	_cam.make_current()
	_update_camera(0.0)
	swing_door(false)
	get_tree().create_timer(0.5, false).timeout.connect(_start_engine)


## The driver's door (or the passenger's) is opened by the player on the way out.
func stop_driving() -> void:
	driver = null
	_set_engine(false)
	if _pivot:
		_pivot.queue_free()
		_pivot = null
		_spring = null
		_cam = null


func camera() -> Camera3D:
	return _cam


## Yaw / pitch of the chase view, handed to the player's camera on exit.
func view_angles() -> Vector2:
	if _spring == null:
		return Vector2(rotation.y, -0.2)
	return Vector2(_pivot.rotation.y, _spring.rotation.x)


func look(relative: Vector2, sens: float) -> void:
	_look.x -= relative.x * sens
	_look.y = clampf(_look.y - relative.y * sens, -0.7, 0.3)
	_look_idle = 0.0


func _start_engine() -> void:
	if driver == null:
		return
	Sfx.play(self, "car_start", global_position, -3.0, 0.03)
	_set_engine(true)


func _set_engine(on: bool) -> void:
	engine_on = on
	for l in _lights:
		l.visible = on
	if on and _engine == null:
		_engine = _loop_player("engine")
		_skid = _loop_player("skid")
	if _engine:
		_engine.playing = on
		_skid.playing = on
		_skid.volume_db = -60.0


func _loop_player(sound: String) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = Sfx.stream(sound)
	a.unit_size = 8.0
	a.max_distance = 60.0
	a.position = Vector3(0, 0.6, 1.5)
	add_child(a)
	return a


# --- driving ------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_crash_cool = maxf(_crash_cool - delta, 0.0)
	if driver == null and velocity.length_squared() < 0.0001:
		return                                   # parked: costs nothing

	var input := Vector2.ZERO
	var handbrake := false
	if driver and engine_on and driver.is_seated() and not driver.dead and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		input.x = Input.get_axis("move_right", "move_left")      # + = steer left
		input.y = Input.get_axis("move_back", "move_forward")    # + = throttle
		handbrake = Input.is_action_pressed("jump")
	if driver == null:
		handbrake = true                          # abandoned: rolls to a stop

	var fwd := global_basis.z
	var side := global_basis.x
	var v_f := velocity.dot(fwd)
	var v_s := velocity.dot(side)

	# Throttle, brake and reverse along the car's nose.
	var accel := 0.0
	if input.y > 0.0:
		if v_f < -0.5:
			accel = BRAKE_DECEL
		else:
			accel = ENGINE_ACCEL * input.y * clampf(1.0 - v_f / MAX_SPEED, 0.0, 1.0) * (1.0 if v_f > 3.0 else 1.25)
	elif input.y < 0.0:
		if v_f > 0.5:
			accel = -BRAKE_DECEL
		else:
			accel = -REVERSE_ACCEL * clampf(1.0 + v_f / MAX_REVERSE, 0.0, 1.0)
	v_f += accel * delta
	var drag := ROLL_DRAG + AIR_DRAG * v_f * v_f
	if handbrake:
		drag += HANDBRAKE_DECEL
	if input.y == 0.0 or handbrake:
		v_f = move_toward(v_f, 0.0, drag * delta)
	else:
		v_f -= signf(v_f) * AIR_DRAG * v_f * v_f * delta

	# Steering: the wheel turns at a fixed rate; less lock at speed.
	var speed_t := clampf(absf(v_f) / MAX_SPEED, 0.0, 1.0)
	var lock := lerpf(MAX_STEER, HIGH_SPEED_STEER, speed_t)
	_steer = move_toward(_steer, input.x * lock, STEER_RATE * delta)
	var yaw_rate := v_f * tan(_steer) / WHEELBASE
	if absf(v_f) < 1.0 and input.y != 0.0:
		yaw_rate += _steer * 0.8 * signf(input.y)  # wriggle free when nosed into a wall
	if handbrake and absf(v_f) > 4.0:
		yaw_rate *= 1.35                          # tail swings round
	rotate_y(yaw_rate * delta)

	# Tyres kill sideways slide; the handbrake lets it drift.
	var grip := HANDBRAKE_GRIP if handbrake else GRIP
	v_s = move_toward(v_s, 0.0, grip * delta)

	fwd = global_basis.z
	side = global_basis.x
	var before := fwd * v_f + side * v_s
	velocity = before
	move_and_slide()
	_after_move(before, delta)

	speed = velocity.dot(global_basis.z)
	if driver == null and absf(speed) < 0.05:
		velocity = Vector3.ZERO
	_stick_to_ground(delta)
	_update_body(delta, v_s)
	_update_wheels(delta)
	_update_sound(delta, input.y, absf(v_s))


func _process(delta: float) -> void:
	if _cam:
		_update_camera(delta)


## Bumps: lose the speed that went into the wall, shake, thud, and run over
## anyone who was in the way.
func _after_move(before: Vector3, delta: float) -> void:
	var impact := 0.0
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		n.y = 0.0
		var into := -before.dot(n.normalized())
		impact = maxf(impact, into)
		var body := c.get_collider()
		if body and body.has_method("apply_damage") and into > 4.0 and driver:
			body.apply_damage(into * 9.0, {
				"position": c.get_position(), "normal": n, "direction": before.normalized(),
				"source": driver, "kind": "car",
			})
	velocity = get_real_velocity()          # what's left after the walls
	velocity.y = 0.0
	if impact > 2.5 and _crash_cool <= 0.0:
		_crash_cool = 0.4
		_shake = clampf(impact / 12.0, 0.15, 1.0)
		Sfx.play(self, "crash", global_position, clampf(-14.0 + impact, -12.0, 2.0), 0.1)
		crashed.emit(impact)
	if impact > 8.0:
		_steer *= 0.5


## Keep the wheels on the street (the city is flat, but roads, kerbs and
## lots differ by a few centimetres).
func _stick_to_ground(delta: float) -> void:
	var from := global_position + Vector3(0, 1.0, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -3.0, 0), Layers.WORLD, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		global_position.y = lerpf(global_position.y, hit.position.y, minf(1.0, delta * 12.0))


## Squat under throttle, dive under braking, lean out of corners.
func _update_body(delta: float, v_s: float) -> void:
	var long_accel := (speed - _last_speed_signed) / maxf(delta, 0.001)
	_last_speed_signed = speed
	var lat := speed * tan(_steer) / WHEELBASE * speed   # centripetal accel
	var target := Vector2(clampf(-long_accel * 0.006, -0.05, 0.05), clampf(lat * 0.006 + v_s * 0.004, -0.06, 0.06))
	_lean = _lean.lerp(target, minf(1.0, delta * 5.0))
	_visual.rotation.x = _lean.x
	_visual.rotation.z = _lean.y
	_shake = maxf(_shake - delta * 2.5, 0.0)


## Front wheels follow the steering; all four roll with the road speed.
func _update_wheels(delta: float) -> void:
	_spin = wrapf(_spin + speed / WHEEL_RADIUS * delta, -PI, PI)
	var roll := Basis(Vector3.RIGHT, _spin)
	for i in _wheels.size():
		var steer := _steer if i < 2 else 0.0
		_wheels[i].basis = Basis(Vector3.UP, steer) * roll


## Three fake gears so the engine note climbs and drops while accelerating.
func _update_sound(delta: float, throttle: float, slide: float) -> void:
	if _engine == null or not engine_on:
		return
	var v := absf(speed)
	var gears: Array[float] = [0.0, 7.0, 14.0, MAX_SPEED + 1.0]
	_gear = 0
	while _gear < 2 and v > gears[_gear + 1]:
		_gear += 1
	var span: float = gears[_gear + 1] - gears[_gear]
	var target: float = (v - gears[_gear]) / span
	if _gear > 0:
		target = 0.25 + target * 0.75
	target = maxf(target, 0.0)
	if throttle != 0.0 and v < 1.0:
		target = 0.35                              # revving at a standstill
	_rpm = lerpf(_rpm, target, minf(1.0, delta * 6.0))
	_engine.pitch_scale = 0.7 + _rpm * 1.1
	_engine.volume_db = -10.0 + (4.0 if throttle > 0.0 else 0.0) + _rpm * 3.0
	var skid := clampf((slide - 2.0) / 6.0, 0.0, 1.0)
	_skid.volume_db = lerpf(-60.0, -6.0, skid) if skid > 0.0 else -60.0


# --- chase camera -----------------------------------------------------------------
func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.top_level = true
	add_child(_pivot)
	_spring = SpringArm3D.new()
	_spring.spring_length = CAM_DIST.x
	_spring.margin = 0.25
	_spring.collision_mask = Layers.WORLD
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)
	# The camera is not the spring's child: it copies the spring's end each
	# frame, which lets it ease in from the on-foot view first.
	_cam = Camera3D.new()
	_cam.fov = CAM_FOV.x
	_cam.far = 120
	_cam.top_level = true
	_pivot.add_child(_cam)


func _update_camera(delta: float) -> void:
	# Follow the car's heading with a little lag; when reversing, stay put
	# behind the bonnet rather than whipping round.
	_look_idle += delta
	if _look_idle > CAM_RECENTER_DELAY and absf(speed) > 1.0:
		_look = _look.lerp(Vector2.ZERO, minf(1.0, delta * 2.5))
	var heading := rotation.y
	var drift := velocity.length()
	if drift > 3.0 and speed > 0.0:
		# look a bit toward where the car is actually going (drifts)
		var travel := atan2(velocity.x, velocity.z)
		heading = lerp_angle(heading, travel, 0.35)
	_cam_yaw = lerp_angle(_cam_yaw, heading, minf(1.0, delta * 4.0))
	var t := clampf(absf(speed) / MAX_SPEED, 0.0, 1.0)
	_pivot.global_position = global_position + Vector3(0, CAM_HEIGHT, 0)
	# the car faces +Z; the camera rig looks down -Z, so turn it round
	_pivot.rotation = Vector3(0, _cam_yaw + PI + _look.x, 0)
	_spring.rotation.x = CAM_PITCH + _look.y
	_spring.spring_length = lerpf(CAM_DIST.x, CAM_DIST.y, t)
	_cam.fov = lerpf(CAM_FOV.x, CAM_FOV.y, t)
	var s := _shake * _shake * 0.25
	_cam.h_offset = randf_range(-s, s)
	_cam.v_offset = randf_range(-s, s)
	var chase := _spring.global_transform * Transform3D(Basis(), Vector3(0, 0, _spring.get_hit_length()))
	if _cam_blend < 1.0:
		# ease out of the on-foot camera
		_cam_blend = minf(_cam_blend + delta / 0.8, 1.0)
		var e := _cam_blend * _cam_blend * (3.0 - 2.0 * _cam_blend)
		var lift := sin(PI * e) * 1.2      # arc up over the roof, not through it
		chase = _cam_from.interpolate_with(chase, e)
		chase.origin.y += lift
	_cam.global_transform = chase
