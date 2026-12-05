class_name DailyJobs
extends Node
## The contractor's daily work: two simple jobs a day, paid in cash the
## moment they're done. Each in-game day rolls a fresh pair from the pools
## below, seeded by the day number so the same day always offers the same work.
##
##   CREW     take down a small gangster crew posted somewhere in town
##   PARCEL   carry a parcel to a doorstep and press E to drop it off
##
## There's no world clock yet, so a "day" is DAY_LENGTH real seconds.
## A job you've taken carries over into the next day until it's done;
## only open or finished slots get replaced at dawn.
## Every number here (day length, rewards, crew sizes, spots) is a first guess.

signal changed

const DAY_LENGTH := 20.0 * 60.0
const SLOTS := 2

enum Status { OPEN, ACTIVE, DONE }

## Where crews hang out: [name, position, facing yaw]. Away from the test crew
## on the north street and the yurei to the east.
const CREW_SPOTS := [
	["SOUTH STREET", Vector3(0.5, 0.1, 58.0), PI],
	["EAST END", Vector3(62.0, 0.1, -0.5), PI / 2],
	["WEST END", Vector3(-62.0, 0.1, 0.5), -PI / 2],
	["NORTH END", Vector3(-0.5, 0.1, -64.0), 0.0],
]
## Doorsteps on the sidewalks, between the street trees: [name, position].
const DROP_SPOTS := [
	["NORTH 36", Vector3(5.6, 0.0, -36.0)],
	["SOUTH 48", Vector3(-5.6, 0.0, 48.0)],
	["EAST 36", Vector3(36.0, 0.0, 5.6)],
	["WEST 48", Vector3(-48.0, 0.0, -5.6)],
	["SOUTH 72", Vector3(5.6, 0.0, 72.0)],
	["EAST 60", Vector3(60.0, 0.0, -5.6)],
]
const CREW_OFFSETS := [Vector3(0, 0, 0), Vector3(2.4, 0, 1.6), Vector3(-2.2, 0, 2.0)]

var player: Node3D
var day := 1
var day_left := DAY_LENGTH
## [{kind, title, detail, reward, status, where, pos, crew}]
var jobs: Array = []

var _hud: Node


func _ready() -> void:
	add_to_group("daily_jobs")
	_roll_day()


func _process(delta: float) -> void:
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	day_left -= delta
	if day_left <= 0.0:
		day += 1
		day_left = DAY_LENGTH
		_roll_day()
		_message("NEW DAY. THE CONTRACTOR HAS WORK.")
	for j in jobs:
		if j.status == Status.ACTIVE and j.kind == "crew" and _crew_down(j):
			_complete(j)


## Time passes all at once (sleeping): `seconds` of real day time.
func skip(seconds: float) -> void:
	day_left -= seconds
	var rolled := false
	while day_left <= 0.0:
		day += 1
		day_left += DAY_LENGTH
		_roll_day()
		rolled = true
	if rolled:
		_message("NEW DAY. THE CONTRACTOR HAS WORK.")


## Fresh offers for every slot that isn't in progress.
func _roll_day() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = day * 7919 + 13
	var crew_spot: Array = CREW_SPOTS[rng.randi() % CREW_SPOTS.size()]
	var drop: Array = DROP_SPOTS[rng.randi() % DROP_SPOTS.size()]
	var size := 2 + rng.randi() % 2
	var offers := [
		{"kind": "crew", "title": "BREAK UP A CREW", "where": crew_spot[0],
			"detail": "%d GANGSTERS, %s" % [size, crew_spot[0]],
			"reward": 25 + size * 5, "pos": crew_spot[1], "yaw": crew_spot[2], "size": size},
		{"kind": "parcel", "title": "DELIVER A PARCEL", "where": drop[0],
			"detail": "DOORSTEP AT " + drop[0],
			"reward": 15 + roundi(drop[1].length() / 8.0), "pos": drop[1]},
	]
	if jobs.is_empty():
		for o in offers:
			jobs.append(_offer(o))
	else:
		for i in SLOTS:
			if jobs[i].status != Status.ACTIVE:
				# replace with the new offer of the same kind
				jobs[i] = _offer(offers[i])
	changed.emit()


