class_name RaceEvent
extends Node3D
## Touring-car races at the raceway (car career, scripts/career/car_career.gd).
## A race board in the paddock by the pit garages: E on foot, pick one of
## your restored cars, pay the entry, and after a fade you're on the grid
## with three AI drivers in street saloons (scripts/career/race_driver.gd).
## Lights: 3, 2, 1, GO. Three laps; leave the car, wreck it, or wander off
## the circuit and you retire.
##
## The Touring Cup is three rounds; each round the rivals' cars carry more
## parts and drive closer to the limit. Points 10 / 6 / 4 / 3; whoever leads
## after round 3 is champion, and the champion gets a car (the career hands
## it over). All numbers are first guesses.
##
## World coordinates (this node sits at the origin).

const BOARD := Vector3(318.5, 0.0, 343.0)
const BOARD_YAW := 0.0                    # faces north, toward the pit wall
const REACH := 2.4
const LAPS := 3
const ENTRY := 50
const PRIZES := [1000, 500, 250, 0]          # Antonio, 2026-12-07
const POINTS := [10, 6, 4, 3]
const GRID_GAP := 8                        # samples (m) between grid rows
## Rival drivers: name, paint, the round they peak in.
const RIVALS := [
	["R. TEIXEIRA", Color(0.62, 0.1, 0.1)],
	["BETO KLEIN", Color(0.15, 0.3, 0.55)],
	["DUDA FONSECA", Color(0.8, 0.78, 0.72)],
]
## Rivals' pace and parts by round (1..3).
const ROUNDS := [
	{"pace": 0.84, "tune": {"engine": 0, "tyres": 0, "brakes": 0, "suspension": 0}},
	{"pace": 0.9, "tune": {"engine": 1, "tyres": 1, "brakes": 0, "suspension": 1}},
	{"pace": 0.95, "tune": {"engine": 2, "tyres": 1, "brakes": 1, "suspension": 1}},
]
## Where your car is left after the race: the paddock apron, nose west.
const PARK := Vector3(340.0, 0.0, 336.0)

var career: Node
var circuit: RaceCircuit
var player: Node3D
var menu_open := false
var racing := false

var _racers: Array[Dictionary] = []
var _phase := ""                          # "", "grid", "race", "done"
var _t := 0.0                             # race clock (s since GO)
var _count := 0.0                         # countdown left
var _finish_order: Array[Dictionary] = []
var _player_car: Car
var _retire_t := 0.0
var _round := 1
var _ui: Control
var _results: Array = []                  # [[name, pos, time, points]] for the card
var _results_t := 0.0


func _ready() -> void:
	add_to_group("interactables")
	_build_board()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	layer.add_child(_ui)


func _build_board() -> void:
	var root := Node3D.new()
	root.position = BOARD
	root.rotation.y = BOARD_YAW
	add_child(root)
	var steel := ShaderMaterial.new()
	steel.shader = preload("res://shaders/psx.gdshader")
	steel.set_shader_parameter("albedo", Color(0.34, 0.36, 0.38))
	var face := ShaderMaterial.new()
	face.shader = steel.shader
	face.set_shader_parameter("albedo", Color(0.12, 0.2, 0.3))
	for x in [-1.1, 1.1]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 2.4, 0.1)
		post.mesh = bm
		post.material_override = steel
		post.position = Vector3(x, 1.2, 0)
		root.add_child(post)
	var board := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(2.5, 1.3, 0.08)
	board.mesh = b
	board.material_override = face
	board.position = Vector3(0, 1.75, 0)
	root.add_child(board)
	EnvProps.add_collider(root, Vector3.ZERO, 0.0, [[Vector3(2.5, 2.4, 0.2), Vector3(0, 1.2, 0)]])
	var font: Font = load("res://fonts/BarlowCondensed-600.woff")
	var lines := [["TOURING CUP", 56, Color(0.9, 0.8, 0.3), 2.12], ["ENTRIES HERE", 30, Color(0.86, 0.86, 0.8), 1.8],
			["3 ROUNDS · 3 LAPS", 26, Color(0.86, 0.86, 0.8), 1.55]]
	for l in lines:
		var label := Label3D.new()
		label.text = l[0]
		label.font = font
		label.font_size = l[1]
		label.pixel_size = 0.0068
		label.modulate = l[2]
		label.outline_size = 0
		label.shaded = true
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		label.position = Vector3(0, l[3], -0.05)
		label.rotation.y = PI          # read from the north side
		root.add_child(label)


