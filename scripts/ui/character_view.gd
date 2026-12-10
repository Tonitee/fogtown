class_name CharacterView
extends Control
## The CHARACTER tab of the map screen: the detective turning slowly on
## the left (his own little 3D world, lit like a photo studio), his six
## stats with thin bars on the right, and a record of what he's done along
## the bottom. No panels: it sits on the blurred game, like the pause menu. MapScreen owns the input and the navbar; this draws
## the page on MapScreen's overlay and holds the 3D preview.

const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_PANEL := Color(0.04, 0.04, 0.05, 0.85)
const COL_BACK := Color(0.07, 0.07, 0.08)
const COL_GREEN := Color(0.36, 0.78, 0.3)
const COL_FOOD := Color(0.86, 0.6, 0.22)
const HERO_ATLAS := preload("res://models/hero/hero_atlas.png")
const SPIN := 0.35          # rad/s on his own
const STAT_ROW := 25.0

var player: Node3D
var turn := 0.0             # -1..1 from A / D (MapScreen sets it)

var _box: SubViewportContainer
var _vp: SubViewport
var _turntable: Node3D
var _body: Dictionary
var _dressed := -1          # Wardrobe.version he was last dressed in
var _cam: Camera3D
var _yaw := PI - 0.4         # facing the camera, turned a little
var _hold := 0.0            # seconds before he starts spinning again after a drag
var _preview := Rect2()
var _stats_rect := Rect2()
var _record_rect := Rect2()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_box = SubViewportContainer.new()
	_box.stretch = true
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	_box.add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()            # warm key light from the front left
	key.rotation = Vector3(deg_to_rad(-30), deg_to_rad(-35), 0)
	key.light_color = Color(1.0, 0.93, 0.8)
	key.light_energy = 1.1
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()            # cool rim from behind
	rim.rotation = Vector3(deg_to_rad(-20), deg_to_rad(160), 0)
	rim.light_color = Color(0.6, 0.7, 0.9)
	rim.light_energy = 0.6
	_vp.add_child(rim)

	_turntable = Node3D.new()
	_vp.add_child(_turntable)
	var body := Humanoid.build(_turntable, HERO_ATLAS, Humanoid.HERO_SCENE, true)
	_body = body
	(body.anim as AnimationPlayer).play("idle")
	_pose(body)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.position = Vector3(0, 1.08, 4.6)
	_cam.rotation.x = deg_to_rad(-4)
	_vp.add_child(_cam)
	_cam.current = true


## His portrait pose, on top of the idle (weight on one leg, breathing):
## both hands on his hips, elbows out, like a cop sizing up a scene.
func _pose(body: Dictionary) -> void:
	var arms: ReloadArms = body.reload_arms
	arms.influence = 1.0
	arms.right_target = Vector3(0.23, 1.02, 0.0)
	arms.right_pole = Vector3(1.0, 0.0, -0.35)
	arms.left_target = Vector3(-0.23, 1.02, 0.0)
	arms.left_pole = Vector3(-1.0, 0.0, -0.35)


## Places the preview; called by MapScreen whenever it redraws.
func layout(size: Vector2) -> void:
	var top := 58.0
	var bottom := size.y - 52.0
	_preview = Rect2(130.0 - 70.0, top, 140, bottom - top)
	_box.position = _preview.position
	_box.size = _preview.size


func drag(dx: float) -> void:
	_yaw += dx * 0.02
	_hold = 2.0


func _process(delta: float) -> void:
	if is_visible_in_tree() and _dressed != Wardrobe.version:
		_dressed = Wardrobe.version
		Wardrobe.dress(_body)               # in what he wears now
	if not visible:
		return
	_hold = maxf(_hold - delta, 0.0)
	if turn != 0.0:
		_yaw += turn * 2.2 * delta
		_hold = 2.0
	elif _hold <= 0.0:
		_yaw += SPIN * delta
	_turntable.rotation.y = _yaw


# --- the page, drawn on MapScreen's overlay (in UIKit's fine units) ----------
const K := UIKit.K


func draw_page(o: Control, size: Vector2) -> void:
	UIKit.rrect(o, Rect2(Vector2.ZERO, size), 0.0, Color(0, 0, 0, 0.22))
	_draw_portrait(o)
	_draw_stats(o, size)
	_draw_record(o, size)


