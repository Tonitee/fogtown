class_name Yurei
extends Enemy
## A yurei: a vengeful ghost in a white burial kimono, long hair over her
## face, no feet. Drifts toward you with her arms out and flickers between a
## solid phase (can be shot) and a phased-out phase (bullets pass through,
## she moves fast to flank you). Up close her touch chills you; from range
## she flings the hitodama (soul flames) that circle her.
## Hit her with a heavy burst and she phases out early to escape.
## Model: models/spirits/yurei.glb, built by tools/spirits/build_yurei.py.

const SHADER := preload("res://shaders/yurei.gdshader")
const MODEL := preload("res://models/spirits/yurei.glb")
const ATLAS := preload("res://models/spirits/yurei_atlas.png")

const SIGHT_RANGE := 32.0
const SOLID_TIME := Vector2(3.0, 4.5)
const PHASED_TIME := 1.8
const SOLID_SPEED := 2.0
const PHASED_SPEED := 7.0
const REACH := 1.9
const DAMAGE := 14.0
## Soul flames: how many circle her, how far she throws them, how hard
## they hit and how long one takes to come back.
const FLAMES := 2
const FLAME_RANGE := Vector2(4.0, 16.0)
const FLAME_SPEED := 8.0
const FLAME_TURN := 1.6          # homing, radians per second
const FLAME_DAMAGE := 8.0
const FLAME_LIFE := 3.0
const FLAME_REGROW := 5.0
const FLAME_CD := Vector2(1.8, 3.2)
const FLAME_SIZE := 1.6
const ARM_PITCH := 10.0          # degrees below horizontal at rest

var _visual: Node3D
var _mats: Array[ShaderMaterial] = []
var _arms: Array[Node3D] = []
var _hair: Node3D
var _solid := true
var _phase_timer := 3.0
var _opacity := 1.0
var _attack_cd := 0.0
var _lunge := 0.0
var _phase_hp := 140.0      # health when the current solid phase began
var _flank := Vector3.ZERO
var _awake := false
var _wail_cd := 0.0
var _throw_cd := 2.0
var _t := 0.0
## One entry per soul flame: {node, state ("orbit" | "fly" | "gone"), vel, timer}.
var _flames: Array[Dictionary] = []


func _build() -> void:
	display_name = "YUREI"
	flash_every_tick = true          # her fade rides on _set_flash
	# coins from the offering she was buried with, now and then (guess)
	cash_chance = 0.35
	cash_range = Vector2i(5, 15)
	max_health = 140.0
	health = max_health
	_phase_hp = max_health
	head_height = 2.35
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 2.0
	shape.shape = capsule
	shape.position.y = 1.2
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)
	var model := MODEL.instantiate() as Node3D
	model.rotation.y = PI    # built facing +Z; enemies face -Z
	_visual.add_child(model)
	var flame_mesh: Mesh
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match String(m.name):
			"body":
				# hem dissolves between 5 cm and 60 cm: no feet
				m.material_override = _material(Color(0.03, 0.06, 0.08), 0.05, 0.6)
			"hair_front":
				m.material_override = _material(Color(0.02, 0.04, 0.06))
				_hair = m
			"arm_l", "arm_r":
				m.material_override = _material(Color(0.03, 0.06, 0.08))
				m.rotation.x = deg_to_rad(ARM_PITCH)
				_arms.append(m)
			"flame":
				flame_mesh = m.mesh
				m.visible = false
	for i in FLAMES:
		var f := MeshInstance3D.new()
		f.mesh = flame_mesh
		f.material_override = _material(Color(0.3, 0.5, 0.9), -10.0, -9.0, 0.0)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.top_level = true
		add_child(f)
		_flames.append({"node": f, "state": "orbit", "vel": Vector3.ZERO, "timer": 0.0})
	_phase_timer = randf_range(SOLID_TIME.x, SOLID_TIME.y)


func _material(glow: Color, fade_low := -10.0, fade_high := -9.0, shimmer := 0.03) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_texture", ATLAS)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("fade_low", fade_low)
	m.set_shader_parameter("fade_high", fade_high)
	m.set_shader_parameter("shimmer", shimmer)
	_mats.append(m)
	return m


func _vulnerable() -> bool:
	return _solid


func _is_headshot(pos: Vector3) -> bool:
	return pos.y - global_position.y > 1.85


func _blood_kind() -> String:
	return "ecto"


func _set_flash(c: Color) -> void:
	for m in _mats:
		m.set_shader_parameter("flash", c)
		m.set_shader_parameter("opacity", _opacity)


func _on_hurt(_info: Dictionary) -> void:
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


func _physics_process(delta: float) -> void:
	super(delta)
	# flames keep flying (and fading) even after she dies
	_update_flames(delta)


func _think(delta: float) -> void:
	_t += delta
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_wail_cd = maxf(_wail_cd - delta, 0.0)
	_throw_cd = maxf(_throw_cd - delta, 0.0)
	_opacity = move_toward(_opacity, 1.0 if _solid else 0.12, delta * 4.0)
	var p_dead: bool = player == null or player.get("dead")
	if p_dead:
		_hover(delta, Vector3.ZERO)
		return
	var to: Vector3 = _chest(player) - (global_position + Vector3(0, 1.3, 0))
	var dist := Vector2(to.x, to.z).length()
	if not _awake:
		if dist < SIGHT_RANGE and _can_see(player, 1.9):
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
		elif dist > FLAME_RANGE.x and dist < FLAME_RANGE.y and _throw_cd <= 0.0 and _can_see(player, 1.9):
			_throw_flame()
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