## Nearest centre-line sample within 16 m, searching round `last` first.
static func nearest_sample(c: RaceCircuit, p: Vector2, last: int) -> int:
	var m := c.pts.size()
	var best := -1
	var best_d := 16.0 * 16.0
	if last >= 0:
		for o in range(-30, 31):
			var i := (last + o + m) % m
			var d := c.pts[i].distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0:
			return best
	for i in range(0, m, 2):
		var d := c.pts[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


# --- board: interactable ---------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	player = p
	if racing or menu_open or p.vehicle != null or p.global_position.distance_to(BOARD + Vector3(0, 0, -0.8)) > REACH:
		return ""
	return "E  TOURING CUP"


func interact(p: Node3D) -> void:
	player = p
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return "TOURING CUP  ·  ROUND %d OF 3" % career.cup_round


func menu_entries() -> Array:
	var out := []
	var cars: Array = career.touring_cars()
	for i in cars.size():
		var c: Dictionary = cars[i]
		out.append({"key": str(i + 1), "name": "RACE THE " + str(c.name), "detail": "rating %d · entry $%d · prizes $%d / $%d / $%d" % [career.rating(c), ENTRY, PRIZES[0], PRIZES[1], PRIZES[2]],
				"price": ENTRY, "affordable": player.cash >= ENTRY})
	if out.is_empty():
		out.append({"key": "-", "name": "NO RACE CAR", "detail": "you need a car of your own. Max can restore one",
				"price": 0, "affordable": false, "status": "—"})
	return out


func menu_footer() -> String:
	return career.cup_standings_line()


func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	var k: int = event.physical_keycode
	if k == KEY_E or k == KEY_BACKSPACE:
		close_menu()
		return true
	if k >= KEY_1 and k <= KEY_9:
		var cars: Array = career.touring_cars()
		var i: int = k - KEY_1
		if i < cars.size():
			if player.cash < ENTRY:
				career.say("ENTRY'S $%d, DETECTIVE." % ENTRY)
			else:
				close_menu()
				player.add_cash(-ENTRY)
				career.fade(func(): start(cars[i].id), "TOURING CUP · ROUND %d" % career.cup_round)
		return true
	return false


# --- the race ----------------------------------------------------------------------
## Grid up: your car (from wherever it was) and three rivals behind the line.
## Runs under the fade.
func start(car_id: String) -> void:
	_round = career.cup_round
	_player_car = career.car_node(car_id)
	if _player_car == null:
		return
	if player.vehicle:
		player.exit_now()
	var m := circuit.pts.size()
	var cfg: Dictionary = ROUNDS[_round - 1]
	_racers.clear()
	_finish_order.clear()
	var slots := [0, 1, 2, 3]
	var player_slot := 3 if _round == 1 else 2   # start at the back for round 1
	var rival := 0
	for s in slots:
		var row: int = s / 2
		var j: int = (m - 10 - row * GRID_GAP - (s % 2) * 3) % m
		var lat: float = 2.2 if s % 2 == 0 else -2.2
		var p := circuit.pts[j] + circuit._side[j] * lat
		var t := (circuit.pts[(j + 1) % m] - circuit.pts[j]).normalized()
		var xf := Transform3D(Basis(Vector3.UP, atan2(t.x, t.y)), Vector3(p.x, 0.06, p.y))
		var r := {"idx": j, "laps": -1, "done": false, "time": 0.0, "lat": lat}
		if s == player_slot:
			_player_car.velocity = Vector3.ZERO
			_player_car.global_transform = xf
			_player_car.fuel = 1.0
			_player_car.repair()
			r.car = _player_car
			r.name = "YOU"
			r.player = true
		else:
			var spec: Array = RIVALS[rival]
			rival += 1
			var c := Car.new(spec[1], "car")
			c.career_id = "rival"
			get_parent().add_child(c)
			c.global_transform = xf
			c._home = xf
			c.apply_tune(cfg.tune)
			c.fuel = 1.0
			var d := RaceDriver.new(c, circuit, cfg.pace * randf_range(0.97, 1.02), lat)
			c.set_autopilot(d)
			r.car = c
			r.driver = d
			r.name = spec[0]
			r.player = false
		(r.car as Car).hold = true
		(r.car as Car).crash_k = 0.3
		_racers.append(r)
	player.seat_now(_player_car)
	racing = true
	RaceCircuit.racing = true
	_phase = "grid"
	_count = 4.0
	_t = 0.0
	_retire_t = 0.0


func _physics_process(delta: float) -> void:
	if _phase == "":
		_results_t = maxf(_results_t - delta, 0.0)
		if _results_t > 0.0:
			_ui.queue_redraw()
		return
	_ui.queue_redraw()
	if _phase == "grid":
		var before := ceili(_count - 1.0)
		_count -= delta
		var now := ceili(_count - 1.0)
		if now != before and now >= 1:
			Sfx.play(self, "swap", null, -2.0)
		if _count <= 1.0:
			_phase = "race"
			Sfx.play(self, "register", null, 0.0)
			for r in _racers:
				(r.car as Car).hold = false
		return
	if _phase != "race":
		return
	_t += delta
	var m := circuit.pts.size()
	for r in _racers:
		if r.done:
			continue
		var car := r.car as Car
		if not is_instance_valid(car):
			continue
		var p := Vector2(car.global_position.x, car.global_position.z)
		var near := nearest_sample(circuit, p, r.idx)
		if near < 0:
			continue
		var prev: int = r.idx
		r.idx = near
		if prev > m - 60 and near < 60:
			r.laps += 1
			if r.laps >= LAPS:
				r.done = true
				r.time = _t
				_finish_order.append(r)
				if r.player:
					_finish()
					return
				(car as Car).hold = true          # rolls to a stop past the line
		elif prev < 60 and near > m - 60:
			r.laps -= 1                          # backed over the line
	# retire: out of the car, wrecked, or off the circuit too long
	var off := true
	for r in _racers:
		if r.player:
			off = nearest_sample(circuit, Vector2(_player_car.global_position.x, _player_car.global_position.z), r.idx) < 0
	_retire_t = _retire_t + delta if off else 0.0
	if player.vehicle != _player_car or _player_car.wrecked or _retire_t > 8.0:
		_retire()


## Running order: laps done, then how far round.
func _standings() -> Array:
	var list := _racers.duplicate()
	var m := circuit.pts.size()
	list.sort_custom(func(a, b):
		if a.done != b.done:
			return a.done
		if a.done and b.done:
			return a.time < b.time
		return a.laps * m + a.idx > b.laps * m + b.idx)
	return list


func _position_of_player() -> int:
	var list := _standings()
	for i in list.size():
		if list[i].player:
			return i + 1
	return list.size()


func _finish() -> void:
	_phase = "done"
	var order := _standings()
	_results.clear()
	var pos := 0
	var won := false
	for r in order:
		var pts: int = POINTS[pos]
		_results.append([r.name, pos + 1, r.time if r.done else -1.0, pts])
		career.cup_add_points(r.name, pts)
		if r.player:
			var prize: int = PRIZES[pos]
			if prize > 0:
				player.add_cash(prize)
			won = pos == 0
		pos += 1
	Stats.gain("driving", Stats.GAIN.get("race", 1.0))
	_results_t = 9.0
	get_tree().create_timer(2.5, false).timeout.connect(func():
		career.fade(_wrap_up, "ROUND %d · %s" % [_round, "WIN" if won else "P%d" % _player_pos_in_results()]))


func _player_pos_in_results() -> int:
	for r in _results:
		if r[0] == "YOU":
			return r[1]
	return 4


func _retire() -> void:
	_phase = "done"
	_results.clear()
	var order := _standings()
	var pos := 0
	for r in order:
		if r.player:
			continue
		_results.append([r.name, pos + 1, -1.0, POINTS[pos]])
		career.cup_add_points(r.name, POINTS[pos])
		pos += 1
	_results.append(["YOU", 0, -1.0, 0])
	_results_t = 6.0
	career.say("YOU PULLED OUT? NO POINTS FOR THAT, KID.")
	career.fade(_wrap_up, "RETIRED")


## Under the fade: rivals gone, your car parked in the paddock (you in it),
## the cup moves on a round.
func _wrap_up() -> void:
	for r in _racers:
		if not r.player and is_instance_valid(r.car):
			if r.driver:
				r.driver.release()
			r.car.queue_free()
	_racers.clear()
	if is_instance_valid(_player_car):
		_player_car.hold = false
		_player_car.crash_k = 1.0
		_player_car.velocity = Vector3.ZERO
		_player_car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), PARK)
		if player.vehicle != _player_car and not player.dead:
			player.seat_now(_player_car)
	racing = false
	RaceCircuit.racing = false
	_phase = ""
	career.cup_round_done()


