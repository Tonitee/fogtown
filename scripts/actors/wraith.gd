class_name Wraith
extends Enemy
## A paranormal enforcer. Floats through walls, flickers between a solid
## phase (can be shot) and a phased-out phase (bullets pass through, moves
## fast to flank you). Attacks up close with a chilling touch.
## Hit it with a heavy burst and it phases out early to escape.

const GHOST := preload("res://shaders/ghost.gdshader")

const SIGHT_RANGE := 32.0
const SOLID_TIME := Vector2(3.0, 4.5)
const PHASED_TIME := 1.8
const SOLID_SPEED := 2.4
const PHASED_SPEED := 7.0
const REACH := 1.9
const DAMAGE := 14.0

var _visual: Node3D
var _mats: Array[ShaderMaterial] = []
var _solid := true
var _phase_timer := 3.0
var _opacity := 1.0
var _attack_cd := 0.0
var _lunge := 0.0
var _phase_hp := 140.0      # health when the current solid phase began
var _flank := Vector3.ZERO
var _awake := false
var _wail_cd := 0.0
var _t := 0.0


func _build() -> void:
	display_name = "WRAITH"
	# whatever it was carrying when it died, now and then (guess)
	cash_chance = 0.35
	cash_range = Vector2i(5, 15)
	max_health = 140.0
	health = max_health
	_phase_hp = max_health
	head_height = 2.1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 1.0
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)
	# Tattered robe: an open-bottomed cone, a hood, a skull-like face and
	# two long arms. All low-poly primitives with the dithered ghost shader.
	var robe := _part(CylinderMesh.new(), Color(0.35, 0.45, 0.5), Color(0.05, 0.25, 0.3))
	(robe.mesh as CylinderMesh).top_radius = 0.18
	(robe.mesh as CylinderMesh).bottom_radius = 0.6
	(robe.mesh as CylinderMesh).height = 1.5
	(robe.mesh as CylinderMesh).radial_segments = 7
	(robe.mesh as CylinderMesh).cap_bottom = false
	robe.position.y = 0.85
	var hood := _part(SphereMesh.new(), Color(0.3, 0.4, 0.45), Color(0.05, 0.2, 0.25))
	(hood.mesh as SphereMesh).radius = 0.26
	(hood.mesh as SphereMesh).height = 0.6
	(hood.mesh as SphereMesh).radial_segments = 6
	(hood.mesh as SphereMesh).rings = 3
	hood.position.y = 1.72
	var face := _part(SphereMesh.new(), Color(0.85, 0.95, 0.9), Color(0.3, 0.5, 0.45))
	(face.mesh as SphereMesh).radius = 0.15
	(face.mesh as SphereMesh).height = 0.32
	(face.mesh as SphereMesh).radial_segments = 6
	(face.mesh as SphereMesh).rings = 3
	face.position = Vector3(0, 1.68, -0.13)
	for x in [-0.06, 0.06]:
		var eye := _part(BoxMesh.new(), Color(0.0, 0.0, 0.0), Color(0.6, 1.0, 0.8) * 1.5)
		(eye.mesh as BoxMesh).size = Vector3(0.05, 0.03, 0.03)
		eye.position = Vector3(x, 1.71, -0.27)
	for s in [-1.0, 1.0]:
		var arm := _part(BoxMesh.new(), Color(0.3, 0.42, 0.47), Color(0.05, 0.22, 0.27))
		(arm.mesh as BoxMesh).size = Vector3(0.09, 0.09, 0.85)
		arm.position = Vector3(0.36 * s, 1.25, -0.3)
		arm.rotation = Vector3(deg_to_rad(-25), deg_to_rad(-12 * s), 0)
		arm.name = "ArmL" if s < 0 else "ArmR"
	_phase_timer = randf_range(SOLID_TIME.x, SOLID_TIME.y)


