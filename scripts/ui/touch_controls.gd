class_name TouchControls
extends Control
## On-screen controls for phones and tablets, drawn in the HUD's retro style.
## Left side: a fixed move stick (push it all the way to run). Right side:
## swipe to look, plus buttons that change with what you are doing (on foot,
## holding food, in a shop menu, driving, dead).
## In a car or on a bike the stick turns into two steering arrows, and the
## fire button becomes the accelerator (GAS / PEDAL) with BRAKE beside it.
## Shown only on touch devices: on from the start in mobile browsers, switched
## on by the first touch anywhere else, and off again when a keyboard key or
## a real mouse click comes in.
## Buttons mostly send the same key presses the keyboard would, so the game
## code doesn't need a second path for them.

## Synthetic key events carry this tag so they don't count as a keyboard.
## (They keep device 0: actions made in code only match that device.)
const TAG := &"touch_button"
const STICK_RANGE := 36.0        # HUD pixels from centre to full tilt
const STICK_KNOB := 14.0         # radius of the thumb knob
const RUN_TILT := 0.92           # stick pushed this far = run
const STICK_GRAB := 62.0         # a touch this close to the stick's centre grabs it
const ARROW_R := 22.0            # steering arrows (car and bike)
const DRIVE_IDS := ["gas", "pedal", "brake_rev", "steer_l", "steer_r", "handbrake"]
const MAX_LOOK_STEP := 24.0      # HUD pixels per event; stray spikes are cut to this
const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_FOOD := Color(0.86, 0.6, 0.22)
const COL_FILL := Color(0.05, 0.05, 0.06, 0.45)
const COL_FILL_DOWN := Color(0.45, 0.33, 0.08, 0.6)

static var active := false
## A finger has touched the screen at least once (starts the game on the title).
static var touched := false

var player: Node3D
var pause_menu: Control
var wheel: WeaponWheel

var _buttons: Array = []         # this frame's layout: [{id, pos, r, label, scale, col}]
var _held := {}                  # finger index -> button id
var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _look_finger := -1          # the one finger turning the camera
var _last_pos := {}              # finger index -> last position seen
var _crouch_on := false
var _wheel_finger := -1          # finger that opened the weapon wheel from GUN
var _wheel_origin := Vector2.ZERO
var _last_touch_ms := -100000


## True when the game should take input: mouse captured, or playing by touch.
static func playing() -> bool:
	return active or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if OS.get_environment("FOG_TOUCH") == "1":
		mobile = true
	active = mobile and (DisplayServer.is_touchscreen_available() or OS.get_environment("FOG_TOUCH") == "1")


func _process(_delta: float) -> void:
	var paused := get_tree().paused
	visible = active and not paused
	if paused or not active:
		_release_all()
	elif player:
		_buttons = _layout(get_viewport_rect().size)
		if player.get("vehicle") != null or player.get("bike") != null or player.dead:
			_set_crouch(false)
		_drop_stale()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all()


# --- switching between touch and keyboard/mouse -------------------------------------
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_last_touch_ms = Time.get_ticks_msec()
		if not active:
			active = true
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event is InputEventScreenTouch and event.pressed:
			touched = true
		elif event is InputEventScreenTouch:
			GameSettings.start_fullscreen()   # phones allow fullscreen when a finger lifts
		if get_tree().paused:
			return                      # the pause menu reads the taps as clicks
		if pause_menu and not pause_menu.is_started:
			return                      # this tap only leaves the title screen
		_touch(event)
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event is InputEventKey and event.pressed and not event.has_meta(TAG):
		active = false
	elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION \
			and Time.get_ticks_msec() - _last_touch_ms > 800:
		active = false


# --- fingers ---------------------------------------------------------------------------
func _touch(event: InputEvent) -> void:
	var i: int = event.index
	var pos: Vector2 = event.position
	if event is InputEventScreenTouch:
		if event.pressed:
			_finger_down(i, pos)
		else:
			_finger_up(i)
		return
	# Drag. Movement is measured from our own last position for this finger:
	# the browser's `relative` can carry a big leftover jump on a new touch.
	var last: Vector2 = _last_pos.get(i, pos)
	_last_pos[i] = pos
	if i == _stick_finger:
		_stick_vec = ((pos - _stick_origin) / STICK_RANGE).limit_length(1.0)
		_apply_stick()
	elif i == _wheel_finger:
		if wheel:
			wheel.touch_drag(pos - _wheel_origin)
	elif i == _look_finger:
		var d := (pos - last).limit_length(MAX_LOOK_STEP)
		if player and player.has_method("touch_look"):
			player.touch_look(d)


