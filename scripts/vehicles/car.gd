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
##
## Fuel and damage: the tank drains while the engine runs (more when you
## floor it) and the engine dies when it's empty. Crashes and bullets wear
## the car down: it smokes below 60%, splutters and loses power below 30%,
## and at 0 the engine catches fire and the car blows up a moment later,
## hurting anyone close and setting off cars parked next to it. Fill up and fix it at a gas pump
## (scripts/world/gas_pump.gd). A wreck or an empty car you walk away from
## gets towed back to where it was parked, ready to drive again.
## All tuning numbers are first guesses.

signal crashed(impact: float)
signal broke_down(reason: String)        # "fuel" or "wrecked"

# --- handling (guesses) -------------------------------------------------------
const MAX_SPEED := 100.0 / 3.6   # m/s: a normal car tops out at 100 km/h
const SPORTS_MAX_SPEED := 130.0 / 3.6  # the sports convertible: 130 km/h
const MAX_REVERSE := 6.0
const ENGINE_ACCEL := 9.0        # m/s^2 from standstill, fades toward top speed
const SPORTS_ACCEL := 10.5       # the convertible pulls a little harder
## The supercar store's cars (guesses): [top speed m/s, accel m/s^2].
const KIT_PERF := {
	"hyper": [230.0 / 3.6, 15.0],
	"aero": [170.0 / 3.6, 13.0],
	"gt": [180.0 / 3.6, 12.0],
}
const MAX_CORNER_G := 34.0       # m/s^2: caps the lock at high speed so it can't snap round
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

# --- fuel and damage (guesses) --------------------------------------------------
const MAX_HEALTH := 100.0
const CRASH_SAFE := 4.0          # m/s into a wall before it does damage
const CRASH_DAMAGE := 2.6        # health per m/s above that (head-on flat out ~ 47)
const BULLET_SHARE := 0.5        # the car takes this much of a bullet's damage
const SMOKE_AT := 0.6            # health fraction where the bonnet starts smoking
const LIMP_AT := 0.3             # below this: black smoke, splutters, less power
const FUEL_IDLE := 1.0 / 900.0   # tank per second ticking over (15 min to empty)
const FUEL_PER_M := 1.0 / 4500.0 # tank per metre at cruise (about 4.5 km a tank)
const LOW_FUEL := 0.15
const FUSE_TIME := 2.5           # s from catching fire to the bang (time to bail out)
const BLAST_RADIUS := 6.5
const BLAST_DAMAGE := 120.0      # at the centre, fading to 0 at the radius
const TOW_DISTANCE := 70.0       # walk this far from a dead car (inside the fog)...
const TOW_TIME := 15.0           # ...for this long and it's towed home

# --- layout, in car space (front = +Z, driver's side = +X, US style) ---------
const SIZE := Vector3(1.76, 1.36, 4.4)
const SEAT := Vector3(0.38, 0.0, -0.06)           # driver's hips over the cushion (feet level)
const PASSENGER_SEAT := Vector3(-0.38, 0.0, -0.06)
## Where you stand to open a front door: just behind its swing, so it clears you.
const DOOR := Vector3(1.25, 0.0, -0.55)
const PASSENGER_DOOR := Vector3(-1.25, 0.0, -0.55)
const AROUND := Vector2(1.45, 2.75)               # corners walked round to reach a door
const DOOR_OPEN := 1.15                  # rad (about 65 degrees)
const DOOR_TIME := 0.3
const LAMPS := [Vector3(0.58, 0.68, 2.25), Vector3(-0.58, 0.68, 2.25)]
## Rear lamp clusters (tail + brake in one lens, 70s style), for the night halo.
const TAIL_LAMPS := [Vector3(0.62, 0.69, -2.22), Vector3(-0.62, 0.69, -2.22)]
const REVERSE_LAMPS := [Vector3(0.47, 0.65, -2.22), Vector3(-0.47, 0.65, -2.22)]   # saloon only
const LAMP_TEXTURES := {
	"car": preload("res://models/env/car_lamps.png"),
	"sports": preload("res://models/env/sports_lamps.png"),
	"hyper": preload("res://models/env/hyper_lamps.png"),
	"aero": preload("res://models/env/aero_lamps.png"),
	"gt": preload("res://models/env/gt_lamps.png"),
}
const HALO_SHADER := preload("res://shaders/lamp_halo.gdshader")
## Lens brightness (shader emission) by day and by night.
const HEAD_GLOW := Vector2(1.0, 1.25)
const TAIL_GLOW := Vector2(0.45, 0.55)    # running lights
const BRAKE_GLOW := Vector2(1.6, 1.6)
const REVERSE_GLOW := Vector2(1.0, 1.1)

# --- chase camera ---------------------------------------------------------------
const CAM_DIST := Vector2(5.6, 7.0)      # (stopped, flat out)
const CAM_HEIGHT := 1.5
const CAM_PITCH := -0.16
const CAM_FOV := Vector2(64.0, 76.0)
const CAM_RECENTER_DELAY := 1.2          # s after the mouse stops moving

var paint := Color.WHITE
## Which model: "car" (the late-70s saloon) or "sports" (the open-top
## convertible, tools/env/build_sports.py). Both share the layout below.
var kit := "car"
## Flat-out speed in m/s, set from the kit (100 km/h, or 130 km/h for sports).
var top_speed := MAX_SPEED
var _engine_accel := ENGINE_ACCEL
var open_top := false                    # the driver shows (no roof to hide them)
var traffic_owned := false               # spawned by Traffic: cleared, never towed
## The AI at the wheel: a TrafficDriver, or a RaceDriver on the circuit.
## Anything with control(delta) -> Vector3(steer, throttle, handbrake),
## bail(threat), release(), parked and stuck_time.
var autopilot: RefCounted
var driver_atlas: Texture2D              # that driver's look
var _seated_driver: Node3D
var driver: Node3D                       # the player while driven
var speed := 0.0                         # signed forward speed (m/s), for the HUD
var engine_on := false
var health := MAX_HEALTH
var fuel := 1.0                          # 0..1 of a tank
var wrecked := false                     # engine blown: won't start until repaired
var exploded := false

