extends CharacterBody3D
## The protagonist: movement, third-person camera and gunplay.
## WASD / arrows move, Shift runs, Space jumps (hold for a higher jump),
## Ctrl or C crouches (hold).
## Right mouse aims over the shoulder (hold, or tap to toggle), left mouse shoots, R reloads.
## Hold Tab (or Q) for the weapon wheel; 1-4 or the mouse wheel switch
## directly: 1 / 2 your two guns, 3 the medkit, 4 bare fists.
## E talks / orders / picks up (guns on the ground too), F eats what you're
## holding, G drops it, or drops the gun in your hand when it's empty.
## E next to a car gets in (driving controls are in scripts/vehicles/car.gd);
## E again, once it has nearly stopped, gets out.
## E at a shared bike (or one in a dock) gets on it (riding controls are in
## scripts/vehicles/bike.gd); E once stopped gets off, or docks it at a station.
## Click the game to capture the mouse; Esc releases it.
## Model, rig and animations come from tools/hero/build_hero.py.

signal died
signal damaged(amount: float, from_pos: Vector3, kind: String)
signal hit_confirmed(killed: bool, headshot: bool)
signal weapon_fired
signal picked_up(kind: String)
signal cash_changed(amount: int)
signal ate(id: String)

const WALK_SPEED := 1.9          # brisk city walk (Z toggles it, or a light push on the stick)
const JOG_SPEED := 3.6           # default pace: an easy city jog
const RUN_SPEED := 6.5           # sprint (hold Shift)
const AIM_SPEED := 1.5           # careful steps with the gun up
const JUMP_VELOCITY := 5.0
const MOUSE_SENSITIVITY := 0.003
const AIM_SENSITIVITY := 0.0018
# Ground speed (m/s) each clip is built for (tools/hero/gait.py). Playing a
# clip at ground_speed / this keeps the planted foot locked to the street.
const WALK_ANIM_SPEED := 1.9
const JOG_ANIM_SPEED := 3.6
const RUN_ANIM_SPEED := 6.5
const CROUCH_ANIM_SPEED := 1.5
const STRAFE_ANIM_SPEED := 1.5

# Movement feel. Speeds ramp up and down instead of snapping, so running has
# momentum and you keep it through a jump.
const CROUCH_SPEED := 1.5
# Speed ramps while aiming (strafing footwork); the on-foot styles below
# have their own numbers.
const ACCEL_JOG := 10.0         # 0 -> jog in ~0.35 s
const DECEL := 12.0             # jog stops in ~0.3 s, a sprint in ~0.55 s
const PIVOT_ANGLE := 2.3        # planted style: turns sharper than this at pace brake and pivot
# Three on-foot movement styles to compare (pause menu > settings, or F7):
#  A responsive: the move goes where the stick points almost at once and the
#    body swings round quickly to follow (closest to classic open-world feel).
#  B planted: from a stand he turns on the spot in real steps before setting
#    off (turn_* clips), turns in arcs while moving, and a reversal at pace
#    brakes, plants and steps round.
#  C fluid: velocity is steered with a grip limit, so turns become curves that
#    widen with speed, the body follows the curve and leans into it.
enum Style { RESPONSIVE, PLANTED, FLUID }
const LEAN_MAX := [0.05, 0.10, 0.14]    # most bank into a turn (rad) per style
const TURN_CLIPS := {90: 0.65, 180: 0.9}  # turn_l90 / turn_l180 lengths (tools/hero/build_hero.py)
const AIR_ACCEL := 5.0          # small steering in the air
const GRAVITY_UP := 14.0        # rising; jump peaks at about 0.9 m
const GRAVITY_DOWN := 25.0      # falling is faster than rising, less floaty
const GRAVITY_CUT := 32.0       # rising with Space let go: short hop
const MAX_FALL := 30.0
const COYOTE_TIME := 0.10       # can still jump just after running off a ledge
const JUMP_BUFFER := 0.12       # Space pressed just before landing still jumps
const HARD_LANDING := 7.5       # fall speed (m/s) that makes a landing heavy
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.35
const CAM_HEIGHT := Vector2(1.55, 1.2)   # (standing, crouched)

const FIRE_BUFFER := 0.2        # a click during cooldown still fires right after
const AIM_TAP_MS := 250          # shorter right-click = toggle aim

const MAX_HEALTH := 100.0
# Life sim (all guesses): fullness 100 = just ate, 0 = starving. Drains
# fully in about 12 minutes; below HUNGRY the aim starts to shake.
const START_CASH := 5
const MAX_FULLNESS := 100.0
const HUNGER_RATE := 100.0 / 720.0
const HUNGRY := 30.0
const HUNGER_SHAKE := 2.5        # extra spread (degrees) when starving
const REGEN_DELAY := 5.0     # guess: seconds out of combat before healing
const REGEN_RATE := 12.0     # guess: health per second once healing

# Camera: (normal, aiming)
const CAM_DISTANCE := Vector2(3.2, 1.6)
const CAM_SHOULDER := Vector2(0.55, 0.7)
const CAM_FOV := Vector2(62.0, 42.0)
# Indoors (any room that registers a floor with Footsteps.add_zone: the flat,
# the deli, shops...) the camera comes in closer so walls don't swallow the
# view. Guesses: 2.0 m back and a little nearer the shoulder, eased over ~0.7 s.
const CAM_INDOOR_DISTANCE := 2.0
const CAM_INDOOR_SHOULDER := 0.42
const CAM_INDOOR_EASE := 0.7
const OUTDOOR_FAR := 120.0      # m the camera draws outside
const INDOOR_FAR := 30.0        # m indoors (the fog has hidden most by then)

const HERO_ATLAS := preload("res://models/hero/hero_atlas.png")

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var health := MAX_HEALTH
var dead := false
var aim_t := 0.0                 # 0 = hip, 1 = fully aimed (eased)
## Five slots, wheel order (see Weapons.SLOT_*): handgun (hip holster), two
## long guns (slung on the back), medkit, fists.
## Gun slot: {data, mag, reserve}; an empty gun slot has data = {}.
## Medkit slot: {data, count}. Fists: {data}.
var weapons: Array[Dictionary] = []
var current := 0
var _last_gun := Weapons.SLOT_HANDGUN  # gun slot last held (a picked-up gun replaces it when both fit)
## Slot whose gun (or medkit) is in the right hand right now; -1 = empty
## hand. Lags `current` while a gun is being holstered and the next drawn.
var _hand := -1
## Where the guns ride on the body (GunMounts.build).
var _mounts := {}
var _holster: HolsterArms
var reload_left := 0.0           # > 0 while reloading
var reload_total := 1.0          # length of the current reload (HUD bar)
## The pistol's suppressor (police tools): bought at the police post, V puts
## it on or takes it off. Quiet shots (guards hear them only close by), a
## little less punch. Saved.
## Dragging a body (police tools): E on a dead or cuffed gang member. You
## walk backwards at a slow walk, bent over with both hands on his collar;
## E again lets go. No gun in hand while you drag.
var dragging: Node3D = null
var _drag_off := Vector3.ZERO     # his collar, in his own frame
var _drag_slot := -1
var _drag_sound := 0.0
const DRAG_SPEED := 0.85          # m/s (guess)
const DRAG_ANIM_SPEED := 0.5      # m/s the drag clip covers at speed 1
var has_suppressor := false
var suppressed := false
var last_shot_quiet := false      # for whoever hears weapon_fired
const SUPPRESSED_DAMAGE := 0.8    # guess
var spread_deg := 0.0            # current shot cone, read by the HUD
## Hook for life-sim needs (e.g. hunger makes aim shakier). 0 = steady.
var aim_shake := 0.0
var cash := START_CASH
var fullness := 70.0
var hands: FoodHands
## Nearest thing E would use, and its prompt (read by the HUD).
var interact_target: Node
var interact_text := ""
## Open shop menu (gets key presses first), or null.
var menu: Node
## Held still (trying clothes on in the store): no walking, jumping or
## shooting, and the gun is put away so you see the clothes.
var still := false:
	set(v):
		still = v
		if _guns:
			_show_held()
## The car you're driving, or null.
var vehicle: Car
var _transition := false         # walking to / from the car door
var _car_tween: Tween
var _boarding: Car                # walking round to this car's door (vehicle is still null)
var _board_passenger := false
var _board_path: Array[Vector3] = []   # car-space waypoints, the door last
var _board_stuck := 0.0
var _board_released := false     # move keys let go since E (so pressing them again cancels)
const CAR_DOOR_ANIM := 0.7       # length of "car_door" (tools/hero/build_hero.py)
const CAR_DOOR_GRAB := 0.3       # into it, the hand is on the handle and the door swings
const CAR_IN_TIME := 1.4         # length of "car_in"
## The bike you're on (or getting on / off), or null.
var bike: Bike
var _bike_path: Array[Vector3] = []   # bike-space waypoints to its left side
var _bike_walk := false               # walking round to it
var _rider: BikeRider
var _bike_clear: Bike                 # just got off it: still ignored until you step away

var _pivot: Node3D
var _spring: SpringArm3D
var _cam: Camera3D
var _body: Dictionary
var _reload_anim: ReloadAnim
var _visual: Node3D
var _anim: AnimationPlayer
var _muzzles := {}
var _guns := {}
var _cooldown := 0.0
var _bloom := 0.0
var _swap_left := 0.0
var _arms_up := 0.0              # seconds the arms stay raised after a hip shot
var _since_damage := 99.0       # seconds since you last got hurt or fired (combat)
var _shake := 0.0
var _flash := 0.0
var _recoil := 0.0
var _aim_point := Vector3.ZERO
var _spawn := Vector3.ZERO
var _fire_queued := 0.0          # a click waiting to fire (seconds left)
var _fire_held := false
var _web_mouse := false          # browser: left button comes from WebMouse instead
var _web_last := {}
var debug_events := {"left": 0, "right": 0}   # button presses Godot delivered
var _aim_held := false
var _aim_toggled := false
var _aim_untoggling := false
var _aim_press_time := 0

var crouching := false
var _shape: CollisionShape3D
var _coyote := 0.0
var _jump_buffer := 0.0
var _jumped := false             # in the air because of a jump (not a ledge)
var _was_on_floor := true
var _air_speed := 0.0            # fastest fall speed during this airtime
var _land_t := 0.0               # > 0 while the landing squat plays
var _land_hard := false          # big drop: slows you down for a moment
var _cam_h := 1.55
var _cam_in := 0.0               # 0 = outdoor framing, 1 = indoor framing
var _lean := Vector2.ZERO        # (pitch, roll) of the body from speed and turns
var _prev_heading := 0.0
var _walk_mode := false          # Z: walk instead of jog
var _pivoting := false
var _turn_t := -1.0              # >= 0 while turning on the spot (planted style)
var _turn_from := 0.0
var _turn_by := 0.0
var _turn_len := 0.65
var _turn_clip := ""
var _hit_dir := Vector3.FORWARD    # which way the last hit travelled (picks the death fall)
var _prev_speed := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD | Layers.ENEMY
	_spawn = global_position
	_web_mouse = WebMouse.setup()

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)
	_body = Humanoid.build(_visual, HERO_ATLAS, Humanoid.HERO_SCENE, true)
	Wardrobe.dress(_body)       # the clothes you bought (scripts/life/wardrobe.gd)
	_anim = _body.anim
	# on a bike: the whole body by IK, after the arm modifiers, before hit flinches
	_rider = BikeRider.new()
	_rider.influence = 0.0
	var sk: Skeleton3D = _body.skeleton
	sk.add_child(_rider)
	sk.move_child(_rider, (_body.flinch as Node).get_index())
	for id in ["pistol", "shotgun", "smg", "sniper", "medkit"]:
		var muzzle := Humanoid.add_gun(_body.hand_r, id)
		_muzzles[id] = muzzle
		_guns[id] = muzzle.get_parent()
	_mounts = GunMounts.build(_body)
	_holster = _body.holster
	_holster.grabbed.connect(_on_gun_grabbed)
	_holster.stowed.connect(_on_gun_stowed)
	_holster.done.connect(_step_swap)
	weapons = [_gun_slot(Weapons.PISTOL), _gun_slot(Weapons.SHOTGUN), {"data": {}},
		{"data": Weapons.MEDKIT, "count": Weapons.MEDKIT.start_count}, {"data": Weapons.FISTS}]
	_reload_anim = ReloadAnim.new()
	add_child(_reload_anim)
	_reload_anim.setup(self, _body)
	_reload_anim.loaded_magazine.connect(_on_magazine_in)
	_reload_anim.loaded_shell.connect(_on_shell_in)
	_reload_anim.finished.connect(func(): reload_left = 0.0)
	_reload_anim.struck.connect(_on_punch_lands)
	_reload_anim.used_item.connect(_on_medkit_used)
	_reload_anim.released.connect(_on_bottle_released)
	_reload_anim.suppressor_turned.connect(func():
		suppressed = not suppressed
		_apply_suppressor())
	_select(0, true)
	hands = FoodHands.new()
	add_child(hands)
	hands.setup(self, _visual, _body)
	hands.changed.connect(_on_hands_changed)
	hands.ate.connect(_on_ate)

	_pivot = Node3D.new()
	_pivot.position.y = 1.55
	add_child(_pivot)
	# Keep the camera rig independent of the body's rotation.
	_pivot.top_level = true

	_spring = SpringArm3D.new()
	_spring.spring_length = CAM_DISTANCE.x
	_spring.margin = 0.2
	_spring.collision_mask = Layers.WORLD
	_spring.rotation.x = deg_to_rad(-12)
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)

	_cam = Camera3D.new()
	_cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	_cam.fov = CAM_FOV.x
	_cam.far = OUTDOOR_FAR
	_spring.add_child(_cam)
	_cam.make_current()


