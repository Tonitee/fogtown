class_name Neighbour
extends Node3D
## One of the Harbor's neighbours (scripts/world/neighbours.gd has who they
## are, where they live and their hours). Each keeps a daily routine on the
## WorldClock: when a shift starts they leave their front door and walk (or,
## for Biel, ride) a fixed route to their spot, sit, fish or tend the bar
## there, and when it ends they walk home and go indoors. Starting the game
## (or jumping the clock with F8) in the middle of a shift puts them straight
## at their spot.
##
## Positions are in the Harbor's layout metres (this node lives under
## HarborDistrict). Talk to them with E while they're at their spot.

enum State { HOME, TRAVEL, SPOT }

## How late (game minutes) a shift can be and still start from the front door.
const LATE := 20.0
const TURN_RATE := 5.0
const GREET_RANGE := 6.0
const GREET_COOLDOWN := 60.0
const SERVE_TIME := 1.1
## Metres a turn of Biel's pedals moves the bike (wheel 0.66 m, gear ~2.1).
const BIKE_PER_TURN := 4.4
const BIKE_SPEED := 4.6
const WHEEL_R := 0.33
## Ground speed of the "walk_slow" clip at scale 1 (tools/hero/gait.py STROLL).
const STROLL_SPEED := 1.15

var id := ""
var spec: Dictionary
var player: Node3D
var menu_open := false

var _body: Dictionary
var _model: Node3D           # the character's own model space (faces +Z, like the .glb)
var _scale := 1.0
var _state := State.HOME
var _shift := -1             # shift we're on (or heading to / from)
var _leaving := false
var _path: Array = []        # layout points still to walk
var _after := ""             # "spot", "home" or "loop" once the path runs out
var _loop_i := -1            # Biel: index of the loop node he's riding to
var _yaw := 0.0
var _look := 0.0
var _hud: Node
var _greet_cd := 0.0
var _talk_i := 0
var _serving := ""
var _serve_t := 0.0
var _serve_item: Node3D
var _wipe_t := 0.0
var _sit_lift := 0.0
var _speed := 1.3
var _riding := false
var _wheel_a := 0.0
var _errand_done_day := -1
var _errand: Node3D
var _shift_props: Array = []
var _blocker: AnimatableBody3D

# held / carried props
var _rod: MeshInstance3D
var _cane: MeshInstance3D
var _trolley: MeshInstance3D
var _bike: Node3D
var _wheel_bikes: Array = []
var _bike_crank: Node3D
var _parked_bike: Node3D
var _shutter: MeshInstance3D
var _shutter_open := 0.0
var _shutter_target := 0.0


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("neighbours")
	_scale = spec.scale
	_speed = spec.get("speed", 1.3)
	var scene: PackedScene = load("res://models/npc/%s/%s.glb" % [id, id])
	var atlas: Texture2D = load("res://models/npc/%s/%s_atlas.png" % [id, id])
	_body = Humanoid.build(self, atlas, scene)
	(_body.root as Node3D).scale = Vector3.ONE * _scale
	_model = (_body.root as Node3D).get_child(0)
	_build_carried()
	# you bump into them instead of walking through
	_blocker = AnimatableBody3D.new()
	_blocker.sync_to_physics = false
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.7 * _scale
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	_blocker.add_child(shape)
	add_child(_blocker)
	_go_home_now()
	var clock := get_tree().get_first_node_in_group("world_clock")
	if clock:
		clock.jumped.connect(_on_clock_jumped)


# ------------------------------------------------------------------ props
func _prop(part: String, parent: Node3D, pos := Vector3.ZERO, yaw := 0.0, cutout := false) -> MeshInstance3D:
	var mi := EnvProps.add(parent, "neighbors", part, pos, yaw, EnvProps.material("neighbors", cutout))
	mi.visibility_range_end = 60.0
	return mi


## Model space (Blender coordinates of tools/env/build_neighbors.py) -> Godot.
static func bl(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y)


func _build_carried() -> void:
	match id:
		"tanaka":
			_rod = _prop("rod", self)
			_rod.top_level = true
		"valdir":
			_cane = _prop("cane", self)
			_cane.top_level = true
		"celeste":
			_trolley = _prop("trolley", _model)
		"biel":
			_bike = Node3D.new()
			_model.add_child(_bike)
			_build_bike(_bike, true)
			_parked_bike = Node3D.new()
			get_parent().add_child.call_deferred(_parked_bike)
			_build_bike(_parked_bike, false)
			_parked_bike.visible = false


