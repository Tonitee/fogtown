class_name RaidGuard
extends Gangster
## A gang member in a hideout. Goes about a routine (a post, a patrol, cards,
## sleep, a smoke, the bar or the stove) and notices the player by sight and
## sound with a suspicion meter:
##
##   0 .. 1   yellow: stops, looks, then walks over to check (INVESTIGATE)
##   1 .. 2   still yellow but filling fast; hearing alone stops at 1.95
##   2        red, spotted: shouts, fights (Gangster combat), someone runs
##            for the alarm bell
##
## Sight: about a 100 degree cone, 25 m in the light / 12 m in the dark, a
## couple of metres all round. Unarmed and upright in the public bar the
## player is just a customer.
## Police tools on a guard: take down from behind (paired clip), arrest a
## downed, sleeping or surrendered one (cuffs), "Police! Hands up!" (aim at
## him: lookouts and staff always give up, soldiers half the time, the
## enforcer and the boss never).

enum Mode { ROUTINE, CURIOUS, INVESTIGATE, SEARCH, BELL, COMBAT, COWER, SURRENDER, TAKEN, DOWN, CUFFED }

const WALK := 1.35
const BRISK := 1.9
const RUN := 3.6
const RUN_ANIM_SPEED := 6.5       # tools/hero/gait.py RUN (reference speed of "run")
const JOG_ANIM_SPEED := 3.6
const FOV_COS := 0.64             # cos(50 deg): a 100 degree cone
const CLOSE := 2.2                # sensed all round inside this
const TAKEDOWN_GAP := 0.34        # tools/hero/raid_anims.py: victim this far in front
const TAKEDOWN_TIME := 3.2
const CUFF_TIME := 1.6
const LOOP_CLIPS := ["smoke", "counter", "sit_cards", "cuffed_kneel", "cuffed_lie", "sleep", "sit_bar", "lockpick"]

var hideout: Node
## post, patrol, cards, sleep, bar, cook, boss, hunter
var role := "post"
var armed := true
var surrender_chance := 0.5
var civilian := false              # a gambler or punter: never runs for the bell, just cowers
var idle_clip := "idle"
var route: Array = []              # patrol: [[local pos, wait s, clip], ...]
var seat_offset := Vector3.ZERO    # body offset while sitting / lying (local to the body)

var mode := Mode.ROUTINE
var suspicion := 0.0
var _home := Vector3.ZERO
var _home_yaw := 0.0
var _route_i := 0
var _wait := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _goal := Vector3.ZERO
var _speed := 0.0
var _noticed := Vector3.ZERO
var _look_t := 0.0
var _search_t := 0.0
var _sees_player := false
var _sense_t := 0.0
var _bell_at := Vector3.ZERO
var _fixing := false
var _asked := false                # already answered "hands up" this time
var _surrender_t := 0.0
var _found := {}                   # bodies already reported
var _clip := ""
var _posed := false                # seated / lying: the body is offset


func _build() -> void:
	var title := display_name
	super._build()
	display_name = title if title != "ENEMY" else "GANG"
	respawn_time = 1.0e9          # hideout guards stay down
	cash_chance = 0.0
	add_to_group("raid_guards")
	add_to_group("interactables")
	for c in LOOP_CLIPS:
		if _body.anim.has_animation(c):
			_body.anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	if not armed:
		_muzzle.get_parent().visible = false
	_home = position                  # global (guards are top_level)
	_home_yaw = _idle_yaw
	_routine_pose()


func _ready() -> void:
	super._ready()
	player = get_tree().get_first_node_in_group("player")
	# guards have keys and open doors as they come to them: the leaves never block them
	for d in get_tree().get_nodes_in_group("raid_doors"):
		add_collision_exception_with(d.body())


# =================================================================== senses
func _sense(delta: float) -> void:
	_sense_t -= delta
	if _sense_t <= 0.001:
		_sense_t = 0.15
		_sees_player = _looks_at_player()
		_check_bodies()
	if mode in [Mode.SURRENDER, Mode.TAKEN, Mode.DOWN, Mode.CUFFED, Mode.COWER]:
		return
	if _sees_player:
		var rate := _sight_rate()
		if rate > 0.0:
			suspicion = minf(2.0, suspicion + rate * delta)
			_noticed = player.global_position
			if suspicion >= 2.0 and mode != Mode.COMBAT:
				_spotted()
			elif suspicion >= 1.0 and mode == Mode.ROUTINE:
				_become_curious()
		elif mode != Mode.COMBAT:
			suspicion = maxf(0.0, suspicion - 0.15 * delta)
	elif mode == Mode.ROUTINE or mode == Mode.CURIOUS:
		suspicion = maxf(0.0, suspicion - (0.12 if suspicion < 1.0 else 0.06) * delta)


