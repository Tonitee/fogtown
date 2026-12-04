class_name CharacterView
extends Control
## The CHARACTER tab of the map screen: the detective turning slowly on
## the left (his own little 3D world, lit like a photo studio), his six
## stats with ten-notch bars on the right, and a record of what he's done
## along the bottom. MapScreen owns the input and the navbar; this draws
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
	var body := Humanoid.build(_turntable, HERO_ATLAS)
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
	var top := 22.0
	var bottom := size.y - 15.0
	_preview = Rect2(8, top, 128, bottom - top - 26)
	var right := 36.0 if TouchControls.active else 8.0     # room for the X button
	_stats_rect = Rect2(144, top, size.x - 144 - right, 6 * STAT_ROW + 14)
	_record_rect = Rect2(144, _stats_rect.end.y + 4, size.x - 144 - right, bottom - _stats_rect.end.y - 4)
	_box.position = _preview.position
	_box.size = _preview.size
	_vp.size = Vector2i(_preview.size)


func drag(dx: float) -> void:
	_yaw += dx * 0.02
	_hold = 2.0


func _process(delta: float) -> void:
	if not visible:
		return
	_hold = maxf(_hold - delta, 0.0)
	if turn != 0.0:
		_yaw += turn * 2.2 * delta
		_hold = 2.0
	elif _hold <= 0.0:
		_yaw += SPIN * delta
	_turntable.rotation.y = _yaw


# --- the page, drawn on MapScreen's overlay ---------------------------------------
func draw_page(o: Control, size: Vector2) -> void:
	o.draw_rect(Rect2(Vector2.ZERO, size), COL_BACK)
	# faint diagonal hatching, like the map's paper
	for x in range(-int(size.y), int(size.x), 6):
		o.draw_line(Vector2(x, size.y), Vector2(x + size.y, 0), Color(1, 1, 1, 0.018))
	_draw_portrait(o)
	_draw_stats(o)
	_draw_record(o)


func _panel(o: Control, r: Rect2, title: String) -> void:
	o.draw_rect(r, COL_PANEL)
	o.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(COL_WARN, 0.6))
	if title != "":
		PixelFont.draw(o, title, r.position + Vector2(5, 4), COL_WARN)


func _draw_portrait(o: Control) -> void:
	var r := _preview
	_panel(o, Rect2(r.position, Vector2(r.size.x, r.size.y + 26)), "")
	# a soft floor glow under his feet
	var c := Vector2(r.get_center().x, r.end.y - 33)
	for i in 5:
		var w := 44.0 - i * 7.0
		o.draw_rect(Rect2(c.x - w / 2.0, c.y - 1 + i * 0.5, w, 3), Color(COL_WARN, 0.05 + i * 0.02))
	PixelFont.draw(o, "THE DETECTIVE", r.position + Vector2(5, 4), COL_WARN)
	if player == null:
		return
	# health and fullness under him
	var y := r.end.y + 4
	_life_bar(o, Vector2(r.position.x + 5, y), r.size.x - 10, "HEALTH", player.health / player.MAX_HEALTH, COL_GREEN)
	_life_bar(o, Vector2(r.position.x + 5, y + 11), r.size.x - 10, "FULLNESS", player.fullness / player.MAX_FULLNESS, COL_FOOD)


func _life_bar(o: Control, at: Vector2, w: float, label: String, f: float, col: Color) -> void:
	PixelFont.draw(o, label, at, COL_DIM)
	var num := "%d%%" % roundi(clampf(f, 0.0, 1.0) * 100.0)
	PixelFont.draw(o, num, Vector2(at.x + w - PixelFont.width(num), at.y), COL_TEXT)
	o.draw_rect(Rect2(at.x, at.y + 7, w, 2), Color(0.16, 0.15, 0.14))
	o.draw_rect(Rect2(at.x, at.y + 7, roundf(w * clampf(f, 0.0, 1.0)), 2), col)


func _draw_stats(o: Control) -> void:
	var r := _stats_rect
	_panel(o, r, "STATS")
	var y := r.position.y + 18
	var x := r.position.x + 6
	var w := r.size.x - 12
	for st in Stats.LIST:
		var info: Dictionary = Stats.INFO[st]
		var v := Stats.value(st)
		PixelFont.draw(o, info.name, Vector2(x, y), COL_TEXT)
		var boost := _boost_text(st, v)
		PixelFont.draw(o, boost, Vector2(x + 52, y), Color(COL_WARN, 0.8) if not boost.begins_with("SOON") else Color(COL_DIM, 0.7))
		var num := "%d" % floori(v)
		PixelFont.draw(o, num, Vector2(x + w - PixelFont.width(num), y), COL_TEXT)
		StatBar.draw(o, Rect2(x, y + 9, w, 2), v / Stats.MAX)
		y += STAT_ROW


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


func _draw_record(o: Control) -> void:
	var r := _record_rect
	_panel(o, r, "RECORD")
	var t := Stats.totals
	var hits: float = t.get("hits", 0.0)
	var shots: float = t.get("shots", 0.0)
	var acc := "-" if shots < 1.0 else "%d%%" % roundi(hits / shots * 100.0)
	var cells := [
		["ON FOOT", _km(t.get("run_m", 0.0))], ["DRIVEN", _km(t.get("drive_m", 0.0))],
		["CYCLED", _km(t.get("bike_m", 0.0))], ["MEALS", "%d" % t.get("meals", 0.0)],
		["SHOTS", "%d" % shots], ["ACCURACY", acc],
		["TAKEDOWNS", "%d" % t.get("kills", 0.0)], ["JOBS DONE", "%d" % t.get("jobs", 0.0)],
	]
	var cols := 4
	var cw := (r.size.x - 10) / cols
	for i in cells.size():
		var cx := r.position.x + 5 + (i % cols) * cw
		var cy := r.position.y + 14 + (i / cols) * 16
		PixelFont.draw(o, cells[i][0], Vector2(cx, cy), COL_DIM)
		PixelFont.draw(o, cells[i][1], Vector2(cx, cy + 7), COL_TEXT)


func _km(m: float) -> String:
	if GameSettings.speed_kmh:
		return "%.1f KM" % (m / 1000.0)
	return "%.1f MI" % (m / 1609.34)
