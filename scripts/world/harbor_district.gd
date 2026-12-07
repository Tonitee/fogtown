class_name HarborDistrict
extends Node3D
## The harbor district (case 1), west of downtown: layout v1 approved by
## Antonio, inspired by Porto Alegre's old port. Everything here is placed in
## the layout's own metres (x east 0..160, z south 0..160, see
## harbor/harbor_layout_v1.png); the node sits so that Harbor Avenue
## (layout z 63.5) carries on from downtown's east-west street (world z 0)
## and the district's east edge (layout x 160) meets downtown's west edge
## (world x -100).
##
## River to the north (z < 22) and west (x < 18). Quay with cranes, the
## freighter (boardable by its gangway) and the ferry pier; the warehouse row
## and gatehouse behind the flood wall; the old power station on the tip (boss
## hideout, closed for now); the old town south of the avenue: tree square,
## colonial row, the old market (walk-in courtyard), the town hall with the
## police post, the high street, houses and the hilltop church.

const ORIGIN := Vector3(-260.0, 0.0, -63.5)
const GROUND_SHADER := preload("res://shaders/psx_ground.gdshader")
const LANDMARK_SHADER := preload("res://shaders/psx_landmark.gdshader")
const WATER_SHADER := preload("res://shaders/psx_water.gdshader")
const WATER_Y := -1.2
## Roads, lots and lawns sit this far above the quay slab (same as downtown's
## roads). Closer than ~4 cm and the snapped, far-away vertices z-fight.
const SURFACE_Y := 0.045
const VIEW := 110.0
## Where the promenade ends and the cobbles begin (railing and lamps here).
const QUAY_RAIL_Z := 26.0           # big buildings stay drawn a bit further than street props
## The riverside bike lane, between the promenade's trees and the shore road.
const LANE_X0 := 27.8
const LANE_X1 := 29.8
const LANE_Z0 := 70.0
const LANE_Z1 := 159.0           # meets the lane along the south edge (2026-12-06)
const TALL_TREES := ["tree_tall_a", "tree_tall_b", "tree_tall_c", "tree_tall_d"]

const WH_COLORS := [Color8(222, 206, 170), Color8(214, 178, 116), Color8(206, 162, 142), Color8(170, 178, 180)]
const GH_COLOR := Color8(228, 212, 172)
const MK_COLOR := Color8(214, 178, 116)
const TH_COLOR := Color8(204, 198, 182)
const CH_COLOR := Color8(234, 230, 220)
const HOUSE_COLORS := [Color8(214, 160, 150), Color8(156, 180, 196), Color8(224, 200, 120),
		Color8(160, 196, 170), Color8(226, 222, 210), Color8(200, 150, 110)]

## Where the freighter's gangway meets the quay, and the deck height (layout).
const GANGWAY_FOOT := Vector3(94.0, 0.0, 26.5)
const GANGWAY_LANDING := Vector3(104.0, 3.55, 21.2)
const GANGWAY_TOP := Vector3(106.0, 3.55, 18.8)   # through a gap in the rail, onto the deck
const FREIGHTER_POS := Vector3(118.0, WATER_Y, 14.5)
const DECK_Y := WATER_Y + 4.5

var _mats := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	position = ORIGIN
	_rng.seed = 4051
	_add_water_and_land()
	_add_streets()
	_add_docks()
	_add_power_station()
	_add_old_town()
	_add_trees()
	_add_bounds()
	_add_map_spots()
	Neighbours.spawn_all(self)


## Landmarks and names for the city map (scripts/ui/city_map.gd).
func _add_map_spots() -> void:
	CityMap.add_spot("police", to_world(Vector3(143, 0, 92)))     # town hall's door, west side
	var board := CaseBoard.new()      # the precinct board by the door: the starter tip
	board.precinct = true
	add_child(board)
	board.global_position = to_world(Vector3(141.2, 0, 95.2))   # layout coords are world, not ours
	board.global_rotation.y = -PI / 2
	CityMap.add_spot("market", to_world(Vector3(108, 0, 94.5)))
	CityMap.add_spot("ferry", to_world(Vector3(60.5, 0, 18)))
	CityMap.add_spot("ship", to_world(FREIGHTER_POS))
	CityMap.add_spot("power", to_world(Vector3(33, 0, 44)))
	CityMap.add_label("HARBOR", to_world(Vector3(100, 0, 132)))
	CityMap.add_label("RIVER", to_world(Vector3(30, 0, 6)))