func _looks_at_player() -> bool:
	if player == null or player.get("dead") or role == "sleep" and mode == Mode.ROUTINE:
		return false
	var eye := global_position + Vector3(0, 1.55 if not _posed else 1.1, 0)
	var to: Vector3 = player.global_position + Vector3(0, 1.2, 0) - eye
	var dist := to.length()
	var rng: float = hideout.sight_range()
	if _beam and _beam.visible and dist < TORCH_SIGHT:
		# his flashlight picks you out of the dark
		if (-_beam.global_basis.z).dot(to.normalized()) > cos(deg_to_rad(_beam.spot_angle)):
			rng = maxf(rng, TORCH_SIGHT)
	if dist > rng:
		return false
	if dist > CLOSE:
		var fwd: Vector3 = -_body.root.global_basis.z
		if fwd.dot(to.normalized()) < FOV_COS:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, eye + to, Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## How fast the meter fills while the player is in view (per second).
func _sight_rate() -> float:
	if not hideout.trespassing():
		return 0.0
	var dist := global_position.distance_to(player.global_position)
	var k := clampf(1.7 - dist / hideout.sight_range() * 1.6, 0.35, 1.7)
	if dist < CLOSE:
		k = 2.4
	if player.get("crouching"):
		k *= 0.7
	if hideout.gun_drawn():
		k *= 1.4
	elif not player.get("crouching") and hideout.alert < Hideout.Alert.SEARCHING:
		k *= 0.35               # a stranger who wandered in: "Hey, you can't be back here"
	if hideout.alert >= Hideout.Alert.SEARCHING:
		k *= 3.0
	return 1.1 * k


## A sound. source: who made it (the player, or null); loud: a gunshot.
func hear(pos: Vector3, radius: float, source: Node, loud: bool) -> void:
	if dead or mode in [Mode.TAKEN, Mode.DOWN, Mode.CUFFED, Mode.SURRENDER]:
		return
	var d := global_position.distance_to(pos)
	if absf(pos.y - global_position.y) > 1.8 and not loud:
		radius *= 0.35              # through a floor
	if role == "sleep" and mode == Mode.ROUTINE and not loud:
		radius *= 0.5
	if d > radius:
		return
	if role == "sleep" and mode == Mode.ROUTINE:
		_wake()
	if mode == Mode.COWER:
		return
	if loud:
		suspicion = maxf(suspicion, 1.5)
		_noticed = pos
		if mode != Mode.COMBAT and mode != Mode.BELL:
			if armed:
				_start_search(pos)
			else:
				_staff_panic()
		hideout.raise(Hideout.Alert.SEARCHING)
		return
	if source == player and not hideout.trespassing():
		return                      # a customer in the bar
	if mode == Mode.COMBAT or mode == Mode.BELL:
		return
	suspicion = minf(1.95, suspicion + 0.3 * (1.0 - d / radius) + 0.08)
	_noticed = pos
	if suspicion >= 1.0 and mode == Mode.ROUTINE:
		_become_curious()
	elif mode == Mode.INVESTIGATE or mode == Mode.SEARCH:
		_goal_to(pos)


func _check_bodies() -> void:
	if mode in [Mode.COMBAT, Mode.BELL] or role == "sleep" and mode == Mode.ROUTINE:
		return
	var eye := global_position + Vector3(0, 1.5, 0)
	var fwd: Vector3 = -_body.root.global_basis.z
	for g in get_tree().get_nodes_in_group("raid_guards"):
		if g == self or _found.has(g) or not g.is_body():
			continue
		var to: Vector3 = g.global_position + Vector3(0, 0.3, 0) - eye
		if to.length() > 14.0 or fwd.dot(to.normalized()) < FOV_COS:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, eye + to, Layers.WORLD)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		_found[g] = true
		g.set_meta("found", true)
		suspicion = maxf(suspicion, 1.5)
		_shout(g.global_position, 14.0)
		hideout.raise(Hideout.Alert.SEARCHING)
		if armed:
			_start_search(g.global_position)
		else:
			_staff_panic()
		return


## Dead, out cold or cuffed: something a passing guard notices.
func is_body() -> bool:
	return dead or mode in [Mode.DOWN, Mode.CUFFED, Mode.SURRENDER]


## Still watching (the HUD shows his meter).
func is_watching() -> bool:
	return not dead and not (mode in [Mode.DOWN, Mode.CUFFED, Mode.SURRENDER, Mode.TAKEN, Mode.COWER])


func is_threat() -> bool:
	return not dead and armed and not (mode in [Mode.DOWN, Mode.CUFFED, Mode.SURRENDER, Mode.TAKEN])


