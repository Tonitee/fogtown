class_name Hideout
extends Node3D
## A gang hideout raid (design: "Hideout raids: design v1"). Runs the
## stealth rules for one building:
##
##   alert   CALM -> SUSPICIOUS (someone's meter is yellow) -> SEARCHING (a
##           guard lost you, found a body or heard a shot) -> ALARM (a bell
##           was rung) -> SWARM (the gang's cars have arrived)
##   noise   your footsteps by pace (crouch 0, walk 3 m, jog 8 m, sprint
##           14 m), doors, pick-ups, shots (40 m, every floor)
##   power   the fuse box: lights out (guards see 12 m instead of 25) and
##           the electric bells are dead; a guard comes to fix it
##   phone   cut the line outside: no reinforcements when the alarm goes
##   cars    ALARM with the phone working: 4 men 60 s later, up to 3 cars
##           90 s apart
##
## Subclasses build the place (_build_place) and put the guards in it.
## Each arrest pays a bonus. Clearing it (every armed guard dead, down,
## cuffed or surrendered) rates the raid GHOST (never spotted), CLEAN (no alarm)
## or LOUD. The result is saved ("raids" section). RETAKE_DAYS game days
## after a clear the gang moves back in while you're away: a fresh crew,
## the phone line mended and the loot restocked (evidence such as the
## ledger is only found once).

signal alert_changed(level: int)
signal cleared_raid(rating: String)

enum Alert { CALM, SUSPICIOUS, SEARCHING, ALARM, SWARM }
const ALERT_NAMES := ["CALM", "SUSPICIOUS", "SEARCHING", "ALARM", "SWARM"]
const SEARCH_TIME := 90.0
const REINFORCE_DELAY := 60.0
const REINFORCE_GAP := 90.0
const REINFORCE_WAVES := 3
const WAVE_SIZE := 4
const ARREST_BONUS := 150          # $ per arrest when the place is cleared (guess)
const SIGHT_LIT := 25.0
const SIGHT_DARK := 12.0
const ACTIVE_RANGE := 70.0
## Who's inside (guards, dogs, loot) is only drawn while the camera is
## within this of the building's walls (true distance, through a window from
## across the street), inside it, or once the gang is on alert: from further
## out the walls hide them anyway, but they were still drawn. (Was 25 m on
## each axis of the box: ~45 m at the corners, so Aurora's 32 guards, ~360
## draw calls, were drawn from most of downtown. Measured 2026-12-10.)
const SHOW_INSIDE := 15.0
## Guards and dogs think and move only with the player within this of the
## building's walls (sight is 25 m at most) or the gang on alert; further out
## they hold where they are. (Was the 70 m ACTIVE_RANGE from the building's
## origin: Aurora's guards ran their physics all over downtown.)
const GUARDS_AWAKE := 35.0
## Even near, only who's on the player's floor is drawn (within this height of
## his feet), plus anyone this close to the camera and anyone in the open air
## (open_air(): Aurora's roof): the floors in between hide the rest. Aurora's
## 32 guards were ~230 draw calls and ~8 ms a frame in Chrome from the street.
const FLOOR_SHOW := 2.2
const CLOSE_SHOW := 6.0
## Footstep noise radius by pace (m): crouch, walk, jog, sprint.
const STEP_NOISE := [0.0, 3.0, 8.0, 14.0]
const SHOT_NOISE := 40.0
const SUPPRESSED_NOISE := 5.0      # design doc
## Game days after a clear before the gang retakes the place (guess).
const RETAKE_DAYS := 3
## Loot kinds that never come back (story evidence).
const ONCE_KINDS := ["ledger"]

