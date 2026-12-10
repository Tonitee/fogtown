class_name EdificioAurora
extends Hideout
## Hideout 5: Edifício Aurora, a 60s downtown block the gang turned into its
## headquarters (plan raids/hideout5_edificio_aurora_v1.png, model
## tools/env/build_aurora.py, spots in aurora_spots.gd). Front (Avenida) to
## local +Z, the courtyard behind at -Z.
##
## Ground: betting shop (public by day: a front), stash room, lobby with a
##   gunner in the porter's booth, garage; the courtyard with the dog.
## 1st: crew quarters (three asleep, two eating, one shaving, the TV, the hall).
## 2nd: card den with civilian gamblers, packing room, radio room (lookout).
## 3rd: O Doutor's penthouse: two enforcers at the door, bodyguard, office.
## Roof: the marksman on the front edge, a soldier on a beer break.
## Five ways in: A front door, B the courtyard gate (lockpick, past the dog),
## C the garage shutter (loud), D the plank from the neighbour's roof,
## E the fire escape (push the bin under the ladder, climb in a window).

const S := AuroraSpots.SPOTS
const LV := AuroraSpots.LEVELS
const ROOF := AuroraSpots.ROOF
const LEVEL_BIT := 10              # visual layer 10 + level: each level's lights light only it
const LEVELS := ["g", "1", "2", "3", "r"]

var shutter_up := false
var bin_pushed := false
var _shutter: Node3D
var _shutter_body: StaticBody3D


## The roof: the marksman and the beer break are seen from the street.
func open_air(local: Vector3) -> bool:
	return local.y > ROOF - 1.0


