class_name EnvProps
## City props built by tools/env (plants, the parked car, the tenement).
## Meshes come from the .glb kits and get the PS1 prop shader; materials are
## cached and shared, so hundreds of props stay cheap in the browser build.

const ENV_SHADER := preload("res://shaders/psx_env.gdshader")
const KITS := {
	"plants": [preload("res://models/env/plants.glb"), preload("res://models/env/plants_atlas.png")],
	"car": [preload("res://models/env/car.glb"), preload("res://models/env/car_atlas.png")],
	"sports": [preload("res://models/env/sports.glb"), preload("res://models/env/sports_atlas.png")],
	"hyper": [preload("res://models/env/hyper.glb"), preload("res://models/env/hyper_atlas.png")],
	"aero": [preload("res://models/env/aero.glb"), preload("res://models/env/aero_atlas.png")],
	"gt": [preload("res://models/env/gt.glb"), preload("res://models/env/gt_atlas.png")],
	"building": [preload("res://models/env/building.glb"), preload("res://models/env/building_atlas.png")],
	"residential": [preload("res://models/env/residential.glb"), preload("res://models/env/residential_atlas.png")],
	"deli": [preload("res://models/env/deli.glb"), preload("res://models/env/deli_atlas.png")],
	"apartment": [preload("res://models/env/apartment.glb"), preload("res://models/env/apartment_atlas.png")],
	"harbor": [preload("res://models/env/harbor.glb"), preload("res://models/env/harbor_atlas.png")],
	"gas": [preload("res://models/env/gas.glb"), preload("res://models/env/gas_atlas.png")],
	"neighbors": [preload("res://models/env/neighbors.glb"), preload("res://models/env/neighbors_atlas.png")],
	"bike": [preload("res://models/env/bike.glb"), preload("res://models/env/bike_atlas.png")],
	"clothes": [preload("res://models/env/clothes.glb"), preload("res://models/env/clothes_atlas.png")],
	"hideout": [preload("res://models/env/hideout.glb"), preload("res://models/env/hideout_atlas.png")],
	"aurora": [preload("res://models/env/aurora.glb"), preload("res://models/env/aurora_atlas.png")],
}
## Night window masks (tools/env/make_glow.py) for the kits with windows.
const GLOWS := {
	"building": preload("res://models/env/building_glow.png"),
	"residential": preload("res://models/env/residential_glow.png"),
	"harbor": preload("res://models/env/harbor_glow.png"),
}
## Where the deli clerk stands, in tenement_deli building space (facing +Z, the door).
const DELI_CLERK_SPOT := Vector3(-2.9, 0, -0.1)
## Past this distance the fog has swallowed a prop anyway, so stop drawing it.
const VIEW_DISTANCE := 75.0

static var _meshes := {}
static var _origins := {}
static var _materials := {}


static func mesh(kit: String, part: String) -> Mesh:
	if not _meshes.has(kit):
		var found := {}
		var origins := {}
		var scene: Node = KITS[kit][0].instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			found[String(mi.name)] = (mi as MeshInstance3D).mesh
			origins[String(mi.name)] = (mi as MeshInstance3D).position
		scene.free()
		_meshes[kit] = found
		_origins[kit] = origins
	return _meshes[kit][part]


## Where a part's pivot sits in its kit (the car's door hinges and wheel hubs).
static func part_origin(kit: String, part: String) -> Vector3:
	mesh(kit, part)
	return _origins[kit][part]


