extends Control
## Pause menu in the retro HUD style. Opens with Esc, and also whenever the
## game loses the mouse while playing (in a browser, Esc frees the mouse
## before the game even sees the key). Pauses the game tree while open.
## Mouse: hover and click. Keyboard: W/S or arrows to move, A/D or arrows
## to change a value, Enter/Space to choose, Esc to resume from any page.

signal started                  # first click on the title screen

const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_PANEL := Color(0.04, 0.04, 0.05, 0.85)
const ROW_H := 16.0
const TOUCH_CONTROLS := [
	["LEFT THUMB", "MOVE (PUSH FAR TO RUN)"], ["RIGHT SWIPE", "LOOK AROUND"],
	["FIRE", "SHOOT (SLIDE TO AIM)"], ["AIM", "AIM (HOLD OR TAP)"], ["RELOAD", "RELOAD"], ["GUN", "WEAPON WHEEL (SLIDE OR TAP)"],
	["JUMP", "JUMP"], ["CROUCH", "CROUCH ON / OFF"], ["E", "TALK / ORDER / CAR / BIKE"],
	["EAT / DROP", "WHEN HOLDING FOOD"], ["1 2 BACK", "SHOP AND JOB MENUS"], ["GAS / PEDAL", "ACCELERATE (CAR / BIKE)"],
	["< >  BRAKE", "STEER / BRAKE AND REVERSE"], ["HAND BRAKE", "HANDBRAKE (BIKE: BELL)"],
	["II / MINIMAP", "PAUSE / CITY MAP"],
]

var player: Node3D
var is_started := false          # past the title screen
var is_open := false

var _page := "main"
var _sel := 0
var _rows: Array = []           # [{label, kind, rect}]
var _resume_wait := 0.0         # waiting for the browser to give the mouse back
var _hint := ""
var _esc_resume := false        # the last resume came from Esc, not a click
var _fs_shown := false          # fullscreen state last drawn, to spot the browser leaving it


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameSettings.load_settings()
	visible = false