var _visual: Node3D
var _mesh: MeshInstance3D
var _doors := {}                         # false = driver's door, true = passenger's -> pivot
var _door_tweens := {}
var _wheels: Array[Node3D] = []          # fl, fr, rl, rr (hub pivots)
var _spin := 0.0                         # wheel roll angle (rad)
var _steer := 0.0
var _lights: Array[SpotLight3D] = []
var _braking := false                    # foot on the brake: brake lamps burn
var _reversing := false
var _lamp_mat: ShaderMaterial            # this car's own copy, made once its lamps first light
var _lamp_state := Vector4(-1, -1, -1, -1)
var _halos: Array[MeshInstance3D] = []   # head l, head r, tail l, tail r, (reverse l, r)
var _halo_mats: Array[ShaderMaterial] = []
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _marking := false
var _tyre_smoke: CPUParticles3D
var _engine_load: AudioStreamPlayer3D
var _road: AudioStreamPlayer3D
var _audible := false                    # engine loops running (camera close enough to hear)
var _rpm := 0.0
var _gear := 0
var _lean := Vector2.ZERO
var _last_speed_signed := 0.0
var _crash_cool := 0.0
var _parts: Array[MeshInstance3D] = []   # every mesh, for the burnt look
var _smoke: CPUParticles3D
var _smoke_stage := 0                    # 0 none, 1 grey, 2 black, 3 wreck
var _fire: OmniLight3D
var _flames: CPUParticles3D
var _fuse: SceneTreeTimer
var _sputter := 0.0                      # > 0 while the engine cuts out
var _home := Transform3D()               # where it was parked, for the tow truck
## --- car career (scripts/career/car_career.gd) ---
## Id of one of your own cars (or a wreck Max tipped you off about); the
## career saves and spawns these, not SaveGame's parked-car list.
var career_id := ""
## A rusty, dead wreck: flat tyres, won't start, E calls Max's tow instead.
var rusty := false
## Fitted parts, stage 0 (stock) .. 3: engine, tyres, brakes, suspension.
var tune := {"engine": 0, "tyres": 0, "brakes": 0, "suspension": 0}
## Held on the race grid: brakes on, engine revs, nothing moves.
var hold := false
## Scales what crashes do to it (touring races: 0.3, so rubbing doesn't end the day).
var crash_k := 1.0
var _grip_k := 1.0
## --- trunk: every car's boot opens; things put in stay in this car ---
const TRUNK_SLOTS := 6
const TRUNK_OPEN := 1.2                   # lid swing (rad)
const TRUNK_STAND := Vector3(0, 0, -2.85) # where you stand to reach in (local)
const FILLER_STAND := Vector3(-1.3, 0, -1.75)  # beside the fuel flap, rear left quarter
## Entries {"kind": "item", "id": "gas_can"} or {"kind": "gun", "id", "mag", "reserve"}.
var trunk: Array = []
var menu_open := false
var _trunk_lid: Node3D
var _menu_player: Node3D
var _brake_k := 1.0
var _roll_k := 1.0
var _tow_t := 0.0

var _pivot: Node3D
var _spring: SpringArm3D
var _cam: Camera3D
var _look := Vector2.ZERO                # mouse offset from the chase view (yaw, pitch)
var _look_idle := 99.0
var _cam_yaw := 0.0
var _cam_blend := 1.0                    # < 1 while easing in from the on-foot camera
var _cam_from: Transform3D
var _shake := 0.0


func _init(p_paint := Color.WHITE, p_kit := "car") -> void:
	paint = p_paint
	kit = p_kit
	open_top = kit == "sports"
	top_speed = base_top_speed(kit)
	_engine_accel = base_accel(kit)
	fuel = randf_range(0.3, 0.85)         # parked cars aren't full


static func base_top_speed(k: String) -> float:
	if KIT_PERF.has(k):
		return KIT_PERF[k][0]
	return SPORTS_MAX_SPEED if k == "sports" else MAX_SPEED


static func base_accel(k: String) -> float:
	if KIT_PERF.has(k):
		return KIT_PERF[k][1]
	return SPORTS_ACCEL if k == "sports" else ENGINE_ACCEL


## Steering lock at this speed: full lock at walking pace, less as it goes,
## and never so much that the corner would pull more than MAX_CORNER_G.
## (Traffic drivers use the same curve to plan their steering.)
static func steer_lock(v: float) -> float:
	var lock := lerpf(MAX_STEER, HIGH_SPEED_STEER, clampf(absf(v) / 22.0, 0.0, 1.0))
	var v2 := v * v
	if v2 > 1.0:
		lock = minf(lock, atan(MAX_CORNER_G * WHEELBASE / v2))
	return lock


func _ready() -> void:
	collision_layer = Layers.WORLD
	collision_mask = Layers.WORLD | Layers.ENEMY
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	add_to_group("interactables")
	add_to_group("cars")

	_visual = Node3D.new()
	add_child(_visual)
	var mat := EnvProps.material(kit, false, paint)
	_mesh = EnvProps.add(_visual, kit, "car", Vector3.ZERO, 0.0, mat)
	_parts.append(_mesh)
	# Doors and wheels are separate parts, each modelled around its pivot
	# (door hinge, wheel hub) so they can swing and turn.
	for d in [[false, "door_l"], [true, "door_r"]]:
		_doors[d[0]] = _pivot_part(d[1], mat)
	for w in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]:
		_wheels.append(_pivot_part(w, mat))
	_trunk_lid = _pivot_part("trunk", mat)

	# Body + cabin, the same footprint the parked props always had. The body
	# box starts 0.3 m up so the car rolls over kerbs and road edges.
	var shapes := [[Vector3(1.76, 0.5, 4.4), Vector3(0, 0.55, 0)], [Vector3(1.5, 0.45, 1.8), Vector3(0, 1.15, -0.2)]]
	if open_top:   # no roof: just the body (the windscreen is too thin to matter)
		shapes = [[Vector3(1.74, 0.5, 4.3), Vector3(0, 0.55, 0)]]
	for s in shapes:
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
	_home = transform


