class_name Gangster
extends Enemy
## A street gangster with a gun (weapon_id: pistol, smg, shotgun or sniper;
## see Weapons.ENEMY for how each one fights). Spots the player by line of
## sight, keeps its preferred distance, strafes, and fires bursts.
## Drops its gun on death, with the rounds it had left.

const ATLAS := preload("res://models/gangster/gangster_atlas.png")
const BODY := preload("res://models/gangster/gangster.glb")

const MOVE_SPEED := 1.6           # combat footwork (guess; was 2.6, too fast for real steps)
const STRAFE_ANIM_SPEED := 1.5     # tools/hero/gait.py STRAFE
const WALK_ANIM_SPEED := 1.9       # tools/hero/gait.py WALK

@export var weapon_id := "pistol"
## A raid crew look (CrewLooks.LOOKS); "" = the gangster's own suit model.
@export var look := ""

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
var _mag := 10
var _reload := 0.0
var _reload_anim: ReloadAnim
var _w: Dictionary            # Weapons.ENEMY[weapon_id]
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
	if look != "":
		_body = CrewLooks.build(self, look)     # crew face + wardrobe pieces
	else:
		_body = Humanoid.build(self, ATLAS, BODY)   # own suit + fedora mesh, hero rig
	_w = Weapons.ENEMY[weapon_id]
	_mag = _w.mag
	_muzzle = Humanoid.add_gun(_body.hand_r, weapon_id)
	# Same reload choreography as the player: magazine swap or round by round.
	_reload_anim = ReloadAnim.new()
	add_child(_reload_anim)
	_reload_anim.setup(self, _body)
	_idle_yaw = rotation.y
	# The body node turns; the CharacterBody itself stays unrotated.
	_body.root.rotation.y = rotation.y
	rotation.y = 0.0
	_spawn = global_transform


func _is_headshot(pos: Vector3) -> bool:
	return pos.y - global_position.y > 1.5


func _set_flash(c: Color) -> void:
	if _body:
		Humanoid.set_flash(_body, c)


func _on_hurt(info: Dictionary) -> void:
	if info.has("direction"):
		Humanoid.flinch(_body, info.direction, 1.0)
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
		_sees = not p_dead and global_position.distance_to(player.global_position) < _w.sight and _can_see(player)
	if _sees:
		if state != State.COMBAT:
			_react = randf_range(0.5, 0.9)
			Sfx.play(self, "rack", global_position, -8.0)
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
				if dist > _w.keep.y:
					move = fwd + side * 0.3
				elif dist < _w.keep.x:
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
			_mag = _w.mag
		return
	_shot_timer -= delta
	if _shot_timer > 0.0:
		return
	if _burst_left <= 0:
		_burst_left = _w.burst
	_fire()
	_burst_left -= 1
	_mag -= 1
	if _mag <= 0:
		var gun: Node3D = _muzzle.get_parent()
		if weapon_id in ["pistol", "smg"]:
			_reload_anim.start(weapon_id, gun)
		else:
			_reload_anim.start(weapon_id, gun, _w.mag)
		_reload = _reload_anim.total + 0.15
		_burst_left = 0
	_shot_timer = _w.gap if _burst_left > 0 else randf_range(_w.pause.x, _w.pause.y)


func _fire() -> void:
	var from: Vector3 = _muzzle.global_position
	var target: Vector3 = _chest(player)
	var dist := from.distance_to(target)
	# Inaccuracy grows with distance and with how fast the player is moving.
	var p_speed := Vector2(player.velocity.x, player.velocity.z).length() if player is CharacterBody3D else 0.0
	var miss: float = (0.25 + dist * 0.03 + p_speed * 0.12) * _w.miss
	var aim := target + Vector3(randf_range(-1, 1), randf_range(-0.8, 0.8), randf_range(-1, 1)) * miss
	for i in _w.pellets:
		var dir := (aim - from).normalized()
		if _w.pellets > 1:
			aim = target + Vector3(randf_range(-1, 1), randf_range(-0.8, 0.8), randf_range(-1, 1)) * miss
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, Layers.WORLD | Layers.PLAYER, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var end: Vector3 = hit.position if hit else from + dir * 60.0
		if i < 3:
			Fx.tracer(self, from, end, Color(1.0, 0.6, 0.35))
		if hit:
			if hit.collider.has_method("apply_damage"):
				hit.collider.apply_damage(_w.damage, {"source": self, "kind": "bullet"})
			else:
				Fx.impact(self, hit.position, hit.normal, "dust")
	(_body.arms as AimArms).kick += 0.9 if _w.pellets > 1 else 0.6
	Fx.muzzle_flash(self, from, (target - from).normalized(), _w.pellets > 1 or weapon_id == "sniper")
	Sfx.gun(self, _w.sound, from, -1.0)