var hideout_id := "hideout"
var display_name := "HIDEOUT"
## Finding it (Leads): its district (one police tip each), how big a job it
## is (tips and ledgers go easiest first) and where it is, in words.
var district := ""
var tier := 1
var area_hint := "somewhere in the city"
var alert := Alert.CALM
var guards: Array = []
var dogs: Array = []               # RaidDogs (not in guards: they don't take orders)
var bells: Array[Node3D] = []
var lights: Array[Light3D] = []
var power := true
var phone_cut := false
var cleared := false
var cleared_day := 0               # WorldClock.day of the clear (saved)
var taken := {}                    # loot id -> true (saved, cleared on a retake)
var evidence := {}                 # ONCE_KINDS ids found (saved, never restocked)
var loot_guns: Array[Node] = []    # hand-pick WeaponPickups (they live in the scene root)
var arrests := 0
var kills := 0
var spotted_ever := false
var alarm_ever := false
## For the police report at the end (RaidReport): what this raid took.
var spotted_times := 0
var cash_seized := 0
var ammo_seized := 0
var evidence_seized: Array[String] = []
var raid_time := 0.0               # s from first stepping inside to the clear
var next_lead := ""                # what the ledger gave
var best_rating := ""              # GHOST > CLEAN > LOUD, saved
const RATINGS := ["LOUD", "CLEAN", "GHOST"]
var _spot_cool := 0.0
var _entered := false
var _report_due := false
var player: Node3D
var active := false
## Local boxes: inside `building` is the hideout; inside a `public` box an
## unarmed, upright player is just a customer.
var building: Array[AABB] = []
var public: Array[AABB] = []
var reinforce_spot := Vector3.ZERO      # local, where the cars pull up
var reinforce_yaw := 0.0

var nav_map := RID()
var nav_region := RID()
var nav_ready := false
var _search_left := 0.0
var _reinforce_t := -1.0
var _waves := 0
var _noise_t := 0.0
var _power_guard: Node = null
var _bell_player: AudioStreamPlayer3D
var _ringing := 0.0
var _aim_check := 0.0
var _colliders: Node3D             # what the navmesh is baked from
var _show_t := 0.0


func _ready() -> void:
	add_to_group("hideouts")
	add_to_group("save_state")
	_colliders = Node3D.new()
	_colliders.name = "Colliders"
	add_child(_colliders)
	_build_place()
	_bell_player = AudioStreamPlayer3D.new()
	_bell_player.stream = _bell_sound()
	_bell_player.max_distance = 80.0
	_bell_player.unit_size = 12.0
	add_child(_bell_player)
	player = get_tree().get_first_node_in_group("player")
	if player and player.has_signal("weapon_fired"):
		player.weapon_fired.connect(_on_player_fired)
	_bake_nav.call_deferred()
	get_tree().create_timer(0.3, false).timeout.connect(_spray_tag)


# --------------------------------------------------------------- subclass hooks
func _build_place() -> void:
	pass


func _spawn_guards() -> void:
	pass


## Lays out the loot (add_loot, hand-pick guns). Called again on a retake.
func _place_loot() -> void:
	pass


# --------------------------------------------------------------- building helpers
## Static trimesh collider for a kit part (also baked into the navmesh).
func add_solid(part: String, mat: Material = null, kit := "hideout") -> MeshInstance3D:
	var mi := EnvProps.add(self, kit, part, Vector3.ZERO, 0.0, mat if mat else EnvProps.material(kit))
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	body.add_child(cs)
	_colliders.add_child(body)
	return mi


func add_box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = center
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	_colliders.add_child(body)


func add_light(pos: Vector3, energy := 1.2, rng := 5.5, color := Color(1.0, 0.82, 0.6)) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_energy = energy
	l.omni_range = rng
	l.light_color = color
	l.shadow_enabled = false
	add_child(l)
	lights.append(l)
	return l


## pos / yaw in hideout space. Guards are top_level (they move in world space).
func add_guard(g: Node, pos: Vector3, yaw: float) -> Node:
	g.hideout = self
	g.top_level = true
	g.position = to_global(pos)
	g.rotation.y = global_rotation.y + yaw
	add_child(g)
	guards.append(g)
	g.killed.connect(func(_e): kills += 1; _check_cleared())
	return g


