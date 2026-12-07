class_name MapScreen
extends Control
## Full-screen city map, north up. M opens and closes it (the minimap on
## phones). The game pauses while it's open.
## Keyboard: WASD / arrows pan, wheel or Q/E or +/- zoom, Space back to you,
## M / Esc / Tab close. Mouse: hold the left button and move to pan.
## Touch: drag to pan, buttons for zoom, centre and close.
## Marker: click (or tap) a spot to drop your marker there; a dotted route
## along the streets leads to it, here and on the minimap. Click the marker
## again (or right click) to take it away. It goes when you get there.
## Navbar along the top: MAP and CHARACTER tabs (click or tap them, or 1 / 2).
## The character page shows the detective turning slowly, the six stats
## (scripts/life/stats.gd) and a record of what you've done.

const MAP_SHADER := preload("res://shaders/psx_map.gdshader")
const ZOOMS := [0.5, 1.0, 2.0, 3.0]    # 0.5: the whole city (it outgrew one screen with the 4th district)
const PAN_SPEED := 140.0          # HUD pixels per second
const LEGEND_W := 98.0
const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_CASH := Color(0.62, 0.8, 0.5)
const COL_PANEL := Color(0.04, 0.04, 0.05, 0.85)
const COL_ENEMY := Color(0.92, 0.22, 0.17)
const COL_SPIRIT := Color(0.62, 0.88, 0.95)

static var open := false

var player: Node3D
var pause_menu: Control

var _map: ColorRect
var _overlay: Control
var _mat: ShaderMaterial
var _zoom_i := 0
var _center := Vector2.ZERO        # map metres at the middle of the screen
var _drag_finger := -1
var _drag_last := Vector2.ZERO
var _cursor := Vector2.ZERO       # desktop pointer on the map, HUD pixels
var _drag_moved := 0.0
var _buttons: Array = []           # [{id, rect, label}]
var _t := 0.0
var tab := 0                       # 0 = map, 1 = character, 2 = cases
var _tabs: Array = []              # [{id, rect, label}] in the navbar
var _char: CharacterView


func _ready() -> void:
	add_to_group("map_screen")
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(BlurBackdrop.new(0.7, 3.5))
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	_mat.set_shader_parameter("circle", false)
	_mat.set_shader_parameter("fwd", Vector2(0, -1))
	_map = ColorRect.new()
	_map.material = _mat
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_map)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_char = CharacterView.new()
	_char.visible = false
	add_child(_char)
	Stats.load_stats()


func can_open() -> bool:
	if player == null or not CityMap.ready() or open:
		return false
	if pause_menu and (not pause_menu.is_started or pause_menu.is_open):
		return false
	if get_tree().paused or player.dead or player.menu or WeaponWheel.open:
		return false
	return true


func show_map() -> void:
	if not can_open():
		return
	open = true
	visible = true
	_zoom_i = 0
	_center = CityMap.size * 0.5
	_clamp_center()
	_drag_finger = -1
	get_tree().paused = true
	_set_tab(tab)
	_refresh()
	_cursor = _to_screen(_player_map()).clamp(Vector2(8, 20), get_viewport_rect().size - Vector2(8, 16))


## Straight to the CASES page (the case board at home).
func open_cases() -> void:
	tab = 2
	show_map()


func hide_map() -> void:
	if not open:
		return
	open = false
	visible = false
	_char.visible = false
	# If the pause menu took over (Esc in a browser frees the mouse), it keeps
	# the game paused; otherwise carry on.
	if not (pause_menu and pause_menu.is_open):
		get_tree().paused = false


func _process(delta: float) -> void:
	if not open:
		return
	_t += delta
	if pause_menu and pause_menu.is_open:
		hide_map()
		return
	var pan := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		pan.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		pan.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		pan.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		pan.y += 1
	# the pointer pushes the map along when it reaches an edge
	if not TouchControls.active:
		var view := get_viewport_rect().size
		if _cursor.x <= 4: pan.x -= 1
		if _cursor.x >= view.x - 5: pan.x += 1
		if _cursor.y <= 4: pan.y -= 1
		if _cursor.y >= view.y - 5: pan.y += 1
	if tab == 1:
		_char.turn = pan.x
		pan = Vector2.ZERO
	if pan != Vector2.ZERO:
		_pan(pan.normalized() * PAN_SPEED * delta)
	CityMap.update_route(Vector2(player.global_position.x, player.global_position.z))
	_refresh()


