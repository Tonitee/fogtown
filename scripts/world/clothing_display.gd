class_name ClothingDisplay
extends Node3D
## One display in the clothes store (ClothesStore builds them): a rail of
## hangers, a row of folded trousers, the shoe shelf, the hats on the counter. E opens a menu
## with only that category. Moving through the list tries the piece on: you
## turn to face a camera in the middle of the shop and see it on you, A / D
## turn you round. Buying puts it on for good; a piece you own is free to
## put back on. Leaving takes off whatever you were only trying.
##
## Keys: 1-5 or W / S (arrows) pick, the same number again or ENTER buys,
## E leaves. Mouse: the cursor is free while the menu is up; hover a line to
## try it on, click to buy. Touch: tap a number to try, tap it again to buy.

const TURN_SPEED := 2.6              # rad/s while you hold A or D
## Try-on camera per category: [camera height, height it looks at (metres), fov].
const FRAMING := {"top": [1.35, 1.0, 46.0], "legs": [1.1, 0.72, 46.0], "feet": [0.75, 0.42, 30.0],
	"suit": [1.3, 0.95, 54.0], "head": [1.62, 1.58, 24.0]}

## Framing key (FRAMING) and, without a title, the slot whose title shows.
var slot := "top"
## Menu title ("" = the slot's) and the pieces on this display ([] = the
## slot's Wardrobe.ORDER).
var title := ""
var list: Array = []
var store: ClothesStore
## The area in front of the display where the prompt shows (store space x, z).
var reach_min := Vector2.ZERO
var reach_max := Vector2.ZERO
## Where the prompt sits (store space).
var anchor := Vector3.ZERO
## id -> the MeshInstance3D showing that piece
var pieces := {}

var player: Node3D
var menu_open := false
var _sel := -1
var _hud: Node
var _mouse_was := Input.MOUSE_MODE_CAPTURED
var _unpause_wait := 0.0


func _ready() -> void:
	add_to_group("interactables")


func items() -> Array:
	return list if not list.is_empty() else Wardrobe.ORDER[slot]


func _in_reach(p: Node3D) -> bool:
	var l := store.to_local(p.global_position)
	return l.x > reach_min.x and l.x < reach_max.x and l.z > reach_min.y and l.z < reach_max.y and absf(l.y) < 1.0


func interact_anchor() -> Vector3:
	return store.to_global(anchor)


# --- interactable --------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	player = p
	if menu_open or not _in_reach(p):
		return ""
	return "E  " + menu_title()


func interact(p: Node3D) -> void:
	player = p
	if p.hands.holding():
		_message("FINISH YOUR FOOD FIRST")
		return
	menu_open = true
	p.menu = self
	p.still = true
	var view := store.try_on_view(p, FRAMING[slot][0])
	p.face(view[1])
	store.camera.global_position = view[0]
	store.camera.fov = FRAMING[slot][2]
	_aim_camera()
	store.camera.make_current()
	# start on what you're wearing from this category
	_sel = 0
	for i in items().size():
		if Wardrobe.wearing(items()[i]):
			_sel = i
			break
	_preview()
	if not TouchControls.active:
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	if not menu_open:
		return
	menu_open = false
	if player:
		Wardrobe.dress(player.body())       # back to what you own and wear
		player.still = false
		if player.menu == self:
			player.menu = null
		(player.camera() as Camera3D).make_current()
	if not TouchControls.active and _mouse_was == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_sel = -1


func _process(delta: float) -> void:
	if not menu_open:
		return
	if player == null or player.dead or not _in_reach(player):
		close_menu()
		return
	var turn := Input.get_axis("move_left", "move_right")
	if turn != 0.0:
		player.face(player.facing() - turn * TURN_SPEED * delta)
	_aim_camera()
	# back from the pause menu with the mouse grabbed: free it again once the
	# pause menu has seen the resume go through
	_unpause_wait -= delta
	if not TouchControls.active and _unpause_wait <= 0.0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_unpause_wait = 0.6


## The pause menu leaves the free mouse alone while this menu is up.
func menu_frees_mouse() -> bool:
	return menu_open and not TouchControls.active


## Look at him from chest height, aimed a little to his right so he stands in
## the left part of the screen and the list on the right doesn't cover him.
func _aim_camera() -> void:
	var cam := store.camera
	var target := player.global_position + Vector3(0, FRAMING[slot][1], 0)
	var to := target - cam.global_position
	to.y = 0.0
	var right := to.normalized().cross(Vector3.UP)
	cam.look_at(target + right * 0.5 * to.length() / 2.7 * FRAMING[slot][2] / 46.0, Vector3.UP)


