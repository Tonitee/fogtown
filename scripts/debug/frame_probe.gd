class_name FrameProbe
extends Node
## Where each frame's milliseconds go, measured in the real game on the real
## machine: desktop (`godot --path . -- --probe`) or browser (`index.html?probe`).
##
## Each frame is split by engine signals into physics (all ticks of that
## frame), scripts (_process) and render (CPU side: culling + GL calls), so it
## works under the browser's vsync too (there fps is capped; the work isn't).
## Runs: 1) busy spot, 10 s of hitches (>33 ms) with what was spawned that
## frame; 2) per-script cost by switching every node of one script off in turn;
## 3) a short tour of the city. Prints "PROBE ..." lines; in the browser also
## puts the report in window.fogProbe and on screen.

const HITCH_MS := 33.0
const SPOT := Vector3(34, 0.2, 42)   # downtown, the heaviest spot in the first desktop probe

var _t_phys := -1
var _t_proc := -1
var _t_pre := -1
var _t_last_end := 0
var _rows: Array = []          # [work, phys, proc, render, interval]
var _added: Dictionary = {}
var _lines: PackedStringArray = []
var _label: Label


static func wanted() -> bool:
	return _mode() != ""


## "" (off), "probe" (full report) or "walk" (only the walk: ?probe=walk, -- --probe=walk).
static func _mode() -> String:
	var q := ""
	if OS.has_feature("web"):
		var v: Variant = JavaScriptBridge.eval("window.location.search", true)
		q = v if v is String else ""
	else:
		q = " ".join(OS.get_cmdline_user_args())
	Graphics.probe_no_shadows = q.contains("noshadow")
	if q.contains("probe=walk"):
		return "walk"
	if q.contains("probe=split"):
		return "split"
	if q.contains("probe=stand"):
		return "stand"
	return "probe" if q.contains("probe") else ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.has_feature("web"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var layer := CanvasLayer.new()
	layer.layer = 200
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 6)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 2)
	layer.add_child(_label)
	get_tree().physics_frame.connect(func() -> void:
		if _t_phys < 0:
			_t_phys = Time.get_ticks_usec())
	get_tree().process_frame.connect(func() -> void:
		_t_proc = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void:
		_t_pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	get_tree().node_added.connect(func(n: Node) -> void:
		var s: Script = n.get_script()
		var key: String = s.resource_path.get_file().get_basename() if s else n.get_class()
		_added[key] = _added.get(key, 0) + 1)
	_run.call_deferred()


func _on_post_draw() -> void:
	var now := Time.get_ticks_usec()
	if _t_proc > 0 and _t_pre > 0:
		var start := _t_phys if _t_phys > 0 and _t_phys < _t_proc else _t_proc
		var phys := (_t_proc - start) / 1000.0
		var proc := (_t_pre - _t_proc) / 1000.0
		var rend := (now - _t_pre) / 1000.0
		var cam := 0
		var shad := 0
		if GameView.vp:
			cam = GameView.vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			shad = GameView.vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		_rows.append([phys + proc + rend, phys, proc, rend, (now - _t_last_end) / 1000.0, _added.duplicate(), cam, shad])
	_added.clear()
	_t_phys = -1
	_t_last_end = now


func _run() -> void:
	_say("PROBE %s | %s | %s" % [OS.get_name(), RenderingServer.get_video_adapter_name(), Engine.get_version_info().string])
	while ShaderWarmup.running:
		await get_tree().process_frame
	_say("PROBE sun shadows: %s" % Graphics.shadows())
	_say("PROBE shader warm-up: %d material kinds, %d ms" % [ShaderWarmup.last_kinds, ShaderWarmup.last_ms])
	if not _rows.is_empty():
		var r0: Array = _rows[0]
		_say("PROBE first frame (behind loading) %.0f ms = phys %.0f + scripts %.0f + render %.0f" % [r0[0], r0[1], r0[2], r0[3]])
	await _wait(3.0)
	var player: Node3D = get_tree().get_first_node_in_group("player")
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and "show_start" in hud:
		hud.show_start = false        # measure the in-play HUD, not the title screen
	if _mode() == "stand":
		await _stand(player)
		return
	if _mode() == "split":
		await _split(player)
		_say("PROBE done")
		if not OS.has_feature("web"):
			get_tree().quit()
		return
	if _mode() == "walk":
		await _walk(player)
		_say("PROBE done")
		if not OS.has_feature("web"):
			get_tree().quit()
		return
	WorldClock.minutes = 13.0 * 60.0
	_rows.clear()
	player.teleport(SPOT, 0.0)

	# 1) hitches (from the moment of arrival)
	await _wait(12.0)
	var hitches := 0
	for r in _rows:
		if r[0] > HITCH_MS or r[4] > HITCH_MS * 1.5:
			hitches += 1
			if hitches <= 12:
				_say("PROBE hitch work %.0f ms (phys %.0f proc %.0f render %.0f) spawned %s" % [r[0], r[1], r[2], r[3], r[5]])
	_say("PROBE hitches in 10 s: %d" % hitches)
	_say(_summary("busy spot", _rows))

	# 2) per-script cost
	var by_script := {}
	_collect(get_tree().root, by_script)
	by_script.erase("main")             # parent of everything
	await _wait(3.0)
	var res := []
	for key in by_script:
		var base := await _mean_work(1.0)
		var nodes: Array = (by_script[key] as Array).filter(func(nd) -> bool: return is_instance_valid(nd))
		var modes := []
		for nd in nodes:
			modes.append(nd.process_mode)
			nd.process_mode = Node.PROCESS_MODE_DISABLED
		var t := await _mean_work(1.5)
		for j in nodes.size():
			if is_instance_valid(nodes[j]):
				nodes[j].process_mode = modes[j]
		res.append([base - t, key, nodes.size()])
	res.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r in res.slice(0, 15):
		_say("PROBE cost %6.2f ms  %s x%d" % [r[0], r[1], r[2]])

	# 3) tour
	var lamps: Array = get_tree().get_nodes_in_group("street_lamp")
	lamps.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.x + a.global_position.z * 0.37 < b.global_position.x + b.global_position.z * 0.37)
	var all: Array = []
	for i in 6:
		var l: Node3D = lamps[int(i / 6.0 * lamps.size())]
		player.teleport(l.global_position + Vector3(1.2, 0.2, 1.2), 0.0)
		await _wait(1.0)
		_rows.clear()
		await _wait(3.0)
		all.append_array(_rows)
		_say(_summary("spot %d" % i, _rows))
	_say(_summary("TOUR", all))
	await _walk(player)
	_say("PROBE done")
	if not OS.has_feature("web"):
		get_tree().quit()