func _build_bike(into: Node3D, live: bool) -> void:
	_prop("bike_frame", into)
	for ax in [bl(0, -0.66, WHEEL_R), bl(0, 0.40, WHEEL_R)]:
		var w := _prop("wheel_bike", into, ax)
		if live:
			_wheel_bikes.append(w)
	var crank := _prop("bike_crank", into, bl(0, -0.17, 0.30))
	if live:
		_bike_crank = crank


## Fixed furniture of this neighbour's spots (benches, the kiosk...), placed
## once by Neighbours.spawn_all.
func set_shutter(mi: MeshInstance3D) -> void:
	_shutter = mi


# ------------------------------------------------------------------ routine
func _current_shift() -> int:
	var shifts: Array = spec.shifts
	for i in shifts.size():
		if WorldClock.between(shifts[i].from, shifts[i].to):
			return i
	return -1


func _process(delta: float) -> void:
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D
	_greet_cd = maxf(_greet_cd - delta, 0.0)
	var want := _current_shift()
	match _state:
		State.HOME:
			if want >= 0:
				_start_shift(want, WorldClock.since(spec.shifts[want].from) > LATE)
		State.SPOT:
			if want != _shift and not _leaving:
				_leave(want)
		State.TRAVEL:
			if not _leaving and want != _shift:
				_leave(want)
	if _state == State.TRAVEL:
		_walk(delta)
	elif _state == State.SPOT:
		_at_spot(delta)
	_update_props(delta)
	_blocker.global_position = global_position
	if menu_open and (player == null or not _in_reach()):
		close_menu()


func _on_clock_jumped() -> void:
	# the clock skipped ahead: skip the walk too
	var want := _current_shift()
	if _state == State.TRAVEL:
		if _after == "home":
			_go_home_now()
		elif want == _shift and spec.shifts[_shift].has("spot"):
			_arrive()


func _start_shift(i: int, late: bool) -> void:
	_shift = i
	_leaving = false
	var sh: Dictionary = spec.shifts[i]
	visible = true
	_blocker.process_mode = Node.PROCESS_MODE_INHERIT
	_riding = spec.get("rides", false)
	if late:
		if sh.has("loop"):
			_loop_i = 0
			position = sh.loop[0]
			_follow([], "loop")
		else:
			_arrive()
		return
	position = sh.route[0]
	_follow(sh.route.slice(1), "loop" if sh.has("loop") else "spot")


func _leave(next: int) -> void:
	_leaving = true
	close_menu()
	var sh: Dictionary = spec.shifts[_shift]
	_on_leave_spot()
	_riding = spec.get("rides", false)
	if sh.has("loop") and _state != State.HOME:
		# keep riding the loop until a node that's on the way out
		_after = "loop"
		if _state == State.SPOT:
			_state = State.TRAVEL
		return
	var back: Array = sh.route.duplicate()
	back.reverse()
	if _state == State.TRAVEL and _after == "spot":
		# turned back halfway: retrace from the nearest route point
		back = back.slice(_nearest(back))
	_follow(back, "home")


func _nearest(pts: Array) -> int:
	var best := 0
	for k in pts.size():
		if position.distance_to(pts[k]) < position.distance_to(pts[best]):
			best = k
	return best


func _follow(pts: Array, after: String) -> void:
	_path = pts
	_after = after
	_state = State.TRAVEL
	_play_travel_anim()


func _play_travel_anim() -> void:
	var anim: AnimationPlayer = _body.anim
	if _riding:
		anim.play("bike", 0.3)
		anim.speed_scale = BIKE_SPEED / (BIKE_PER_TURN * _scale / anim.get_animation("bike").length)
	else:
		var clip: String = spec.get("gait", "walk_slow")
		anim.play(clip, 0.4)
		anim.speed_scale = _speed / ((STROLL_SPEED if clip == "walk_slow" else 1.9) * _scale)


func _walk(delta: float) -> void:
	if _path.is_empty():
		_path_done()
		return
	var target: Vector3 = _path[0]
	var to := target - position
	to.y = 0.0
	var speed := BIKE_SPEED if _riding else _speed
	var step := speed * delta
	if to.length() <= step:
		position = Vector3(target.x, 0.0, target.z)
		_path.pop_front()
		if _path.is_empty():
			_path_done()
		return
	var dir := to.normalized()
	position += dir * step
	position.y = 0.0
	_turn_toward(atan2(-dir.x, -dir.z), delta)
	if _riding:
		_wheel_a += step / (WHEEL_R * _scale)
		# lean into the turns a little
		var turn := angle_difference(rotation.y, atan2(-dir.x, -dir.z))
		rotation.z = lerpf(rotation.z, clampf(-turn * 0.4, -0.18, 0.18), minf(1.0, delta * 4.0))


