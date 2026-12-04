class_name Bike
extends CharacterBody3D
## A shared city bike (tools/env/build_bike.py): take one from a docking
## station (scripts/world/bike_dock.gd) or pick up one someone left on its
## stand, and ride it.
##
## Riding: W pedals, Shift pedals hard, S brakes, A D steer, Space rings the
## bell, the mouse looks around (the camera swings back behind you on its
## own). E gets off once you've nearly stopped; E next to a dock with a free
## slot puts the bike back. Hit a wall hard and you come off.
##
## The rider is drawn the whole time (scripts/actors/bike_rider.gd puts him
## on it by IK): the cranks turn with the back wheel through the gearing, so
## the feet go round at a real cadence (about 65 rpm cruising, 90 pedalling
## hard) and stop when you coast; the bike leans into turns at the angle the
## speed and turn need; at a stop he slides forward off the saddle and puts
## his left foot down. Getting on, he walks to the left side, takes the
## bars, steps his right leg through the low frame and sits.
## All tuning numbers are first guesses.

signal crashed(impact: float)

# --- riding (guesses) ---------------------------------------------------------
const CRUISE := 5.0            # m/s (18 km/h) pedalling easy
const SPRINT := 7.5            # m/s (27 km/h) pedalling hard (Shift)
const ACCEL := 2.0             # m/s^2 pulling away
const SPRINT_ACCEL := 3.0
const BRAKE := 5.0             # m/s^2 on the brakes (S)
const ROLL_DRAG := 0.12        # m/s^2 coasting
const AIR_DRAG := 0.004        # * v^2
const WHEELBASE := 1.10
const WHEEL_R := 0.34
const GEAR := 2.35             # back-wheel turns per crank turn (a mid gear on a 3-speed hub)
const STEER_LOW := 0.55        # bar angle (rad) at walking pace
const STEER_HIGH := 0.13       # at sprint speed
const STEER_RATE := 2.6        # rad/s the bars turn
const MAX_LEAN := 0.5          # rad (about 29 degrees)
const GET_OFF_SPEED := 1.2     # slower than this and E gets you off
const CRASH_SPEED := 4.5       # m/s into a wall and you come off
const STAND_LEAN := 0.13       # rad, resting on the side stand
const STOP_LEAN := 0.16        # rad, at a stop with the left foot down
const MOUNT_TIME := 1.5        # s from taking the bars to sitting on the saddle
const DISMOUNT_TIME := 1.2
const RETURN_DISTANCE := 70.0  # walk this far from a bike left lying about...
const RETURN_TIME := 20.0      # ...for this long and it's back in its dock

# --- layout, bike space (front +Z, rider's left +X, ground at y 0) ----------
# Same numbers as tools/env/build_bike.py (Blender (x, y, z) -> (x, z, -y)).
const SIZE := Vector3(0.6, 1.1, 1.78)
const REAR_HUB := Vector3(0, 0.34, -0.56)
const FRONT_HUB := Vector3(0, 0.34, 0.54)
const BB := Vector3(0, 0.29, -0.10)
const CRANK := 0.17
const PEDAL_X := 0.155
const SADDLE := Vector3(0, 0.90, -0.32)
const HEAD_LO := Vector3(0, 0.66, 0.405)
const HEAD_HI := Vector3(0, 0.80, 0.355)
const GRIP := Vector3(0.27, 1.03, 0.17)        # left grip (right = mirrored x)
const KICK_PIVOT := Vector3(0.07, 0.30, -0.24)
## Where you stand to take the bars: on its left, by the saddle.
const MOUNT_SPOT := Vector3(0.48, 0.0, -0.12)
## Crank angle (rad) with the right pedal forward and up, ready to push off.
const READY_CRANK := -2.1

# --- chase camera ---------------------------------------------------------------
const CAM_DIST := Vector2(3.4, 4.4)      # (stopped, flat out)
const CAM_HEIGHT := 1.55
const CAM_PITCH := -0.18
const CAM_FOV := Vector2(62.0, 70.0)
const CAM_RECENTER_DELAY := 1.2