## Walks (6 m/s, like jogging) from lamp to nearest lamp across the city for
## WALK_SECS, as a player would see it, and logs every hitch on the way.
const WALK_SECS := 75.0
const WALK_SPEED := 6.0

func _walk(player: Node3D) -> void:
	var lamps: Array = get_tree().get_nodes_in_group("street_lamp")
	var route: Array[Vector3] = [SPOT]
	var left := lamps.map(func(l: Node3D) -> Vector3: return l.global_position + Vector3(1.2, 0.0, 1.2))
	while route.size() < 80 and not left.is_empty():
		var last: Vector3 = route[-1]
		var bi := 0
		for i in left.size():
			if last.distance_squared_to(left[i]) < last.distance_squared_to(left[bi]):
				bi = i
		route.append(left[bi])
		left.remove_at(bi)
	WorldClock.minutes = 13.0 * 60.0
	_rows.clear()
	var seg := 0
	var at: Vector3 = route[0]
	var t0 := Time.get_ticks_msec()
	var hitches := 0
	var seen := 0
	while Time.get_ticks_msec() - t0 < WALK_SECS * 1000.0 and seg < route.size() - 1:
		await get_tree().process_frame
		var step := WALK_SPEED * minf(get_process_delta_time(), 0.1)
		while step > 0.0 and seg < route.size() - 1:
			var to: Vector3 = route[seg + 1]
			var d := Vector2(at.x, at.z).distance_to(Vector2(to.x, to.z))
			if d <= step:
				step -= d
				at = to
				seg += 1
			else:
				var dir := Vector2(to.x - at.x, to.z - at.z).normalized()
				at += Vector3(dir.x, 0, dir.y) * step
				step = 0.0
		var nxt: Vector3 = route[mini(seg + 1, route.size() - 1)]
		player.teleport(at + Vector3(0, 0.2, 0), atan2(at.x - nxt.x, at.z - nxt.z))
		for i in range(seen, _rows.size()):
			var r: Array = _rows[i]
			if r[0] > 50.0 or r[4] > 80.0:
				hitches += 1
				if hitches <= 25:
					_say("PROBE walk hitch %3.0f ms (phys %.0f scripts %.0f render %.0f, draws %d) at (%.0f, %.0f) %.0fs spawned %s" % [
						maxf(r[0], r[4]), r[1], r[2], r[3], r[6], at.x, at.z, (Time.get_ticks_msec() - t0) / 1000.0, r[5]])
		seen = _rows.size()
	_say("PROBE walk hitches (>50 ms): %d in %.0f s" % [hitches, (Time.get_ticks_msec() - t0) / 1000.0])
	_say(_summary("WALK", _rows))