func is_fighting() -> bool:
	return not dead and (mode == Mode.COMBAT or mode == Mode.BELL)


func can_run_bell() -> bool:
	return not civilian and not dead and not (mode in [Mode.DOWN, Mode.CUFFED, Mode.SURRENDER, Mode.TAKEN, Mode.BELL]) \
			and not (role == "sleep" and mode == Mode.ROUTINE) and role != "hunter" and not _posed_busy()


func can_investigate() -> bool:
	return armed and not dead and (mode == Mode.ROUTINE or mode == Mode.CURIOUS) and role != "sleep"


func _posed_busy() -> bool:
	return false


# =================================================================== reactions
## Something smashed over there (a thrown bottle): look, then go and see.
func distracted(pos: Vector3) -> void:
	suspicion = maxf(suspicion, 1.0)
	_noticed = pos
	if mode == Mode.INVESTIGATE:
		_goal_to(pos)
	else:
		_become_curious()


func _become_curious() -> void:
	mode = Mode.CURIOUS
	_look_t = 1.4
	_stand_up()


func _spotted() -> void:
	_shout(player.global_position, 16.0)
	hideout.on_spotted(self)
	if armed:
		_fight()
	else:
		_staff_panic()


func _fight() -> void:
	if mode == Mode.BELL:
		return
	_stand_up()
	mode = Mode.COMBAT
	state = State.COMBAT
	_last_known = player.global_position
	_lost_for = 0.0
	_react = randf_range(0.5, 0.9)
	Sfx.play(self, "rack", global_position, -8.0)


## Staff (barman, cook, dealer): run for the bell if there's one to run to, else cower.
func _staff_panic() -> void:
	_stand_up()
	if not civilian and hideout.power and hideout.alert < Hideout.Alert.ALARM and not hideout.bells.is_empty():
		run_to_bell(hideout._nearest_bell(global_position))
	else:
		_cower()


func _cower() -> void:
	mode = Mode.COWER
	_play("surrender", 0.2)


## Others nearby (same floor, or a stairwell away) hear him call out.
func _shout(at: Vector3, radius: float) -> void:
	for g in get_tree().get_nodes_in_group("raid_guards"):
		if g == self or g.dead or g.hideout != hideout:
			continue
		if g.global_position.distance_to(global_position) < radius and absf(g.global_position.y - global_position.y) < 2.0:
			g.alerted_by_shout(at)


func alerted_by_shout(at: Vector3) -> void:
	if mode in [Mode.COMBAT, Mode.BELL, Mode.SURRENDER, Mode.TAKEN, Mode.DOWN, Mode.CUFFED, Mode.COWER]:
		return
	if role == "sleep" and mode == Mode.ROUTINE:
		_wake()
	suspicion = maxf(suspicion, 1.6)
	if armed:
		_start_search(at)
	else:
		_staff_panic()


func _wake() -> void:
	role = "post"
	_stand_up()
	suspicion = maxf(suspicion, 1.0)
	mode = Mode.CURIOUS
	_look_t = 2.0


func _start_search(at: Vector3) -> void:
	_stand_up()
	mode = Mode.SEARCH
	_search_t = 20.0
	_goal_to(at)


func run_to_bell(at: Vector3) -> void:
	_stand_up()
	mode = Mode.BELL
	_bell_at = at
	_goal_to(at)


## The reinforcements: come in shooting, they know roughly where you are.
func hunt(at: Vector3) -> void:
	suspicion = 2.0
	_last_known = at
	mode = Mode.COMBAT
	state = State.COMBAT
	_lost_for = 0.0


# =================================================================== flashlight
## When the power is cut, armed men take out a flashlight: a beam ahead of
## them that lets them see you further in the dark.
const TORCH_SIGHT := 16.0          # m in the beam (guess; 12 m without)
var _torch: Node3D
var _beam: SpotLight3D

