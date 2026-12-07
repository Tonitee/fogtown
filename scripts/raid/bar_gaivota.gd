class_name BarGaivota
extends Hideout
## Hideout 1: Bar Gaivota, a harbour bar in the old town with the gang's
## cellar under it (plan raids/hideout1_bar_gaivota_v1.png, model
## tools/env/build_hideout.py, spots in bar_gaivota_spots.gd).
## Front door to local +Z. The bar itself is public; everything behind the
## counter, the back rooms and the cellar are not.
##
## Crew of 10 (guesses): a lookout by the counter, the barman, a soldier
## doing rounds (back corridor, a smoke outside, the cellar), the cook, two
## soldiers and a dealer at cards, the enforcer at the counting room door,
## Tio Gaivota at his desk, and a soldier asleep in the old wine cellar.

const S := BarGaivotaSpots.SPOTS
const F := BarGaivotaSpots.FLOOR
const C := BarGaivotaSpots.CELLAR


func _build_place() -> void:
	hideout_id = "bar_gaivota"
	display_name = "BAR GAIVOTA"
	district = "harbor"
	tier = 1
	area_hint = "in the harbor old town"
	var mat := EnvProps.material("hideout")
	add_solid("hideout_shell", mat)
	add_solid("hideout_props", mat)
	EnvProps.add(self, "hideout", "hideout_decor", Vector3.ZERO, 0.0, mat)
	EnvProps.add(self, "hideout", "hideout_cut", Vector3.ZERO, 0.0, EnvProps.material("hideout", true))
	for n in get_children():
		if n is MeshInstance3D:
			(n as MeshInstance3D).visibility_range_end = 90.0
	# chain-link cage front, the stairs ramp (invisible), the pavement round it
	add_box(Vector3(0.5, (C - 0.3) * 0.5, 0.5), Vector3(3.0, 2.3, 0.08))
	var ramp := StaticBody3D.new()
	ramp.collision_layer = Layers.WORLD
	var rcs := CollisionShape3D.new()
	rcs.shape = EnvProps.mesh("hideout", "hideout_ramp").create_trimesh_shape()
	ramp.add_child(rcs)
	_colliders.add_child(ramp)
	add_box(Vector3(10.5, -0.1, 0.0), Vector3(4.5, 0.2, 13.0))      # street on the south side
	add_box(Vector3(0.0, -0.1, 7.6), Vector3(16.6, 0.2, 3.7))       # pavement and road out front
	add_box(Vector3(0.0, 5.0, 0.0), Vector3(16.4, 3.3, 11.4))      # the upper storey (no way in)

	for d in BarGaivotaSpots.DOORS:
		var door := RaidDoor.new()
		door.setup(d, self)
		add_child(door)

	# lights (eight: the most a mesh takes in the compatibility renderer)
	add_light(Vector3(-5.0, 2.6, 2.4), 1.3, 6.5)            # bar, tables
	add_light(Vector3(0.2, 2.6, 2.6), 1.1, 5.0)             # behind the counter
	add_light(Vector3(5.0, 2.7, 1.6), 1.0, 5.5, Color(0.95, 0.95, 1.0))   # kitchen, back corridor
	add_light(Vector3(6.0, 2.5, -3.3), 0.9, 4.0)            # office
	add_light(Vector3(-3.5, -1.0, -2.7), 1.4, 6.5)          # card table
	add_light(Vector3(-4.7, -0.9, 3.0), 1.0, 4.5)           # counting room
	add_light(Vector3(3.0, -0.8, 2.8), 0.8, 5.0)            # armory, wine cellar
	add_light(Vector3(5.2, -0.8, -2.6), 0.8, 5.0)           # boiler room, corridor
	Footsteps.add_zone(self, Vector3(-4.8, F, 2.25), Vector3(6.4, 1.4, 6.5), "wood")
	Footsteps.add_zone(self, Vector3(0.0, C, 0.0), Vector3(16.0, 1.4, 11.0), "concrete")
	Footsteps.add_zone(self, Vector3(3.0, F, -0.5), Vector3(10.0, 1.4, 10.0), "wood")

	building = [AABB(Vector3(-8.0, -2.8, -5.5), Vector3(16.0, 6.2, 11.0))]
	public = [AABB(Vector3(-8.0, -0.2, -1.5), Vector3(6.35, 3.6, 7.0)),     # the bar, customer side
		AABB(Vector3(-8.0, -0.2, -5.5), Vector3(3.0, 3.6, 4.0))]            # the WC
	reinforce_spot = Vector3(-3.0, 0.05, 8.6)
	reinforce_yaw = PI / 2

	_add_bell(S.bell_ground, 0.0)
	_add_bell(S.bell_cellar, PI)
	front_door = Vector3(-3.4, F, 6.0)
	var fuse := RaidSwitch.new()
	fuse.name = "FuseBox"
	fuse.part = "fuse_box"
	fuse.position = S.fuse_box
	fuse.rotation.y = PI / 2
	fuse.prompt = func(_p): return "E  CUT THE POWER" if power else "E  POWER BACK ON"
	fuse.action = func(p):
		Sfx.play(p, "drop", fuse.global_position, -4.0)
		set_power(not power)
	add_child(fuse)
	var phone := RaidSwitch.new()
	phone.part = "phone_box"
	phone.position = S.phone_box
	phone.rotation.y = PI / 2
	phone.reach = 1.9
	phone.prompt = func(_p): return "" if phone_cut else "E  CUT THE PHONE LINE"
	phone.action = func(p):
		cut_phone()
		Sfx.play(p, "drop", phone.global_position, -6.0)
		p._hud_message("PHONE LINE CUT: NO CALLS FOR HELP")
	add_child(phone)
	var chute := RaidSwitch.new()
	chute.position = S.chute + Vector3(0, 0.4, 0)
	chute.reach = 1.8
	chute.prompt = func(_p): return "E  CLIMB DOWN THE COAL CHUTE"
	chute.action = func(p):
		p.teleport(to_global(S.chute_in), global_rotation.y + PI)
		noise(to_global(S.chute_in), 4.0, p)
	add_child(chute)
	var out := RaidSwitch.new()
	out.position = S.chute_in + Vector3(0.6, 1.0, 0.4)
	out.reach = 1.8
	out.prompt = func(_p): return "E  CLIMB OUT THE CHUTE"
	out.action = func(p): p.teleport(to_global(S.chute + Vector3(1.0, 0, 0)), global_rotation.y - PI / 2)
	add_child(out)

	_place_loot()


