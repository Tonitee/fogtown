class_name MaxGarage
extends Node3D
## Oficina do Max: the detective's mechanic's workshop on the District 4 ring
## road, between downtown and the raceway (car career plan, 2026-12-06). A
## low block workshop with one open bay (roll-up door rolled up), a two-post
## car lift, a workbench and tool wall, tyre stacks and oil drums, and a
## yard of parking bays out front where your cars live. Max works in the
## bay; E talks to him (his menu lives in scripts/career/car_career.gd).
##
## Everything is built from boxes in the PS1 palette; first guesses awaiting
## Antonio's OK on the reference sheet.
##
## World coordinates (this node sits at the origin).

const PSX_SHADER := preload("res://shaders/psx.gdshader")

## The building: x 320..334, z 98..114; the bay door in the east wall.
const X0 := 320.0
const X1 := 334.0
const Z0 := 98.0
const Z1 := 114.0
const H := 4.6
const DOOR_Z := Vector2(100.5, 107.5)    # the open bay door, 7 m wide
const DOOR_H := 3.9
## Where a car sits on the lift (facing out of the door, east).
const BAY := Vector3(326.6, 0, 104.0)
const BAY_YAW := PI / 2
## The yard: parking bays in a row facing the building, nose west.
const YARD_X := 344.5
const YARD_Z := [97.0, 101.5, 106.0, 110.5, 115.0, 119.5]
const YARD_YAW := -PI / 2
## Max's spot in the bay, by the bench, looking out of the door.
const MAX_SPOT := Vector3(331.2, 0, 109.2)
const MAX_YAW := -PI / 2 - 0.35          # -Z of the rig toward the yard
const OPEN_HOURS := Vector2(7.0, 21.0)

const COL_WALL := Color(0.62, 0.6, 0.53)        # whitewashed block, gone grey
const COL_BAND := Color(0.22, 0.34, 0.46)       # blue painted base band
const COL_ROOF := Color(0.36, 0.37, 0.36)       # corrugated fibre-cement
const COL_SLAB := Color(0.42, 0.41, 0.39)       # oil-stained concrete
const COL_STEEL := Color(0.34, 0.36, 0.38)
const COL_YELLOW := Color(0.7, 0.55, 0.12)      # lift posts
const COL_BENCH := Color(0.36, 0.26, 0.17)
const COL_BOARD := Color(0.5, 0.43, 0.32)       # pegboard
const COL_DARK := Color(0.12, 0.12, 0.13)
const COL_TYRE := Color(0.09, 0.09, 0.1)
const COL_DRUM := Color(0.5, 0.16, 0.12)
const COL_DRUM2 := Color(0.18, 0.3, 0.42)
const COL_SIGN := Color(0.86, 0.84, 0.76)

var max_npc: MaxMechanic
var _mats := {}


func _ready() -> void:
	_build_yard()
	_build_shell()
	_build_inside()
	_build_sign()
	max_npc = MaxMechanic.new()
	max_npc.position = MAX_SPOT
	max_npc.rotation.y = MAX_YAW
	add_child(max_npc)
	Footsteps.add_zone(self, Vector3((X0 + X1) * 0.5, 0.0, (Z0 + Z1) * 0.5), Vector3(X1 - X0 - 0.6, 1.4, Z1 - Z0 - 0.6), "tile")
	CityMap.add_spot("garage", Vector3(YARD_X, 0, 108.0))


static func is_open() -> bool:
	return WorldClock.between(OPEN_HOURS.x, OPEN_HOURS.y)


static func yard_transform(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, YARD_YAW), Vector3(YARD_X, 0.0, YARD_Z[i]))


static func bay_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, BAY_YAW), BAY)


func _mat(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PSX_SHADER
		m.set_shader_parameter("albedo", col)
		_mats[key] = m
	return _mats[key]


func _box(center: Vector3, size: Vector3, col: Color, solid := true, yaw := 0.0) -> MeshInstance3D:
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
	mi.visibility_range_end = 120.0
	add_child(mi)
	if solid:
		EnvProps.add_collider(self, center - Vector3(0, size.y * 0.5, 0), yaw, [[size, Vector3(0, size.y * 0.5, 0)]])
	return mi


func _cyl(center: Vector3, r: float, h: float, col: Color, sides := 10) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col)
	mi.position = center
	mi.visibility_range_end = 90.0
	add_child(mi)