func _build_place() -> void:
	hideout_id = "edificio_aurora"
	display_name = "EDIFICIO AURORA"
	district = "downtown"
	tier = 5
	area_hint = "downtown, a few blocks from the main crossing"
	var mat := EnvProps.material("aurora")
	for i in LEVELS.size():
		var n: String = LEVELS[i]
		for part in ["aurora_shell_", "aurora_props_"]:
			var mi := add_solid(part + n, mat, "aurora")
			_on_level(mi, i)
		var d := EnvProps.add(self, "aurora", "aurora_decor_" + n, Vector3.ZERO, 0.0, mat)
		_on_level(d, i)
	_on_level(add_solid("aurora_shell_x", mat, "aurora"), 5)
	_on_level(EnvProps.add(self, "aurora", "aurora_decor_x", Vector3.ZERO, 0.0, mat), 5)
	var ramps := StaticBody3D.new()
	ramps.collision_layer = Layers.WORLD
	var rcs := CollisionShape3D.new()
	rcs.shape = EnvProps.mesh("aurora", "aurora_ramps").create_trimesh_shape()
	ramps.add_child(rcs)
	_colliders.add_child(ramps)
	_build_shutter(mat)

	for d in AuroraSpots.DOORS:
		var door := RaidDoor.new()
		door.setup(d, self)
		add_child(door)

	# lights: a handful per level, each lighting only its own level's meshes
	var warm := Color(1.0, 0.82, 0.6)
	var cold := Color(0.92, 0.95, 1.0)
	_light(0, Vector3(-7.0, 2.6, -1.5), 1.1, 5.5, warm)        # stash
	_light(0, Vector3(-7.0, 2.7, 5.5), 1.3, 6.0, cold)         # betting shop
	_light(0, Vector3(0.0, 2.4, 3.5), 1.2, 5.5, warm)          # lobby chandelier
	_light(0, Vector3(5.0, 2.6, 1.0), 1.1, 7.0, cold)          # garage
	_light(0, Vector3(-0.7, 2.6, -2.0), 0.7, 4.0, warm)        # stairs
	_light(1, Vector3(-6.0, 5.9, -1.5), 0.9, 5.0, warm)        # dorm A
	_light(1, Vector3(-7.4, 5.9, 4.5), 1.1, 4.5, cold)         # kitchen
	_light(1, Vector3(-3.5, 5.9, 5.5), 0.7, 3.5, cold)         # bath
	_light(1, Vector3(6.0, 5.9, -1.0), 0.8, 5.0, warm)         # dorm B
	_light(1, Vector3(4.0, 5.9, 4.0), 1.0, 5.5, warm)          # lounge
	_light(1, Vector3(0.0, 5.9, 4.5), 0.8, 5.0, warm)          # hall + stairs
	_light(2, Vector3(-8.0, 8.9, 3.2), 1.3, 4.5, warm)         # card den, tables
	_light(2, Vector3(-4.8, 8.9, 5.0), 1.3, 4.5, warm)
	_light(2, Vector3(0.0, 9.2, 4.5), 0.8, 5.0, warm)          # hall + stairs
	_light(2, Vector3(5.0, 9.2, -1.0), 1.2, 6.0, cold)         # packing room
	_light(2, Vector3(4.0, 9.2, 4.0), 0.8, 5.0, warm)          # radio room
	_light(3, Vector3(-8.3, 12.4, -2.5), 0.8, 4.0, warm)       # bedroom
	_light(3, Vector3(-7.0, 12.3, 2.5), 1.1, 5.0, warm)        # lounge
	_light(3, Vector3(-5.0, 12.3, 6.0), 0.9, 4.5, warm)
	_light(3, Vector3(5.4, 12.2, -2.0), 1.0, 4.5, warm)        # office
	_light(3, Vector3(0.0, 12.4, 4.5), 0.8, 5.0, warm)         # landing + stairs
	_light(5, Vector3(-4.0, 2.7, -7.0), 0.7, 7.0, warm)        # courtyard lamp over the stash door
	for i in [1, 2, 3]:
		Footsteps.add_zone(self, Vector3(-6.0, LV[i], -1.0), Vector3(8.0, 1.4, 6.0), "wood" if i != 2 else "tile")
	Footsteps.add_zone(self, Vector3(-6.0, LV[0], 5.0), Vector3(8.0, 1.4, 6.0), "tile")
	Footsteps.add_zone(self, Vector3(0.0, LV[0], 4.0), Vector3(4.0, 1.4, 7.0), "tile")
	Footsteps.add_zone(self, Vector3(0.0, 6.0, 0.0), Vector3(20.0, 14.0, 12.0), "concrete")

	building = [AABB(Vector3(-10.0, -0.2, -4.0), Vector3(20.0, 15.0, 12.0)),     # the building
		AABB(Vector3(-10.0, -0.2, -8.0), Vector3(20.0, 3.5, 4.0)),              # the courtyard
		AABB(Vector3(-15.0, ROOF - 1.5, -4.0), Vector3(5.0, 3.0, 12.0))]        # up on the neighbour's roof
	public = [AABB(Vector3(-10.0, -0.2, 3.6), Vector3(7.8, 3.5, 4.4))]        # betting shop, customer side
	reinforce_spot = Vector3(4.0, 0.05, 11.5)
	reinforce_yaw = PI / 2
	front_door = Vector3(0.0, LV[0], 8.6)

	_add_bell(S.bell_lobby, 0)
	_add_bell(S.bell_den, 2)
	_add_bell(S.bell_radio, 2)
	_add_switches()
	_place_loot()


func _on_level(mi: MeshInstance3D, level: int) -> void:
	mi.layers = 1 << (LEVEL_BIT + level)
	mi.visibility_range_end = 160.0


func _light(level: int, pos: Vector3, energy: float, rng: float, color: Color) -> void:
	var l := add_light(pos, energy, rng, color)
	l.light_cull_mask = (1 << (LEVEL_BIT + level)) | 1


func _build_shutter(mat: Material) -> void:
	_shutter = Node3D.new()
	add_child(_shutter)
	_on_level(EnvProps.add(_shutter, "aurora", "aurora_shutter", Vector3.ZERO, 0.0, mat), 0)
	_shutter_body = StaticBody3D.new()
	_shutter_body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var sh: Array = S.shutter
	box.size = Vector3(sh[1], sh[2], 0.15)
	cs.shape = box
	cs.position = sh[0] + Vector3(0, sh[2] * 0.5, 0.12)
	_shutter_body.add_child(cs)
	_shutter.add_child(_shutter_body)


