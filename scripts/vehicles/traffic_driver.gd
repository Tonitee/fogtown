class_name TrafficDriver
extends RefCounted
## The unseen driver of a traffic car: follows its lane through the street
## graph (scripts/vehicles/traffic.gd), and works the throttle, brake and wheel
## of the same Car physics the player uses, so traffic cars corner, brake and
## crash like any other car.
##
## Driving rules (all numbers are first guesses):
## - cruise at CRUISE m/s, slow to TURN_SPEED for corners;
## - keep a gap behind whatever is ahead in the lane (cars, the player,
##   gangsters, anyone on foot), and stop for people in the road (horn after a
##   moment);
## - pull round a parked or abandoned car if the other lane is clear,
##   otherwise wait behind it;
## - one car in a junction at a time;
## - at a dead end, pull up and stop (the traffic system clears it once you've
##   moved away).
## Shooting at the car or wrecking it makes the driver bail out and run;
## E at a stopped (or slow) traffic car does the same, and the car is yours.

const CRUISE := 10.0             # m/s (22 mph): a city street
const TURN_SPEED := 4.5
const COMFORT_DECEL := 4.0       # m/s^2 planned braking
const GAP := 3.0                 # metres kept to the car ahead when stopped
const LOOK_AHEAD := 30.0         # obstacle scan distance
## Anything further than this from the car can't be on the lane it scans
## (samples reach LOOK_AHEAD + 4 m, _on_path takes 6 m either side).
const NEAR_ONLY := LOOK_AHEAD + 4.0 + 6.0 + 5.0
const HALF_W := 0.88
const SIDE_CLEAR := 0.45         # spare room passing things
const MAX_PASS := 2.6            # most it will shift left to pass (m)
const MAX_KERB := 1.5            # ...or right, toward the kerb, round someone in the road
const HORN_AFTER := 2.0          # s stopped by someone on foot before honking

var traffic: Traffic
var car: Car
var parked := false               # reached a dead end and stopped
var stuck_time := 0.0             # s held up (traffic clears a long-stuck car out of sight)

var _a: String                    # the street it plans next, from..to
var _b: String
var _ended := false               # the path runs into a dead end
var _pts: Array[Vector3] = []     # path: lane points still ahead (the first is behind it)
var _caps: Array[float] = []      # speed cap at each point
## Junctions on the path: {node, at (index where it starts), end (index of
## its last point), held}. Indices shift down as points are passed.
var _junctions: Array[Dictionary] = []
var _offset := 0.0                # shift to the left of the lane (passing)
var _stuck_by_person := 0.0
var _horn_cool := 0.0
var _go_round := 0.0              # > 0: allowed to steer round someone standing in the road
var _active := true


func _init(p_traffic: Traffic, p_car: Car, a: String, b: String) -> void:
	traffic = p_traffic
	car = p_car
	_a = a
	_b = b
	_plan_street(true)
	if not _ended:
		_plan_street(false)


func is_active() -> bool:
	return _active and is_instance_valid(car) and car.autopilot == self


func release() -> void:
	_active = false
	if is_instance_valid(traffic):
		for j in _junctions:
			if j.held:
				traffic.release_junction(j.node, self)
	_junctions.clear()


# ------------------------------------------------------------------------ path
## Lane line of street a→b, set back from the junctions at both ends.
func _lane(a: String, b: String) -> Array[Vector3]:
	var pa: Vector3 = Traffic.NODES[a]
	var pb: Vector3 = Traffic.NODES[b]
	var dir := (pb - pa).normalized()
	var off := Traffic.lane_right(dir) * traffic.width(a, b) * 0.25
	var sa := _setback(a, b)
	var sb := _setback(b, a)
	return [pa + dir * sa + off, pb - dir * sb + off]


func _setback(node: String, other: String) -> float:
	if traffic.degree(node) == 1:
		return 4.0                          # dead end: pull up short of the edge
	return traffic.cross_width(node, other) * 0.5 + 3.0


