class_name GroundKit
## Shared helpers for flat ground pieces: textured slabs (psx_ground shader,
## tiled in world space), kerbs, the red two-way bike lane and invisible
## walls. Coordinates are in the parent's space; `origin` is where that space
## sits in the world (the texture tiles by world position).

const GROUND_SHADER := preload("res://shaders/psx_ground.gdshader")
const LANE_W := 2.0              # the bike lane: 2 m, two-way, painted red

static var _mats := {}


static func mat(tex: String, tile: Vector2, off := Vector2.ZERO, swap := false) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [tex, tile, off, swap]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = GROUND_SHADER
		m.set_shader_parameter("albedo_texture", load("res://models/env/ground/%s.png" % tex))
		m.set_shader_parameter("tile_size", tile)
		m.set_shader_parameter("offset", off)
		m.set_shader_parameter("swap_axes", swap)
		_mats[key] = m
	return _mats[key]


## Visual slab between corners (x0, z0)..(x1, z1), top at `top`, split into
## 4 m cells (PS1-style tessellation; big quads warp under vertex snapping).
static func slab(parent: Node3D, x0: float, z0: float, x1: float, z1: float, m: Material,
		top := 0.0, depth := 0.06) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(absf(x1 - x0), depth, absf(z1 - z0))
	box.subdivide_width = maxi(0, ceili(box.size.x / 4.0) - 1)
	box.subdivide_depth = maxi(0, ceili(box.size.z / 4.0) - 1)
	box.material = m
	mi.mesh = box
	mi.position = Vector3((x0 + x1) * 0.5, top - depth * 0.5, (z0 + z1) * 0.5)
	parent.add_child(mi)
	return mi


## Collision box between corners, from y0 to y1.
static func wall(parent: Node3D, x0: float, z0: float, x1: float, z1: float, y0 := 0.0, y1 := 4.0) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(absf(x1 - x0), y1 - y0, absf(z1 - z0))
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)


## Granite kerb along x (ew) or z (ns), centred on the given line.
static func kerb_ew(parent: Node3D, x0: float, x1: float, z: float) -> void:
	slab(parent, x0, z - 0.125, x1, z + 0.125, mat("kerb", Vector2(1, 1)), 0.08, 0.08)


static func kerb_ns(parent: Node3D, x: float, z0: float, z1: float) -> void:
	slab(parent, x - 0.125, z0, x + 0.125, z1, mat("kerb", Vector2(1, 1), Vector2.ZERO, true), 0.08, 0.08)


## A stretch of the red bike lane centred on `centre`, running along z
## (along_z) or along x, from a to b. Laid in 4 m pieces at `top`; every
## sixth piece carries the bike symbol and arrows (like the riverside lane).
static func lane(parent: Node3D, along_z: bool, centre: float, a: float, b: float,
		top: float, origin := Vector3.ZERO) -> void:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	var c0 := centre - LANE_W * 0.5
	var plain: ShaderMaterial
	var mark: ShaderMaterial
	if along_z:
		var off := Vector2(-(c0 + origin.x) / LANE_W, -(lo + origin.z) / 4.0)
		plain = mat("bike_lane", Vector2(LANE_W, 4), off)
		mark = mat("bike_lane_mark", Vector2(LANE_W, 4), off)
	else:
		var off := Vector2(-(c0 + origin.z) / LANE_W, -(lo + origin.x) / 4.0)
		plain = mat("bike_lane", Vector2(LANE_W, 4), off, true)
		mark = mat("bike_lane_mark", Vector2(LANE_W, 4), off, true)
	var i := 0
	var t := lo
	while t < hi - 0.01:
		var t1 := minf(t + 4.0, hi)
		var m := mark if i % 6 == 1 else plain
		if along_z:
			slab(parent, c0, t, c0 + LANE_W, t1, m, top)
		else:
			slab(parent, t, c0, t1, c0 + LANE_W, m, top)
		t = t1
		i += 1
