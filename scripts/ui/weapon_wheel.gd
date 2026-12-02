class_name WeaponWheel
extends Control
## Weapon wheel: hold Tab (or Q), move the mouse toward a slot, let go.
## Clicking also picks. Four slots: GUN 1 at the top, GUN 2 right, MEDKIT
## at the bottom, FISTS left (keys 1-4 in the same order). The game slows
## down while it's open.
## Touch: hold the GUN button and slide the thumb toward a slot, or tap the
## button to open the wheel and tap a slot (tap the middle to close).
## Drawn by hand in the HUD's pixel style at 480x270.

const SLOW_MO := 0.3             # game speed while the wheel is up (guess)
const R_OUT := 66.0
const R_IN := 20.0
const DEADZONE := 10.0           # mouse / thumb travel before a slot lights up
const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_RED := Color(0.9, 0.18, 0.15)
const COL_PANEL := Color(0.05, 0.05, 0.06, 0.72)
const COL_SEL := Color(0.45, 0.33, 0.08, 0.85)

## Directions of the slots on screen, in slot order (top, right, bottom, left).
const DIRS := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]

## Small pixel icons, [x, y, w, h] rects in a 24x10 box (centre 12,5).
const ICONS := {
	"pistol": [[6, 2, 12, 3], [7, 5, 4, 5], [16, 1, 2, 1]],
	"shotgun": [[1, 3, 4, 4], [5, 3, 18, 2], [11, 5, 6, 2], [4, 5, 3, 3]],
	"smg": [[5, 2, 13, 4], [18, 3, 3, 2], [8, 6, 3, 4], [12, 6, 2, 3], [2, 2, 3, 1], [2, 2, 1, 4]],
	"sniper": [[0, 4, 6, 4], [6, 4, 8, 2], [14, 4, 10, 1], [7, 1, 8, 2], [8, 3, 1, 1], [13, 3, 1, 1], [9, 6, 2, 2]],
	"medkit": [[6, 1, 12, 9], [11, 3, 2, 5], [9, 4, 6, 3]],
	"fists": [[7, 2, 10, 7], [7, 1, 2, 1], [10, 1, 2, 1], [13, 1, 2, 1], [5, 4, 2, 4]],
}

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
		if n >= 0 and n < 4 and player.slot_usable(n):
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


# --- drawing ---------------------------------------------------------------------------------
func _draw() -> void:
	if player == null:
		return
	var size := get_viewport_rect().size
	var c := (size / 2.0).round()
	var a := _anim
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35 * a))
	var r_out := R_OUT * (0.85 + 0.15 * a)
	for i in 4:
		_draw_wedge(c, i, r_out, a)
	# Hub: what's under the cursor.
	draw_circle(c, R_IN - 2, Color(COL_PANEL, COL_PANEL.a * a), true, -1.0, false)
	draw_arc(c, R_IN - 2, 0.0, TAU, 32, Color(COL_DIM, 0.6 * a), 1.0, false)
	var hub := "PICK" if _hover < 0 else str(_hover + 1)
	PixelFont.draw_centered(self, hub, c.x, c.y - 2, Color(COL_WARN if _hover >= 0 else COL_DIM, a))
	if not TouchControls.active:
		PixelFont.draw_centered(self, "MOVE MOUSE, LET GO OF TAB", c.x, c.y + r_out + 8, Color(COL_DIM, 0.8 * a))
	elif _touch_tapmode:
		PixelFont.draw_centered(self, "TAP A SLOT", c.x, c.y + r_out + 8, Color(COL_DIM, 0.8 * a))
	# Pointer
	if _vec.length() >= DEADZONE and not _touch_tapmode:
		var p := c + _vec.normalized() * (R_IN + 4)
		draw_rect(Rect2(p.round() - Vector2(1, 1), Vector2(3, 3)), Color(COL_WARN, a))


func _draw_wedge(c: Vector2, i: int, r_out: float, a: float) -> void:
	var slot: Dictionary = player.weapons[i]
	var usable: bool = player.slot_usable(i)
	var sel := i == _hover
	var cur: bool = i == player.current
	var mid: float = (DIRS[i] as Vector2).angle()
	var gap := 0.06
	var pts := PackedVector2Array()
	var steps := 10
	for s in steps + 1:
		var ang := mid - PI / 4 + gap + (PI / 2 - 2 * gap) * s / steps
		pts.append(c + Vector2.from_angle(ang) * r_out)
	for s in steps + 1:
		var ang := mid + PI / 4 - gap - (PI / 2 - 2 * gap) * s / steps
		pts.append(c + Vector2.from_angle(ang) * R_IN)
	var fill := COL_SEL if sel else COL_PANEL
	draw_colored_polygon(pts, Color(fill, fill.a * a))
	var edge := COL_WARN if sel else (COL_TEXT if cur else COL_DIM)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, Color(edge, (0.9 if sel or cur else 0.45) * a), 1.0)

	var centre := (c + Vector2.from_angle(mid) * (R_IN + r_out) * 0.5).round()
	var data: Dictionary = slot.data
	var name := "EMPTY" if data.is_empty() else str(data.name)
	var col := COL_TEXT if usable else COL_DIM
	if sel:
		col = COL_WARN
	col.a *= a if usable else 0.6 * a
	var id: String = data.get("id", "")
	if ICONS.has(id):
		for rr in ICONS[id]:
			var r := Rect2(centre + Vector2(rr[0] - 12, rr[1] - 13), Vector2(rr[2], rr[3]))
			draw_rect(r, col)
	PixelFont.draw_centered(self, name, centre.x, centre.y + 1, col)
	var info := ""
	if Weapons.is_gun(data):
		info = "%d/%d" % [slot.mag, slot.reserve]
	elif id == "medkit":
		info = "X%d" % slot.count
	if info != "":
		var ic := Color(COL_DIM, col.a)
		if id == "medkit" and slot.count == 0:
			ic = Color(COL_RED, col.a)
		PixelFont.draw_centered(self, info, centre.x, centre.y + 8, ic)
	# Number key in the outer corner of the wedge.
	if not TouchControls.active:
		var kp := (c + Vector2.from_angle(mid - PI / 4 + 0.3) * (r_out - 9)).round()
		PixelFont.draw_centered(self, str(i + 1), kp.x, kp.y - 2, Color(COL_DIM, 0.8 * a))