const FLEET := Color8(176, 96, 44)   # fleet colour (guess: a muted orange)
var paint := FLEET
var rider: Node3D                        # the player once he's on (or getting on / off)
var speed := 0.0                         # forward m/s
var docked: Node = null                  # the BikeDock holding it, or null
var dock_slot := -1
var home_dock: Node = null
var home_slot := -1
## 0 = standing beside it holding the bars .. 1 = on the saddle. Driven by
## the player's mount / dismount tweens.
var mount := 0.0
var riding := false                      # on and in control

var _visual: Node3D
var _steer_pivot: Node3D
var _front: Node3D
var _rear: Node3D
var _crank: Node3D
var _pedals: Array[Node3D] = []          # left, right
var _kick: Node3D
var _kick_down := true
var _kick_t := 1.0                       # 1 = deployed
var _steer := 0.0
var _roll := 0.0                         # lean: + = toward the left (+X)
var _spin := 0.0
var _crank_a := 0.0
var _stop := 1.0                         # 1 = stopped, left foot down
var _pedalling := 0.0                    # 0 coasting .. 1 pushing
var _crash_cool := 0.0
var _freewheel: AudioStreamPlayer3D
var _chain: AudioStreamPlayer3D
var _coast_w := 0.0
var _pedal_w := 0.0
var _left_t := 0.0
var _toppled := false

var _pivot: Node3D
var _spring: SpringArm3D
var _cam: Camera3D
var _look := Vector2.ZERO
var _look_idle := 99.0
var _cam_yaw := 0.0
var _cam_blend := 1.0
var _cam_from: Transform3D
var _shake := 0.0


func _ready() -> void:
	collision_layer = Layers.WORLD
	collision_mask = Layers.WORLD | Layers.ENEMY
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	add_to_group("interactables")
	add_to_group("bikes")

	_visual = Node3D.new()
	add_child(_visual)
	var body := EnvProps.material("bike", false, paint)
	var cut := EnvProps.material("bike", true)
	EnvProps.add(_visual, "bike", "bike_frame", Vector3.ZERO, 0.0, body)
	EnvProps.add(_visual, "bike", "bike_basket", Vector3.ZERO, 0.0, cut)
	_steer_pivot = Node3D.new()
	_steer_pivot.position = HEAD_LO
	_visual.add_child(_steer_pivot)
	EnvProps.add(_steer_pivot, "bike", "bike_steer", Vector3.ZERO, 0.0, body)
	_front = Node3D.new()
	_front.position = FRONT_HUB - HEAD_LO
	_steer_pivot.add_child(_front)
	EnvProps.add(_front, "bike", "bike_whl", Vector3.ZERO, 0.0, cut)
	_rear = Node3D.new()
	_rear.position = REAR_HUB
	_visual.add_child(_rear)
	EnvProps.add(_rear, "bike", "bike_whl", Vector3.ZERO, 0.0, cut)
	_crank = Node3D.new()
	_crank.position = BB
	_visual.add_child(_crank)
	EnvProps.add(_crank, "bike", "bike_crank", Vector3.ZERO, 0.0, cut)
	for i in 2:
		var p := Node3D.new()
		_visual.add_child(p)
		EnvProps.add(p, "bike", "bike_pedal", Vector3.ZERO, 0.0, cut)
		_pedals.append(p)
	_kick = Node3D.new()
	_kick.position = KICK_PIVOT
	_visual.add_child(_kick)
	EnvProps.add(_kick, "bike", "bike_kick", Vector3.ZERO, 0.0, cut)
	for mi in _visual.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 60.0

	# one low box: wheels to wheels, up to the bars
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.45, 0.8, SIZE.z)
	cs.shape = box
	cs.position = Vector3(0, 0.55, 0)
	add_child(cs)
	_crank_a = READY_CRANK
	_update_parts(0.0)


# --- docks and stands --------------------------------------------------------------
## Locked into a dock: upright in the wheel channel, stand up.
func lock_in(dock: Node, slot: int) -> void:
	docked = dock
	dock_slot = slot
	if home_dock == null:
		home_dock = dock
		home_slot = slot
	_kick_down = false
	_kick_t = 0.0
	_roll = 0.0
	_toppled = false
	velocity = Vector3.ZERO
	speed = 0.0
	_update_parts(0.0)