func camera() -> Camera3D:
	return _cam


## The body's material (the clothes store swaps its atlas to try things on).
func body_material() -> ShaderMaterial:
	return _body.material


## The body dictionary from Humanoid.build (for Wardrobe.dress).
func body() -> Dictionary:
	return _body


## Which way he faces (yaw of the body), and turning him on the spot.
func facing() -> float:
	return _visual.rotation.y


func face(yaw: float) -> void:
	_visual.rotation.y = yaw


func weapon() -> Dictionary:
	return weapons[current]


func _gun_slot(data: Dictionary, mag := -1, reserve := -1) -> Dictionary:
	return {"data": data, "mag": data.mag_size if mag < 0 else mag, "reserve": data.start_reserve if reserve < 0 else reserve}


## True when the slot holds a gun (not fists, medkit or an empty gun slot).
func slot_is_gun(i: int) -> bool:
	return Weapons.is_gun(weapons[i].data)


## Slots the wheel and the number keys can pick right now.
func slot_usable(i: int) -> bool:
	return not weapons[i].data.is_empty()


## Weapon wheel / number keys / touch: switch to slot i if it holds something.
func select_slot(i: int) -> void:
	if dead or vehicle or bike or i < 0 or i >= weapons.size() or not slot_usable(i):
		return
	_select(i)


## Zoomed in through a scope far enough that the HUD shows the scope view.
func scoped() -> bool:
	return weapon().data.get("scope", false) and aim_t > 0.8 and not dead


func is_aiming() -> bool:
	return not dead and not still and vehicle == null and bike == null and not _transition and not hands.holding() and TouchControls.playing() and (_aim_held or _aim_toggled)


func _notification(what: int) -> void:
	# Coming back from the pause menu: forget buttons held when it opened.
	if what == NOTIFICATION_UNPAUSED:
		_aim_held = false
		_aim_toggled = false
		_fire_held = false
		_fire_queued = 0.0
		_web_last = {}   # the click on RESUME must not fire a shot