## A guard dog: at heel with its handler, or lying at a post (handler null).
func add_dog(pos: Vector3, yaw: float, handler: Node = null) -> RaidDog:
	var d := RaidDog.new()
	d.hideout = self
	d.handler = handler
	d.top_level = true
	d.position = to_global(pos)
	d.rotation.y = global_rotation.y + yaw
	if handler == null:
		d.post = to_global(pos)
	add_child(d)
	dogs.append(d)
	return d


func add_loot(id: String, kind: String, amount: int, pos: Vector3, title := "") -> void:
	if taken.has(id) or evidence.has(id):
		return
	var l := RaidLoot.new()
	l.id = id
	l.kind = kind
	if title != "":
		l.title = title
	l.amount = amount
	l.hideout = self
	l.position = pos
	add_child(l)
	l.taken.connect(func(it: RaidLoot):
		taken[it.id] = true
		if it.kind in ONCE_KINDS:
			evidence[it.id] = true
		match it.kind:
			"cash", "brick": cash_seized += it.amount
			"ammo": ammo_seized += 1
			"ledger": evidence_seized.append(it.title)
		if it.kind == "ledger" and Leads.me:
			var said := Leads.me.ledger(hideout_id)
			next_lead = said
			get_tree().create_timer(3.5, false).timeout.connect(func():
				var hud := get_tree().get_first_node_in_group("hud")
				if hud and hud.has_method("message"):
					hud.message(said)))


# --------------------------------------------------------------- navigation
func _bake_nav() -> void:
	nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(nav_map, 0.1)
	NavigationServer3D.map_set_cell_height(nav_map, 0.05)
	NavigationServer3D.map_set_up(nav_map, Vector3.UP)
	NavigationServer3D.map_set_active(nav_map, true)
	var nm := NavigationMesh.new()
	nm.cell_size = 0.1
	nm.cell_height = 0.05
	nm.agent_radius = 0.3
	nm.agent_height = 1.7
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 46.0
	nm.region_min_size = 1.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Layers.WORLD
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, _colliders)
	NavigationServer3D.bake_from_source_geometry_data_async(nm, src, func():
		nav_region = NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(nav_region, nav_map)
		NavigationServer3D.region_set_transform(nav_region, global_transform)
		NavigationServer3D.region_set_navigation_mesh(nav_region, nm)
		nav_ready = true
		_spawn_guards.call_deferred())


## Path for a guard (global points), or a straight line until the navmesh is up.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not nav_ready:
		return PackedVector3Array([to])
	var p := NavigationServer3D.map_get_path(nav_map, from, to, true)
	if p.is_empty():
		return PackedVector3Array([to])
	return p


func random_point_near(at: Vector3, radius: float) -> Vector3:
	if not nav_ready:
		return at
	for i in 6:
		var q := at + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
		var p := NavigationServer3D.map_get_closest_point(nav_map, q)
		if absf(p.y - at.y) < 1.2:
			return p
	return at


# --------------------------------------------------------------- rules
func _physics_process(delta: float) -> void:
	if not player or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")
		return
	active = global_position.distance_to(player.global_position) < ACTIVE_RANGE
	if active:
		# power cut with the player inside: the rooms go dark (DayNight dims
		# the ambient light), which is what the guards' flashlights are for
		var dark := 1.0 if not power and player_inside() else 0.0
		blackout = move_toward(blackout, dark, delta * 1.5)
	if cleared and nav_ready and not active and WorldClock.day >= cleared_day + RETAKE_DAYS:
		retake()
	var awake := alert > Alert.CALM or (active and wall_distance(player.global_position) < GUARDS_AWAKE)
	for g in guards + dogs:
		if is_instance_valid(g):
			g.set_physics_process(awake and not g.get("dragged"))
	_show_t -= delta
	if _show_t <= 0.0:
		_show_t = 0.25
		_show_inside()
	if _report_due and (not active or not player_inside()):
		_report_due = false               # walked out: the police report
		var rep := get_tree().get_first_node_in_group("raid_report")
		if rep:
			rep.show_report(report())
	if not active or cleared:
		return
	_spot_cool -= delta
	if not _entered and player_inside():
		_entered = true
	if _entered or alert > Alert.CALM:
		raid_time += delta
	_player_noise(delta)
	_check_aim(delta)
	_tick_alert(delta)
	_tick_bell(delta)