func _tick_torch() -> void:
	var want: bool = not hideout.power and armed and not dead \
		and not (mode in [Mode.DOWN, Mode.CUFFED, Mode.SURRENDER, Mode.TAKEN, Mode.COWER]) \
		and not (role == "sleep" and mode == Mode.ROUTINE)
	if want == (_beam != null and _beam.visible):
		return
	if want and _beam == null:
		_torch = Node3D.new()
		(_body.hand_l as Node3D).add_child(_torch)
		_torch.position = Vector3(0, 0.07, 0.03)
		Humanoid._box(_torch, Vector3(0.034, 0.17, 0.034), Vector3.ZERO, Color(0.08, 0.08, 0.09))
		Humanoid._box(_torch, Vector3(0.044, 0.04, 0.044), Vector3(0, 0.095, 0), Color(0.12, 0.12, 0.13))
		var lens := Humanoid._box(_torch, Vector3(0.036, 0.004, 0.036), Vector3(0, 0.117, 0), Color(1.0, 0.95, 0.8))
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(1.0, 0.95, 0.8)
		lens.material_override = lm
		_beam = SpotLight3D.new()
		_beam.spot_range = 11.0
		_beam.spot_angle = 22.0
		_beam.spot_attenuation = 0.8
		_beam.light_energy = 3.0
		_beam.light_color = Color(1.0, 0.93, 0.78)
		_beam.shadow_enabled = false
		(_body.root as Node3D).add_child(_beam)
		_beam.position = Vector3(-0.15, 1.3, -0.35)
		_beam.rotation.x = -0.12             # a little down, at the floor ahead
	_torch.visible = want
	_beam.visible = want
	Sfx.play(self, "flashlight", null, -12.0)


func lights_out() -> void:
	if mode in [Mode.ROUTINE, Mode.CURIOUS] and not (role == "sleep"):
		_noticed = global_position + (-_body.root.global_basis.z as Vector3) * 2.0
		suspicion = maxf(suspicion, 1.0)
		if mode == Mode.ROUTINE:
			_become_curious()


func fix_power(at: Vector3) -> void:
	_stand_up()
	_fixing = true
	mode = Mode.INVESTIGATE
	_noticed = at
	_goal_to(at)


## The hideout calmed down: back to what he was doing.
func stand_down() -> void:
	if mode in [Mode.SEARCH, Mode.INVESTIGATE, Mode.CURIOUS] or (mode == Mode.COMBAT and not _sees_player):
		mode = Mode.ROUTINE
		state = State.IDLE
		suspicion = minf(suspicion, 0.9)
		_go_home()


## The player aims at him: "Police! Hands up!"
func aimed_at(by: Node3D) -> void:
	if _asked or mode in [Mode.SURRENDER, Mode.TAKEN, Mode.DOWN, Mode.CUFFED]:
		return
	if global_position.distance_to(by.global_position) > (9.0 if mode != Mode.COMBAT else 6.0):
		return
	if not _looks_at_player() and mode != Mode.COMBAT:
		# he can't see you; the shout still reaches him
		pass
	_asked = true
	hideout.noise(by.global_position, 7.0, by)     # the shout carries a little
	var odds := surrender_chance if armed else 1.0
	if mode == Mode.COMBAT:
		odds *= 0.4
	if role == "sleep" and mode == Mode.ROUTINE:
		odds = 1.0
	if randf() < odds:
		_surrender()
	elif armed:
		suspicion = 2.0
		hideout.on_spotted(self)
		_fight()


func _surrender() -> void:
	_stand_up()
	mode = Mode.SURRENDER
	state = State.IDLE
	_surrender_t = 0.0
	_body.arms.influence = 0.0
	_body.carry.influence = 0.0
	_reload_anim.cancel()
	if armed and _muzzle.get_parent().visible:
		# drops the gun at his feet
		var data: Dictionary = Weapons.BY_ID[weapon_id]
		WeaponPickup.spawn(self, weapon_id, clampi(_mag, 0, data.mag_size), data.mag_size, global_position - _body.root.global_basis.z * 0.7)
		_muzzle.get_parent().visible = false
	armed = false
	_play("surrender", 0.15)
	hideout.on_neutralised(self)


# =================================================================== police tools
var _questioned := false          # a cuffed man talks once (Leads)
var dragged := false              # the player is dragging him (police tools)

## Where you take hold of him to drag him: the collar.
func grab_point() -> Vector3:
	return (_body.head as Node3D).global_position

func interact_prompt(p: Node3D) -> String:
	if civilian or p.get("vehicle") != null or dragged:
		return ""
	var d := global_position.distance_to(p.global_position)
	if d > 1.6 and grab_point().distance_to(p.global_position) > 1.4:
		return ""
	# a body (dead, or cuffed and done with) can be dragged out of sight
	if dead or (mode == Mode.CUFFED and (_questioned or Leads.me == null)):
		return "E  DRAG" if p.has_method("start_drag") else ""
	if d > 1.6:
		return ""
	match mode:
		Mode.SURRENDER, Mode.DOWN, Mode.COWER:
			return "E  ARREST"
		Mode.CUFFED:
			return "" if _questioned or Leads.me == null else "E  QUESTION"
	if role == "sleep" and mode == Mode.ROUTINE:
		return "E  ARREST"
	if _can_take_down(p):
		return "E  TAKE DOWN"
	return ""


