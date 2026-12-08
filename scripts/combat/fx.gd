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
		"glass": Color(0.45, 0.62, 0.4),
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


static func _puff_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.albedo_color = color
	return m


static func _ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(range(colors.size()).map(func(i): return float(i) / (colors.size() - 1)))
	g.colors = PackedColorArray(colors)
	return g


## Licking flames that keep going (a car on fire). Added under `parent`.
static func flames(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 16
	p.lifetime = 0.6
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.35
	q.material = _puff_material(Color.WHITE)
	p.mesh = q
	p.color_ramp = _ramp([Color(1.0, 0.95, 0.5, 1.0), Color(1.0, 0.55, 0.15, 0.9), Color(0.6, 0.15, 0.05, 0.0)])
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 2.5, 0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.5, 0.05, 0.35)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1.0))
	shrink.add_point(Vector2(1, 0.3))
	p.scale_amount_curve = shrink
	p.local_coords = false
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	return p


## A car going up: white flash, fireball, black smoke burst, flying debris.
static func explosion(from_node: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	_scene(from_node).add_child(root)
	root.global_position = pos
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 9.0
	light.omni_range = 16.0
	root.add_child(light)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_IN)
	# fireball
	var fire := CPUParticles3D.new()
	fire.one_shot = true
	fire.explosiveness = 0.95
	fire.amount = 40
	fire.lifetime = 0.9
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.9
	q.material = _puff_material(Color.WHITE)
	fire.mesh = q
	fire.color_ramp = _ramp([Color(1, 1, 0.85, 1), Color(1.0, 0.6, 0.15, 1), Color(0.5, 0.12, 0.04, 0.8), Color(0.1, 0.1, 0.1, 0)])
	fire.direction = Vector3.UP
	fire.spread = 80.0
	fire.initial_velocity_min = 3.0
	fire.initial_velocity_max = 7.0
	fire.damping_min = 6.0
	fire.damping_max = 9.0
	fire.gravity = Vector3(0, 1.5, 0)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(0.3, 1.6))
	grow.add_point(Vector2(1, 2.2))
	fire.scale_amount_curve = grow
	fire.scale_amount_min = 0.5
	fire.scale_amount_max = 1.3
	fire.hue_variation_min = -0.03
	fire.hue_variation_max = 0.03
	root.add_child(fire)
	fire.emitting = true
	# black smoke that rolls up after it
	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.7
	smoke.amount = 24
	smoke.lifetime = 2.6
	var sq := QuadMesh.new()
	sq.size = Vector2.ONE * 1.1
	sq.material = _puff_material(Color.WHITE)
	smoke.mesh = sq
	smoke.color_ramp = _ramp([Color(0.12, 0.11, 0.1, 0.0), Color(0.12, 0.11, 0.1, 0.9), Color(0.25, 0.25, 0.25, 0.0)])
	smoke.direction = Vector3.UP
	smoke.spread = 40.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 4.0
	smoke.damping_min = 1.5
	smoke.damping_max = 2.5
	smoke.gravity = Vector3(0, 1.0, 0)
	smoke.scale_amount_curve = grow
	root.add_child(smoke)
	smoke.emitting = true
	# debris: dark chunks thrown out and falling back
	var junk := CPUParticles3D.new()
	junk.one_shot = true
	junk.explosiveness = 1.0
	junk.amount = 18
	junk.lifetime = 1.4
	var cube := BoxMesh.new()
	cube.size = Vector3(0.18, 0.08, 0.14)
	cube.material = _unshaded(Color(0.16, 0.15, 0.14))
	junk.mesh = cube
	junk.direction = Vector3.UP
	junk.spread = 70.0
	junk.initial_velocity_min = 5.0
	junk.initial_velocity_max = 10.0
	junk.angular_velocity_min = -400.0
	junk.angular_velocity_max = 400.0
	junk.gravity = Vector3(0, -9.8, 0)
	root.add_child(junk)
	junk.emitting = true
	_expire(root, 3.0)
