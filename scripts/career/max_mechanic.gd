class_name MaxMechanic
extends Node3D
## Max, the detective's mechanic (tools/npc: npc_specs.py "max", sheet
## car_career/max_v1_sheet.png). Stands in his bay by the bench, turns to
## face you, and E opens his menu: restore a wreck you drove in, fit parts to
## your cars, repaint. The menu itself is the career's (car_career.gd): this
## node just forwards the menu calls so the HUD can draw it.
##
## Open 7 AM to 9 PM (MaxGarage.OPEN_HOURS); outside those he's gone home.

const SCALE := 0.97
const REACH := 2.6
const GREET_RANGE := 8.0
const GREET_COOLDOWN := 60.0

var player: Node3D
var menu_open := false
var _body: Dictionary
var _yaw := 0.0
var _body_yaw := 0.0
var _greet_cd := 0.0
var _career: Node
var _collider: StaticBody3D


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("max_mechanic")
	var man := Node3D.new()
	man.name = "Max"
	add_child(man)
	var scene: PackedScene = load("res://models/npc/max/max.glb")
	var atlas: Texture2D = load("res://models/npc/max/max_atlas.png")
	_body = Humanoid.build(man, atlas, scene)
	(_body.root as Node3D).scale = Vector3.ONE * SCALE
	_body.anim.speed_scale = 0.75            # a slow, heavy idle
	_collider = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.88
	_collider.add_child(shape)
	add_child(_collider)


func _process(delta: float) -> void:
	if _career == null:
		_career = get_tree().get_first_node_in_group("car_career")
	var open := MaxGarage.is_open()
	if visible != open:
		visible = open
		_collider.process_mode = Node.PROCESS_MODE_INHERIT if open else Node.PROCESS_MODE_DISABLED
		(_collider.get_child(0) as CollisionShape3D).disabled = not open
		if not open and menu_open:
			close_menu()
	if not open:
		return
	_greet_cd = maxf(_greet_cd - delta, 0.0)
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var to := player.global_position - global_position
	var dist := Vector2(to.x, to.z).length()
	var want := 0.0
	if dist < 10.0:
		var local := global_basis.inverse() * to
		want = clampf(atan2(-local.x, -local.z), -1.5, 1.5)
	_yaw = lerp_angle(_yaw, want, minf(1.0, delta * 3.0))
	var twist := clampf(_yaw, -0.7, 0.7)
	_body_yaw = lerp_angle(_body_yaw, _yaw - twist, minf(1.0, delta * 1.5))
	(_body.root as Node3D).rotation.y = _body_yaw
	(_body.flinch as HitFlinch).drive.y = (_yaw - _body_yaw) / 1.1
	if dist < GREET_RANGE and _greet_cd <= 0.0 and not player.dead and player.vehicle == null and _career:
		_greet_cd = GREET_COOLDOWN
		_career.say(_career.max_greeting())
	if menu_open and dist > REACH + 1.2:
		close_menu()


# --- interactable --------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	player = p
	if not visible or menu_open or p.vehicle != null or p.global_position.distance_to(global_position) > REACH:
		return ""
	return "E  TALK TO MAX"


func interact(p: Node3D) -> void:
	player = p
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)
	_career.menu_open_page()


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return _career.menu_title()


func menu_entries() -> Array:
	return _career.menu_entries()


func menu_footer() -> String:
	return _career.menu_footer()


func menu_hints() -> Array:
	return _career.menu_hints()


func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	var k: int = event.physical_keycode
	if k == KEY_E:
		close_menu()
		return true
	if k == KEY_BACKSPACE:
		if not _career.menu_back():
			close_menu()
		return true
	if k >= KEY_1 and k <= KEY_9:
		_career.menu_pick(k - KEY_1)
		return true
	return false