func _unhandled_input(event: InputEvent) -> void:
	if TouchControls.active and event is InputEventMouse:
		return                   # taps turned into clicks; touch has its own controls
	if menu and menu.menu_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The first click only grabs the mouse, so it never fires a shot.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		GameSettings.start_fullscreen()   # saved fullscreen choice: needs this click in a browser
		get_viewport().set_input_as_handled()
		return
	if vehicle or bike or _transition:
		_vehicle_input(event)
		return
	# Esc is handled by the pause menu (scripts/ui/pause_menu.gd).
	# Mouse buttons are read straight from the events (not polled once per
	# physics tick), so a quick click is never lost, even in slow browsers or
	# while the other button is held.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			debug_events.right += 1
		_on_aim_button(event.pressed)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			debug_events.left += 1
		if not _web_mouse:
			_fire_held = event.pressed
			if event.pressed:
				_fire_queued = FIRE_BUFFER
		return
	if dead:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F7:
		GameSettings.movement = posmod(GameSettings.movement + 1, 3)
		GameSettings.save()
		_turn_t = -1.0
		_hud_message("MOVEMENT: " + GameSettings.MOVE_STYLES[GameSettings.movement])
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := lerpf(MOUSE_SENSITIVITY, AIM_SENSITIVITY, aim_t) * GameSettings.mouse_sensitivity * _zoom_sens()
		var dy: float = -event.relative.y if GameSettings.invert_y else event.relative.y
		_pivot.rotate_y(-event.relative.x * sens)
		_spring.rotation.x = clamp(_spring.rotation.x - dy * sens, deg_to_rad(-70), deg_to_rad(40))
	elif WeaponWheel.open:
		pass                     # the wheel takes the mouse and number keys while it's up
	elif event.is_action_pressed("interact") and dragging:
		stop_drag()
	elif event.is_action_pressed("interact"):
		if interact_target and is_instance_valid(interact_target):
			interact_target.interact(self)
	elif event.is_action_pressed("drop_item"):
		if hands.holding():
			hands.drop()
		elif weapon().data.get("id", "") == "fists":
			throw_bottle()
		else:
			drop_gun()
	elif hands.holding():
		pass                     # gun is put away while your hand is full
	elif event.is_action_pressed("reload"):
		_start_reload()
	elif event.is_action_pressed("suppressor"):
		toggle_suppressor()
	elif event.is_action_pressed("weapon_1"):
		select_slot(0)
	elif event.is_action_pressed("weapon_2"):
		select_slot(1)
	elif event.is_action_pressed("weapon_3"):
		select_slot(2)
	elif event.is_action_pressed("weapon_4"):
		select_slot(3)
	elif event.is_action_pressed("weapon_5"):
		select_slot(4)
	elif event.is_action_pressed("weapon_next"):
		_cycle(1)
	elif event.is_action_pressed("weapon_prev"):
		_cycle(-1)


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if _bike_clear and bike != _bike_clear:
		if not is_instance_valid(_bike_clear):
			_bike_clear = null
		elif _bike_clear.to_local(global_position).length() > 1.4:
			remove_collision_exception_with(_bike_clear)
			_bike_clear = null
	if vehicle or bike or _transition:
		_vehicle_tick(delta)
		return
	_pre_move(delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif not dead and not still and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	_poll_web_mouse()
	var aiming := is_aiming()
	aim_t = move_toward(aim_t, 1.0 if aiming else 0.0, delta * 6.0)

	var input := Vector2.ZERO if dead or still else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (_pivot.global_transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized()
	var running := Input.is_action_pressed("run") and not aiming and not crouching
	if Input.is_action_just_pressed("walk_toggle"):
		_walk_mode = not _walk_mode
	# pace: Shift sprints; otherwise jog, or walk when toggled or when the
	# stick is only pushed part way
	var pace := JOG_SPEED
	if _walk_mode or (input.length() > 0.0 and input.length() < 0.6):
		pace = WALK_SPEED
	# Agility makes the sprint a little quicker (up to +8%).
	var speed := AIM_SPEED if aiming else (RUN_SPEED * Stats.mult("agility", 0.08) if running else pace)
	if crouching:
		speed = minf(speed, CROUCH_SPEED)
	if dragging:
		speed = DRAG_SPEED
	if _land_hard and _land_t > 0.2:
		speed *= 0.4                 # a heavy landing costs a moment

	var combat_facing := aim_t > 0.05 or _arms_up > 0.0
	var flat := Vector3(velocity.x, 0, velocity.z)
	if not is_on_floor() or combat_facing or dead:
		_turn_t = -1.0
	if is_on_floor() and not combat_facing and not dead:
		match GameSettings.movement:
			Style.RESPONSIVE:
				flat = _move_responsive(flat, dir, speed, running, delta)
			Style.PLANTED:
				flat = _move_planted(flat, dir, speed, running, delta)
			_:
				flat = _move_fluid(flat, dir, speed, running, delta)
	else:
		# airborne, or aiming: move straight toward the input (strafing footwork)
		var target := dir * speed
		var accel := DECEL
		if not is_on_floor():
			accel = AIR_ACCEL
		elif dir != Vector3.ZERO:
			accel = ACCEL_JOG
			if flat.dot(target) < 0.0:
				accel = DECEL * 1.5
		flat = flat.move_toward(target, accel * delta)
		if dir != Vector3.ZERO and not combat_facing:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 6.0 * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if combat_facing and not dead:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, _pivot.rotation.y, 18.0 * delta)

	var was_at := global_position
	move_and_slide()
	_unstuck_tick(delta, dir * speed, global_position - was_at)
	_drag_tick(delta)
	_post_move(delta)
	_track_moves(global_position - was_at, running)
	_update_camera(delta)
	_update_aim_point()
	_update_arms(delta)

	_find_interactable()
	if hands.holding():
		# Holding food: the fire button eats it (right mouse / G drops it).
		if not dead and _fire_queued > 0.0 and TouchControls.playing():
			hands.eat()
		_fire_queued = 0.0
	elif not dead and not still and TouchControls.playing():
		var w: Dictionary = weapon().data
		if WeaponWheel.open:
			_fire_queued = 0.0
		elif _fire_queued > 0.0 or (w.automatic and _fire_held):
			if _try_fire():
				_fire_queued = 0.0

	_update_animation()
	_footsteps()
	Humanoid.set_flash(_body, Color(1, 0.2, 0.2, _flash))


func _tick_timers(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_fire_queued = maxf(_fire_queued - delta, 0.0)
	_swap_left = maxf(_swap_left - delta, 0.0)
	_tick_swap()
	_arms_up = maxf(_arms_up - delta, 0.0)
	_shake = maxf(_shake - delta * 3.0, 0.0)
	_flash = maxf(_flash - delta * 4.0, 0.0)
	_since_damage += delta
	var w: Dictionary = weapon().data
	_bloom = move_toward(_bloom, 0.0, delta * 6.0)
	var move_pen := clampf(Vector2(velocity.x, velocity.z).length() / RUN_SPEED, 0.0, 1.0) * 2.0 * (1.0 - aim_t * 0.7)
	var air_pen := 0.0 if is_on_floor() else 3.0
	spread_deg = lerpf(w.spread_hip, w.spread_aim, aim_t) + _bloom + move_pen + air_pen + aim_shake
	spread_deg *= 1.0 - 0.25 * Stats.frac("shooting")     # a trained hand is steadier
	Stats.tick(delta)

	reload_left = _reload_anim.time_left if _reload_anim.active else 0.0

	_tick_needs(delta)

	# Health only comes back out of combat: no damage taken, no shots fired,
	# and no enemy currently fighting you.
	if not dead and _since_damage > REGEN_DELAY and health < MAX_HEALTH and not _enemies_engaged():
		health = minf(health + REGEN_RATE * delta, MAX_HEALTH)


func _enemies_engaged() -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_method("is_engaging") and e.is_engaging():
			return true
	return false


## Peek and lean (police tools): aiming while crouched behind cover with an
## edge beside you, you lean out past it (the camera too) to look and shoot
## without stepping out. Which side: the one that's clear.
const LEAN_CAM := 0.3             # m the camera moves out
const LEAN_SHIFT := 0.25          # m the body slides out past the edge
const LEAN_ROLL := 0.38           # rad the trunk tips over
var _peek := 0.0                  # -1 left .. 1 right


func _update_lean(delta: float) -> void:
	var want := 0.0
	var right := Vector3.ZERO
	if crouching and aim_t > 0.5 and vehicle == null and not dead and not dragging:
		var fwd := -_pivot.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		right = fwd.cross(Vector3.UP)
		var space := get_world_3d().direct_space_state
		var at := global_position + Vector3(0, 0.95, 0)
		var blocked := func(off: float) -> bool:
			var from: Vector3 = at + right * off
			var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 1.0, Layers.WORLD, [get_rid()])
			return not space.intersect_ray(q).is_empty()
		if blocked.call(0.0):
			if not blocked.call(0.65):
				want = 1.0
			elif not blocked.call(-0.65):
				want = -1.0
	_peek = move_toward(_peek, want, delta * 3.5)
	if right == Vector3.ZERO:
		right = (-_pivot.global_basis.z).cross(Vector3.UP).normalized()
	_visual.position = right * (_peek * LEAN_SHIFT)
	if not _reload_anim.active:
		(_body.flinch as HitFlinch).drive.z = -_peek * LEAN_ROLL


func _update_camera(delta: float) -> void:
	_cam_h = lerpf(_cam_h, CAM_HEIGHT.y if crouching else CAM_HEIGHT.x, minf(1.0, delta * 10.0))
	_pivot.global_position = global_position + Vector3(0, _cam_h, 0)
	_cam_in = move_toward(_cam_in, 1.0 if Footsteps.indoors(global_position) else 0.0, delta / CAM_INDOOR_EASE)
	# Indoors the walls hide the city: stop drawing it past the fog and drop
	# the sun/moon shadow pass (it re-draws every roof around). About a third
	# of the draw calls in Bar Gaivota.
	var inside := _cam_in > 0.5 and vehicle == null
	_cam.far = INDOOR_FAR if inside else OUTDOOR_FAR
	DayNight.indoors = inside
	var n := _cam_in * _cam_in * (3.0 - 2.0 * _cam_in)
	var far := lerpf(CAM_DISTANCE.x, CAM_INDOOR_DISTANCE, n)
	var side := lerpf(CAM_SHOULDER.x, CAM_INDOOR_SHOULDER, n)
	var e := aim_t * aim_t * (3.0 - 2.0 * aim_t)  # smoothstep
	var w: Dictionary = weapon().data
	_spring.spring_length = lerpf(far, w.get("aim_distance", CAM_DISTANCE.y), e)
	_spring.position.x = lerpf(side, w.get("aim_shoulder", CAM_SHOULDER.y), e)
	_update_lean(delta)
	_spring.position.x += _peek * LEAN_CAM
	_cam.fov = lerpf(CAM_FOV.x, w.get("aim_fov", CAM_FOV.y), e)
	# Looking down a scope: the camera goes to the eye, so hide the body
	# (the HUD draws the scope ring instead).
	if vehicle == null:
		_visual.visible = not scoped()
	# Recoil kicked the view up when firing; most of it settles back.
	if _recoil > 0.0:
		var step := minf(_recoil, delta * 0.35)
		_spring.rotation.x -= step
		_recoil -= step
	var shake := _shake * _shake * 0.05
	var sway := Vector2.ZERO
	if aim_shake > 0.0:
		var t := Time.get_ticks_msec() / 1000.0
		sway = Vector2(sin(t * 1.3), sin(t * 2.1)) * aim_shake * 0.004
	_cam.h_offset = randf_range(-shake, shake) + sway.x
	_cam.v_offset = randf_range(-shake, shake) + sway.y


func _update_aim_point() -> void:
	var from := _cam.global_position
	var fwd := -_cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 100.0, Layers.WORLD | Layers.ENEMY, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	_aim_point = hit.position if hit else from + fwd * 100.0


## Slower turning while zoomed in through a scope.
func _zoom_sens() -> float:
	return lerpf(1.0, weapon().data.get("aim_fov", CAM_FOV.y) / CAM_FOV.y, aim_t)


func _update_arms(delta: float) -> void:
	var gun_up := (aim_t > 0.3 or _arms_up > 0.0) and slot_is_gun(current)
	var target := 1.0 if gun_up and not dead and not _swap_busy() and reload_left <= 0.0 else 0.0
	var arms: AimArms = _body.arms
	arms.influence = move_toward(arms.influence, target, delta * 8.0)
	var chest := global_position + Vector3(0, 1.35, 0)
	arms.aim_dir = (_aim_point - chest).normalized()
	_update_carry(delta)


## Animations the gun carry pose sits on top of (not the car ones, where
## the hands are on the door or the wheel).
const CARRY_ANIMS := ["idle", "walk", "jog", "run", "walk_armed", "jog_armed", "run_armed", "crouch_idle", "crouch_walk", "jump", "fall", "land"]


## True while a gun is out in the hand (it is carried, not swung).
func _carrying() -> bool:
	return not dead and not still and vehicle == null and bike == null and slot_is_gun(current) and _hand == current and not hands.holding() \
		and CarryArms.carries(weapon().data.get("id", ""))


## Holds the gun in a carry pose over the walk / run / idle animations.
func _update_carry(delta: float) -> void:
	var carry: CarryArms = _body.carry
	var on := _carrying() and _anim.current_animation in CARRY_ANIMS
	carry.influence = move_toward(carry.influence, 1.0 if on else 0.0, delta * 6.0)
	if not on and carry.influence <= 0.0:
		return
	carry.kind = weapon().data.get("id", "")
	var alen := _anim.current_animation_length
	carry.phase = TAU * _anim.current_animation_position / alen if alen > 0.0 else 0.0
	var gait := _anim.current_animation.begins_with("run") or _anim.current_animation.begins_with("walk") or _anim.current_animation.begins_with("jog")
	var ground := Vector2(velocity.x, velocity.z).length()
	carry.stride = clampf(ground / RUN_SPEED, 0.0, 1.0) if gait else 0.0


## A footstep each time a foot lands. Every walking clip lands the left foot
## at time 0 and the right half way through, so the steps follow the stride.
var _step_phase := -1.0
var _step_ms := 0


func _footsteps() -> void:
	var clip := _anim.current_animation
	var alen := _anim.current_animation_length
	if dead or not is_on_floor() or not (clip in Humanoid.LOCO_CLIPS) or alen <= 0.0:
		_step_phase = -1.0
		return
	var ph := fposmod(_anim.current_animation_position / alen * 2.0, 1.0)
	# (a clip change can jump the phase: never two steps closer than 0.18 s)
	if _step_phase >= 0.0 and ph < _step_phase and Time.get_ticks_msec() - _step_ms > 180:
		_step_ms = Time.get_ticks_msec()
		Footsteps.step(self, global_position, Vector2(velocity.x, velocity.z).length(), crouching)
	_step_phase = ph


## Spent brass hits the ground a moment after the shot (shotguns are pumped
## out by hand, so their shells drop with the pump).
func _drop_casing(id: String) -> void:
	if id == "shotgun" or id == "fists" or id == "medkit":
		return
	var at := global_position + _visual.global_basis.x * -0.4
	get_tree().create_timer(randf_range(0.3, 0.45), false).timeout.connect(func():
		if is_inside_tree():
			Sfx.play(self, "casing", at, -16.0, 0.1))


## Walk / run with the gun-carry variant while a gun is out.
func _gait_anim(gait: String) -> String:
	return gait + "_armed" if _carrying() else gait


func _select(index: int, instant := false) -> void:
	if index == current and not instant:
		return
	current = index
	if slot_is_gun(index):
		_last_gun = index
	_cancel_reload()
	if instant or not _can_animate_swap():
		_snap_hand()
		return
	if not _holster.busy():
		_step_swap()


## What should end up in the right hand for a slot: the gun or the medkit
## (fists: nothing).
func _hand_for(slot: int) -> int:
	if slot < 0 or slot >= weapons.size():
		return -1
	return slot if slot_is_gun(slot) or weapons[slot].data.get("id", "") == "medkit" else -1


## True while a gun is still on its way out of (or back into) its holster:
## no shooting, aiming or reloading until it's in the hand.
func _swap_busy() -> bool:
	return _swap_left > 0.0 or _holster.busy() or _hand != _hand_for(current)


## Draw / holster only plays on foot with the arms free (walking to a car
## door or a bike is fine; climbing in, riding, eating are not).
func _can_animate_swap() -> bool:
	return not dead and not still and vehicle == null and (bike == null or _bike_walk) \
		and not hands.holding() and (_anim.current_animation in SWAP_ANIMS or _anim.current_animation.begins_with("strafe"))


const SWAP_ANIMS := ["idle", "walk", "jog", "run", "walk_armed", "jog_armed", "run_armed", "crouch_idle", "crouch_walk", "jump", "fall", "land", "walk_slow"]


## Each frame: keep stepping towards the slot you picked, or snap there
## when the arms are needed for something else.
func _tick_swap() -> void:
	if _holster.busy():
		if not _can_animate_swap():
			_holster.stop()
			_snap_hand()
		return
	if _hand != _hand_for(current):
		if _can_animate_swap():
			_step_swap()
		else:
			_snap_hand()


## The next move towards the picked slot: put away what's in the hand
## (a gun goes back on its mount, the medkit back in the pocket), then
## draw the new gun (the medkit just comes out).
func _step_swap() -> void:
	var want := _hand_for(current)
	if _hand == want:
		_show_held()
		return
	if _hand >= 0 and slot_is_gun(_hand) and GunMounts.SLOT_MOUNT.has(_hand):
		_holster.play(GunMounts.SLOT_MOUNT[_hand], weapons[_hand].data.id, false)
		_swap_sound(-6.0)
		return
	_hand = -1                         # medkit away (or the gun is gone)
	if want >= 0 and slot_is_gun(want) and GunMounts.SLOT_MOUNT.has(want):
		_holster.play(GunMounts.SLOT_MOUNT[want], weapons[want].data.id, true)
	else:
		_hand = want
		_swap_left = 0.25
		Sfx.play(self, "swap", null, -6.0)
	_show_held()


func _on_gun_grabbed() -> void:
	_hand = current if slot_is_gun(current) else _hand
	_show_held()
	_swap_sound(-3.0)


func _on_gun_stowed() -> void:
	_hand = -1
	_show_held()


func _swap_sound(db: float) -> void:
	Sfx.play(self, "swap", null, db)


## Straight to the end state (no animation).
func _snap_hand() -> void:
	if _holster and _holster.busy():
		_holster.stop()
	_hand = _hand_for(current)
	_show_held()


## Shows the model in the right hand and the guns riding on the body:
## the holstered pistol, the slung long guns, the holster and the slings.
## While the hand holds food the gun goes back on the body; trying clothes
## on hides the lot; sitting in a car hides the back (the seat's there).
func _show_held() -> void:
	var food := hands != null and hands.holding()
	var in_hand := -1 if food or still else _hand
	var hid: String = weapons[in_hand].data.get("id", "") if in_hand >= 0 else ""
	for gid in _guns:
		_guns[gid].visible = gid == hid
	for slot in GunMounts.SLOT_MOUNT:
		var m: Dictionary = _mounts[GunMounts.SLOT_MOUNT[slot]]
		var gid: String = weapons[slot].data.get("id", "") if slot_is_gun(slot) else ""
		var back: bool = slot != Weapons.SLOT_HANDGUN
		var shown := gid != "" and not still and not (back and vehicle != null)
		for id in m.guns:
			(m.guns[id] as Node3D).visible = shown and id == gid and slot != in_hand
		for g in m.gear:
			(g as Node3D).visible = shown


## Mouse wheel: next / previous slot that holds something.
func _cycle(step: int) -> void:
	var i := current
	for n in weapons.size():
		i = posmod(i + step, weapons.size())
		if slot_usable(i):
			select_slot(i)
			return


func _start_reload() -> void:
	if not slot_is_gun(current):
		return
	var slot := weapon()
	if dead or _reload_anim.active or _swap_busy() or slot.mag >= slot.data.mag_size or slot.reserve <= 0:
		return
	var gun: Node3D = _guns[slot.data.id]
	if slot.data.reload == "shell":
		_reload_anim.start(slot.data.id, gun, mini(slot.data.mag_size - slot.mag, slot.reserve))
	else:
		_reload_anim.start(slot.data.id, gun)
	reload_total = _reload_anim.total
	reload_left = reload_total


## G with empty hands: lob an empty bottle where you're looking, to pull a
## guard over to the smash (police tools: distraction). Always a bottle in
## the jacket (guess: no stock to keep).
const THROW_RANGE := 20.0
const THROW_COOLDOWN := 2.0

func throw_bottle() -> void:
	if dead or vehicle != null or _cooldown > 0.0 or _swap_busy() or _reload_anim.active or still:
		return
	_cooldown = THROW_COOLDOWN
	_visual.rotation.y = _pivot.rotation.y
	_update_aim_point()
	_reload_anim.start("throw", null)


func _on_bottle_released() -> void:
	var hand: Node3D = _body.hand_r
	var from := hand.global_position + Vector3(0, 0.05, 0)
	var to := _aim_point
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	if flat.length() > THROW_RANGE:
		to = from + flat.normalized() * THROW_RANGE + Vector3(0, to.y - from.y, 0)
		flat = Vector3(to.x - from.x, 0, to.z - from.z)
	var t := clampf(flat.length() / 11.0, 0.3, 1.5)          # flight time
	var g := Vector3(0, -ProjectSettings.get_setting("physics/3d/default_gravity", 9.8), 0)
	var v := (to - from - 0.5 * g * t * t) / t
	ThrownBottle.throw(self, from, v)
	Stats.count("throws")


func start_drag(body: Node3D) -> void:
	if dragging or dead or vehicle != null or _reload_anim.active or _swap_busy():
		return
	dragging = body
	body.set("dragged", true)
	body.set_physics_process(false)
	if body is PhysicsBody3D:
		add_collision_exception_with(body)
		(body as PhysicsBody3D).add_collision_exception_with(self)
	var grab: Vector3 = body.grab_point()
	_drag_off = body.to_local(grab)
	_drag_off.y = 0.0
	_drag_slot = current if current != Weapons.SLOT_FISTS else -1
	_select(Weapons.SLOT_FISTS, true)
	if crouching:
		_set_crouch(false)
	_cancel_reload()
	Sfx.play(self, "body_drag", null, -8.0)
	_drag_sound = 1.2


func stop_drag() -> void:
	if dragging == null:
		return
	var body := dragging
	dragging = null
	if is_instance_valid(body):
		body.set("dragged", false)
		if body is PhysicsBody3D:
			remove_collision_exception_with(body)
			(body as PhysicsBody3D).remove_collision_exception_with(self)
	_anim.speed_scale = 1.0
	_anim.play("idle", 0.3)
	if _drag_slot >= 0 and slot_usable(_drag_slot):
		select_slot(_drag_slot)
	_drag_slot = -1


## Keeps him at your hands: his collar just in front of you, his body
## trailing away, sliding along the floor.
func _drag_tick(delta: float) -> void:
	if dragging == null:
		return
	if not is_instance_valid(dragging) or dead or vehicle != null:
		stop_drag()
		return
	var body := dragging
	var hold := global_position - _visual.global_basis.z * 0.62
	# face him: turn toward his body while you walk backwards
	var to := body.global_position - global_position
	to.y = 0.0
	if to.length() > 0.2:
		_visual.rotation.y = atan2(-to.x, -to.z)
	var away := hold - global_position
	away.y = 0.0
	away = away.normalized()                     # from you to him
	var yaw := atan2(-away.x, -away.z) - atan2(_drag_off.x, _drag_off.z)
	body.rotation.y = lerp_angle(body.rotation.y, yaw, minf(1.0, delta * 3.0))
	var off := _drag_off.rotated(Vector3.UP, body.rotation.y)
	body.global_position = Vector3(hold.x - off.x, global_position.y, hold.z - off.z)
	var moving := Vector2(velocity.x, velocity.z).length() > 0.1
	_drag_sound -= delta
	if moving and _drag_sound <= 0.0:
		Sfx.play(self, "body_drag", body.global_position, -8.0)
		_drag_sound = 1.7


## V: screw the suppressor on or off the pistol in your hand.
func toggle_suppressor() -> void:
	if not has_suppressor:
		_hud_message("NO SUPPRESSOR - THE POLICE POST HAS ONE")
		return
	if dead or vehicle != null or _reload_anim.active or _swap_busy() or weapon().data.get("id", "") != "pistol" or _hand != current:
		return
	_reload_anim.start("suppressor_off" if suppressed else "suppressor_on", _guns["pistol"])
	reload_total = _reload_anim.total
	reload_left = reload_total


## Shows the suppressor on the pistol in hand and on its holster copy.
func _apply_suppressor() -> void:
	Humanoid.set_suppressor(_guns["pistol"], suppressed)
	for mount in _mounts:
		var g: Node3D = _mounts[mount].guns.get("pistol")
		if g:
			Humanoid.set_suppressor(g, suppressed)


func _cancel_reload() -> void:
	if _reload_anim:
		_reload_anim.cancel()
	reload_left = 0.0


## Pistol / SMG: the fresh magazine is in.
func _on_magazine_in() -> void:
	if not slot_is_gun(current):
		return
	var slot := weapon()
	var take := mini(slot.data.mag_size - slot.mag, slot.reserve)
	slot.mag += take
	slot.reserve -= take


## Shotgun / rifle: one more round in.
func _on_shell_in() -> void:
	if not slot_is_gun(current):
		return
	var slot := weapon()
	if slot.reserve > 0 and slot.mag < slot.data.mag_size:
		slot.mag += 1
		slot.reserve -= 1


func _poll_web_mouse() -> void:
	if not _web_mouse or TouchControls.active:
		return
	var st := WebMouse.poll()
	if st.is_empty():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or _web_last.is_empty():
		# Clicks made to grab the mouse must not fire.
		_web_last = st
		_fire_held = false
		return
	# Only the left button comes from the page: it is the one that goes
	# missing while right mouse is held. Right mouse still uses Godot events.
	_fire_held = (st.buttons & 1) != 0
	if st.left_presses > _web_last.left_presses:
		_fire_queued = FIRE_BUFFER
	_web_last = st


func debug_text() -> String:
	var t := "WEB HOOK %s  GODOT CLICKS L%d R%d" % ["ON" if _web_mouse else "OFF", debug_events.left, debug_events.right]
	if _web_mouse and not _web_last.is_empty():
		t += "  PAGE CLICKS L%d R%d HELD %d" % [_web_last.left_presses, _web_last.right_presses, _web_last.buttons]
	t += "  AIM %s  MAG %d" % ["ON" if is_aiming() else "OFF", weapon().get("mag", 0)]
	return t


# --- touch screen (scripts/ui/touch_controls.gd) -------------------------------------
const TOUCH_LOOK := 0.0075       # radians per HUD pixel swiped (guess)
const TOUCH_AIM_LOOK := 0.0045


func touch_look(rel: Vector2) -> void:
	if dead or _transition:
		return
	if GameSettings.invert_y:
		rel.y = -rel.y
	if vehicle:
		vehicle.look(rel, TOUCH_LOOK * GameSettings.mouse_sensitivity)
		return
	if bike and bike.camera():
		bike.look(rel, TOUCH_LOOK * GameSettings.mouse_sensitivity)
		return
	var sens := lerpf(TOUCH_LOOK, TOUCH_AIM_LOOK, aim_t) * GameSettings.mouse_sensitivity * _zoom_sens()
	_pivot.rotate_y(-rel.x * sens)
	_spring.rotation.x = clamp(_spring.rotation.x - rel.y * sens, deg_to_rad(-70), deg_to_rad(40))


func touch_fire(pressed: bool) -> void:
	_fire_held = pressed
	if pressed:
		_fire_queued = FIRE_BUFFER


## Same as the right mouse button: hold to aim, tap to toggle.
func touch_aim(pressed: bool) -> void:
	_on_aim_button(pressed)


## Hold right mouse to aim, or tap it to toggle aim on and off (handy on
## trackpads, where holding one button while clicking another is awkward).
func _on_aim_button(pressed: bool) -> void:
	if hands.holding() and not dead:
		# Holding food: the aim button drops it instead.
		if pressed:
			hands.drop()
		_aim_held = false
		_aim_untoggling = pressed
		return
	print("AIMBTN ", pressed, " t=", Time.get_ticks_msec(), " toggled=", _aim_toggled)
	if pressed:
		_aim_held = true
		_aim_press_time = Time.get_ticks_msec()
		if _aim_toggled:
			_aim_toggled = false
			_aim_untoggling = true
	else:
		_aim_held = false
		var tap := Time.get_ticks_msec() - _aim_press_time < AIM_TAP_MS
		if tap and not _aim_untoggling:
			_aim_toggled = true
		_aim_untoggling = false


## Returns true when the click was used (fired, or clicked empty).
func _try_fire() -> bool:
	if dragging:
		return false
	match weapon().data.id:
		"fists":
			return _punch()
		"medkit":
			return _use_medkit()
	# Shells / rifle rounds load one at a time: shooting stops the reload early.
	if reload_left > 0.0 and weapon().data.reload == "shell" and weapon().mag > 0:
		_cancel_reload()
		_cooldown = maxf(_cooldown, 0.1)
	if _cooldown > 0.0 or _swap_busy() or reload_left > 0.0:
		return false
	var slot := weapon()
	var w: Dictionary = slot.data
	if slot.mag <= 0:
		Sfx.play(self, "dry_fire")
		_cooldown = 0.25
		_start_reload()
		return true
	slot.mag -= 1
	_since_damage = 0.0
	_cooldown = w.cooldown
	_arms_up = 0.9
	# Snap the body round so the first hip shot still leaves from the gun side.
	_visual.rotation.y = _pivot.rotation.y

	var space := get_world_3d().direct_space_state
	var origin := _cam.global_position
	var basis := _cam.global_basis
	var muzzle: Vector3 = _muzzles[w.id].global_position
	var quiet: bool = suppressed and w.id == "pistol"
	var any_hit := false
	var killed := false
	var headshot := false
	for i in w.pellets:
		var dir := _cone(basis, spread_deg)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * w.range, Layers.WORLD | Layers.ENEMY, [get_rid()])
		var hit := space.intersect_ray(q)
		var end: Vector3 = hit.position if hit else origin + dir * w.range
		if i < 3:
			Fx.tracer(self, muzzle, end)
		if not hit:
			continue
		var target: Object = hit.collider
		if target.has_method("apply_damage"):
			var result: Dictionary = target.apply_damage(w.damage * (SUPPRESSED_DAMAGE if quiet else 1.0), {
				"position": hit.position, "normal": hit.normal, "direction": dir, "source": self,
			})
			if result.get("hit", false):
				any_hit = true
				killed = killed or result.get("killed", false)
				headshot = headshot or result.get("headshot", false)
		else:
			Fx.impact(self, hit.position, hit.normal, "dust")

	if quiet:
		Sfx.play(self, "pistol_suppressed", muzzle, -6.0)    # a cough and the slide, no flash
	else:
		Fx.muzzle_flash(self, muzzle, (_aim_point - muzzle).normalized(), w.id == "shotgun" or w.id == "sniper")
		Sfx.gun(self, w.sound, global_position + Vector3(0, 1.4, 0), -2.0)
	_drop_casing(w.id)
	if w.id == "sniper" and slot.mag > 0:
		get_tree().create_timer(0.45, false).timeout.connect(func(): Sfx.play(self, "bolt", null, -4.0))
	var kick: float = w.recoil * (1.0 - 0.25 * Stats.frac("shooting"))
	_spring.rotation.x = minf(_spring.rotation.x + kick, deg_to_rad(40))
	(_body.arms as AimArms).kick += clampf(w.recoil * 18.0, 0.4, 1.6)   # shoulders soak up the shot
	_recoil += w.recoil * 0.7
	_shake = maxf(_shake, 0.5 if w.id == "shotgun" or w.id == "sniper" else (0.12 if w.automatic else 0.25))
	_bloom += w.bloom
	last_shot_quiet = quiet
	weapon_fired.emit()
	Stats.count("shots")
	if any_hit:
		Stats.count("hits")
		Stats.gain("shooting", Stats.GAIN.hit + (Stats.GAIN.headshot if headshot else 0.0) + (Stats.GAIN.kill if killed else 0.0))
		if headshot:
			Stats.count("headshots")
		hit_confirmed.emit(killed, headshot)
		Sfx.play(self, "kill" if killed else ("headshot" if headshot else "hit"), null, -4.0, 0.0)
	if slot.mag == 0:
		_start_reload()
	return true


