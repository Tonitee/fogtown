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
const ZOOMS := [1.0, 2.0, 3.0]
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
var tab := 0                       # 0 = map, 1 = character
var _tabs: Array = []              # [{id, rect, label}] in the navbar
var _char: CharacterView


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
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
	_map.visible = tab == 0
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


## The navbar tabs, right after the FOGTOWN title.
func _tab_layout() -> Array:
	var out := []
	var x := 66.0
	for t in [[0, "MAP"], [1, "CHARACTER"]]:
		var w := PixelFont.width(t[1]) + 12.0
		out.append({"tab": t[0], "rect": Rect2(x, 1, w, 13), "label": t[1], "key": str(t[0] + 1)})
		x += w + 2.0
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
	var x := size.x - 30
	out.append({"id": "close", "rect": Rect2(x, 18, 22, 18), "label": "X"})
	if tab == 1:
		return out
	out.append({"id": "in", "rect": Rect2(x, 44, 22, 18), "label": "+"})
	out.append({"id": "out", "rect": Rect2(x, 66, 22, 18), "label": "-"})
	out.append({"id": "me", "rect": Rect2(x, 88, 22, 18), "label": "ME"})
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
	var size := get_viewport_rect().size
	var z := _zoom()
	if tab == 1:
		_char.draw_page(o, size)
		_draw_frame(size)
		_draw_buttons()
		if not TouchControls.active:
			_draw_cursor(_cursor.round())
		return
	# a faint 50 m grid
	var grid := Color(0, 0, 0, 0.18)
	var step := 50.0
	var x := fposmod(-CityMap.origin.x, step)
	while x < CityMap.size.x:
		var sx := roundf(_to_screen(Vector2(x, 0)).x)
		if sx >= 0 and sx < size.x:
			o.draw_rect(Rect2(sx, 0, 1, size.y), grid)
		x += step
	var y := fposmod(-CityMap.origin.y, step)
	while y < CityMap.size.y:
		var sy := roundf(_to_screen(Vector2(0, y)).y)
		if sy >= 0 and sy < size.y:
			o.draw_rect(Rect2(0, sy, size.x, 1), grid)
		y += step
	# district names
	for l in CityMap.labels:
		var p := _to_screen(CityMap.to_map(l.pos))
		var sc := 2 if z >= 2.0 else 1
		PixelFont.draw_centered(o, l.text, p.x, p.y, Color(COL_TEXT, 0.55), sc)
	# cars
	for car in get_tree().get_nodes_in_group("cars"):
		if car == player.vehicle:
			continue
		var f3: Vector3 = car.global_basis.z
		var col := COL_DIM if not car.wrecked else Color(0.25, 0.22, 0.2)
		CityMap.draw_car(o, _world_screen(car.global_position), Vector2(f3.x, f3.z), col, z)
	# key places
	for s in CityMap.spots:
		CityMap.draw_icon(o, s.kind, _to_screen(CityMap.to_map(s.pos)))
	# your route and marker
	CityMap.draw_route(o, func(w: Vector2) -> Vector2: return _to_screen(CityMap.to_map(w)), Vector2.INF, 0.0, 2.0)
	if CityMap.has_waypoint():
		CityMap.draw_icon(o, "mark", _to_screen(CityMap.to_map(CityMap.waypoint)))
	# enemies
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.dead:
			CityMap.draw_blip(o, _world_screen(e.global_position), COL_SPIRIT if e is Yurei else COL_ENEMY)
	# job targets
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs:
		for wp in jobs.waypoints():
			var p := _world_screen(wp.pos)
			CityMap.draw_diamond(o, p, COL_CASH)
			PixelFont.draw_centered(o, wp.label, p.x, p.y + 5, COL_CASH)
	# you, blinking a little so you're easy to find
	var me := _world_screen(player.global_position)
	var blink := 0.75 + 0.25 * sin(_t * 6.0)
	CityMap.draw_arrow(o, me, Minimap.facing(player), Color(COL_WARN, blink))
	_draw_frame(size)
	_draw_legend(size)
	if not TouchControls.active:
		_draw_cursor(_cursor.round())
	_draw_buttons()


func _draw_buttons() -> void:
	var o := _overlay
	for b in _buttons:
		var r: Rect2 = b.rect
		o.draw_rect(r, COL_PANEL)
		o.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(COL_DIM, 0.8))
		o.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), Color(COL_DIM, 0.8))
		PixelFont.draw_centered(o, b.label, r.get_center().x, roundf(r.get_center().y - (5 if b.label.length() == 1 else 2.5)), COL_TEXT, 2 if b.label.length() == 1 else 1)