## What each kind of thing costs where it stands (?probe=split): at a few
## spots, hides one kind at a time (render, draw calls) or stops it (physics +
## scripts) and prints the difference.
const SPLIT_SPOTS := [Vector3(34, 0.2, 42), Vector3(86, 0.2, 28), Vector3(58, 0.2, 48), Vector3(-17, 0.2, -101)]

func _split(player: Node3D) -> void:
	WorldClock.minutes = 13.0 * 60.0
	var tree := get_tree()
	var kinds := {
		"people (bodies)": func() -> Array: return tree.current_scene.find_children("*", "Skeleton3D", true, false).filter(func(n): return not player.is_ancestor_of(n)),
		"cars": func() -> Array: return tree.get_nodes_in_group("cars"),
		"bikes": func() -> Array: return tree.get_nodes_in_group("bikes"),
		"omni lights": func() -> Array: return tree.current_scene.find_children("*", "OmniLight3D", true, false),
		"spot lights": func() -> Array: return tree.current_scene.find_children("*", "SpotLight3D", true, false),
		"merged scenery": func() -> Array: return tree.current_scene.find_children("StaticBatch", "", true, false),
		"guns on ground": func() -> Array: return tree.current_scene.find_children("*", "WeaponPickup", true, false) if false else tree.get_nodes_in_group("interactables").filter(func(n): return n is WeaponPickup),
	}
	var procs := {
		"cars (all)": func() -> Array: return tree.get_nodes_in_group("cars"),
		"enemies + guards": func() -> Array: return tree.get_nodes_in_group("enemies"),
		"neighbours": func() -> Array: return tree.get_nodes_in_group("neighbours"),
		"bikes": func() -> Array: return tree.get_nodes_in_group("bikes"),
	}
	# the fixed part of render: the whole 3D picture, then the 2D on top
	player.teleport(SPLIT_SPOTS[3], 0.0)
	await _wait(3.0)
	var b0 := await _mean_rows(1.5)
	GameView.hold()
	var no3d := await _mean_rows(1.5)
	GameView.release()
	var layers := tree.root.find_children("*", "CanvasLayer", true, false).filter(func(l): return not is_ancestor_of(l) and l.layer != -100)
	for l in layers:
		l.visible = false
	var no2d := await _mean_rows(1.5)
	GameView.hold()
	var none := await _mean_rows(1.5)
	GameView.release()
	for l in layers:
		l.visible = true
	_say("PROBE fixed render: all %.1f ms | no 3D %.1f | no 2D UI (%d layers) %.1f | neither %.1f" % [b0[3], no3d[3], layers.size(), no2d[3], none[3]])
	for l in layers:
		l.visible = false
		var r := await _mean_rows(1.0)
		l.visible = true
		var r2 := await _mean_rows(1.0)
		var names := []
		for c in l.get_children():
			var sc: Script = c.get_script()
			names.append(sc.resource_path.get_file().get_basename() if sc else c.get_class())
		_say("PROBE    UI layer %d %s: render -%.1f ms" % [l.layer, names, r2[3] - r[3]])
		if r2[3] - r[3] > 0.8:
			for c in l.get_children():
				if not c is CanvasItem or not c.visible:
					continue
				for sub in [c] + c.get_children().filter(func(x): return x is CanvasItem and x.visible):
					sub.visible = false
					var a := await _mean_rows(1.0)
					sub.visible = true
					var b := await _mean_rows(1.0)
					var sc: Script = sub.get_script()
					_say("PROBE       %s %s: -%.1f ms" % [sub.name, sc.resource_path.get_file() if sc else sub.get_class(), b[3] - a[3]])
	var canvas := 0
	for c in tree.root.find_children("*", "CanvasItem", true, false):
		if (c as CanvasItem).is_visible_in_tree():
			canvas += 1
	_say("PROBE visible canvas items: %d, window %s, game view %s" % [canvas, DisplayServer.window_get_size(), GameView.vp.size])
	for sp in SPLIT_SPOTS:
		player.teleport(sp, 0.0)
		await _wait(3.0)
		var base := await _mean_rows(1.5)
		_say("PROBE split (%.0f, %.0f): work %.1f = phys %.1f + scripts %.1f + render %.1f, draws %.0f" % [sp.x, sp.z, base[0], base[1], base[2], base[3], base[6]])
		for k in kinds:
			var nodes: Array = (kinds[k] as Callable).call()
			var was := []
			for n in nodes:
				was.append(n.visible)
				n.visible = false
			var r := await _mean_rows(1.0)
			for j in nodes.size():
				if is_instance_valid(nodes[j]):
					nodes[j].visible = was[j]
			var b2 := await _mean_rows(1.0)
			_say("PROBE    hide %-16s x%-4d render -%4.1f ms  draws -%4.0f" % [k, nodes.size(), b2[3] - r[3], b2[6] - r[6]])
		var sa := []
		for rep in 3:
			Graphics.probe_no_shadows = true
			var off := await _mean_rows(1.0)
			Graphics.probe_no_shadows = false
			var on := await _mean_rows(1.0)
			sa.append([on[3] - off[3], on[6] - off[6], on[1] - off[1]])
		_say("PROBE    sun shadows cost (3 A/B): render %s ms, draws %s, phys %s" % [sa.map(func(x): return "%.1f" % x[0]), sa.map(func(x): return "%.0f" % x[1]), sa.map(func(x): return "%.1f" % x[2])])
		for k in procs:
			var nodes: Array = (procs[k] as Callable).call()
			var modes := []
			for n in nodes:
				modes.append(n.process_mode)
				n.process_mode = Node.PROCESS_MODE_DISABLED
			var r := await _mean_rows(1.0)
			for j in nodes.size():
				if is_instance_valid(nodes[j]):
					nodes[j].process_mode = modes[j]
			var b2 := await _mean_rows(1.0)
			_say("PROBE    stop %-16s x%-4d phys -%4.1f  scripts -%4.1f  render -%4.1f ms" % [k, nodes.size(), b2[1] - r[1], b2[2] - r[2], b2[3] - r[3]])


