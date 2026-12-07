class_name RaceCircuit
extends Node3D
## The race circuit in the 4th district's lower right (Antonio pasted the
## Tarumã layout there on his map drawing, 2026-12-06): an original track in
## the same shape and spirit, a fast 9-turn country circuit, scaled to the
## city at about 790 m a lap. Grey asphalt with white edge lines, red and
## white kerbs through the corners, a chequered start line under a gantry,
## a pit wall, a row of pit garages and a small grandstand on the infield.
##
## Drive any car (or ride a bike) over the line and a lap timer starts; the
## best lap is kept in the save (SaveGame "race" section).
##
## World coordinates (this node sits at the origin, under EastDistrict).

const PSX_SHADER := preload("res://shaders/psx.gdshader")

## Centre line, in lap order from the start line (traced from his diagram at
## 0.56 m per pixel; tools: project files district4/track_pts.py).
const POINTS := [
	Vector2(284.8, 318.0), Vector2(318.4, 315.8), Vector2(339.7, 300.1), Vector2(345.3, 267.6),
	Vector2(344.2, 231.2), Vector2(333.0, 208.8), Vector2(310.0, 202.1), Vector2(270.8, 202.6),
	Vector2(242.8, 188.1), Vector2(214.8, 164.0), Vector2(196.3, 151.1), Vector2(182.9, 159.0),
	Vector2(185.1, 173.5), Vector2(203.6, 183.6), Vector2(226.0, 194.8), Vector2(251.2, 216.1),
	Vector2(269.1, 238.5), Vector2(271.4, 259.8), Vector2(260.2, 271.0), Vector2(244.5, 267.6),
	Vector2(228.8, 256.4), Vector2(205.3, 246.3), Vector2(175.6, 250.8), Vector2(150.4, 273.2),
	Vector2(143.7, 296.7), Vector2(157.1, 315.2), Vector2(195.2, 318.6), Vector2(240.0, 318.6),
]
const HALF_W := 5.0              # 10 m of asphalt
const KERB_W := 1.2
const KERB_RADIUS := 45.0        # kerbs where the line bends tighter than this
const TRACK_Y := 0.045           # asphalt top: like the streets, over the grass
const CHECKS := 4                # lap = pass every quarter in order, then the line

const COL_LINE := Color(0.78, 0.78, 0.74)
const COL_RED := Color(0.62, 0.13, 0.1)
const COL_WHITE := Color(0.8, 0.8, 0.76)
const COL_BLACK := Color(0.08, 0.08, 0.09)
const COL_CONCRETE := Color(0.52, 0.51, 0.48)
const COL_STEEL := Color(0.36, 0.38, 0.4)
const COL_ROOF := Color(0.3, 0.32, 0.33)
const COL_DOOR := Color(0.16, 0.17, 0.18)
const COL_PAINT := Color(0.62, 0.6, 0.55)
const COL_SEAT := Color(0.24, 0.34, 0.46)

static var best_lap := 0.0        # seconds, 0 = none yet (kept in the save)
## A touring race is on (scripts/career/race_event.gd draws its own timer).
static var racing := false

var pts := PackedVector2Array()   # 1 m samples round the lap, from the start line
var _side := PackedVector2Array() # unit normal to the left of travel at each sample
var _curv := PackedFloat32Array() # 1 / radius at each sample
var _mats := {}

# lap timing
var _player: Node3D
var _idx := -1                    # nearest sample to the player's vehicle
var _lap_t := -1.0                # running lap time (< 0: not on a timed lap)
var _next_check := 0
var _last_lap := 0.0
var _ui: Control


func _ready() -> void:
	add_to_group("race_circuit")
	add_to_group("save_state")
	_sample()
	_build_track()
	_build_start()
	_build_pits()
	_build_stand()
	CityMap.add_spot("race", Vector3(pts[0].x, 0, pts[0].y + 9.0))
	CityMap.add_label("RACEWAY", Vector3(250, 0, 232))
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_timer)
	layer.add_child(_ui)


# ------------------------------------------------------------------ geometry
static func _cr(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)


