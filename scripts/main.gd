extends Node3D
## Test scene: a foggy patch of city with a walkable player, plus a
## combat test: cover props, gangsters, a yurei, pickups and the HUD.
## Everything is built in code for now, so the scene file stays tiny
## while we figure out the real level pipeline.

const PSX_SHADER := preload("res://shaders/psx.gdshader")
const GROUND_SHADER := preload("res://shaders/psx_ground.gdshader")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const PauseScript := preload("res://scripts/ui/pause_menu.gd")
const PickupScript := preload("res://scripts/combat/pickup.gd")

const RESPAWN_DELAY := 3.0
const CONTRACTOR_SPOT := Vector3(6.1, 0.0, 8.7)
const GAS_LOT := Vector2i(2, -1)          # city block (16 m grid) with the gas station

const GROUND_SIZE := 200.0
const TALL_TREES := ["tree_tall_a", "tree_tall_b", "tree_tall_c", "tree_tall_d"]

var _player: CharacterBody3D
var _home: Apartment
var _hud: Control
var _pause: Control
var _wheel: WeaponWheel
var _respawn_left := 0.0


func _ready() -> void:
	add_child(GameView.new())       # 3D at 480x270, UI sharp on top
	CityMap.reset()
	Footsteps.reset()
	SaveGame.open()                   # progress from last time (scripts/life/save_game.gd)
	_setup_input()
	_add_environment()
	_add_ground()
	_add_buildings()
	add_child(WorldClock.new())       # before the harbor: its neighbours keep hours
	SaveGame.apply_clock()
	add_child(HarborDistrict.new())   # west of downtown, along the avenue
	_add_street_life()
	_add_cover()
	add_child(Traffic.new())          # a few cars driving round the streets
	add_child(Ambience.new())         # the city's background sound
	_add_player()
	_add_shops()
	_add_enemies()
	_add_pickups()
	_add_map_spots()
	CityMap.build(self)
	_add_hud()
	var saver := SaveGame.new()       # puts the rest back, then autosaves
	saver.player = _player
	add_child(saver)


func _process(delta: float) -> void:
	if _respawn_left > 0.0:
		_respawn_left -= delta
		_hud.respawn_in = _respawn_left
		if _respawn_left <= 0.0:
			_player.respawn()
			for e in get_tree().get_nodes_in_group("enemies"):
				e.reset()


func _setup_input() -> void:
	var bindings := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"run": [KEY_SHIFT],
		"reload": [KEY_R],
		"weapon_1": [KEY_1],
		"weapon_2": [KEY_2],
		"weapon_3": [KEY_3],
		"weapon_4": [KEY_4],
		"weapon_wheel": [KEY_Q],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	var mouse := {
		"fire": MOUSE_BUTTON_LEFT,
		"aim": MOUSE_BUTTON_RIGHT,
		"weapon_next": MOUSE_BUTTON_WHEEL_DOWN,
		"weapon_prev": MOUSE_BUTTON_WHEEL_UP,
	}
	for action in mouse:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mev := InputEventMouseButton.new()
		mev.button_index = mouse[action]
		InputMap.action_add_event(action, mev)


func _add_environment() -> void:
	SkyLight.build(self)


func _psx_material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PSX_SHADER
	mat.set_shader_parameter("albedo", color)
	return mat


## Ground, streets and the crossing. Collision stays as simple slabs; the
## visuals are textured surfaces (see tools/env/make_ground.py) tiled in world
## space: dirt lots, two-lane asphalt, zebra crossings and a plain crossing.
func _add_ground() -> void:
	_add_collision_box(Vector3(GROUND_SIZE, 1.0, GROUND_SIZE), Vector3(0, -0.5, 0))
	_add_collision_box(Vector3(GROUND_SIZE, 0.05, 8.0), Vector3(0, 0.02, 0))
	_add_collision_box(Vector3(8.0, 0.05, GROUND_SIZE), Vector3(0, 0.02, 0))
	_add_surface(Vector3(GROUND_SIZE, 1.0, GROUND_SIZE), Vector3(0, -0.5, 0), _ground_mat("lot", Vector2(4, 4)))
	var run := GROUND_SIZE * 0.5 - 7.0
	var mid := 7.0 + run * 0.5
	for e in [-1.0, 1.0]:
		# road from the crossing out to the edge of the map
		_add_surface(Vector3(8.0, 0.05, run), Vector3(0, 0.02, e * mid),
				_ground_mat("road", Vector2(8, 4), Vector2(0.5, 0)))
		_add_surface(Vector3(run, 0.05, 8.0), Vector3(e * mid, 0.02, 0),
				_ground_mat("road", Vector2(8, 4), Vector2(0.5, 0), true))
		# zebra crossings in line with the sidewalks (3 m, from 4 to 7 m out)
		var near := 4.0 if e > 0 else -7.0
		_add_surface(Vector3(8.0, 0.05, 3.0), Vector3(0, 0.02, e * 5.5),
				_ground_mat("crosswalk", Vector2(8, 3), Vector2(0.5, -near / 3.0)))
		_add_surface(Vector3(3.0, 0.05, 8.0), Vector3(e * 5.5, 0.02, 0),
				_ground_mat("crosswalk", Vector2(8, 3), Vector2(0.5, -near / 3.0), true))
	_add_surface(Vector3(8.0, 0.05, 8.0), Vector3(0, 0.02, 0), _ground_mat("asphalt", Vector2(4, 4)))


