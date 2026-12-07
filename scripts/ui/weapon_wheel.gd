class_name WeaponWheel
extends Control
## Weapon wheel: hold Tab (or Q), move the mouse toward a slot, let go.
## Clicking also picks. Five slots clockwise from the top (keys 1-5 in the
## same order): the HIP handgun, the two BACK long guns, MEDKIT, FISTS
## (Antonio 2026-12-07: one handgun + two heavy guns). The game slows
## down while it's open.
## Touch: hold the GUN button and slide the thumb toward a slot, or tap the
## button to open the wheel and tap a slot (tap the middle to close).
## Drawn as four cards round the middle (Antonio 2026-12-05), solid pixel icons.

const SLOW_MO := 0.3             # game speed while the wheel is up (guess)
const R_OUT := 66.0
const R_IN := 20.0
const DEADZONE := 10.0           # mouse / thumb travel before a slot lights up
## Directions of the slots on screen, in slot order: clockwise round a
## pentagon from the top.
const DIRS := [Vector2(0, -1), Vector2(0.951, -0.309), Vector2(0.588, 0.809), Vector2(-0.588, 0.809), Vector2(-0.951, -0.309)]

static var open := false

var player: Node3D

var _vec := Vector2.ZERO         # mouse / thumb travel since opening
var _hover := -1
var _touch_tapmode := false      # opened by a tap on GUN: next tap picks
var _anim := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _exit_tree() -> void:
	if open:
		_close(false)


func _can_open() -> bool:
	return player != null and not player.dead and player.get("vehicle") == null \
		and not player.get("_transition") and player.get("menu") == null \
		and not get_tree().paused and TouchControls.playing()


func _process(delta: float) -> void:
	if open and not _can_open():
		_close(false)
	_anim = move_toward(_anim, 1.0 if open else 0.0, delta / maxf(Engine.time_scale, 0.01) * 8.0)
	visible = _anim > 0.0
	if visible:
		queue_redraw()