func _add_switches() -> void:
	var fuse := RaidSwitch.new()
	fuse.name = "FuseBox"
	fuse.part = "fuse_box"
	fuse.position = S.fuse_box[0]
	fuse.rotation.y = S.fuse_box[1] + PI        # mount parts face +Z; spot yaws are facings
	fuse.prompt = func(_p): return "E  CUT THE POWER" if power else "E  POWER BACK ON"
	fuse.action = func(p):
		Sfx.play(p, "drop", fuse.global_position, -4.0)
		set_power(not power)
	add_child(fuse)
	var phone := RaidSwitch.new()
	phone.part = "phone_box"
	phone.position = S.phone_box[0]
	phone.rotation.y = S.phone_box[1] + PI
	phone.reach = 1.9
	phone.prompt = func(_p): return "" if phone_cut else "E  CUT THE PHONE LINE"
	phone.action = func(p):
		cut_phone()
		Sfx.play(p, "drop", phone.global_position, -6.0)
		p._hud_message("PHONE LINE CUT: NO CALLS FOR HELP")
	add_child(phone)
	# C: the garage shutter, from the street (loud)
	var sh := RaidSwitch.new()
	sh.position = (S.shutter[0] as Vector3) + Vector3(0, 1.0, 0.9)
	sh.reach = 2.4
	sh.prompt = func(_p): return "" if shutter_up else "E  FORCE THE SHUTTER UP (LOUD)"
	sh.action = func(p):
		shutter_up = true
		var tw := create_tween()
		tw.tween_property(_shutter, "position:y", 2.75, 2.2)
		Sfx.play(p, "rack", sh.global_position, 4.0, 0.0)
		noise(sh.global_position, 22.0, p, false)
		raise(Alert.SEARCHING)
	add_child(sh)
	# E: the fire escape's drop ladder, pulled up: push the bin under it
	var lad := RaidSwitch.new()
	lad.position = S.fe_ladder + Vector3(0, 1.0, 0)
	lad.reach = 1.8
	lad.prompt = func(_p): return "E  CLIMB THE FIRE ESCAPE" if bin_pushed else "E  PUSH THE BIN UNDER THE LADDER"
	lad.action = func(p):
		if not bin_pushed:
			bin_pushed = true
			noise(lad.global_position, 5.0, p)
			Sfx.play(p, "drop", lad.global_position, -6.0)
			return
		p.teleport(to_global(S.fe_1), global_rotation.y + PI)
	add_child(lad)
	var down := RaidSwitch.new()
	down.position = S.fe_1 + Vector3(1.2, 1.0, -0.3)
	down.reach = 1.6
	down.prompt = func(_p): return "E  CLIMB DOWN" if bin_pushed else ""
	down.action = func(p): p.teleport(to_global(S.fe_ladder + Vector3(0, 0, -0.6)), global_rotation.y)
	add_child(down)
	# windows off the fire escape: dorm B, the packing room (the office's is barred)
	for i in [1, 2]:
		var key := str(i)
		var w_out := RaidSwitch.new()
		w_out.position = S["fe_win_" + key] + Vector3(0, 1.1, 0)
		w_out.reach = 1.5
		w_out.prompt = func(_p): return "E  CLIMB IN THE WINDOW"
		w_out.action = func(p):
			p.teleport(to_global(S["fe_in_" + key]), global_rotation.y + PI)
			noise(to_global(S["fe_in_" + key]), 3.5, p)
		add_child(w_out)
		var w_in := RaidSwitch.new()
		w_in.position = S["fe_in_" + key] + Vector3(0, 1.1, -0.3)
		w_in.reach = 1.5
		w_in.prompt = func(_p): return "E  CLIMB OUT THE WINDOW"
		w_in.action = func(p): p.teleport(to_global(S["fe_win_" + key] + Vector3(0, 0, -0.3)), global_rotation.y)
		add_child(w_in)
	# D: up the ladder on the neighbour's back wall, then the plank
	var nb := RaidSwitch.new()
	nb.position = S.nb_ladder + Vector3(0, 1.0, 0)
	nb.reach = 1.6
	nb.prompt = func(_p): return "E  CLIMB THE LADDER"
	nb.action = func(p): p.teleport(to_global(S.nb_roof), global_rotation.y + PI)
	add_child(nb)
	var nb_down := RaidSwitch.new()
	nb_down.position = S.nb_roof + Vector3(0, 1.0, -0.6)
	nb_down.reach = 1.6
	nb_down.prompt = func(_p): return "E  CLIMB DOWN THE LADDER"
	nb_down.action = func(p): p.teleport(to_global(S.nb_ladder), global_rotation.y)
	add_child(nb_down)