func _finger_down(i: int, pos: Vector2) -> void:
	_last_pos[i] = pos
	if wheel and WeaponWheel.open and _wheel_finger < 0 and _button_at(pos).get("id", "") != "swap":
		if wheel.touch_tap(pos):
			return
	var b := _button_at(pos)
	if not b.is_empty():
		_held[i] = b.id
		_press(b.id, true)
		# Sliding the thumb on FIRE also looks, unless another finger already is.
		if b.id == "fire" and _look_finger < 0:
			_look_finger = i
		if b.id == "swap" and WeaponWheel.open:
			_wheel_finger = i
			_wheel_origin = pos
		return
	_stick_origin = _stick_home(get_viewport_rect().size)
	if pos.distance_to(_stick_origin) <= STICK_GRAB and _stick_finger < 0 and not player.dead and _stick_shown():
		_stick_finger = i
		_stick_vec = ((pos - _stick_origin) / STICK_RANGE).limit_length(1.0)
		_apply_stick()
	else:
		# One finger steers the camera at a time; the newest one takes over.
		_look_finger = i


func _finger_up(i: int) -> void:
	if _held.has(i):
		_press(_held[i], false)
		_held.erase(i)
	if i == _stick_finger:
		_stick_finger = -1
		_stick_vec = Vector2.ZERO
		_apply_stick()
	if i == _look_finger:
		_look_finger = -1
	if i == _wheel_finger:
		_wheel_finger = -1
		if wheel:
			wheel.touch_release()
	_last_pos.erase(i)


func _release_all() -> void:
	for i in _held.keys():
		_press(_held[i], false)
	_held.clear()
	_look_finger = -1
	_wheel_finger = -1
	_last_pos.clear()
	if _stick_finger >= 0 or _stick_vec != Vector2.ZERO:
		_stick_finger = -1
		_stick_vec = Vector2.ZERO
		_apply_stick()


## Getting in or out swaps the stick for the arrows (and back): let go of
## whatever the old controls were holding, so the car doesn't pull away on
## its own or the hero doesn't keep walking.
func _drop_stale() -> void:
	if _stick_finger >= 0 and not _stick_shown():
		_stick_finger = -1
		_stick_vec = Vector2.ZERO
		_apply_stick()
	for i in _held.keys():
		var id: String = _held[i]
		if id in DRIVE_IDS and not _buttons.any(func(b): return b.id == id):
			_press(id, false)
			_held.erase(i)


func _apply_stick() -> void:
	var v := _stick_vec
	_axis("move_right", maxf(v.x, 0.0))
	_axis("move_left", maxf(-v.x, 0.0))
	_axis("move_back", maxf(v.y, 0.0))
	_axis("move_forward", maxf(-v.y, 0.0))
	_axis("run", 1.0 if v.length() >= RUN_TILT else 0.0)


