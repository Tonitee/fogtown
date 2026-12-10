extends Node
## Splits each frame's CPU time into: physics engine step, physics scripts
## (_physics_process of everything) and the rest. Used by physics_bench.gd
## (headless) and by a temporary autoload in a web export (browser bench).
## Three helper nodes run first/last in the physics and process passes; the
## time between the last physics script and the first process callback is the
## engine's physics step (plus navigation sync, which is tiny).

var _a := Node.new()
var _b := Node.new()
var _c := Node.new()
var t_first := 0                  # first physics callback this frame
var t_scripts_start := 0
var scripts_us := 0               # sum over the frame's physics ticks
var t_last_script_end := 0
var steps_us := 0
var ticks := 0
var on := false
# per-frame records
var rec_frame: Array[float] = []
var rec_step: Array[float] = []
var rec_scripts: Array[float] = []
var rec_ticks := 0
var _t_prev_frame := 0


func _ready() -> void:
	_a.set_script(_mk("func _physics_process(_d):\n\tget_parent()._phys_begin()\n"))
	_b.set_script(_mk("func _physics_process(_d):\n\tget_parent()._phys_end()\n"))
	_c.set_script(_mk("func _process(_d):\n\tget_parent()._proc_begin()\n"))
	_a.process_physics_priority = -1000000
	_b.process_physics_priority = 1000000
	_c.process_priority = -1000000
	for n in [_a, _b, _c]:
		add_child(n)


func _mk(src: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node\n" + src
	s.reload()
	return s


func _phys_begin() -> void:
	var t := Time.get_ticks_usec()
	if t_last_script_end != 0:
		steps_us += t - t_last_script_end   # second tick in one frame: step of the first
	elif t_first == 0:
		t_first = t
	t_scripts_start = t
	ticks += 1


func _phys_end() -> void:
	var t := Time.get_ticks_usec()
	scripts_us += t - t_scripts_start
	t_last_script_end = t


func _proc_begin() -> void:
	var t := Time.get_ticks_usec()
	if t_last_script_end != 0:
		steps_us += t - t_last_script_end
	if on and t_first != 0:
		rec_step.append(steps_us / 1000.0)
		rec_scripts.append(scripts_us / 1000.0)
		rec_ticks += ticks
	if on and _t_prev_frame != 0:
		rec_frame.append((t - _t_prev_frame) / 1000.0)
	_t_prev_frame = t
	t_first = 0
	t_last_script_end = 0
	scripts_us = 0
	steps_us = 0
	ticks = 0


func start() -> void:
	rec_frame.clear()
	rec_step.clear()
	rec_scripts.clear()
	rec_ticks = 0
	_t_prev_frame = 0
	on = true


func report(label: String) -> String:
	on = false
	var f := rec_frame.duplicate()
	f.sort()
	var tick_n := maxi(rec_ticks, 1)
	return "%-10s frame avg %6.2f ms p95 %6.2f | per physics tick: engine step %5.2f ms, physics scripts %5.2f ms | ticks/frame %.2f" % [
		label, _avg(rec_frame), f[int(f.size() * 0.95)] if f.size() else 0.0,
		_sum(rec_step) / tick_n, _sum(rec_scripts) / tick_n, float(rec_ticks) / maxi(rec_frame.size(), 1)]


static func _sum(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s


static func _avg(a: Array) -> float:
	return _sum(a) / maxi(a.size(), 1)


## Average cost of one never-stuck "am I inside something" check, in µs.
static func fits_cost_us(player: Node) -> float:
	var t := Time.get_ticks_usec()
	for i in 500:
		player._fits_at(player.global_position)
	return (Time.get_ticks_usec() - t) / 500.0


## Runs the bench spots: street, Bar Gaivota, outside Edifício Aurora.
func run_spots(tree: SceneTree, frames: int) -> String:
	var out := "BENCH engine=%s\n" % ProjectSettings.get_setting("physics/3d/physics_engine")
	var player: Node3D = tree.get_first_node_in_group("player")
	var spots := {}
	var lamps: Array = tree.get_nodes_in_group("street_lamp")
	spots["street"] = (lamps[lamps.size() / 3] as Node3D).global_position + Vector3(1.2, 0.2, 1.2)
	for h in tree.get_nodes_in_group("hideouts"):
		if h.hideout_id == "bar_gaivota":
			spots["bar"] = h.to_global(Vector3(-6.0, 0.1, 9.5))
	for name in spots:
		player.teleport(spots[name], 0.0)
		for i in 60:
			await tree.process_frame
		Input.action_press("move_forward")
		start()
		for i in frames:
			if i % 40 == 0:
				player.rotation.y += 0.9
				Input.action_press("move_left" if (i / 40) % 2 else "move_right")
				Input.action_release("move_right" if (i / 40) % 2 else "move_left")
			await tree.process_frame
		for a in ["move_forward", "move_left", "move_right"]:
			Input.action_release(a)
		out += "BENCH " + report(name) + " | stuck-check %.1f us\n" % fits_cost_us(player)
	return out