func _animate(speed: float) -> void:
	var anim: AnimationPlayer = _body.anim
	var a := "idle"
	var legs_yaw := 0.0
	var ref := 1.0
	if speed > 0.3 and state == State.COMBAT:
		# facing the player while stepping any which way: directional footwork
		var step := Humanoid.strafe_clip(_body.root.global_basis, velocity)
		a = step.anim
		legs_yaw = step.residual
		ref = STRAFE_ANIM_SPEED
	elif speed > 0.3:
		a = "walk_armed"
		ref = WALK_ANIM_SPEED
	Humanoid.play_loco(anim, a, 0.2)
	anim.speed_scale = speed / ref if a != "idle" else 1.0
	var legs: Node3D = _body.root.get_child(0)
	legs.rotation.y = lerp_angle(legs.rotation.y, PI + legs_yaw, minf(1.0, get_physics_process_delta_time() * 10.0))
	# Gun held in a carry pose while not aiming (aiming blends over it).
	var carry: CarryArms = _body.carry
	carry.kind = weapon_id
	carry.influence = 0.0 if dead else 1.0
	var alen := anim.current_animation_length
	carry.phase = TAU * anim.current_animation_position / alen if alen > 0.0 else 0.0
	carry.stride = clampf(speed / 6.5, 0.0, 1.0) if a != "idle" else 0.0


func _on_death(info: Dictionary) -> void:
	_reload_anim.cancel()
	_body.arms.influence = 0.0
	_body.carry.influence = 0.0
	var travel: Vector3 = info.get("direction", -_body.root.global_basis.z)
	travel.y = 0.0
	(_body.root.get_child(0) as Node3D).rotation.y = PI
	_body.anim.speed_scale = 1.0
	_body.anim.play(Humanoid.death_clip(_body, travel), 0.08)
	# The gun falls where it stood, with what was left in the magazine
	# plus a spare magazine or two (guess).
	var data: Dictionary = Weapons.BY_ID[weapon_id]
	var in_mag := clampi(_mag, 0, data.mag_size) if _reload <= 0.0 else 0
	var spare: int = data.mag_size * randi_range(1, 2)
	WeaponPickup.spawn(self, weapon_id, in_mag, spare, global_position + Vector3(0.6, 0.0, 0.3))
	_muzzle.get_parent().visible = false
	# A street gangster sometimes carries a clue to a hideout (Leads).
	if get("hideout") == null and Leads.me and randf() < CLUE_CHANCE:
		var drop := Area3D.new()
		drop.set_script(load("res://scripts/combat/pickup.gd"))
		drop.set("kind", "clue")
		drop.set("respawns", false)
		get_tree().current_scene.add_child(drop)
		drop.global_position = Vector3(global_position.x + 0.2, global_position.y, global_position.z - 0.5)


const CLUE_CHANCE := 0.3          # guess


func _on_reset() -> void:
	state = State.IDLE
	_body.root.rotation = Vector3(0, _idle_yaw, 0)
	_body.root.position = Vector3.ZERO
	_body.anim.speed_scale = 1.0
	_mag = _w.mag
	_reload = 0.0
	_muzzle.get_parent().visible = true
	_burst_left = 0


func is_engaging() -> bool:
	return not dead and state == State.COMBAT and _sees
