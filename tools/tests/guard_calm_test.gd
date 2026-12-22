extends SceneTree
## Calm hideout guards think every 3rd tick (RaidGuard.CALM_STEP); this checks
## that they still behave the same. Run headless in the real game:
##   godot --headless -s tools/tests/guard_calm_test.gd
## 1. sight: ticks from stepping in front of a standing guard to "curious"
## 2. noise and a bullet put him back on every tick at once
## 3. patrols keep walking (metres covered in 15 s)
## 4. a door a guard opened shuts again
## Prints CALM lines; exit code 1 if a check fails.

var player: CharacterBody3D
var fails := 0


func _init() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	current_scene = main
	WorldClock.minutes = 13.0 * 60.0
	for i in 10:
		await process_frame
	player = get_first_node_in_group("player")
	var h: Hideout = null
	for x in get_nodes_in_group("hideouts"):
		if x is EdificioAurora:
			h = x
	var away := h.to_global(Vector3(0, 0.1, -14.0))
	player.teleport(away, 0.0)
	await _ticks(120)
	var guards: Array = h.guards.filter(func(g): return is_instance_valid(g) and g.is_physics_processing())
	print("CALM guards awake: %d of %d, alert %d" % [guards.size(), h.guards.size(), h.alert])
	_check(guards.size() > 0, "guards run near the building")

	# 3) patrols
	var patrols: Array = guards.filter(func(g): return g.role == "patrol")
	var last := patrols.map(func(g): return g.global_position)
	var gone := 0.0
	for i in 90:
		await _ticks(10)
		for j in patrols.size():
			gone += last[j].distance_to(patrols[j].global_position)
			last[j] = patrols[j].global_position
	print("CALM %d patrols walked %.1f m in 15 s" % [patrols.size(), gone])
	_check(gone > 1.0, "patrols walk")

	# 1) sight
	var seen := []
	for g in guards:
		if not (g.role in ["post", "boss"]) or g._posed or g.mode != RaidGuard.Mode.ROUTINE:
			continue
		var fwd: Vector3 = -g._body.root.global_basis.z
		player.teleport(g.global_position + fwd * 3.0, 0.0)
		await physics_frame
		if not g._looks_at_player() or g._sight_rate() <= 0.0:
			player.teleport(away, 0.0)
			continue
		var n := 0
		while g.mode == RaidGuard.Mode.ROUTINE and n < 400:
			await physics_frame
			n += 1
		if n < 400:
			seen.append(n)
		player.teleport(away, 0.0)
		for o in guards:                     # forget it all, stay calm
			o.suspicion = 0.0
			o._sees_player = false
			o.mode = RaidGuard.Mode.ROUTINE
		await _ticks(30)
	seen.sort()
	print("CALM ticks to curious at 3 m: %s" % [seen])
	_check(seen.size() > 0, "someone notices the player")

	# 2) noise, then a bullet
	var g: Enemy = guards.filter(func(x): return x.role == "post" and not x._posed and x.armed)[0]
	g.distracted(g.global_position + Vector3(2, 0, 0))
	await _ticks(2)                       # the first one catches up the ticks he skipped
	var every := true
	for i in 6:
		var t0: float = g._look_t
		await physics_frame
		every = every and absf(t0 - g._look_t - 1.0 / 60.0) < 0.001
	_check(every, "a guard who heard something runs every tick")
	g.apply_damage(5.0, {"position": g.global_position + Vector3(0, 1, 0), "direction": Vector3.FORWARD})
	await _ticks(2)
	_check(g.mode == RaidGuard.Mode.COMBAT, "a hurt guard fights at once")

	# 4) doors
	var door: Node = get_nodes_in_group("raid_doors").filter(func(d): return not d.is_open and not d._someone_in_doorway())[0]
	for x in h.guards:
		x.process_mode = Node.PROCESS_MODE_DISABLED
	door.guard_pass()
	var opened: bool = door.is_open
	await _ticks(180)
	_check(opened and not door.is_open, "a door a guard opened shuts behind him")
	print("CALM %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)


func _check(ok: bool, what: String) -> void:
	print("CALM %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
