class_name EnvProps
## City props built by tools/env (plants, the parked car, the tenement).
## Meshes come from the .glb kits and get the PS1 prop shader; materials are
## cached and shared, so hundreds of props stay cheap in the browser build.

const ENV_SHADER := preload("res://shaders/psx_env.gdshader")
const KITS := {
	"plants": [preload("res://models/env/plants.glb"), preload("res://models/env/plants_atlas.png")],
	"car": [preload("res://models/env/car.glb"), preload("res://models/env/car_atlas.png")],
	"building": [preload("res://models/env/building.glb"), preload("res://models/env/building_atlas.png")],
}
## Past this distance the fog has swallowed a prop anyway, so stop drawing it.
const VIEW_DISTANCE := 75.0

static var _meshes := {}
static var _materials := {}


static func mesh(kit: String, part: String) -> Mesh:
	if not _meshes.has(kit):
		var found := {}
		var scene: Node = KITS[kit][0].instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			found[String(mi.name)] = (mi as MeshInstance3D).mesh
		scene.free()
		_meshes[kit] = found
	return _meshes[kit][part]


static func material(kit: String, cutout := false, paint := Color.WHITE, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [kit, cutout, paint.to_html(), tint.to_html()]
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = ENV_SHADER
		mat.set_shader_parameter("albedo_texture", KITS[kit][1])
		mat.set_shader_parameter("cutout", cutout)
		mat.set_shader_parameter("paint", paint)
		mat.set_shader_parameter("tint", tint)
		_materials[key] = mat
	return _materials[key]


## Adds one prop mesh under `parent`. Returns the MeshInstance3D.
static func add(parent: Node3D, kit: String, part: String, pos: Vector3, yaw := 0.0,
		mat: Material = null, scale := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(kit, part)
	mi.material_override = mat if mat else material(kit, kit == "plants")
	mi.position = pos
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * scale
	mi.visibility_range_end = VIEW_DISTANCE
	mi.visibility_range_end_margin = 5.0
	parent.add_child(mi)
	return mi


## Static collider made of boxes: shapes = [[size, offset], ...] in local space.
static func add_collider(parent: Node3D, pos: Vector3, yaw: float, shapes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	for s in shapes:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s[0]
		cs.shape = box
		cs.position = s[1]
		body.add_child(cs)
	parent.add_child(body)
	return body


static func add_trunk_collider(parent: Node3D, pos: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	cs.shape = cyl
	cs.position.y = height * 0.5
	body.add_child(cs)
	parent.add_child(body)


# ------------------------------------------------------------------ props
static func tree(parent: Node3D, kind: String, pos: Vector3, yaw := 0.0, scale := 1.0,
		tint := Color.WHITE) -> void:
	add(parent, "plants", kind, pos, yaw, material("plants", true, Color.WHITE, tint), scale)
	var r := 0.4 if kind.begins_with("tree_tall") else 0.25
	add_trunk_collider(parent, pos, r * scale, 3.0 * scale)


static func car(parent: Node3D, pos: Vector3, yaw: float, paint: Color) -> void:
	add(parent, "car", "car", pos, yaw, material("car", false, paint))
	# body + cabin, matching the old placeholder's cover footprint
	add_collider(parent, pos, yaw, [
		[Vector3(1.76, 0.7, 4.4), Vector3(0, 0.6, 0)],
		[Vector3(1.5, 0.45, 1.8), Vector3(0, 1.15, -0.2)],
	])


## The tenement: 10 m x 10 m footprint, front (shop side) facing +Z at yaw 0.
static func tenement(parent: Node3D, pos: Vector3, yaw: float, brick: Color) -> void:
	add(parent, "building", "tenement", pos, yaw, material("building", false, brick))
	add(parent, "building", "tenement_escape", pos, yaw, material("building", true))
	add_collider(parent, pos, yaw, [[Vector3(10, 13.8, 10), Vector3(0, 6.9, 0)]])