func _can_take_down(p: Node3D) -> bool:
	if not (mode in [Mode.ROUTINE, Mode.CURIOUS, Mode.INVESTIGATE, Mode.SEARCH]) or _posed:
		return false
	if _sees_player and suspicion >= 1.0:
		return false
	var fwd: Vector3 = -_body.root.global_basis.z
	var to := p.global_position - global_position
	to.y = 0.0
	return to.length() < 1.4 and fwd.dot(to.normalized()) < -0.45


func interact(p: Node3D) -> void:
	match interact_prompt(p):
		"E  TAKE DOWN":
			_take_down(p)
		"E  ARREST":
			_arrest(p)
		"E  DRAG":
			p.start_drag(self)
		"E  QUESTION":
			_questioned = true
			var said := Leads.me.question(hideout.hideout_id, display_name)
			var hud := get_tree().get_first_node_in_group("hud")
			if hud and hud.has_method("message"):
				hud.message(said)


func _take_down(p: Node3D) -> void:
	var yaw: float = _body.root.global_rotation.y
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var at := global_position - fwd * TAKEDOWN_GAP
	at.y = p.global_position.y
	if not p.raid_action("takedown", at, yaw, TAKEDOWN_TIME, {}, true):
		return
	mode = Mode.TAKEN
	state = State.IDLE
	velocity = Vector3.ZERO
	_body.arms.influence = 0.0
	_body.carry.influence = 0.0
	_reload_anim.cancel()
	_play("taken_down", 0.1)
	hideout.noise(global_position, 2.5, p)
	get_tree().create_timer(TAKEDOWN_TIME, false).timeout.connect(func():
		if dead:
			return
		mode = Mode.DOWN
		_muzzle.get_parent().visible = false
		_body.anim.pause()
		hideout.on_neutralised(self))


func _arrest(p: Node3D) -> void:
	var lying := mode == Mode.DOWN or (role == "sleep" and mode == Mode.ROUTINE)
	# kneel beside him, facing him
	var to := global_position - p.global_position
	to.y = 0.0
	if to.length() < 0.1:
		to = Vector3(0, 0, -1)
	var yaw := atan2(-to.x, -to.z)
	var at := global_position - to.normalized() * 0.6
	if not lying:
		# kneeling with his hands on his head: cuff him from behind
		var back: Vector3 = _body.root.global_basis.z
		back.y = 0.0
		at = global_position + back.normalized() * 0.6
		yaw = atan2(back.x, back.z)
	at.y = p.global_position.y
	if not p.raid_action("cuff", at, yaw, CUFF_TIME, {}, true):
		return
	var was_posed := _posed
	mode = Mode.CUFFED
	state = State.IDLE
	if armed and _muzzle.get_parent().visible:
		var data: Dictionary = Weapons.BY_ID[weapon_id]
		WeaponPickup.spawn(self, weapon_id, clampi(_mag, 0, data.mag_size), data.mag_size, global_position + Vector3(0.7, 0, 0.3))
		_muzzle.get_parent().visible = false
	get_tree().create_timer(CUFF_TIME * 0.6, false).timeout.connect(func():
		if dead:
			return
		if was_posed:
			_body.root.position = Vector3.ZERO     # rolled over on the mattress
		_play("cuffed_lie" if lying else "cuffed_kneel", 0.3)
		Sfx.play(self, "mag_in", global_position, -6.0))
	hideout.on_arrest(self)


# =================================================================== think
## A calm guard thinks every CALM_STEP ticks (20 times a second) with the time
## added up, while he stands, sits or sleeps, or walks his patrol where nobody
## sees him (hidden by the hideout; walking is by far the dearest part).
## Anything that wakes him (seen, heard, hurt, a shout, the alarm) or shows him
## walking puts him back on every tick.
const CALM_STEP := 3
var _calm_turn := randi() % CALM_STEP   # his tick: spread over the crew, so no tick carries everyone
var _calm_dt := 0.0
var _turn_dt := 0.0                # this tick's own time: turning stays smooth in between
var _dt := 0.0                     # time this think covers (several ticks when calm)
var _doors_t := 0.0

func _physics_process(delta: float) -> void:
	_turn_dt = delta
	_calm_dt += delta
	if Engine.get_physics_frames() % CALM_STEP != _calm_turn and _is_calm():
		if not _posed:
			_turn_idle()
		return
	var dt := _calm_dt
	_calm_dt = 0.0
	_dt = dt
	super._physics_process(dt)


func _is_calm() -> bool:
	return mode == Mode.ROUTINE and suspicion <= 0.0 and not dead \
			and hurt_timer <= 0.0 and _flash <= 0.0 and _flash_shown == 0.0 \
			and (_posed or is_on_floor()) \
			and (velocity == Vector3.ZERO or not is_visible_in_tree()) \
			and hideout.alert == Hideout.Alert.CALM