func _pivot_part(part: String, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = EnvProps.part_origin(kit, part)
	_visual.add_child(pivot)
	_parts.append(EnvProps.add(pivot, kit, part, Vector3.ZERO, 0.0, mat))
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
		Sfx.play(self, "car_door_open", door.global_position, -6.0, 0.05)
		tw.tween_property(door, "rotation:y", target, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(door, "rotation:y", target, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): Sfx.play(self, "car_door", door.global_position, -4.0, 0.05))
	return t


func is_driven() -> bool:
	return driver != null


## Hands the wheel to a traffic driver (or takes it back with null).
func set_autopilot(d: RefCounted) -> void:
	autopilot = d
	if d:
		fuel = maxf(fuel, 0.5)
		if driver_atlas == null:
			driver_atlas = FleeingDriver.random_atlas()
		if open_top and _seated_driver == null:
			_seated_driver = FleeingDriver.seated(self, driver_atlas)
		_set_engine(true)
	elif driver == null:
		_set_engine(false)


func clear_seated_driver() -> void:
	if _seated_driver:
		_seated_driver.queue_free()
		_seated_driver = null


# --- E prompt (the player picks the closest interactable that has one) ------
func interact_prompt(p: Node3D) -> String:
	if driver or p.get("vehicle") != null or menu_open:
		return ""
	if autopilot and absf(speed) > 2.5:
		return ""
	var hands: FoodHands = p.hands
	if hands.holding():
		if hands.state != FoodHands.State.HOLD or autopilot:
			return ""
		if hands.held_id == "gas_can" and _near(p, FILLER_STAND, 1.1):
			return "E  POUR IN THE GAS"
		if _near(p, TRUNK_STAND, 1.3):
			return "E  PUT IN TRUNK" if trunk.size() < TRUNK_SLOTS else "TRUNK FULL"
		return ""
	if not autopilot and _near(p, TRUNK_STAND, 1.3):
		return "E  OPEN TRUNK"
	return "E  GET IN" if _footprint_distance(p.global_position) < 1.1 else ""


func interact(p: Node3D) -> void:
	if driver != null or menu_open:
		return
	var hands: FoodHands = p.hands
	if hands.holding():
		if hands.state != FoodHands.State.HOLD or autopilot:
			return
		if hands.held_id == "gas_can" and _near(p, FILLER_STAND, 1.1):
			_pour_from_can(p)
		elif _near(p, TRUNK_STAND, 1.3) and trunk.size() < TRUNK_SLOTS:
			_face(p, Vector3(0, 0, -SIZE.z * 0.5))
			_swing_trunk(true)
			trunk.append({"kind": "item", "id": hands.held_id})
			hands.stow()
			Sfx.play(self, "drop", null, -6.0)
			get_tree().create_timer(0.8).timeout.connect(func():
				if not menu_open:
					_swing_trunk(false))
		return
	if not autopilot and _near(p, TRUNK_STAND, 1.3):
		open_trunk(p)
		return
	if autopilot:
		autopilot.bail(p)            # the driver jumps out and legs it
	p.enter_vehicle(self)


## True when the player stands within r of a spot beside the car (car space).
func _near(p: Node3D, local_spot: Vector3, r: float) -> bool:
	var l := to_local(p.global_position)
	return Vector2(l.x - local_spot.x, l.z - local_spot.z).length() < r


## Turns him to face a point on the car.
func _face(p: Node3D, local_point: Vector3) -> void:
	var to := to_global(local_point) - p.global_position
	if p.has_method("face"):
		p.face(atan2(-to.x, -to.z))


# --- gas can into the tank ---------------------------------------------------------
func _pour_from_can(p: Node3D) -> void:
	_face(p, Vector3(-SIZE.x * 0.5, 0.9, -1.25))
	var hands: FoodHands = p.hands
	hands.poured.connect(func():
		add_fuel(Food.GALLON)
		var hud := get_tree().get_first_node_in_group("hud")
		if hud:
			hud.message("+1 GALLON · TANK %d%%" % roundi(fuel * 100.0)), CONNECT_ONE_SHOT)
	hands.pour()


# --- trunk -------------------------------------------------------------------------
func _swing_trunk(open: bool) -> void:
	if _trunk_lid == null:
		return
	var tw := create_tween()
	tw.tween_property(_trunk_lid, "rotation:x", TRUNK_OPEN if open else 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	Sfx.play(self, "door_open" if open else "door_close", null, -4.0)


func open_trunk(p: Node3D) -> void:
	_face(p, Vector3(0, 0, -SIZE.z * 0.5))
	_swing_trunk(true)
	menu_open = true
	_menu_player = p
	p.menu = self


func close_menu() -> void:
	menu_open = false
	if _menu_player and _menu_player.get("menu") == self:
		_menu_player.menu = null
	_menu_player = null
	_swing_trunk(false)


static func trunk_name(e: Dictionary) -> String:
	if e.kind == "gun":
		return "%s  (%d)" % [String(Weapons.BY_ID[e.id].name).to_upper(), int(e.mag) + int(e.reserve)]
	return Food.MENU[e.id].name


func menu_title() -> String:
	return "TRUNK · %d/%d" % [trunk.size(), TRUNK_SLOTS]


## Rows: take each thing in the trunk, then put in any gun you carry.
func _trunk_rows() -> Array:
	var rows := []
	for i in trunk.size():
		rows.append({"do": "take", "i": i})
	var p := _menu_player
	if p and trunk.size() < TRUNK_SLOTS:
		for s in Weapons.GUN_SLOTS:
			if p.slot_is_gun(s):
				rows.append({"do": "put_gun", "slot": s})
	return rows


func menu_entries() -> Array:
	var out := []
	var rows := _trunk_rows()
	for k in rows.size():
		var r: Dictionary = rows[k]
		if r.do == "take":
			out.append({"key": str(k + 1), "name": "TAKE " + trunk_name(trunk[r.i]), "status": " ", "price": 0, "affordable": true})
		else:
			var slot: Dictionary = _menu_player.weapons[r.slot]
			out.append({"key": str(k + 1), "name": "PUT IN " + String(slot.data.name).to_upper(),
				"detail": "from your " + ("holster" if r.slot == Weapons.SLOT_HANDGUN else "back"), "status": " ", "price": 0, "affordable": true})
	if out.is_empty():
		out.append({"key": "", "name": "EMPTY", "detail": "hold something and press E at the trunk to put it in", "status": " ", "price": 0, "affordable": false})
	return out


func menu_footer() -> String:
	return "GAS %d%%" % roundi(fuel * 100.0)


func menu_hints() -> Array:
	return [["E", "CLOSE"]]


func menu_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if k == KEY_E or k == KEY_BACKSPACE:
			close_menu()
			return true
		if k >= KEY_1 and k <= KEY_9:
			menu_pick(k - KEY_1)
			return true
	return false


func menu_pick(index: int) -> void:
	var rows := _trunk_rows()
	if index < 0 or index >= rows.size() or _menu_player == null:
		return
	var p := _menu_player
	var r: Dictionary = rows[index]
	var hud := get_tree().get_first_node_in_group("hud")
	if r.do == "put_gun":
		var slot: Dictionary = p.weapons[r.slot]
		trunk.append({"kind": "gun", "id": slot.data.id, "mag": slot.mag, "reserve": slot.reserve})
		p.stow_gun(r.slot)
		Sfx.play(self, "drop", null, -6.0)
		return
	var e: Dictionary = trunk[r.i]
	if e.kind == "item":
		if p.hands.holding():
			if hud:
				hud.message("HANDS FULL")
			return
		trunk.remove_at(r.i)
		p.hands.hold(e.id)
		close_menu()
	else:
		if _take_gun(p, e):
			trunk.remove_at(r.i)
		elif hud:
			hud.message("HOLSTER FULL" if Weapons.slots_for(e.id).has(Weapons.SLOT_HANDGUN) else "BOTH SLINGS FULL")


## A gun out of the trunk: the same kind as one you carry gives you its
## ammo, else it goes in a free gun slot. Returns false when there's no room.
func _take_gun(p: Node3D, e: Dictionary) -> bool:
	var have: int = p.gun_slot_of(e.id)
	if have >= 0:
		var slot: Dictionary = p.weapons[have]
		slot.reserve = mini(slot.data.max_reserve, slot.reserve + int(e.mag) + int(e.reserve))
		Sfx.play(self, "pickup")
		return true
	var s: int = p.free_slot_for(e.id)
	if s >= 0:
		p.give_gun(s, e.id, int(e.mag), int(e.reserve))
		Sfx.play(self, "pickup")
		return true
	return false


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


func seat_position(passenger := false) -> Vector3:
	return to_global(PASSENGER_SEAT if passenger else SEAT)


## True when there's room to stand at that door (nothing parked or built there).
func door_clear(passenger := false) -> bool:
	var probe := CapsuleShape3D.new()
	probe.radius = 0.38
	probe.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis(), door_position(passenger) + Vector3(0, 0.95, 0))
	q.collision_mask = Layers.WORLD | Layers.ENEMY
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Where the player can step out: driver's door, else the passenger side.
## Returns null when both are blocked.
func exit_position() -> Variant:
	for side in [false, true]:
		if door_clear(side):
			return door_position(side)
	return null


## Waypoints (car space) that walk someone at `from` (world) round the car to
## a door without cutting through it: along their own side, round the nearer
## end, and up to the door. The last point is the door itself.
func path_to_door(from: Vector3, passenger := false) -> Array[Vector3]:
	var l := to_local(from)
	var s := -1.0 if passenger else 1.0
	var door: Vector3 = PASSENGER_DOOR if passenger else DOOR
	var out: Array[Vector3] = []
	if l.x * s < SIZE.x * 0.5 + 0.1:                 # not on the door's side yet
		var end := 1.0 if l.z > door.z else -1.0
		if l.x * s < -(SIZE.x * 0.5 + 0.1):          # on the far side: round both corners
			out.append(Vector3(-s * AROUND.x, 0, end * AROUND.y))
		out.append(Vector3(s * AROUND.x, 0, end * AROUND.y))
	out.append(door)
	return out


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
	if wrecked or fuel <= 0.0:
		Sfx.play(self, "crank_fail", global_position, -3.0, 0.03)
		_tell("ENGINE'S BLOWN" if wrecked else "OUT OF GAS")
		return
	Sfx.play(self, "car_start", global_position, -3.0, 0.03)
	_set_engine(true)
	if fuel < LOW_FUEL:
		_tell("LOW ON GAS")


func _set_engine(on: bool) -> void:
	engine_on = on
	for l in _lights:
		l.visible = on
	if on and _engine == null:
		_engine = _loop_player("engine_idle")
		_engine_load = _loop_player("engine_load")
		_road = _loop_player("road_noise", Vector3(0, 0.3, 0))
		_skid = _loop_player("skid", Vector3(0, 0.2, 0))
	if _engine:
		_audible = on
		for a in [_engine, _engine_load, _road, _skid]:
			(a as AudioStreamPlayer3D).volume_db = -60.0
			(a as AudioStreamPlayer3D).playing = on and (a == _engine or a == _engine_load)


## A looping sound on the car: engine at the front, tyres at the wheels.
## Doppler on, so a passing car's note drops as it goes by.
func _loop_player(sound: String, at := Vector3(0, 0.6, 1.5)) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	var s := Sfx.stream(sound)
	if s is AudioStreamOggVorbis:
		s = (s as AudioStreamOggVorbis).duplicate()
		(s as AudioStreamOggVorbis).loop = true
	a.stream = s
	a.bus = Mixer.SFX
	a.unit_size = 7.0
	a.max_distance = 90.0
	a.max_db = 0.0
	a.attenuation_filter_cutoff_hz = 9000.0
	a.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	a.position = at
	add_child(a)
	return a


# --- driving ------------------------------------------------------------------------
## Traffic deep in the fog, past where it's drawn: simulated every
## FAR_STEP physics ticks with that much time at once (Antonio 2026-12-10,
## "park far-away cars"). Same route and speeds, a third of the cost.
const FAR_AWAY := 85.0
const FAR_STEP := 3
var _far_n := 0
var _far_k := 1.0                  # ticks this step stands for


func _physics_process(delta: float) -> void:
	_far_k = 1.0
	if driver == null and autopilot is TrafficDriver:     # racers always run in full
		var cam := get_viewport().get_camera_3d()
		if cam and cam.global_position.distance_squared_to(global_position) > FAR_AWAY * FAR_AWAY:
			_far_n += 1
			if _far_n < FAR_STEP:
				return
			_far_k = float(_far_n)
			delta *= _far_k
		_far_n = 0
	_crash_cool = maxf(_crash_cool - delta, 0.0)
	if driver == null and autopilot == null and velocity.length_squared() < 0.0001:
		return                                   # parked: costs nothing

	var input := Vector2.ZERO
	var handbrake := false
	if driver and driver.is_seated() and not driver.dead and TouchControls.playing():
		input.x = Input.get_axis("move_right", "move_left")      # + = steer left
		input.y = Input.get_axis("move_back", "move_forward")    # + = throttle
		handbrake = Input.is_action_pressed("jump")
	if driver == null and autopilot:
		var c: Vector3 = autopilot.control(delta)   # traffic or a racer: the AI works the pedals
		input = Vector2(c.x, c.y)
		handbrake = c.z > 0.5
	elif driver == null:
		handbrake = true                          # abandoned: rolls to a stop
	if hold:
		input.y = minf(input.y, 0.0)
		handbrake = true

	var fwd := global_basis.z
	var side := global_basis.x
	var v_f := velocity.dot(fwd)
	var v_s := velocity.dot(side)
	# A dead engine still steers and brakes, but won't pull or reverse.
	if not engine_on and (input.y > 0.0 or v_f <= 0.5):
		input.y = 0.0
	var power := _engine_power(delta)
	if engine_on and autopilot == null:
		_burn_fuel(delta, v_f, maxf(input.y, 0.0))

	# Throttle, brake and reverse along the car's nose.
	var accel := 0.0
	if input.y > 0.0:
		if v_f < -0.5:
			accel = BRAKE_DECEL * _brake_k
		else:
			# Pull fades toward the top speed; the engine also covers the air
			# drag (applied below), so it really reaches it and then holds there.
			var fade := maxf(1.0 - maxf(v_f, 0.0) / top_speed, 0.06)
			accel = _engine_accel * power * input.y * fade * (1.0 if v_f > 3.0 else 1.25)
			if v_f > 0.0 and v_f < top_speed:
				accel += AIR_DRAG * v_f * v_f * power * input.y
	elif input.y < 0.0:
		if v_f > 0.5:
			accel = -BRAKE_DECEL * _brake_k
		else:
			accel = -REVERSE_ACCEL * power * clampf(1.0 + v_f / MAX_REVERSE, 0.0, 1.0)
	_braking = engine_on and ((input.y < 0.0 and v_f > 0.5) or (input.y > 0.0 and v_f < -0.5) \
			or (autopilot != null and handbrake and absf(v_f) < 0.5))   # traffic holds the foot brake when stopped
	_reversing = engine_on and not _braking and (v_f < -0.3 or input.y < 0.0) and input.y <= 0.0
	v_f += accel * delta
	if input.y > 0.0 and v_f > top_speed:
		v_f = maxf(top_speed, v_f - BRAKE_DECEL * 0.25 * delta)   # rev limiter (downhill or hit from behind)
	var drag := ROLL_DRAG + AIR_DRAG * v_f * v_f
	if handbrake:
		drag += HANDBRAKE_DECEL
	if input.y == 0.0 or handbrake or power <= 0.0:
		v_f = move_toward(v_f, 0.0, drag * delta)
	else:
		v_f -= signf(v_f) * AIR_DRAG * v_f * v_f * delta
		if v_f > top_speed - 0.3 and power * input.y >= 0.99:
			v_f = top_speed                        # flat out: holds the top speed

	# Steering: the wheel turns at a fixed rate; less lock at speed.
	var lock := steer_lock(v_f)
	# your Driving stat turns the wheel quicker and holds the road better
	var skill := Stats.mult("driving", 0.3) if driver else 1.0
	lock *= 1.0 + (_grip_k - 1.0) * 0.6                  # sticky tyres hold a tighter line at speed
	_steer = move_toward(_steer, input.x * lock, STEER_RATE * skill * delta)
	var yaw_rate := v_f * tan(_steer) / WHEELBASE
	if absf(v_f) < 1.0 and input.y != 0.0:
		yaw_rate += _steer * 0.8 * signf(input.y)  # wriggle free when nosed into a wall
	if handbrake and absf(v_f) > 4.0:
		yaw_rate *= 1.35                          # tail swings round
	rotate_y(yaw_rate * delta)

	# Tyres kill sideways slide; the handbrake lets it drift.
	var grip := HANDBRAKE_GRIP if handbrake else GRIP * skill * _grip_k
	v_s = move_toward(v_s, 0.0, grip * delta)

	fwd = global_basis.z
	side = global_basis.x
	var before := fwd * v_f + side * v_s
	velocity = before * _far_k              # a far step covers _far_k ticks
	move_and_slide()
	_after_move(before, delta)

	speed = velocity.dot(global_basis.z)
	if driver == null and autopilot == null and absf(speed) < 0.05:
		velocity = Vector3.ZERO
	_stick_to_ground(delta)
	_update_body(delta, v_s)
	_update_wheels(delta)
	if _far_k == 1.0:
		_update_marks(input.y, handbrake, v_f, v_s)   # nobody sees tyre marks in the fog
	_update_sound(delta, input.y, absf(v_s))


func _process(delta: float) -> void:
	if _cam:
		_update_camera(delta)
	if _fire:
		_fire.light_energy = (1.2 + randf() * 0.9) * (1.6 if not exploded else 1.0)
	_tow_check(delta)
	_update_lamps()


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
		if body is Car:
			if into > CRASH_SAFE:
				(body as Car).take_damage((into - CRASH_SAFE) * CRASH_DAMAGE * 0.6 * (body as Car).crash_k)
		elif body and body.has_method("apply_damage") and into > 4.0 and driver:
			body.apply_damage(into * 9.0, {
				"position": c.get_position(), "normal": n, "direction": before.normalized(),
				"source": driver, "kind": "car",
			})
	velocity = get_real_velocity() / _far_k   # what's left after the walls
	velocity.y = 0.0
	if impact > 2.5 and _crash_cool <= 0.0:
		_crash_cool = 0.4
		_shake = clampf(impact / 12.0, 0.15, 1.0)
		Sfx.play(self, "crash", global_position, clampf(-14.0 + impact, -12.0, 2.0), 0.1)
		crashed.emit(impact)
		if driver and impact > CRASH_SAFE:
			Stats.gain("driving", Stats.GAIN.crash)
		if impact > CRASH_SAFE:
			take_damage((impact - CRASH_SAFE) * CRASH_DAMAGE * crash_k)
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
	var target := Vector2(clampf(-long_accel * 0.006, -0.05, 0.05), clampf(lat * 0.006 + v_s * 0.004, -0.06, 0.06)) * _roll_k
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


## Rubber on the road (SkidMarks) and tyre smoke: rear tyres mark in a
## slide, under the handbrake and when spinning up from a standstill; all
## four under hard braking at speed, the fronts too in a big slide.
func _update_marks(throttle: float, handbrake: bool, v_f: float, v_s: float) -> void:
	var slide := absf(v_s)
	var fast := absf(v_f)
	var rear := clampf((slide - 1.6) / 4.0, 0.0, 1.0)
	var front := clampf((slide - 3.5) / 5.0, 0.0, 1.0) * 0.7
	if handbrake and fast > 3.0:
		rear = maxf(rear, clampf(fast / 14.0, 0.35, 0.9))
	if _braking and v_f > 7.0 and throttle < -0.9 and (driver != null or autopilot is RaceDriver):
		var lock := clampf((v_f - 7.0) / 12.0, 0.2, 0.65)
		rear = maxf(rear, lock)
		front = maxf(front, lock)
	if throttle > 0.9 and v_f > 0.3 and v_f < 6.0 and engine_on and _engine_accel > 11.0:
		rear = maxf(rear, 0.55 * (1.0 - v_f / 6.0))          # the strong cars spin up
	if wrecked or exploded:
		rear = 0.0
		front = 0.0
	if rear <= 0.02 and front <= 0.02 and _marking == false:
		_smoke_tyres(0.0)
		return
	_marking = rear > 0.02 or front > 0.02
	var marks := SkidMarks.get_for(get_tree())
	var dir := velocity.normalized() if velocity.length_squared() > 0.25 else global_basis.z
	for i in _wheels.size():
		var w: Node3D = _wheels[i]
		var p := w.global_position
		p.y = global_position.y
		marks.mark("%d:%d" % [get_instance_id(), i], p, dir, front if i < 2 else rear)
	_smoke_tyres(rear)


func _smoke_tyres(k: float) -> void:
	if _tyre_smoke == null:
		if k < 0.45:
			return
		_tyre_smoke = CPUParticles3D.new()
		_tyre_smoke.amount = 24
		_tyre_smoke.lifetime = 1.4
		_tyre_smoke.local_coords = false
		_tyre_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_tyre_smoke.emission_box_extents = Vector3(0.8, 0.05, 0.2)
		_tyre_smoke.direction = Vector3(0, 1, 0)
		_tyre_smoke.spread = 40.0
		_tyre_smoke.initial_velocity_min = 0.4
		_tyre_smoke.initial_velocity_max = 1.2
		_tyre_smoke.gravity = Vector3(0, 0.3, 0)
		_tyre_smoke.scale_amount_min = 0.6
		_tyre_smoke.scale_amount_max = 1.4
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(1, 1.6))
		_tyre_smoke.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(0.8, 0.8, 0.8, 0.35))
		grad.set_color(1, Color(0.8, 0.8, 0.8, 0.0))
		_tyre_smoke.color_ramp = grad
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 0.9)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var puff := GradientTexture2D.new()       # soft round puff, not a square
		puff.fill = GradientTexture2D.FILL_RADIAL
		puff.fill_from = Vector2(0.5, 0.5)
		puff.fill_to = Vector2(1.0, 0.5)
		puff.width = 32
		puff.height = 32
		var pg := Gradient.new()
		pg.set_color(0, Color(1, 1, 1, 1))
		pg.set_color(1, Color(1, 1, 1, 0))
		puff.gradient = pg
		m.albedo_texture = puff
		q.material = m
		_tyre_smoke.mesh = q
		_tyre_smoke.position = Vector3(0, 0.3, -WHEELBASE * 0.5)
		add_child(_tyre_smoke)
	_tyre_smoke.emitting = k >= 0.45