# --- fists, medkit ---------------------------------------------------------------------
## Fists: throw a punch toward where the camera looks; the hit lands when
## the arm is fully out (ReloadAnim "punch" -> _on_punch_lands).
func _punch() -> bool:
	if _cooldown > 0.0 or _swap_busy() or _reload_anim.active:
		return false
	_cooldown = weapon().data.cooldown
	_since_damage = 0.0
	_visual.rotation.y = _pivot.rotation.y
	_reload_anim.start("punch", null)
	Sfx.play(self, "whiff", null, -8.0)
	return true


func _on_punch_lands() -> void:
	var w: Dictionary = Weapons.FISTS
	var fwd := -_pivot.global_basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var best: Node3D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("dead"):
			continue
		var to: Vector3 = (e as Node3D).global_position - global_position
		to.y = 0
		var d := to.length()
		if d > w.reach or d < 0.01:
			continue
		if fwd.dot(to / d) < 0.5:      # within about 60 degrees of straight ahead
			continue
		if d < best_d:
			best_d = d
			best = e
	if best == null:
		return
	var chest := best.global_position + Vector3(0, 1.3, 0)
	var result: Dictionary = best.apply_damage(w.damage * Stats.mult("strength", 0.5), {
		"position": chest, "normal": -fwd, "direction": fwd, "source": self,
	})
	if result.get("hit", false):
		_shake = maxf(_shake, 0.3)
		Sfx.play(self, "punch", null, -2.0)
		Stats.count("punches")
		Stats.gain("strength", Stats.GAIN.punch + (Stats.GAIN.kill if result.get("killed", false) else 0.0))
		hit_confirmed.emit(result.get("killed", false), false)
		if result.get("killed", false):
			Sfx.play(self, "kill", null, -4.0, 0.0)


## Medkit: patch up over a second and a half. Not at full health, not
## without kits.
func _use_medkit() -> bool:
	var slot := weapon()
	if _cooldown > 0.0 or _swap_busy() or _reload_anim.active:
		return false
	_cooldown = slot.data.cooldown
	if slot.count <= 0:
		Sfx.play(self, "click")
		_hud_message("NO MEDKITS")
		return true
	if health >= MAX_HEALTH:
		_hud_message("HEALTH IS FULL")
		return true
	_reload_anim.start("heal", _guns["medkit"])
	return true


func _on_medkit_used() -> void:
	var slot := weapon()
	if slot.data.get("id") != "medkit" or slot.count <= 0:
		return
	slot.count -= 1
	heal(slot.data.heal)
	picked_up.emit("medkit")


# --- guns on the ground --------------------------------------------------------------
func _first_gun() -> int:
	for i in Weapons.GUN_SLOTS:
		if slot_is_gun(i):
			return i
	return Weapons.SLOT_FISTS