## move_and_slide steps one tick; unseen on patrol he covers the skipped ones too.
func _slide() -> void:
	if _dt > _turn_dt * 1.5 and not is_visible_in_tree():
		var k := _dt / _turn_dt
		velocity *= k
		move_and_slide()
		velocity /= k
	else:
		move_and_slide()


## Standing: ease round to the way he wants to face.
func _turn_idle() -> void:
	if not is_nan(_turn_to):
		_body.root.rotation.y = lerp_angle(_body.root.rotation.y, _turn_to, 3.0 * _turn_dt)


func _think(delta: float) -> void:
	if not is_on_floor() and not _posed:
		velocity.y -= gravity * delta
	elif _posed:
		velocity.y = 0.0
	if player == null:
		player = get_tree().get_first_node_in_group("player")
		return
	_sense(delta)
	_tick_torch()
	var move := Vector3.ZERO
	var look := Vector3.ZERO
	_speed = 0.0
	match mode:
		Mode.ROUTINE:
			move = _routine(delta)
		Mode.CURIOUS:
			_look_t -= delta
			look = _noticed - global_position
			if _look_t <= 0.0:
				if armed:
					mode = Mode.INVESTIGATE
					_goal_to(_noticed)
				else:
					mode = Mode.ROUTINE
					_go_home()
		Mode.INVESTIGATE:
			move = _follow(BRISK)
			if move == Vector3.ZERO:
				_look_t -= delta
				_look_around(delta)
				if _fixing and global_position.distance_to(_noticed) < 1.5:
					if _look_t < -2.0:           # fumbling with the fuses in the dark
						hideout.set_power(true, false)
						_fixing = false
				if _look_t <= -4.0:
					mode = Mode.ROUTINE
					_fixing = false
					_go_home()
			else:
				_look_t = 2.0
		Mode.SEARCH:
			move = _follow(BRISK)
			_search_t -= delta
			if move == Vector3.ZERO:
				_look_t -= delta
				_look_around(delta)
				if _look_t <= 0.0:
					_look_t = randf_range(1.5, 3.0)
					_goal_to(hideout.random_point_near(_noticed, 6.0))
			if _search_t <= 0.0 and hideout.alert < Hideout.Alert.SEARCHING:
				stand_down()
		Mode.BELL:
			move = _follow(RUN)
			if Vector2(global_position.x - _bell_at.x, global_position.z - _bell_at.z).length() < 0.9 \
					and absf(global_position.y - _bell_at.y) < 1.0:
				var rang: bool = hideout.ring_bell(_bell_at)
				if armed:
					_fight()
				else:
					_cower()
				if not rang:
					suspicion = 2.0
		Mode.COMBAT:
			move = _combat(delta)
			look = _last_known - global_position if _sees_player else Vector3.ZERO
		Mode.SURRENDER:
			_surrender_t += delta
			if _surrender_t > 30.0 and player.global_position.distance_to(global_position) > 12.0 \
					and not hideout.cleared:
				# nobody watching: he gets up and runs for it
				hideout.on_spotted(self)
				_asked = false
				_staff_panic()
		Mode.COWER, Mode.TAKEN, Mode.DOWN, Mode.CUFFED:
			pass
	move = move.normalized() * _speed
	_open_doors(move)
	velocity.x = move.x
	velocity.z = move.z
	if mode in [Mode.TAKEN, Mode.DOWN, Mode.CUFFED, Mode.SURRENDER, Mode.COWER]:
		velocity.x = 0.0
		velocity.z = 0.0
	if mode in [Mode.TAKEN, Mode.DOWN, Mode.CUFFED]:
		collision_layer = 0
	elif not _posed and not (is_on_floor() and velocity == Vector3.ZERO):
		_slide()                          # standing still on the floor: nothing to move (most of a calm crew)
	_aim_and_face(look, move, delta)


func _combat(delta: float) -> Vector3:
	if _sees_player:
		_last_known = player.global_position
		_lost_for = 0.0
		_sees = true
		var to := _last_known - global_position
		to.y = 0.0
		var dist := to.length()
		var fwd := to.normalized()
		var side := fwd.cross(Vector3.UP) * _strafe
		var move := side
		if dist > _w.keep.y:
			move = fwd + side * 0.3
		elif dist < _w.keep.x:
			move = -fwd + side * 0.5
		_strafe_timer -= delta
		if _strafe_timer <= 0.0 or is_on_wall():
			_strafe = -_strafe
			_strafe_timer = randf_range(1.2, 2.8)
		if armed:
			_shoot_logic(delta)
		_speed = MOVE_SPEED
		return move
	_sees = false
	_lost_for += delta
	if _goal.distance_to(_last_known) > 1.0 or _path.is_empty():
		_goal_to(_last_known)
	var m := _follow(RUN if _lost_for < 6.0 else BRISK)
	if _lost_for > 9.0:
		# lost you: comb the area
		hideout.raise(Hideout.Alert.SEARCHING)
		_noticed = _last_known
		state = State.IDLE
		_start_search(_last_known)
		suspicion = 1.5
	return m


