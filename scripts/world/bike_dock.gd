class_name BikeDock
extends Node3D
## A shared-bike docking station (tools/env/build_bike.py: dock_post,
## dock_plinth, dock_totem): a row of bollards, each with a concrete strip
## and wheel channel in front, and a totem with the map at one end. Bikes
## stand in it locked, front wheel to the post. E on one takes it (free for
## now, a guess); ride up to a station and E puts a bike back in a free slot.
##
## Station space: the posts stand in a row along +X at z = 0 and face +Z;
## a docked bike stands on its strip with its back wheel to the post, nose
## out (+Z), so you ride straight out. Slots are wide enough to stand on a
## bike's left side to get on it.

const SPACING := 1.15
const BIKE_Z := 1.0               # docked bike's centre, out from its post
const PLINTH_Y := 0.06
const REACH := 3.5                # ride up this close to a free slot to dock

var slots := 5
var bikes := 4                    # how many start docked
var _held: Array = []             # slot -> Bike or null


func _init(p_slots := 5, p_bikes := 4) -> void:
	slots = p_slots
	bikes = p_bikes


func _ready() -> void:
	add_to_group("bike_docks")
	var post_mat := EnvProps.material("bike", false, Bike.FLEET)
	var x0 := -(slots - 1) * SPACING * 0.5
	_held.resize(slots)
	for i in slots:
		var x := x0 + i * SPACING
		EnvProps.add(self, "bike", "dock_post", Vector3(x, 0, 0), 0.0, post_mat)
		EnvProps.add(self, "bike", "dock_plinth", Vector3(x, 0, 0), 0.0)
		EnvProps.add_collider(self, Vector3(x, 0, 0), 0.0, [[Vector3(0.25, 0.95, 0.18), Vector3(0, 0.475, 0)]])
	var tx := x0 - SPACING * 0.5 - 0.6
	EnvProps.add(self, "bike", "dock_totem", Vector3(tx, 0, 0.2), 0.0, post_mat)
	EnvProps.add_collider(self, Vector3(tx, 0, 0.2), 0.0, [[Vector3(0.62, 2.1, 0.3), Vector3(0, 1.05, 0)],
			[Vector3(1.1, 0.3, 0.12), Vector3(0, 2.25, 0)]])
	for i in mini(bikes, slots):
		var b := Bike.new()
		get_parent().add_child.call_deferred(b)
		_place.call_deferred(b, i)


func _place(b: Bike, i: int) -> void:
	b.global_transform = slot_transform(i)
	_held[i] = b
	b.lock_in(self, i)


## Where a docked bike stands (world).
func slot_transform(i: int) -> Transform3D:
	var x := -(slots - 1) * SPACING * 0.5 + i * SPACING
	return global_transform * Transform3D(Basis(), Vector3(x, PLINTH_Y, BIKE_Z))


func slot_free(i: int) -> bool:
	return i >= 0 and i < slots and _held[i] == null


## Nearest free slot within REACH of `pos` (world), or -1.
func free_slot_near(pos: Vector3) -> int:
	var best := -1
	var best_d := REACH
	for i in slots:
		if _held[i] != null:
			continue
		var d := slot_transform(i).origin.distance_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## Rolls a bike into a slot (the nearest free one if `i` is -1) and locks it.
func take(b: Bike, i := -1) -> void:
	if i < 0:
		i = free_slot_near(b.global_position)
		if i < 0:
			for k in slots:
				if _held[k] == null:
					i = k
					break
	if i < 0:
		return
	_held[i] = b
	var tw := b.create_tween()
	tw.tween_property(b, "global_transform", slot_transform(i), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		b.lock_in(self, i)
		Sfx.play(b, "bike_lock", b.global_position, -6.0))


func release(i: int) -> void:
	if i >= 0 and i < slots:
		_held[i] = null