var _ground_mats := {}


func _ground_mat(tex: String, tile: Vector2, off := Vector2.ZERO, swap := false) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [tex, tile, off, swap]
	if not _ground_mats.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = GROUND_SHADER
		mat.set_shader_parameter("albedo_texture", load("res://models/env/ground/%s.png" % tex))
		mat.set_shader_parameter("tile_size", tile)
		mat.set_shader_parameter("offset", off)
		mat.set_shader_parameter("swap_axes", swap)
		_ground_mats[key] = mat
	return _ground_mats[key]


func _add_collision_box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	add_child(body)


## Visual-only box with a given material, split into 4 m cells like the rest.
func _add_surface(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	_subdivide(box)
	box.material = mat
	mesh.mesh = box
	mesh.position = pos
	add_child(mesh)


## City blocks on a 16 m grid around the two crossing streets. Most lots get
## a tenement facing the nearest street (brick colour varies per building);
## the rest are vacant lots with a dead tree or pine, bushes and weeds.
func _add_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1999
	var bricks := [
		Color(0.48, 0.27, 0.2), Color(0.42, 0.3, 0.24), Color(0.36, 0.34, 0.31),
		Color(0.5, 0.36, 0.26), Color(0.4, 0.22, 0.18),
	]
	var stuccos := [
		Color("8c8270"), Color("7a8a8c"), Color("9a8a6e"), Color("86786c"),
	]
	for gx in range(-5, 6):
		for gz in range(-5, 6):
			if gx == 0 or gz == 0:
				continue  # leave the streets clear
			# pull each lot 4 m toward the streets so buildings line the sidewalks
			var pos := Vector3(gx * 16.0 - signf(gx) * 4.0, 0, gz * 16.0 - signf(gz) * 4.0)
			var deli := gx == -1 and gz == 1  # the deli on the corner by spawn
			var home := gx == 1 and gz == 1   # the player's apartment block, across from the deli
			var clothes := gx == -1 and gz == -1   # the clothes store, up the street from the deli
			if gx == GAS_LOT.x and gz == GAS_LOT.y:
				_add_gas_station(pos, rng)
				continue
			if rng.randf() < 0.25 and not deli and not home and not clothes:
				_add_vacant_lot(pos, rng)
				continue
			var yaw: float
			if absi(gx) <= absi(gz):
				yaw = -signf(gx) * PI / 2  # face the north-south street
			else:
				yaw = PI if gz > 0 else 0.0  # face the east-west street
			var colour_roll := rng.randi()
			if home:
				_home = Apartment.new()
				_home.position = pos
				_home.rotation.y = yaw
				_home.stucco = stuccos[colour_roll % stuccos.size()]
				add_child(_home)
			elif deli:
				EnvProps.tenement_deli(self, pos, yaw, bricks[colour_roll % bricks.size()])
			elif clothes:
				var store := ClothesStore.new()
				store.position = pos
				store.rotation.y = yaw
				store.brick = bricks[colour_roll % bricks.size()]
				add_child(store)
			elif posmod(gx * 7 + gz * 13, 3) == 0:
				EnvProps.residential(self, pos, yaw, stuccos[colour_roll % stuccos.size()])
			else:
				EnvProps.tenement(self, pos, yaw, bricks[colour_roll % bricks.size()])
			# potted plants either side of the shop door
			var front := Vector3(sin(yaw), 0, cos(yaw))
			var side := Vector3(cos(yaw), 0, -sin(yaw))
			for k in [-1.75, 1.75]:
				EnvProps.add(self, "plants", "pot_plant", pos + front * 5.4 + side * k, rng.randf() * TAU)


## The gas station, across the avenue from your block. It still draws the
## same random numbers the lot used to, so the rest of the city doesn't move.
func _add_gas_station(pos: Vector3, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.25:
		var scratch := Node3D.new()
		_add_vacant_lot(pos, rng, scratch)
		scratch.free()
	else:
		rng.randi()
		rng.randf()
		rng.randf()
	var station := GasStation.new()
	station.position = pos
	station.rotation.y = 0.0 if GAS_LOT.y < 0 else PI   # forecourt toward the east-west street
	add_child(station)
	CityMap.add_spot("gas", pos)


func _add_vacant_lot(pos: Vector3, rng: RandomNumberGenerator, parent: Node3D = null) -> void:
	if parent == null:
		parent = self
	var kind := "tree_dead" if rng.randf() < 0.6 else "tree_pine"
	EnvProps.tree(parent, kind, pos + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2)),
			rng.randf() * TAU, rng.randf_range(0.85, 1.15))
	for i in 3:
		var p := pos + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
		EnvProps.add(parent, "plants", "bush", p, rng.randf() * TAU,
				EnvProps.material("plants", true, Color.WHITE, Color(0.85, 0.9, 0.8)), rng.randf_range(0.7, 1.2))
	for i in 6:
		var p := pos + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5))
		EnvProps.add(parent, "plants", "weeds", p, rng.randf() * TAU, null, rng.randf_range(0.8, 1.5))