func unlock() -> void:
	if docked:
		docked.release(dock_slot)
	docked = null
	dock_slot = -1


func is_ridden() -> bool:
	return rider != null


# --- E prompt -------------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	if rider or p.get("vehicle") != null or p.get("bike") != null or p.hands.holding():
		return ""
	if _footprint_distance(p.global_position) > 0.9:
		return ""
	if _toppled:
		return "E  PICK UP BIKE"
	return "E  TAKE BIKE" if docked else "E  RIDE"


func interact(p: Node3D) -> void:
	if rider == null:
		p.get_on_bike(self)


func _footprint_distance(world: Vector3) -> float:
	var l := to_local(world)
	var dx := maxf(absf(l.x) - 0.3, 0.0)
	var dz := maxf(absf(l.z) - SIZE.z * 0.5, 0.0)
	return Vector2(dx, dz).length()


## Where the rider stands to take the bars (world).
func mount_position() -> Vector3:
	return to_global(MOUNT_SPOT)


## Bike-space waypoints from `from` (world) to the mount spot: straight
## there from its left; from its right, round whichever wheel has room
## (a docked bike's back wheel is against the post). Empty = no way round.
func path_to_mount(from: Vector3) -> Array[Vector3]:
	var l := to_local(from)
	var out: Array[Vector3] = []
	if l.x < 0.25:
		var ends := [1.0, -1.0] if l.z > -0.12 else [-1.0, 1.0]
		var picked := 0.0
		for e in ends:
			if _clear(Vector3(-0.75, 0, e * 1.45)) and _clear(Vector3(0.75, 0, e * 1.45)):
				picked = e
				break
		if picked == 0.0:
			return out
		if l.x < -0.25:
			out.append(Vector3(-0.75, 0, picked * 1.45))
		out.append(Vector3(0.75, 0, picked * 1.45))
	out.append(MOUNT_SPOT)
	return out