func _set_tab(i: int) -> void:
	tab = i
	_char.visible = open and tab == 1
	_char.player = player
	_map.visible = tab == 0 or tab == 2
	_overlay.queue_redraw()


func _zoom() -> float:
	return ZOOMS[_zoom_i]


func _pan(screen_px: Vector2) -> void:
	_center += screen_px / _zoom()
	_clamp_center()


## Keep the map on screen; at the widest zoom the whole city fits, centred.
func _clamp_center() -> void:
	var half := get_viewport_rect().size * 0.5 / _zoom()
	for a in 2:
		var lo: float = half[a] - 20.0 / _zoom()
		var hi: float = CityMap.size[a] - half[a] + 20.0 / _zoom()
		# whole city on screen: centred, nudged right to clear the legend
		var fit: float = CityMap.size[a] * 0.5 - (LEGEND_W * 0.5 / _zoom() if a == 0 else 0.0)
		_center[a] = fit if lo > hi else clampf(_center[a], lo, hi)


func _set_zoom(i: int, focus := Vector2.INF) -> void:
	i = clampi(i, 0, ZOOMS.size() - 1)
	if i == _zoom_i:
		return
	if _zoom_i == 0 and focus == Vector2.INF:
		focus = _player_map()     # zooming in from the whole city: go to you
	_zoom_i = i
	if focus != Vector2.INF:
		_center = focus
	_clamp_center()


func _player_map() -> Vector2:
	return CityMap.to_map(Vector2(player.global_position.x, player.global_position.z))


func _refresh() -> void:
	var view := get_viewport_rect().size
	if size != view:
		size = view
		_map.size = view
		_overlay.size = view
	_mat.set_shader_parameter("map_tex", CityMap.texture)
	_mat.set_shader_parameter("map_size", CityMap.size)
	_mat.set_shader_parameter("rect_size", get_viewport_rect().size)
	_mat.set_shader_parameter("center", _center)
	_mat.set_shader_parameter("px_per_m", _zoom())
	_buttons = _layout(get_viewport_rect().size)
	_tabs = _tab_layout()
	_char.layout(get_viewport_rect().size)
	_overlay.queue_redraw()