## Sidewalks along both streets, lined with street trees in iron grates,
## the odd dead tree, concrete planters and weeds along the kerb.
func _add_street_life() -> void:
	var half := GROUND_SIZE * 0.5
	var run := half - 4.0          # each sidewalk stops at the crossing street
	var mid := 4.0 + run * 0.5
	for s in [-1.0, 1.0]:
		# slab joints line up with the kerb edge (4 m from the street's middle)
		var walk_mat := _ground_mat("sidewalk", Vector2(3, 3), Vector2(-(4.0 if s > 0 else -7.0) / 3.0, 0))
		var walk_mat_ew := _ground_mat("sidewalk", Vector2(3, 3), Vector2(-(4.0 if s > 0 else -7.0) / 3.0, 0), true)
		for e in [-1.0, 1.0]:
			_add_surface(Vector3(3.0, 0.06, run), Vector3(s * 5.5, 0.03, e * mid), walk_mat)
			# east-west sidewalks start at 7 m so they don't overlap the corner squares
			_add_surface(Vector3(run - 3.0, 0.06, 3.0), Vector3(e * (mid + 1.5), 0.03, s * 5.5), walk_mat_ew)
			_add_surface(Vector3(0.25, 0.08, run), Vector3(s * 4.1, 0.04, e * mid), _ground_mat("kerb", Vector2(1, 1), Vector2.ZERO, true))
			_add_surface(Vector3(run, 0.08, 0.25), Vector3(e * mid, 0.04, s * 4.1), _ground_mat("kerb", Vector2(1, 1)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var scratch := Node3D.new()
	for along in range(-84, 85, 12):
		if absi(along) < 10:
			continue  # keep the crossing open
		for s in [-1.0, 1.0]:
			for axis in 2:
				var p := Vector3(s * 5.6, 0, along + 3.0) if axis == 0 else Vector3(along + 3.0, 0, s * 5.6)
				# Keep the gas station's driveway clear: same random draws, but
				# whatever would stand in front of it goes into a scratch node.
				var into: Node3D = scratch if _blocks_gas_station(p) else self
				var r := rng.randf()
				if r < 0.08:
					continue
				if r < 0.15:
					EnvProps.tree(into, "tree_dead", p, rng.randf() * TAU, rng.randf_range(0.8, 1.0))
				else:
					# tall street trees, crowns leaning out over the road
					var to_road := Vector3(-s, 0, 0) if axis == 0 else Vector3(0, 0, -s)
					var yaw := atan2(to_road.x, to_road.z) + rng.randf_range(-0.5, 0.5)
					var kind: String = TALL_TREES[rng.randi() % TALL_TREES.size()]
					var tint := Color(1, 1, 1).lerp(Color(0.82, 0.95, 0.72), rng.randf())
					EnvProps.tree(into, kind, p, yaw, rng.randf_range(0.85, 1.15), tint)
				EnvProps.add(into, "plants", "tree_pit", p + Vector3(0, 0.065, 0))
				# a planter halfway to the next tree, now and then
				var q := p + (Vector3(0, 0, 6) if axis == 0 else Vector3(6, 0, 0))
				# (not out in the crossing: one used to sit on the zebra stripes)
				if rng.randf() < 0.25 and absf(q.x if axis == 1 else q.z) > 8.0:
					var at: Node3D = scratch if _blocks_gas_station(q) else self
					EnvProps.add(at, "plants", "planter", q, 0.0 if axis == 1 else PI / 2)
					EnvProps.add_collider(at, q, 0.0 if axis == 1 else PI / 2,
							[[Vector3(1.4, 0.5, 0.6), Vector3(0, 0.25, 0)]])
				# weeds in the gutter
				for i in rng.randi_range(0, 2):
					var w := Vector3(s * 4.0, 0, along + rng.randf_range(0, 12)) if axis == 0 \
							else Vector3(along + rng.randf_range(0, 12), 0, s * 4.0)
					EnvProps.add(into, "plants", "weeds", w, rng.randf() * TAU, null, rng.randf_range(0.6, 1.0))
	scratch.free()
	_add_street_lamps()


## The quay's street lamp (approved with the Cais rework) along downtown's
## sidewalks too: one every 24 m, alternating sides, halfway between street
## trees, standing at the kerb with the lantern out over the road.
func _add_street_lamps() -> void:
	var i := 0
	for along in range(-84, 85, 12):
		var z := along + 9.0
		if absf(z) < 10.0:
			continue  # the crossing
		i += 1
		if i % 2 == 1:
			continue
		for axis in 2:
			var s := 1.0 if (i / 2 + axis) % 2 == 0 else -1.0
			var p := Vector3(s * 4.6, 0, z) if axis == 0 else Vector3(z, 0, s * 4.6)
			if _blocks_gas_station(p):
				continue
			# the lamp's arm reaches along its +Z: turn it out over the road
			var to_road := Vector3(-s, 0, 0) if axis == 0 else Vector3(0, 0, -s)
			var yaw := atan2(to_road.x, to_road.z)
			EnvProps.add(self, "harbor", "quay_lamp", p, yaw)
			EnvProps.add_collider(self, p, yaw, [[Vector3(0.36, 8.0, 0.36), Vector3(0, 4.0, 0)]])
			StreetLights.add_lamp(self, p + to_road * 1.7 + Vector3(0, 7.95, 0))


## True for sidewalk spots in front of the gas station's forecourt.
func _blocks_gas_station(p: Vector3) -> bool:
	var lot := Vector3(GAS_LOT.x * 16.0 - signf(GAS_LOT.x) * 4.0, 0, GAS_LOT.y * 16.0 - signf(GAS_LOT.y) * 4.0)
	return absf(p.x - lot.x) < 9.5 and absf(p.z - lot.z) < 9.5


## Splits long boxes into cells of at most 4 m, like PS1 games tessellated
## their floors. Vertex snapping on one huge quad (corners far off-screen or
## behind the camera) warps the whole surface, which made the ground's
## lighting and shadows pop while turning the camera.
func _subdivide(box: BoxMesh) -> void:
	box.subdivide_width = maxi(0, ceili(box.size.x / 4.0) - 1)
	box.subdivide_depth = maxi(0, ceili(box.size.z / 4.0) - 1)


## Flat visual-only slab (no collision, so it never snags the player).
func _add_flat(size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	_subdivide(box)
	box.material = _psx_material(color)
	mesh.mesh = box
	mesh.position = pos
	add_child(mesh)


## Cover along the north street, where the combat test happens: parked
## cars between you and the gangsters. (The placeholder crates and concrete
## barriers from the combat prototype are gone.)
func _add_cover() -> void:
	_add_car(Vector3(-2.2, 0, -6.0), 0.0, Color(0.36, 0.14, 0.11))
	_add_car(Vector3(2.4, 0, -17.0), 0.15, Color(0.16, 0.21, 0.25))
	_add_car(Vector3(-2.0, 0, -29.0), -0.1, Color(0.25, 0.25, 0.19))
	# parked along the kerbs away from the fight
	_add_car(Vector3(2.9, 0, 16.0), PI, Color(0.3, 0.29, 0.26))
	_add_car(Vector3(-2.9, 0, 27.0), 0.0, Color(0.2, 0.24, 0.2))
	_add_car(Vector3(18.0, 0, 2.9), PI / 2, Color(0.4, 0.33, 0.2))
	_add_car(Vector3(-20.0, 0, -2.9), -PI / 2, Color(0.14, 0.15, 0.18))


func _add_car(pos: Vector3, yaw: float, color: Color) -> void:
	EnvProps.car(self, pos, yaw, color)


func _add_player() -> void:
	_player = CharacterBody3D.new()
	_player.set_script(PlayerScript)
	# you start (and wake up after dying) in your apartment, facing the window
	_player.position = _home.spawn_point()
	add_child(_player)
	_player.teleport(_home.spawn_point(), _home.spawn_yaw())
	_player.died.connect(func(): _respawn_left = RESPAWN_DELAY)


## The deli clerk, behind the counter inside the corner deli, and the
## contractor out on the sidewalk.
func _add_shops() -> void:
	var shop := DeliShop.new()
	shop.player = _player
	add_child(shop)
	# The contractor and his daily jobs, on the corner just east of spawn.
	var jobs := DailyJobs.new()
	jobs.player = _player
	add_child(jobs)
	var contractor := Contractor.new()
	contractor.player = _player
	contractor.jobs = jobs
	contractor.position = CONTRACTOR_SPOT
	contractor.rotation.y = PI / 2     # facing the north-south street
	add_child(contractor)


func _add_enemies() -> void:
	# [position, facing yaw, gun]
	var gangsters := [
		[Vector3(1.0, 0.1, -27.0), 0.0, "pistol"],
		[Vector3(-1.5, 0.1, -40.0), 0.3, "smg"],
		[Vector3(-34.0, 0.1, 1.0), -PI / 2, "sniper"],
	]
	for g in gangsters:
		var e := Gangster.new()
		e.position = g[0]
		e.rotation.y = g[1]
		e.weapon_id = g[2]
		e.player = _player
		add_child(e)
		e.killed.connect(_on_enemy_killed)
	var w := Yurei.new()
	w.position = Vector3(34.0, 0.3, -3.0)
	w.player = _player
	add_child(w)
	w.killed.connect(_on_enemy_killed)


func _add_pickups() -> void:
	for p in [[Vector3(-2.5, 0, 3.0), "ammo"], [Vector3(-3.0, 0, -14.0), "ammo"]]:
		var pickup := Area3D.new()
		pickup.set_script(PickupScript)
		pickup.set("kind", p[1])
		pickup.position = p[0]
		add_child(pickup)


func _add_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_script(HudScript)
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hud)
	_hud.setup(_player)
	_wheel = WeaponWheel.new()
	var wheel := _wheel
	wheel.player = _player
	layer.add_child(wheel)

	var pause_layer := CanvasLayer.new()
	pause_layer.layer = 10
	add_child(pause_layer)
	_pause = Control.new()
	_pause.set_script(PauseScript)
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(_pause)
	_pause.player = _player
	_pause.started.connect(func(): _hud.show_start = false)

	# Phones and tablets: on-screen stick and buttons, between HUD and pause.
	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 5
	add_child(touch_layer)
	var touch := TouchControls.new()
	touch.player = _player
	touch.pause_menu = _pause
	touch.wheel = _wheel
	touch_layer.add_child(touch)

	# The minimap sits with the HUD; the full map (M) goes over the touch
	# buttons but under the pause menu.
	var mini := Minimap.new()
	mini.player = _player
	mini.hud = _hud
	layer.add_child(mini)
	var map_layer := CanvasLayer.new()
	map_layer.layer = 8
	add_child(map_layer)
	var map := MapScreen.new()
	map.player = _player
	map.pause_menu = _pause
	map_layer.add_child(map)


## Downtown's places on the city map (the harbor adds its own).
func _add_map_spots() -> void:
	CityMap.add_spot("home", _home.global_position)
	var deli := get_tree().get_first_node_in_group("deli_clerk_spot") as Node3D
	if deli:
		CityMap.add_spot("deli", deli.global_position)
	var store := get_tree().get_first_node_in_group("clothes_store") as ClothesStore
	if store:
		CityMap.add_spot("clothes", store.door())
	var contractor := get_tree().get_first_node_in_group("contractor") as Node3D
	if contractor:
		CityMap.add_spot("jobs", contractor.global_position)
	CityMap.add_label("DOWNTOWN", Vector3(52, 0, -52))


func _on_enemy_killed(enemy: Node) -> void:
	_hud.enemy_killed(enemy)
	Stats.count("kills")
	if enemy is Yurei:
		Stats.gain("wits", Stats.GAIN.spirit)