## A point in layout metres -> world position (for spawns, markers, tests).
static func to_world(p: Vector3) -> Vector3:
	return p + ORIGIN


# ------------------------------------------------------------------ ground
func _ground_mat(tex: String, tile: Vector2, off := Vector2.ZERO, swap := false) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [tex, tile, off, swap]
	if not _mats.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = GROUND_SHADER
		mat.set_shader_parameter("albedo_texture", load("res://models/env/ground/%s.png" % tex))
		mat.set_shader_parameter("tile_size", tile)
		mat.set_shader_parameter("offset", off)
		mat.set_shader_parameter("swap_axes", swap)
		_mats[key] = mat
	return _mats[key]


## Visual slab between layout corners (x0, z0)..(x1, z1), top at `top`.
func _slab(x0: float, z0: float, x1: float, z1: float, mat: Material, top := 0.0, depth := 0.06) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(x1 - x0, depth, z1 - z0)
	box.subdivide_width = maxi(0, ceili(box.size.x / 4.0) - 1)
	box.subdivide_depth = maxi(0, ceili(box.size.z / 4.0) - 1)
	box.material = mat
	mi.mesh = box
	mi.position = Vector3((x0 + x1) * 0.5, top - depth * 0.5, (z0 + z1) * 0.5)
	add_child(mi)


func _collider(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	add_child(body)


## A collider box between layout corners, from y0 to y1.
func _col_rect(x0: float, z0: float, x1: float, z1: float, y0 := 0.0, y1 := 10.0) -> void:
	_collider(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, y1 - y0, z1 - z0))


func _add_water_and_land() -> void:
	var wm := ShaderMaterial.new()
	wm.shader = WATER_SHADER
	wm.set_shader_parameter("albedo_texture", load("res://models/env/ground/water.png"))
	# two pieces round the land (the river north of the quay and west of the
	# shore), not one sheet under all of it: Bar Gaivota's cellar goes below
	# the water line. 4 m cells, so vertex snapping never warps a big quad.
	# (Textured in world space, so the split doesn't show.)
	for r in [[-340.0, -260.0, 160.0, 22.0], [-340.0, 22.0, 18.0, 160.0]]:
		var water := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(r[2] - r[0], r[3] - r[1])
		plane.subdivide_width = int(plane.size.x / 4.0)
		plane.subdivide_depth = int(plane.size.y / 4.0)
		plane.material = wm
		water.mesh = plane
		water.position = Vector3((r[0] + r[2]) * 0.5, WATER_Y, (r[1] + r[3]) * 0.5)
		add_child(water)
	# the land: a 2 m slab whose edge is the quay wall; downtown's own ground
	# continues east of x = 160
	var quay := _ground_mat("sidewalk", Vector2(3, 3))
	# (cut round Bar Gaivota's cellar, see _add_old_town)
	for r in _around_bar(18, 22, 160, 160):
		_slab(r[0], r[1], r[2], r[3], quay, 0.0, 2.0)
	# the bit of quay past the district edge lies on downtown's dirt (top 0):
	# it needs the same 4.5 cm lift as the roads or the two z-fight
	_slab(160, 22, 166, 34, quay, SURFACE_Y, 0.07)
	for r in _around_bar(18, 22, 160, 160):
		_col_rect(r[0], r[1], r[2], r[3], -2.0, 0.0)
	# the quay apron (Antonio's reference photo of the old port): a smooth
	# promenade along the water, a pipe railing, and old setts with grass
	# in the joints from there back to the flood wall
	_slab(48, QUAY_RAIL_Z, 160, 54.6, _ground_mat("cobble", Vector2(4, 4)), SURFACE_Y)


# ------------------------------------------------------------------ streets
func _road_ns(x0: float, x1: float, z0: float, z1: float) -> void:
	var w := x1 - x0
	var wx := x0 + ORIGIN.x
	_slab(x0, z0, x1, z1, _ground_mat("road", Vector2(w, 4), Vector2(-wx / w, 0)), SURFACE_Y)


func _road_ew(x0: float, x1: float, z0: float, z1: float) -> void:
	var w := z1 - z0
	var wz := z0 + ORIGIN.z
	_slab(x0, z0, x1, z1, _ground_mat("road", Vector2(w, 4), Vector2(-wz / w, 0), true), SURFACE_Y)