func _routine(delta: float) -> Vector3:
	match role:
		"patrol":
			if route.is_empty():
				return Vector3.ZERO
			var stop: Array = route[_route_i]
			var target: Vector3 = hideout.to_global(stop[0])
			if _wait > 0.0:
				_wait -= delta
				if _wait <= 0.0:
					_route_i = (_route_i + 1) % route.size()
					_goal_to(hideout.to_global(route[_route_i][0]))
					_play("idle", 0.3)
				return Vector3.ZERO
			if _path.is_empty() or _goal.distance_to(target) > 0.5:
				_goal_to(target)
			var m := _follow(WALK)
			if m == Vector3.ZERO:
				_wait = stop[1]
				var face: float = stop[3] if stop.size() > 3 else _body.root.rotation.y
				_turn_to = face
				_play(stop[2] if stop.size() > 2 else "idle", 0.4)
			return m
		_:
			var home := _home
			if not _posed and Vector2(global_position.x - home.x, global_position.z - home.z).length() > 0.4:
				if _path.is_empty() or _goal.distance_to(home) > 0.5:
					_goal_to(home)
				var m := _follow(WALK)
				if m == Vector3.ZERO:
					_routine_pose()
				return m
			if not _posed and _clip != idle_clip:
				_routine_pose()
			_turn_to = _home_yaw
			# a post: glance around now and then
			if role == "post" or role == "boss":
				_look_t -= delta
				if _look_t < -6.0:
					_look_t = randf_range(2.0, 4.0)
				if _look_t > 0.0:
					_turn_to += sin(_look_t * 0.9) * 0.6
	return Vector3.ZERO


var _turn_to := NAN
var _stuck_t := 0.0
var _stuck_at := Vector3.ZERO


func _go_home() -> void:
	_path = PackedVector3Array()
	_goal = Vector3.INF
	if role == "patrol" and not route.is_empty():
		_goal_to(hideout.to_global(route[_route_i][0]))
	else:
		_goal_to(_home)


func _goal_to(at: Vector3) -> void:
	_goal = at
	_path = hideout.path(global_position, at)
	_path_i = 0
	_repath = 1.5


## Walks the current path; returns the direction (zero when there).
func _follow(speed: float) -> Vector3:
	if _path.is_empty():
		return Vector3.ZERO
	_repath -= _dt
	if _repath <= 0.0 and _goal != Vector3.INF:
		_path = hideout.path(global_position, _goal)
		_path_i = 0
		_repath = 1.5
	# stuck on something for a second and a half: skip to the next point
	_stuck_t += _dt
	if _stuck_t > 1.5:
		if global_position.distance_to(_stuck_at) < 0.15:
			_path_i += 1
		_stuck_t = 0.0
		_stuck_at = global_position
	while _path_i < _path.size():
		var p := _path[_path_i]
		var d := Vector2(p.x - global_position.x, p.z - global_position.z)
		if d.length() > 0.25:
			_speed = speed
			return Vector3(d.x, 0, d.y)
		_path_i += 1
	_path = PackedVector3Array()
	return Vector3.ZERO


func _look_around(delta: float) -> void:
	_turn_to = _body.root.rotation.y + sin(Time.get_ticks_msec() * 0.0015) * 1.2 * delta * 4.0


func _open_doors(move: Vector3) -> void:
	_doors_t -= _dt
	if move.length() < 0.2 or _doors_t > 0.0:
		return
	_doors_t = 0.1                    # doors never block him, so ten looks a second do
	var ahead := global_position + Vector3(move.x, 0, move.z).normalized() * 0.6
	for d in get_tree().get_nodes_in_group("raid_doors"):
		if not d.is_open and (d.centre() - Vector3(0, 1.0, 0)).distance_to(ahead) < 1.1:
			d.guard_pass()
		elif d.is_open and (d.centre() - Vector3(0, 1.0, 0)).distance_to(global_position) < 1.2:
			d.guard_pass()


# =================================================================== body
func _routine_pose() -> void:
	match role:
		"cards", "sleep":
			_posed = true
			_body.root.rotation.y = _home_yaw
			_body.root.position = Basis(Vector3.UP, _home_yaw) * seat_offset
			global_position = _home
		_:
			_posed = false
			_body.root.position = Vector3.ZERO
	_play(idle_clip if role != "patrol" else "idle", 0.4)