## Loot, restocked when the gang retakes the building (evidence only once).
func _place_loot() -> void:
	add_loot("stash_ammo", "ammo", 0, S.loot_stash_ammo)
	add_loot("stash_cash", "cash", 120, S.loot_stash_cash)
	add_loot("dormA_cash", "cash", 60, S.loot_dormA_cash)
	add_loot("dormA_ammo", "ammo", 0, S.loot_dormA_ammo)
	add_loot("barstore_ammo", "ammo", 0, S.loot_barstore_ammo)
	add_loot("den_cash_a", "cash", 200, S.loot_den_cash_a)
	add_loot("den_cash_b", "cash", 180, S.loot_den_cash_b)
	add_loot("packing_cash", "cash", 300, S.loot_packing_cash)
	add_loot("radio_notes", "ledger", 0, S.loot_radio_notes, "POLICE CODES NOTEBOOK")
	add_loot("lounge_cash", "cash", 250, S.loot_lounge_cash)
	add_loot("safe_brick", "brick", 1500, S.loot_safe_brick)
	add_loot("ledger", "ledger", 0, S.loot_ledger, "LEDGER AND PHOTOS OF YOU")
	_add_guns.call_deferred()


func _add_guns() -> void:
	for g in [["garage_gun", "shotgun", S.loot_garage_gun, PI / 2], ["dormB_gun", "smg", S.loot_dormB_gun, 0.0],
			["bed_gun", "pistol", S.loot_bed_gun, 0.3], ["gunsafe", "sniper", S.loot_gunsafe, PI / 2]]:
		var key: String = g[0]
		if taken.has(key):
			continue
		var data: Dictionary = Weapons.BY_ID[g[1]]
		var p := WeaponPickup.spawn(self, g[1], data.mag_size, data.mag_size * 2, to_global(g[2]) + Vector3(0, 0.3, 0))
		p.rotation.y = global_rotation.y + float(g[3])
		p.set_meta("hand_pick", true)
		loot_guns.append(p)
		p.tree_exiting.connect(func(): taken[key] = true)


func _add_bell(at: Array, level: int) -> void:
	var b := Node3D.new()
	b.position = at[0]
	b.rotation.y = at[1] + PI
	add_child(b)
	EnvProps.add(b, "hideout", "alarm_bell", Vector3.ZERO, 0.0, EnvProps.material("hideout"))
	var yaw: float = at[1]
	var p: Vector3 = at[0]
	# a guard rings it standing on the floor, half a metre out from the wall
	b.set_meta("stand", to_global(Vector3(p.x, LV[level], p.z) + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.5))
	bells.append(b)