func _throw_flame() -> void:
	for f in _flames:
		if f.state != "orbit":
			continue
		var node := f.node as Node3D
		f.state = "fly"
		f.timer = FLAME_LIFE
		f.vel = (_chest(player) - node.global_position).normalized() * FLAME_SPEED
		_throw_cd = randf_range(FLAME_CD.x, FLAME_CD.y)
		_lunge = 0.6
		Sfx.play(self, "ghost_phase", node.global_position, -4.0, 0.2)
		return


## Orbiting flames circle her shoulders; thrown ones home in a little on the
## player and burst on a hit, a wall, or when they run out of time.
func _update_flames(delta: float) -> void:
	var p_ok: bool = player != null and not player.get("dead")
	for i in _flames.size():
		var f := _flames[i]
		var node := f.node as Node3D
		match f.state:
			"orbit":
				var a := _t * 1.4 + TAU * i / _flames.size()
				var h := 1.75 + sin(_t * 2.3 + i * 2.0) * 0.2
				var target := global_position + Vector3(cos(a) * 0.65, h, sin(a) * 0.65)
				node.global_position = node.global_position.lerp(target, minf(delta * 8.0, 1.0))
				node.visible = not dead
				node.scale = Vector3.ONE * FLAME_SIZE * (0.9 + sin(_t * 9.0 + i) * 0.1)
			"fly":
				f.timer -= delta
				var vel: Vector3 = f.vel
				if p_ok:
					var want := (_chest(player) - node.global_position).normalized() * FLAME_SPEED
					vel = vel.slerp(want, minf(FLAME_TURN * delta, 1.0))
				var from := node.global_position
				var to := from + vel * delta
				f.vel = vel
				var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				node.global_position = to
				node.look_at(to + vel, Vector3.UP)
				node.rotate_object_local(Vector3.RIGHT, -PI / 2)  # tail trails behind
				if p_ok and to.distance_to(_chest(player)) < 0.6:
					player.apply_damage(FLAME_DAMAGE, {"source": self, "kind": "chill"})
					Sfx.play(self, "ghost_hit", to, -3.0)
					_burst(f, to, -vel.normalized())
				elif not hit.is_empty():
					_burst(f, hit.position, hit.normal)
				elif f.timer <= 0.0:
					_burst(f, to, Vector3.UP)
			"gone":
				f.timer -= delta
				if f.timer <= 0.0 and not dead:
					f.state = "orbit"
					node.rotation = Vector3.ZERO
					node.global_position = global_position + Vector3(0, 1.2, 0)


func _burst(f: Dictionary, pos: Vector3, normal: Vector3) -> void:
	Fx.impact(self, pos, normal, "ecto")
	f.state = "gone"
	f.timer = FLAME_REGROW
	(f.node as Node3D).visible = false


## Floats through everything: no collision, just a bob above the street.
## Arms sway out in front, the hair over her face drifts.
func _hover(delta: float, move: Vector3) -> void:
	global_position += move * delta
	var target_y := 0.25 + sin(_t * 1.6) * 0.1
	global_position.y = lerpf(global_position.y, target_y, delta * 3.0)
	_lunge = maxf(_lunge - delta * 3.0, 0.0)
	for i in _arms.size():
		var arm := _arms[i]
		# positive pitch lowers the arms; on a lunge they reach up at you
		arm.rotation.x = deg_to_rad(ARM_PITCH) + sin(_t * 2.2 + i * 1.7) * 0.08 - _lunge * deg_to_rad(40)
	if _hair:
		_hair.rotation.x = sin(_t * 1.1) * 0.05 + _lunge * 0.15
		_hair.rotation.z = sin(_t * 0.8) * 0.04
	_visual.rotation.z = sin(_t * 1.3) * 0.05


func _on_death(_info: Dictionary) -> void:
	Sfx.play(self, "ghost_phase", global_position, 2.0, 0.0)
	for i in 3:
		Fx.impact(self, global_position + Vector3(0, 0.6 + i * 0.5, 0), Vector3.UP, "ecto")
	for f in _flames:
		if f.state == "orbit":
			_burst(f, (f.node as Node3D).global_position, Vector3.UP)
	# No cartoon squash: her head drops, she folds forward at the waist and
	# sinks into the street as she fades, hair hanging, arms falling slack.
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float): _opacity = v, 1.0, 0.0, 1.6)
	tw.parallel().tween_property(_visual, "rotation:x", -0.55, 0.9).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_visual, "position:y", -1.3, 1.6)
	if _hair:
		tw.parallel().tween_property(_hair, "rotation:x", 0.5, 0.7).set_ease(Tween.EASE_OUT)
	for arm in _arms:
		tw.parallel().tween_property(arm, "rotation:x", deg_to_rad(60), 0.8).set_ease(Tween.EASE_OUT)


func _on_reset() -> void:
	_visual.scale = Vector3.ONE
	_visual.rotation = Vector3.ZERO
	_visual.position.y = 0.0
	_opacity = 1.0
	_solid = true
	_awake = false
	_phase_hp = max_health
	_phase_timer = randf_range(SOLID_TIME.x, SOLID_TIME.y)
	for f in _flames:
		f.state = "orbit"
		f.timer = 0.0


func is_engaging() -> bool:
	return not dead and _awake and player != null and global_position.distance_to(player.global_position) < 20.0
