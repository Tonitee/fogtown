class_name Ambience
extends Node
## The city's background sound, mixed every frame from where you are and
## what time it is:
##
##   downtown by day     traffic and people a few streets off
##   downtown at night   a quiet street, the odd car, distant dogs barking
##   harbor by day       crowd, traffic and gulls along the waterfront
##   harbor at night     a port at night: water, engines, the odd voice
##   water               lapping against the quay, near the river
##   room tone           the hum of a room, when you are inside
##
## Outdoor beds go through the Outside bus, which is muffled and turned down
## while you are inside (Mixer.set_indoors), so the street is still there
## through the walls. Foghorns sound over the harbor now and then, more at
## night; dogs bark far off downtown at night.

const BEDS := ["amb_city_day", "amb_city_night", "amb_harbor_day", "amb_harbor_night", "amb_water", "amb_room"]
## Loudness of each bed at full weight (dB), before the AMBIENCE slider.
const LEVEL := {
	"amb_city_day": -9.0, "amb_city_night": -10.0, "amb_harbor_day": -10.0,
	"amb_harbor_night": -9.0, "amb_water": -12.0, "amb_room": -14.0,
}
## Downtown is round the origin; the harbor runs west of x = -94
## (HarborDistrict.ORIGIN.x + 166). Blend over the avenue between them.
const HARBOR_FROM_X := -60.0
const HARBOR_FULL_X := -110.0
## The river's quay line in world z (HarborDistrict.ORIGIN.z + QUAY_RAIL_Z).
const QUAY_Z := -37.5

var _players := {}
var _weight := {}
var _indoors := 0.0
var _next_horn := 25.0
var _next_dog := 15.0


func _ready() -> void:
	Mixer.setup()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for bed in BEDS:
		var p := AudioStreamPlayer.new()
		var s := Sfx.stream(bed)
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		p.stream = s
		p.bus = Mixer.AMBIENCE if bed == "amb_room" else Mixer.OUTSIDE
		p.volume_db = -80.0
		add_child(p)
		_players[bed] = p
		_weight[bed] = 0.0
	# start each bed at a different point so they never line up the same way
	for bed in BEDS:
		var p: AudioStreamPlayer = _players[bed]
		p.play(randf() * maxf(p.stream.get_length() - 1.0, 0.0))


func _process(delta: float) -> void:
	var at := _where()
	var harbor := clampf((HARBOR_FROM_X - at.x) / (HARBOR_FROM_X - HARBOR_FULL_X), 0.0, 1.0)
	var night := _night_amount()
	var inside := 1.0 if Footsteps.indoors(at) else 0.0
	_indoors = move_toward(_indoors, inside, delta * 1.5)
	Mixer.set_indoors(_indoors)
	var water := harbor * clampf(1.0 - (absf(at.z - QUAY_Z) - 10.0) / 40.0, 0.0, 1.0)
	var target := {
		"amb_city_day": (1.0 - harbor) * (1.0 - night),
		"amb_city_night": (1.0 - harbor) * night,
		"amb_harbor_day": harbor * (1.0 - night),
		"amb_harbor_night": harbor * night,
		"amb_water": water,
		"amb_room": _indoors,
	}
	for bed in BEDS:
		_weight[bed] = move_toward(_weight[bed], target[bed], delta * 0.5)
		var w: float = _weight[bed]
		var p: AudioStreamPlayer = _players[bed]
		var db: float = LEVEL[bed] + linear_to_db(maxf(w, 0.0001)) if w > 0.002 else -80.0
		# only touch the player when the level really moved, and let silent
		# beds rest: each change is a call into the page's audio on the web
		if absf(p.volume_db - db) > 0.1:
			p.volume_db = db
		if p.playing != (w > 0.002):
			if w > 0.002:
				p.play(randf() * maxf(p.stream.get_length() - 1.0, 0.0))
			else:
				p.stop()
	_one_shots(delta, at, harbor, night)


## Foghorns over the river, dogs far off in the night. Placed 3D, far away,
## so they come from somewhere.
func _one_shots(delta: float, at: Vector3, harbor: float, night: float) -> void:
	_next_horn -= delta
	if _next_horn <= 0.0:
		_next_horn = randf_range(70.0, 140.0) * (0.6 if night > 0.5 else 1.0)
		if harbor > 0.3:
			var from := Vector3(at.x + randf_range(-200.0, 200.0), 2.0, QUAY_Z - randf_range(250.0, 500.0))
			Sfx.play(self, "foghorn", from, -2.0, 0.05)
	_next_dog -= delta
	if _next_dog <= 0.0:
		_next_dog = randf_range(25.0, 60.0)
		if night > 0.6 and harbor < 0.7:
			var a := randf() * TAU
			Sfx.play(self, "dog_far", at + Vector3(cos(a), 0.0, sin(a)) * randf_range(60.0, 140.0), -6.0, 0.06)


## 0 by day, 1 at night, easing through dusk (18 to 20 h) and dawn (5 to 7 h).
func _night_amount() -> float:
	var h := WorldClock.hour()
	if h >= 20.0 or h < 5.0:
		return 1.0
	if h >= 18.0:
		return smoothstep(18.0, 20.0, h)
	if h < 7.0:
		return 1.0 - smoothstep(5.0, 7.0, h)
	return 0.0


## The player's feet (the camera, if there is no player).
func _where() -> Vector3:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p:
		return p.global_position
	return Sfx.listener_position(self)
