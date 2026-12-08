class_name CaseBoard
extends Node3D
## A cork board with the case on it (Leads). At home (on the wall) it opens
## the CASES page of the map; at the police post (on two posts by the door)
## it's the precinct board: E opens a little menu (the district's tip, and
## the police gear on issue: the pistol suppressor).
## Faces +Z; origin on the floor (precinct) or the wall (home) at its middle.

const SIZE := Vector2(1.2, 0.9)
const TEX := preload("res://models/items/case_board.png")

var precinct := false
var menu_open := false
var _player: Node3D
const SUPPRESSOR_PRICE := 250       # guess


func _ready() -> void:
	add_to_group("interactables")
	var y := 1.55 if precinct else 0.0
	var board := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = SIZE
	board.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TEX
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	board.material_override = mat
	board.position = Vector3(0, y, 0.031)
	add_child(board)
	# the backing and the frame's depth
	var back := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(SIZE.x, SIZE.y, 0.06)
	back.mesh = box
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color8(92, 62, 38)
	back.material_override = wood
	back.position = Vector3(0, y, 0.0)
	add_child(back)
	if precinct:
		for x in [-0.5, 0.5]:
			var post := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.07, 2.0, 0.07)
			post.mesh = pb
			post.material_override = wood
			post.position = Vector3(x, 1.0, -0.06)
			add_child(post)
		var roof := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(1.4, 0.05, 0.3)
		roof.mesh = rb
		roof.material_override = wood
		roof.position = Vector3(0, 2.05, 0.02)
		add_child(roof)
		EnvProps.add_collider(self, Vector3.ZERO, 0.0, [[Vector3(1.2, 2.0, 0.15), Vector3(0, 1.0, -0.03)]])


func interact_prompt(p: Node3D) -> String:
	if p.get("vehicle") != null or Leads.me == null or menu_open:
		return ""
	if not _in_reach(p):
		return ""
	return "E  POLICE POST" if precinct else "E  CASE BOARD"


func _in_reach(p: Node3D) -> bool:
	var at := global_position + Vector3(0, 1.4 if precinct else 0.0, 0)
	var to: Vector3 = p.global_position + Vector3(0, 1.2, 0) - at
	return to.length() < 2.0 and to.dot(global_basis.z) > 0.2


func interact(p: Node3D) -> void:
	_player = p
	if precinct:
		menu_open = true
		p.menu = self
		Sfx.play(self, "swap", null, -10.0)
		return
	var map := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map:
		map.open_cases()


func _process(_delta: float) -> void:
	if menu_open and (_player == null or not _in_reach(_player)):
		close_menu()


# --------------------------------------------------------------- the precinct menu
func close_menu() -> void:
	menu_open = false
	if _player and _player.menu == self:
		_player.menu = null


func menu_title() -> String:
	return "POLICE POST"


func menu_entries() -> Array:
	var owned: bool = _player.has_suppressor
	return [
		{"key": "1", "name": "READ THE BOARD", "price": 0, "affordable": true, "status": "TIPS"},
		{"key": "2", "name": "PISTOL SUPPRESSOR", "price": SUPPRESSOR_PRICE,
			"affordable": not owned and _player.cash >= SUPPRESSOR_PRICE,
			"status": "ISSUED" if owned else "", "detail": "V PUTS IT ON OR TAKES IT OFF. QUIET SHOTS."},
	]


func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_1:
			var said := Leads.me.police_tip()
			close_menu()
			_say(said)
		KEY_2:
			if _player.has_suppressor:
				return true
			if _player.cash < SUPPRESSOR_PRICE:
				_say("NOT ENOUGH CASH")
				return true
			_player.add_cash(-SUPPRESSOR_PRICE)
			_player.has_suppressor = true
			Sfx.play(self, "register", null, -8.0)
			close_menu()
			_say("SUPPRESSOR ISSUED - V TO FIT IT TO THE PISTOL")
		KEY_E, KEY_BACKSPACE:
			close_menu()
		_:
			return false
	return true


func _say(text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("message"):
		hud.message(text)