func _clear(local: Vector3) -> bool:
	var probe := CapsuleShape3D.new()
	probe.radius = 0.3
	probe.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis(), to_global(local) + Vector3(0, 0.9, 0))
	q.collision_mask = Layers.WORLD | Layers.ENEMY
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Room to stand on the left side? (Else he'd step into a wall.)
func mount_clear() -> bool:
	return _clear(MOUNT_SPOT)


func ride_prompt() -> String:
	if mount < 1.0 or absf(speed) > GET_OFF_SPEED:
		return ""
	var dock := free_dock_nearby()
	return "E  DOCK BIKE" if dock else "E  GET OFF"


## A dock with a free slot within a few metres (riding up to it), or null.
func free_dock_nearby() -> Node:
	for d in get_tree().get_nodes_in_group("bike_docks"):
		if d.free_slot_near(global_position) >= 0:
			return d
	return null


# --- getting on and off (the player drives `mount` with a tween) -------------
## The player has his hands on the bars: unlock, fold the stand, bring the
## camera round.
func begin_mount(p: Node3D, from: Transform3D, view: Vector2) -> void:
	rider = p
	_left_t = 0.0
	if docked:
		Sfx.play(self, "bike_lock", global_position, -6.0)
		unlock()
	_toppled = false
	_stop = 1.0
	_build_camera()
	_cam_yaw = rotation.y
	_look = Vector2(wrapf(view.x - (rotation.y + PI), -PI, PI), clampf(view.y - CAM_PITCH, -0.7, 0.3))
	_look_idle = 0.0
	_cam_from = from
	_cam_blend = 0.0
	_cam.make_current()
	_update_camera(0.0)


func start_riding() -> void:
	riding = true
	if _kick_down:
		_kick_down = false
		Sfx.play(self, "kickstand", global_position, -8.0)


## Stopped and about to get off: stand down so it can lean on it.
func begin_dismount() -> void:
	riding = false
	velocity = Vector3.ZERO
	speed = 0.0


## Off and standing beside it: kick the stand down and let it lean on it
## (or the dock takes it).
func end_dismount(dock: Node = null) -> void:
	rider = null
	riding = false
	mount = 0.0
	_drop_camera()
	if dock:
		dock.take(self)
	else:
		_kick_down = true
		Sfx.play(self, "kickstand", global_position, -8.0)


## Came off at speed: the bike skids on and falls on its side.
func throw_rider() -> void:
	rider = null
	riding = false
	mount = 0.0
	_drop_camera()
	_toppled = true
	_kick_down = false


func camera() -> Camera3D:
	return _cam


func view_angles() -> Vector2:
	if _spring == null:
		return Vector2(rotation.y + PI, -0.2)
	return Vector2(_pivot.rotation.y, _spring.rotation.x)


func look(relative: Vector2, sens: float) -> void:
	_look.x -= relative.x * sens
	_look.y = clampf(_look.y - relative.y * sens, -0.7, 0.3)
	_look_idle = 0.0


# --- riding ---------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if docked and rider == null:
		return                                   # locked in its slot: costs nothing
	_crash_cool = maxf(_crash_cool - delta, 0.0)
	var input := Vector2.ZERO
	var hard := false
	if riding and rider and not rider.dead and TouchControls.playing():
		input.x = Input.get_axis("move_right", "move_left")
		input.y = Input.get_axis("move_back", "move_forward")
		hard = Input.is_action_pressed("run")
		if Input.is_action_just_pressed("jump"):
			Sfx.play(self, "bell", global_position + Vector3(0, 1, 0), -4.0, 0.02)

	var v := speed
	var push := 0.0
	if input.y > 0.0:
		var top := SPRINT if hard else CRUISE
		var acc := SPRINT_ACCEL if hard else ACCEL
		if v < top:
			push = 1.0
			v = minf(v + acc * input.y * clampf((top - v) / top * 3.0, 0.15, 1.0) * delta, top)
		else:
			push = 0.35                         # spinning along at that pace
			v = move_toward(v, top, ROLL_DRAG * delta * 4.0)
	elif input.y < 0.0:
		v = move_toward(v, 0.0, BRAKE * -input.y * delta)
	v = move_toward(v, 0.0, (ROLL_DRAG + AIR_DRAG * v * v) * delta)
	if not riding:
		v = move_toward(v, 0.0, (BRAKE if _toppled else 3.0) * delta)
	_pedalling = move_toward(_pedalling, push, delta * 4.0)

	# Steering: the bars turn at a fixed rate, less lock at speed.
	var lock := lerpf(STEER_LOW, STEER_HIGH, clampf(v / SPRINT, 0.0, 1.0))
	if not riding:
		input.x = 0.0
	_steer = move_toward(_steer, input.x * lock, STEER_RATE * delta)
	var yaw_rate := v * tan(_steer) / WHEELBASE
	rotate_y(yaw_rate * delta)

	var fwd := global_basis.z
	var before := fwd * v
	velocity = before
	if v > 0.01 or not is_on_floor():
		move_and_slide()
		_after_move(before)
	v = maxf(velocity.dot(global_basis.z), 0.0)
	speed = v
	_stick_to_ground(delta)

	# Lean: the angle that balances the turn (tan = v * yaw rate / g), and at
	# a stop the left foot goes down and it leans that way a little.
	var stopped := riding and v < 0.6 and input.y <= 0.0
	_stop = move_toward(_stop, 1.0 if (stopped or (rider and not riding)) else 0.0, delta * (2.2 if stopped else 3.5))
	var lean := clampf(atan(v * yaw_rate / 9.8), -MAX_LEAN, MAX_LEAN)
	var want := lerpf(lean, STOP_LEAN, _stop)
	if rider == null:
		want = 1.45 if _toppled else (STAND_LEAN if _kick_down else 0.0)
	elif mount < 1.0:
		want = _mount_lean(mount)
	_roll = lerpf(_roll, want, minf(1.0, delta * (3.0 if _toppled else 7.0)))
	_spin = wrapf(_spin + v / WHEEL_R * delta, -PI, PI)
	# cranks: driven by the wheel while pedalling, still while coasting, and
	# back to the push-off position at a stop
	if _pedalling > 0.05:
		_crank_a += v / WHEEL_R / GEAR * delta
	elif _stop > 0.5 or mount < 1.0:
		_crank_a = _crank_a + angle_difference(_crank_a, READY_CRANK) * minf(1.0, delta * 4.0)
	_kick_t = move_toward(_kick_t, 1.0 if _kick_down else 0.0, delta * 5.0)
	_update_parts(delta)
	_tick_freewheel(delta, v)
	_return_check(delta)


func _process(delta: float) -> void:
	if _cam:
		_update_camera(delta)


## Lean while getting on: tipped toward him while he steps through, upright
## as he straddles it, then onto the left foot.
func _mount_lean(m: float) -> float:
	if m < 0.7:
		return lerpf(0.16, 0.04, smoothstep(0.0, 0.7, m))
	return lerpf(0.04, STOP_LEAN, smoothstep(0.7, 1.0, m))


func _after_move(before: Vector3) -> void:
	var impact := 0.0
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		n.y = 0.0
		impact = maxf(impact, -before.dot(n.normalized()))
	velocity = get_real_velocity()
	velocity.y = 0.0
	if impact > 1.5 and _crash_cool <= 0.0:
		_crash_cool = 0.5
		_shake = clampf(impact / 8.0, 0.15, 1.0)
		Sfx.play(self, "metal_hit", global_position + Vector3(0, 0.5, 0), clampf(-16.0 + impact * 2.0, -14.0, 0.0), 0.1)
		crashed.emit(impact)
		if impact > CRASH_SPEED and rider and riding:
			rider.bike_crash(impact)


func _stick_to_ground(delta: float) -> void:
	var from := global_position + Vector3(0, 0.8, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -2.0, 0), Layers.WORLD, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		global_position.y = lerpf(global_position.y, hit.position.y, minf(1.0, delta * 14.0))


## Coasting, the freewheel's ratchet ticks faster the faster you roll;
## pedalling, the chain runs over the sprockets instead. Two recorded loops,
## pitched with the speed, faded in and out.
func _tick_freewheel(delta: float, v: float) -> void:
	if _freewheel == null:
		_freewheel = _loop("freewheel")
		_chain = _loop("chain")
	var rolling := riding and v > 0.8
	var coast := 1.0 if rolling and _pedalling < 0.05 else 0.0
	var pedal := clampf(_pedalling, 0.0, 1.0) if rolling else 0.0
	_coast_w = move_toward(_coast_w, coast, delta * 6.0)
	_pedal_w = move_toward(_pedal_w, pedal, delta * 4.0)
	var pace := clampf(v / 6.0, 0.4, 1.6)
	_freewheel.pitch_scale = pace
	_chain.pitch_scale = 0.8 + pace * 0.3
	_freewheel.volume_db = -14.0 + linear_to_db(maxf(_coast_w, 0.0001))
	_chain.volume_db = -16.0 + linear_to_db(maxf(_pedal_w, 0.0001))
	var on := _coast_w > 0.01 or _pedal_w > 0.01
	if _freewheel.playing != on:
		_freewheel.playing = on
		_chain.playing = on


func _loop(sound: String) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	var s := Sfx.stream(sound)
	if s is AudioStreamOggVorbis:
		s = (s as AudioStreamOggVorbis).duplicate()
		(s as AudioStreamOggVorbis).loop = true
	a.stream = s
	a.bus = Mixer.SFX
	a.unit_size = 3.0
	a.max_distance = 30.0
	a.max_db = 0.0
	a.position = Vector3(0, 0.4, 0)
	a.volume_db = -60.0
	add_child(a)
	return a


## Wheels roll, the bars turn about the head tube, cranks go round with the
## pedals kept level, the stand folds, and the whole bike leans.
func _update_parts(_delta: float) -> void:
	var roll := Basis(Vector3.RIGHT, _spin)
	_rear.basis = roll
	_front.basis = roll
	_steer_pivot.basis = Basis((HEAD_HI - HEAD_LO).normalized(), _steer)
	_crank.basis = Basis(Vector3.RIGHT, _crank_a)
	for i in 2:
		_pedals[i].position = pedal_local(i == 0)
	_kick.basis = Basis(Quaternion(Vector3(0.12, -0.29, -0.12).normalized(), Vector3(0.0, 0.05, -1.0).normalized())).slerp(Basis(), _kick_t)
	# lean about the tyres' contact line (rotation.z: + leans to the right)
	_visual.rotation.z = -_roll


## A pedal spindle in bike space (before the lean). Left arm up at angle 0.
func pedal_local(left: bool) -> Vector3:
	var arm := Vector3(0, cos(_crank_a), sin(_crank_a)) * CRANK * (1.0 if left else -1.0)
	return BB + arm + Vector3(PEDAL_X if left else -PEDAL_X, 0, 0)


func _return_check(delta: float) -> void:
	if rider or docked or home_dock == null:
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or p.global_position.distance_to(global_position) < RETURN_DISTANCE:
		_left_t = 0.0
		return
	_left_t += delta
	if _left_t > RETURN_TIME and home_dock.slot_free(home_slot):
		home_dock.take(self, home_slot)


# --- where the rider's body goes (read by BikeRider every frame) -----------
## World-space targets for scripts/actors/bike_rider.gd: hips, torso and
## head orientation, both hands, both ankles with toe directions and knee
## poles. Blends standing beside it (mount 0), stepping through (0.4),
## straddling (0.7), sat with a foot down (stop) and pedalling.
func rider_targets() -> Dictionary:
	var g := global_transform                  # yaw only, on the ground
	var l := _visual.global_transform          # leaning with the bike
	var gb := g.basis.orthonormalized()
	var lb := l.basis.orthonormalized()
	var grip_l := _steer_pivot.global_transform * (Vector3(GRIP.x, GRIP.y, GRIP.z) - HEAD_LO)
	var grip_r := _steer_pivot.global_transform * (Vector3(-GRIP.x, GRIP.y, GRIP.z) - HEAD_LO)
	var out := {
		"hand_l": grip_l, "hand_r": grip_r,
		"look": gb,
	}
	# pedalling: hips on the saddle, feet on the pedals
	var ride := {
		"hips": l * (SADDLE + Vector3(0, 0.085, -0.02)),
		"torso": lb, "pitch": 0.25,
	}
	for side in [true, false]:
		var key := "l" if side else "r"
		var a := _crank_a if side else _crank_a + PI
		# ankling: toes drop more through the bottom of the stroke
		var ank := 0.14 + 0.2 * (1.0 - cos(a)) * 0.5
		var toe := Vector3(0, -sin(ank), cos(ank))
		var up := Vector3(0, cos(ank), sin(ank))
		var spindle := pedal_local(side)
		ride["foot_" + key] = l * (spindle - toe * 0.1 + up * 0.075)
		ride["toe_" + key] = lb * toe
		ride["knee_" + key] = lb * Vector3(0.12 if side else -0.12, 0.25, 1.0)
	# stopped: slid forward onto the nose of the saddle, left foot on the
	# ground on its toes, right foot on the pedal ready to push off
	var stop := ride.duplicate()
	stop.hips = l * (SADDLE + Vector3(0.0, 0.04, 0.12))
	stop.foot_l = g * Vector3(0.36, 0.11, 0.0)
	stop.toe_l = gb * Vector3(0, -0.5, 0.87)
	stop.knee_l = gb * Vector3(0.4, 0.2, 1.0)
	var pose := _lerp_pose(ride, stop, smoothstep(0.0, 1.0, _stop))
	if mount < 1.0:
		var stand := {   # beside it on the left, turned a little toward it, hands on the bars
			"hips": g * Vector3(0.40, 0.91, -0.10), "torso": gb * Basis(Vector3.UP, -0.3), "pitch": 0.2,
			"foot_l": g * Vector3(0.52, 0.09, 0.0), "toe_l": gb * Vector3(-0.1, 0, 1),
			"knee_l": gb * Vector3(0.1, 0, 1), "foot_r": g * Vector3(0.28, 0.09, -0.2),
			"toe_r": gb * Vector3(-0.35, 0, 1), "knee_r": gb * Vector3(-0.1, 0, 1),
		}
		var step := {    # right leg lifted through the low frame
			"hips": g * Vector3(0.24, 0.89, -0.14), "torso": gb * Basis(Vector3.UP, -0.15), "pitch": 0.3,
			"foot_l": stand.foot_l, "toe_l": stand.toe_l, "knee_l": gb * Vector3(0.1, 0.1, 1),
			"foot_r": g * Vector3(0.06, 0.44, 0.02), "toe_r": gb * Vector3(-0.1, -0.4, 1),
			"knee_r": gb * Vector3(0, 0.6, 1),
		}
		var straddle := {  # standing over the frame in front of the saddle
			"hips": g * Vector3(0.0, 0.90, -0.12), "torso": gb, "pitch": 0.25,
			"foot_l": g * Vector3(0.22, 0.09, -0.06), "toe_l": gb * Vector3(0.05, 0, 1),
			"knee_l": gb * Vector3(0.2, 0.1, 1), "foot_r": g * Vector3(-0.22, 0.09, -0.06),
			"toe_r": gb * Vector3(-0.05, 0, 1), "knee_r": gb * Vector3(-0.2, 0.1, 1),
		}
		var m := mount
		if m < 0.4:
			pose = _lerp_pose(stand, step, smoothstep(0.0, 0.4, m))
		elif m < 0.7:
			pose = _lerp_pose(step, straddle, smoothstep(0.4, 0.7, m))
		else:
			pose = _lerp_pose(straddle, stop, smoothstep(0.7, 1.0, m))
	out.merge(pose)
	return out


static func _lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a:
		var va: Variant = a[k]
		var vb: Variant = b.get(k, va)
		if va is Basis:
			out[k] = (va as Basis).slerp(vb, t)
		elif va is Vector3:
			out[k] = (va as Vector3).lerp(vb, t)
		elif va is float:
			out[k] = lerpf(va, vb, t)
		else:
			out[k] = vb if t > 0.5 else va
	return out


# --- chase camera -----------------------------------------------------------------
func _build_camera() -> void:
	if _pivot:
		return
	_pivot = Node3D.new()
	_pivot.top_level = true
	add_child(_pivot)
	_spring = SpringArm3D.new()
	_spring.spring_length = CAM_DIST.x
	_spring.margin = 0.25
	_spring.collision_mask = Layers.WORLD
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)
	_cam = Camera3D.new()
	_cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	_cam.fov = CAM_FOV.x
	_cam.far = 120
	_cam.top_level = true
	_pivot.add_child(_cam)