func _turn_toward(yaw: float, delta: float) -> void:
	rotation.y = rotate_toward(rotation.y, yaw, delta * TURN_RATE)


func _path_done() -> void:
	match _after:
		"home":
			_go_home_now()
		"spot":
			_arrive()
		"loop":
			_next_loop_node()


## Biel's daytime circuit of the old town. Leaving, he rides on until he
## reaches a corner that's on his way to the next place.
func _next_loop_node() -> void:
	var sh: Dictionary = spec.shifts[_shift]
	var loop: Array = sh.loop
	if _loop_i < 0:
		_loop_i = _nearest(loop)
	if _leaving:
		var want := _current_shift()
		var target: Array
		var after := "home"
		if want >= 0 and want != _shift:
			target = spec.shifts[want].route
			after = "spot"
		else:
			target = sh.route.duplicate()
			target.reverse()
		for k in target.size():
			if (target[k] as Vector3).distance_to(position) < 0.5:
				if after == "spot":
					_shift = want
					_leaving = false
				_follow(target.slice(k + 1), after)
				_loop_i = -1
				return
	_loop_i = (_loop_i + 1) % loop.size()
	_follow([loop[_loop_i]], "loop")


func _go_home_now() -> void:
	_state = State.HOME
	_leaving = false
	_path = []
	_loop_i = -1
	visible = false
	rotation.z = 0.0
	_blocker.process_mode = Node.PROCESS_MODE_DISABLED
	_blocker.global_position = Vector3(0, -50, 0)
	_on_leave_spot()
	if _shift >= 0:
		_shift = -1


func _arrive() -> void:
	var sh: Dictionary = spec.shifts[_shift]
	_state = State.SPOT
	_path = []
	position = sh.spot
	rotation = Vector3(0, sh.yaw, 0)
	_yaw = 0.0
	_look = 0.0
	var anim: AnimationPlayer = _body.anim
	anim.speed_scale = 1.0
	var pose: String = sh.pose
	anim.play(pose, 0.5)
	# the shorter neighbours are scaled down; lift them so they sit on the seat
	_sit_lift = 0.0
	if pose == "sit":
		_sit_lift = 0.49 * (1.0 - _scale) * 0.7
	elif pose == "sit_bar":
		_sit_lift = 0.68 * (1.0 - _scale) * 0.7
	(_body.root as Node3D).position.y = _sit_lift
	_riding = false
	rotation.z = 0.0
	_on_arrive_spot(sh)


# ---------------------------------------------------------- spot behaviour
func _on_arrive_spot(sh: Dictionary) -> void:
	var basis := Basis(Vector3.UP, sh.yaw)
	var at := func(local: Vector3) -> Vector3: return sh.spot + basis * local
	match sh.get("gear", ""):
		"fishing":
			_shift_props.append(_prop("bucket", get_parent(), at.call(Vector3(-0.5, 0, -0.2)), sh.yaw))
			_shift_props.append(_prop("cooler", get_parent(), at.call(Vector3(0.65, 0, 0.45)), sh.yaw + 0.3))
			_shift_props.append(_prop("fold_stool", get_parent(), at.call(Vector3(-0.55, 0, 0.55)), sh.yaw - 0.4))
		"thermos":
			_shift_props.append(_prop("thermos", get_parent(), at.call(Vector3(0.42, 0.42, 0.05)), sh.yaw))
		"bike":
			_parked_bike.visible = true
			_parked_bike.position = at.call(Vector3(0.95, 0, 0.1))
			_parked_bike.rotation = Vector3(0, sh.yaw - PI / 2 + 0.15, 0.13)
		"bottle":
			_shift_props.append(_prop("bottle", get_parent(), at.call(Vector3(0.16, 1.04, -0.55)), sh.yaw))
	if sh.get("gear", "") == "kiosk":
		_shutter_target = 1.0


