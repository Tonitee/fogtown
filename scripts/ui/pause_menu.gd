extends Control
## Pause menu in the clean style: the frozen game blurred behind a
## left-aligned list. Opens with Esc, and also whenever the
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(BlurBackdrop.new(0.5, 3.0))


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
	if not is_open and not TouchControls.playing() and not _player_dead() and not _menu_frees_mouse():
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


## A shop menu that works with the mouse (the clothes store) frees it on
## purpose: that's not the browser's Esc.
func _menu_frees_mouse() -> bool:
	var m: Node = player.get("menu") if player != null else null
	return m != null and m.has_method("menu_frees_mouse") and m.menu_frees_mouse()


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
			_change(row.id, -1 if pos.x < r.end.x - 35.0 else 1)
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
		"new_game":
			_page = "new_game"
			_sel = 1                     # NO, KEEP PLAYING is the safe default
		"new_game_yes":
			get_tree().paused = false
			if not TouchControls.active:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			SaveGame.new_game(get_tree())
		"quit":
			get_tree().call_group("save_game", "save_now")
			get_tree().quit()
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
		"graphics":
			Graphics.set_quality(Graphics.HIGH if GameSettings.graphics_low else Graphics.LOW)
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
## Everything in UIKit's fine units; row rects are stored in game pixels for
## the mouse and taps.
const LIST_X := 150.0


func _draw() -> void:
	if not is_open:
		return
	var size := UIKit.begin(self)
	UIKit.hgrad(self, Rect2(0, 0, 900, size.y), 0.45, 0.0)
	_rows.clear()
	if _page == "click":
		var cy := size.y / 2.0
		UIKit.text(self, Vector2(size.x / 2.0, cy), "CLICK TO PLAY", 64, Color(1, 1, 1, 0.97), 0, 500, 3)
		UIKit.text(self, Vector2(size.x / 2.0, cy + 50), "ESC FOR MENU", 24, UIKit.DIM, 0, 600, 3)
		_rows.append({"id": "resume", "kind": "button", "rect": Rect2(Vector2.ZERO, size / UIKit.K)})
		UIKit.end(self)
		return
	var x := LIST_X
	var top := minf(250.0, size.y * 0.23)
	var title: String = {"main": "PAUSED", "settings": "SETTINGS", "controls": "CONTROLS", "new_game": "NEW GAME"}[_page]
	UIKit.text(self, Vector2(x, top), title, 26, UIKit.YEL, -1, 600, 5)
	# time and money, top right
	UIKit.text(self, Vector2(size.x - LIST_X, top), "DAY %d   %s" % [WorldClock.day, WorldClock.text()], 28, UIKit.TEXT, 1, 500, 2)
	if player:
		UIKit.text(self, Vector2(size.x - LIST_X, top + 58), "$%d" % player.cash, 40, UIKit.TEXT, 1, 600)
	var y := top + 110.0
	match _page:
		"main":
			var items := [["resume", "RESUME"], ["settings", "SETTINGS"], ["controls", "CONTROLS"], ["new_game", "NEW GAME"]]
			# Desktop builds (Windows, Steam) need a way out; a browser tab just closes.
			if OS.has_feature("pc"):
				items.append(["quit", "QUIT GAME"])
			for item in items:
				_button(item[0], item[1], x, y)
				y += 92.0
			if _hint != "":
				UIKit.text(self, Vector2(x, y + 30), _hint, 26, UIKit.YEL, -1, 600, 3)
			if TouchControls.active:
				UIKit.text(self, Vector2(x, size.y - 92), "TAP RESUME TO PLAY", 24, UIKit.DIM, -1, 600, 3)
			else:
				UIKit.hints(self, x, size.y - 130, [["ESC", "RESUME"], ["W S", "CHOOSE"], ["ENTER", "SELECT"]])
			UIKit.text(self, Vector2(size.x - LIST_X, size.y - 92), "PROGRESS SAVES AUTOMATICALLY", 24, UIKit.DIM, 1, 600, 3)
		"new_game":
			UIKit.text(self, Vector2(x, y - 10), "START OVER FROM DAY 1?", 38, UIKit.TEXT, -1, 500, 2)
			UIKit.text(self, Vector2(x, y + 44), "CASH, GUNS, CLOTHES, STATS AND JOBS ARE LOST. SETTINGS STAY.", 24, UIKit.DIM, -1, 600, 3)
			_button("new_game_yes", "YES, START OVER", x, y + 170, 48)
			_button("back", "NO, KEEP PLAYING", x, y + 250, 48)
		"settings":
			var rows := [
				["sens", "LOOK SPEED" if TouchControls.active else "MOUSE SPEED", "%d%%" % roundi(GameSettings.mouse_sensitivity * 100)],
				["invert", "INVERT Y", "ON" if GameSettings.invert_y else "OFF"],
				["volume", "VOLUME", "%d%%" % roundi(GameSettings.volume * 100)],
				["effects", "EFFECTS", "%d%%" % roundi(GameSettings.effects * 100)],
				["ambience", "AMBIENCE", "%d%%" % roundi(GameSettings.ambience * 100)],
				["units", "SPEED UNITS", "KM/H" if GameSettings.speed_kmh else "MPH"],
				["fps", "SHOW FPS", "ON" if GameSettings.show_fps else "OFF"],
				["graphics", "GRAPHICS", "LOW" if GameSettings.graphics_low else "HIGH"],
				["movement", "MOVEMENT", GameSettings.MOVE_STYLES[GameSettings.movement]],
			]
			if GameSettings.fullscreen_available():
				rows.append(["fullscreen", "FULLSCREEN", "ON" if GameSettings.is_fullscreen() else "OFF"])
			var step := minf(62.0, (size.y - y - 260.0) / rows.size())
			for r in rows:
				_value(r[0], r[1], r[2], x, y)
				y += step
			y += 30.0
			_button("back", "BACK", x, y + 30, 40)
			if TouchControls.active:
				UIKit.text(self, Vector2(x, size.y - 92), "TAP THE LEFT OR RIGHT OF A VALUE TO CHANGE IT", 24, UIKit.DIM, -1, 600, 3)
			else:
				UIKit.hints(self, x, size.y - 130, [["A D", "CHANGE"], ["W S", "CHOOSE"], ["ESC", "RESUME"]])
		"controls":
			var lines := TOUCH_CONTROLS if TouchControls.active else [
				["WASD", "MOVE"], ["SHIFT", "RUN"], ["SPACE", "JUMP / HANDBRAKE / BIKE BELL"], ["C / CTRL", "CROUCH"],
				["RIGHT MOUSE", "AIM (HOLD OR TAP) / DROP FOOD"], ["LEFT MOUSE", "SHOOT / EAT FOOD"], ["R", "RELOAD"],
				["Q", "WEAPON WHEEL (HOLD)"], ["1-4 / WHEEL", "GUN 1, GUN 2, MEDKIT, FISTS"],
				["E", "TALK / ORDER / PICK UP / CAR / BIKE"], ["G", "DROP FOOD OR GUN / THROW A BOTTLE (FISTS)"],
				["V", "PISTOL SUPPRESSOR ON / OFF"], ["SHIFT + E", "KICK A DOOR IN (AT A RUN)"],
				["ESC / TAB", "PAUSE / CITY MAP"], ["F3", "INPUT DEBUG"], ["F7", "MOVEMENT STYLE (A / B / C)"],
			]
			var per := ceili(lines.size() / 2.0)
			var step := minf(52.0, (size.y - y - 260.0) / per)
			for i in lines.size():
				var col := i / per
				var lx := x + col * minf(820.0, size.x * 0.45)
				var ly := y + (i % per) * step
				UIKit.keycap(self, Vector2(lx, ly - 28), lines[i][0], 20, Color(1, 1, 1, 0.7), 36.0)
				UIKit.text(self, Vector2(lx + 230, UIKit.mid(ly - 10, 26)), lines[i][1], 26, UIKit.TEXT, -1, 500, 2)
			_button("back", "BACK", x, y + per * step + 50, 40)
	_sel = clampi(_sel, 0, maxi(_rows.size() - 1, 0))
	UIKit.end(self)