func _kerb_ew(x0: float, x1: float, z: float) -> void:
	_slab(x0, z - 0.125, x1, z + 0.125, _ground_mat("kerb", Vector2(1, 1)), 0.08, 0.08)


func _kerb_ns(x: float, z0: float, z1: float) -> void:
	_slab(x - 0.125, z0, x + 0.125, z1, _ground_mat("kerb", Vector2(1, 1), Vector2.ZERO, true), 0.08, 0.08)


func _add_streets() -> void:
	var lot := _ground_mat("lot", Vector2(4, 4))
	# Harbor Avenue: the downtown street carried on west to the power station yard
	_slab(48, 59.5, 160, 67.5, _ground_mat("road", Vector2(8, 4), Vector2(0.5, 0), true), SURFACE_Y)
	_kerb_ew(48, 160, 59.4)
	_kerb_ew(48, 160, 67.6)
	# old town streets (6 m): shore road, two cross streets, the south street
	_road_ns(30, 36, 70, 156)
	_road_ns(62, 68, 71, 156)
	_road_ns(138, 144, 71, 156)
	_road_ew(36, 160, 150, 156)
	for x in [30.0, 36.0, 62.0, 68.0, 138.0, 144.0]:
		_kerb_ns(x, 71.0, 150.0)
	_kerb_ew(36, 160, 149.9)
	_kerb_ew(36, 160, 156.1)
	# power station yard and coal heap ground, the riverside promenade
	# (cut round the bike lanes that cross the yard, so no two slabs overlap)
	_slab(18, 22, 48, 56.5, lot, SURFACE_Y)
	_slab(18, 56.5, 46, 59.5, lot, SURFACE_Y)
	_slab(18, 59.5, LANE_X0, 70, lot, SURFACE_Y)
	_slab(LANE_X1, 61.5, 48, 70, lot, SURFACE_Y)
	_slab(18, 70, LANE_X0, 160, lot, SURFACE_Y)
	_slab(LANE_X1, 70, 30, 157, lot, SURFACE_Y)
	_slab(LANE_X0, LANE_Z1, LANE_X1, 160, lot, SURFACE_Y)
	var path := _ground_mat("sidewalk", Vector2(3, 3))
	_slab(20, 70, 23, 160, path, SURFACE_Y + 0.045)
	_add_bike_lane()


## The riverside bike lane (Antonio: on the waterfront, between the road and
## the park, like the one along Porto Alegre's Orla): 2 m, two-way, painted
## red, down the promenade between the shore road's kerb and the tree line.
## Laid in 4 m pieces at the same height as the ground beside it (no
## overlapping slabs, so nothing z-fights); every sixth piece carries the
## bike symbol and arrows.
func _add_bike_lane() -> void:
	var w := LANE_X1 - LANE_X0
	var off := Vector2(-(LANE_X0 + ORIGIN.x) / w, -(LANE_Z0 + ORIGIN.z) / 4.0)
	var plain := _ground_mat("bike_lane", Vector2(w, 4), off)
	var mark := _ground_mat("bike_lane_mark", Vector2(w, 4), off)
	var i := 0
	var z := LANE_Z0
	while z < LANE_Z1 - 0.01:
		_slab(LANE_X0, z, LANE_X1, minf(z + 4.0, LANE_Z1), mark if i % 6 == 1 else plain, SURFACE_Y)
		z += 4.0
		i += 1
	# Antonio's map drawing (2026-12-06): the lane goes on round the old
	# town, along the flood-wall side of the avenue and along the south edge,
	# into the lane round downtown. North end: across the power station yard
	# (round the plant's south wall), then east between flood wall and avenue.
	GroundKit.lane(self, true, LANE_X0 + w * 0.5, 59.5, LANE_Z0, SURFACE_Y, ORIGIN)
	GroundKit.lane(self, false, 60.5, LANE_X1, 46.0, SURFACE_Y, ORIGIN)
	GroundKit.lane(self, true, 47.0, 56.5, 61.5, SURFACE_Y, ORIGIN)
	GroundKit.lane(self, false, 57.5, 48.0, 160.0, 0.06, ORIGIN)       # on the avenue's sidewalk
	GroundKit.lane(self, false, 158.0, LANE_X1, 160.0, SURFACE_Y, ORIGIN)
	# bike-share docks on the park side, in gaps between the trees, posts on
	# the park side and the bikes nosed out toward the lane
	for dz in [84.5, 140.5]:
		var dock := BikeDock.new(3, 2)
		dock.position = Vector3(24.4, SURFACE_Y, dz)
		dock.rotation.y = PI / 2
		add_child(dock)


