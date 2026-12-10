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
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		return q is String and (q as String).contains("probe")
	return "--probe" in OS.get_cmdline_user_args()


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
	await _wait(3.0)
	var player: Node3D = get_tree().get_first_node_in_group("player")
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
	_say("PROBE done")
	if not OS.has_feature("web"):
		get_tree().quit()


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
