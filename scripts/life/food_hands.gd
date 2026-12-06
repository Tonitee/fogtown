class_name FoodHands
extends Node
## Food the protagonist carries in his right hand (the gun is put away
## meanwhile). Two options: F eats it bite by bite (or sip by sip), G drops
## it on the street, where E picks it back up.
## Hand targets are in character space (x right, y up from the feet,
## z forward), like ReloadAnim. Poses and timings are first guesses.

signal ate(id: String)
signal changed
signal poured                   # a gas can emptied into a car

enum State { EMPTY, HOLD, EAT, DROP, POUR }

const HOLD_POS := Vector3(0.13, 1.06, 0.3)
const MOUTH_POS := Vector3(0.05, 1.45, 0.2)
const DROP_POS := Vector3(0.16, 0.92, 0.45)
const DROP_TIME := 0.3
## Things that aren't food (the gas can) hang at his side by the handle,
## arm down, like a real can is carried.
const ITEM_POS := Vector3(0.25, 0.86, 0.03)
## Pouring: both feet planted at the car, the can lifted to the filler in
## front of him and tipped spout-down.
const POUR_POS := Vector3(0.1, 1.02, 0.42)
const POUR_TIME := 3.2
const DroppedFoodScript := preload("res://scripts/life/dropped_food.gd")

var state := State.EMPTY
var held_id := ""
var bites_left := 0

var _owner3d: Node3D
var _visual: Node3D
var _body: Dictionary
var _arms: ReloadArms
var _item: Node3D
var _t := 0.0
var _tilt := 0.0


func setup(owner3d: Node3D, visual: Node3D, body: Dictionary) -> void:
	_owner3d = owner3d
	_visual = visual
	_body = body
	# Our own IK layer, added last so it wins over the walk swing and the
	# gun poses. Only the right arm: the left keeps swinging naturally.
	_arms = ReloadArms.new()
	_arms.influence = 0.0
	_arms.solve_left = false
	_arms.right_target = HOLD_POS
	_arms.right_pole = Vector3(1.0, -1.0, -0.4)
	_arms.right_hand_dir = Vector3(-0.2, 0.6, 1.0)
	(body.skeleton as Skeleton3D).add_child(_arms)


func holding() -> bool:
	return state != State.EMPTY


## Puts a fresh item in the hand. Returns false when the hand is full.
func hold(id: String) -> bool:
	if holding():
		return false
	held_id = id
	bites_left = Food.MENU[id].bites
	_item = Food.make(id)
	_owner3d.get_tree().current_scene.add_child(_item)
	state = State.HOLD
	_t = 0.0
	_tilt = 0.0
	_place_item()
	changed.emit()
	return true


func eat() -> void:
	if state == State.HOLD and not Food.is_item(held_id):
		state = State.EAT
		_t = 0.0


## Tips the held gas can into a car's filler in front of him (Car.pour_gas).
func pour() -> void:
	if state == State.HOLD and held_id == "gas_can":
		state = State.POUR
		_t = 0.0


func _hold_pos() -> Vector3:
	return ITEM_POS if Food.is_item(held_id) else HOLD_POS


func drop() -> void:
	if state == State.HOLD:
		state = State.DROP
		_t = 0.0


## Puts the held thing away (into a car trunk): it leaves the hand at once.
func stow() -> void:
	if state == State.EMPTY:
		return
	if _item:
		_item.queue_free()
	_reset()


## The same thing, changed (an empty can filled at the pump).
func swap_item(id: String) -> void:
	if state != State.HOLD:
		return
	held_id = id
	bites_left = Food.MENU[id].bites
	changed.emit()


## Lets go at once (death, respawn): the item falls where it is.
func clear() -> void:
	if state == State.EMPTY:
		return
	if _item:
		_release_item(Vector3.ZERO)
	_reset()


func _reset() -> void:
	state = State.EMPTY
	held_id = ""
	_item = null
	changed.emit()