## Three fake gears so the engine note climbs and drops while accelerating.
func _update_sound(delta: float, throttle: float, slide: float) -> void:
	if _engine == null or not engine_on:
		return
	# Every playing sound costs work each physics tick (in the browser each
	# one is a call into the page's audio, the main cost of a web frame with
	# traffic about). So the loops only play while the camera is close enough
	# to hear them, the tyre loops only while there is something to hear.
	var cam := get_viewport().get_camera_3d()
	var near := cam == null or cam.global_position.distance_squared_to(global_position) < HEAR_FROM * HEAR_FROM
	if near != _audible:
		_audible = near
		_engine.playing = near
		_engine_load.playing = near
	if not near:
		_road.playing = false
		_skid.playing = false
		return
	var v := absf(speed)
	var gears: Array[float] = [0.0, 7.0, 14.0, 22.0, top_speed + 1.0]
	_gear = 0
	while _gear < gears.size() - 2 and v > gears[_gear + 1]:
		_gear += 1
	var span: float = gears[_gear + 1] - gears[_gear]
	var target: float = (v - gears[_gear]) / span
	if _gear > 0:
		target = 0.25 + target * 0.75
	target = maxf(target, 0.0)
	if throttle != 0.0 and v < 1.0:
		target = 0.35                              # revving at a standstill
	_rpm = lerpf(_rpm, target, minf(1.0, delta * 6.0))
	# Two recordings: the idle, and the engine working hard. The idle fades
	# out as the revs climb and the load note fades in, both pitched with the
	# revs; a gear change drops the revs and the note falls with them.
	var load := clampf((_rpm - 0.1) / 0.5, 0.0, 1.0)
	var push := 3.0 if throttle > 0.0 else 0.0
	var e_pitch := 0.9 + _rpm * 0.6
	var l_pitch := 0.62 + _rpm * 0.62
	var e_db := -8.0 + linear_to_db(maxf(1.0 - load, 0.0001))
	var l_db := -9.0 + push + linear_to_db(maxf(load, 0.0001))
	if _sputter > 0.0:
		e_pitch *= 0.7
		l_pitch *= 0.7
		e_db -= 9.0
		l_db -= 9.0
	_tune(_engine, e_db, e_pitch)
	_tune(_engine_load, l_db, l_pitch)
	# Tyres on the road: louder with speed, a deep rumble on the old setts.
	var ground := Footsteps.surface_at(get_tree(), global_position)
	var roll := clampf(v / 18.0, 0.0, 1.0)
	var setts := ground == "stone" or ground == "gravel"
	_loop_on(_road, v >= 0.5)
	if v >= 0.5:
		_tune(_road, -20.0 + roll * 12.0 + (5.0 if setts else 0.0), (0.7 if setts else 0.85) + roll * 0.4)
		var cut := 1800.0 if setts else 9000.0
		if _road.attenuation_filter_cutoff_hz != cut:
			_road.attenuation_filter_cutoff_hz = cut
	var skid := clampf((slide - 2.0) / 6.0, 0.0, 1.0)
	_loop_on(_skid, skid > 0.0)
	if skid > 0.0:
		_tune(_skid, lerpf(-30.0, -4.0, skid), 0.9 + skid * 0.2)