## Appends street _a→_b to the path, plus the turn into the street after it
## (or the stop at a dead end), then moves _a/_b on to that next street.
func _plan_street(first: bool) -> void:
	if _ended:
		return
	var lane := _lane(_a, _b)
	if first:
		_add_point(car.global_position, CRUISE)
	# (otherwise the last turn already ends at this lane's start)
	var next := traffic.next_node(_a, _b)
	if next == "":
		_add_point(lane[1], 0.0)          # dead end: stop here
		_ended = true
		return
	var out := _lane(_b, next)
	var straight := _straight(lane, out)
	var cap := CRUISE if straight else TURN_SPEED
	_add_point(lane[1], cap)
	# the turn: a curve from this lane's end to the next lane's start, bent
	# through the point where the two lane lines cross
	var at := _pts.size() - 1
	var p0 := lane[1]
	var p2 := out[0]
	var ctrl := _crossing(lane[0], lane[1], out[0], out[1])
	for i in range(1, 7):
		var t := i / 6.0
		_add_point(p0.lerp(ctrl, t).lerp(ctrl.lerp(p2, t), t), cap)
	if traffic.degree(_b) >= 3:
		_junctions.append({"node": _b, "at": at, "end": _pts.size() - 1, "held": false})
	_a = _b
	_b = next


func _straight(lane: Array[Vector3], out: Array[Vector3]) -> bool:
	return (lane[1] - lane[0]).normalized().dot((out[1] - out[0]).normalized()) > 0.95


## Where line a0→a1 meets line b0→b1 (on the ground); the midpoint if parallel.
func _crossing(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3) -> Vector3:
	var d1 := Vector2(a1.x - a0.x, a1.z - a0.z)
	var d2 := Vector2(b1.x - b0.x, b1.z - b0.z)
	var den := d1.cross(d2)
	if absf(den) < 0.001:
		return a1.lerp(b0, 0.5)
	var w := Vector2(b0.x - a0.x, b0.z - a0.z)
	var t := w.cross(d2) / den
	return a0 + (a1 - a0) * t


func _add_point(p: Vector3, cap: float) -> void:
	p.y = 0.0
	_pts.append(p)
	_caps.append(cap)


## Drops points the car has passed, lets go of junctions it has left, and
## plans the next street before the path runs out.
func _advance() -> void:
	var pos := car.global_position
	pos.y = 0.0
	while _pts.size() >= 2:
		var a := _pts[0]
		var b := _pts[1]
		var ab := b - a
		var t := (pos - a).dot(ab) / maxf(ab.length_squared(), 0.0001)
		if t < 1.0:
			break
		_pts.remove_at(0)
		_caps.remove_at(0)
		for j in _junctions:
			j.at -= 1
			j.end -= 1
	while not _junctions.is_empty() and _junctions[0].end <= 0:
		if _junctions[0].held:
			traffic.release_junction(_junctions[0].node, self)
		_junctions.pop_front()
	if not _ended and _pts.size() < 10:
		_plan_street(false)