## Smooth closed Catmull-Rom curve through POINTS, resampled every metre.
func _sample() -> void:
	var dense := PackedVector2Array()
	var n := POINTS.size()
	for i in n:
		for k in 40:
			dense.append(_cr(POINTS[(i - 1 + n) % n], POINTS[i], POINTS[(i + 1) % n], POINTS[(i + 2) % n], k / 40.0))
	pts.append(dense[0])
	var acc := 0.0
	for i in dense.size():
		var a := dense[i]
		var b := dense[(i + 1) % dense.size()]
		var d := a.distance_to(b)
		acc += d
		while acc >= 1.0:
			acc -= 1.0
			pts.append(a.lerp(b, 1.0 - acc / d))
	pts.remove_at(pts.size() - 1)
	var m := pts.size()
	for i in m:
		var t := (pts[(i + 1) % m] - pts[(i - 1 + m) % m]).normalized()
		_side.append(Vector2(t.y, -t.x))
		var a := pts[(i - 4 + m) % m]
		var b := pts[i]
		var c := pts[(i + 4) % m]
		var area := absf((b - a).cross(c - a)) * 0.5
		_curv.append(4.0 * area / maxf(a.distance_to(b) * b.distance_to(c) * a.distance_to(c), 0.001))


func lap_length() -> float:
	return pts.size()


func _mat(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PSX_SHADER
		m.set_shader_parameter("albedo", col)
		_mats[key] = m
	return _mats[key]


## A band alongside the centre line from offset a to b (metres to the left
## of travel; negative = right), samples i0..i1, at height y.
func _band(st: SurfaceTool, i0: int, i1: int, a: float, b: float, y: float) -> void:
	var m := pts.size()
	for i in range(i0, i1):
		var j := i % m
		var k := (i + 1) % m
		var p0 := pts[j] + _side[j] * a
		var p1 := pts[j] + _side[j] * b
		var q0 := pts[k] + _side[k] * a
		var q1 := pts[k] + _side[k] * b
		var v := [Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(q1.x, y, q1.y), Vector3(q0.x, y, q0.y)]
		# wind them so they face up whichever side of the line they're on
		if b < a:
			st.add_vertex(v[0]); st.add_vertex(v[2]); st.add_vertex(v[1])
			st.add_vertex(v[0]); st.add_vertex(v[3]); st.add_vertex(v[2])
		else:
			st.add_vertex(v[0]); st.add_vertex(v[1]); st.add_vertex(v[2])
			st.add_vertex(v[0]); st.add_vertex(v[2]); st.add_vertex(v[3])


func _mesh(st: SurfaceTool, mat: Material, view := 160.0) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_end = view
	add_child(mi)
	return mi


func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _build_track() -> void:
	var m := pts.size()
	# asphalt in 2 m x 3.3 m cells (PS1 tessellation), split in four pieces so
	# each stays a manageable size for culling
	var quarter := m / 4
	for q in 4:
		var st := _new_st()
		var i0 := q * quarter
		var i1 := m if q == 3 else (q + 1) * quarter
		for w in 3:
			var a := -HALF_W + w * (2.0 * HALF_W / 3.0)
			_band(st, i0, i1, a, a + 2.0 * HALF_W / 3.0, TRACK_Y)
		_mesh(st, GroundKit.mat("asphalt", Vector2(4, 4)), 220.0)
	# collision: one flat trimesh over asphalt and kerbs, level with the
	# asphalt (cars meet the same small step as at the city's kerbless roads)
	var col := _new_st()
	_band(col, 0, m, -HALF_W - KERB_W, HALF_W + KERB_W, TRACK_Y)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col.commit().get_faces())
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	# white edge lines
	var lines := _new_st()
	_band(lines, 0, m, HALF_W - 0.45, HALF_W - 0.2, TRACK_Y + 0.006)
	_band(lines, 0, m, -HALF_W + 0.2, -HALF_W + 0.45, TRACK_Y + 0.006)
	_mesh(lines, _mat(COL_LINE))
	# kerbs: red and white, a metre each, on both edges through the bends
	var red := _new_st()
	var white := _new_st()
	for i in m:
		if _curv[i] < 1.0 / KERB_RADIUS:
			continue
		var st := red if (i / 1) % 2 == 0 else white
		_band(st, i, i + 1, HALF_W, HALF_W + KERB_W, TRACK_Y + 0.012)
		_band(st, i, i + 1, -HALF_W, -HALF_W - KERB_W, TRACK_Y + 0.012)
	_mesh(red, _mat(COL_RED))
	_mesh(white, _mat(COL_WHITE))