## Draws the people and loot inside only when they could be seen: the camera
## near or in the building, or the gang on alert (they may come out). Anyone
## standing outside the building stays drawn.
func _show_inside() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var near := alert > Alert.CALM
	if not near:
		near = wall_distance(cam.global_position) < SHOW_INSIDE
	var all_floors := alert > Alert.CALM
	var feet_y: float = player.global_position.y if player and is_instance_valid(player) else cam.global_position.y
	for n in get_children():
		if not (n is Enemy or n is RaidLoot):
			continue
		var at := (n as Node3D).global_position
		var local := to_local(at)
		var show := not _inside(local, building)
		if not show and near:
			show = all_floors or open_air(local) or absf(at.y - feet_y) < FLOOR_SHOW \
					or at.distance_to(cam.global_position) < CLOSE_SHOW
		if (n as Node3D).visible != show:
			(n as Node3D).visible = show


## In the hideout but out in the open (seen from outside whatever the floor).
func open_air(_local: Vector3) -> bool:
	return false


## Footsteps: a noise every quarter second while moving, by pace.
func _player_noise(delta: float) -> void:
	_noise_t -= delta
	if _noise_t > 0.0 or not player.is_on_floor():
		return
	_noise_t = 0.25
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	if v < 0.4:
		return
	var r: float = STEP_NOISE[0] if player.get("crouching") else (STEP_NOISE[1] if v < 2.6 else (STEP_NOISE[2] if v < 5.0 else STEP_NOISE[3]))
	if r > 0.0:
		noise(player.global_position, r, player)


func _on_player_fired() -> void:
	if active and not cleared:
		if player.get("last_shot_quiet"):
			noise(player.global_position + Vector3(0, 1.4, 0), SUPPRESSED_NOISE, player)   # heard only close by
		else:
			noise(player.global_position + Vector3(0, 1.4, 0), SHOT_NOISE, player, true)


## Tells every guard about a sound at `pos` heard up to `radius` m.
## loud: a gunshot (heard through floors, never ignored).
## A distraction (a thrown bottle smashing): the nearest guard in earshot who
## isn't busy comes to look at where it landed. Returns true if one did.
func distraction(pos: Vector3, radius: float) -> bool:
	if not active or cleared or alert >= Alert.ALARM:
		return false
	var best: RaidGuard = null
	var best_d := radius
	var space := get_world_3d().direct_space_state
	for g in guards:
		if not is_instance_valid(g) or g.dead or g.civilian or not g.armed:
			continue                     # staff only glance up; a gunman goes to look
		if not (g.mode in [RaidGuard.Mode.ROUTINE, RaidGuard.Mode.CURIOUS, RaidGuard.Mode.INVESTIGATE]):
			continue
		if g.role == "sleep" and g.mode == RaidGuard.Mode.ROUTINE:
			continue
		var d: float = g.global_position.distance_to(pos)
		if absf(pos.y - g.global_position.y) > 1.8:
			d /= 0.35                    # through a floor
		elif not space.intersect_ray(PhysicsRayQueryParameters3D.create(g.global_position + Vector3(0, 1.5, 0), pos + Vector3(0, 0.3, 0), Layers.WORLD)).is_empty():
			d *= 2.0                     # through a wall: half as far
		if d < best_d:
			best_d = d
			best = g
	if best:
		best.distracted(pos)
	return best != null


func noise(pos: Vector3, radius: float, source: Node, loud := false) -> void:
	for g in guards:
		if is_instance_valid(g) and not g.dead:
			g.hear(pos, radius, source, loud)