## The gun slot already holding this kind of gun, or -1.
func gun_slot_of(id: String) -> int:
	for i in Weapons.GUN_SLOTS:
		if weapons[i].data.get("id", "") == id:
			return i
	return -1


## Where a gun of this kind would go: a free slot it fits (-1 if none).
func free_slot_for(id: String) -> int:
	for i in Weapons.slots_for(id):
		if not slot_is_gun(i):
			return i
	return -1


## G with empty hands: put the gun you're holding down on the street.
func drop_gun() -> void:
	if dead or not slot_is_gun(current) or _reload_anim.active or _hand != current:
		return
	var slot := weapon()
	WeaponPickup.spawn(self, slot.data.id, slot.mag, slot.reserve, _drop_spot())
	weapons[current] = {"data": {}}
	_hand = -1
	Sfx.play(self, "drop")
	_select(_first_gun() if _first_gun() != current else Weapons.SLOT_FISTS)
	_show_held()


## Takes a gun out of a slot (into a car trunk) and switches to what's left.
func stow_gun(slot: int) -> void:
	if not slot_is_gun(slot):
		return
	if slot == current:
		_cancel_reload()
	weapons[slot] = {"data": {}}
	if _hand == slot:
		_hand = -1
	if slot == current:
		_select(_first_gun() if _first_gun() != current else Weapons.SLOT_FISTS)
	_show_held()


## Puts a gun (out of a car trunk) in a gun slot. With empty hands you
## keep it in your hand; holding another gun, it goes on its holster / sling.
func give_gun(slot: int, id: String, mag: int, reserve: int) -> void:
	weapons[slot] = _gun_slot(Weapons.BY_ID[id], mag, reserve)
	picked_up.emit(id)
	_took_gun(slot)


## E on a gun lying on the ground. Same gun as one you carry: take its
## ammo. A free slot it fits (pistol: the hip; anything bigger: the back):
## it goes there. Its slots all full: it replaces the gun of that kind in
## your hand (or the last one you held), which drops where you stand.
func take_weapon(p: WeaponPickup) -> void:
	if dead:
		return
	var have := gun_slot_of(p.gun_id)
	if have >= 0:
		absorb_ammo(p, true)
		return
	var fits := Weapons.slots_for(p.gun_id)
	var target := free_slot_for(p.gun_id)
	if target < 0:
		if current in fits:
			target = current
		elif _last_gun in fits:
			target = _last_gun
		else:
			target = fits[0]
		var old := weapons[target]
		WeaponPickup.spawn(self, old.data.id, old.mag, old.reserve, _drop_spot())
		if _hand == target:
			_hand = -1
	var data: Dictionary = Weapons.BY_ID[p.gun_id]
	weapons[target] = _gun_slot(data, p.mag, p.reserve)
	p.queue_free()
	Sfx.play(self, "pickup")
	picked_up.emit(p.gun_id)
	_took_gun(target)


## A gun just went in `slot` by hand (off the street, out of a trunk): if
## the hand is free (or held the gun it replaced) it stays in the hand;
## otherwise it goes straight on its holster / sling and you keep what
## you're holding.
func _took_gun(slot: int) -> void:
	if _hand < 0 or _hand == slot or not slot_is_gun(_hand):
		if _hand >= 0 and not slot_is_gun(_hand):
			_hand = -1                 # medkit back in the pocket
		_holster.stop()
		current = slot
		_last_gun = slot
		_hand = slot
		_cancel_reload()
		_show_held()
	else:
		_show_held()                   # straight onto its holster / sling


## Walking over (or E on) a gun you already carry empties its rounds into
## your reserve. The gun itself stays on the ground. Returns true if any
## ammo was taken.
func absorb_ammo(p: WeaponPickup, from_button := false) -> bool:
	var i := gun_slot_of(p.gun_id)
	if i < 0 or dead:
		return false
	var slot := weapons[i]
	var room: int = slot.data.max_reserve - slot.reserve
	var take := mini(room, p.mag + p.reserve)
	if take <= 0:
		if from_button:
			_hud_message("AMMO FULL" if p.mag + p.reserve > 0 else "EMPTY")
		return false
	slot.reserve += take
	var from_mag := mini(take, p.mag)
	p.mag -= from_mag
	p.reserve -= take - from_mag
	Sfx.play(self, "pickup")
	picked_up.emit("ammo")
	return true


func _drop_spot() -> Vector3:
	var fwd := -_visual.global_basis.z
	fwd.y = 0
	return global_position + fwd.normalized() * 0.7 + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))


func _cone(basis: Basis, deg: float) -> Vector3:
	var a := randf() * TAU
	var r := sqrt(randf()) * deg_to_rad(deg)
	return (basis * Vector3(sin(r) * cos(a), sin(r) * sin(a), -cos(r))).normalized()


## Called by enemies. Returns {hit, killed} like enemy apply_damage.
func apply_damage(amount: float, info: Dictionary) -> Dictionary:
	if dead:
		return {"hit": false}
	health -= amount
	_since_damage = 0.0
	_flash = 0.7
	_shake = maxf(_shake, 0.4)
	var src: Node3D = info.get("source")
	var from_pos: Vector3 = src.global_position if src else global_position
	damaged.emit(amount, from_pos, info.get("kind", "bullet"))
	Sfx.play(self, "hurt", null, -3.0)
	_hit_dir = global_position - from_pos
	_hit_dir.y = 0.0
	if _hit_dir.length() < 0.01:
		_hit_dir = _visual.global_basis.z
	Humanoid.flinch(_body, _hit_dir, amount / 12.0)
	if health <= 0.0:
		health = 0.0
		_die()
		return {"hit": true, "killed": true}
	return {"hit": true, "killed": false}


func _die() -> void:
	dead = true
	if bike:
		_leave_bike_now()
	if vehicle or _transition:
		_leave_vehicle_now()
	_cancel_reload()
	hands.clear()
	if menu:
		menu.close_menu()
	_body.arms.influence = 0.0
	_body.carry.influence = 0.0
	# legs give way and he goes down away from the shot
	_body.root.rotation.y = 0.0
	_anim.speed_scale = 1.0
	_anim.play(Humanoid.death_clip(_body, _hit_dir), 0.08)
	died.emit()


func respawn() -> void:
	dead = false
	if crouching:
		_set_crouch(false)
	_aim_toggled = false
	_fire_queued = 0.0
	health = MAX_HEALTH
	_since_damage = 99.0
	velocity = Vector3.ZERO
	global_position = _spawn
	_body.root.rotation = Vector3.ZERO
	_body.root.position = Vector3.ZERO
	_anim.speed_scale = 1.0
	# You keep the guns you carried; ammo and medkits are topped back up.
	for i in weapons.size():
		var slot: Dictionary = weapons[i]
		if slot_is_gun(i):
			slot.mag = slot.data.mag_size
			slot.reserve = maxi(slot.reserve, slot.data.start_reserve)
		elif slot.data.get("id") == "medkit":
			slot.count = maxi(slot.count, slot.data.start_count)
	_select(_first_gun(), true)


## Moves the player (door to door, e.g. into the apartment) facing `yaw`,
## with the camera snapped in behind.
func teleport(pos: Vector3, yaw: float) -> void:
	velocity = Vector3.ZERO
	global_position = pos
	_safe_spots.clear()
	_visual.rotation.y = yaw
	_pivot.rotation.y = yaw
	_pivot.global_position = pos + Vector3(0, _cam_h, 0)
	# Through a door with a fade: start at the new place's framing, no zoom.
	_cam_in = 1.0 if Footsteps.indoors(pos) else 0.0


## Ammo box: tops up every weapon's reserve. Returns false when already full.
func give_ammo() -> bool:
	var took := false
	for i in weapons.size():
		if not slot_is_gun(i):
			continue
		var slot: Dictionary = weapons[i]
		var add: int = slot.data.mag_size * 2
		var before: int = slot.reserve
		slot.reserve = mini(slot.reserve + add, slot.data.max_reserve)
		took = took or slot.reserve > before
	return took


func add_cash(amount: int) -> void:
	cash = maxi(cash + amount, 0)
	cash_changed.emit(amount)


## Cash bundle on the street: always taken.
func give_cash(amount: int) -> bool:
	add_cash(amount)
	return true


func _tick_needs(delta: float) -> void:
	if dead:
		return
	fullness = maxf(fullness - HUNGER_RATE * delta, 0.0)
	# Hunger makes the aim shaky (feeds the existing aim_shake hook).
	aim_shake = HUNGER_SHAKE * clampf((HUNGRY - fullness) / HUNGRY, 0.0, 1.0)


func _on_ate(id: String) -> void:
	Stats.count("meals")
	fullness = minf(fullness + Food.MENU[id].fill, MAX_FULLNESS)
	ate.emit(id)


## Gun away while the hand holds food, back out once it's gone.
func _on_hands_changed() -> void:
	_cancel_reload()
	_show_held()
	if hands.holding():
		_aim_toggled = false
		_fire_queued = 0.0
	else:
		_swap_left = 0.35


## Picks the closest interactable that offers a prompt right now.
func _find_interactable() -> void:
	interact_target = null
	interact_text = ""
	if dead or menu:
		return
	var best := INF
	for n in get_tree().get_nodes_in_group("interactables"):
		var text: String = n.interact_prompt(self)
		if text == "":
			continue
		var d := global_position.distance_squared_to((n as Node3D).global_position)
		if d < best:
			best = d
			interact_target = n
			interact_text = text


func heal(amount: float) -> bool:
	if health >= MAX_HEALTH:
		return false
	health = minf(health + amount, MAX_HEALTH)
	return true


func _update_animation() -> void:
	if dead:
		return
	if dragging:
		var gs := Vector2(velocity.x, velocity.z).length()
		if _anim.current_animation != "drag":
			_anim.play("drag", 0.25)
		_anim.speed_scale = gs / DRAG_ANIM_SPEED if gs > 0.08 else 0.0
		return
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	var anim := "idle"
	var anim_speed := 1.0
	var blend := 0.15
	var legs_yaw := 0.0
	if not is_on_floor() and (_jumped or velocity.y < -2.0):
		anim = "jump" if velocity.y > 0.5 else "fall"
		blend = 0.1 if anim == "jump" else 0.3
	elif _land_t > 0.0:
		anim = "land"
		blend = 0.05
	elif _turn_t >= 0.0:
		anim = _turn_clip
		anim_speed = TURN_CLIPS[90 if _turn_clip.ends_with("90") else 180] / _turn_len
		blend = 0.12
	elif crouching:
		anim = "crouch_walk" if ground_speed > 0.3 else "crouch_idle"
		anim_speed = ground_speed / CROUCH_ANIM_SPEED if anim == "crouch_walk" else 1.0
		blend = 0.2
	elif ground_speed > 0.3 and _combat_facing() and ground_speed < (JOG_SPEED + RUN_SPEED) * 0.5:
		# aiming: footwork in the direction of travel while facing the target
		var step := Humanoid.strafe_clip(_visual.global_basis, velocity)
		anim = step.anim
		legs_yaw = step.residual
		anim_speed = ground_speed / STRAFE_ANIM_SPEED
	elif ground_speed > (JOG_SPEED + RUN_SPEED) * 0.5:
		anim = _gait_anim("run")
		anim_speed = ground_speed / RUN_ANIM_SPEED
		if _combat_facing():
			legs_yaw = clampf(Humanoid.travel_angle(_visual.global_basis, velocity), -1.2, 1.2)
	elif ground_speed > (WALK_SPEED + JOG_SPEED) * 0.5:
		anim = _gait_anim("jog")
		anim_speed = ground_speed / JOG_ANIM_SPEED
	elif ground_speed > 0.3:
		anim = _gait_anim("walk")
		anim_speed = ground_speed / WALK_ANIM_SPEED
	Humanoid.play_loco(_anim, anim, blend)
	_anim.speed_scale = anim_speed
	# Turn the legs onto the line of travel (the aim IK keeps the gun on target).
	var r: Node3D = _body.root
	r.rotation.y = lerp_angle(r.rotation.y, legs_yaw, minf(1.0, get_physics_process_delta_time() * 10.0))


## Style A: where you push is where you go. The velocity swings round to the
## stick within a couple of frames (keeping its speed), a reversal at pace
## scrubs off half the speed as he skids round, and the body follows the
## velocity on a quick spring.
func _move_responsive(flat: Vector3, dir: Vector3, speed: float, running: bool, delta: float) -> Vector3:
	var spd := flat.length()
	var facing := _visual.rotation.y
	if dir == Vector3.ZERO:
		spd = move_toward(spd, 0.0, 16.0 * delta)
		var keep := flat.normalized() if flat.length() > 0.01 else Vector3.ZERO
		return keep * spd
	var heading := atan2(-flat.x, -flat.z) if spd > 0.3 else atan2(-dir.x, -dir.z)
	var want := atan2(-dir.x, -dir.z)
	var diff := angle_difference(heading, want)
	heading += clampf(diff, -16.0 * delta, 16.0 * delta)
	var target_spd := speed * (1.0 - 0.5 * clampf((absf(diff) - 1.6) / 1.5, 0.0, 1.0))
	var accel := 16.0 if target_spd < spd else (9.0 if running and spd > JOG_SPEED * 0.9 else 14.0)
	spd = move_toward(spd, target_spd, accel * delta)
	facing = lerp_angle(facing, heading, 1.0 - exp(-14.0 * delta))
	_visual.rotation.y = facing
	return Vector3(-sin(heading), 0, -cos(heading)) * spd