## Loot, restocked when the gang retakes the bar (the ledger only once).
func _place_loot() -> void:
	add_loot("store_ammo", "ammo", 0, S.loot_store_ammo)
	add_loot("office_cash", "cash", 150, S.loot_office_cash)
	add_loot("card_cash", "cash", 80, S.loot_card_cash)
	add_loot("card_ammo", "ammo", 0, S.loot_card_ammo)
	add_loot("count_cash_a", "cash", 250, S.loot_count_cash[0])
	add_loot("count_cash_b", "cash", 250, S.loot_count_cash[1])
	add_loot("ledger", "ledger", 0, S.loot_ledger)
	add_loot("count_brick", "brick", 1000, S.loot_count_brick)
	add_loot("armory_ammo_a", "ammo", 0, S.loot_armory_ammo[0])
	add_loot("armory_ammo_b", "ammo", 0, S.loot_armory_ammo[1])
	add_loot("wine_cash", "cash", 60, S.loot_wine_cash)
	_add_guns.call_deferred()


func _add_guns() -> void:
	var ids := ["shotgun", "smg"]
	for i in 2:
		var id: String = ids[i]
		var key := "armory_" + id
		if taken.has(key):
			continue
		var data: Dictionary = Weapons.BY_ID[id]
		var p := WeaponPickup.spawn(self, id, data.mag_size, data.mag_size * 2, to_global(S.loot_armory_guns[i]) + Vector3(0, 0.3, 0))
		p.rotation.y = global_rotation.y + PI / 2
		p.set_meta("hand_pick", true)
		loot_guns.append(p)
		p.tree_exiting.connect(func(): taken[key] = true)