## Aiming at a guard who isn't fighting you: "Police! Hands up!"
func _check_aim(delta: float) -> void:
	_aim_check -= delta
	if _aim_check > 0.0:
		return
	_aim_check = 0.15
	if not player.has_method("is_aiming") or not player.is_aiming() or not gun_drawn():
		return
	var cam: Camera3D = player.camera()
	var from := cam.global_position
	var fwd := -cam.global_basis.z
	for g in guards:
		if not is_instance_valid(g) or g.dead:
			continue
		var to: Vector3 = (g.global_position + Vector3(0, 1.2, 0)) - from
		if to.length() > 9.0 or fwd.angle_to(to) > deg_to_rad(9.0):
			continue
		g.aimed_at(player)


## A tip for the HUD, or "": near the front door with a gun out and nobody
## onto you yet.
func hint() -> String:
	if alert != Alert.CALM or not gun_drawn() or player_inside():
		return ""
	var door := to_global(front_door)
	if player.global_position.distance_to(door) < 9.0:
		return "PUT YOUR GUN AWAY TO WALK IN"
	return ""


var front_door := Vector3.ZERO      # local, the public way in
var _tag: MeshInstance3D            # the gang's tag sprayed by the door (a tell)


func door_world() -> Vector3:
	return to_global(front_door)


func tag_world() -> Vector3:
	return _tag.global_position if _tag else door_world()


## Sprays the gang's tag on the wall beside the front door: a ray from just
## outside finds the wall. Called once the building is up.
func _spray_tag() -> void:
	if front_door == Vector3.ZERO:
		return
	var out := front_door
	var space := get_world_3d().direct_space_state
	# beside the door at eye level, else over the door: the whole tag must
	# land on flat wall (not a window or the door's reveal)
	for spot in [Vector2(1.6, 1.2), Vector2(-1.6, 1.2), Vector2(2.4, 1.2), Vector2(-2.4, 1.2), Vector2(5.8, 1.2), Vector2(0.0, 2.75)]:
		var hit := {}
		var ok := true
		for dx in [0.0, -0.5, 0.5]:
			var a := out + Vector3(spot.x + dx, spot.y, 1.2)
			var q := PhysicsRayQueryParameters3D.create(to_global(a), to_global(a - Vector3(0, 0, 2.7)), Layers.WORLD)
			var h := space.intersect_ray(q)
			if h.is_empty() or absf(h.normal.y) > 0.3 or (not hit.is_empty() and absf(to_local(h.position).z - to_local(hit.position).z) > 0.05):
				ok = false
				break
			if hit.is_empty():
				hit = h
		if not ok:
			continue
		_tag = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.95, 0.57)
		_tag.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://models/env/gang_tag.png")
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_tag.material_override = mat
		_tag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(_tag)
		var n: Vector3 = hit.normal
		_tag.global_position = hit.position + n * 0.012
		_tag.global_basis = Basis.looking_at(-n, Vector3.UP)
		return


func gun_drawn() -> bool:
	var w: Dictionary = player.weapon()
	var id: String = w.get("data", {}).get("id", "fists")
	return id != "fists" and id != "medkit"


## Is the player somewhere he isn't allowed (or acting like a cop)?
func trespassing() -> bool:
	var local := to_local(player.global_position)
	if not _inside(local, building):
		return gun_drawn() and alert >= Alert.SEARCHING
	if alert >= Alert.SEARCHING:
		return true
	if gun_drawn() or player.get("crouching"):
		return true
	return not _inside(local, public)


func player_inside() -> bool:
	if player == null or not is_instance_valid(player):
		return false                      # first frames (LOADING): not met the player yet
	return _inside(to_local(player.global_position), building)


## Metres from a world point to the nearest wall of the building (0 inside).
func wall_distance(world: Vector3) -> float:
	var c := to_local(world)
	var best := INF
	for b in building:
		var q := c.clamp(b.position, b.end)
		best = minf(best, c.distance_to(q))
	return best