func _draw_frame(size: Vector2) -> void:
	var o := _overlay
	# title bar and the key help along the bottom
	o.draw_rect(Rect2(0, 0, size.x, 14), COL_PANEL)
	o.draw_rect(Rect2(0, 14, size.x, 1), Color(COL_WARN, 0.6))
	PixelFont.draw(o, "FOGTOWN", Vector2(6, 3), COL_WARN, 2)
	for t in _tabs:
		var r: Rect2 = t.rect
		var on: bool = t.tab == tab
		var hover: bool = not TouchControls.active and r.has_point(_cursor)
		if on:
			o.draw_rect(r, Color(COL_WARN, 0.16))
			o.draw_rect(Rect2(r.position.x, 13, r.size.x, 2), COL_WARN)
		elif hover:
			o.draw_rect(r, Color(COL_TEXT, 0.08))
		var label: String = t.label if TouchControls.active else "%s %s" % [t.key, t.label]
		var lx := r.position.x + (r.size.x - PixelFont.width(label)) / 2.0
		if not TouchControls.active:
			PixelFont.draw(o, t.key, Vector2(lx, 5), Color(COL_DIM, 0.8))
			PixelFont.draw(o, t.label, Vector2(lx + 8, 5), COL_TEXT if on else COL_DIM)
		else:
			PixelFont.draw(o, label, Vector2(lx, 5), COL_TEXT if on else COL_DIM)
	var clock := "DAY %d  %s" % [WorldClock.day, WorldClock.text()]
	var right := size.x - 8
	if tab == 0:
		var zoom_text := "ZOOM %dX" % int(_zoom())
		PixelFont.draw(o, zoom_text, Vector2(right - PixelFont.width(zoom_text), 5), COL_DIM)
		right -= PixelFont.width(zoom_text) + 12
	PixelFont.draw(o, clock, Vector2(right - PixelFont.width(clock), 5), COL_TEXT)
	o.draw_rect(Rect2(0, size.y - 11, size.x, 11), COL_PANEL)
	var help := "DRAG MOVE   TAP SET MARKER (TAP IT TO CLEAR)   + - ZOOM   X CLOSE" if TouchControls.active \
			else "WASD MOVE   WHEEL ZOOM   CLICK SET MARKER   RIGHT CLICK CLEAR   SPACE YOU   TAB CLOSE"
	if tab == 1:
		help = "DRAG TO TURN HIM   X CLOSE" if TouchControls.active else "1 MAP   2 CHARACTER   A D OR DRAG TO TURN HIM   TAB CLOSE"
	PixelFont.draw_centered(o, help, size.x / 2.0, size.y - 8, COL_DIM)


func _draw_legend(size: Vector2) -> void:
	var o := _overlay
	var rows: Array = []
	var seen := {}
	for s in CityMap.spots:
		if not seen.has(s.kind):
			seen[s.kind] = true
			rows.append(s.kind)
	var extra := ["mark", "you", "car", "enemy", "spirit", "job"]
	var h := 12.0 + (rows.size() + extra.size()) * 9.0
	var w := LEGEND_W - 6.0
	var pos := Vector2(6, size.y - 15 - h)
	o.draw_rect(Rect2(pos, Vector2(w, h)), COL_PANEL)
	o.draw_rect(Rect2(pos, Vector2(w, 1)), Color(COL_WARN, 0.6))
	PixelFont.draw(o, "LEGEND", pos + Vector2(5, 4), COL_WARN)
	var y := pos.y + 15
	for k in rows:
		CityMap.draw_icon(o, k, Vector2(pos.x + 9, y + 2))
		PixelFont.draw(o, CityMap.icon_name(k), Vector2(pos.x + 18, y), COL_TEXT)
		y += 9
	for k in extra:
		var at := Vector2(pos.x + 9, y + 2)
		match k:
			"mark":
				CityMap.draw_icon(o, "mark", at)
				PixelFont.draw(o, "YOUR MARKER", Vector2(pos.x + 18, y), COL_TEXT)
			"you":
				CityMap.draw_arrow(o, at, Vector2(0, -1), COL_WARN)
				PixelFont.draw(o, "YOU", Vector2(pos.x + 18, y), COL_TEXT)
			"car":
				CityMap.draw_car(o, at, Vector2(1, 0), COL_DIM, 1.2)
				PixelFont.draw(o, "CAR", Vector2(pos.x + 18, y), COL_TEXT)
			"enemy":
				CityMap.draw_blip(o, at, COL_ENEMY)
				PixelFont.draw(o, "GANGSTER", Vector2(pos.x + 18, y), COL_TEXT)
			"spirit":
				CityMap.draw_blip(o, at, COL_SPIRIT)
				PixelFont.draw(o, "SPIRIT", Vector2(pos.x + 18, y), COL_TEXT)
			"job":
				CityMap.draw_diamond(o, at, COL_CASH)
				PixelFont.draw(o, "JOB TARGET", Vector2(pos.x + 18, y), COL_TEXT)
		y += 9


## Desktop pointer: a small cross with a gap, like the aim crosshair.
func _draw_cursor(c: Vector2) -> void:
	var o := _overlay
	var sh := Color(0, 0, 0, 0.7)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var a: Vector2 = c + d * 2
		var b: Vector2 = c + d * 5
		var r := Rect2(a.min(b), (b - a).abs() + Vector2.ONE)
		o.draw_rect(Rect2(r.position + Vector2.ONE, r.size), sh)
		o.draw_rect(r, COL_TEXT)
	o.draw_rect(Rect2(c, Vector2.ONE), CityMap.COL_MARK)
