extends SceneTree
## Never-stuck checks, run headless in the real game:
##   godot --headless -s tools/tests/stuck_test.gd
## 1. embed: drop the player half inside furniture -> freed onto open floor
## 2. boxed: wall him into a pocket and hold W -> freed
## 3. snap: a scripted action can't snap him into a stool any more
## 4. scan: every hideout floor, sampled on a 0.3 m grid: any spot where the
##    body fits but no direction leads out is a trap (listed with coordinates)
## Exit code 1 if any check fails, so it can run in CI.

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
	var hideouts := get_nodes_in_group("hideouts")
	var bar: Hideout = null
	for h in hideouts:
		if h.hideout_id == "bar_gaivota":
			bar = h
	player.teleport(bar.to_global(Vector3(-6.0, 0.1, 9.5)), 0.0)
	await _wait(2.0)
	for h in hideouts:
		for g in h.guards + h.dogs:
			g.process_mode = Node.PROCESS_MODE_DISABLED
	var only := OS.get_environment("ONLY")
	if only in ["", "embed"]:
		await _embed(bar)
	if only in ["", "boxed"]:
		await _boxed(bar)
	if only in ["", "snap"]:
		_snap(bar)
	if only == "probe":
		await _probe(hideouts)
	if only in ["", "scan"]:
		for h in hideouts:
			await _scan(h)
	print("STUCK TEST ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(1 if fails else 0)


func _wait(secs: float) -> void:
	for i in int(secs * 60):
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("  ", "ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1


## Bar Gaivota plan px,py -> world (plan -> local is (px-8, h, py-5.5)).
func _bar(h: Hideout, px: float, py: float) -> Vector3:
	return h.to_global(Vector3(px - 8.0, BarGaivotaSpots.FLOOR + 0.02, py - 5.5))


func _embed(bar: Hideout) -> void:
	print("embed")
	for spot in [[9.5, 9.6, "beer crates"], [5.1, 4.8, "pinball"], [6.0, 4.3, "slot machine"], [4.1, 6.4, "table"], [3.9, 4.3, "jukebox"]]:
		var at := _bar(bar, spot[0], spot[1])
		player.teleport(at, 0.0)
		await _wait(0.8)
		var freed: bool = player._fits_at(player.global_position)
		var moved: float = player.global_position.distance_to(at)
		var walks := await _can_walk()
		_check(freed and walks and moved < 2.0, "%s: dropped inside, %s free, walks away %s (net moved him %.2f m)" % [spot[2], "now" if freed else "NOT", walks, moved])


## Holding a direction for a moment gets him somewhere (tries all four).
func _can_walk() -> bool:
	for key in ["move_forward", "move_back", "move_left", "move_right"]:
		var p0 := player.global_position
		Input.action_press(key)
		await _wait(0.6)
		Input.action_release(key)
		await _wait(0.1)
		if Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length() > 0.4:
			return true
	return false


func _boxed(bar: Hideout) -> void:
	print("boxed")
	var at := bar.to_global(Vector3(-6.0, 0.1, 9.5))
	player.teleport(at, 0.0)
	await _wait(0.5)
	Input.action_press("move_right")
	await _wait(0.6)
	Input.action_release("move_right")
	await _wait(0.3)
	var c := player.global_position
	var walls := Node3D.new()
	current_scene.add_child(walls)
	for i in 4:
		var a := TAU * i / 4.0
		var b := StaticBody3D.new()
		b.collision_layer = Layers.WORLD
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.0, 2.4, 0.1)
		cs.shape = box
		b.add_child(cs)
		walls.add_child(b)
		b.global_position = c + Vector3(sin(a), 0, cos(a)) * 0.47 + Vector3(0, 1.2, 0)
		b.rotation.y = a
	var before: int = player.unstuck_count
	Input.action_press("move_forward")
	await _wait(2.0)
	Input.action_release("move_forward")
	var out := Vector2(player.global_position.x - c.x, player.global_position.z - c.z).length()
	_check(player.unstuck_count > before and out > 0.5, "walled in, holding W: freed %s, now %.2f m away" % [player.unstuck_count > before, out])
	walls.queue_free()
	await _wait(0.2)


func _snap(bar: Hideout) -> void:
	print("snap")
	_check(not player._clear_at(_bar(bar, 5.6, 4.8)), "a scripted move won't put him half into the pinball machine")
	_check(player._clear_at(_bar(bar, 2.7, 7.4)), "open floor between the tables is clear")


## Sample every floor of a hideout and look for pockets with no way out.
func _scan(h: Hideout) -> void:
	var box := AABB()
	var first := true
	for c in h._colliders.get_children():
		for cs in c.get_children():
			if cs is CollisionShape3D and (cs as CollisionShape3D).shape is ConcavePolygonShape3D:
				var faces: PackedVector3Array = ((cs as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
				for v in faces:
					var w: Vector3 = (c as Node3D).global_transform * v
					if first:
						box = AABB(w, Vector3.ZERO)
						first = false
					else:
						box = box.expand(w)
	player.set_physics_process(false)
	var space := player.get_world_3d().direct_space_state
	var fits := 0
	var traps: Array = []
	var unreach := 0
	var x := box.position.x + 0.15
	while x < box.end.x:
		var z := box.position.z + 0.15
		while z < box.end.z:
			# every floor under this column, top to bottom
			var from := Vector3(x, box.end.y + 0.5, z)
			var guard := 0
			while guard < 8:
				guard += 1
				var q := PhysicsRayQueryParameters3D.create(from, Vector3(x, box.position.y - 0.5, z), Layers.WORLD)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					break
				var p: Vector3 = hit.position
				if (hit.normal as Vector3).y > 0.7 and player._fits_at(p):
					fits += 1
					player.global_position = p + Vector3(0, 0.02, 0)
					if player._boxed_in() and not _walks_out(p):
						# only where people can walk (on the hideout's navmesh);
						# a "trap" on top of a wardrobe can't be reached anyway
						var on_nav := NavigationServer3D.map_get_closest_point(h.nav_map, p)
						if on_nav.distance_to(p) < 0.35:
							traps.append(h.to_local(p))
						else:
							unreach += 1
				from = p - Vector3(0, 0.05, 0)
			z += 0.3
		x += 0.3
	player.set_physics_process(true)
	var shown := []
	for t in traps.slice(0, 12):
		shown.append("(%.2f,%.2f,%.2f)" % [t.x, t.y, t.z])
	# a new building with a pocket you can't walk out of fails here
	_check(traps.is_empty(), "%s: %d standing spots, %d traps on walkable floor %s (%d more off the navmesh)" % [h.hideout_id, fits, traps.size(), " ".join(shown), unreach])


## ONLY=probe PROBE="hideout_id;x,y,z;x,y,z": what blocks each direction.
func _probe(hideouts: Array) -> void:
	var parts := OS.get_environment("PROBE").split(";")
	var h: Hideout
	for hh in hideouts:
		if hh.hideout_id == parts[0]:
			h = hh
	player.set_physics_process(false)
	for k in range(1, parts.size()):
		var v := parts[k].split(",")
		var p := h.to_global(Vector3(float(v[0]), float(v[1]), float(v[2])))
		var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p - Vector3(0, 1, 0), Layers.WORLD))
		p = hit.position
		player.global_position = p + Vector3(0, 0.02, 0)
		print("spot ", parts[k], " floor y ", h.to_local(p).y, " fits ", player._fits_at(p), " boxed ", player._boxed_in())
		for i in 8:
			var a := TAU * i / 8.0
			var col := KinematicCollision3D.new()
			var step := Vector3(sin(a), 0.0, cos(a)) * 0.3
			var hitm: bool = player.test_move(player.global_transform.translated(Vector3(0, 0.08, 0)), step, col, 0.001)
			if hitm:
				print("   dir ", i, " travel %.2f" % col.get_travel().length(), " at local ", h.to_local(col.get_position()), " normal ", col.get_normal())
			else:
				print("   dir ", i, " free")
	player.set_physics_process(true)


## Really try: push the body from `p` in 8 directions with move_and_slide.
func _walks_out(p: Vector3) -> bool:
	for i in 8:
		var a := TAU * i / 8.0
		player.global_position = p + Vector3(0, 0.02, 0)
		for k in 12:
			player.velocity = Vector3(sin(a), -0.5, cos(a)) * 3.0
			player.move_and_slide()
		if Vector2(player.global_position.x - p.x, player.global_position.z - p.z).length() > 0.2:
			return true
	return false
