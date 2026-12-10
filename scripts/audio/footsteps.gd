class_name Footsteps
## What the ground underfoot is made of, so footsteps sound like it.
##
## Outdoors the answer comes from the ground slabs themselves: each one is
## drawn with a ground texture (cobble, sidewalk, road...), found once in the
## finished world the same way the city map finds them. Flat colliders at the
## waterline are wooden piers. Indoor floors register a zone (add_zone) from
## the code that builds the room: the flat's boards and tiles, the deli's tiles.
##
## Sounds are res://audio/sfx/step_<surface>_<n>.ogg (tools/audio/sounds.py).

const GROUND_SHADER := "res://shaders/psx_ground.gdshader"
const TEX_SURFACE := {
	"cobble": "stone", "sidewalk": "concrete", "kerb": "concrete", "lot": "gravel",
	"road": "asphalt", "asphalt": "asphalt", "crosswalk": "asphalt",
	"bike_lane": "asphalt", "bike_lane_mark": "asphalt", "grass": "gravel",
}
const DEFAULT := "concrete"

static var _slabs: Array = []    # {inv: Transform3D, half: Vector2, top: float, surface: String}
static var _decks: Array = []    # same, for pier boardwalks: only where no ground slab is
## The same slabs and decks filed by GRID-metre square of the map, so a
## lookup only reads the few under that spot: it runs for every audible
## car each physics tick and every footstep, and the city has thousands of
## slabs (reading them all cost ~0.7 ms a tick per car, measured 2026-12-10).
## Each square keeps the slabs in their original order: same answers.
const GRID := 16.0
static var _slab_grid := {}      # Vector2i -> Array of slabs
static var _deck_grid := {}
static var _zones: Array = []    # {node: Node3D, xf: Transform3D, half: Vector3, surface: String}
static var _built := false


static func reset() -> void:
	_slabs.clear()
	_decks.clear()
	_slab_grid.clear()
	_deck_grid.clear()
	_zones.clear()
	_built = false


## A box of floor (centre and size in `node`'s space, turned by `yaw`) that
## sounds like `surface`. Follows the node if it moves.
static func add_zone(node: Node3D, center: Vector3, size: Vector3, surface: String, yaw := 0.0) -> void:
	_zones.append({"node": node, "xf": Transform3D(Basis(Vector3.UP, yaw), center), "half": size * 0.5, "surface": surface})


## Inside a registered room (flat, deli), at any height up to the ceiling.
static func indoors(pos: Vector3) -> bool:
	for z in _zones:
		var node: Node3D = z.node
		if not is_instance_valid(node) or not node.is_inside_tree():
			continue
		var local: Vector3 = (node.global_transform * (z.xf as Transform3D)).affine_inverse() * pos
		var h: Vector3 = z.half
		if absf(local.x) <= h.x and local.y >= -h.y and local.y <= h.y + 2.4 and absf(local.z) <= h.z:
			return true
	return false


## Reads the ground slabs now (StaticBatch merges them right after).
static func build_now(root: Node) -> void:
	if not _built:
		_built = true
		_collect(root)


static func surface_at(tree: SceneTree, pos: Vector3) -> String:
	for z in _zones:
		var node: Node3D = z.node
		if not is_instance_valid(node) or not node.is_inside_tree():
			continue
		var local: Vector3 = (node.global_transform * (z.xf as Transform3D)).affine_inverse() * pos
		var h: Vector3 = z.half
		if absf(local.x) <= h.x and absf(local.y) <= h.y and absf(local.z) <= h.z:
			return z.surface
	if not _built and tree.current_scene:
		_built = true
		_collect(tree.current_scene)
	var cell := Vector2i(floori(pos.x / GRID), floori(pos.z / GRID))
	var best := _highest(_slab_grid.get(cell, []), pos)
	if best == "":
		best = _highest(_deck_grid.get(cell, []), pos)
	return best if best != "" else DEFAULT


## The surface of the highest slab just under the feet (roads sit on lots,
## setts on the quay), or "" when there is none.
static func _highest(slabs: Array, pos: Vector3) -> String:
	var best := ""
	var best_top := -INF
	for s in slabs:
		var top: float = s.top
		if top > pos.y + 0.35 or top < pos.y - 0.6 or top <= best_top:
			continue
		var p: Vector3 = (s.inv as Transform3D) * pos
		var h: Vector2 = s.half
		if absf(p.x) <= h.x and absf(p.z) <= h.y:
			best = s.surface
			best_top = top
	return best