func _process(delta: float) -> void:
	if _arms == null:
		return
	_arms.influence = move_toward(_arms.influence, 1.0 if holding() else 0.0, delta * 6.0)
	match state:
		State.HOLD:
			_arms.right_target = _arms.right_target.lerp(_hold_pos(), minf(1.0, delta * 8.0))
			_tilt = move_toward(_tilt, 0.0, delta * 3.0)
		State.POUR:
			_pour_step(delta)
		State.EAT:
			_eat_step(delta)
		State.DROP:
			_t += delta
			var u := smoothstep(0.0, 1.0, _t / DROP_TIME)
			_arms.right_target = _hold_pos().lerp(DROP_POS, u)
			if _t >= DROP_TIME:
				var fwd := -_visual.global_basis.z
				_release_item(fwd * 1.2 + Vector3(0, 0.6, 0), true)
				Sfx.play(_owner3d, "drop", null, -6.0)
				_reset()
	if _item:
		_place_item()


## One bite: hand up to the mouth, bite, back down. Repeats until finished.
func _eat_step(delta: float) -> void:
	var info: Dictionary = Food.MENU[held_id]
	var bt: float = info.bite_time
	_t += delta
	var u := _t / bt
	var up := smoothstep(0.0, 0.35, u) * (1.0 - smoothstep(0.6, 1.0, u))
	_arms.right_target = HOLD_POS.lerp(MOUTH_POS, up)
	if Food.is_drink(held_id):
		_tilt = up * 0.9            # tip the cup toward the face to sip
	if u >= 0.45 and _t - delta < 0.45 * bt:
		bites_left -= 1
		Sfx.play(_owner3d, info.sound, null, -6.0)
		if not Food.is_drink(held_id) and _item:
			_item.scale.y = maxf(0.2, float(bites_left) / info.bites)
	if u >= 1.0:
		_t = 0.0
		if bites_left <= 0:
			if Food.is_drink(held_id):
				# the empty cup or bottle goes in the gutter
				_release_item(-_visual.global_basis.z * 0.8 + Vector3(0, 0.8, 0), false, 8.0)
			elif _item:
				_item.queue_free()
			var id := held_id
			_reset()
			ate.emit(id)


## Lift to the filler, tip it, hold while it glugs out, lower it; the can
## is empty after (it stays in the hand).
func _pour_step(delta: float) -> void:
	_t += delta
	var up := smoothstep(0.0, 0.6, _t) * (1.0 - smoothstep(POUR_TIME - 0.5, POUR_TIME, _t))
	_arms.right_target = ITEM_POS.lerp(POUR_POS, up)
	_tilt = smoothstep(0.4, 0.9, _t) * (1.0 - smoothstep(POUR_TIME - 0.8, POUR_TIME - 0.4, _t)) * 1.15
	if _t - delta < 0.8 and _t >= 0.8:
		Sfx.play(_owner3d, "fuel", null, -6.0)
	if _t >= POUR_TIME:
		held_id = "gas_can_empty"
		state = State.HOLD
		_tilt = 0.0
		poured.emit()
		changed.emit()


## Food rides in the palm, upright, facing the same way as the character;
## a can hangs from the hand by its handle, spout forward (tipped to pour).
func _place_item() -> void:
	var hand: Node3D = _body.hand_r
	var palm := hand.global_position + hand.global_basis.y.normalized() * 0.07
	if Food.is_item(held_id):
		var b := Basis(Vector3.UP, _visual.global_rotation.y + PI)
		b = Basis(b.x, _tilt) * b
		_item.global_transform = Transform3D(b, palm)
		return
	var basis := Basis(Vector3.UP, _visual.global_rotation.y)
	basis = Basis(basis.x, -_tilt) * basis
	_item.global_transform = Transform3D(basis, palm - Vector3(0, 0.04, 0))


## Hands the item over to physics. pickable = it can be picked back up.
func _release_item(velocity: Vector3, pickable := true, lifetime := 45.0) -> void:
	var dropped := RigidBody3D.new()
	dropped.set_script(DroppedFoodScript)
	dropped.set("food_id", held_id if pickable else "")
	dropped.set("lifetime", lifetime)
	_owner3d.get_tree().current_scene.add_child(dropped)
	dropped.global_transform = _item.global_transform
	_item.get_parent().remove_child(_item)
	dropped.add_child(_item)
	_item.transform = Transform3D.IDENTITY
	dropped.linear_velocity = velocity
	dropped.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	_item = null