const HEAR_FROM := 95.0                  # m: the loops' max_distance is 90, silent past it


## Start/stop a loop only when it changes (a restart would jump the sound).
func _loop_on(a: AudioStreamPlayer3D, on: bool) -> void:
	if a.playing != on:
		if on:
			a.volume_db = -60.0
		a.playing = on


## Set a loop's level and pitch only when they really moved: each change is
## sent on to the audio (in the browser, a call into the page every time).
func _tune(a: AudioStreamPlayer3D, db: float, pitch: float) -> void:
	if absf(a.volume_db - db) > 0.25:
		a.volume_db = db
	if absf(a.pitch_scale - pitch) > 0.004:
		a.pitch_scale = pitch


# --- fuel -------------------------------------------------------------------------
func _burn_fuel(delta: float, v_f: float, throttle: float) -> void:
	var before := fuel
	fuel -= (FUEL_IDLE + FUEL_PER_M * absf(v_f) * (0.6 + 0.8 * throttle)) * delta
	if before >= LOW_FUEL and fuel < LOW_FUEL:
		_tell("LOW ON GAS")
	if fuel <= 0.0:
		fuel = 0.0
		_stall("fuel")


## Adds fuel (0..1 of a tank). Returns how much went in.
func add_fuel(amount: float) -> float:
	var room := 1.0 - fuel
	var put := clampf(amount, 0.0, room)
	fuel += put
	return put