func _inside(local: Vector3, boxes: Array[AABB]) -> bool:
	for b in boxes:
		if b.has_point(local):
			return true
	return false


## How far a guard can make the player out from (lights, power).
func sight_range() -> float:
	if player_inside():
		return SIGHT_LIT if power else SIGHT_DARK
	return SIGHT_LIT


func raise(level: int) -> void:
	if level <= alert:
		if level == Alert.SEARCHING:
			_search_left = SEARCH_TIME
		return
	alert = level as Alert
	if level >= Alert.SEARCHING:
		_search_left = SEARCH_TIME
	if level >= Alert.ALARM and not alarm_ever:
		alarm_ever = true
		_reinforce_t = REINFORCE_DELAY if not phone_cut else -1.0
	alert_changed.emit(alert)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("message") and level >= Alert.SEARCHING:
		hud.message(display_name + ": " + ALERT_NAMES[level])


## A guard saw you for sure.
func on_spotted(by: Node) -> void:
	spotted_ever = true
	if _spot_cool <= 0.0:              # one sighting, however many saw it
		spotted_times += 1
	_spot_cool = 12.0
	raise(Alert.SEARCHING)
	# the nearest guard who isn't busy fighting runs for a bell
	for g in guards:
		if is_instance_valid(g) and not g.dead and g.mode == RaidGuard.Mode.BELL:
			return                  # someone's already on his way
	if alert < Alert.ALARM and power and not bells.is_empty():
		var best: Node = null
		var bd := INF
		for g in guards:
			if not is_instance_valid(g) or not g.can_run_bell():
				continue
			var d: float = _nearest_bell(g.global_position).distance_to(g.global_position)
			if g == by:
				d += 4.0        # the one who saw you would rather shoot
			if d < bd:
				bd = d
				best = g
		if best:
			best.run_to_bell(_nearest_bell(best.global_position))


