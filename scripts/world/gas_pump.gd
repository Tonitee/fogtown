class_name GasPump
extends Node3D
## One gas pump. Park a car next to it, get out, walk up and press E:
##   1  FILL UP   tops up the tank (or as much as your cash covers)
##   2  REPAIR    the station fixes the car back to new (REPAIRS sign on the booth)
## Prices are first guesses: a full tank from empty costs FULL_TANK_PRICE,
## a repair from a wreck REPAIR_PRICE, both scaled by how much is needed.

const FULL_TANK_PRICE := 8
const REPAIR_PRICE := 30
const REACH := 1.7          # player to pump (m, on the ground)
const CAR_REACH := 3.4      # car's outline to pump
const FILL_TIME := 1.4

var player: Node3D
var menu_open := false
var _car: Car
var _busy := false


func _ready() -> void:
	add_to_group("interactables")


func _process(_delta: float) -> void:
	if menu_open and (player == null or not _in_reach(player) or player.vehicle != null):
		close_menu()


func _in_reach(p: Node3D) -> bool:
	var d := p.global_position - global_position
	return Vector2(d.x, d.z).length() < REACH


## The car parked closest to this pump (nobody in it), or null.
func _nearby_car() -> Car:
	var best: Car
	var best_d := CAR_REACH
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		if car.is_driven():
			continue
		var d := car._footprint_distance(global_position)
		if d < best_d:
			best_d = d
			best = car
	return best


# --- interactable --------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	if menu_open or _busy or p.vehicle != null or p.hands.holding() or not _in_reach(p):
		return ""
	player = p
	return "E  GAS PUMP"


func interact(p: Node3D) -> void:
	player = p
	_car = _nearby_car()
	if _car == null:
		_hud_message("PARK A CAR BY THE PUMP")
		return
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return "GAS"


func menu_footer() -> String:
	if _car == null:
		return ""
	return "TANK %d%%   CAR %d%%" % [roundi(_car.fuel * 100.0), roundi(_car.health / Car.MAX_HEALTH * 100.0)]


func fill_price() -> int:
	return ceili((1.0 - _car.fuel) * FULL_TANK_PRICE - 0.01) if _car else 0


func repair_price() -> int:
	return ceili((1.0 - _car.health / Car.MAX_HEALTH) * REPAIR_PRICE - 0.01) if _car else 0


## Entries for the HUD: [{key, name, price, affordable, status?}]
func menu_entries() -> Array:
	var cash: int = player.cash if player else 0
	var fill := fill_price()
	var fix := repair_price()
	var out := []
	var e1 := {"key": "1", "name": "FILL UP", "price": fill, "affordable": fill > 0 and cash > 0}
	if fill <= 0:
		e1["status"] = "FULL"
	out.append(e1)
	var e2 := {"key": "2", "name": "REPAIR", "price": fix, "affordable": fix > 0 and cash >= fix}
	if fix <= 0:
		e2["status"] = "OK"
	out.append(e2)
	return out


## Called by the player while the menu is open. Returns true if used.
func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_1:
			_fill()
		KEY_2:
			_repair()
		KEY_E, KEY_BACKSPACE:
			close_menu()
		_:
			return false
	return true


## Fills the tank, or buys as much gas as the cash in your pocket covers.
func _fill() -> void:
	var cost := fill_price()
	if cost <= 0:
		_hud_message("TANK'S FULL")
		return
	if player.cash <= 0:
		_hud_message("NO CASH")
		return
	var pay := mini(cost, player.cash)
	var amount := float(pay) / FULL_TANK_PRICE if pay < cost else 1.0 - _car.fuel
	player.add_cash(-pay)
	close_menu()
	_busy = true
	Sfx.play(self, "fuel", global_position, -4.0, 0.0)
	var car := _car
	var start := car.fuel
	var tw := create_tween()
	tw.tween_method(func(f: float): car.fuel = f, start, minf(start + amount, 1.0), FILL_TIME)
	tw.tween_callback(func():
		_busy = false
		_hud_message("FILLED UP" if car.fuel >= 0.999 else "$%d OF GAS" % pay))


func _repair() -> void:
	var cost := repair_price()
	if cost <= 0:
		_hud_message("NOTHING TO FIX")
		return
	if player.cash < cost:
		_hud_message("REPAIR IS $%d" % cost)
		return
	player.add_cash(-cost)
	close_menu()
	Sfx.play(self, "reload", global_position, -4.0)
	_car.repair()
	_hud_message("CAR FIXED UP")


func _hud_message(text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.message(text)