func _on_leave_spot() -> void:
	for p in _shift_props:
		if is_instance_valid(p):
			p.queue_free()
	_shift_props.clear()
	if _parked_bike:
		_parked_bike.visible = false
	_shutter_target = 0.0
	(_body.root as Node3D).position.y = 0.0
	var arms: ReloadArms = _body.reload_arms
	arms.influence = 0.0
	if _serve_item:
		_serve_item.queue_free()
		_serve_item = null
	_serving = ""


func _at_spot(delta: float) -> void:
	var sh: Dictionary = spec.shifts[_shift]
	_turn_toward(sh.yaw, delta)
	# look at the detective when he's close (head and chest only)
	var want := 0.0
	if player and not player.dead:
		var to := player.global_position - global_position
		if to.length() < 8.0:
			var local := global_basis.inverse() * to
			want = clampf(atan2(-local.x, -local.z), -1.2, 1.2)
			if absf(want) > 1.15:
				want = 0.0
		if to.length() < GREET_RANGE and _greet_cd <= 0.0 and player.vehicle == null:
			_greet_cd = GREET_COOLDOWN
			_say(_greeting())
	_look = lerp_angle(_look, want, minf(1.0, delta * 3.0))
	(_body.flinch as HitFlinch).drive.y = _look / 1.1
	_serve_step(delta)
	if id == "rita" and _serving == "":
		_wipe_step(delta)


## Rita wipes the counter now and then.
func _wipe_step(delta: float) -> void:
	_wipe_t += delta
	var arms: ReloadArms = _body.reload_arms
	var cycle := fmod(_wipe_t, 14.0)
	var on := cycle > 9.0
	arms.solve_left = false
	arms.influence = move_toward(arms.influence, 1.0 if on else 0.0, delta * 2.5)
	var a := _wipe_t * 4.0
	arms.right_target = Vector3(0.12 + 0.14 * sin(a), 1.06, 0.55 + 0.06 * cos(a))
	arms.right_hand_dir = Vector3(0, -1.0, 0.4)
	arms.right_pole = Vector3(1.0, -1.0, -0.3)


func _update_props(delta: float) -> void:
	var walking := _state == State.TRAVEL
	if _rod:
		_rod.visible = visible
		var hr: Vector3 = (_body.hand_r as Node3D).global_position
		if _state == State.SPOT and _serving == "":
			var hl: Vector3 = (_body.hand_l as Node3D).global_position
			var d := (hl - hr).normalized()
			_rod.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), hr - d * 0.22)
		elif _state != State.SPOT:
			# carried upright in the right hand, tip back over the shoulder
			var back := global_basis.z
			var d := (Vector3.UP * 2.0 + back).normalized()
			_rod.global_transform = Transform3D(Basis.looking_at(d, back), hr - d * 0.35)
	if _cane:
		_cane.visible = visible
		var sh: Dictionary = spec.shifts[_shift] if _shift >= 0 else {}
		if _state == State.SPOT:
			# hooked beside him while he sits
			var b := Basis(Vector3.UP, rotation.y)
			_cane.global_transform = Transform3D(b * Basis(Vector3.RIGHT, 0.22), global_position + b * Vector3(0.42, 0.84, -0.33))
		else:
			var hr: Vector3 = (_body.hand_r as Node3D).global_position
			_cane.global_transform = Transform3D(Basis(Vector3.UP, rotation.y + PI), hr + Vector3(0, -0.02, 0))
	if _trolley:
		var arms: ReloadArms = _body.reload_arms
		if _state == State.SPOT:
			# parked upright on her left, at the end of the bench
			_trolley.position = Vector3(0.78, -_sit_lift / _scale, 0.25)
			_trolley.rotation = Vector3(0, 0.3, 0)
			if _serving == "":
				arms.influence = move_toward(arms.influence, 0.0, delta * 4.0)
		else:
			# pulled behind on her right, tipped back on its wheels
			_trolley.position = Vector3(-0.32, 0.0, -0.62)
			_trolley.rotation = Vector3(0.55, 0, 0)
			arms.solve_left = false
			arms.influence = move_toward(arms.influence, 1.0 if walking else 0.0, delta * 4.0)
			arms.right_target = Vector3(0.31, 0.90, -0.28)
			arms.right_hand_dir = Vector3(0, -1, -0.3)
			arms.right_pole = Vector3(1.0, -0.5, -1.0)
	if _bike:
		_bike.visible = _riding and _state == State.TRAVEL
		var anim: AnimationPlayer = _body.anim
		if anim.current_animation == "bike" and anim.current_animation_length > 0.0:
			_bike_crank.rotation.x = anim.current_animation_position / anim.current_animation_length * TAU
		for w in _wheel_bikes:
			(w as Node3D).rotation.x = _wheel_a
	if _shutter:
		_shutter_open = move_toward(_shutter_open, _shutter_target, delta * 0.6)
		_shutter.scale.y = lerpf(1.0, 0.04, _shutter_open)