func _process(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not is_started:
		if captured or (TouchControls.active and TouchControls.touched):
			is_started = true
			started.emit()
		return
	if _resume_wait > 0.0:
		_resume_wait -= delta
		if captured:
			_resume_wait = 0.0
		elif _resume_wait <= 0.0:
			if _esc_resume:
				# Browsers only hand the mouse back on a click, not on Esc:
				# one click anywhere finishes the resume.
				_open()
				_page = "click"
			else:
				_hint = "CLICK RESUME AGAIN"
				_open()
		return
	if not is_open and not TouchControls.playing() and not _player_dead():
		_open()
	if is_open:
		# Leaving fullscreen with the browser's own Esc or F11 turns the setting off.
		var fs := GameSettings.is_fullscreen()
		if fs != _fs_shown:
			_fs_shown = fs
			if GameSettings.fullscreen != fs:
				GameSettings.fullscreen = fs
				GameSettings.save()
		queue_redraw()


func _player_dead() -> bool:
	return player != null and player.get("dead") == true


func _open() -> void:
	is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page = "main"
	_sel = 0
	_fs_shown = GameSettings.is_fullscreen()
	queue_redraw()


func _resume(from_esc := false) -> void:
	is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	_hint = ""
	_esc_resume = from_esc
	if TouchControls.active:
		return
	# Must happen inside the click/key handler: browsers only hand the mouse
	# back during a user gesture (and refuse for about a second after Esc).
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_resume_wait = 0.4


func _input(event: InputEvent) -> void:
	if not is_started:
		return
	if not is_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and not _player_dead():
			_open()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		var i := _row_at(event.position)
		if i >= 0 and i != _sel:
			_sel = i
			queue_redraw()
	elif event is InputEventMouseButton and _page == "click":
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_resume()
	elif event is InputEventMouseButton and not event.pressed and TouchControls.active:
		# Phones only allow fullscreen when the finger lifts, not when it lands.
		var i := _row_at(event.position)
		if i >= 0 and i == _sel and _rows[i].id == "fullscreen":
			_change("fullscreen", 1)
	elif event is InputEventMouseButton and event.pressed:
		var pos: Vector2 = event.position   # taps on phones move no mouse first
		var i := _row_at(pos)
		if i < 0:
			return
		_sel = i
		var row: Dictionary = _rows[i]
		if row.id == "fullscreen" and TouchControls.active:
			return                      # switched on release, above
		if row.kind == "value":
			# Left half of the value box lowers, right half raises.
			var r: Rect2 = row.rect
			_change(row.id, -1 if pos.x < r.position.x + r.size.x * 0.75 else 1)
		else:
			_activate(row.id)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ESCAPE:
				if not event.echo:
					if _page == "click":
						_page = "main"      # Esc again: the full pause menu
						_sel = 0
					else:
						_resume(true)
			KEY_UP, KEY_W:
				if _rows.is_empty():
					return
				_sel = posmod(_sel - 1, _rows.size())
			KEY_DOWN, KEY_S:
				if _rows.is_empty():
					return
				_sel = posmod(_sel + 1, _rows.size())
			KEY_LEFT, KEY_A:
				if not _rows.is_empty() and _rows[_sel].kind == "value":
					_change(_rows[_sel].id, -1)
			KEY_RIGHT, KEY_D:
				if not _rows.is_empty() and _rows[_sel].kind == "value":
					_change(_rows[_sel].id, 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _page == "click":
					_resume()
				elif not event.echo:
					if _rows[_sel].kind == "value":
						_change(_rows[_sel].id, 1)
					else:
						_activate(_rows[_sel].id)
		queue_redraw()


func _back() -> void:
	if _page == "main":
		_resume()
	else:
		_page = "main"
		_sel = 0
		queue_redraw()


func _activate(id: String) -> void:
	match id:
		"resume":
			_resume()
		"settings":
			_page = "settings"
			_sel = 0
		"controls":
			_page = "controls"
			_sel = 0
		"restart":
			get_tree().paused = false
			if not TouchControls.active:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_tree().reload_current_scene()
		"back":
			_back()
	queue_redraw()


func _change(id: String, dir: int) -> void:
	match id:
		"sens":
			GameSettings.mouse_sensitivity = clampf(snappedf(GameSettings.mouse_sensitivity + dir * 0.25, 0.25), 0.25, 2.5)
		"invert":
			GameSettings.invert_y = not GameSettings.invert_y
		"volume":
			GameSettings.volume = clampf(snappedf(GameSettings.volume + dir * 0.1, 0.1), 0.0, 1.0)
			GameSettings.apply()
			Sfx.play(self, "click")
		"movement":
			GameSettings.movement = posmod(GameSettings.movement + dir, 3)
		"effects":
			GameSettings.effects = clampf(snappedf(GameSettings.effects + dir * 0.1, 0.1), 0.0, 1.0)
			GameSettings.apply()
			Sfx.play(self, "click")
		"ambience":
			GameSettings.ambience = clampf(snappedf(GameSettings.ambience + dir * 0.1, 0.1), 0.0, 1.0)
			GameSettings.apply()
		"units":
			GameSettings.speed_kmh = not GameSettings.speed_kmh
		"fps":
			GameSettings.show_fps = not GameSettings.show_fps
		"fullscreen":
			GameSettings.fullscreen = not GameSettings.is_fullscreen()
			GameSettings.set_fullscreen(GameSettings.fullscreen)
	GameSettings.save()
	queue_redraw()


func _row_at(p: Vector2) -> int:
	for i in _rows.size():
		if (_rows[i].rect as Rect2).grow(1).has_point(p):
			return i
	return -1


# --- drawing -------------------------------------------------------------------
func _px(r: Rect2, c: Color) -> void:
	draw_rect(Rect2(r.position.round(), r.size.round()), c)


func _draw() -> void:
	if not is_open:
		return
	var size := get_viewport_rect().size
	_px(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.02, 0.55))
	# Scanlines over the frozen frame, for the retro feel.
	for y in range(0, int(size.y), 3):
		_px(Rect2(0, y, size.x, 1), Color(0, 0, 0, 0.18))
	var cx := size.x / 2.0
	_rows.clear()
	if _page == "click":
		var box := Rect2(cx - 90, size.y / 2.0 - 22, 180, 44)
		_px(box, COL_PANEL)
		_px(Rect2(box.position, Vector2(box.size.x, 1)), COL_WARN)
		_px(Rect2(box.position + Vector2(0, box.size.y - 1), Vector2(box.size.x, 1)), COL_WARN)
		PixelFont.draw_centered(self, "CLICK TO PLAY", cx, box.position.y + 10, COL_WARN, 2)
		PixelFont.draw_centered(self, "ESC FOR MENU", cx, box.position.y + 30, COL_DIM)
		return
	var show_fs := _page == "settings" and GameSettings.fullscreen_available()
	var h := 180.0
	if _page == "settings":
		h = 246.0 if show_fs else 230.0   # preview: + MOVEMENT row
	var panel := Rect2(cx - 110, minf(46.0, size.y - h - 8.0), 220, h)
	_px(panel, COL_PANEL)
	_px(Rect2(panel.position, Vector2(panel.size.x, 1)), COL_WARN)
	_px(Rect2(panel.position + Vector2(0, panel.size.y - 1), Vector2(panel.size.x, 1)), COL_WARN)
	var title: String = {"main": "PAUSED", "settings": "SETTINGS", "controls": "CONTROLS"}[_page]
	PixelFont.draw_centered(self, title, cx, panel.position.y + 10, COL_WARN, 3)
	var y := panel.position.y + 40
	match _page:
		"main":
			for item in [["resume", "RESUME"], ["settings", "SETTINGS"], ["controls", "CONTROLS"], ["restart", "RESTART"]]:
				_button(item[0], item[1], cx, y)
				y += ROW_H
			if _hint != "":
				PixelFont.draw_centered(self, _hint, cx, panel.end.y - 12, COL_WARN)
			else:
				PixelFont.draw_centered(self, "TAP RESUME TO PLAY" if TouchControls.active else "ESC TO RESUME", cx, panel.end.y - 12, COL_DIM)
		"settings":
			_value("sens", "LOOK SPEED" if TouchControls.active else "MOUSE SPEED", "%d%%" % roundi(GameSettings.mouse_sensitivity * 100), panel, y)
			y += ROW_H
			_value("invert", "INVERT Y", "ON" if GameSettings.invert_y else "OFF", panel, y)
			y += ROW_H
			_value("volume", "VOLUME", "%d%%" % roundi(GameSettings.volume * 100), panel, y)
			y += ROW_H
			_value("effects", "EFFECTS", "%d%%" % roundi(GameSettings.effects * 100), panel, y)
			y += ROW_H
			_value("ambience", "AMBIENCE", "%d%%" % roundi(GameSettings.ambience * 100), panel, y)
			y += ROW_H
			_value("units", "SPEED UNITS", "KM/H" if GameSettings.speed_kmh else "MPH", panel, y)
			y += ROW_H
			_value("fps", "SHOW FPS", "ON" if GameSettings.show_fps else "OFF", panel, y)
			y += ROW_H
			_value("movement", "MOVEMENT", GameSettings.MOVE_STYLES[GameSettings.movement], panel, y)
			y += ROW_H
			if show_fs:
				_value("fullscreen", "FULLSCREEN", "ON" if GameSettings.is_fullscreen() else "OFF", panel, y)
				y += ROW_H
			y += 6
			_button("back", "BACK", cx, y)
			PixelFont.draw_centered(self, "TAP < OR > TO CHANGE" if TouchControls.active else "CLICK OR LEFT/RIGHT TO CHANGE", cx, panel.end.y - 12, COL_DIM)
		"controls":
			var lines := TOUCH_CONTROLS if TouchControls.active else [
				["WASD", "MOVE"], ["SHIFT", "RUN"], ["SPACE", "JUMP / HANDBRAKE / BIKE BELL"], ["C / CTRL", "CROUCH"],
				["RIGHT MOUSE", "AIM (HOLD OR TAP) / DROP FOOD"], ["LEFT MOUSE", "SHOOT / EAT FOOD"], ["R", "RELOAD"],
				["Q", "WEAPON WHEEL (HOLD)"], ["1-4 / WHEEL", "GUN 1, GUN 2, MEDKIT, FISTS"],
				["E", "TALK / ORDER / PICK UP / CAR / BIKE"], ["G", "DROP FOOD OR GUN"],
				["ESC / TAB", "PAUSE / CITY MAP"], ["F3", "INPUT DEBUG"], ["F7", "MOVEMENT STYLE"],
			]
			var ly := panel.position.y + 36
			for l in lines:
				PixelFont.draw(self, l[0], Vector2(panel.position.x + 16, ly), COL_DIM)
				PixelFont.draw(self, l[1], Vector2(panel.position.x + 92, ly), COL_TEXT)
				ly += 9
			_button("back", "BACK", cx, panel.end.y - 22)
	_sel = clampi(_sel, 0, maxi(_rows.size() - 1, 0))


func _button(id: String, label: String, cx: float, y: float) -> void:
	var i := _rows.size()
	var w := PixelFont.width(label, 2)
	var r := Rect2(cx - 70, y - 3, 140, 14)
	var sel := i == _sel
	if sel:
		_px(r, Color(COL_WARN, 0.18))
		PixelFont.draw(self, ">", Vector2(r.position.x + 6, y), COL_WARN, 2)
	PixelFont.draw(self, label, Vector2(roundf(cx - w / 2.0), y), COL_WARN if sel else COL_TEXT, 2)
	_rows.append({"id": id, "kind": "button", "rect": r})


func _value(id: String, label: String, value: String, panel: Rect2, y: float) -> void:
	var i := _rows.size()
	var sel := i == _sel
	var r := Rect2(panel.position.x + 8, y - 3, panel.size.x - 16, 14)
	if sel:
		_px(r, Color(COL_WARN, 0.18))
	PixelFont.draw(self, label, Vector2(r.position.x + 6, y + 2), COL_WARN if sel else COL_TEXT)
	var text := "< %s >" % value
	PixelFont.draw(self, text, Vector2(r.end.x - 6 - PixelFont.width(text, 2), y), COL_WARN if sel else COL_TEXT, 2)
	_rows.append({"id": id, "kind": "value", "rect": r})
