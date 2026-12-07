class_name DeliShop
extends Node3D
## The deli counter clerk. Walk up to the counter and press E to order:
## 1 toast, 2 coffee. He takes the cash and hands the food over the counter.
##
## Placement: he stands at the Marker3D in group "deli_clerk_spot" that the
## deli interior adds (EnvProps.tenement_deli), behind its counter, facing
## the door along the marker's -Z. Without that marker there's no shop.
## The clerk's look (white shirt, maroon apron, paper cap) is a first guess.

const ATLAS := preload("res://models/hero/clerk_atlas.png")
const APRON := Color(0.45, 0.14, 0.13)
const CAP := Color(0.9, 0.89, 0.84)

const COUNTER_DEPTH := Vector2(0.4, 1.0)   # counter spans this far in front of the clerk
const SERVE_TIME := 0.8
const GREET_RANGE := 5.0
const GREET_COOLDOWN := 40.0

var player: Node3D
var menu_open := false

var _body: Dictionary
var _hud: Node
var _greet_cd := 0.0
var _serving := ""
var _serve_t := 0.0
var _serve_item: Node3D
var _yaw := 0.0
var _body_yaw := 0.0


func _ready() -> void:
	add_to_group("interactables")
	var spot := get_tree().get_first_node_in_group("deli_clerk_spot") as Node3D
	if spot == null:
		push_warning("DeliShop: no deli_clerk_spot marker in the level")
		queue_free()
		return
	global_transform = spot.global_transform
	_build_clerk()


func _build_clerk() -> void:
	var clerk := Node3D.new()
	clerk.name = "Clerk"
	add_child(clerk)
	_body = Humanoid.build(clerk, ATLAS)
	var sk: Skeleton3D = _body.skeleton
	# apron: bib on the chest, skirt on the hips (rig space: +Z is his front)
	var hips := BoneAttachment3D.new()
	hips.bone_name = "hips"
	sk.add_child(hips)
	var chest := BoneAttachment3D.new()
	chest.bone_name = "chest"
	sk.add_child(chest)
	Humanoid._box(hips, Vector3(0.36, 0.5, 0.015), Vector3(0, -0.17, 0.16), APRON)
	Humanoid._box(hips, Vector3(0.44, 0.04, 0.3), Vector3(0, 0.05, 0.0), APRON.darkened(0.2))  # ties round the waist
	Humanoid._box(chest, Vector3(0.24, 0.24, 0.015), Vector3(0, 0.03, 0.15), APRON)
	Humanoid._box(chest, Vector3(0.02, 0.2, 0.2), Vector3(0.1, 0.22, 0.04), APRON.darkened(0.2))   # neck strap
	Humanoid._box(chest, Vector3(0.02, 0.2, 0.2), Vector3(-0.1, 0.22, 0.04), APRON.darkened(0.2))
	# paper cap: long and narrow, with a maroon stripe
	var head: Node3D = _body.head
	var cap := Node3D.new()
	cap.position = Vector3(0, 0.215, 0.0)
	head.add_child(cap)
	Humanoid._box(cap, Vector3(0.17, 0.05, 0.25), Vector3(0, 0.0, 0), CAP)
	Humanoid._box(cap, Vector3(0.1, 0.035, 0.24), Vector3(0, 0.04, 0), CAP.darkened(0.08))
	Humanoid._box(cap, Vector3(0.172, 0.012, 0.252), Vector3(0, -0.012, 0), APRON)
	# Bullets stop on him like on a wall (no harming the clerk for now).
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.3
	cap_shape.height = 1.8
	shape.shape = cap_shape
	shape.position.y = 0.9
	body.add_child(shape)
	add_child(body)
	var arms: ReloadArms = _body.reload_arms
	arms.solve_left = false
	arms.right_pole = Vector3(1.0, -1.0, -0.4)


func _process(delta: float) -> void:
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	_greet_cd = maxf(_greet_cd - delta, 0.0)
	if player == null:
		return
	var to := player.global_position - global_position
	var fwd := -global_basis.z
	var dist := Vector2(to.x, to.z).length()
	# Turn to the customer, but never further than over his shoulder.
	var want := 0.0
	if dist < 8.0 and to.dot(fwd) > 0.2:
		var local := global_basis.inverse() * to
		want = clampf(atan2(-local.x, -local.z), -1.1, 1.1)
	_yaw = lerp_angle(_yaw, want, minf(1.0, delta * 4.0))
	# Eyes, head and chest turn first; only a big turn moves the feet.
	var twist := clampf(_yaw, -0.7, 0.7)
	_body_yaw = lerp_angle(_body_yaw, _yaw - twist, minf(1.0, delta * 1.5))
	(_body.root as Node3D).rotation.y = _body_yaw
	(_body.flinch as HitFlinch).drive.y = (_yaw - _body_yaw) / 1.1
	if dist < GREET_RANGE and to.dot(fwd) > 0.5 and _greet_cd <= 0.0 and not player.dead:
		_say("MORNING. TOAST'S HOT, COFFEE'S FRESH.")
		_greet_cd = GREET_COOLDOWN
	if menu_open and not _in_reach():
		close_menu()
	_serve_step(delta)


