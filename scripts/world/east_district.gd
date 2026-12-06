class_name EastDistrict
extends Node3D
## The 4th district, east of downtown (Antonio's map drawing, 2026-12-06,
## layout plan district4_layout_v2): the river carried on east along the
## north shore with a riverside walk, downtown's north ring road carried on
## east along the river and then south down the district's east edge to the
## race circuit, the red bike lane outside it all the way, tree lines on both
## sides of the ring, and the race circuit (scripts/world/race_circuit.gd)
## in the lower right. The middle is open parkland for now.
##
## World coordinates throughout (this node sits at the origin).

const WATER_SHADER := preload("res://shaders/psx_water.gdshader")
const PSX_SHADER := preload("res://shaders/psx.gdshader")
const TALL_TREES := ["tree_tall_a", "tree_tall_b", "tree_tall_c", "tree_tall_d"]

const WATER_Y := -1.2              # same river level as the harbor
const SHORE_Z := -106.0            # the quay edge along the north shore
const WEST := 100.0                # downtown's east edge
const EAST := 385.0                # the district's east edge
const SOUTH := 365.0
const RING_Z := -89.0              # the north ring road's centre line (downtown's)
const EAST_X := 362.0              # the east road's centre line
const ROAD_END := 325.0            # the east road runs down into the paddock here
const LANE_C := 94.5               # bike lane centre, 5.5 m out from the ring's centre line
const Y := 0.045                   # roads, lanes and walks sit this high over the grass

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4444
	_add_river()
	_add_ground()
	_add_roads()
	_add_lanes()
	_add_trees()
	_add_bounds()
	var circuit := RaceCircuit.new()
	add_child(circuit)
	CityMap.add_label("4TH DISTRICT", Vector3(235, 0, 40))


## The river carried on east past downtown: water from the harbor's edge
## (x -100) east, and a riverside walk on a stone quay along the shore with
## the harbor's pipe railing and lamps.
func _add_river() -> void:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 294)
	plane.subdivide_width = 149        # 4 m cells, like the harbor's river
	plane.subdivide_depth = 73
	var wm := ShaderMaterial.new()
	wm.shader = WATER_SHADER
	wm.set_shader_parameter("albedo_texture", load("res://models/env/ground/water.png"))
	plane.material = wm
	water.mesh = plane
	water.position = Vector3(200, WATER_Y, SHORE_Z - 147.0)
	add_child(water)
	# the quay: a 2 m stone slab whose face is the river wall, the walk on top
	var walk := GroundKit.mat("sidewalk", Vector2(3, 3))
	GroundKit.slab(self, -100, SHORE_Z, EAST, -100, walk, 0.0, 2.0)
	GroundKit.wall(self, -100, SHORE_Z, EAST, -100, -2.0, 0.0)
	var x := -100.0
	var n := 0
	while x < EAST - 0.1:
		EnvProps.add(self, "harbor", "quay_rail", Vector3(x + 2.0, 0, SHORE_Z + 0.35), 0.0).visibility_range_end = 60.0
		if n % 8 == 4:
			# on the land side of the walk, the lantern out over it (like the Cais)
			var p := Vector3(x + 2.0, 0, -100.6)
			EnvProps.add(self, "harbor", "quay_lamp", p, PI)
			EnvProps.add_collider(self, p, 0.0, [[Vector3(0.36, 8.0, 0.36), Vector3(0, 4.0, 0)]])
			StreetLights.add_lamp(self, p + Vector3(0, 7.95, -1.7))
		x += 4.0
		n += 1
	# the railing (and the river) can't be crossed
	GroundKit.wall(self, -100, SHORE_Z, EAST, SHORE_Z + 0.4, 0.0, 4.0)


func _add_ground() -> void:
	var grass := GroundKit.mat("grass", Vector2(4, 4))
	GroundKit.slab(self, WEST, -100, EAST, SOUTH, grass, 0.0, 1.0)
	GroundKit.wall(self, WEST, -100, EAST, SOUTH, -1.0, 0.0)


