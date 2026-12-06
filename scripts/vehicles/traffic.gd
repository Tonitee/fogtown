class_name Traffic
extends Node3D
## Light city traffic: a handful of cars driving the streets around you so the
## city feels lived in. Cheap on purpose for the browser build: never more than
## MAX_CARS at once, all of them within a short drive of the player; they pop
## in and out deep in the fog where nobody can see it happen.
##
## The streets are a small graph of road centre lines (NODES / ROADS, world
## metres). Cars keep right, slow for corners, take turns at junctions (one car
## in a junction at a time), queue behind each other, stop for people in the
## road, and pull round parked cars when the other lane is clear. Steering and
## speed go through the same Car physics the player drives with
## (scripts/vehicles/traffic_driver.gd works the pedals and the wheel).
##
## The sports convertible (kit "sports") turns up now and then: at most one at
## a time, CONVERTIBLE_CHANCE of the spawns.
##
## Stay off the dock bike lane: cars only ever drive the lane lines built
## here, a few metres either side of a road's centre.

const MAX_CARS := 5
const SPAWN_MIN := 62.0          # deep enough in the fog to pop in unseen
const SPAWN_MAX := 115.0
const DESPAWN := 135.0
const SPAWN_GAP := 14.0          # keep this clear of other cars when spawning
const SPAWN_EVERY := 1.2         # s between spawn attempts
const CONVERTIBLE_CHANCE := 0.12
const STUCK_CLEAR := 12.0        # s stuck (e.g. someone standing in the road) before it's cleared, unseen
const ABANDONED_FAR := 90.0      # cars the player took and left: cleared past this

## Sensible everyday colours for the saloons (paint mask tints).
const SALOON_PAINTS := [
	Color(0.36, 0.14, 0.11), Color(0.16, 0.21, 0.25), Color(0.25, 0.25, 0.19), Color(0.3, 0.29, 0.26),
	Color(0.2, 0.24, 0.2), Color(0.4, 0.33, 0.2), Color(0.14, 0.15, 0.18), Color(0.45, 0.43, 0.38),
	Color(0.22, 0.17, 0.13), Color(0.3, 0.12, 0.08),
]
## The convertible comes in a few classic sports-car colours.
const SPORTS_PAINTS := [
	Color(0.52, 0.09, 0.07), Color(0.12, 0.24, 0.17), Color(0.62, 0.55, 0.4), Color(0.13, 0.17, 0.3),
]

# ------------------------------------------------------------------- street graph
## Harbor layout point -> world (HarborDistrict.ORIGIN = (-260, 0, -63.5)).
static func _h(x: float, z: float) -> Vector3:
	return Vector3(x - 260.0, 0.0, z - 63.5)


## Downtown's street grid (main.gd LINES): node "g<i><j>" sits where the
## i-th north-south line crosses the j-th east-west one.
const GRID := [-89.0, -44.0, 0.0, 44.0, 89.0]

## Road centre-line junctions and dead ends (world metres).
static var NODES := _make_nodes()
## [from, to, width]: two-way streets, one lane each way.
static var ROADS := _make_roads()


static func _make_nodes() -> Dictionary:
	var n := {
		# Harbor Avenue (downtown's east-west street carried on west)
		"av141": _h(141, 63.5),
		"av65": _h(65, 63.5),
		"avw": _h(50, 63.5),
		# old town: two cross streets, the south street, the shore road
		"s141": _h(141, 153),
		"s65": _h(65, 153),
		"s33": _h(33, 153),
		"n33": _h(33, 76),
		# the 4th district: the ring road along the river, then south to the circuit
		"d4ne": Vector3(362, 0, -89),
		"d4s": Vector3(362, 0, 318),
	}
	for i in GRID.size():
		for j in GRID.size():
			n["g%d%d" % [i, j]] = Vector3(GRID[i], 0, GRID[j])
	return n


static func _make_roads() -> Array:
	var r := [
		["g02", "av141", 8.0], ["av141", "av65", 8.0], ["av65", "avw", 8.0],
		["av141", "s141", 6.0], ["av65", "s65", 6.0],
		["s141", "s65", 6.0], ["s65", "s33", 6.0], ["s33", "n33", 6.0],
		["n33", "avw", 6.0],              # across the power station yard's lot
		["g40", "d4ne", 8.0], ["d4ne", "d4s", 8.0],
	]
	for i in GRID.size():
		for j in GRID.size():
			if i + 1 < GRID.size():
				r.append(["g%d%d" % [i, j], "g%d%d" % [i + 1, j], 8.0])
			if j + 1 < GRID.size():
				r.append(["g%d%d" % [i, j], "g%d%d" % [i, j + 1], 8.0])
	return r


var _links := {}                 # node -> [[other, width], ...]
var _junction_owner := {}        # node -> TrafficDriver holding it
var _player: Node3D
var _spawn_t := 0.0
var _rng := RandomNumberGenerator.new()
var cars: Array[Car] = []        # every car this system spawned (driving or not)


func _ready() -> void:
	_rng.randomize()
	for r in ROADS:
		for k in 2:
			var a: String = r[k]
			var b: String = r[1 - k]
			if not _links.has(a):
				_links[a] = []
			_links[a].append([b, r[2]])


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	_cleanup()
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = SPAWN_EVERY
		if _driving_count() < MAX_CARS:
			_try_spawn()