func _add_bell(at: Vector3, yaw: float) -> void:
	var b := Node3D.new()
	b.position = at
	b.rotation.y = yaw
	add_child(b)
	EnvProps.add(b, "hideout", "alarm_bell", Vector3.ZERO, 0.0, EnvProps.material("hideout"))
	# where a guard stands to ring it: on the floor, half a metre out from the wall
	var floor_y := F if at.y > 0.0 else C
	b.set_meta("stand", to_global(Vector3(at.x, floor_y, at.z) + Vector3(sin(yaw), 0, cos(yaw)) * 0.5))
	bells.append(b)


func _spawn_guards() -> void:
	if cleared:
		return
	var g: RaidGuard
	# the lookout, standing at the end of the counter with an eye on the door
	g = _guard("pistol", "post", 1.0)
	g.display_name = "LOOKOUT"
	g.look = "lookout"
	add_guard(g, Vector3(-2.3, F, 4.3), 2.4)
	# the barman, wiping the counter
	g = _guard("", "bar", 1.0, "counter")
	g.display_name = "BARMAN"
	g.look = "barman"
	add_guard(g, S.barman, PI / 2)
	# rounds: back corridor, a smoke in the street, down to the cellar
	g = _guard("smg", "patrol", 0.5)
	g.display_name = "SOLDIER"
	g.look = "soldier"
	g.route = [[Vector3(5.0, F, -0.5), 5.0, "idle", PI / 2],
		[Vector3(10.2, 0.0, 1.0), 20.0, "smoke", -PI / 2],
		[Vector3(5.0, F, -0.6), 3.0, "idle", 0.0],
		[Vector3(4.8, C, -0.6), 6.0, "idle", PI / 2],
		[Vector3(-1.0, C, -3.8), 8.0, "idle", PI / 2]]
	add_guard(g, Vector3(5.0, F, -0.5), PI / 2)
	# the cook at the stove
	g = _guard("", "cook", 1.0, "counter")
	g.display_name = "COOK"
	g.look = "cook"
	add_guard(g, S.cook, -PI / 2)
	# cards: two soldiers and the dealer
	var seats := [[S.cards[0], -PI / 2, "shotgun"], [S.cards[1], PI / 2, "pistol"], [S.cards[2], PI, ""]]
	for s in seats:
		g = _guard(s[2], "cards", 0.5, "sit_cards")
		g.display_name = "DEALER" if s[2] == "" else "SOLDIER"
		g.look = "dealer" if s[2] == "" else ("gunner" if s[2] == "shotgun" else "soldier_b")
		g.seat_offset = Vector3(0, 0, 0.0)
		add_guard(g, s[0], s[1])
	# the enforcer at the counting room door
	g = _guard("shotgun", "post", 0.0)
	g.display_name = "ENFORCER"
	g.look = "enforcer"
	g.max_health = 160.0
	add_guard(g, S.enforcer, 0.0)
	# Tio Gaivota behind his desk
	g = _guard("pistol", "boss", 0.0)
	g.display_name = "TIO GAIVOTA"
	g.max_health = 140.0
	add_guard(g, S.tio + Vector3(0, 0, 0.15), 0.0)
	# asleep on a mattress in the old wine cellar
	g = _guard("pistol", "sleep", 1.0, "sleep")
	g.display_name = "SOLDIER"
	g.look = "brute"
	g.seat_offset = Vector3(0, -0.55, -0.51)     # "sleep" is made for a bed: hips 0.51 back, 0.67 up
	add_guard(g, S.sleeper, PI / 2)


func _guard(gun: String, role: String, surrender: float, clip := "idle") -> RaidGuard:
	var g := RaidGuard.new()
	g.weapon_id = gun if gun != "" else "pistol"
	g.armed = gun != ""
	g.role = role
	g.surrender_chance = surrender
	g.idle_clip = clip
	return g