func _add_roads() -> void:
	var road_ew := GroundKit.mat("road", Vector2(8, 4), Vector2(0.5 - RING_Z / 8.0, 0), true)
	var road_ns := GroundKit.mat("road", Vector2(8, 4), Vector2(0.5 - EAST_X / 8.0, 0))
	var x0 := 93.0                     # downtown's ring road crossing ends here
	var cx0 := EAST_X - 4.0
	GroundKit.slab(self, x0, RING_Z - 4.0, cx0, RING_Z + 4.0, road_ew, Y)
	GroundKit.slab(self, cx0, RING_Z - 4.0, EAST_X + 4.0, RING_Z + 4.0, GroundKit.mat("asphalt", Vector2(4, 4)), Y)
	GroundKit.slab(self, cx0, RING_Z + 4.0, EAST_X + 4.0, ROAD_END, road_ns, Y)
	_road_collider(x0, RING_Z - 4.0, EAST_X + 4.0, RING_Z + 4.0)
	_road_collider(cx0, RING_Z + 4.0, EAST_X + 4.0, ROAD_END)
	# kerbs: river side and park side of the ring, both sides down the east road
	GroundKit.kerb_ew(self, x0, EAST_X + 4.0, RING_Z - 4.1)
	GroundKit.kerb_ew(self, WEST, cx0, RING_Z + 4.1)
	GroundKit.kerb_ns(self, EAST_X + 4.1, RING_Z - 4.0, ROAD_END)
	GroundKit.kerb_ns(self, cx0 - 0.1, RING_Z + 4.0, ROAD_END - 1.0)


func _road_collider(x0: float, z0: float, x1: float, z1: float) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3((x0 + x1) * 0.5, 0.02, (z0 + z1) * 0.5)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(x1 - x0, 0.05, z1 - z0)
	cs.shape = box
	body.add_child(cs)
	add_child(body)


## The bike lane from downtown carried on along the river and down the east
## edge, outside the ring road (Antonio's red line), to the circuit.
func _add_lanes() -> void:
	GroundKit.lane(self, false, -LANE_C, WEST, EAST_X + 6.5, Y)
	GroundKit.lane(self, true, EAST_X + 5.5, -LANE_C + 1.0, ROAD_END + 10.0, Y)


## Tree lines both sides of the ring road (Antonio's green dashes), between
## the parkland and the circuit, and round the circuit's west and south sides.
func _add_trees() -> void:
	var x := WEST + 4.0
	while x < EAST - 10.0:
		_tree(Vector3(x, 0, -98.4))                    # river side, past the lane
		if x < EAST_X - 9.0:
			_tree(Vector3(x + 4.5, 0, RING_Z + 7.6))   # park side
		x += 9.0
	var z := RING_Z + 13.0
	while z < SOUTH - 12.0:
		_tree(Vector3(EAST_X - 7.6, 0, z))              # park side
		_tree(Vector3(EAST_X + 9.6, 0, z - 4.5))        # outside the lane
		z += 9.0
	# between the parkland and the circuit, and round its west and south sides
	x = 118.0
	while x < EAST_X - 12.0:
		_tree(Vector3(x, 0, 140.0 + _rng.randf_range(-1.5, 1.5)))
		x += 9.0
	z = 149.0
	while z < SOUTH - 8.0:
		_tree(Vector3(128.0 + _rng.randf_range(-1.5, 1.5), 0, z))
		z += 9.0
	x = 134.0
	while x < EAST_X - 10.0:
		_tree(Vector3(x, 0, SOUTH - 6.0 + _rng.randf_range(-1.0, 1.0)))
		x += 9.0


func _tree(p: Vector3) -> void:
	var kind: String = TALL_TREES[_rng.randi() % TALL_TREES.size()]
	var tint := Color(1, 1, 1).lerp(Color(0.82, 0.95, 0.72), _rng.randf())
	EnvProps.tree(self, kind, p, _rng.randf() * TAU, _rng.randf_range(0.85, 1.12), tint)


## Invisible walls round the edges of the land: east, south, and the west
## side south of downtown (nothing built there yet), plus downtown's own
## south edge and the bit of harbor shore north of downtown's quay.
func _add_bounds() -> void:
	GroundKit.wall(self, EAST, SHORE_Z, EAST + 0.4, SOUTH, 0.0, 6.0)
	GroundKit.wall(self, WEST, SOUTH, EAST + 0.4, SOUTH + 0.4, 0.0, 6.0)
	GroundKit.wall(self, WEST - 0.4, 100.0, WEST, SOUTH, 0.0, 6.0)
	GroundKit.wall(self, -100.0, 100.0, WEST, 100.4, 0.0, 6.0)
	GroundKit.wall(self, -100.4, 96.5, -100.0, 100.4, 0.0, 6.0)
	GroundKit.wall(self, -100.4, SHORE_Z, -100.0, -100.0, 0.0, 4.0)