func _driving_count() -> int:
	var n := 0
	for c in cars:
		if c.autopilot != null:
			n += 1
	return n


# ----------------------------------------------------------------- graph queries
func degree(node: String) -> int:
	return _links[node].size()


func links(node: String) -> Array:
	return _links[node]


func width(a: String, b: String) -> float:
	for l in _links[a]:
		if l[0] == b:
			return l[1]
	return 8.0


## Widest street meeting at `node`, other than the one to `except`.
func cross_width(node: String, except := "") -> float:
	var w := 0.0
	for l in _links[node]:
		if l[0] != except:
			w = maxf(w, l[1])
	return w


## Picks where to go after a→b: any other street, never straight back
## (dead ends have no choice and end the trip).
func next_node(a: String, b: String) -> String:
	# streets that carry on are twice as likely as ones that end at the edge
	var options: Array[String] = []
	for l in _links[b]:
		if l[0] != a:
			options.append(l[0])
			if degree(l[0]) > 1:
				options.append(l[0])
	if options.is_empty():
		return ""
	return options[_rng.randi() % options.size()]


## One junction car at a time: true when `who` holds (or just got) `node`.
func claim_junction(node: String, who: Object) -> bool:
	var owner: Object = _junction_owner.get(node)
	if owner == null or owner == who or not is_instance_valid(owner) or not owner.is_active():
		_junction_owner[node] = who
		return true
	return false


func release_junction(node: String, who: Object) -> void:
	if _junction_owner.get(node) == who:
		_junction_owner.erase(node)


# -------------------------------------------------------------------- spawning
func _try_spawn() -> void:
	var cam := get_viewport().get_camera_3d()
	var p := _player.global_position
	for attempt in 16:
		var r: Array = ROADS[_rng.randi() % ROADS.size()]
		var a: String = r[0]
		var b: String = r[1]
		if _rng.randf() < 0.5:
			var t := a
			a = b
			b = t
		var pa: Vector3 = NODES[a]
		var pb: Vector3 = NODES[b]
		var length := pa.distance_to(pb)
		var margin := 10.0
		if length < margin * 2.0 + 4.0:
			continue
		var d := _rng.randf_range(margin, length - margin)
		var dir := (pb - pa).normalized()
		var at := pa + dir * d + lane_right(dir) * (r[2] as float) * 0.25
		var dist := at.distance_to(p)
		if dist < SPAWN_MIN or dist > SPAWN_MAX:
			continue
		if cam and dist < 85.0:
			var to := (at - cam.global_position).normalized()
			if to.dot(-cam.global_basis.z) > 0.35:
				continue                  # in front of the camera: wait for a better moment
		if not _clear_of_cars(at, SPAWN_GAP):
			continue
		_spawn(a, b, at, dir)
		return


func _clear_of_cars(at: Vector3, gap: float) -> bool:
	for c in get_tree().get_nodes_in_group("cars"):
		if (c as Node3D).global_position.distance_to(at) < gap:
			return false
	return true


func _spawn(a: String, b: String, at: Vector3, dir: Vector3) -> void:
	var sports := _rng.randf() < CONVERTIBLE_CHANCE and not _has_convertible()
	var paint: Color = SPORTS_PAINTS[_rng.randi() % SPORTS_PAINTS.size()] if sports \
			else SALOON_PAINTS[_rng.randi() % SALOON_PAINTS.size()]
	var car := Car.new(paint, "sports" if sports else "car")
	car.traffic_owned = true
	car.position = at
	car.rotation.y = atan2(dir.x, dir.z)
	add_child(car)
	car.fuel = randf_range(0.5, 0.9)
	var drv := TrafficDriver.new(self, car, a, b)
	car.set_autopilot(drv)
	cars.append(car)


func _has_convertible() -> bool:
	for c in cars:
		if c.kit == "sports":
			return true
	return false


## Clears cars far from the player: drivers out of range, and cars the player
## took or that lost their driver once they're well out of sight.
func _cleanup() -> void:
	var p := _player.global_position
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if not is_instance_valid(c):
			cars.remove_at(i)
			continue
		if c.driver != null or _player.get("_boarding") == c:
			continue
		var d := c.global_position.distance_to(p)
		var gone := false
		if c.autopilot != null:
			gone = d > DESPAWN or (c.autopilot.parked and d > SPAWN_MIN) \
					or (c.autopilot.stuck_time > STUCK_CLEAR and not _in_view(c.global_position, d))
		else:
			gone = d > ABANDONED_FAR
		if gone:
			if c.autopilot:
				c.autopilot.release()
			cars.remove_at(i)
			c.queue_free()


## Roughly: could the player be looking at this spot right now?
func _in_view(at: Vector3, dist: float) -> bool:
	if dist > 70.0:
		return false
	if dist < 25.0:
		return true
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	return (at - cam.global_position).normalized().dot(-cam.global_basis.z) > 0.3


## Right-hand side of travel direction `dir` (cars keep right).
static func lane_right(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0.0, dir.x)
