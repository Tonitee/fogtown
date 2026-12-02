class_name Gangster
extends Enemy
## A street gangster with a pistol. Spots the player by line of sight,
## keeps a medium distance, strafes, and fires short bursts.
## Drops an ammo box on death.

const ATLAS := preload("res://models/gangster/gangster_atlas.png")
const BODY := preload("res://models/gangster/gangster.glb")
const PickupScript := preload("res://scripts/combat/pickup.gd")

const SIGHT_RANGE := 30.0
const MOVE_SPEED := 2.6
const PREFERRED := Vector2(7.0, 14.0)   # min / max distance it likes to keep
const DAMAGE := 6.0
const MAG := 10
const BURST := 3

enum State { IDLE, COMBAT, SEARCH }

var state := State.IDLE
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _body: Dictionary
var _muzzle: Node3D
var _sees := false
var _los_timer := 0.0
var _last_known := Vector3.ZERO
var _lost_for := 0.0
var _react := 0.0          # delay before the first shot after spotting you
var _strafe := 1.0
var _strafe_timer := 0.0
var _burst_left := 0
var _shot_timer := 0.0
var _mag := MAG
var _reload := 0.0
var _idle_yaw := 0.0


func _build() -> void:
	display_name = "GANGSTER"
	cash_chance = 0.6
	cash_range = Vector2i(4, 12)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_body = Humanoid.build(self, ATLAS, BODY)   # own suit + fedora mesh, hero rig
	_muzzle = Humanoid.add_gun(_body.hand_r, "pistol")
	_idle_yaw = rotation.y
	# The body node turns; the CharacterBody itself stays unrotated.
	_body.root.rotation.y = rotation.y
	rotation.y = 0.0
	_spawn = global_transform


func _is_headshot(pos: Vector3) -> bool:
	return pos.y - global_position.y > 1.5


func _set_flash(c: Color) -> void:
	if _body:
		_body.material.set_shader_parameter("flash", c)


func _on_hurt(_info: Dictionary) -> void:
	if state != State.COMBAT and player:
		state = State.COMBAT
		_last_known = player.global_position
		_react = 0.3


func _think(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	var p_dead: bool = player == null or player.get("dead")

	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = 0.2
		_sees = not p_dead and global_position.distance_to(player.global_position) < SIGHT_RANGE and _can_see(player)
	if _sees:
		if state != State.COMBAT:
			_react = randf_range(0.5, 0.9)
			Sfx.play(self, "click", global_position, -6.0)
		state = State.COMBAT
		_last_known = player.global_position
		_lost_for = 0.0
	if p_dead:
		state = State.IDLE

	var move := Vector3.ZERO
	var look := Vector3.ZERO
	match state:
		State.IDLE:
			_body.root.rotation.y = lerp_angle(_body.root.rotation.y, _idle_yaw, 2.0 * delta)
		State.COMBAT:
			var to := _last_known - global_position
			to.y = 0
			var dist := to.length()
			look = to
			if _sees:
				var fwd := to.normalized()
				var side := fwd.cross(Vector3.UP) * _strafe
				if dist > PREFERRED.y:
					move = fwd + side * 0.3
				elif dist < PREFERRED.x:
					move = -fwd + side * 0.5
				else:
					move = side
				_strafe_timer -= delta
				if _strafe_timer <= 0.0 or is_on_wall():
					_strafe = -_strafe
					_strafe_timer = randf_range(1.2, 2.8)
				_shoot_logic(delta)
			else:
				_lost_for += delta
				if dist > 1.0:
					move = to.normalized()
				if _lost_for > 6.0:
					state = State.IDLE
					_idle_yaw = _body.root.rotation.y

	move = move.normalized() * MOVE_SPEED
	velocity.x = move.x
	velocity.z = move.z
	move_and_slide()

	var arms: AimArms = _body.arms
	var aiming := state == State.COMBAT and _sees and _reload <= 0.0
	arms.influence = move_toward(arms.influence, 1.0 if aiming else 0.0, delta * 5.0)
	if aiming:
		arms.aim_dir = (_chest(player) - (global_position + Vector3(0, 1.35, 0))).normalized()
	if look != Vector3.ZERO:
		_face(look, _body.root, delta)
	elif move != Vector3.ZERO:
		_face(move, _body.root, delta)
	_animate(Vector2(velocity.x, velocity.z).length())


func _shoot_logic(delta: float) -> void:
	if _react > 0.0:
		_react -= delta
		return
	if _reload > 0.0:
		_reload -= delta
		if _reload <= 0.0:
			_mag = MAG
		return
	_shot_timer -= delta
	if _shot_timer > 0.0:
		return
	if _burst_left <= 0:
		_burst_left = BURST
	_fire()
	_burst_left -= 1
	_mag -= 1
	if _mag <= 0:
		_reload = 2.2
		_burst_left = 0
		Sfx.play(self, "reload", global_position, -4.0)
	_shot_timer = 0.2 if _burst_left > 0 else randf_range(1.3, 2.2)


func _fire() -> void:
	var from: Vector3 = _muzzle.global_position
	var target: Vector3 = _chest(player)
	var dist := from.distance_to(target)
	# Inaccuracy grows with distance and with how fast the player is moving.
	var p_speed := Vector2(player.velocity.x, player.velocity.z).length() if player is CharacterBody3D else 0.0
	var miss := 0.25 + dist * 0.03 + p_speed * 0.12
	target += Vector3(randf_range(-1, 1), randf_range(-0.8, 0.8), randf_range(-1, 1)) * miss
	var dir := (target - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, Layers.WORLD | Layers.PLAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit.position if hit else from + dir * 60.0
	Fx.tracer(self, from, end, Color(1.0, 0.6, 0.35))
	Fx.muzzle_flash(self, from, dir)
	Sfx.play(self, "enemy_gun", from, -1.0)
	if hit:
		if hit.collider.has_method("apply_damage"):
			hit.collider.apply_damage(DAMAGE, {"source": self, "kind": "bullet"})
		else:
			Fx.impact(self, hit.position, hit.normal, "dust")


func _animate(speed: float) -> void:
	var anim: AnimationPlayer = _body.anim
	var a := "walk" if speed > 0.3 else "idle"
	if anim.current_animation != a:
		anim.play(a, 0.2)
	anim.speed_scale = speed / 2.2 if a == "walk" else 1.0


func _on_death(info: Dictionary) -> void:
	_body.arms.influence = 0.0
	_body.anim.speed_scale = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_body.root, "rotation:x", deg_to_rad(-85), 0.55)
	tw.parallel().tween_property(_body.root, "position:y", 0.2, 0.55)
	var drop := Area3D.new()
	drop.set_script(PickupScript)
	drop.set("kind", "ammo")
	drop.set("respawns", false)
	get_tree().current_scene.add_child(drop)
	drop.global_position = global_position + Vector3(0.6, 0.0, 0.3)


func _on_reset() -> void:
	state = State.IDLE
	_body.root.rotation = Vector3(0, _idle_yaw, 0)
	_body.root.position = Vector3.ZERO
	_body.anim.speed_scale = 1.0
	_mag = MAG
	_reload = 0.0
	_burst_left = 0


func is_engaging() -> bool:
	return not dead and state == State.COMBAT and _sees