# ------------------------------------------------------------------ talking
func _say(text: String) -> void:
	if _hud and _hud.has_method("subtitle"):
		_hud.subtitle(spec.name, text)


func _greeting() -> String:
	var lines: Array = spec.greet
	return lines[(WorldClock.day + _talk_i) % lines.size()]


func _in_reach() -> bool:
	var to := player.global_position - global_position
	if spec.get("front_only", false) and (global_basis.inverse() * to).z > -0.5:
		return false        # Rita serves over the counter, not through the wall
	return to.length() <= spec.get("reach", 2.4)


func interact_prompt(p: Node3D) -> String:
	player = p
	if _state != State.SPOT or menu_open or _serving != "" or p.vehicle != null or not _in_reach():
		return ""
	if not spec.shifts[_shift].get("talk", true):
		return ""
	return "E  TALK"


func interact(p: Node3D) -> void:
	player = p
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return spec.name


func menu_footer() -> String:
	return WorldClock.text()


func _options() -> Array:
	var out := []
	match id:
		"tanaka":
			out.append({"name": "SMOKED FISH", "price": Food.MENU.fish.price, "do": _sell.bind("fish")})
			out.append({"name": "ASK ABOUT THE SPIRITS", "do": _lore})
		"celeste":
			out.append({"name": "ANY NEWS?", "do": _gossip})
			if _errand_done_day != WorldClock.day and _errand == null:
				out.append({"name": "HELP WITH HER BAG", "detail": "TAKE IT TO HER DOOR", "status": "+$6", "do": _start_errand})
		"biel":
			out.append({"name": "BUY A TIP", "price": 10, "do": _buy_tip})
			out.append({"name": "HOW'S IT GOING?", "do": _small_talk})
		"rita":
			out.append({"name": "BEER", "price": Food.MENU.beer.price, "do": _sell.bind("beer")})
			out.append({"name": "PASTEL", "price": Food.MENU.pastel.price, "do": _sell.bind("pastel")})
			out.append({"name": "WHAT'S THE WORD?", "do": _gossip})
		"valdir":
			out.append({"name": "THE OLD DAYS", "do": _lore})
			out.append({"name": "COLD CASES", "do": _cold_case})
	return out


func menu_entries() -> Array:
	var out := []
	var opts := _options()
	for i in opts.size():
		var o: Dictionary = opts[i]
		var e := {"key": str(i + 1), "name": o.name}
		if o.has("price"):
			e.price = o.price
			e.affordable = player != null and player.cash >= o.price
		else:
			e.price = 0
			e.affordable = true
			e.status = o.get("status", "TALK")
		if o.has("detail"):
			e.detail = o.detail
		out.append(e)
	return out


func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	var k: int = event.physical_keycode
	if k == KEY_E or k == KEY_BACKSPACE:
		close_menu()
		return true
	if k >= KEY_1 and k <= KEY_4:
		var opts := _options()
		var i := k - KEY_1
		if i < opts.size():
			(opts[i].do as Callable).call()
		return true
	return false


func _next_line(key: String) -> String:
	var lines: Array = spec[key]
	_talk_i += 1
	return lines[_talk_i % lines.size()]


func _lore() -> void:
	_say(_next_line("lore"))
	Stats.talked(id)
	Stats.gain("wits", Stats.GAIN.lore)
	close_menu()


func _small_talk() -> void:
	_say(_next_line("talk"))
	Stats.talked(id)
	close_menu()


func _cold_case() -> void:
	_say(_next_line("cases"))
	Stats.talked(id)
	Stats.gain("wits", Stats.GAIN.lore)
	close_menu()


## A rumour, with a marker on the map where it points.
func _gossip() -> void:
	var rumours: Array = spec.rumours
	_talk_i += 1
	var r: Array = rumours[_talk_i % rumours.size()]
	_say(r[0])
	Stats.talked(id)
	var where := _rumour_spot(r[1])
	if where != Vector3.INF:
		CityMap.set_waypoint(Vector2(where.x, where.z))
		if _hud and _hud.has_method("message"):
			_hud.message("MARKED ON YOUR MAP", Color(0.93, 0.43, 0.75))
	close_menu()