# =================================================================== the crew
func _spawn_guards() -> void:
	if cleared:
		return
	var g: RaidGuard
	# ---- ground: the gunner in the porter's booth, the stash soldier, the mechanic, the handler
	g = _guard("smg", "post", 0.3, "gunner", "GUNNER")
	add_guard(g, S.porter[0], S.porter[1])
	g = _guard("pistol", "patrol", 0.5, "soldier", "SOLDIER")
	var stash: Array = S.stash_route
	g.route = [[stash[0], 6.0, "idle", PI], [stash[1], 12.0, "smoke", PI], [stash[2], 3.0, "idle", 0.0],
		[stash[3], 4.0, "idle", -PI / 2], [stash[4], 8.0, "counter", 0.0]]
	add_guard(g, stash[0], PI)
	g = _guard("pistol", "post", 0.6, "soldier_b", "MECHANIC")
	add_guard(g, S.mechanic[0], S.mechanic[1])
	var h := _guard("pistol", "patrol", 0.5, "handler", "DOG HANDLER")
	h.route = S.dog_route
	add_guard(h, S.handler[0], S.handler[1])
	add_dog(S.handler[0] + Vector3(0.0, 0.0, 0.8), S.handler[1], h)
	# the betting shop: the clerk behind the grille, two punters watching the draw
	g = _guard("", "bar", 1.0, "accountant", "CLERK", "counter")
	add_guard(g, S.clerk[0], S.clerk[1])
	var punters: Array = S.punters
	for i in punters.size():
		g = _guard("", "cards", 1.0, "punter" if i == 0 else "punter_b", "PUNTER", "sit_cards")
		g.civilian = true
		add_guard(g, punters[i][0], punters[i][1])
	# ---- 1st floor: three asleep, two eating, one shaving, one on the sofa, one in the hall
	for k in ["sleepA", "sleepA2", "sleepB"]:
		g = _guard("pistol", "sleep", 1.0, "brute" if k == "sleepB" else "soldier", "SOLDIER", "sleep")
		g.seat_offset = Vector3(0, -0.55 + 0.42, -0.51)
		add_guard(g, S[k][0], S[k][1])
	var eaters: Array = S.eaters
	for i in eaters.size():
		g = _guard("pistol", "cards", 0.5, "soldier_b" if i == 0 else "soldier", "SOLDIER", "sit_cards")
		add_guard(g, eaters[i][0], eaters[i][1])
	g = _guard("pistol", "post", 0.7, "soldier_b", "SOLDIER")
	add_guard(g, S.shaver[0], S.shaver[1])
	g = _guard("pistol", "cards", 0.5, "brute", "SOLDIER", "sit_cards")
	add_guard(g, S.sofa[0], S.sofa[1])
	g = _guard("smg", "patrol", 0.4, "soldier", "SOLDIER")
	g.route = S.hall1_route
	add_guard(g, S.hall1_route[0][0], S.hall1_route[0][3])
	# ---- 2nd floor: the card den (two soldiers, the dealer, two civilian gamblers)
	var seats: Array = S.den_seats
	var den := [["pistol", "soldier", "SOLDIER", false], ["pistol", "soldier_b", "SOLDIER", false],
		["", "dealer", "DEALER", false], ["", "gambler", "GAMBLER", true], ["", "gambler_b", "GAMBLER", true]]
	for i in den.size():
		var d: Array = den[i]
		g = _guard(d[0], "cards", 0.5 if d[0] != "" else 1.0, d[1], d[2], "sit_cards")
		g.civilian = d[3]
		add_guard(g, seats[i][0], seats[i][1])
	g = _guard("smg", "post", 0.3, "gunner", "GUNNER")
	add_guard(g, S.stair_guard[0], S.stair_guard[1])
	for p in S.packers:
		g = _guard("", "bar", 1.0, "packer", "PACKER", "counter")
		add_guard(g, p[0], p[1])
	g = _guard("pistol", "post", 0.5, "soldier", "SOLDIER")
	add_guard(g, S.packing_guard[0], S.packing_guard[1])
	g = _guard("pistol", "post", 0.6, "lookout", "LOOKOUT")
	add_guard(g, S.lookout[0], S.lookout[1])
	# ---- 3rd floor: O Doutor, two enforcers at the door, the bodyguard, the terrace
	g = _guard("pistol", "boss", 0.0, "", "O DOUTOR")
	g.max_health = 150.0
	add_guard(g, S.doutor[0], S.doutor[1])
	for dg in S.door_guards:
		g = _guard("shotgun", "post", 0.0, "enforcer", "ENFORCER")
		g.max_health = 160.0
		add_guard(g, dg[0], dg[1])
	g = _guard("pistol", "post", 0.3, "gunner", "BODYGUARD")
	g.max_health = 130.0
	add_guard(g, S.bodyguard[0], S.bodyguard[1])
	g = _guard("pistol", "post", 0.6, "soldier_b", "SOLDIER", "smoke")
	add_guard(g, S.terrace_guard[0], S.terrace_guard[1])
	# ---- roof: the marksman walking the front edge, a soldier on a beer break
	g = _guard("sniper", "patrol", 0.2, "marksman", "MARKSMAN")
	g.route = S.marksman_route
	add_guard(g, S.marksman[0], S.marksman[1])
	g = _guard("pistol", "cards", 0.7, "soldier", "SOLDIER", "sit_cards")
	add_guard(g, S.beer_break[0], S.beer_break[1])


func _guard(gun: String, role: String, surrender: float, look: String, title: String, clip := "idle") -> RaidGuard:
	var g := RaidGuard.new()
	g.weapon_id = gun if gun != "" else "pistol"
	g.armed = gun != ""
	g.role = role
	g.surrender_chance = surrender
	g.idle_clip = clip
	g.look = look
	g.display_name = title
	return g