# --- menu ------------------------------------------------------------------------
func menu_title() -> String:
	return title if title != "" else Wardrobe.SLOT_TITLE[slot]


func menu_footer() -> String:
	if _sel < 0:
		return ""
	var id: String = items()[_sel]
	return Wardrobe.CATALOG[id].detail.to_upper()


func menu_hints() -> Array:
	if TouchControls.active:
		return [["", "TAP AGAIN TO BUY"], ["", "BACK TO LEAVE"]]
	var id: String = items()[_sel] if _sel >= 0 else ""
	var verb := "WEAR" if id != "" and Wardrobe.owns(id) else "BUY"
	return [["ENTER", verb], ["A D", "TURN"], ["E", "LEAVE"]]


## [{key, name, price, status, affordable, selected}] for the HUD's list.
func menu_entries() -> Array:
	var out := []
	var list := items()
	for i in list.size():
		var id: String = list[i]
		var info: Dictionary = Wardrobe.CATALOG[id]
		var e := {"key": str(i + 1), "name": info.name, "price": info.price, "selected": i == _sel,
				"affordable": Wardrobe.owns(id) or (player != null and player.cash >= info.price)}
		if Wardrobe.wearing(id):
			e.status = "WEARING"
			e.status_col = UIKit.YEL
		elif Wardrobe.owns(id):
			e.status = "OWNED"
		out.append(e)
	return out


func menu_input(event: InputEvent) -> bool:
	var n := items().size()
	if event is InputEventMouseMotion:
		var row := _row_at(event.position)
		if row >= 0 and row != _sel:
			_select(row)
		return true
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var row := _row_at(event.position)
			if row >= 0:
				_select(row)
				_buy()
		return true                           # no shooting or aiming in the shop
	if not (event is InputEventKey and event.pressed):
		return false
	var k: Key = event.physical_keycode
	if k >= KEY_1 and k <= KEY_9 and k - KEY_1 < n:
		if event.echo:
			return true
		var i: int = k - KEY_1
		if i == _sel:
			_buy()
		else:
			_select(i)
		return true
	match k:
		KEY_W, KEY_UP:
			_select(posmod(_sel - 1, n))
		KEY_S, KEY_DOWN:
			_select(posmod(_sel + 1, n))
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not event.echo:
				_buy()
		KEY_E, KEY_BACKSPACE:
			if not event.echo:
				close_menu()
		KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT:
			pass                              # turning is polled in _process
		_:
			return false
	return true


## The list line under a mouse position (viewport units), or -1. The HUD
## leaves the rectangles it drew the lines in (UI units) as meta "menu_rows".
func _row_at(pos: Vector2) -> int:
	if not has_meta("menu_rows"):
		return -1
	var rows: Array = get_meta("menu_rows")
	var p := pos * UIKit.K
	for i in rows.size():
		if (rows[i] as Rect2).has_point(p):
			return i
	return -1


func _select(i: int) -> void:
	if i == _sel:
		return
	_sel = i
	_preview()
	Sfx.play(self, "swap", null, -16.0)


func _preview() -> void:
	if _sel >= 0 and player:
		Wardrobe.dress(player.body(), Wardrobe.outfit_with(items()[_sel]))


func _buy() -> void:
	if _sel < 0:
		return
	var id: String = items()[_sel]
	var info: Dictionary = Wardrobe.CATALOG[id]
	if Wardrobe.wearing(id):
		_message("YOU'RE WEARING THE " + info.name)
		return
	if Wardrobe.owns(id):
		Wardrobe.wear(id)
		_message("PUT ON THE " + info.name)
		Sfx.play(self, "swap", null, -8.0)
		return
	if player.cash < info.price:
		_message("NOT ENOUGH CASH FOR THE %s ($%d)" % [info.name, info.price], UIKit.RED)
		return
	player.add_cash(-info.price)
	Wardrobe.add(id)
	Wardrobe.wear(id)
	Sfx.play(self, "register", null, -6.0)
	Stats.gain("charm", Stats.GAIN.buy)
	_message("BOUGHT THE %s" % info.name)


func _message(text: String, color := Color(0.85, 0.85, 0.8)) -> void:
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	if _hud and _hud.has_method("message"):
		_hud.message(text, color)