# --- keyboard and mouse ------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if event.has_meta(TouchControls.TAG):
		return                       # touch buttons never drive the keyboard wheel
	if event.is_action_pressed("weapon_wheel") and not event.is_echo():
		if not open and _can_open():
			_open()
			get_viewport().set_input_as_handled()
		return
	if not open:
		return
	if event.is_action_released("weapon_wheel"):
		_close(true)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_point(_vec + event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close(true)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.physical_keycode - KEY_1
		if n >= 0 and n < DIRS.size() and player.slot_usable(n):
			_hover = n
			_close(true)
			get_viewport().set_input_as_handled()


func _open() -> void:
	open = true
	_vec = Vector2.ZERO
	_hover = -1
	_touch_tapmode = false
	Engine.time_scale = SLOW_MO


func _close(confirm: bool) -> void:
	open = false
	_touch_tapmode = false
	Engine.time_scale = 1.0
	if confirm and _hover >= 0 and player:
		player.select_slot(_hover)
	_hover = -1


func _point(v: Vector2) -> void:
	_vec = v.limit_length(R_OUT)
	_hover = -1
	if _vec.length() < DEADZONE:
		return
	var best := -1
	var best_dot := -2.0
	for i in DIRS.size():
		var d: float = (DIRS[i] as Vector2).dot(_vec.normalized())
		if d > best_dot:
			best_dot = d
			best = i
	if best >= 0 and player.slot_usable(best):
		_hover = best


# --- touch (called by scripts/ui/touch_controls.gd) ----------------------------------------
## GUN button pressed.
func touch_open() -> void:
	if open:
		_close(false)                # second tap on GUN closes it
		return
	if _can_open():
		_open()


## Thumb still on the GUN button, `travel` HUD pixels from where it landed.
func touch_drag(travel: Vector2) -> void:
	if open and not _touch_tapmode:
		_point(travel)


## Thumb lifted off GUN: picks if it slid to a slot, else waits for a tap.
func touch_release() -> void:
	if not open:
		return
	if _hover >= 0:
		_close(true)
	else:
		_touch_tapmode = true


## A tap anywhere while the wheel waits: a slot picks it, the middle or
## outside closes. Returns true when the tap was used.
func touch_tap(pos: Vector2) -> bool:
	if not open or not _touch_tapmode:
		return false
	var v := pos - get_viewport_rect().size / 2.0
	if v.length() < R_IN or v.length() > R_OUT + 12.0:
		_close(false)
		return true
	_point(v)
	_close(_hover >= 0)
	return true


# --- drawing (UIKit's fine units) ------------------------------------------------------------
## Four cards round the middle, one per slot: the gun's solid pixel icon, its
## name and rounds, and (keyboard) its number key in the corner. The one under
## the pointer gets a yellow edge. No blur or shade behind.
const CARD := Vector2(224, 164)
const CARD_DIST := 232.0


func _draw() -> void:
	if player == null:
		return
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var size := UIKit.begin(self)
	var c := size / 2.0
	var a := _anim
	var k := 0.9 + 0.1 * a
	for i in DIRS.size():
		_draw_card(c + (DIRS[i] as Vector2) * CARD_DIST * k, i, a)
	if TouchControls.active and _touch_tapmode:
		UIKit.text(self, Vector2(c.x, c.y + CARD_DIST + CARD.y / 2.0 + 60), "TAP A SLOT", 24, Color(1, 1, 1, 0.8 * a), 0, 600, 3)
	# pointer: a small yellow dot showing which way you're pushing
	if _vec.length() >= DEADZONE and not _touch_tapmode:
		UIKit.disc(self, c + _vec.normalized() * 70.0, 9.0, Color(0, 0, 0, 0.6 * a))
		UIKit.disc(self, c + _vec.normalized() * 70.0, 6.0, Color(UIKit.YEL, a))
	UIKit.end(self)


func _draw_card(centre: Vector2, i: int, a: float) -> void:
	var slot: Dictionary = player.weapons[i]
	var usable: bool = player.slot_usable(i)
	var sel := i == _hover
	var cur: bool = i == player.current
	var r := Rect2(centre - CARD / 2.0, CARD)
	var edge := Color(UIKit.YEL, a) if sel else Color(1, 1, 1, (0.5 if cur else 0.12) * a)
	UIKit.rrect(self, r, 12.0, Color(UIKit.DARK, 0.86 * a), edge, 3.0 if sel else 2.0)
	var data: Dictionary = slot.data
	var name := "EMPTY" if data.is_empty() else str(data.name)
	var where: String = Weapons.SLOT_TITLE.get(i, "")
	var col := Color(1, 1, 1, 0.95) if usable else Color(1, 1, 1, 0.35)
	if sel:
		col = UIKit.YEL
	col.a *= a
	var id: String = data.get("id", "")
	if GunIcons.has(id):
		GunIcons.draw(self, id, centre - Vector2(0, 34), 5.0, col)
	UIKit.text(self, Vector2(centre.x, centre.y + 30), name, 30, col, 0, 600, 3)
	var info := ""
	if Weapons.is_gun(data):
		info = "%d / %d" % [slot.mag, slot.reserve]
	elif id == "medkit":
		info = "%d LEFT" % slot.count
	if info != "":
		var ic := Color(1, 1, 1, 0.7 * a)
		if id == "medkit" and slot.count == 0:
			ic = Color(UIKit.RED, a)
		UIKit.text(self, Vector2(centre.x, centre.y + 62), info, 24, ic, 0, 500, 1)
	if where != "":
		UIKit.text(self, Vector2(centre.x, r.position.y + 22), where, 18, Color(1, 1, 1, 0.45 * a), 0, 600, 3)
	if not TouchControls.active:
		UIKit.keycap(self, r.position - Vector2(12, 14), str(i + 1), 20, Color(1, 1, 1, a if usable else 0.35 * a), 32.0)