func _offer(o: Dictionary) -> Dictionary:
	var j := o.duplicate()
	j.status = Status.OPEN
	j.crew = []
	return j


func open_count() -> int:
	return jobs.filter(func(j): return j.status == Status.OPEN).size()


func active_jobs() -> Array:
	return jobs.filter(func(j): return j.status == Status.ACTIVE)


func take(i: int) -> bool:
	if i < 0 or i >= jobs.size() or jobs[i].status != Status.OPEN:
		return false
	var j: Dictionary = jobs[i]
	j.status = Status.ACTIVE
	if j.kind == "crew":
		_spawn_crew(j)
	else:
		_spawn_drop(j)
	changed.emit()
	return true


## Waypoints for the HUD: [{pos, label}]
func waypoints() -> Array:
	var out := []
	for j in active_jobs():
		if j.kind == "crew":
			# point at the nearest one still standing
			var best: Node3D
			for g in j.crew:
				if is_instance_valid(g) and not g.dead and (best == null or \
						g.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position)):
					best = g
			if best:
				out.append({"pos": best.global_position + Vector3(0, 2.3, 0), "label": "CREW"})
		else:
			out.append({"pos": j.pos + Vector3(0, 1.2, 0), "label": "DROP"})
	return out


## One-line status for the HUD tracker.
func tracker_line(j: Dictionary) -> String:
	if j.kind == "crew":
		var left := 0
		for g in j.crew:
			if is_instance_valid(g) and not g.dead:
				left += 1
		return "CREW AT %s  %d LEFT" % [j.where, left]
	return "PARCEL TO %s" % j.where


# --- crew ----------------------------------------------------------------------
func _spawn_crew(j: Dictionary) -> void:
	var yaw: float = j.yaw
	var basis := Basis(Vector3.UP, yaw)
	for k in j.size:
		var g := Gangster.new()
		g.position = j.pos + basis * CREW_OFFSETS[k]
		g.rotation.y = yaw + randf_range(-0.4, 0.4)
		g.player = player
		g.respawn_time = 1.0e9      # a job crew stays down
		get_tree().current_scene.add_child(g)
		var main := get_tree().current_scene
		if main.has_method("_on_enemy_killed"):
			g.killed.connect(main._on_enemy_killed)
		j.crew.append(g)


func _crew_down(j: Dictionary) -> bool:
	for g in j.crew:
		if is_instance_valid(g) and not g.dead:
			return false
	return true


# --- parcel --------------------------------------------------------------------
func _spawn_drop(j: Dictionary) -> void:
	var spot := ParcelDrop.new()
	spot.job = j
	spot.jobs = self
	get_tree().current_scene.add_child(spot)
	spot.global_position = j.pos
	j.drop = spot


func deliver(j: Dictionary) -> void:
	if j.status != Status.ACTIVE:
		return
	if j.has("drop") and is_instance_valid(j.drop):
		j.drop.queue_free()
	_complete(j)


# --- payout --------------------------------------------------------------------
func _complete(j: Dictionary) -> void:
	j.status = Status.DONE
	player.add_cash(j.reward)
	Stats.count("jobs")
	Stats.gain("charm", Stats.GAIN.job)
	if j.has("drop"):
		Stats.gain("strength", Stats.GAIN.carry)   # hauled the parcel there
	Sfx.play(player, "cash")
	_message("JOB DONE")   # the cash line (+$N) follows from add_cash
	# The crew's bodies get cleared away after a while.
	for g in j.crew:
		if is_instance_valid(g):
			get_tree().create_timer(20.0, false).timeout.connect(g.queue_free)
	changed.emit()


func _message(text: String) -> void:
	if _hud and _hud.has_method("message"):
		_hud.message(text, Color(0.62, 0.8, 0.5))