## The point LOOK metres down the path from the car's nearest point on it.
func _carrot(look: float) -> Vector3:
	var pos := car.global_position
	pos.y = 0.0
	if _pts.size() == 1:
		return _pts[0]
	var a := _pts[0]
	var b := _pts[1]
	var ab := b - a
	var t := clampf((pos - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	var at := a + ab * t
	var left := look
	var i := 1
	var from := at
	while i < _pts.size():
		var seg := _pts[i] - from
		var l := seg.length()
		if l >= left:
			return from + seg / maxf(l, 0.001) * left
		left -= l
		from = _pts[i]
		i += 1
	# past the last point: carry on straight
	var dir := (_pts[-1] - _pts[-2]).normalized() if _pts.size() >= 2 else car.global_basis.z
	return _pts[-1] + dir * left


## Distance along the path from the car to point index i.
func _dist_to(i: int) -> float:
	var pos := car.global_position
	pos.y = 0.0
	if i <= 0 or _pts.size() < 2:
		return pos.distance_to(_pts[clampi(i, 0, _pts.size() - 1)])
	var d := pos.distance_to(_pts[1])
	for k in range(1, mini(i, _pts.size() - 1)):
		d += _pts[k].distance_to(_pts[k + 1])
	return d


# --------------------------------------------------------------------- driving
## Called by Car every physics tick. Returns (steer, throttle, handbrake):
## steer + = left, throttle + = gas / - = brake, handbrake 1 = held.
func control(delta: float) -> Vector3:
	if not is_active():
		return Vector3(0, 0, 1)
	_horn_cool = maxf(_horn_cool - delta, 0.0)
	_go_round = maxf(_go_round - delta, 0.0)
	_advance()
	var v := car.velocity.dot(car.global_basis.z)

	# --- how fast it wants to go: corners, the end of the road, junctions
	var want := CRUISE
	for i in range(1, _pts.size()):
		var d := _dist_to(i)
		if d > 40.0:
			break
		want = minf(want, sqrt(_caps[i] * _caps[i] + 2.0 * COMFORT_DECEL * maxf(d - 0.5, 0.0)))
	if _ended and _pts.size() <= 2 and _dist_to(_pts.size() - 1) < 2.5 and absf(v) < 0.3:
		parked = true
	if parked:
		return Vector3(0, 0, 1)
	for j in _junctions:
		if j.held:
			continue
		var d := _dist_to(j.at) if j.at > 0 else 0.0
		if d < 14.0:
			j.held = traffic.claim_junction(j.node, self)
			if not j.held:
				want = minf(want, _stop_speed(d - 0.5))
		break                              # only the next junction matters

	# --- what's ahead: queue behind it, stop for people, pass parked cars
	var block := _scan()
	want = minf(want, block.x)
	_offset = move_toward(_offset, block.y, delta * 1.6)
	if block.z > 0.0 and absf(v) < 0.5:
		_stuck_by_person += delta
		if _stuck_by_person > HORN_AFTER and _horn_cool <= 0.0:
			_horn_cool = randf_range(3.0, 6.0)
			_go_round = 5.0
			Sfx.play(car, "horn", car.global_position + car.global_basis.z * 2.0, -4.0, 0.04)
	else:
		_stuck_by_person = 0.0

	# --- wheel: pure pursuit on a point down the lane (shifted when passing)
	var look := clampf(4.5 + absf(v) * 0.6, 4.5, 12.0)
	var target := _carrot(look)
	if absf(_offset) > 0.01:
		var dir := (_carrot(look + 1.0) - target).normalized()
		target -= Traffic.lane_right(dir) * _offset
	var rear := car.global_position - car.global_basis.z * Car.WHEELBASE * 0.5
	var local := car.global_transform.basis.inverse() * (target - rear)
	var alpha := atan2(local.x, maxf(local.z, 0.1))
	var ld := Vector2(local.x, local.z).length()
	var delta_steer := atan(2.0 * Car.WHEELBASE * sin(alpha) / maxf(ld, 1.0))
	var lock := Car.steer_lock(v)
	var steer := clampf(delta_steer / lock, -1.0, 1.0)

	# --- pedals
	stuck_time = stuck_time + delta if want < 0.5 and absf(v) < 0.5 else 0.0
	var err := want - v
	if want < 0.2 and absf(v) < 0.6:
		return Vector3(steer, 0, 1)        # standing: hold it on the handbrake
	var throttle := 0.0
	if err > 0.3:
		throttle = clampf(err * 0.45, 0.15, 1.0)
	elif err < -0.6:
		throttle = clampf(err * 0.12, -1.0, -0.1)
		if v < 0.6:
			throttle = 0.0                 # never back up
	return Vector3(steer, throttle, 0)


## The speed that still stops within `d` metres.
func _stop_speed(d: float) -> float:
	return sqrt(2.0 * COMFORT_DECEL * maxf(d, 0.0)) if d > 0.0 else 0.0


## The path's left-hand direction `s` metres ahead.
func _left_at(s: float) -> Vector3:
	var dir := _carrot(s + 1.0) - _carrot(s)
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else car.global_basis.z
	return Vector3(dir.z, 0.0, -dir.x)


## Points down the path ahead of the car: [position, direction, distance].
func _samples() -> Array:
	var out := []
	var s := 0.0
	var prev := _carrot(0.0)
	while s <= LOOK_AHEAD + 4.0:
		var nxt := _carrot(s + 1.5)
		var dir := nxt - prev
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = car.global_basis.z
		out.append([prev, dir.normalized(), s])
		prev = nxt
		s += 1.5
	return out


## Where a point sits relative to the lane ahead: (distance along it from the
## car's middle, metres to the left of the lane line, path yaw there), or
## null when it isn't near the lane ahead at all.
func _on_path(samples: Array, world: Vector3) -> Variant:
	world.y = 0.0
	var best := -1
	var best_d := 1e9
	for i in samples.size():
		var d: float = (samples[i][0] as Vector3).distance_squared_to(world)
		if d < best_d:
			best_d = d
			best = i
	if best < 0 or best_d > 36.0:
		return null
	var p: Vector3 = samples[best][0]
	var dir: Vector3 = samples[best][1]
	var rel := world - p
	var along: float = samples[best][2] + rel.dot(dir)
	if along < -6.0:
		return null                     # well behind (things alongside still count)
	var left := Vector3(dir.z, 0.0, -dir.x)
	return Vector3(along, rel.dot(left), atan2(dir.x, dir.z))


## Looks down the lane. Returns (speed limit, wanted left shift, 1 if a person
## is what stops it).
func _scan() -> Vector3:
	var limit := INF
	var shift := 0.0
	var person := 0.0
	var passing_static := INF            # distance to the parked car it's passing
	# The lane samples are only worked out once something is near enough to
	# be on the lane: most ticks nothing is, and they were most of the cost
	# of a traffic car (measured 2026-12-10).
	var samples := []
	var here := car.global_position
	# people: the player (on foot), gangsters, anyone else walking
	var bodies: Array = []
	var pl := traffic.get_tree().get_first_node_in_group("player") as Node3D
	if pl and pl.get("vehicle") == null:
		bodies.append(pl)
	for e in traffic.get_tree().get_nodes_in_group("enemies"):
		if here.distance_squared_to(e.global_position) <= NEAR_ONLY * NEAR_ONLY and not e.get("dead"):
			bodies.append(e)
	for e in traffic.get_tree().get_nodes_in_group("pedestrians"):
		bodies.append(e)
	for b in bodies:
		if here.distance_squared_to(b.global_position) > NEAR_ONLY * NEAR_ONLY:
			continue                       # nowhere near the lane ahead (cheap skip)
		if samples.is_empty():
			samples = _samples()
		var f: Variant = _on_path(samples, b.global_position)
		if f == null or f.x > LOOK_AHEAD or f.x < 0.0:
			continue
		if absf(f.y - _offset) < HALF_W + 0.45 + 0.6:
			var d: float = f.x - Car.SIZE.z * 0.5 - 0.45
			# someone just standing in the road: after a toot, give them a
			# wide berth if there's room; anyone moving, or no room: stop
			var still: bool = b is CharacterBody3D and (b as CharacterBody3D).velocity.length() < 1.0
			var room := 0.45 + 0.6 + HALF_W + SIDE_CLEAR
			var need_l: float = f.y + room            # shift left that clears them
			var need_r: float = f.y - room            # (negative) shift right that clears them
			if still and _go_round > 0.0:
				if need_l <= MAX_PASS and need_l < -need_r + 0.5 and _oncoming_clear(f.x + 10.0, need_l):
					shift = maxf(shift, need_l)
					passing_static = minf(passing_static, d)
					continue
				if need_r >= -MAX_KERB and shift <= 0.0:
					shift = minf(shift, need_r)    # nudge over toward the kerb
					passing_static = minf(passing_static, d)
					continue
			var s := _stop_speed(d - 2.0)
			if s < limit:
				limit = s
				person = 1.0
	# cars: queue behind moving ones, go round parked ones
	for c in traffic.get_tree().get_nodes_in_group("cars"):
		if c == car:
			continue
		var other := c as Car
		if here.distance_squared_to(other.global_position) > NEAR_ONLY * NEAR_ONLY:
			continue
		if samples.is_empty():
			samples = _samples()
		var f: Variant = _on_path(samples, other.global_position)
		if f == null:
			continue
		# its half extent across our lane (rough: depends how it's turned)
		var rel_yaw := absf(angle_difference(f.z, other.rotation.y))
		var across := lerpf(Car.SIZE.x * 0.5, Car.SIZE.z * 0.5, absf(sin(rel_yaw)))
		var along := lerpf(Car.SIZE.z * 0.5, Car.SIZE.x * 0.5, absf(sin(rel_yaw)))
		var moving: bool = other.velocity.length() > 1.0 or other.is_driven() \
				or (other.autopilot != null and not other.autopilot.parked)
		# moving cars: are they in the way of where we're actually driving;
		# parked ones: are they in our lane at all (then we plan round them)
		var gap_x: float = absf(f.y - (_offset if moving else 0.0)) - HALF_W - across
		if gap_x > SIDE_CLEAR:
			continue
		var d: float = f.x - Car.SIZE.z * 0.5 - along
		if f.x < 0.0:
			# alongside: keep clear of a parked car until we're past it
			if not moving and f.x > -(Car.SIZE.z + 0.5):
				shift = maxf(shift, f.y + across + HALF_W + SIDE_CLEAR)
				passing_static = minf(passing_static, 0.0)
			continue
		if moving:
			# same way: follow it; head-on (it's passing something): stop
			var follow := other.velocity.dot(Vector3(sin(f.z), 0.0, cos(f.z)))
			var s := maxf(follow, 0.0) * 0.8 + _stop_speed(d - GAP) if follow > 0.5 else _stop_speed(d - GAP)
			limit = minf(limit, s)
			continue
		# parked: shift left past it if that's enough room
		var need: float = f.y + across + HALF_W + SIDE_CLEAR    # left shift that clears it
		if need <= MAX_PASS and need > 0.0 and d < 25.0 and _oncoming_clear(f.x + 10.0, need):
			shift = maxf(shift, need)
			passing_static = minf(passing_static, d)
		else:
			# wait well back, so there's room to swing out round it later
			limit = minf(limit, _stop_speed(d - GAP - 2.5))
	if passing_static < INF:
		limit = minf(limit, 6.0)         # creep past
		# not out far enough yet (e.g. just out of a turn): ease right down
		var lat := (car.global_position - _carrot(0.0)).dot(_left_at(0.0))
		if shift - lat > 0.5 and passing_static < 8.0:
			limit = minf(limit, 2.5 + maxf(passing_static, 0.0) * 0.4)
	return Vector3(limit, shift, person)


## No car coming the other way within `ahead` metres that a `shift` would
## put us in front of.
func _oncoming_clear(ahead: float, shift: float) -> bool:
	if shift < 1.3:
		return true                      # still on our side of the line
	for c in traffic.get_tree().get_nodes_in_group("cars"):
		if c == car:
			continue
		var other := c as Car
		var l := _local(other.global_position)
		if l.z < -3.0 or l.z > ahead + 20.0:
			continue
		if other.velocity.dot(car.global_basis.z) < -0.5 and l.x > 1.0 and l.x < 6.0:
			return false
	return true


func _local(world: Vector3) -> Vector3:
	return car.global_transform.affine_inverse() * world


## Someone's taking the car, shot it or wrecked it: out the far door and run.
func bail(threat: Node3D) -> void:
	if not is_active():
		return
	release()
	car.set_autopilot(null)
	var away := car.global_position - (threat.global_position if threat else car.global_position - car.global_basis.z)
	var passenger := car.to_local(car.global_position + away).x < 0.0
	if threat == null:
		passenger = false
	FleeingDriver.spawn(car, passenger, threat)