func _drop_camera() -> void:
	if _pivot:
		_pivot.queue_free()
		_pivot = null
		_spring = null
		_cam = null


func _update_camera(delta: float) -> void:
	_look_idle += delta
	if _look_idle > CAM_RECENTER_DELAY and speed > 1.0:
		_look = _look.lerp(Vector2.ZERO, minf(1.0, delta * 2.0))
	if riding:
		_cam_yaw = lerp_angle(_cam_yaw, rotation.y, minf(1.0, delta * 3.5))
	var t := clampf(speed / SPRINT, 0.0, 1.0)
	_pivot.global_position = global_position + Vector3(0, CAM_HEIGHT, 0)
	_pivot.rotation = Vector3(0, _cam_yaw + PI + _look.x, 0)
	_spring.rotation.x = CAM_PITCH + _look.y
	_spring.spring_length = lerpf(CAM_DIST.x, CAM_DIST.y, t)
	_cam.fov = lerpf(CAM_FOV.x, CAM_FOV.y, t)
	_shake = maxf(_shake - delta * 2.5, 0.0)
	var s := _shake * _shake * 0.2
	_cam.h_offset = randf_range(-s, s)
	_cam.v_offset = randf_range(-s, s)
	var chase := _spring.global_transform * Transform3D(Basis(), Vector3(0, 0, _spring.get_hit_length()))
	if _cam_blend < 1.0:
		_cam_blend = minf(_cam_blend + delta / 0.8, 1.0)
		var e := _cam_blend * _cam_blend * (3.0 - 2.0 * _cam_blend)
		chase = _cam_from.interpolate_with(chase, e)
	_cam.global_transform = chase