## Where a guard stands to ring the nearest bell (on the floor under it).
func _nearest_bell(from: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for b in bells:
		var at: Vector3 = b.get_meta("stand", b.global_position)
		var d := absf(at.y - from.y) * 4.0 + at.distance_to(from)
		if d < bd:
			bd = d
			best = at
	return best


## A guard reached a bell. Dead without power.
func ring_bell(at: Vector3) -> bool:
	if not power:
		return false
	_ringing = 6.0
	_bell_player.global_position = at
	_bell_player.play()
	raise(Alert.ALARM)
	for g in guards:
		if is_instance_valid(g) and not g.dead:
			g.hear(at, 999.0, null, true)
	return true


func _tick_bell(delta: float) -> void:
	if _ringing > 0.0:
		_ringing -= delta
		if _ringing <= 0.0:
			_bell_player.stop()


func _tick_alert(delta: float) -> void:
	var anyone_yellow := false
	var anyone_fighting := false
	for g in guards:
		if not is_instance_valid(g) or g.dead:
			continue
		if g.suspicion >= 1.0:
			anyone_yellow = true
		if g.is_fighting():
			anyone_fighting = true
	match alert:
		Alert.CALM:
			if anyone_yellow:
				raise(Alert.SUSPICIOUS)
		Alert.SUSPICIOUS:
			if not anyone_yellow:
				alert = Alert.CALM
				alert_changed.emit(alert)
		Alert.SEARCHING:
			if anyone_fighting:
				_search_left = SEARCH_TIME
			else:
				_search_left -= delta
				if _search_left <= 0.0:
					alert = Alert.SUSPICIOUS if anyone_yellow else Alert.CALM
					alert_changed.emit(alert)
					for g in guards:
						if is_instance_valid(g) and not g.dead:
							g.stand_down()
	if alert >= Alert.ALARM and _reinforce_t > 0.0 and not phone_cut:
		_reinforce_t -= delta
		if _reinforce_t <= 0.0:
			_send_wave()
			_waves += 1
			_reinforce_t = REINFORCE_GAP if _waves < REINFORCE_WAVES else -1.0


func reinforcements_in() -> float:
	return _reinforce_t if alert >= Alert.ALARM and not phone_cut else -1.0


func _send_wave() -> void:
	var at := global_transform * reinforce_spot
	var yaw := global_rotation.y + reinforce_yaw
	var car := Car.new(Color(0.12, 0.12, 0.14))
	get_tree().current_scene.add_child(car)
	car.global_position = at
	car.rotation.y = yaw
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var guns := ["smg", "shotgun", "pistol", "smg"]
	for i in WAVE_SIZE:
		var g := RaidGuard.new()
		g.weapon_id = guns[i % guns.size()]
		g.role = "hunter"
		g.display_name = "GANG CAR"
		g.look = ["soldier", "gunner", "brute", "soldier_b"][i % 4]
		var p := at + side * 1.8 + fwd * (1.5 - i * 1.0)
		add_guard(g, to_local(p), yaw - global_rotation.y)
		g.hunt(player.global_position)
	alert = Alert.SWARM
	alert_changed.emit(alert)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("message"):
		hud.message("THE GANG'S CAR IS HERE")


# --------------------------------------------------------------- power, phone
## 0 lights on .. 1 the room the player is in has no power (DayNight reads it).
static var blackout := 0.0


func set_power(on: bool, by_player := true) -> void:
	if on == power:
		return
	power = on
	for l in lights:
		l.visible = on
	if not on:
		_ringing = 0.0
		_bell_player.stop()
		# everyone notices the lights going out; one goes to the fuse box
		for g in guards:
			if is_instance_valid(g) and not g.dead:
				g.lights_out()
		_send_fixer()
	elif not by_player:
		for g in guards:
			if is_instance_valid(g) and not g.dead:
				g.suspicion = minf(g.suspicion, 0.9)


func _send_fixer() -> void:
	var fuse: Node3D = get_node_or_null("FuseBox")
	if not fuse:
		return
	var best: Node = null
	var bd := INF
	for g in guards:
		if not is_instance_valid(g) or not g.can_investigate():
			continue
		var d: float = g.global_position.distance_to(fuse.global_position) + absf(g.global_position.y - fuse.global_position.y) * 6.0
		if d < bd:
			bd = d
			best = g
	if best:
		var at := fuse.global_position + fuse.global_basis.z * 0.7
		at.y -= 1.35                # down on the floor in front of it
		best.fix_power(at)


func cut_phone() -> void:
	phone_cut = true
	_reinforce_t = -1.0


# --------------------------------------------------------------- arrests, clearing
func on_arrest(_g: Node) -> void:
	arrests += 1
	if player and player.has_method("add_cash"):
		player.add_cash(ARREST_BONUS)          # the arrest bonus, paid as you make it
	_check_cleared()


func on_neutralised(_g: Node) -> void:
	_check_cleared()


func _check_cleared() -> void:
	if cleared:
		return
	for g in guards:
		if is_instance_valid(g) and g.is_threat():
			return
	cleared = true
	cleared_day = WorldClock.day
	var rating := rating_now()
	if best_rating == "" or RATINGS.find(rating) > RATINGS.find(best_rating):
		best_rating = rating
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("message"):
		hud.message("%s CLEARED - %s - WALK OUT FOR THE REPORT" % [display_name, rating])
	_report_due = true
	cleared_raid.emit(rating)
	set_power(true, false)


func rating_now() -> String:
	return "LOUD" if alarm_ever else ("CLEAN" if spotted_ever else "GHOST")


## The police report's numbers (scripts/ui/raid_report.gd).
func report() -> Dictionary:
	var guns := 0
	for p in loot_guns:
		if not is_instance_valid(p) or not p.is_inside_tree():
			guns += 1
	var crew := 0
	for g in guards:
		if is_instance_valid(g) and not g.civilian:
			crew += 1
	return {"name": display_name, "rating": rating_now(), "arrests": arrests, "kills": kills,
		"crew": crew, "spotted": spotted_times, "alarm": alarm_ever, "reinforced": _waves,
		"cash": cash_seized, "guns": guns, "ammo": ammo_seized, "evidence": evidence_seized.duplicate(),
		"bonus": arrests * ARREST_BONUS, "time": raid_time, "lead": next_lead,
		"day": WorldClock.day, "best": best_rating}


# --------------------------------------------------------------- retake
## The gang moves back in: what's left of the old crew goes (the dead,
## the cuffed), a fresh crew takes their posts, power and phone are fixed
## and the loot is restocked. Only while the player is away.
func retake() -> void:
	for g in guards:
		if is_instance_valid(g):
			g.queue_free()
	guards.clear()
	for d in dogs:
		if is_instance_valid(d):
			d.queue_free()
	dogs.clear()
	for n in get_children():
		if n is RaidLoot:
			n.queue_free()
	for p in loot_guns:
		if is_instance_valid(p) and p.is_inside_tree():
			p.get_parent().remove_child(p)   # fires tree_exiting now, before taken is reset
			p.queue_free()
	loot_guns.clear()
	taken.clear()
	cleared = false
	alert = Alert.CALM
	alarm_ever = false
	spotted_ever = false
	arrests = 0
	kills = 0
	spotted_times = 0
	cash_seized = 0
	ammo_seized = 0
	evidence_seized.clear()
	raid_time = 0.0
	next_lead = ""
	_entered = false
	_report_due = false
	phone_cut = false
	_reinforce_t = -1.0
	_waves = 0
	_search_left = 0.0
	_power_guard = null
	set_power(true, false)
	_place_loot()
	_spawn_guards()
	alert_changed.emit(alert)


# --------------------------------------------------------------- save
func save_state(cfg: ConfigFile) -> void:
	cfg.set_value("raids", hideout_id + "_taken", taken.keys())
	cfg.set_value("raids", hideout_id + "_evidence", evidence.keys())
	cfg.set_value("raids", hideout_id + "_cleared", cleared)
	cfg.set_value("raids", hideout_id + "_cleared_day", cleared_day)
	cfg.set_value("raids", hideout_id + "_best", best_rating)


func load_state(cfg: ConfigFile) -> void:
	for id in cfg.get_value("raids", hideout_id + "_taken", []):
		taken[id] = true
	for id in cfg.get_value("raids", hideout_id + "_evidence", []):
		evidence[id] = true
	for n in get_children():
		if n is RaidLoot and taken.has(n.id) and n.kind in ONCE_KINDS:
			evidence[n.id] = true        # saves from before restocking
		if n is RaidLoot and (taken.has(n.id) or evidence.has(n.id)):
			n.queue_free()
	best_rating = str(cfg.get_value("raids", hideout_id + "_best", ""))
	if cfg.get_value("raids", hideout_id + "_cleared", false):
		cleared = true
		cleared_day = int(cfg.get_value("raids", hideout_id + "_cleared_day", WorldClock.day))
		for g in guards + dogs:
			if is_instance_valid(g):
				g.queue_free()
		guards.clear()
		dogs.clear()


# --------------------------------------------------------------- sound
## An electric alarm bell, made here (a fast hammer on a ~1.1 kHz gong).
func _bell_sound() -> AudioStreamWAV:
	var rate := 22050
	var secs := 1.0
	var n := int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var strike := fmod(t, 1.0 / 22.0) * 22.0          # 22 hammer blows a second
		var env := exp(-strike * 3.0) * 0.55 + 0.25
		var s := (sin(TAU * 1130.0 * t) * 0.6 + sin(TAU * 2710.0 * t) * 0.25 + sin(TAU * 3920.0 * t) * 0.15) * env
		var v := int(clampf(s, -1.0, 1.0) * 26000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w