## Style B: weight on the feet. Standing still, a push more than ~70 deg off
## where he faces turns him on the spot in real steps (turn_l90 / turn_l180
## clips) before he sets off. Moving, the body turns at a rate that drops with
## speed and the velocity follows the body. A reversal at pace brakes first,
## then plants and steps round.
func _move_planted(flat: Vector3, dir: Vector3, speed: float, running: bool, delta: float) -> Vector3:
	var spd := flat.length()
	var facing := _visual.rotation.y
	if _turn_t >= 0.0:
		_turn_t += delta
		var u := minf(_turn_t / _turn_len, 1.0)
		_visual.rotation.y = _turn_from + _turn_by * _turn_progress(u)
		# still pushing: step out of the turn early and let the walk finish it
		if u >= 1.0 or (u >= 0.7 and dir != Vector3.ZERO):
			_turn_t = -1.0
		return flat.move_toward(Vector3.ZERO, DECEL * delta)
	if dir == Vector3.ZERO:
		_pivoting = false
		spd = move_toward(spd, 0.0, 10.0 * delta)
		return Vector3(-sin(facing), 0, -cos(facing)) * spd
	var want := atan2(-dir.x, -dir.z)
	var diff := angle_difference(facing, want)
	if absf(diff) > PIVOT_ANGLE and spd > 1.5:
		_pivoting = true
	if spd < 0.6 and (absf(diff) > 1.2 or _pivoting):
		_pivoting = false
		_start_turn(diff, running or speed > WALK_SPEED)
		return flat.move_toward(Vector3.ZERO, DECEL * delta)
	if _pivoting:
		# plant and brake hard, still facing the old way
		spd = move_toward(spd, 0.0, 15.0 * delta)
	else:
		var rate := lerpf(7.0, 3.2, clampf(spd / RUN_SPEED, 0.0, 1.0))
		facing += clampf(diff, -rate * delta, rate * delta)
		var cut := clampf(absf(diff) / PI, 0.0, 1.0)
		var target_spd := speed * (1.0 - 0.4 * cut)
		var accel := 10.0
		if target_spd > spd:
			accel = 6.0 if running and spd > JOG_SPEED * 0.9 else (11.0 if speed > WALK_SPEED else 8.0)
		spd = move_toward(spd, target_spd, accel * delta)
	_visual.rotation.y = facing
	var out := Vector3(-sin(facing), 0, -cos(facing)) * spd
	return flat.lerp(out, minf(1.0, delta * 10.0)) if spd > 0.1 else out


func _start_turn(diff: float, brisk: bool) -> void:
	var big := absf(diff) > 2.2
	_turn_clip = ("turn_%s180" if big else "turn_%s90") % ("l" if diff > 0.0 else "r")
	_turn_from = _visual.rotation.y
	_turn_by = diff
	# a smaller turn takes a little less time; setting off at a jog is brisker
	var nominal: float = TURN_CLIPS[180 if big else 90]
	var amount := absf(diff) / (PI if big else PI / 2.0)
	_turn_len = nominal * lerpf(0.8, 1.0, clampf(amount, 0.0, 1.0)) / (1.6 if brisk else 1.25)
	_turn_t = 0.0


## Matches build_hero.turn_progress: how far round the body is at clip time u.
static func _turn_progress(u: float) -> float:
	var t := clampf((u - 0.08) / 0.80, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Style C: the velocity is steered toward where you push with a limited grip
## (about 1.3 g), so a turn is a curve that widens with speed and a reversal
## brakes through a near stop. The body faces along the curve and leans in.
func _move_fluid(flat: Vector3, dir: Vector3, speed: float, running: bool, delta: float) -> Vector3:
	var target := dir * speed
	var grip := 12.0
	if dir == Vector3.ZERO:
		grip = 11.0
	elif running and flat.length() > JOG_SPEED * 0.9:
		grip = 9.0
	elif speed <= WALK_SPEED:
		grip = 9.0
	flat = flat.move_toward(target, grip * delta)
	var spd := flat.length()
	if spd > 0.4 or dir != Vector3.ZERO:
		var heading := atan2(-flat.x, -flat.z) if spd > 0.4 else atan2(-dir.x, -dir.z)
		# while braking through a reversal keep facing the old way until slow
		if dir != Vector3.ZERO and spd > 0.4 and flat.dot(dir) < -0.3 * spd:
			heading = _visual.rotation.y
		var d := angle_difference(_visual.rotation.y, heading)
		var step := d * (1.0 - exp(-12.0 * delta))
		_visual.rotation.y += clampf(step, -9.0 * delta, 9.0 * delta)
	return flat


func _combat_facing() -> bool:
	return aim_t > 0.05 or _arms_up > 0.0


## Jump timing, gravity and crouch, run before the movement code each tick.
func _pre_move(delta: float) -> void:
	if _shape == null:
		_setup_crouch()
	var on_floor := is_on_floor()
	_coyote = COYOTE_TIME if on_floor else maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_land_t = maxf(_land_t - delta, 0.0)
	if not dead and not still and Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER

	# Crouch while the key is held; stand back up only where there is headroom.
	var want_crouch := not dead and Input.is_action_pressed("crouch") and on_floor
	if crouching and _jump_buffer > 0.0:
		want_crouch = false
	if want_crouch != crouching and (want_crouch or _can_stand()):
		_set_crouch(want_crouch)

	if _jump_buffer > 0.0 and _coyote > 0.0 and not crouching and not dead:
		velocity.y = JUMP_VELOCITY
		_jump_buffer = 0.0
		_coyote = 0.0
		_jumped = true
		_land_t = 0.0
		if Vector2(velocity.x, velocity.z).length() > 2.0:   # jumping on the spot doesn't count
			Stats.gain("agility", Stats.GAIN.jump)

	# Snappier arc: lighter going up, heavier coming down, and letting go of
	# Space early cuts the jump short.
	if velocity.y > 0.0:
		gravity = GRAVITY_UP if Input.is_action_pressed("jump") or not _jumped else GRAVITY_CUT
	else:
		gravity = GRAVITY_DOWN
	if velocity.y < -MAX_FALL:
		velocity.y = -MAX_FALL


func _post_move(delta: float) -> void:
	var on_floor := is_on_floor()
	if not on_floor:
		_air_speed = maxf(_air_speed, -velocity.y)
	elif not _was_on_floor:
		_land_hard = _air_speed > HARD_LANDING
		if _air_speed > 2.0 and not dead:
			Footsteps.land(self, global_position, _air_speed)
		var slow := Vector2(velocity.x, velocity.z).length() < WALK_SPEED
		# Squat on heavy landings, or after a jump from standing/walking; a
		# running jump lands straight back into the stride.
		if _land_hard or (_jumped and slow and _air_speed > 3.0):
			_land_t = 0.4
		_air_speed = 0.0
		_jumped = false
	_was_on_floor = on_floor

	# Body lean from real forces: bank into a turn by the angle a runner
	# needs to balance it (tan = v * turn rate / g), tip forward while
	# speeding up and back while braking. The run clip has its own forward
	# lean, so steady running adds nothing here.
	var flat := Vector2(velocity.x, velocity.z)
	var pitch := 0.0
	var roll := 0.0
	if on_floor and delta > 0.0:
		var spd := flat.length()
		var head := atan2(flat.x, flat.y)
		var turn_rate := angle_difference(_prev_heading, head) / delta if spd > 1.0 and _prev_speed > 1.0 else 0.0
		var accel := (spd - _prev_speed) / delta
		if aim_t < 0.05:
			var lean_max: float = LEAN_MAX[GameSettings.movement]
			roll = clampf(atan(spd * turn_rate / 9.8), -lean_max, lean_max)
		pitch = clampf(atan(accel / 9.8) * 0.5, -0.08, 0.10)
		_prev_heading = head
		_prev_speed = spd
	_lean = _lean.lerp(Vector2(pitch, roll), minf(1.0, delta * 6.0))
	_visual.rotation.x = -_lean.x
	_visual.rotation.z = _lean.y


## Metres on foot for the stats: a sprint builds Agility.
func _track_moves(moved: Vector3, running: bool) -> void:
	if dead or not is_on_floor():
		return
	var m := Vector2(moved.x, moved.z).length()
	if m <= 0.0 or m > 2.0:          # teleports don't count
		return
	Stats.count("run_m", m)
	if running and m > RUN_SPEED * 0.6 * get_physics_process_delta_time():
		Stats.gain("agility", Stats.GAIN.sprint_m * m)


func _setup_crouch() -> void:
	for c in get_children():
		if c is CollisionShape3D:
			_shape = c
	# Ctrl, plus C as a spare: browsers keep some Ctrl shortcuts (Ctrl+W closes the tab).
	for extra in [["interact", KEY_E], ["drop_item", KEY_G], ["walk_toggle", KEY_Z]]:
		if not InputMap.has_action(extra[0]):
			InputMap.add_action(extra[0])
			var k := InputEventKey.new()
			k.physical_keycode = extra[1]
			InputMap.action_add_event(extra[0], k)
	if not InputMap.has_action("crouch"):
		InputMap.add_action("crouch")
		for key in [KEY_CTRL, KEY_C]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event("crouch", ev)


func _set_crouch(on: bool) -> void:
	crouching = on
	var h := CROUCH_HEIGHT if on else STAND_HEIGHT
	var capsule := _shape.shape as CapsuleShape3D
	capsule.height = h
	_shape.position.y = h * 0.5


func _can_stand() -> bool:
	var probe := CapsuleShape3D.new()
	probe.radius = 0.38
	probe.height = STAND_HEIGHT - 0.05
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis(), global_position + Vector3(0, STAND_HEIGHT * 0.5 + 0.03, 0))
	q.collision_mask = Layers.WORLD
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- cars ---------------------------------------------------------------------------
## E at a car: run round to the driver's door (the passenger's if something
## blocks it), open it, climb in and sit, pull it shut, then hand the view to
## the car's chase camera. Moving off on the way to the door calls it off.
func enter_vehicle(car: Car) -> void:
	if vehicle or _transition or dead or hands.holding():
		return
	var passenger := not car.door_clear(false)
	if passenger and not car.door_clear(true):
		_hud_message("DOOR BLOCKED")
		return
	_boarding = car
	_board_passenger = passenger
	_board_path = car.path_to_door(global_position, passenger)
	_board_stuck = 0.0
	_board_released = Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() < 0.2
	_transition = true
	_cancel_reload()
	_aim_toggled = false
	_aim_held = false
	_fire_queued = 0.0
	_fire_held = false
	_select(Weapons.SLOT_FISTS)          # put the gun away on the way to the door
	velocity = Vector3.ZERO
	add_collision_exception_with(car)    # the path hugs the car; don't snag on it
	_anim.play(_gait_anim("jog"), 0.15)


## One tick of the walk to the door (run from _vehicle_tick).
func _walk_to_door(delta: float) -> void:
	var car := _boarding
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length() < 0.2:
		_board_released = true
	if car.driver != null or car.wrecked or (_board_released and input.length() > 0.5):
		_cancel_boarding()
		return
	var target := car.to_global(_board_path[0])
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.15:
		_board_path.remove_at(0)
		if _board_path.is_empty():
			_climb_in()
			return
		target = car.to_global(_board_path[0])
		to = target - global_position
		to.y = 0.0
	var dir := to.normalized()
	var before := global_position
	# run round to the door, easing to a walk for the last step
	var speed := WALK_SPEED if _board_path.size() == 1 and to.length() < 0.9 else JOG_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta
	move_and_slide()
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 12.0))
	var gait := "jog" if speed > WALK_SPEED else "walk"
	var anim := _gait_anim(gait)
	if _anim.current_animation != anim:
		_anim.play(anim, 0.15)
	_anim.speed_scale = speed / (JOG_ANIM_SPEED if gait == "jog" else WALK_ANIM_SPEED)
	# walking into something that isn't the car: give up rather than push forever
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_board_stuck = _board_stuck + delta if moved < speed * delta * 0.3 else 0.0
	if _board_stuck > 0.5:
		_cancel_boarding()
		_hud_message("CAN'T REACH THE DOOR")


func _cancel_boarding() -> void:
	if _boarding and is_instance_valid(_boarding):
		remove_collision_exception_with(_boarding)
	_boarding = null
	_board_path.clear()
	_transition = false
	_anim.speed_scale = 1.0