func _stand_up() -> void:
	if _posed:
		_posed = false
		_body.root.position = Vector3.ZERO
		global_position = _home
		_play("idle", 0.3)


func _play(clip: String, blend: float) -> void:
	_clip = clip
	if _body.anim.has_animation(clip):
		_body.anim.speed_scale = 1.0
		_body.anim.play(clip, blend)


func _aim_and_face(look: Vector3, move: Vector3, delta: float) -> void:
	var arms: AimArms = _body.arms
	var aiming := mode == Mode.COMBAT and _sees_player and _reload <= 0.0 and armed
	arms.influence = move_toward(arms.influence, 1.0 if aiming else 0.0, delta * 5.0)
	if aiming:
		arms.aim_dir = (_chest(player) - (global_position + Vector3(0, 1.35, 0))).normalized()
	if _posed or mode in [Mode.TAKEN, Mode.DOWN, Mode.CUFFED]:
		return
	if look != Vector3.ZERO:
		_face(look, _body.root, delta, 6.0)
	elif move != Vector3.ZERO:
		_face(move, _body.root, delta, 7.0)
	else:
		_turn_idle()
	if mode in [Mode.SURRENDER, Mode.COWER]:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed > 0.3 or (_clip in ["walk_armed", "jog_armed", "run_armed", "walk", "jog", "run", "strafe"] or _clip.begins_with("strafe")):
		_animate_move(speed)


func _animate_move(speed: float) -> void:
	var anim: AnimationPlayer = _body.anim
	var legs: Node3D = _body.root.get_child(0)
	var a := "idle"
	var ref := 1.0
	var legs_yaw := 0.0
	if speed > 0.3 and mode == Mode.COMBAT and _sees_player:
		var step := Humanoid.strafe_clip(_body.root.global_basis, velocity)
		a = step.anim
		legs_yaw = step.residual
		ref = STRAFE_ANIM_SPEED
	elif speed > 2.6:
		a = "run_armed" if armed else "run"
		ref = RUN_ANIM_SPEED
	elif speed > 0.3:
		a = "walk_armed" if armed else "walk"
		ref = WALK_ANIM_SPEED
	if a == "idle":
		_play(idle_clip if mode == Mode.ROUTINE else "idle", 0.25)
		legs.rotation.y = PI
		return
	_clip = a
	Humanoid.play_loco(anim, a, 0.2)
	anim.speed_scale = speed / ref
	legs.rotation.y = lerp_angle(legs.rotation.y, PI + legs_yaw, minf(1.0, get_physics_process_delta_time() * 10.0))
	var carry: CarryArms = _body.carry
	carry.kind = weapon_id
	carry.influence = 1.0 if armed else 0.0
	var alen := anim.current_animation_length
	carry.phase = TAU * anim.current_animation_position / alen if alen > 0.0 else 0.0
	carry.stride = clampf(speed / 6.5, 0.0, 1.0)


func _on_hurt(info: Dictionary) -> void:
	if info.has("direction"):
		Humanoid.flinch(_body, info.direction, 1.0)
	if mode in [Mode.CUFFED, Mode.DOWN, Mode.TAKEN]:
		return
	if mode == Mode.SURRENDER or mode == Mode.COWER:
		return
	suspicion = 2.0
	if armed:
		_last_known = player.global_position
		if mode != Mode.COMBAT:
			hideout.on_spotted(self)
			_fight()
			_react = 0.3
	else:
		_staff_panic()


func _on_death(info: Dictionary) -> void:
	if _beam:
		_beam.visible = false            # the torch goes out with him (guess)
		_torch.visible = false
	_posed = false
	_body.root.position = Vector3.ZERO
	if not armed:
		_body.arms.influence = 0.0
		var travel: Vector3 = info.get("direction", -_body.root.global_basis.z)
		travel.y = 0.0
		(_body.root.get_child(0) as Node3D).rotation.y = PI
		_body.anim.speed_scale = 1.0
		_body.anim.play(Humanoid.death_clip(_body, travel), 0.08)
		return
	if mode in [Mode.DOWN, Mode.CUFFED, Mode.SURRENDER]:
		_muzzle.get_parent().visible = true    # super drops the gun; it's already on the floor
		var travel: Vector3 = info.get("direction", -_body.root.global_basis.z)
		travel.y = 0.0
		_body.anim.speed_scale = 1.0
		if mode != Mode.DOWN:
			_body.anim.play(Humanoid.death_clip(_body, travel), 0.08)
		_muzzle.get_parent().visible = false
		return
	super._on_death(info)


func is_engaging() -> bool:
	return not dead and mode == Mode.COMBAT and _sees_player