func _button(id: String, label: String, x: float, y: float, size := 64) -> void:
	var i := _rows.size()
	var sel := i == _sel
	var w := UIKit.width(label, size, 500, 2)
	if sel:
		UIKit.rrect(self, Rect2(x - 26, y - size * 0.72, 4, size * 0.75), 2.0, UIKit.YEL)
	UIKit.text(self, Vector2(x, y), label, size, Color(1, 1, 1, 0.98 if sel else 0.45), -1, 500, 2)
	var r := Rect2(x - 30, y - size * 0.85, maxf(w + 60, 420), size * 1.1)
	_rows.append({"id": id, "kind": "button", "rect": Rect2(r.position / UIKit.K, r.size / UIKit.K)})


## A setting: its name, then "< value >" further right.
func _value(id: String, label: String, value: String, x: float, y: float) -> void:
	var i := _rows.size()
	var sel := i == _sel
	var a := 0.98 if sel else 0.5
	if sel:
		UIKit.rrect(self, Rect2(x - 26, y - 30, 4, 34), 2.0, UIKit.YEL)
	UIKit.text(self, Vector2(x, y), label, 38, Color(1, 1, 1, a), -1, 500, 2)
	var vx := x + 560.0
	UIKit.icon(self, "left", Vector2(vx, y - 13), 26, Color(1, 1, 1, a * 0.8), 2.0)
	UIKit.text(self, Vector2(vx + 110, y), value, 38, Color(UIKit.YEL, 1.0) if sel else Color(1, 1, 1, a), 0, 600, 1)
	UIKit.icon(self, "right", Vector2(vx + 220, y - 13), 26, Color(1, 1, 1, a * 0.8), 2.0)
	var r := Rect2(x - 30, y - 44, vx + 250 - x, 58)
	_rows.append({"id": id, "kind": "value", "rect": Rect2(r.position / UIKit.K, r.size / UIKit.K)})