## At the door: open it, climb in, sit, pull it shut.
func _climb_in() -> void:
	var car := _boarding
	var p := _board_passenger
	remove_collision_exception_with(car)
	_boarding = null
	vehicle = car
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_anim.speed_scale = 1.0
	var side := -1.0 if p else 1.0
	var face_in := _near_angle(car.rotation.y + PI / 2 * side)   # facing the car's side
	var face_front := face_in + PI / 2 * side                     # facing where the car points
	var door_l: Vector3 = Car.PASSENGER_DOOR if p else Car.DOOR
	var seat_l: Vector3 = Car.PASSENGER_SEAT if p else Car.SEAT
	var tw := create_tween()
	_car_tween = tw
	tw.tween_property(_visual, "rotation:y", face_in, 0.15)
	tw.tween_callback(func(): _anim.play("car_door", 0.1))
	tw.tween_interval(CAR_DOOR_GRAB)
	tw.tween_callback(func(): car.swing_door(true, p))
	tw.tween_interval(CAR_DOOR_ANIM - CAR_DOOR_GRAB)
	# step in: turn to face the front, then slide over the sill onto the seat
	# while the animation ducks under the roof and sits down
	tw.tween_callback(func(): _anim.play("car_in_p" if p else "car_in", 0.1))
	tw.tween_property(_visual, "rotation:y", face_front, CAR_IN_TIME * 0.22).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(t: float): global_position = car.to_global(door_l.lerp(seat_l, t)),
			0.0, 1.0, CAR_IN_TIME * 0.44).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(CAR_IN_TIME * 0.34)
	tw.tween_callback(func(): _anim.play("car_sit", 0.1))
	if p:   # shuffle across to the driver's seat
		tw.tween_method(func(t: float): global_position = car.to_global(Car.PASSENGER_SEAT.lerp(Car.SEAT, t)),
				0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): car.swing_door(false, p))
	tw.tween_interval(Car.DOOR_TIME * 0.8)
	tw.tween_callback(func():
		_visual.visible = car.open_top   # saloon glass is painted on, nobody can see in
		_transition = false
		car.start_driving(self, _cam.global_transform, Vector2(_pivot.rotation.y, _spring.rotation.x)))


## The angle equal to `a` (mod 2 pi) that is nearest the body's current yaw,
## so tweens turn the short way round.
func _near_angle(a: float) -> float:
	return _visual.rotation.y + angle_difference(_visual.rotation.y, a)


## Out at the driver's door (or the passenger side if that's blocked): open
## it, swing the legs out and stand up, then push it shut.
func exit_vehicle() -> void:
	if vehicle == null or _transition or absf(vehicle.speed) > Car.EXIT_SPEED:
		return
	var spot: Variant = vehicle.exit_position()
	if spot == null:
		_hud_message("DOOR BLOCKED")
		return
	var car := vehicle
	var angles := car.view_angles()
	car.stop_driving()
	vehicle = null
	_transition = true
	_pivot.rotation.y = angles.x
	_spring.rotation.x = clampf(angles.y, deg_to_rad(-70), deg_to_rad(40))
	_cam.make_current()
	var p := car.to_local(spot).x < 0.0
	var side := -1.0 if p else 1.0
	var door_l: Vector3 = Car.PASSENGER_DOOR if p else Car.DOOR
	var seat_l: Vector3 = Car.PASSENGER_SEAT if p else Car.SEAT
	global_position = car.to_global(Car.SEAT)
	_visual.rotation.y = car.rotation.y + PI                # facing the front
	_visual.visible = true
	_anim.play("car_sit", 0.0)
	var tw := create_tween()
	_car_tween = tw
	if p:   # shuffle across to the passenger seat first
		tw.tween_method(func(t: float): global_position = car.to_global(Car.SEAT.lerp(Car.PASSENGER_SEAT, t)),
				0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): car.swing_door(true, p))
	tw.tween_interval(Car.DOOR_TIME * 0.7)
	# car_in backwards: left leg out, stand up, duck out from under the roof
	tw.tween_callback(func(): _anim.play_backwards("car_in_p" if p else "car_in", 0.1))
	tw.tween_interval(CAR_IN_TIME * 0.34)
	tw.tween_method(func(t: float): global_position = car.to_global(seat_l.lerp(door_l, t)),
			0.0, 1.0, CAR_IN_TIME * 0.44).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(CAR_IN_TIME * 0.22)
	# turn to the door and push it shut
	tw.tween_property(_visual, "rotation:y", car.rotation.y + PI - PI / 2 * side, 0.15)
	tw.tween_callback(func():
		_anim.play_backwards("car_door", 0.1)
		_anim.speed_scale = 1.6)
	tw.tween_interval((CAR_DOOR_ANIM - CAR_DOOR_GRAB) / 1.6)
	tw.tween_callback(func(): car.swing_door(false, p))
	tw.tween_interval(CAR_DOOR_GRAB / 1.6)
	tw.tween_callback(func():
		_anim.speed_scale = 1.0
		_anim.play("idle", 0.2)
		_restore_on_foot())


# --- bed (scripts/world/bed.gd) -----------------------------------------------
const BED_IN_TIME := 4.2         # length of "bed_in" (tools/hero/build_hero.py)
var _bed_slot := -1              # weapon slot to take back out after getting up
var _bed_tween: Tween


## Walks to `stand` (the spot by the bed, world space), turns his back to
## the bed (facing `yaw`), sits on the edge and lies down; ends asleep
## ("sleep" loop). Returns how long it takes, or -1 if he can't now.
func bed_lie_down(stand: Vector3, yaw: float) -> float:
	if vehicle or bike or _transition or dead or hands.holding():
		return -1.0
	_transition = true
	_cancel_reload()
	_aim_toggled = false
	_aim_held = false
	_fire_queued = 0.0
	_fire_held = false
	_bed_slot = current
	_select(Weapons.SLOT_FISTS)
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	if crouching:
		_set_crouch(false)
	var to := stand - global_position
	to.y = 0.0
	var walk := to.length() / WALK_SPEED
	var tw := create_tween()
	_bed_tween = tw
	if walk > 0.05:
		tw.tween_callback(func():
			_anim.play(_gait_anim("walk"), 0.2)
			_anim.speed_scale = 1.0)
		tw.parallel().tween_property(_visual, "rotation:y", _near_angle(atan2(-to.x, -to.z)), 0.25)
		tw.parallel().tween_property(self, "global_position", Vector3(stand.x, global_position.y, stand.z), walk)
	# turn round on the spot, back to the bed
	var turn := absf(angle_difference(atan2(-to.x, -to.z) if walk > 0.05 else _visual.rotation.y, yaw))
	tw.tween_callback(func(): _anim.play("idle", 0.25))
	tw.tween_property(_visual, "rotation:y", _near_angle(yaw), 0.25 + turn * 0.22).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _anim.play("bed_in", 0.2))
	tw.tween_interval(BED_IN_TIME - 0.05)
	tw.tween_callback(func(): _anim.play("sleep", 0.3))
	return walk + 0.25 + turn * 0.22 + BED_IN_TIME


## Sits up, swings the legs off the bed, stands and steps clear of it.
## Returns how long it takes.
func bed_get_up() -> float:
	if _bed_tween:
		_bed_tween.kill()
	var tw := create_tween()
	_bed_tween = tw
	tw.tween_callback(func(): _anim.play_backwards("bed_in", 0.3))
	tw.tween_interval(BED_IN_TIME)
	tw.tween_callback(func():
		_anim.play(_gait_anim("walk"), 0.25))
	# one step away from the bed so the body clears it
	var fwd := Vector3(-sin(_visual.rotation.y), 0, -cos(_visual.rotation.y))
	tw.tween_property(self, "global_position", global_position + fwd * 0.45, 0.5)
	tw.tween_callback(func():
		_anim.play("idle", 0.25)
		_restore_on_foot()
		if _bed_slot >= 0 and _bed_slot != current:
			_select(_bed_slot)
		_bed_slot = -1)
	return BED_IN_TIME + 0.5


## Hideout raids (scripts/raid): a one-off clip with the player held in
## place: a pick-up, a takedown, cuffing someone, picking a lock. Steps to
## `at` first (when it's close and clear) and turns to `yaw`.
## events: {seconds into the clip: Callable}. hands_free: the gun goes away
## for it (takedown, cuffs) and comes back out after.
## Returns false when he's busy (car, bike, bed, another action).
func raid_action(clip: String, at: Vector3, yaw: float, length: float, events := {}, hands_free := false) -> bool:
	if vehicle or bike or _transition or dead or hands.holding() or menu or still:
		return false
	_transition = true
	_cancel_reload()
	_aim_toggled = false
	_aim_held = false
	_fire_queued = 0.0
	_fire_held = false
	aim_t = 0.0
	(_body.arms as AimArms).influence = 0.0
	if crouching:
		_set_crouch(false)
	_action_slot = -1
	if hands_free and current != Weapons.SLOT_FISTS:
		_action_slot = current
		_select(Weapons.SLOT_FISTS, true)
	velocity = Vector3.ZERO
	var step := at - global_position
	step.y = 0.0
	var go := at if step.length() < 1.3 and _clear_at(at) else global_position
	var lead := 0.2
	var tw := create_tween()
	tw.tween_property(self, "global_position", Vector3(go.x, global_position.y, go.z), lead)
	tw.parallel().tween_property(_visual, "rotation:y", _near_angle(yaw), lead)
	tw.tween_callback(func():
		_anim.speed_scale = 1.0
		_anim.play(clip, 0.12))
	tw.tween_interval(length)
	tw.tween_callback(_end_raid_action)
	for t in events:
		get_tree().create_timer(lead + float(t), false).timeout.connect(events[t])
	return true


var _action_slot := -1


func _end_raid_action() -> void:
	_anim.play("idle", 0.25)
	_restore_on_foot()
	if _action_slot >= 0 and _action_slot != current:
		_select(_action_slot)
	_action_slot = -1


## Room for the body at `at` (nothing solid in the way). Same size as the
## real collision capsule: a smaller probe let actions snap him half into a
## stool or a pinball machine, and then he couldn't get out.
func _clear_at(at: Vector3) -> bool:
	return _fits_at(at)


## Would the standing body fit at `pos` (feet)? `lift` raises the test a
## little so the floor itself and small steps don't count.
func _fits_at(pos: Vector3, lift := 0.06) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = (_shape.shape as CapsuleShape3D).radius - 0.03
	cap.height = (_shape.shape as CapsuleShape3D).height - 0.08
	q.shape = cap
	q.transform = Transform3D(Basis(), pos + Vector3(0, cap.height * 0.5 + lift, 0))
	q.collision_mask = Layers.WORLD
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- never stuck --------------------------------------------------------------------
## A safety net under every building, prop and scripted move: if he ends up
## inside something solid, or boxed in so no direction gets him anywhere, he
## is put back on the nearest free floor (or where he last stood safely).
const SAFE_EVERY := 0.35          # s between remembered safe spots
const EMBED_TIME := 0.25          # s inside geometry before we step in
const BOXED_TIME := 1.0           # s pushing a stick and going nowhere, boxed in
const FALL_LIMIT := 4.0           # s falling with no floor (through the world)
var _safe_spots: Array[Vector3] = []
var _safe_t := 0.0
var _embed_t := 0.0
var _boxed_t := 0.0
var _fall_t := 0.0
var unstuck_count := 0            # how often the net caught him (tests read it)


func _unstuck_tick(delta: float, wanted: Vector3, moved: Vector3) -> void:
	if dead or vehicle or bike or _transition or dragging:
		_embed_t = 0.0
		_boxed_t = 0.0
		_fall_t = 0.0
		return
	var inside := not _fits_at(global_position)
	_safe_t -= delta
	if is_on_floor() and not inside and _safe_t <= 0.0:
		_safe_t = SAFE_EVERY
		if _safe_spots.is_empty() or _safe_spots[-1].distance_to(global_position) > 0.4:
			_safe_spots.append(global_position)
			if _safe_spots.size() > 12:
				_safe_spots.pop_front()
	_embed_t = _embed_t + delta if inside else 0.0
	var trying := Vector2(wanted.x, wanted.z).length() > 0.5
	var going := Vector2(moved.x, moved.z).length() / maxf(delta, 0.001)
	if trying and going < 0.05:
		_boxed_t += delta
		if _boxed_t >= BOXED_TIME and not _boxed_in():
			_boxed_t = 0.0                  # just a wall ahead, he can turn away
	else:
		_boxed_t = maxf(_boxed_t - delta * 2.0, 0.0)
	_fall_t = _fall_t + delta if not is_on_floor() and velocity.y < -1.0 else 0.0
	if _embed_t > EMBED_TIME or _boxed_t >= BOXED_TIME or _fall_t > FALL_LIMIT or global_position.y < -80.0:
		_free_body()