func _in_reach() -> bool:
	var to := player.global_position - global_position
	var along := to.dot(-global_basis.z)
	var side := absf(to.dot(global_basis.x))
	return along > COUNTER_DEPTH.y - 0.1 and along < COUNTER_DEPTH.y + 1.9 and side < 1.3


# --- interactable --------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	player = p
	if menu_open or _serving != "" or not _in_reach():
		return ""
	return "E  ORDER"


func interact(p: Node3D) -> void:
	player = p
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


## Entries for the HUD: [{key, name, price, affordable}]
func menu_entries() -> Array:
	var out := []
	for i in Food.ORDER.size():
		var id: String = Food.ORDER[i]
		var info: Dictionary = Food.MENU[id]
		out.append({"key": str(i + 1), "name": info.name, "price": info.price,
				"affordable": player != null and player.cash >= info.price})
	# the clerk hears things (Leads): a rumour once a day
	if Leads.me and Leads.me.can_buy_rumour():
		out.append({"key": "3", "name": "ASK ABOUT THE GANGS", "price": Leads.RUMOUR_PRICE,
				"affordable": player != null and player.cash >= Leads.RUMOUR_PRICE})
	return out


## Called by the player while the menu is open. Returns true if used.
func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_1:
			_order(Food.ORDER[0])
		KEY_2:
			_order(Food.ORDER[1])
		KEY_3:
			if not (Leads.me and Leads.me.can_buy_rumour()):
				return false
			_rumour()
		KEY_E, KEY_BACKSPACE:
			close_menu()
		_:
			return false
	return true


func _rumour() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if player.cash < Leads.RUMOUR_PRICE:
		if hud and hud.has_method("message"):
			hud.message("NOT ENOUGH CASH")
		return
	player.add_cash(-Leads.RUMOUR_PRICE)
	var said := Leads.me.rumour()
	close_menu()
	if hud and hud.has_method("message"):
		hud.message(said)


func _order(id: String) -> void:
	var info: Dictionary = Food.MENU[id]
	if player.hands.holding():
		_say("FINISH THAT ONE FIRST, PAL.")
		return
	if player.cash < info.price:
		_say("THAT'S $%d. NO CASH, NO %s." % [info.price, info.name])
		return
	player.add_cash(-info.price)
	Sfx.play(self, "register", null, -6.0)
	Stats.gain("charm", Stats.GAIN.buy)
	_say("ONE %s. $%d." % [info.name, info.price] if id == "toast" else "ONE COFFEE, BLACK. $%d." % info.price)
	close_menu()
	_serving = id
	_serve_t = 0.0
	_serve_item = Food.make(id)
	(_body.hand_r as Node3D).add_child(_serve_item)
	_serve_item.position = Vector3(0, 0.07, 0.03)


## Clerk reaches over the counter; the food changes hands at full stretch.
func _serve_step(delta: float) -> void:
	var arms: ReloadArms = _body.reload_arms
	arms.influence = move_toward(arms.influence, 1.0 if _serving != "" else 0.0, delta * 5.0)
	if _serving == "":
		return
	_serve_t += delta
	var u := _serve_t / SERVE_TIME
	var reach := smoothstep(0.0, 0.6, u) * (1.0 - smoothstep(0.75, 1.0, u))
	arms.right_target = Vector3(0.18, 0.98, 0.12).lerp(Vector3(0.05, 1.12, 0.62), reach)
	arms.right_hand_dir = Vector3(0, 0.3, 1.0)
	if u >= 0.6 and _serve_item:
		_serve_item.queue_free()
		_serve_item = null
		if not player.hands.hold(_serving):
			player.add_cash(Food.MENU[_serving].price)   # refund if his hands filled up meanwhile
	if u >= 1.0:
		_serving = ""


func _say(text: String) -> void:
	if _hud and _hud.has_method("subtitle"):
		_hud.subtitle("CLERK", text)