func _draw_portrait(o: Control) -> void:
	var r := Rect2(_preview.position * K, _preview.size * K)
	var cx := r.get_center().x
	UIKit.text(o, Vector2(cx, 215), "THE DETECTIVE", 28, UIKit.DIM, 0, 600, 5)
	# a soft floor shade under his feet
	UIKit.blob(o, Vector2(cx, r.end.y - 30), Vector2(200, 34), 0.5)
	if player == null:
		return
	# health and fullness under him
	var y := r.end.y + 34
	_life_bar(o, Vector2(cx - 190, y), "HEALTH", player.health / player.MAX_HEALTH, UIKit.RED)
	_life_bar(o, Vector2(cx - 190, y + 36), "FULLNESS", player.fullness / player.MAX_FULLNESS, UIKit.FOOD)


func _life_bar(o: Control, at: Vector2, label: String, f: float, col: Color) -> void:
	UIKit.text(o, Vector2(at.x, UIKit.mid(at.y, 22)), label, 22, Color(1, 1, 1, 0.55), -1, 600, 3)
	UIKit.bar(o, Rect2(at.x + 120, at.y - 1.5, 260, 3), clampf(f, 0.0, 1.0), Color(col, 0.9))


func _stats_x(size: Vector2) -> Vector2:
	var x0 := maxf(_preview.end.x * K + 180.0, size.x * 0.44)
	var x1 := size.x - (240.0 if TouchControls.active else 150.0)
	return Vector2(x0, x1)


func _draw_stats(o: Control, size: Vector2) -> void:
	var xs := _stats_x(size)
	var x0 := xs.x
	var x1 := xs.y
	var y := 270.0
	var step := minf(96.0, (size.y - 470.0) / Stats.LIST.size())
	UIKit.text(o, Vector2(x0, y - 60), "STATS", 22, UIKit.DIM, -1, 600, 4)
	for st in Stats.LIST:
		var info: Dictionary = Stats.INFO[st]
		var v := Stats.value(st)
		var boost := _boost_text(st, v)
		var soon := boost.begins_with("SOON")
		UIKit.text(o, Vector2(x0, y), info.name, 40, Color(1, 1, 1, 0.9), -1, 500, 3)
		UIKit.text(o, Vector2(x0 + 230, y), _sentence(boost), 28, Color(1, 1, 1, 0.35 if soon else 0.6), -1, 400)
		UIKit.text(o, Vector2(x1, y), "%d" % floori(v), 44, Color(1, 1, 1, 0.92), 1, 600)
		StatBar.draw(o, Rect2(x0, y + 16, x1 - x0, 3), v / Stats.MAX)
		y += step


static func _sentence(s: String) -> String:
	return s.substr(0, 1) + s.substr(1).to_lower()


## What the stat does for you right now.
func _boost_text(s: String, v: float) -> String:
	var f := v / Stats.MAX
	match s:
		"agility":
			return "SPRINT +%d%%" % roundi(8.0 * f)
		"strength":
			return "PUNCH +%d%%" % roundi(50.0 * f)
		"shooting":
			return "SPREAD AND KICK -%d%%" % roundi(25.0 * f)
		"driving":
			return "STEERING AND GRIP +%d%%" % roundi(30.0 * f)
	return Stats.INFO[s].does


func _draw_record(o: Control, size: Vector2) -> void:
	var xs := _stats_x(size)
	var x0 := xs.x
	var x1 := xs.y
	var y := size.y - 200.0
	var t := Stats.totals
	var hits: float = t.get("hits", 0.0)
	var shots: float = t.get("shots", 0.0)
	var acc := "-" if shots < 1.0 else "%d%%" % roundi(hits / shots * 100.0)
	var cells := [
		["ON FOOT", _km(t.get("run_m", 0.0))], ["DRIVEN", _km(t.get("drive_m", 0.0))],
		["CYCLED", _km(t.get("bike_m", 0.0))], ["ACCURACY", acc],
		["TAKEDOWNS", "%d" % t.get("kills", 0.0)], ["MEALS", "%d" % t.get("meals", 0.0)], ["JOBS", "%d" % t.get("jobs", 0.0)],
	]
	UIKit.text(o, Vector2(x0, y - 10), "RECORD", 22, UIKit.DIM, -1, 600, 4)
	var cw := (x1 - x0) / cells.size()
	for i in cells.size():
		var cx := x0 + i * cw
		UIKit.text(o, Vector2(cx, y + 42), cells[i][1], 36, Color(1, 1, 1, 0.9), -1, 500)
		UIKit.text(o, Vector2(cx, y + 72), cells[i][0], 16, Color(1, 1, 1, 0.45), -1, 600, 1)


func _km(m: float) -> String:
	if GameSettings.speed_kmh:
		return "%.1f km" % (m / 1000.0)
	return "%.1f mi" % (m / 1609.34)
