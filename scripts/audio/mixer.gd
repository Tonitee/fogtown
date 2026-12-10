class_name Mixer
## The game's audio buses. They are declared in res://default_bus_layout.tres
## so they exist before anything plays: the web build mixes in the browser and
## never hears buses added at run time, which left the game silent. setup()
## only fills in what is missing.
##
##   Master
##   ├─ SFX         every sound effect (volume: EFFECTS in the pause menu)
##   │  └─ Room     reverb for sounds made inside a room (add_room)
##   └─ Ambience    the city's background (volume: AMBIENCE)
##      └─ Outside  street and harbor beds, muffled while you are indoors
##
## A room is an Area3D on Sfx.ROOM_LAYER: any 3D sound that starts inside
## it also goes through the room's reverb, so a shot in the deli rings off
## the tiles and a shot in the street gets the street echo instead (Sfx.gun).

const SFX := "SFX"
const ROOM := "Room"
const AMBIENCE := "Ambience"
const OUTSIDE := "Outside"

static var _done := false


static func setup() -> void:
	if _done and AudioServer.get_bus_index(SFX) >= 0:
		return
	_done = true
	_bus(SFX, "Master")
	_bus(AMBIENCE, "Master")
	var room := _bus(ROOM, SFX)
	if AudioServer.get_bus_effect_count(room) == 0:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.35
		rv.damping = 0.6
		rv.spread = 0.8
		rv.hipass = 0.15
		rv.dry = 0.0             # the dry sound already plays on SFX
		rv.wet = 0.55
		rv.predelay_msec = 12.0
		AudioServer.add_bus_effect(room, rv)
	var out := _bus(OUTSIDE, AMBIENCE)
	if AudioServer.get_bus_effect_count(out) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(out, lp)
	GameSettings.apply()


static func _bus(bus_name: String, send: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, send)
	return i


static func set_volume(bus_name: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, linear <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.001)))


## Muffles the street and harbor beds (0 = outdoors, 1 = shut inside).
static func set_indoors(amount: float) -> void:
	var i := AudioServer.get_bus_index(OUTSIDE)
	if i < 0 or AudioServer.get_bus_effect_count(i) == 0:
		return
	if amount == _indoors_was:
		return                       # most frames: nothing changed, leave the buses alone
	_indoors_was = amount
	var lp := AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter
	lp.cutoff_hz = lerpf(20000.0, 700.0, pow(amount, 0.5))
	AudioServer.set_bus_volume_db(i, -10.0 * amount)


static var _indoors_was := -1.0


## A room's reverb: a box (centre and size in `node`'s space, turned by yaw).
static func add_room(node: Node3D, center: Vector3, size: Vector3, yaw := 0.0, amount := 0.5) -> void:
	setup()
	var area := Area3D.new()
	area.name = "RoomSound"
	area.collision_layer = Sfx.ROOM_LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	area.reverb_bus_enabled = true
	area.reverb_bus_name = ROOM
	area.reverb_bus_amount = amount
	area.reverb_bus_uniformity = 0.4
	area.position = center
	area.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	area.add_child(cs)
	node.add_child(area)
