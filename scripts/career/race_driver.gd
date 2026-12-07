class_name RaceDriver
extends RefCounted
## An AI touring-car driver on the race circuit (scripts/world/race_circuit.gd):
## works the same Car pedals and wheel the player does (Car.autopilot), so
## it brakes, slides and crashes with the same physics.
##
## - Speed: looks up to 110 m down the centre line; each bend's radius gives
##   the fastest it can take it (lateral grip LAT_G), and it brakes in time
##   for the slowest one (BRAKE_G), times its pace (0..1, the race round's
##   difficulty).
## - Line: pure pursuit on a point down the track, shifted sideways by its
##   own lane offset, which drifts back toward the middle and swings out to
##   pass a car close ahead.
## - Off the track or stuck for a while: put back on the line (out of sight
##   tricks are for later).
## Numbers are first guesses.

const LAT_G := 12.5              # m/s^2 it will corner at, at pace 1
const BRAKE_G := 10.0            # m/s^2 it plans to brake at
const LOOK := 110                # samples (metres) scanned ahead for bends
const PASS_SHIFT := 2.6

var car: Car
var circuit: RaceCircuit
var pace := 0.92
var offset := 0.0                 # metres left of the centre line (negative = right)
var parked := false               # (TrafficDriver interface, never parked)
var stuck_time := 0.0
var idx := -1                     # nearest centre-line sample
var _active := true
var _lane := 0.0                  # the offset it wants right now
var _lane_t := 0.0
var _hold_lane := 6.0             # s keeping its grid side off the start


func _init(p_car: Car, p_circuit: RaceCircuit, p_pace: float, start_offset: float) -> void:
	car = p_car
	circuit = p_circuit
	pace = p_pace
	offset = start_offset
	_lane = start_offset


func release() -> void:
	_active = false


func bail(_threat: Node3D) -> void:
	pass                          # racers don't run off; they just keep racing


func is_active() -> bool:
	return _active and is_instance_valid(car) and car.autopilot == self


func control(delta: float) -> Vector3:
	if not is_active() or car.hold:
		return Vector3(0, 0, 1)
	var pts := circuit.pts
	var m := pts.size()
	var p := Vector2(car.global_position.x, car.global_position.z)
	idx = RaceEvent.nearest_sample(circuit, p, idx)
	var v := car.velocity.dot(car.global_basis.z)

	# --- how fast: the tightest bend coming up, braking in time for it
	var lat := LAT_G * pace * car._grip_k
	var brake := BRAKE_G * car._brake_k
	var want := car.top_speed * (0.94 + 0.06 * pace)
	for d in range(2, LOOK, 2):
		var j := (idx + d) % m
		var c := maxf(circuit._curv[j], 0.0005)
		var vc := sqrt(lat / c)
		want = minf(want, sqrt(vc * vc + 2.0 * brake * d))

	# --- lane: back toward the racing line, out round a car just ahead
	_lane_t -= delta
	_hold_lane = maxf(_hold_lane - delta, 0.0)
	var check := _lane_t <= 0.0
	if check:
		_lane_t = 0.3
		if _hold_lane <= 0.0:
			_lane = move_toward(_lane, 0.0, 0.45)
	for other in car.get_tree().get_nodes_in_group("cars"):
		if other == car:
			continue
		var oc := other as Car
		var local := car.global_transform.affine_inverse() * oc.global_position
		if local.z < -5.0 or local.z > 40.0 or absf(local.x) > 3.2:
			continue
		if absf(local.z) < 4.8:
			# alongside: give it room, move away from its side
			if check:
				_lane = clampf(offset + (-1.2 if local.x > 0.0 else 1.2), -3.6, 3.6)
			continue
		if absf(local.x) < 2.1:
			# in our lane ahead: brake so we arrive at its speed with a gap,
			# and look for a way past
			var ov := oc.velocity.dot(car.global_basis.z)
			var gap := local.z - 5.0
			want = minf(want, ov + sqrt(2.0 * brake * 0.7 * maxf(gap, 0.0)))
			if check and v > ov + 0.5:
				_lane = clampf(offset + (PASS_SHIFT if local.x <= 0.0 else -PASS_SHIFT), -3.4, 3.4)
	offset = move_toward(offset, _lane, delta * 1.8)

	# --- wheel: pure pursuit on a point down the track at its lane offset
	var look := int(clampf(5.0 + absf(v) * 0.45, 6.0, 18.0))
	var k := (idx + look) % m
	var t2 := pts[k] + circuit._side[k] * offset
	var target := Vector3(t2.x, car.global_position.y, t2.y)
	var rear := car.global_position - car.global_basis.z * Car.WHEELBASE * 0.5
	var lv := car.global_transform.basis.inverse() * (target - rear)
	var alpha := atan2(lv.x, maxf(lv.z, 0.1))
	var ld := Vector2(lv.x, lv.z).length()
	var steer_angle := atan(2.0 * Car.WHEELBASE * sin(alpha) / maxf(ld, 1.0))
	var steer := clampf(steer_angle / Car.steer_lock(v), -1.0, 1.0)

	# --- stuck (into a wall, spun round): back onto the line
	stuck_time = stuck_time + delta if absf(v) < 1.0 else 0.0
	var off_track := pts[idx].distance_to(p) > 12.0
	if stuck_time > 3.5 or off_track:
		_reset_on_line()
		return Vector3(0, 0, 1)

	var err := want - v
	var throttle := 0.0
	if err > 0.3:
		throttle = clampf(err * 0.5, 0.25, 1.0)
	elif err < -0.4:
		throttle = clampf(err * 0.3, -1.0, -0.15)
	return Vector3(steer, throttle, 0)


func _reset_on_line() -> void:
	stuck_time = 0.0
	var m := circuit.pts.size()
	var j := (idx + 4) % m
	var p := circuit.pts[j]
	var t := (circuit.pts[(j + 1) % m] - p).normalized()
	car.velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(t.x, t.y)), Vector3(p.x, car.global_position.y, p.y))
	offset = 0.0
	_lane = 0.0