## Engine pull, 0..1: a battered engine is weaker and splutters, and so does
## one running on the last drops in the tank.
func _engine_power(delta: float) -> float:
	_sputter = maxf(_sputter - delta, 0.0)
	if not engine_on:
		return 0.0
	var h := health / MAX_HEALTH
	var rough := h < LIMP_AT or fuel < 0.04
	if rough and _sputter <= 0.0 and randf() < delta * (0.5 if fuel >= 0.04 else 0.9):
		_sputter = randf_range(0.2, 0.45)
	if _sputter > 0.0:
		return 0.0
	return 1.0 if h >= LIMP_AT else lerpf(0.55, 1.0, h / LIMP_AT)


func _stall(reason: String) -> void:
	if not engine_on:
		return
	_set_engine(false)
	Sfx.play(self, "engine_die", global_position, -2.0, 0.03)
	_tell("OUT OF GAS" if reason == "fuel" else "ENGINE'S BLOWN")
	broke_down.emit(reason)


# --- damage ---------------------------------------------------------------------------
## Bullets (the player's and the gangsters'). Returns hit = false so shooting
## a car never shows a hit marker.
func apply_damage(amount: float, info: Dictionary) -> Dictionary:
	var at: Vector3 = info.get("position", global_position + Vector3(0, 0.9, 0))
	var n: Vector3 = info.get("normal", Vector3.UP)
	Fx.impact(self, at, n, "spark")
	Sfx.play(self, "metal_hit", at, -8.0, 0.15)
	if autopilot:
		var src = info.get("source")
		autopilot.bail(src if src is Node3D else null)   # shot at: the driver runs
	take_damage(amount * BULLET_SHARE)
	return {"hit": false}