static func _collect(node: Node) -> void:
	if node is MeshInstance3D:
		_from_mesh(node)
	elif node is StaticBody3D:
		_from_body(node)
	for c in node.get_children():
		_collect(c)


static func _from_mesh(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	var mat: Material = mi.material_override
	if mat == null and mesh != null and mesh.get_surface_count() > 0:
		mat = mesh.surface_get_material(0)
	if not (mat is ShaderMaterial) or (mat as ShaderMaterial).shader == null:
		return
	if (mat as ShaderMaterial).shader.resource_path != GROUND_SHADER:
		return
	var tex: Texture2D = mat.get_shader_parameter("albedo_texture")
	if tex == null:
		return
	var surface: String = TEX_SURFACE.get(tex.resource_path.get_file().get_basename(), "")
	if surface == "":
		return
	var half: Vector2
	var top: float
	if mesh is BoxMesh:
		half = Vector2(mesh.size.x, mesh.size.z) * 0.5
		top = mi.global_position.y + mesh.size.y * 0.5
	elif mesh is PlaneMesh:
		half = mesh.size * 0.5
		top = mi.global_position.y
	else:
		return
	_file(_slabs, _slab_grid, {"inv": mi.global_transform.affine_inverse(), "half": half, "top": top, "surface": surface})


## Flat boxes at the waterline are the piers' boardwalks (as in CityMap),
## where there is no ground slab: the same kind of box under a road is kerb.
static func _from_body(body: StaticBody3D) -> void:
	for cs in body.get_children():
		if not (cs is CollisionShape3D) or not (cs.shape is BoxShape3D):
			continue
		var xf: Transform3D = cs.global_transform
		if absf(xf.basis.y.normalized().y) < 0.99:
			continue
		var s: Vector3 = cs.shape.size * xf.basis.get_scale()
		var top := xf.origin.y + s.y * 0.5
		if top <= 0.05 and top > -0.6 and s.y < 1.0 and minf(s.x, s.z) >= 0.7:
			_file(_decks, _deck_grid, {"inv": xf.orthonormalized().affine_inverse(), "half": Vector2(s.x, s.z) * 0.5,
					"top": top, "surface": "wood"})


## Adds a slab to the list and to every grid square its footprint touches
## (with a metre to spare).
static func _file(list: Array, grid: Dictionary, s: Dictionary) -> void:
	list.append(s)
	var xf: Transform3D = (s.inv as Transform3D).affine_inverse()
	var h: Vector2 = s.half
	var lo := Vector2(INF, INF)
	var hi := -lo
	for c in [Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(-h.x, 0, h.y), Vector3(h.x, 0, h.y)]:
		var w: Vector3 = xf * c
		lo = Vector2(minf(lo.x, w.x), minf(lo.y, w.z))
		hi = Vector2(maxf(hi.x, w.x), maxf(hi.y, w.z))
	for x in range(floori((lo.x - 1.0) / GRID), floori((hi.x + 1.0) / GRID) + 1):
		for z in range(floori((lo.y - 1.0) / GRID), floori((hi.y + 1.0) / GRID) + 1):
			var k := Vector2i(x, z)
			if not grid.has(k):
				grid[k] = []
			grid[k].append(s)


## One footstep at `pos`. `speed` in m/s sets how hard the foot comes down.
static func step(owner: Node3D, pos: Vector3, speed: float, crouched := false) -> void:
	var surface := surface_at(owner.get_tree(), pos)
	var vol := lerpf(-17.0, -6.0, clampf((speed - 1.0) / 5.0, 0.0, 1.0))
	if crouched:
		vol = -22.0
	Sfx.play(owner, "step_" + surface, pos, vol, 0.06)


## Landing from a jump or fall: both feet, a little apart.
static func land(owner: Node3D, pos: Vector3, impact: float) -> void:
	var surface := surface_at(owner.get_tree(), pos)
	var vol := clampf(-10.0 + impact * 0.6, -10.0, -2.0)
	Sfx.play(owner, "step_" + surface, pos, vol, 0.05)
	owner.get_tree().create_timer(0.05, false).timeout.connect(func():
		if is_instance_valid(owner):
			Sfx.play(owner, "step_" + surface, pos, vol - 3.0, 0.05))