func _rumour_spot(what) -> Vector3:
	if what is Vector3:
		return HarborDistrict.to_world(what)
	if what is String and what != "":
		for n in get_tree().get_nodes_in_group("neighbours"):
			if n.id == what:
				for sh in n.spec.shifts:
					if sh.has("spot"):
						return HarborDistrict.to_world(sh.spot)
	return Vector3.INF


func _buy_tip() -> void:
	if player.cash < 10:
		_say("TEN BUCKS, DETECTIVE. INFORMATION AIN'T FREE.")
		return
	var best: Node3D
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Gangster and not e.dead:
			if best == null or e.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
				best = e
	if best == null:
		_say("NOBODY'S CARRYING TONIGHT. KEEP YOUR MONEY.")
		close_menu()
		return
	player.add_cash(-10)
	Sfx.play(self, "register", null, -8.0)
	Stats.gain("charm", Stats.GAIN.buy)
	Stats.gain("wits", Stats.GAIN.lore)
	_say("GUY WITH A PIECE, HANGING ROUND THERE. YOU DIDN'T HEAR IT FROM ME.")
	CityMap.set_waypoint(Vector2(best.global_position.x, best.global_position.z))
	if _hud and _hud.has_method("message"):
		_hud.message("MARKED ON YOUR MAP", Color(0.93, 0.43, 0.75))
	close_menu()


func _sell(food: String) -> void:
	var info: Dictionary = Food.MENU[food]
	if player.hands.holding():
		_say("YOUR HANDS ARE FULL, QUERIDO.")
		return
	if player.cash < info.price:
		_say("THAT'S $%d." % info.price)
		return
	player.add_cash(-info.price)
	Sfx.play(self, "register", null, -8.0)
	Stats.gain("charm", Stats.GAIN.buy)
	_say((spec.sold as Dictionary).get(food, "THERE YOU GO. $%d." % info.price))
	close_menu()
	_serving = food
	_serve_t = 0.0
	_serve_item = Food.make(food)
	(_body.hand_r as Node3D).add_child(_serve_item)
	_serve_item.position = Vector3(0, 0.07, 0.03)


## Reach out and hand it over; it changes hands at full stretch.
func _serve_step(delta: float) -> void:
	if _serving == "":
		return
	var arms: ReloadArms = _body.reload_arms
	arms.solve_left = false
	arms.influence = move_toward(arms.influence, 1.0, delta * 5.0)
	_serve_t += delta
	var u := _serve_t / SERVE_TIME
	var reach := smoothstep(0.0, 0.6, u) * (1.0 - smoothstep(0.75, 1.0, u))
	var far: Vector3 = spec.get("serve_reach", Vector3(0.05, 1.12, 0.55))
	arms.right_target = Vector3(0.18, 0.98, 0.12).lerp(far, reach)
	arms.right_hand_dir = Vector3(0, 0.3, 1.0)
	arms.right_pole = Vector3(1.0, -1.0, -0.3)
	if u >= 0.6 and _serve_item:
		_serve_item.queue_free()
		_serve_item = null
		if not player.hands.hold(_serving):
			player.add_cash(Food.MENU[_serving].price)
	if u >= 1.0:
		_serving = ""
		arms.influence = 0.0


# ------------------------------------------------------------ Celeste's bag
func _start_errand() -> void:
	_say("AI, BLESS YOU. MY BAG GOES TO MY DOOR, NUMBER 99 ON THE CROSS STREET.")
	var drop := NeighbourDrop.new()
	drop.prompt = "E  LEAVE DONA CELESTE'S BAG"
	drop.done.connect(_errand_done)
	get_parent().add_child(drop)
	drop.position = spec.door
	_errand = drop
	var w := HarborDistrict.to_world(spec.door)
	CityMap.set_waypoint(Vector2(w.x, w.z))
	close_menu()


func _errand_done() -> void:
	_errand_done_day = WorldClock.day
	Stats.gain("strength", Stats.GAIN.carry)
	Stats.gain("charm", Stats.GAIN.job)
	_errand = null
	player.add_cash(6)
	Sfx.play(player, "cash")
	if _hud and _hud.has_method("message"):
		_hud.message("DONA CELESTE'S BAG DELIVERED", Color(0.62, 0.8, 0.5))