# ------------------------------------------------------------------ docks
## Pipe railing between the promenade and the cobbles, broken for the crane
## legs and the gangway, and a street lamp every 16 m with its arm over the
## promenade.
func _add_quay_rail() -> void:
	var gaps := [[73.0, 83.0], [89.0, 99.0], [113.0, 123.0], [141.0, 151.0]]
	var x := 50.0
	while x < 158.0:
		var open := false
		for gp in gaps:
			if x + 4.0 > gp[0] and x < gp[1]:
				open = true
		if not open:
			_put("quay_rail", Vector3(x + 2.0, 0, QUAY_RAIL_Z), 0.0, Color.WHITE, 60.0)
			_col_rect(x, QUAY_RAIL_Z - 0.06, x + 4.0, QUAY_RAIL_Z + 0.06, 0, 1.05)
		x += 4.0
	for lx in [54.0, 70.0, 86.0, 102.0, 130.0, 154.0]:
		_put("quay_lamp", Vector3(lx, 0, QUAY_RAIL_Z + 0.4), PI)
		StreetLights.add_lamp(self, Vector3(lx, 7.95, QUAY_RAIL_Z + 0.4 - 1.7))
		_col_rect(lx - 0.18, QUAY_RAIL_Z + 0.22, lx + 0.18, QUAY_RAIL_Z + 0.58, 0, 8.0)



func _put(part: String, pos: Vector3, yaw := 0.0, paint := Color.WHITE, view := VIEW) -> MeshInstance3D:
	var mi := EnvProps.add(self, "harbor", part, pos, yaw, EnvProps.material("harbor", false, paint))
	mi.visibility_range_end = view
	return mi


func _add_docks() -> void:
	# warehouse row behind the quay
	var wx := [61.0, 87.0, 128.5, 153.0]
	for i in 4:
		_put("warehouse_%d" % (i + 1), Vector3(wx[i], 0, 44), 0.0, WH_COLORS[i])
		_col_rect(wx[i] - 12, 36, wx[i] + 12, 52, 0, 10)
	# the gatehouse: two solid halves either side of the 5 m arch, and the
	# block over it (the arch is 6.5 m high at the crown)
	_put("gatehouse", Vector3(108, 0, 44), 0.0, GH_COLOR)
	_col_rect(101, 34, 105.5, 54, 0, 20)
	_col_rect(110.5, 34, 115, 54, 0, 20)
	_col_rect(105.5, 34, 110.5, 54, 6.0, 20)
	# the flood wall along z 55 with three gates; the main one stands open
	# gaps sit on the 4 m panel grid, or the panels leave a gap wider than the
	# gate and its colliders turn into invisible walls
	var gaps := [[72.0, 76.0], [104.0, 112.0], [140.0, 144.0]]
	var x := 48.0
	var k := 0
	while x < 162.0:      # stops 4 m short of downtown's ring road (was 168 before the ring)
		var blocked := false
		for gp in gaps:
			if x + 4.0 > gp[0] and x < gp[1]:
				blocked = true
		if not blocked:
			var part: String = ["floodwall", "floodwall", "floodwall_graf_a", "floodwall", "floodwall_graf_b", "floodwall"][k % 6]
			if x == 144.0:
				part = "floodwall"    # filled-in panel by the east gate: keeps the graffiti where it was
			else:
				k += 1
			_put(part, Vector3(x + 2.0, 0, 55), 0.0)
		x += 4.0
	_col_rect(48, 54.6, 72, 55.4, 0, 3)
	_col_rect(76, 54.6, 104, 55.4, 0, 3)
	_col_rect(112, 54.6, 140, 55.4, 0, 3)
	_col_rect(144, 54.6, 164, 55.4, 0, 3)    # the last panel ends at 164
	for gp in gaps:
		for gx in [gp[0] - 0.45, gp[1] + 0.45]:
			_put("floodwall_post", Vector3(gx, 0, 55))
			_col_rect(gx - 0.45, 54.5, gx + 0.45, 55.5, 0, 3.6)
	_put("floodwall_gate_8m", Vector3(103.6, 0, 55.4))    # slid back behind the wall
	_put("floodwall_gate_4m", Vector3(74, 0, 55))          # the side gates are shut
	_put("floodwall_gate_4m", Vector3(142, 0, 55))
	_col_rect(72, 54.9, 76, 55.1, 0, 3)
	_col_rect(140, 54.9, 144, 55.1, 0, 3)
	# cranes on the quay, jibs out over the river
	for c in [[78.0, 0.3], [118.0, -0.4], [146.0, 0.15]]:
		_put("crane_portal", Vector3(c[0], 0, 28))
		_put("crane_top", Vector3(c[0], 9, 28), PI + c[1])
		for sx in [-3.0, 3.0]:
			for sz in [-3.0, 3.0]:
				_col_rect(c[0] + sx - 0.45, 28 + sz - 0.45, c[0] + sx + 0.45, 28 + sz + 0.45, 0, 7.5)
	_add_quay_rail()
	_add_freighter()
	# ferry pier and the island ferry tied up beside it
	_put("pier", Vector3(60.5, 0, 14))
	_put("ferry", Vector3(67.5, WATER_Y, 12))
	_col_rect(58, 6, 63, 22, -0.4, 0.0)
	# fishing pier off the promenade
	_put("pier", Vector3(10, 0, 100), PI / 2)
	_col_rect(2, 97.5, 18, 102.5, -0.4, 0.0)