# --- race HUD -------------------------------------------------------------------------
func _draw_ui() -> void:
	if _phase == "" and _results_t <= 0.0:
		return
	var size := UIKit.begin(_ui)
	var cx := size.x * 0.5
	if _phase == "grid":
		var n := ceili(_count - 1.0)
		UIKit.text(_ui, Vector2(cx, size.y * 0.36), str(n) if n >= 1 else "GO", 140, UIKit.YEL if n >= 1 else UIKit.WHITE, 0, 600, 4)
		UIKit.text(_ui, Vector2(cx, size.y * 0.36 + 60), "TOURING CUP · ROUND %d" % _round, 28, UIKit.DIM, 0, 600, 4)
	elif _phase == "race":
		var me: Dictionary = {}
		for r in _racers:
			if r.player:
				me = r
		var lap := clampi(int(me.get("laps", 0)) + 1, 1, LAPS)
		UIKit.text(_ui, Vector2(cx, 96), RaceCircuit.fmt(_t), 56, UIKit.WHITE, 0, 600, 2, 0.6)
		UIKit.text(_ui, Vector2(cx, 132), "LAP %d / %d" % [lap, LAPS], 26, UIKit.DIM, 0, 600, 3, 0.6)
		var pos := _position_of_player()
		UIKit.text(_ui, Vector2(90, 420), "P%d" % pos, 84, UIKit.YEL if pos == 1 else UIKit.WHITE, -1, 600, 2, 0.6)
		UIKit.text(_ui, Vector2(96, 454), "OF %d" % _racers.size(), 24, UIKit.DIM, -1, 600, 3, 0.6)
		var y := 500.0
		var i := 1
		for r in _standings():
			UIKit.text(_ui, Vector2(96, y), "%d  %s" % [i, r.name], 24, UIKit.YEL if r.player else Color(1, 1, 1, 0.7), -1, 600, 2, 0.6)
			y += 32.0
			i += 1
	if _results_t > 0.0 and not _results.is_empty():
		var a := clampf(_results_t, 0.0, 1.0)
		var w := 520.0
		var h := 90.0 + _results.size() * 44.0
		var r0 := Rect2(cx - w * 0.5, size.y * 0.5 - h * 0.5, w, h)
		UIKit.rrect(_ui, r0, 12.0, Color(0.03, 0.035, 0.045, 0.86 * a))
		UIKit.text(_ui, Vector2(cx, r0.position.y + 46), "RESULTS · ROUND %d" % _round, 30, Color(UIKit.YEL, a), 0, 600, 4)
		var y := r0.position.y + 96.0
		for row in _results:
			var you: bool = row[0] == "YOU"
			var col := Color(UIKit.YEL if you else UIKit.WHITE, a)
			UIKit.text(_ui, Vector2(r0.position.x + 30, y), ("%d" % row[1]) if row[1] > 0 else "DNF", 28, col, -1, 600)
			UIKit.text(_ui, Vector2(r0.position.x + 100, y), row[0], 28, col, -1, 600, 2)
			var tt: String = RaceCircuit.fmt(row[2]) if row[2] > 0.0 else "—"
			UIKit.text(_ui, Vector2(r0.position.x + w - 130, y), tt, 26, Color(1, 1, 1, 0.7 * a), 1, 500)
			UIKit.text(_ui, Vector2(r0.position.x + w - 30, y), "+%d" % row[3], 26, col, 1, 600)
			y += 44.0
	UIKit.end(_ui)