## Stands at a spot (?probe=stand&at=34,42) and keeps reporting, for a browser
## profiler to record the steady frame. window.fogProbeReady turns true once settled.
func _stand(player: Node3D) -> void:
	var q := ""
	if OS.has_feature("web"):
		q = str(JavaScriptBridge.eval("window.location.search", true))
	else:
		q = " ".join(OS.get_cmdline_user_args())
	var at := SPOT
	var m := RegEx.create_from_string("at=(-?[0-9.]+),(-?[0-9.]+)").search(q)
	if m:
		at = Vector3(float(m.get_string(1)), 0.2, float(m.get_string(2)))
	WorldClock.minutes = 13.0 * 60.0
	player.teleport(at, 0.0)
	await _wait(4.0)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.fogProbeReady = true;", true)
	while true:
		var r := await _mean_rows(3.0)
		_say("PROBE stand (%.0f, %.0f): work %.1f = phys %.1f + scripts %.1f + render %.1f, draws %.0f" % [at.x, at.z, r[0], r[1], r[2], r[3], r[6]])


func _mean_rows(secs: float) -> Array:
	await _wait(0.2)
	_rows.clear()
	await _wait(secs)
	var m := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for r in _rows:
		for i in [0, 1, 2, 3, 4, 6, 7]:
			m[i] += r[i]
	for i in m.size():
		m[i] /= maxf(_rows.size(), 1)
	return m


func _summary(label: String, rows: Array) -> String:
	var s := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var worst := 0.0
	for r in rows:
		for i in [0, 1, 2, 3, 4, 6, 7]:
			s[i] += r[i]
		worst = maxf(worst, r[0])
	var n := maxf(rows.size(), 1)
	return "PROBE %-10s work %5.1f ms (worst %5.0f) = phys %5.1f + scripts %5.1f + render %4.1f | real fps %5.1f | draws %.0f + shadow %.0f" % [
		label, s[0] / n, worst, s[1] / n, s[2] / n, s[3] / n, 1000.0 / maxf(s[4] / n, 0.01), s[6] / n, s[7] / n]


func _collect(n: Node, out: Dictionary) -> void:
	var s: Script = n.get_script()
	if s and n != self and (n.is_processing() or n.is_physics_processing()):
		var k := s.resource_path.get_file().get_basename()
		if not out.has(k):
			out[k] = []
		out[k].append(n)
	for c in n.get_children():
		_collect(c, out)


func _mean_work(secs: float) -> float:
	await _wait(0.2)
	_rows.clear()
	await _wait(secs)
	var t := 0.0
	for r in _rows:
		t += r[0]
	return t / maxf(_rows.size(), 1)


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs, true, false, true).timeout


func _say(line: String) -> void:
	print(line)
	_lines.append(line)
	_label.text = "\n".join(_lines.slice(maxi(0, _lines.size() - 30)))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.fogProbe = %s;" % JSON.stringify("\n".join(_lines)), true)