func _add_freighter() -> void:
	_put("freighter", FREIGHTER_POS, -PI / 2)
	# hull, bow toward the west; the deck is walkable, the bulwark stops you
	# walking off it. Ship x runs from -30.5 (bow) to +30 (stern) in layout x.
	var cx := FREIGHTER_POS.x
	var cz := FREIGHTER_POS.z
	_col_rect(cx - 14, cz - 5.5, cx + 30, cz + 5.5, WATER_Y - 2.5, DECK_Y)
	for i in 7:   # the tapering bow, in steps
		var xa := cx - 14.0 - i * 2.4
		var hw := 5.5 * (1.0 - pow((i + 1) * 2.4 / 14.5, 1.6))
		_col_rect(xa - 2.4, cz - maxf(hw, 0.3), xa, cz + maxf(hw, 0.3), WATER_Y - 2.5, DECK_Y)
	_col_rect(cx - 16, cz - 5.6, cx + 30, cz - 5.2, DECK_Y, DECK_Y + 1.0)
	_col_rect(cx - 16, cz + 5.2, cx - 14, cz + 5.6, DECK_Y, DECK_Y + 1.0)   # gap for the gangway
	_col_rect(cx - 6, cz + 5.2, cx + 30, cz + 5.6, DECK_Y, DECK_Y + 1.0)
	_col_rect(cx + 29.6, cz - 5.5, cx + 30.2, cz + 5.5, DECK_Y, DECK_Y + 1.0)
	for yc in [-19.5, -10.5, -1.5, 7.5]:           # hatch covers
		_col_rect(cx + yc - 3.5, cz - 3.6, cx + yc + 3.5, cz + 3.6, DECK_Y, DECK_Y + 1.3)
	_col_rect(cx + 18.5, cz - 4.6, cx + 27.5, cz + 4.6, DECK_Y, DECK_Y + 12.0)   # bridge house
	# gangway: a ramp from the quay, then a short level landing over the
	# ship's side, through the gap in the rail
	_plank(GANGWAY_FOOT, GANGWAY_LANDING)
	_plank(GANGWAY_LANDING, GANGWAY_TOP)


## A steel gangway plank from a to b (layout), with hand ropes and
## invisible rails along both sides.
func _plank(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var flat_len := Vector2(d.x, d.z).length()
	var length := d.length()
	var body := StaticBody3D.new()
	body.position = (a + b) * 0.5 - Vector3(0, 0.075, 0)
	body.rotation.y = atan2(d.x, d.z)
	body.rotation.x = -atan2(d.y, flat_len)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.15, length)
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = shape.size
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.28, 0.3, 0.29)
	sm.roughness = 0.9
	bm.material = sm
	mi.mesh = bm
	body.add_child(mi)
	for s in [-0.75, 0.75]:
		var rail := CollisionShape3D.new()
		var rs := BoxShape3D.new()
		rs.size = Vector3(0.1, 1.2, length)
		rail.shape = rs
		rail.position = Vector3(s, 0.6, 0)
		body.add_child(rail)
		var rope := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.05, 0.05, length)
		rm.material = sm
		rope.mesh = rm
		rope.position = Vector3(s, 1.0, 0)
		body.add_child(rope)
	add_child(body)