func take_damage(amount: float) -> void:
	if amount <= 0.0 or wrecked:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		if autopilot:
			autopilot.bail(null)
		_wreck()
	_update_smoke()


func _wreck() -> void:
	wrecked = true
	_stall("wrecked")
	if not engine_on and driver == null:
		broke_down.emit("wrecked")
	Sfx.play(self, "crash", global_position, 0.0, 0.05)
	_fire = OmniLight3D.new()
	_fire.light_color = Color(1.0, 0.5, 0.2)
	_fire.omni_range = 4.0
	_fire.position = Vector3(0, 1.1, 1.6)
	_visual.add_child(_fire)
	_flames = Fx.flames(_visual, Vector3(0, 0.95, 1.45))
	_tell("GET OUT!")
	_fuse = get_tree().create_timer(FUSE_TIME, false)
	_fuse.timeout.connect(_explode)


## The bang: fireball, the car jumps, everything close gets hurt and
## nearby cars take blast damage (enough to set off a chain).
func _explode() -> void:
	if not wrecked or exploded:
		return
	exploded = true
	_set_burnt(true)
	var at := global_position + Vector3(0, 0.8, 0)
	Fx.explosion(self, at)
	Sfx.play(self, "explosion", at, 6.0, 0.05)
	_fire.omni_range = 6.0
	var hop := create_tween()
	hop.tween_property(_visual, "position:y", 0.9, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.parallel().tween_property(_visual, "rotation:z", randf_range(-0.12, 0.12), 0.18)
	hop.tween_property(_visual, "position:y", 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	hop.tween_callback(func(): Sfx.play(self, "crash", global_position, -2.0, 0.1))
	# whoever's still inside is thrown out at the door
	var hit := {}
	if driver and driver.has_method("_leave_vehicle_now"):
		var p: Node3D = driver
		hit[p] = true
		p._leave_vehicle_now()
		p.apply_damage(BLAST_DAMAGE * 0.6, {"source": self, "kind": "explosion"})
	for group in ["player", "enemies", "cars"]:
		for n in get_tree().get_nodes_in_group(group):
			if n == self or hit.has(n) or not (n is Node3D):
				continue
			hit[n] = true
			var d := (n as Node3D).global_position.distance_to(global_position)
			if d > BLAST_RADIUS:
				continue
			var dmg := BLAST_DAMAGE * (1.0 - d / BLAST_RADIUS)
			if n is Car:
				(n as Car).take_damage(dmg * 0.8)
			elif n.has_method("apply_damage") and not n.get("dead"):
				var dir: Vector3 = ((n as Node3D).global_position - global_position).normalized()
				n.apply_damage(dmg, {"position": (n as Node3D).global_position + Vector3(0, 1.0, 0),
						"normal": -dir, "direction": dir, "source": self, "kind": "explosion"})


## The body's material: the kit in this car's paint, or rusted through.
func body_material() -> Material:
	if not rusty:
		return EnvProps.material(kit, false, paint)
	var m := EnvProps.material(kit, false, paint).duplicate() as ShaderMaterial
	m.set_shader_parameter("rust", 1.0)
	return m


## Turns this car into (or back out of) a rusty barn find: rust, dust and
## flat tyres, engine seized. Max's restore calls it with false.
func set_rusty(on: bool) -> void:
	rusty = on
	for m in _parts:
		m.material_override = body_material()
	_visual.position.y = -0.03 if on else 0.0          # soft old tyres
	for w in _wheels:
		w.scale = Vector3(1.0, 0.92, 1.0) if on else Vector3.ONE
	apply_tune(tune)
	if on:
		_set_engine(false)


## Fits Max's parts: each stage of engine adds power and top speed, tyres
## grip, brakes stopping power, suspension less body roll and a little grip.
func apply_tune(t: Dictionary) -> void:
	tune = t.duplicate()
	var base_top := base_top_speed(kit)
	var base_acc := base_accel(kit)
	var e := int(tune.get("engine", 0))
	top_speed = base_top * (1.0 + 0.09 * e)
	_engine_accel = base_acc * (1.0 + 0.14 * e)
	if rusty:          # a tired old engine: gets you to Max, slowly
		top_speed *= 0.55
		_engine_accel *= 0.65
	_grip_k = 1.0 + 0.12 * int(tune.get("tyres", 0)) + 0.04 * int(tune.get("suspension", 0))
	_brake_k = 1.0 + 0.15 * int(tune.get("brakes", 0))
	_roll_k = 1.0 - 0.22 * int(tune.get("suspension", 0))


## Back to new: health, paint, smoke (the gas pump's repair and the tow).
func repair() -> void:
	health = MAX_HEALTH
	wrecked = false
	exploded = false
	_visual.position = Vector3.ZERO
	_set_burnt(false)
	if _fuse and _fuse.timeout.is_connected(_explode):
		_fuse.timeout.disconnect(_explode)
	_fuse = null
	if _fire:
		_fire.queue_free()
		_fire = null
	if _flames:
		_flames.queue_free()
		_flames = null
	_update_smoke()
	if rusty:              # a fix-up at the pump doesn't take the rust off
		set_rusty(true)


func _set_burnt(on: bool) -> void:
	var mat: Material = EnvProps.material(kit, false, paint.darkened(0.6), Color(0.55, 0.5, 0.46)) if on \
			else body_material()
	for m in _parts:
		m.material_override = mat
	_lamp_mat = null                         # dead lamps; a fresh copy once repaired and lit
	_lamp_state = Vector4(-1, -1, -1, -1)


# --- lamps ------------------------------------------------------------------------
## Headlights and tail lights burn whenever the engine runs; the tail lamps
## burn brighter red under braking, and the reverse lamp lights going back.
## The lenses glow through the car shader (models/env/<kit>_lamps.png); at
## night each lamp also gets a soft halo.
func _update_lamps() -> void:
	var on := engine_on and not wrecked and not exploded
	if not on and _lamp_mat == null:
		return                                   # parked and dark: costs nothing
	var n := DayNight.night
	var head := lerpf(HEAD_GLOW.x, HEAD_GLOW.y, n) if on else 0.0
	var tail := 0.0
	if on:
		tail = lerpf(BRAKE_GLOW.x, BRAKE_GLOW.y, n) if _braking else lerpf(TAIL_GLOW.x, TAIL_GLOW.y, n)
	var rev := lerpf(REVERSE_GLOW.x, REVERSE_GLOW.y, n) if on and _reversing else 0.0
	var state := Vector4(head, tail, rev, n)
	if state.is_equal_approx(_lamp_state):
		return
	_lamp_state = state
	if _lamp_mat == null:
		if exploded or wrecked:
			return
		_lamp_mat = (_parts[0].material_override as ShaderMaterial).duplicate()
		_lamp_mat.set_shader_parameter("lamp_texture", LAMP_TEXTURES[kit])
		for m in _parts:
			m.material_override = _lamp_mat
	_lamp_mat.set_shader_parameter("head_lamps", head)
	_lamp_mat.set_shader_parameter("tail_lamps", tail)
	_lamp_mat.set_shader_parameter("reverse_lamps", rev)
	_update_halos(head, tail, rev, n)


func _update_halos(head: float, tail: float, rev: float, n: float) -> void:
	var show := n > 0.05 and (head > 0.0 or tail > 0.0)
	if show and _halos.is_empty():
		var specs := [[LAMPS, Color(1.0, 0.86, 0.6), 0.75, 1.0], [TAIL_LAMPS, Color(1.0, 0.07, 0.03), 0.6, -1.0]]
		if kit == "car":
			specs.append([REVERSE_LAMPS, Color(0.95, 0.95, 0.9), 0.4, -1.0])
		for spec in specs:
			var mat := ShaderMaterial.new()
			mat.shader = HALO_SHADER
			mat.set_shader_parameter("color", spec[1])
			_halo_mats.append(mat)
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE * spec[2]
			for p in spec[0]:
				var h := MeshInstance3D.new()
				h.mesh = quad
				h.material_override = mat
				h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				h.position = p + Vector3(0, 0, 0.12 * spec[3])     # just proud of the lens
				h.rotation.y = 0.0 if spec[3] > 0.0 else PI          # +Z points out of the lamp
				h.visibility_range_end = EnvProps.VIEW_DISTANCE
				_visual.add_child(h)
				_halos.append(h)
	for i in _halos.size():
		_halos[i].visible = show and (i < 4 or rev > 0.0)
	if show:
		_halo_mats[0].set_shader_parameter("strength", head * 0.6 * n)
		_halo_mats[1].set_shader_parameter("strength", tail * 0.8 * n)
		if _halo_mats.size() > 2:
			_halo_mats[2].set_shader_parameter("strength", rev * 0.6 * n)


## Bonnet smoke: grey when hurt, black when limping, thick when wrecked.
func _update_smoke() -> void:
	var h := health / MAX_HEALTH
	var stage := 3 if wrecked else (2 if h < LIMP_AT else (1 if h < SMOKE_AT else 0))
	if stage == _smoke_stage:
		return
	_smoke_stage = stage
	if _smoke:
		_smoke.queue_free()
		_smoke = null
	if stage == 0:
		return
	var p := CPUParticles3D.new()
	p.amount = [0, 12, 18, 26][stage]
	p.lifetime = [0.0, 2.0, 2.2, 2.6][stage]
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 0.4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	puff.material = m
	p.mesh = puff
	var col: Color = [Color.WHITE, Color(0.7, 0.7, 0.68), Color(0.22, 0.22, 0.22), Color(0.1, 0.1, 0.1)][stage]
	var ramp := Gradient.new()
	ramp.set_color(0, Color(col, 0.9))
	ramp.set_color(1, Color(col.lightened(0.15), 0.0))
	p.color_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.4))
	p.scale_amount_curve = grow
	p.direction = Vector3(0, 1, 0)
	p.spread = 18.0
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 1.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.45, 0.05, 0.3)
	p.local_coords = false
	p.position = Vector3(0, 0.98, 1.45)       # over the engine, under the bonnet's front
	_visual.add_child(p)
	p.emitting = true
	_smoke = p


# --- tow truck ------------------------------------------------------------------------
## A dead car (wrecked or dry) nobody's near gets quietly put back where it
## was parked, fixed and with some gas, so the street never runs out of cars.
## Both spots have to be deep in the fog, so nobody sees it happen.
func _tow_check(delta: float) -> void:
	if driver != null or traffic_owned or rusty or hold or not (wrecked or fuel <= 0.0):
		_tow_t = 0.0
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	var far := p.global_position.distance_to(global_position) > TOW_DISTANCE \
			and p.global_position.distance_to(_home.origin) > TOW_DISTANCE
	_tow_t = _tow_t + delta if far else 0.0
	if _tow_t < TOW_TIME:
		return
	_tow_t = 0.0
	velocity = Vector3.ZERO
	speed = 0.0
	transform = _home
	repair()
	fuel = maxf(fuel, randf_range(0.3, 0.6))


func _tell(text: String) -> void:
	if driver == null:
		return
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.message(text, Color(1.0, 0.75, 0.3))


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
	_cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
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
	var t := clampf(absf(speed) / top_speed, 0.0, 1.0)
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