## Chequered start line, a grid box either side, and the start gantry.
func _build_start() -> void:
	var black := _new_st()
	var white := _new_st()
	for row in 2:
		for col in 10:
			var st := black if (row + col) % 2 == 0 else white
			_band(st, row, row + 1, -HALF_W + col, -HALF_W + col + 1.0, TRACK_Y + 0.01)
	_mesh(black, _mat(COL_BLACK))
	_mesh(white, _mat(COL_WHITE))
	# the gantry: two steel legs off the track and a beam with five lamps
	var p := pts[1]
	var s := _side[1]
	var yaw := atan2(s.x, s.y)       # the boxes' local Z runs across the track
	for e in [-1.0, 1.0]:
		var leg: Vector2 = p + s * e * (HALF_W + 2.2)
		_box(Vector3(leg.x, 3.4, leg.y), Vector3(0.5, 6.8, 0.5), yaw, COL_STEEL, true)
	_box(Vector3(p.x, 6.6, p.y), Vector3(0.6, 0.8, 2.0 * HALF_W + 5.0), yaw, COL_STEEL, false)
	for k in 5:
		var at: Vector2 = p + s * (k - 2.0) * 1.4
		_box(Vector3(at.x, 6.0, at.y), Vector3(0.5, 0.5, 0.9), yaw, COL_RED if k % 2 == 0 else COL_BLACK, false)


## A box at `center` turned to `yaw` (its local Z across the track), with an
## optional collider.
func _box(center: Vector3, size: Vector3, yaw: float, col: Color, solid := true) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = maxi(0, ceili(size.x / 4.0) - 1)
	bm.subdivide_depth = maxi(0, ceili(size.z / 4.0) - 1)
	bm.subdivide_height = maxi(0, ceili(size.y / 4.0) - 1)
	mi.mesh = bm
	mi.material_override = _mat(col)
	mi.position = center
	mi.rotation.y = yaw
	mi.visibility_range_end = 140.0
	add_child(mi)
	if solid:
		EnvProps.add_collider(self, center - Vector3(0, size.y * 0.5, 0), yaw,
				[[size, Vector3(0, size.y * 0.5, 0)]])


## The paddock south of the start straight: a pit lane behind a low concrete
## wall, a row of eight garages, and a big apron the east road runs into.
func _build_pits() -> void:
	var z_wall := 324.6
	var x0 := 236.0
	var x1 := 326.0
	_box(Vector3((x0 + x1) * 0.5, 0.5, z_wall), Vector3(x1 - x0, 1.0, 0.5), 0.0, COL_CONCRETE)
	# the apron and pit lane (asphalt), from the wall back to the garages and
	# east to the east road
	GroundKit.slab(self, 180.0, 325.0, 366.0, 346.0, GroundKit.mat("asphalt", Vector2(4, 4)), 0.045)
	var body := StaticBody3D.new()
	body.position = Vector3(273.0, 0.02, 335.5)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(186.0, 0.05, 21.0)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	# garages: a long low block, doors facing the track
	var gz := 352.0
	_box(Vector3(281.0, 2.4, gz), Vector3(64.0, 4.8, 12.0), 0.0, COL_PAINT)
	_box(Vector3(281.0, 5.0, gz - 0.8), Vector3(66.0, 0.4, 14.0), 0.0, COL_ROOF, false)
	for k in 8:
		var gx := 253.0 + k * 8.0
		_box(Vector3(gx, 1.7, gz - 6.02), Vector3(6.2, 3.4, 0.1), 0.0, COL_DOOR, false)
	# race control on top, glass all round
	_box(Vector3(256.0, 6.8, gz - 1.0), Vector3(12.0, 3.2, 8.0), 0.0, COL_PAINT, false)
	_box(Vector3(256.0, 7.1, gz - 5.06), Vector3(11.0, 1.4, 0.1), 0.0, Color(0.2, 0.26, 0.3), false)


## A small covered grandstand on the infield, looking across the start
## straight at the pits.
func _build_stand() -> void:
	var cx := 222.0
	var z := 304.0                 # front row; rows climb back (north)
	var w := 34.0
	for r in 6:
		var h := 0.5 + r * 0.55
		_box(Vector3(cx, h * 0.5, z - r * 1.1), Vector3(w, h, 1.1), 0.0, COL_CONCRETE if r % 2 == 0 else COL_SEAT)
	_box(Vector3(cx, 2.2, z - 6.9), Vector3(w, 4.4, 0.4), 0.0, COL_CONCRETE)
	for e in [-1.0, 0.0, 1.0]:
		_box(Vector3(cx + e * (w * 0.5 - 0.3), 3.6, z - 6.4), Vector3(0.3, 7.2, 0.3), 0.0, COL_STEEL)
	_box(Vector3(cx, 7.3, z - 3.6), Vector3(w + 1.0, 0.3, 8.0), 0.0, COL_ROOF, false)