func _add_power_station() -> void:
	_put("power_station", Vector3(33, 0, 44))
	_col_rect(21, 30, 45, 58, 0, 23)
	# the chimney gets its own thinner fog so it reads across the district
	var mat := ShaderMaterial.new()
	mat.shader = LANDMARK_SHADER
	mat.set_shader_parameter("albedo_texture", EnvProps.KITS["harbor"][1])
	var chimney := EnvProps.add(self, "harbor", "chimney", Vector3(33, 0, 26), 0.0, mat)
	chimney.visibility_range_end = 400.0
	_col_rect(30, 23, 36, 29, 0, 50)


# ------------------------------------------------------------------ old town
## Bar Gaivota (layout), its 16 x 11 m footprint plus walls, open down to
## the cellar: ground slabs are cut round it.
const BAR_AT := Vector3(73.75, 0.0, 103.0)
const BAR_HOLE := Rect2(68.0, 94.75, 11.5, 16.5)


## A rectangle (layout x0, z0, x1, z1) minus the bar's hole, as up to 4 rectangles.
func _around_bar(x0: float, z0: float, x1: float, z1: float) -> Array:
	var h := BAR_HOLE
	var hx1 := h.position.x + h.size.x
	var hz1 := h.position.y + h.size.y
	if h.position.x >= x1 or hx1 <= x0 or h.position.y >= z1 or hz1 <= z0:
		return [[x0, z0, x1, z1]]
	var out := []
	if h.position.y > z0:
		out.append([x0, z0, x1, h.position.y])
	if hz1 < z1:
		out.append([x0, hz1, x1, z1])
	if h.position.x > x0:
		out.append([x0, maxf(z0, h.position.y), h.position.x, minf(z1, hz1)])
	if hx1 < x1:
		out.append([hx1, maxf(z0, h.position.y), x1, minf(z1, hz1)])
	return out


func _house(kind: String, pos: Vector3, yaw: float) -> void:
	_put(kind, pos, yaw, HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()])
	var size := Vector3(8, 14, 10) if is_zero_approx(sin(yaw)) else Vector3(10, 14, 8)
	_collider(pos + Vector3(0, 7, 0), size)


