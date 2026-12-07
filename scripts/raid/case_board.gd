class_name CaseBoard
extends Node3D
## A cork board with the case on it (Leads). At home (on the wall) it opens
## the CASES page of the map; at the police post (on two posts by the door)
## it's the precinct board: E reads the day's tip, one per district.
## Faces +Z; origin on the floor (precinct) or the wall (home) at its middle.

const SIZE := Vector2(1.2, 0.9)
const TEX := preload("res://models/items/case_board.png")

var precinct := false
var _player: Node3D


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
	if p.get("vehicle") != null or Leads.me == null:
		return ""
	var at := global_position + Vector3(0, 1.4 if precinct else 0.0, 0)
	var to: Vector3 = p.global_position + Vector3(0, 1.2, 0) - at
	if to.length() > 2.0 or to.dot(global_basis.z) < 0.2:
		return ""
	return "E  READ THE PRECINCT BOARD" if precinct else "E  CASE BOARD"


func interact(p: Node3D) -> void:
	_player = p
	if precinct:
		var said := Leads.me.police_tip()
		var hud := get_tree().get_first_node_in_group("hud")
		if hud and hud.has_method("message"):
			hud.message(said)
		return
	var map := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map:
		map.open_cases()