# ------------------------------------------------------------------ lap timer
func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var ride: Node3D = null
	if _player.get("vehicle") and _player.call("is_seated"):
		ride = _player.vehicle
	elif _player.call("is_riding"):
		ride = _player.bike
	if ride == null:
		_stop()
		return
	var p := Vector2(ride.global_position.x, ride.global_position.z)
	var near := _nearest(p)
	if near < 0:
		_stop()
		return
	var m := pts.size()
	var prev := _idx
	_idx = near
	if _lap_t >= 0.0:
		_lap_t += delta
	if prev < 0:
		return
	var step := (near - prev + m) % m
	if step > m / 2:
		step -= m                   # went backwards
	if step < 0 and _lap_t >= 0.0 and prev - near > 12:
		_stop()                     # turned round: no lap
		return
	# crossing the line forwards: start (or finish) a lap
	if step > 0 and prev > m - 60 and near < 60:
		if _lap_t >= 0.0 and _next_check >= CHECKS - 1:
			_finish_lap()
		_lap_t = 0.0
		_next_check = 0
		_ui.queue_redraw()
		return
	if _lap_t >= 0.0 and _next_check < CHECKS - 1 and near >= (_next_check + 1) * m / CHECKS \
			and near < (_next_check + 1) * m / CHECKS + 80:
		_next_check += 1
	if _lap_t >= 0.0 or racing:
		_ui.queue_redraw()


## Nearest sample within 14 m of the centre line (on the track or its
## kerbs and grass verge), searching round the last one when we have it.
func _nearest(p: Vector2) -> int:
	var m := pts.size()
	var best := -1
	var best_d := 14.0 * 14.0
	if _idx >= 0:
		for o in range(-40, 41):
			var i := (_idx + o + m) % m
			var d := pts[i].distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0:
			return best
	for i in range(0, m, 2):
		var d := pts[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


func _stop() -> void:
	if _idx >= 0 or _lap_t >= 0.0:
		_idx = -1
		_lap_t = -1.0
		_next_check = 0
		_ui.queue_redraw()


func _finish_lap() -> void:
	_last_lap = _lap_t
	var hud := get_tree().get_first_node_in_group("hud")
	var best := best_lap <= 0.0 or _lap_t < best_lap
	if best:
		best_lap = _lap_t
	if hud and hud.has_method("message"):
		hud.message(("NEW BEST LAP  " if best else "LAP  ") + fmt(_lap_t), UIKit.YEL if best else UIKit.TEXT)


static func fmt(t: float) -> String:
	var mins := int(t / 60.0)
	return "%d:%05.2f" % [mins, t - mins * 60.0]


func _draw_timer() -> void:
	if _idx < 0 or racing:
		return
	var size := UIKit.begin(_ui)
	var cx := size.x * 0.5
	if _lap_t >= 0.0:
		UIKit.text(_ui, Vector2(cx, 96), fmt(_lap_t), 64, UIKit.WHITE, 0, 600, 2, 0.6)
		var sub := "LAP"
		if best_lap > 0.0:
			sub += "   BEST " + fmt(best_lap)
		UIKit.text(_ui, Vector2(cx, 134), sub, 26, UIKit.DIM, 0, 600, 3, 0.6)
	else:
		var hint := "CROSS THE LINE TO START A LAP"
		if best_lap > 0.0:
			hint += "   BEST " + fmt(best_lap)
		UIKit.text(_ui, Vector2(cx, 110), hint, 26, UIKit.DIM, 0, 600, 3, 0.6)
	UIKit.end(_ui)


# ------------------------------------------------------------------ save
func save_state(cfg: ConfigFile) -> void:
	if best_lap > 0.0:
		cfg.set_value("race", "best_lap", snappedf(best_lap, 0.01))


func load_state(cfg: ConfigFile) -> void:
	best_lap = float(cfg.get_value("race", "best_lap", 0.0))
