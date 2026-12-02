class_name Fx
## Short-lived combat effects: tracers, muzzle flashes and impact puffs.
## Everything is a plain mesh or CPU particles so it runs on WebGL 2.

static var _mats := {}


static func _unshaded(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_mats[key] = m
	return _mats[key]


static func _expire(node: Node, seconds: float) -> void:
	node.get_tree().create_timer(seconds, false).timeout.connect(node.queue_free)


static func _scene(from: Node) -> Node:
	return from.get_tree().current_scene


static func tracer(from_node: Node, a: Vector3, b: Vector3, color := Color(1.0, 0.85, 0.45)) -> void:
	var length := a.distance_to(b)
	if length < 0.3:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, length)
	box.material = _unshaded(color)
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scene(from_node).add_child(mi)
	var mid := (a + b) * 0.5
	mi.look_at_from_position(mid, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	_expire(mi, 0.05)


static func muzzle_flash(from_node: Node, pos: Vector3, dir: Vector3, big := false) -> void:
	var root := Node3D.new()
	_scene(from_node).add_child(root)
	root.global_position = pos
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	var r := 0.12 if big else 0.07
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 5
	mesh.rings = 2
	mesh.material = _unshaded(Color(1.0, 0.9, 0.5))
	mi.mesh = mesh
	mi.scale = Vector3(1, 1, 2.2)
	root.add_child(mi)
	if dir.length() > 0.01:
		mi.look_at(pos + dir, Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 2.5 if big else 1.6
	light.omni_range = 5.0
	root.add_child(light)
	_expire(root, 0.05)


## kind: "dust" (walls/ground), "blood" (people), "ecto" (paranormal),
## "spark" (bullets on car bodywork)
static func impact(from_node: Node, pos: Vector3, normal: Vector3, kind := "dust") -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 10 if kind != "dust" else 6
	p.lifetime = 0.45
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * (0.06 if kind != "dust" else 0.05)
	var col: Color = {
		"dust": Color(0.55, 0.53, 0.5),
		"blood": Color(0.45, 0.04, 0.04),
		"ecto": Color(0.55, 1.0, 0.85),
		"spark": Color(1.0, 0.82, 0.45),
	}[kind]
	cube.material = _unshaded(col)
	p.mesh = cube
	p.direction = normal if normal.length() > 0.01 else Vector3.UP
	p.spread = 45.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -9.8, 0) if kind != "ecto" else Vector3(0, 1.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	_scene(from_node).add_child(p)
	p.global_position = pos + normal * 0.03
	p.emitting = true
	_expire(p, 1.0)