# --- input ---------------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not open:
		if event is InputEventKey and event.pressed and not event.echo and _is_map_key(event) and can_open():
			show_map()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		match k:
			KEY_TAB, KEY_ESCAPE:
				hide_map()
			KEY_1:
				_set_tab(0)
			KEY_2:
				_set_tab(1)
			KEY_3:
				_set_tab(2)
			KEY_E, KEY_EQUAL, KEY_KP_ADD, KEY_PAGEUP:
				_set_zoom(_zoom_i + 1)
			KEY_Q, KEY_MINUS, KEY_KP_SUBTRACT, KEY_PAGEDOWN:
				_set_zoom(_zoom_i - 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_F:
				if tab == 0:
					_mark_at(_cursor)
			KEY_BACKSPACE, KEY_DELETE, KEY_X:
				CityMap.clear_waypoint()
			KEY_SPACE, KEY_HOME:
				_set_zoom(maxi(_zoom_i, 1))
				_center = _player_map()
				_clamp_center()
	elif event is InputEventScreenTouch:
		var tb := _tab_at(event.position)
		if event.pressed and not tb.is_empty():
			_set_tab(tb.tab)
			return
		if tab == 1:
			if event.pressed and not _button_at(event.position).is_empty():
				_press(_button_at(event.position).id)
			return
		if event.pressed:
			var b := _button_at(event.position)
			if not b.is_empty():
				_press(b.id)
			elif _drag_finger < 0:
				_drag_finger = event.index
				_drag_last = event.position
				_drag_moved = 0.0
		elif event.index == _drag_finger:
			_drag_finger = -1
			if _drag_moved < 6.0:          # a tap, not a drag: marker
				_mark_at(event.position)
	elif event is InputEventScreenDrag:
		if tab == 1:
			_char.drag(event.relative.x)
		elif event.index == _drag_finger:
			_drag_moved += (event.position - _drag_last).length()
			_pan(_drag_last - event.position)
			_drag_last = event.position
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_set_zoom(_zoom_i + 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_set_zoom(_zoom_i - 1)
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_cursor = event.position
				var b := _button_at(event.position)
				if not b.is_empty():
					_press(b.id)
					return
			var tb := _tab_at(_cursor)
			if not tb.is_empty():
				_set_tab(tb.tab)
				return
			if tab == 0:
				_mark_at(_cursor)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and tab == 0:
			CityMap.clear_waypoint()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if tab == 1 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_char.drag(event.relative.x)
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_cursor += event.relative * 0.5
		else:
			_cursor = event.position
		_cursor = _cursor.clamp(Vector2.ZERO, get_viewport_rect().size - Vector2.ONE)


## Drops the marker on a spot, or takes it away when that's where it is.
func _mark_at(screen: Vector2) -> void:
	if CityMap.has_waypoint() and _to_screen(CityMap.to_map(CityMap.waypoint)).distance_to(screen) <= 6.0:
		CityMap.clear_waypoint()
		return
	var map_m := _center + (screen - get_viewport_rect().size * 0.5) / _zoom()
	if map_m.x < 0 or map_m.y < 0 or map_m.x >= CityMap.size.x or map_m.y >= CityMap.size.y:
		return
	CityMap.set_waypoint(map_m + CityMap.origin)
	CityMap.update_route(Vector2(player.global_position.x, player.global_position.z), true)


static func _is_map_key(event: InputEventKey) -> bool:
	return event.physical_keycode == KEY_TAB or (event.physical_keycode == 0 and event.keycode == KEY_TAB)


func _press(id: String) -> void:
	match id:
		"close":
			hide_map()
		"in":
			_set_zoom(_zoom_i + 1)
		"out":
			_set_zoom(_zoom_i - 1)
		"me":
			_set_zoom(maxi(_zoom_i, 1))
			_center = _player_map()
			_clamp_center()


func _tab_at(pos: Vector2) -> Dictionary:
	for t in _tabs:
		if (t.rect as Rect2).grow(2).has_point(pos):
			return t
	return {}


## The navbar tabs along the top left (rects in game pixels for taps).
func _tab_layout() -> Array:
	var out := []
	var x := 150.0
	for t in [[0, "MAP"], [1, "CHARACTER"], [2, "CASES"]]:
		var w := UIKit.width(t[1], 34, 600, 3)
		out.append({"tab": t[0], "rect": Rect2(Vector2(x - 10, 70) / UIKit.K, Vector2(w + 20, 64) / UIKit.K), "label": t[1], "key": str(t[0] + 1)})
		x += w + 56.0
	return out


func _button_at(pos: Vector2) -> Dictionary:
	for b in _buttons:
		if (b.rect as Rect2).grow(4).has_point(pos):
			return b
	return {}


## Buttons along the right edge (touch only: the keyboard has keys for these).
func _layout(size: Vector2) -> Array:
	if not TouchControls.active:
		return []
	var out := []
	var x := size.x - 34
	out.append({"id": "close", "rect": Rect2(x, 16, 22, 22), "label": "X"})
	if tab == 1:
		return out
	out.append({"id": "in", "rect": Rect2(x, 50, 22, 22), "label": "+"})
	out.append({"id": "out", "rect": Rect2(x, 78, 22, 22), "label": "-"})
	out.append({"id": "me", "rect": Rect2(x, 106, 22, 22), "label": "ME"})
	return out


# --- drawing -----------------------------------------------------------------------------
## Map metres -> HUD pixels.
func _to_screen(map_m: Vector2) -> Vector2:
	return get_viewport_rect().size * 0.5 + (map_m - _center) * _zoom()


func _world_screen(p: Vector3) -> Vector2:
	return _to_screen(CityMap.to_map(Vector2(p.x, p.z)))


func _draw_overlay() -> void:
	if not open:
		return
	var o := _overlay
	var size := UIKit.begin(o)
	var K := UIKit.K
	var z := _zoom()
	var sc := func(m: Vector2) -> Vector2: return _to_screen(m) * K
	var ws := func(p: Vector3) -> Vector2: return _world_screen(p) * K
	if tab == 2:
		o.draw_rect(Rect2(Vector2.ZERO, size), Color(UIKit.DARK, 0.78))
		_draw_cases(o, size)
		_draw_frame(size)
		if not TouchControls.active:
			_draw_cursor(_cursor * K)
		_draw_buttons()
		UIKit.end(o)
		return
	if tab == 1:
		_char.draw_page(o, size)
		_draw_frame(size)
		if not TouchControls.active:
			_draw_cursor(_cursor * K)      # same pointer as on the map
		_draw_buttons()
		UIKit.end(o)
		return
	# district names
	for l in CityMap.labels:
		var p: Vector2 = sc.call(CityMap.to_map(l.pos))
		UIKit.text(o, Vector2(p.x, UIKit.mid(p.y, 30)), l.text, 30 if z < 2.0 else 40, Color(1, 1, 1, 0.42), 0, 500, 8, 0.6)
	# cars: small boxes along their heading
	for car in get_tree().get_nodes_in_group("cars"):
		if car == player.vehicle:
			continue
		var f3: Vector3 = car.global_basis.z
		var f := Vector2(f3.x, f3.z).normalized()
		var r := Vector2(-f.y, f.x)
		var c: Vector2 = ws.call(car.global_position)
		var L := 2.2 * z * K
		var W := 1.0 * z * K
		o.draw_colored_polygon(PackedVector2Array([c + f * L + r * W, c + f * L - r * W, c - f * L - r * W, c - f * L + r * W]),
			Color(1, 1, 1, 0.35) if not car.wrecked else Color(1, 1, 1, 0.15))
	# your route, then the places
	CityMap.draw_route_line(o, func(w: Vector2) -> Vector2: return sc.call(CityMap.to_map(w)), Vector2.INF, 0.0, 6.0)
	for s in CityMap.spots:
		UIKit.spot(o, s.kind, sc.call(CityMap.to_map(s.pos)), 19.0)
	if CityMap.has_waypoint():
		UIKit.spot(o, "mark", sc.call(CityMap.to_map(CityMap.waypoint)), 21.0, 1.0, true)
	# hideouts: search circles (yellow) and the ones you found (red)
	if Leads.me:
		for h in Leads.hideouts(get_tree()):
			var cir: Dictionary = Leads.me.circle(h.hideout_id)
			if not cir.is_empty():
				var cc: Vector2 = sc.call(CityMap.to_map(cir.center))
				var rr: float = cir.radius * z * K
				UIKit.disc(o, cc, rr, Color(UIKit.YEL, 0.10))
				UIKit.ring(o, cc, rr, Color(UIKit.YEL, 0.85), 3.0)
				UIKit.text(o, Vector2(cc.x, UIKit.mid(cc.y, 40)), "?", 40, UIKit.YEL, 0, 600)
			elif not Leads.is_hidden(h):
				var hp: Vector2 = ws.call(h.door_world())
				UIKit.disc(o, hp, 15.0, Color(UIKit.DARK, 0.85))
				UIKit.disc(o, hp, 10.0, UIKit.FAINT if h.cleared else UIKit.RED)
				UIKit.text(o, Vector2(hp.x, hp.y + 44), h.display_name, 22, UIKit.TEXT, 0, 600, 2, 0.7)
	# enemies (not the crews of hideouts you haven't found)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not Leads.hides(e):
			UIKit.disc(o, ws.call(e.global_position), 6.0, UIKit.SPIRIT if e is Yurei else UIKit.RED)
	# job targets
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs:
		for wp in jobs.waypoints():
			var p: Vector2 = ws.call(wp.pos)
			UIKit.disc(o, p, 16.0, Color(UIKit.DARK, 0.85))
			UIKit.icon(o, "pin", p, 24, UIKit.YEL, 1.9)
			UIKit.text(o, Vector2(p.x, p.y + 44), wp.label, 22, UIKit.TEXT, 0, 600, 2, 0.7)
	# you, pulsing a little so you're easy to find
	var me: Vector2 = ws.call(player.global_position)
	UIKit.disc(o, me, 26.0 + 4.0 * sin(_t * 4.0), Color(UIKit.YEL, 0.16))
	UIKit.arrow(o, me, 16.0, UIKit.YEL, Minimap.facing(player))
	_draw_frame(size)
	_draw_legend(size)
	if not TouchControls.active:
		_draw_cursor(_cursor * K)
	_draw_buttons()
	UIKit.end(o)


## Round buttons down the right edge on phones: close, zoom in / out, you.
func _draw_buttons() -> void:
	var o := _overlay
	for b in _buttons:
		var r: Rect2 = b.rect
		var c := r.get_center() * UIKit.K
		var rad := r.size.x * UIKit.K * 0.5 + 6.0
		UIKit.disc(o, c, rad, Color(0.04, 0.047, 0.06, 0.45))
		UIKit.ring(o, c, rad, Color(1, 1, 1, 0.32), 2.0)
		match b.id:
			"close":
				o.draw_line(c + Vector2(-14, -14), c + Vector2(14, 14), UIKit.WHITE, 3.0, true)
				o.draw_line(c + Vector2(14, -14), c + Vector2(-14, 14), UIKit.WHITE, 3.0, true)
			"in", "out":
				o.draw_line(c + Vector2(-15, 0), c + Vector2(15, 0), UIKit.WHITE, 3.0, true)
				if b.id == "in":
					o.draw_line(c + Vector2(0, -15), c + Vector2(0, 15), UIKit.WHITE, 3.0, true)
			"me":
				UIKit.arrow(o, c + Vector2(0, 2), 16.0, UIKit.WHITE)


## Navbar on a soft top shade, key help on a soft bottom shade. No bars or boxes.
func _draw_frame(size: Vector2) -> void:
	var o := _overlay
	UIKit.vgrad(o, Rect2(0, 0, size.x, 220), 0.6, 0.0)
	UIKit.vgrad(o, Rect2(0, size.y - 170, size.x, 170), 0.0, 0.6)
	for t in _tabs:
		var r: Rect2 = t.rect
		var on: bool = t.tab == tab
		var hover: bool = not TouchControls.active and r.has_point(_cursor)
		var x: float = r.position.x * UIKit.K + 10.0
		var w := UIKit.text(o, Vector2(x, 110), t.label, 34, Color(1, 1, 1, 0.98 if on else (0.7 if hover else 0.42)), -1, 600, 3)
		if on:
			UIKit.rrect(o, Rect2(x, 124, w, 3), 1.5, UIKit.YEL)
	var right := size.x - (230.0 if TouchControls.active else 150.0)
	var clock := "DAY %d   %s" % [WorldClock.day, WorldClock.text()]
	right -= UIKit.text(o, Vector2(right, 110), clock, 28, UIKit.TEXT, 1, 500, 2) + 40.0
	if tab == 0:
		UIKit.text(o, Vector2(right, 110), ("ZOOM %sX" % str(_zoom())).replace(".0X", "X"), 28, UIKit.DIM, 1, 500, 2)
	var y := size.y - 100.0
	if TouchControls.active:
		var help := "DRAG TO TURN HIM" if tab == 1 else "DRAG TO MOVE     TAP TO SET A MARKER, TAP IT AGAIN TO CLEAR"
		UIKit.text(o, Vector2(150, UIKit.mid(y + 19, 24)), help, 24, Color(1, 1, 1, 0.62), -1, 500, 2)
	elif tab == 1:
		UIKit.hints(o, 150, y, [["1", "MAP"], ["A D", "TURN HIM"], ["TAB", "CLOSE"]])
	elif tab == 2:
		UIKit.hints(o, 150, y, [["1", "MAP"], ["2", "CHARACTER"], ["TAB", "CLOSE"]])
	else:
		UIKit.hints(o, 150, y, [["WASD", "MOVE"], ["WHEEL", "ZOOM"], ["CLICK", "SET MARKER"], ["RIGHT CLICK", "CLEAR"], ["SPACE", "YOU"], ["TAB", "CLOSE"]])


## Places down the left: icon and name, no box.
func _draw_legend(size: Vector2) -> void:
	var o := _overlay
	var rows: Array = []
	var seen := {}
	for s in CityMap.spots:
		if not seen.has(s.kind):
			seen[s.kind] = true
			rows.append(s.kind)
	var n := rows.size() + 7
	var step := minf(40.0, (size.y - 420.0) / n)
	var y := maxf(220.0, size.y / 2.0 - n * step / 2.0)
	UIKit.text(o, Vector2(150, y - 40), "PLACES", 22, UIKit.DIM, -1, 600, 4)
	for k in rows:
		UIKit.icon(o, UIKit.SPOT_ICON.get(k, "pin"), Vector2(162, y - 8), 22, Color(1, 1, 1, 0.85), 1.6)
		UIKit.text(o, Vector2(192, y), CityMap.icon_name(k), 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
		y += step
	y += 14.0
	UIKit.icon(o, "mark", Vector2(162, y - 8), 22, UIKit.YEL, 1.6)
	UIKit.text(o, Vector2(192, y), "YOUR MARKER", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
	y += step
	UIKit.disc(o, Vector2(162, y - 9), 6.0, UIKit.RED)
	UIKit.text(o, Vector2(192, y), "GANGSTER", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
	y += step
	UIKit.disc(o, Vector2(162, y - 9), 6.0, UIKit.SPIRIT)
	UIKit.text(o, Vector2(192, y), "SPIRIT", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
	y += step
	UIKit.icon(o, "pin", Vector2(162, y - 8), 22, UIKit.YEL, 1.6)
	UIKit.text(o, Vector2(192, y), "JOB TARGET", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
	y += step
	UIKit.ring(o, Vector2(162, y - 9), 10.0, UIKit.YEL, 2.5)
	UIKit.text(o, Vector2(192, y), "SEARCH AREA", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
	y += step
	UIKit.disc(o, Vector2(162, y - 9), 8.0, UIKit.RED)
	UIKit.text(o, Vector2(192, y), "HIDEOUT", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)
	y += step
	UIKit.arrow(o, Vector2(162, y - 9), 10.0, UIKit.YEL)
	UIKit.text(o, Vector2(192, y), "YOU", 24, Color(1, 1, 1, 0.75), -1, 500, 2, 0.6)


## Desktop pointer: a thin cross with a gap, like the aim crosshair.
func _draw_cursor(c: Vector2) -> void:
	var o := _overlay
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		o.draw_line(c + d * 8 + Vector2(1.5, 1.5), c + d * 22 + Vector2(1.5, 1.5), Color(0, 0, 0, 0.5), 3.0, true)
		o.draw_line(c + d * 8, c + d * 22, Color(1, 1, 1, 0.95), 2.5, true)
	UIKit.disc(o, c, 3.0, UIKit.YEL)


# --- cases page ----------------------------------------------------------------------------
## One card per hideout you have a lead on or found, newest notes at the
## bottom; hideouts you know nothing about stay off the page.
func _draw_cases(o: Control, size: Vector2) -> void:
	var x0 := 150.0
	var y := 230.0
	UIKit.text(o, Vector2(x0, y), "CASES", 44, UIKit.WHITE, -1, 600, 4)
	y += 30.0
	UIKit.text(o, Vector2(x0, y + 28), "Leads come from the precinct board, questioning cuffed gang members, clues on gangsters, rumours at the deli and the ledgers you seize.",
		22, UIKit.DIM, -1, 500, 1)
	y += 80.0
	if Leads.me == null:
		return
	var cards := 0
	var col_w := (size.x - x0 * 2.0 - 40.0) / 2.0
	for h in Leads.hideouts(get_tree()):
		var c: Dictionary = Leads.me.case_of(h.hideout_id)
		if c.state == Leads.UNKNOWN:
			continue
		var cx := x0 + (cards % 2) * (col_w + 40.0)
		var cy := y + (cards / 2) * 330.0
		cards += 1
		UIKit.rrect(o, Rect2(cx, cy, col_w, 300), 14.0, Color(1, 1, 1, 0.06))
		var found: bool = c.state == Leads.FOUND
		var title: String = h.display_name if found else "UNKNOWN HIDEOUT"
		var status: String = ("CLEARED  " + h.best_rating) if h.cleared else ("FOUND" if found else "SEARCH AREA %d M" % int(Leads.RADII[c.level]))
		var scol: Color = RaidReport.rating_color(h.best_rating) if h.cleared else (UIKit.RED if found else UIKit.YEL)
		UIKit.text(o, Vector2(cx + 28, cy + 56), title, 32, UIKit.WHITE, -1, 600, 3)
		UIKit.text(o, Vector2(cx + col_w - 28, cy + 56), status, 22, scol, 1, 600, 3)
		UIKit.text(o, Vector2(cx + 28, cy + 92), h.area_hint.to_upper(), 20, UIKit.DIM, -1, 600, 2)
		var ny := cy + 140.0
		var notes: Array = c.notes
		for i in range(maxi(0, notes.size() - 5), notes.size()):
			UIKit.text(o, Vector2(cx + 28, ny), "- " + str(notes[i]), 20, UIKit.TEXT, -1, 500, 0, 0.0)
			ny += 32.0
	if cards == 0:
		UIKit.text(o, Vector2(x0, y + 40), "NO LEADS YET. TRY THE PRECINCT BOARD AT THE POLICE POST.", 26, UIKit.TEXT, -1, 600, 2)