## No way out: every direction is blocked within a short step.
func _boxed_in() -> bool:
	var col := KinematicCollision3D.new()
	for i in 8:
		var a := TAU * i / 8.0
		var step := Vector3(sin(a), 0.0, cos(a)) * 0.3
		var from := global_transform.translated(Vector3(0, 0.05, 0))
		if not test_move(from, step, col, 0.001) or col.get_travel().length() > 0.12:
			return false
		if absf(col.get_normal().y) > 0.7:
			return false             # brushing a ceiling or floor: he slides along it
	return true


## Put him on the nearest free floor he could have walked to, else back where
## he last stood safely, else where the game started.
func _free_body() -> void:
	var fell := _fall_t > FALL_LIMIT
	_embed_t = 0.0
	_boxed_t = 0.0
	_fall_t = 0.0
	var space := get_world_3d().direct_space_state
	var here := global_position
	var best := Vector3.INF
	if not fell and here.y > -80.0:
		for r: float in [0.25, 0.45, 0.7, 1.0, 1.4, 1.9]:
			for i in 16:
				var a := TAU * i / 16.0
				var c := here + Vector3(sin(a), 0.0, cos(a)) * r
				var floor_at := _floor_below(c + Vector3(0, 0.9, 0), 1.6)
				if floor_at == Vector3.INF or not _fits_at(floor_at):
					continue
				# never through a wall: he must see the spot from where he is
				var see := PhysicsRayQueryParameters3D.create(here + Vector3(0, 1.0, 0), floor_at + Vector3(0, 1.0, 0), Layers.WORLD, [get_rid()])
				if not space.intersect_ray(see).is_empty():
					continue
				best = floor_at
				break
			if best != Vector3.INF:
				break
	if best == Vector3.INF:
		for k in range(_safe_spots.size() - 1, -1, -1):
			if _safe_spots[k].distance_to(here) > 0.6 and _fits_at(_safe_spots[k]):
				best = _safe_spots[k]
				break
	if best == Vector3.INF and not fell and here.y > -80.0:
		# nothing in sight: any free floor a little further out
		for r: float in [2.5, 3.5, 5.0]:
			for i in 24:
				var a := TAU * i / 24.0
				var floor_at := _floor_below(here + Vector3(sin(a), 0.0, cos(a)) * r + Vector3(0, 1.5, 0), 3.0)
				if floor_at != Vector3.INF and _fits_at(floor_at):
					best = floor_at
					break
			if best != Vector3.INF:
				break
	if best == Vector3.INF:
		if not fell and here.y > -80.0:
			return                          # leave him be rather than send him far away
		best = _spawn
	unstuck_count += 1
	print_verbose("unstuck: ", here, " -> ", best)
	velocity = Vector3.ZERO
	global_position = best + Vector3(0, 0.03, 0)
	_pivot.global_position = global_position + Vector3(0, _cam_h, 0)


func _floor_below(from: Vector3, depth: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, depth, 0), Layers.WORLD, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return Vector3.INF
	return hit.position


func _restore_on_foot() -> void:
	_transition = false
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD | Layers.ENEMY
	velocity = Vector3.ZERO
	_aim_toggled = false
	_aim_held = false


## Straight into the driver's seat with no walk or door (under a fade: the
## race grid, the paddock after a race).
func seat_now(car: Car) -> void:
	if vehicle == car:
		return
	if vehicle or _boarding:
		_leave_vehicle_now()
	if bike:
		return
	_cancel_reload()
	_select(Weapons.SLOT_FISTS)
	vehicle = car
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_transition = false
	_anim.speed_scale = 1.0
	_anim.play("car_sit", 0.0)
	global_position = car.to_global(Car.SEAT)
	_visual.rotation.y = car.rotation.y + PI
	_visual.visible = car.open_top
	var yaw := car.rotation.y + PI
	_pivot.rotation.y = yaw
	car.start_driving(self, _cam.global_transform, Vector2(yaw, -0.16))


## Out of the car on the spot (under a fade).
func exit_now() -> void:
	if vehicle:
		_leave_vehicle_now()


## Died at the wheel: out of the car on the spot, no walk.
func _leave_vehicle_now() -> void:
	if _car_tween:
		_car_tween.kill()
	if _boarding:
		_cancel_boarding()
	_anim.speed_scale = 1.0
	var car := vehicle
	if car:
		var spot: Variant = car.exit_position()
		global_position = spot if spot != null else car.door_position()
		car.stop_driving()
	vehicle = null
	_visual.visible = true
	_cam.make_current()
	_restore_on_foot()


func _vehicle_input(event: InputEvent) -> void:
	if dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (vehicle or (bike and bike.camera())):
		var rel: Vector2 = event.relative
		if GameSettings.invert_y:
			rel.y = -rel.y
		(vehicle if vehicle else bike).look(rel, MOUSE_SENSITIVITY * GameSettings.mouse_sensitivity)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _bike_walk:
		var rel: Vector2 = event.relative
		_pivot.rotate_y(-rel.x * MOUSE_SENSITIVITY * GameSettings.mouse_sensitivity)
	elif event.is_action_pressed("interact") and vehicle and not _transition:
		exit_vehicle()
	elif event.is_action_pressed("interact") and bike and bike.riding:
		get_off_bike()


func _vehicle_tick(delta: float) -> void:
	interact_target = null
	interact_text = ""
	if bike:
		_bike_tick(delta)
		_update_carry(delta)
		return
	if _boarding:
		_walk_to_door(delta)
	elif vehicle and not _transition:
		var m := absf(vehicle.speed) * delta
		Stats.count("drive_m", m)
		if absf(vehicle.speed) > 3.0 and not vehicle.wrecked:
			Stats.gain("driving", Stats.GAIN.drive_m * m)
		global_position = vehicle.seat_transform().origin
		_visual.rotation.y = vehicle.rotation.y + PI
		interact_text = vehicle.drive_prompt()
	if _transition:
		_update_camera(delta)            # walking to / from the door
	_update_carry(delta)


## True once you're sat in the car (not while climbing in or out).
func is_seated() -> bool:
	return vehicle != null and not _transition


func _hud_message(text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.message(text)


# --- bikes ---------------------------------------------------------------------
## E at a bike: walk round to its left side (round the back wheel if you're
## on the right), take the bars, step through the frame and sit
## (Bike.rider_targets has the choreography). Moving off on the way calls it off.
func get_on_bike(b: Bike) -> void:
	if vehicle or bike or _transition or dead or hands.holding():
		return
	if not b.mount_clear():
		_hud_message("NO ROOM TO GET ON")
		return
	if _bike_clear:
		remove_collision_exception_with(_bike_clear)
		_bike_clear = null
	bike = b
	_bike_walk = true
	_bike_path.clear()
	_bike_path = b.path_to_mount(global_position)
	if _bike_path.is_empty():
		bike = null
		_bike_walk = false
		_hud_message("CAN'T REACH THE BIKE")
		return
	_board_stuck = 0.0
	_board_released = Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() < 0.2
	_transition = true
	_cancel_reload()
	_aim_toggled = false
	_aim_held = false
	_fire_queued = 0.0
	_fire_held = false
	_select(Weapons.SLOT_FISTS)          # both hands on the bars
	velocity = Vector3.ZERO
	add_collision_exception_with(b)
	_anim.play(_gait_anim("walk"), 0.15)


func _bike_tick(delta: float) -> void:
	var b := bike
	if _bike_walk:
		_walk_to_bike(delta)
		_update_camera(delta)
		return
	if b.riding:
		var m := absf(b.speed) * delta
		Stats.count("bike_m", m)
		Stats.gain("agility", Stats.GAIN.bike_m * m)
		global_position = b.global_position
		_visual.rotation = Vector3(0, b.rotation.y + PI, 0)
		interact_text = b.ride_prompt()
	elif b.camera() == null:
		_update_camera(delta)


func _walk_to_bike(delta: float) -> void:
	var b := bike
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length() < 0.2:
		_board_released = true
	if b.rider != null or (_board_released and input.length() > 0.5):
		_cancel_bike()
		return
	var to := b.to_global(_bike_path[0]) - global_position
	to.y = 0.0
	if to.length() < 0.12:
		_bike_path.remove_at(0)
		if _bike_path.is_empty():
			_mount_bike()
			return
		to = b.to_global(_bike_path[0]) - global_position
		to.y = 0.0
	var dir := to.normalized()
	var before := global_position
	var spd := WALK_SPEED if to.length() < 1.2 and _bike_path.size() == 1 else JOG_SPEED
	velocity = Vector3(dir.x * spd, 0.0 if is_on_floor() else velocity.y - gravity * delta, dir.z * spd)
	move_and_slide()
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 12.0))
	var gait := "jog" if spd > WALK_SPEED else "walk"
	if _anim.current_animation != _gait_anim(gait):
		_anim.play(_gait_anim(gait), 0.15)
	_anim.speed_scale = spd / (JOG_ANIM_SPEED if gait == "jog" else WALK_ANIM_SPEED)
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_board_stuck = _board_stuck + delta if moved < spd * delta * 0.3 else 0.0
	if _board_stuck > 0.5:
		_cancel_bike()
		_hud_message("CAN'T REACH THE BIKE")


func _cancel_bike() -> void:
	if bike and is_instance_valid(bike):
		remove_collision_exception_with(bike)
	bike = null
	_bike_walk = false
	_bike_path.clear()
	_transition = false
	_anim.speed_scale = 1.0


## At its left side: hands on the bars, step through, sit with the left
## foot down, ready to push off.
func _mount_bike() -> void:
	var b := bike
	_bike_walk = false
	velocity = Vector3.ZERO
	collision_mask = 0                   # the bike carries you; bullets still find you
	_anim.speed_scale = 1.0
	_anim.play("idle", 0.2)
	global_position = b.mount_position()
	b.mount = 0.0
	b.begin_mount(self, _cam.global_transform, Vector2(_pivot.rotation.y, _spring.rotation.x))
	_rider.bike = b
	var face := _near_angle(b.rotation.y + PI - 0.3)
	var tw := create_tween()
	_car_tween = tw
	tw.tween_property(_visual, "rotation:y", face, 0.2)
	tw.parallel().tween_property(_rider, "influence", 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_property(b, "mount", 1.0, Bike.MOUNT_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		global_position = b.global_position
		_visual.rotation = Vector3(0, b.rotation.y + PI, 0)
		_transition = false
		b.start_riding())


## E once stopped: foot down, step back through the frame, stand beside it;
## it goes on its stand (or into the dock you rode up to).
func get_off_bike() -> void:
	var b := bike
	if b == null or not b.riding or b.ride_prompt() == "":
		return
	var dock := b.free_dock_nearby()
	b.begin_dismount()
	_transition = true
	var tw := create_tween()
	_car_tween = tw
	tw.tween_property(b, "mount", 0.0, Bike.DISMOUNT_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		var angles := b.view_angles()
		global_position = b.mount_position()
		_visual.rotation = Vector3(0, b.rotation.y + PI - 0.3, 0)
		_pivot.rotation.y = angles.x
		_spring.rotation.x = clampf(angles.y, deg_to_rad(-70), deg_to_rad(40))
		_cam.make_current())
	tw.tween_property(_rider, "influence", 0.0, 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		_rider.bike = null
		# you're standing right against it: keep ignoring it until you've
		# stepped away, or you'd be pushed off it and hang in the air
		_bike_clear = b
		b.end_dismount(dock)
		bike = null
		_restore_on_foot())


## Hit something hard: thrown off forward, the bike goes down.
func bike_crash(impact: float) -> void:
	var b := bike
	if b == null:
		return
	var fwd := b.global_basis.z
	_leave_bike_now()
	global_position = b.global_position + fwd * 0.5
	velocity = fwd * minf(impact * 0.4, 3.0) + Vector3(0, 2.0, 0)
	_anim.play("fall", 0.1)               # over the bars, landing heavily
	apply_damage(impact * 3.0, {"kind": "fall"})


## Off the bike on the spot (died, crashed): no animation.
func _leave_bike_now() -> void:
	if _car_tween:
		_car_tween.kill()
	var b := bike
	if b == null:
		return
	if _bike_walk:
		_cancel_bike()
		return
	var angles := b.view_angles()
	_rider.bike = null
	_rider.influence = 0.0
	_bike_clear = b
	global_position = b.mount_position()
	_visual.rotation = Vector3(0, b.rotation.y + PI, 0)
	b.throw_rider()
	bike = null
	_bike_walk = false
	_pivot.rotation.y = angles.x
	_spring.rotation.x = clampf(angles.y, deg_to_rad(-70), deg_to_rad(40))
	_cam.make_current()
	_anim.speed_scale = 1.0
	_anim.play("idle", 0.1)
	_restore_on_foot()


## True once you're on the saddle and riding.
func is_riding() -> bool:
	return bike != null and bike.riding