func _add_old_town() -> void:
	var paving := _ground_mat("sidewalk", Vector2(3, 3))
	# avenue sidewalks, market square, the boulevard from the main gate
	# (the north one now carries the bike lane down its middle, z 56.5..58.5)
	_slab(48, 55.4, 160, 56.5, paving, 0.06)
	_slab(48, 58.5, 160, 59.4, paving, 0.06)
	_slab(36, 67.6, 160, 71, paving, 0.06)
	# old market, its entrance facing the gate
	_put("market", Vector3(108, 0, 94.5), PI, MK_COLOR)
	for w in [[88.0, 78.5, 106.4, 85.5], [109.6, 78.5, 128.0, 85.5], [88.0, 103.5, 106.4, 110.5], [109.6, 103.5, 128.0, 110.5],
			[88.0, 85.5, 95.0, 92.9], [88.0, 96.1, 95.0, 103.5], [121.0, 85.5, 128.0, 92.9], [121.0, 96.1, 128.0, 103.5]]:
		_col_rect(w[0], w[1], w[2], w[3], 0, 12)
	for lintel in [[106.4, 78.5, 109.6, 85.5], [106.4, 103.5, 109.6, 110.5], [88.0, 92.9, 95.0, 96.1], [121.0, 92.9, 128.0, 96.1]]:
		_col_rect(lintel[0], lintel[1], lintel[2], lintel[3], 5.0, 12)
	# town hall with the police post, front to the west street
	_put("town_hall", Vector3(152, 0, 92), -PI / 2, TH_COLOR)
	_col_rect(145, 80, 159, 104, 0, 12)
	# colonial row facing the cross street at x 65
	var kinds := ["colonial_a", "colonial_c", "colonial_b"]
	for i in kinds.size():
		_house(kinds[i], Vector3(73, 0, 75 + i * 8), -PI / 2)
	# ... and where the last two houses stood, Bar Gaivota: a harbour bar
	# with a gang hideout in its cellar (hideout 1, scripts/raid)
	_rng.randi()        # the two houses' colour picks: keeps every later pick as it was
	_rng.randi()
	var bar := BarGaivota.new()
	bar.position = BAR_AT
	bar.rotation.y = -PI / 2
	add_child(bar)
	# south of the high street: houses both sides of each block, the church
	var row := ["colonial_a", "colonial_b", "colonial_c", "colonial_a", "colonial_b", "colonial_a", "colonial_c"]
	var n := 0
	for xs in [[40.0, 48.0, 56.0], [72.0, 80.0, 88.0, 96.0], [148.0, 156.0]]:
		for hx in xs:
			_house(row[n % row.size()], Vector3(hx, 0, 124), PI)
			_house(row[(n + 3) % row.size()], Vector3(hx, 0, 144), 0.0)
			n += 1
	_put("church", Vector3(125, 0, 121), PI, CH_COLOR)
	_col_rect(117, 119, 121, 123, 0, 20)
	_col_rect(129, 119, 133, 123, 0, 20)
	_col_rect(121, 119, 129, 121.1, 3.5, 13)    # front over the portal
	_col_rect(119, 123, 131, 147, 0, 12)
	# paving for the squares and blocks between the buildings
	_slab(36, 71, 62, 112, paving, 0.04)
	for r in _around_bar(68, 71, 138, 150):
		_slab(r[0], r[1], r[2], r[3], paving, 0.04)
	_slab(36, 112, 62, 150, paving, 0.04)
	_slab(144, 71, 160, 150, paving, 0.04)


func _add_trees() -> void:
	# tree square
	for p in [Vector2(40, 75), Vector2(47, 76), Vector2(55, 75), Vector2(41, 83), Vector2(57, 84),
			Vector2(40, 93), Vector2(49, 99), Vector2(58, 93), Vector2(42, 106), Vector2(55, 107)]:
		_tree(Vector3(p.x, 0, p.y))
	# promenade
	var z := 74.0
	while z < 158.0:
		_tree(Vector3(25.5, 0, z))
		z += 7.0


func _tree(p: Vector3) -> void:
	var kind: String = TALL_TREES[_rng.randi() % TALL_TREES.size()]
	var tint := Color(1, 1, 1).lerp(Color(0.82, 0.95, 0.72), _rng.randf())
	EnvProps.tree(self, kind, p, _rng.randf() * TAU, _rng.randf_range(0.85, 1.1), tint)
	EnvProps.add(self, "plants", "tree_pit", p + Vector3(0, 0.065, 0))


## Invisible walls: the river's edge (gaps for the piers and the gangway are
## covered by the piers' own colliders and side rails), and the closed south
## edge of the district for now.
func _add_bounds() -> void:
	# north quay edge, split around the ferry pier (x 58..63) and the gangway (x ~103)
	_col_rect(18, 21.6, 58, 22.0, 0, 4)
	_col_rect(63, 21.6, 100, 22.0, 0, 4)
	_col_rect(106, 21.6, 160, 22.0, 0, 4)
	# downtown's dirt runs on north past the quay (x > 160): keep its west edge
	# from dropping into the river, up to downtown's north edge (world z -100)
	_col_rect(159.6, -36.5, 160, 22.0, 0, 4)
	# west shore, split around the fishing pier (z 97.5..102.5)
	_col_rect(17.6, 22, 18, 97.5, 0, 4)
	_col_rect(17.6, 102.5, 18, 160, 0, 4)
	# pier rails
	_col_rect(57.6, 6, 58, 22, 0, 1.2)
	_col_rect(63, 6, 63.4, 22, 0, 1.2)
	_col_rect(58, 5.6, 63, 6, 0, 1.2)
	_col_rect(2, 97.1, 18, 97.5, 0, 1.2)
	_col_rect(2, 102.5, 18, 102.9, 0, 1.2)
	_col_rect(1.6, 97.5, 2, 102.5, 0, 1.2)
	# south edge of the district (the hill comes later)
	_col_rect(18, 159.6, 160, 160, 0, 6)