## Concrete yard in front of the bay, the parking bays' white lines, and the
## driveway out to the east road through the tree line.
func _build_yard() -> void:
	var conc := GroundKit.mat("asphalt", Vector2(4, 4))
	GroundKit.slab(self, X0 - 1.0, 94.0, 353.0, 132.0, conc, 0.05)
	GroundKit.slab(self, 353.0, 124.5, 358.2, 130.5, conc, 0.05)
	var body := StaticBody3D.new()
	body.position = Vector3((X0 - 1.0 + 358.2) * 0.5, 0.025, 113.0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(358.2 - X0 + 1.0, 0.05, 38.0)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	# bay lines: between the cars, painted on the concrete
	for k in YARD_Z.size() + 1:
		var z: float = YARD_Z[0] - 2.25 + k * 4.5
		_box(Vector3(YARD_X, 0.056, z), Vector3(5.2, 0.01, 0.12), COL_SIGN, false)
	# oil stains on the slab in front of the door
	for p in [Vector3(337.5, 0.054, 103.0), Vector3(339.0, 0.054, 105.6), Vector3(336.0, 0.054, 106.2)]:
		_box(p, Vector3(1.1, 0.01, 0.8), Color(0.2, 0.2, 0.2), false)


## Walls, roof and the rolled-up bay door.
func _build_shell() -> void:
	var t := 0.3
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	# back (west), north and south walls
	_box(Vector3(X0 + t * 0.5, H * 0.5, cz), Vector3(t, H, Z1 - Z0), COL_WALL)
	_box(Vector3(cx, H * 0.5, Z0 + t * 0.5), Vector3(X1 - X0, H, t), COL_WALL)
	_box(Vector3(cx, H * 0.5, Z1 - t * 0.5), Vector3(X1 - X0, H, t), COL_WALL)
	# front (east) wall either side of the door, and the lintel over it
	var fx := X1 - t * 0.5
	_box(Vector3(fx, H * 0.5, (Z0 + DOOR_Z.x) * 0.5), Vector3(t, H, DOOR_Z.x - Z0), COL_WALL)
	_box(Vector3(fx, H * 0.5, (DOOR_Z.y + Z1) * 0.5), Vector3(t, H, Z1 - DOOR_Z.y), COL_WALL)
	_box(Vector3(fx, (DOOR_H + H) * 0.5, (DOOR_Z.x + DOOR_Z.y) * 0.5), Vector3(t, H - DOOR_H, DOOR_Z.y - DOOR_Z.x), COL_WALL, false)
	# blue base band outside, like a lot of old workshops here
	for side in [[Vector3(fx + 0.17, 0.5, (Z0 + DOOR_Z.x) * 0.5), Vector3(0.04, 1.0, DOOR_Z.x - Z0)],
			[Vector3(fx + 0.17, 0.5, (DOOR_Z.y + Z1) * 0.5), Vector3(0.04, 1.0, Z1 - DOOR_Z.y)],
			[Vector3(cx, 0.5, Z0 - 0.02), Vector3(X1 - X0, 1.0, 0.04)],
			[Vector3(cx, 0.5, Z1 + 0.02), Vector3(X1 - X0, 1.0, 0.04)],
			[Vector3(X0 - 0.02, 0.5, cz), Vector3(0.04, 1.0, Z1 - Z0)]]:
		_box(side[0], side[1], COL_BAND, false)
	# steel-framed windows high in the side walls (wired glass, grimy)
	for x in [323.0, 327.0, 331.0]:
		for zz in [[Z0 - 0.03, Z0 + t + 0.03], [Z1 + 0.03, Z1 - t - 0.03]]:
			for z in zz:
				_box(Vector3(x, 2.9, z), Vector3(2.2, 1.1, 0.04), Color(0.22, 0.27, 0.3), false)
				_box(Vector3(x, 2.9, z), Vector3(0.06, 1.1, 0.06), COL_STEEL, false)
				_box(Vector3(x, 2.33, z), Vector3(2.4, 0.08, 0.1), COL_STEEL, false)
	# a small office window and door in the front wall, right of the bay
	_box(Vector3(X1 + 0.02, 1.6, 111.0), Vector3(0.04, 1.0, 1.6), Color(0.22, 0.27, 0.3), false)
	_box(Vector3(X1 + 0.02, 2.14, 111.0), Vector3(0.1, 0.08, 1.8), COL_STEEL, false)
	# corrugated roof edge: a dark fascia all round
	_box(Vector3(cx + 0.4, H - 0.02, Z0 - 0.28), Vector3(X1 - X0 + 1.4, 0.3, 0.06), COL_DARK, false)
	_box(Vector3(cx + 0.4, H - 0.02, Z1 + 0.28), Vector3(X1 - X0 + 1.4, 0.3, 0.06), COL_DARK, false)
	_box(Vector3(X1 + 1.1, H - 0.02, cz), Vector3(0.06, 0.3, Z1 - Z0 + 0.6), COL_DARK, false)
	# the roll-up door, rolled up in its drum box under the lintel
	_box(Vector3(X1 - 0.5, DOOR_H - 0.25, (DOOR_Z.x + DOOR_Z.y) * 0.5), Vector3(0.6, 0.5, DOOR_Z.y - DOOR_Z.x - 0.2), COL_STEEL, false)
	# a low-pitched roof slab with a lip over the front
	_box(Vector3(cx + 0.4, H + 0.12, cz), Vector3(X1 - X0 + 1.4, 0.24, Z1 - Z0 + 0.6), COL_ROOF, false)
	# floor: stained concrete
	_box(Vector3(cx, 0.06, cz), Vector3(X1 - X0 - 0.4, 0.02, Z1 - Z0 - 0.4), COL_SLAB, false)
	# light inside, so the bay reads at night and in the fog
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(cx, H - 0.6, cz)
	lamp.light_color = Color(1.0, 0.92, 0.78)
	lamp.light_energy = 1.4
	lamp.omni_range = 11.0
	add_child(lamp)
	for z in [101.0, 107.0]:
		_box(Vector3(cx, H - 0.25, z), Vector3(2.4, 0.08, 0.2), Color(0.95, 0.94, 0.86), false)   # tube lamps


## The bay: two-post lift, bench and tool wall, tyres, drums, parts shelves.
func _build_inside() -> void:
	# two-post lift either side of the car (posts at the car's sides)
	for s in [-1.0, 1.0]:
		var z: float = BAY.z + s * 1.55
		_box(Vector3(BAY.x, 1.6, z), Vector3(0.3, 3.2, 0.3), COL_YELLOW)
		_box(Vector3(BAY.x, 0.1, z), Vector3(0.7, 0.12, 0.7), COL_YELLOW, false)
		for a in [-1.0, 1.0]:   # lift arms folded under the sills
			_box(Vector3(BAY.x + a * 0.55, 0.16, z - s * 0.45), Vector3(0.12, 0.08, 0.9), COL_STEEL, false)
	_box(Vector3(BAY.x, 3.25, BAY.z), Vector3(0.24, 0.24, 3.4), COL_YELLOW, false)   # cross beam
	# workbench along the north wall with a vice, and the tool wall over it
	_box(Vector3(326.0, 0.9, Z0 + 0.75), Vector3(5.0, 0.08, 0.9), COL_BENCH)
	for x in [323.7, 328.3]:
		_box(Vector3(x, 0.45, Z0 + 0.75), Vector3(0.1, 0.9, 0.8), COL_STEEL, false)
	_box(Vector3(324.4, 1.0, Z0 + 0.55), Vector3(0.22, 0.16, 0.18), COL_STEEL, false)          # vice
	_box(Vector3(326.0, 1.85, Z0 + 0.32), Vector3(4.6, 1.3, 0.04), COL_BOARD, false)           # pegboard
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 14:   # spanners, hammers, screwdrivers hung on it
		var x := 324.0 + (k % 7) * 0.62 + rng.randf_range(-0.08, 0.08)
		var y := 2.2 - (k / 7) * 0.62
		var tall := rng.randf_range(0.2, 0.42)
		_box(Vector3(x, y - tall * 0.5, Z0 + 0.36), Vector3(0.05, tall, 0.03), COL_STEEL.darkened(rng.randf_range(0.0, 0.4)), false)
	# red tool chest by the bench
	_box(Vector3(329.6, 0.55, Z0 + 0.6), Vector3(1.0, 1.1, 0.6), COL_DRUM)
	for k in 4:
		_box(Vector3(329.6, 0.25 + k * 0.24, Z0 + 0.92), Vector3(0.9, 0.02, 0.02), COL_STEEL, false)
	# parts shelves on the back wall: boxes, a bumper, an exhaust
	for y in [0.35, 1.15, 1.95]:
		_box(Vector3(X0 + 0.55, y, 109.5), Vector3(0.8, 0.05, 4.0), COL_STEEL, false)
	for z in [107.5, 111.5]:
		_box(Vector3(X0 + 0.55, 1.1, z), Vector3(0.8, 2.2, 0.06), COL_STEEL)
	for k in 9:
		var y: float = [0.5, 1.3, 2.1][k % 3]
		var z := 108.0 + (k / 3) * 1.25 + rng.randf_range(-0.2, 0.2)
		var sz := Vector3(rng.randf_range(0.4, 0.6), rng.randf_range(0.2, 0.36), rng.randf_range(0.4, 0.8))
		_box(Vector3(X0 + 0.55, y + sz.y * 0.5, z), sz, Color(0.55, 0.44, 0.3).darkened(rng.randf() * 0.3), false)
	# tyre stacks in the corner and by the door
	for p in [Vector3(321.2, 0, 112.8), Vector3(322.1, 0, 112.9), Vector3(333.0, 0, 112.9)]:
		var n := rng.randi_range(3, 5)
		for k in n:
			_cyl(p + Vector3(0, 0.11 + k * 0.22, 0), 0.32, 0.21, COL_TYRE)
		EnvProps.add_collider(self, p, 0.0, [[Vector3(0.66, n * 0.22, 0.66), Vector3(0, n * 0.11, 0)]])
	# oil drums
	for d in [[Vector3(321.0, 0, 99.0), COL_DRUM2], [Vector3(321.7, 0, 99.2), COL_DRUM], [Vector3(333.2, 0, 99.0), COL_DRUM2]]:
		_cyl(d[0] + Vector3(0, 0.45, 0), 0.29, 0.9, d[1])
		EnvProps.add_collider(self, d[0], 0.0, [[Vector3(0.58, 0.9, 0.58), Vector3(0, 0.45, 0)]])
	# a creeper board and a trolley jack by the lift
	_box(Vector3(329.8, 0.1, 102.0), Vector3(0.5, 0.06, 1.0), COL_BENCH, false)
	_box(Vector3(329.6, 0.14, 106.3), Vector3(0.3, 0.16, 0.9), COL_DRUM, false)


## OFICINA DO MAX over the door, painted on a board.
func _build_sign() -> void:
	var z := (DOOR_Z.x + DOOR_Z.y) * 0.5
	_box(Vector3(X1 + 0.08, DOOR_H + 0.36, z), Vector3(0.08, 0.66, 7.0), COL_SIGN, false)
	_box(Vector3(X1 + 0.07, DOOR_H + 0.36, z), Vector3(0.06, 0.76, 7.1), COL_BAND, false)
	var label := Label3D.new()
	label.text = "OFICINA DO MAX"
	label.font = load("res://fonts/BarlowCondensed-600.woff")
	label.font_size = 80
	label.pixel_size = 0.0062
	label.modulate = Color(0.16, 0.24, 0.38)
	label.outline_size = 0
	label.shaded = true
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.position = Vector3(X1 + 0.13, DOOR_H + 0.44, z)
	label.rotation.y = PI / 2
	add_child(label)
	var sub := label.duplicate() as Label3D
	sub.text = "MECÂNICA · FUNILARIA · PREPARAÇÃO"
	sub.font_size = 30
	sub.modulate = Color(0.5, 0.16, 0.12)
	sub.position.y -= 0.32
	add_child(sub)