func _part(mesh: Mesh, albedo: Color, glow: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = GHOST
	m.set_shader_parameter("albedo", albedo)
	m.set_shader_parameter("glow", glow)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mats.append(m)
	_visual.add_child(mi)
	return mi


func _vulnerable() -> bool:
	return _solid


func _is_headshot(pos: Vector3) -> bool:
	return pos.y - global_position.y > 1.5


func _blood_kind() -> String:
	return "ecto"


func _set_flash(c: Color) -> void:
	for m in _mats:
		m.set_shader_parameter("flash", c)
		m.set_shader_parameter("opacity", _opacity)


func _on_hurt(info: Dictionary) -> void:
	_awake = true
	# Punished hard? Slip out of phase to escape.
	if _phase_hp - health >= 60.0 and health > 0.0:
		_go_phased()


func _go_phased() -> void:
	_solid = false
	_phase_timer = PHASED_TIME
	collision_layer = 0
	Sfx.play(self, "ghost_phase", global_position, -2.0)
	if player:
		# Pick a flank point at the player's side.
		var to := global_position - player.global_position
		to.y = 0
		var side := to.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
		_flank = player.global_position + side * 5.0 + to.normalized() * 2.0


func _go_solid() -> void:
	_solid = true
	_phase_hp = health
	_phase_timer = randf_range(SOLID_TIME.x, SOLID_TIME.y)
	collision_layer = Layers.ENEMY
	Sfx.play(self, "wail", global_position, -3.0)


func _think(delta: float) -> void:
	_t += delta
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_wail_cd = maxf(_wail_cd - delta, 0.0)
	_opacity = move_toward(_opacity, 1.0 if _solid else 0.12, delta * 4.0)
	var p_dead: bool = player == null or player.get("dead")
	if p_dead:
		_hover(delta, Vector3.ZERO)
		return
	var to: Vector3 = _chest(player) - (global_position + Vector3(0, 1.3, 0))
	var dist := Vector2(to.x, to.z).length()
	if not _awake:
		if dist < SIGHT_RANGE and _can_see(player, 1.7):
			_awake = true
			Sfx.play(self, "wail", global_position)
		_hover(delta, Vector3.ZERO)
		return

	_phase_timer -= delta
	if _phase_timer <= 0.0:
		if _solid:
			_go_phased()
		else:
			_go_solid()

	var move := Vector3.ZERO
	if _solid:
		if dist > REACH * 0.8:
			move = Vector3(to.x, 0, to.z).normalized() * SOLID_SPEED
		if dist < REACH and _attack_cd <= 0.0:
			_attack()
	else:
		var f := _flank - global_position
		f.y = 0
		if f.length() > 0.5:
			move = f.normalized() * PHASED_SPEED
	_hover(delta, move)
	_face(to, _visual, delta, 6.0)
	if _solid and _wail_cd <= 0.0 and randf() < delta * 0.25:
		_wail_cd = 4.0
		Sfx.play(self, "wail", global_position, -6.0)


func _attack() -> void:
	_attack_cd = 1.3
	_lunge = 1.0
	player.apply_damage(DAMAGE, {"source": self, "kind": "chill"})
	Sfx.play(self, "ghost_hit", global_position)


## Floats through everything: no collision, just a bob above the street.
func _hover(delta: float, move: Vector3) -> void:
	global_position += move * delta
	var target_y := 0.25 + sin(_t * 2.0) * 0.12
	global_position.y = lerpf(global_position.y, target_y, delta * 3.0)
	_lunge = maxf(_lunge - delta * 3.0, 0.0)
	var arm_kick := _lunge * deg_to_rad(55)
	for n in ["ArmL", "ArmR"]:
		var arm := _visual.get_node(n) as Node3D
		arm.rotation.x = deg_to_rad(-25) + sin(_t * 3.0 + (0.0 if n == "ArmL" else 1.5)) * 0.15 + arm_kick
	_visual.rotation.z = sin(_t * 1.3) * 0.06


func _on_death(_info: Dictionary) -> void:
	Sfx.play(self, "ghost_phase", global_position, 2.0, 0.0)
	for i in 3:
		Fx.impact(self, global_position + Vector3(0, 0.6 + i * 0.5, 0), Vector3.UP, "ecto")
	var tw := create_tween()
	tw.tween_method(func(v: float): _opacity = v, 1.0, 0.0, 1.0)
	tw.parallel().tween_property(_visual, "scale", Vector3(1.6, 0.2, 1.6), 1.0)


func _on_reset() -> void:
	_visual.scale = Vector3.ONE
	_opacity = 1.0
	_solid = true
	_awake = false
	_phase_hp = max_health
	_phase_timer = randf_range(SOLID_TIME.x, SOLID_TIME.y)


func is_engaging() -> bool:
	return not dead and _awake and player != null and global_position.distance_to(player.global_position) < 20.0