static func material(kit: String, cutout := false, paint := Color.WHITE, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [kit, cutout, paint.to_html(), tint.to_html()]
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = ENV_SHADER
		mat.set_shader_parameter("albedo_texture", KITS[kit][1])
		mat.set_shader_parameter("cutout", cutout)
		mat.set_shader_parameter("paint", paint)
		mat.set_shader_parameter("tint", tint)
		if GLOWS.has(kit) and not cutout:
			mat.set_shader_parameter("glow_texture", GLOWS[kit])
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


## A parked car you can get into and drive (scripts/vehicles/car.gd).
static func car(parent: Node3D, pos: Vector3, yaw: float, paint: Color) -> Car:
	var c := Car.new(paint)
	c.position = pos
	c.rotation.y = yaw
	parent.add_child(c)
	return c


## The tenement: 10 m x 10 m footprint, front (shop side) facing +Z at yaw 0.
static func tenement(parent: Node3D, pos: Vector3, yaw: float, brick: Color) -> void:
	add(parent, "building", "tenement", pos, yaw, material("building", false, brick))
	add(parent, "building", "tenement_escape", pos, yaw, material("building", true))
	add_collider(parent, pos, yaw, [[Vector3(10, 13.8, 10), Vector3(0, 6.9, 0)]])


## The apartment block: 10 m x 10 m footprint, lobby facing +Z at yaw 0.
static func residential(parent: Node3D, pos: Vector3, yaw: float, stucco: Color) -> void:
	add(parent, "residential", "residential", pos, yaw, material("residential", false, stucco))
	add(parent, "residential", "residential_rails", pos, yaw, material("residential", true))
	add_collider(parent, pos, yaw, [[Vector3(10, 19.0, 10), Vector3(0, 9.5, 0)]])


## The tenement with a walk-in deli on the ground floor (doorway in the middle
## of the front). Adds a Marker3D "DeliClerkSpot" (group "deli_clerk_spot")
## behind the counter whose -Z axis looks out toward the door.
static func tenement_deli(parent: Node3D, pos: Vector3, yaw: float, brick: Color) -> Node3D:
	add(parent, "building", "tenement_deli", pos, yaw, material("building", false, brick))
	add(parent, "building", "tenement_escape", pos, yaw, material("building", true))
	add(parent, "deli", "deli_interior", pos, yaw, material("deli"))
	var basis := Basis(Vector3.UP, yaw)
	Footsteps.add_zone(parent, pos + basis * Vector3(-1.7, 0.0, 2.05), Vector3(6.4, 1.4, 5.7), "tile", yaw)  # shop floor
	Mixer.add_room(parent, pos + basis * Vector3(-1.7, 1.9, 2.05), Vector3(6.4, 3.8, 5.7), yaw, 0.55)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.82, 0.6)
	lamp.light_energy = 1.4
	lamp.omni_range = 6.5
	lamp.position = pos + basis * Vector3(-2.0, 3.0, 2.2)
	parent.add_child(lamp)
	# hollow ground floor: walls, counters, cooler and tables; solid above
	add_collider(parent, pos, yaw, [
		[Vector3(10, 9.8, 10), Vector3(0, 8.9, 0)],
		[Vector3(10, 4, 4.2), Vector3(0, 2, -2.9)],
		[Vector3(3.5, 4, 6), Vector3(3.25, 2, 2)],
		[Vector3(0.2, 4, 6), Vector3(-4.9, 2, 2)],
		[Vector3(4.25, 4, 0.2), Vector3(-2.875, 2, 4.9)],
		[Vector3(4.25, 4, 0.2), Vector3(2.875, 2, 4.9)],
		[Vector3(1.5, 1.7, 0.2), Vector3(0, 3.15, 4.9)],
		[Vector3(3.4, 1.0, 0.6), Vector3(-2.9, 0.5, 0.6)],
		[Vector3(3.4, 0.9, 0.35), Vector3(-2.9, 0.45, -0.625)],
		[Vector3(0.75, 2, 1.2), Vector3(1.125, 1, 1.3)],
		[Vector3(0.8, 0.75, 0.8), Vector3(-4.0, 0.375, 3.8)],
		[Vector3(0.8, 0.75, 0.8), Vector3(-4.0, 0.375, 2.3)],
	])
	var spot := Marker3D.new()
	spot.name = "DeliClerkSpot"
	spot.add_to_group("deli_clerk_spot")
	spot.position = pos + basis * DELI_CLERK_SPOT
	spot.rotation.y = yaw + PI  # -Z toward the door (+Z in building space)
	parent.add_child(spot)
	return spot