func _axis(action: String, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _button_at(pos: Vector2) -> Dictionary:
	for b in _buttons:
		# A little extra reach around each button: thumbs are blunt.
		if pos.distance_to(b.pos) <= b.r + 4.0:
			return b
	return {}


# --- what each button does ---------------------------------------------------------------
func _press(id: String, down: bool) -> void:
	match id:
		"fire":
			player.touch_fire(down)
		"aim":
			player.touch_aim(down)
		"jump", "handbrake", "bell":
			_key(KEY_SPACE, down)
		"crouch":
			if down:
				_set_crouch(not _crouch_on)
		"reload":
			_tap(KEY_R, down)
		"swap":
			if down and wheel:
				wheel.touch_open()
		"gas":
			_axis("move_forward", 1.0 if down else 0.0)
		"pedal":
			# the pedal button pedals hard, like the stick pushed all the way
			_axis("move_forward", 1.0 if down else 0.0)
			_axis("run", 1.0 if down else 0.0)
		"brake_rev":
			_axis("move_back", 1.0 if down else 0.0)
		"steer_l":
			_axis("move_left", 1.0 if down else 0.0)
		"steer_r":
			_axis("move_right", 1.0 if down else 0.0)
		"interact", "back", "exit":
			_tap(KEY_E, down)
		"eat":
			player.touch_fire(down)
		"drop":
			_tap(KEY_G, down)
		"menu1":
			_tap(KEY_1, down)
		"menu2":
			_tap(KEY_2, down)
		"menu3":
			_tap(KEY_3, down)
		"menu4":
			_tap(KEY_4, down)
		"menu5":
			_tap(KEY_5, down)
		"pause":
			_tap(KEY_ESCAPE, down)
		"map":
			_tap(KEY_TAB, down)


func _set_crouch(on: bool) -> void:
	if on == _crouch_on:
		return
	_crouch_on = on
	if on:
		Input.action_press("crouch")
	else:
		Input.action_release("crouch")


## One-shot keys fire on touch down, so they feel instant.
func _tap(key: Key, down: bool) -> void:
	if down:
		_key(key, true)
		_key(key, false)


func _key(key: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.set_meta(TAG, true)
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = down
	Input.parse_input_event(ev)


# --- layout --------------------------------------------------------------------------------
## Buttons for the current situation, in HUD pixels. Positions hug the bottom
## right corner and stay clear of the ammo box, health and cash.
func _layout(size: Vector2) -> Array:
	var out: Array = []
	var w := size.x
	var h := size.y
	out.append(_btn("pause", Vector2(w - 16, 30), 9, "", 1, COL_DIM))
	if player.dead or pause_menu == null or not pause_menu.is_started:
		return out
	# a tap on the minimap opens the city map (the minimap draws itself)
	if not player.scoped():
		out.append(_btn("map", Minimap.CENTER, Minimap.RADIUS, "", 1, COL_DIM))
	var fire := Vector2(w - 34, h - 60)
	var aim := Vector2(w - 80, h - 46)
	var jump := Vector2(w - 74, h - 92)
	var crouch := Vector2(w - 122, h - 50)
	var reload := Vector2(w - 30, h - 106)
	var swap := Vector2(w - 26, h - 140)
	var interact := Vector2(w - 116, h - 94)
	if player.menu:
		var entries: Array = player.menu.menu_entries()
		var count := mini(entries.size(), 5)
		var y := h * 0.5 - 30 - (count - 2) * 17
		for n in count:
			out.append(_btn("menu%d" % (n + 1), Vector2(w - 26, y + n * 34), 14, str(entries[n].key), 2, COL_TEXT))
		out.append(_btn("back", Vector2(w - 26, y + count * 34), 12, "BACK", 1, COL_DIM))
		return out
	# Driving and riding: arrows steer on the left; on the right the big
	# button is the accelerator, BRAKE slows down (and reverses a stopped car).
	var gas := Vector2(w - 38, h - 84)
	var brake := Vector2(w - 92, h - 64)
	var hand := Vector2(w - 86, h - 112)
	var leave := Vector2(w - 134, h - 104)
	if player.get("bike") != null:
		if player.is_riding():
			_add_arrows(out, h)
			out.append(_btn("pedal", gas, 23, "PEDAL", 1, COL_TEXT))
			out.append(_btn("brake_rev", brake, 17, "BRAKE", 1, COL_TEXT))
			out.append(_btn("bell", hand, 13, "BELL", 1, COL_TEXT))
			if player.interact_text != "":
				out.append(_btn("exit", leave, 14, "E", 2, COL_WARN))
		return out
	if player.vehicle != null:
		if player.is_seated():
			_add_arrows(out, h)
			out.append(_btn("gas", gas, 23, "GAS", 2, COL_TEXT))
			out.append(_btn("brake_rev", brake, 17, "BRAKE", 1, COL_TEXT))
			out.append(_btn("handbrake", hand, 14, "HAND\nBRAKE", 1, COL_TEXT))
			if player.interact_text != "":
				out.append(_btn("exit", leave, 14, "E", 2, COL_WARN))
		return out
	if player.get("_transition"):
		return out
	if WeaponWheel.open:
		out.append(_btn("swap", swap, 10, "GUN", 1, COL_WARN))
		return out
	if player.hands.holding():
		out.append(_btn("eat", fire, 19, "EAT", 2, COL_FOOD))
		out.append(_btn("drop", aim, 14, "DROP", 1, COL_FOOD))
	else:
		var id: String = player.weapon().data.get("id", "")
		var fire_label := "PUNCH" if id == "fists" else ("HEAL" if id == "medkit" else "FIRE")
		out.append(_btn("fire", fire, 19, fire_label, 1 if fire_label.length() > 4 else 2, COL_TEXT))
		out.append(_btn("aim", aim, 14, "AIM", 2, COL_TEXT))
		if player.slot_is_gun(player.current):
			out.append(_btn("reload", reload, 12, "RELOAD", 1, COL_TEXT))
		out.append(_btn("swap", swap, 10, "GUN", 1, COL_DIM))
	out.append(_btn("jump", jump, 13, "JUMP", 1, COL_TEXT))
	out.append(_btn("crouch", crouch, 13, "CROUCH", 1, COL_TEXT))
	if player.interact_text != "" and player.interact_target != null:
		out.append(_btn("interact", interact, 14, "E", 2, COL_WARN))
	return out


## The two steering arrows that replace the stick in a car or on a bike,
## bottom left, above the cash.
func _add_arrows(out: Array, h: float) -> void:
	out.append(_btn("steer_l", Vector2(34, h - 62), ARROW_R, "<", 3, COL_TEXT))
	out.append(_btn("steer_r", Vector2(94, h - 62), ARROW_R, ">", 3, COL_TEXT))


## The move stick shows only on foot; in a car or on a bike the arrows steer.
func _stick_shown() -> bool:
	return player != null and player.get("vehicle") == null and player.get("bike") == null


func _btn(id: String, pos: Vector2, r: float, label: String, scale: int, col: Color) -> Dictionary:
	return {"id": id, "pos": pos.round(), "r": r, "label": label, "scale": scale, "col": col}


func _is_down(id: String) -> bool:
	if id == "crouch":
		return _crouch_on
	if id == "aim" and player and player.is_aiming():
		return true
	if id == "swap" and WeaponWheel.open:
		return true
	return _held.values().has(id)


# --- drawing -------------------------------------------------------------------------------
func _draw() -> void:
	if not active or player == null:
		return
	var size := UIKit.begin(self)
	if size.y > size.x:
		_draw_rotate_hint(size)
		UIKit.end(self)
		return
	if pause_menu and pause_menu.is_started and not player.dead and _stick_shown():
		_draw_stick(get_viewport_rect().size)
	for b in _buttons:
		_draw_button(b)
	UIKit.end(self)


## Which line icon a button shows (round, icon-only buttons).
func _icon_for(id: String) -> String:
	match id:
		"fire":
			var w: String = player.weapon().data.get("id", "")
			return "fists" if w == "fists" else ("medkit" if w == "medkit" else "fire")
		"interact", "exit":
			var t: Node = player.interact_target
			if player.vehicle or t is Car:
				return "car"
			if player.get("bike") != null or t is Bike:
				return "bike"
			return "hand"
		"gas", "pedal":
			return "gas_pedal"
		"brake_rev":
			return "brake"
		"steer_l":
			return "left"
		"steer_r":
			return "right"
	return id


## Contextual buttons (only there because something is close) wear the accent.
func _is_context(id: String) -> bool:
	return id in ["interact", "exit"]


func _draw_button(b: Dictionary) -> void:
	if b.id == "map":
		return
	var K := UIKit.K
	var down := _is_down(b.id)
	var c: Vector2 = b.pos * K
	var r: float = b.r * K
	var ctx := _is_context(b.id)
	if b.id == "pause":
		UIKit.icon(self, "pause", c, 34, Color(1, 1, 1, 0.8), 2.2)
		return
	UIKit.disc(self, c, r, Color(0.04, 0.047, 0.06, 0.45 if down else 0.27))
	if down or ctx:
		UIKit.ring(self, c, r, UIKit.YEL, 3.0)
	else:
		UIKit.ring(self, c, r, Color(1, 1, 1, 0.32), 2.0)
	var col := UIKit.YEL if down or ctx else Color(1, 1, 1, 0.88)
	var ic := _icon_for(b.id)
	if GunIcons.has(ic):
		GunIcons.draw(self, ic, c, r * 0.06, col)       # solid pixel icons for what's in hand
	elif UIKit.has_icon(ic):
		UIKit.icon(self, ic, c, r * 0.95, col, 1.6)
	else:
		UIKit.text(self, Vector2(c.x, UIKit.mid(c.y, int(r * 0.8))), b.label, int(r * 0.8), col, 0, 600, 1)


func _draw_stick(size: Vector2) -> void:
	var K := UIKit.K
	var moving := _stick_finger >= 0
	var origin := _stick_home(size) * K
	var a := 1.0 if moving else 0.6
	var R := (STICK_RANGE + 2) * K
	UIKit.disc(self, origin, R, Color(0.04, 0.047, 0.06, 0.18 * a))
	UIKit.ring(self, origin, R, Color(1, 1, 1, 0.24 * a), 2.0)
	var knob := origin + _stick_vec * STICK_RANGE * K
	var running := _stick_vec.length() >= RUN_TILT
	var kc := UIKit.YEL if running else Color(1, 1, 1)
	UIKit.disc(self, knob, STICK_KNOB * K, Color(kc, 0.22 * a + 0.05))
	UIKit.ring(self, knob, STICK_KNOB * K, Color(kc, 0.6 * a), 2.0)


## The move stick stays in one place, bottom left, clear of health and cash.
func _stick_home(size: Vector2) -> Vector2:
	return Vector2(62, size.y - 84)


func _draw_rotate_hint(size: Vector2) -> void:
	UIKit.rrect(self, Rect2(Vector2.ZERO, size), 0.0, Color(0, 0, 0, 0.75))
	UIKit.icon(self, "phone", Vector2(size.x / 2.0, size.y / 2.0 - 140), 90, UIKit.YEL, 1.4)
	UIKit.text(self, Vector2(size.x / 2.0, size.y / 2.0), "TURN YOUR PHONE", 64, Color(1, 1, 1, 0.95), 0, 600, 4)
	UIKit.text(self, Vector2(size.x / 2.0, size.y / 2.0 + 60), "SIDEWAYS TO PLAY", 36, UIKit.DIM, 0, 500, 3)
