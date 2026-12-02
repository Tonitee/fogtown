extends CharacterBody3D
## The protagonist: movement, third-person camera and gunplay.
## WASD / arrows move, Shift runs, Space jumps.
## Right mouse aims over the shoulder (hold, or tap to toggle), left mouse shoots, R reloads,
## 1 / 2 or the mouse wheel switch weapons.
## Click the game to capture the mouse; Esc releases it.
## Model, rig and animations come from tools/hero/build_hero.py.

signal died
signal damaged(amount: float, from_pos: Vector3, kind: String)
signal hit_confirmed(killed: bool, headshot: bool)
signal weapon_fired
signal picked_up(kind: String)

const WALK_SPEED := 3.0
const RUN_SPEED := 6.5
const AIM_SPEED := 2.2
const JUMP_VELOCITY := 5.0
const MOUSE_SENSITIVITY := 0.003
const AIM_SENSITIVITY := 0.0018
# Ground speed (m/s) at which each animation plays at 1x, so feet don't skate.
const WALK_ANIM_SPEED := 2.2
const RUN_ANIM_SPEED := 5.0

const FIRE_BUFFER := 0.2        # a click during cooldown still fires right after
const AIM_TAP_MS := 250          # shorter right-click = toggle aim

const MAX_HEALTH := 100.0
const REGEN_DELAY := 5.0     # guess: seconds without damage before healing
const REGEN_RATE := 6.0      # guess: health per second

# Camera: (normal, aiming)
const CAM_DISTANCE := Vector2(3.2, 1.6)
const CAM_SHOULDER := Vector2(0.55, 0.7)
const CAM_FOV := Vector2(62.0, 42.0)

const HERO_ATLAS := preload("res://models/hero/hero_atlas.png")

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var health := MAX_HEALTH
var dead := false
var aim_t := 0.0                 # 0 = hip, 1 = fully aimed (eased)
var weapons: Array[Dictionary] = []
var current := 0
var reload_left := 0.0           # > 0 while reloading
var spread_deg := 0.0            # current shot cone, read by the HUD
## Hook for life-sim needs (e.g. hunger makes aim shakier). 0 = steady.
var aim_shake := 0.0

var _pivot: Node3D
var _spring: SpringArm3D
var _cam: Camera3D
var _body: Dictionary
var _visual: Node3D
var _anim: AnimationPlayer
var _muzzles := {}
var _guns := {}
var _cooldown := 0.0
var _bloom := 0.0
var _swap_left := 0.0
var _arms_up := 0.0              # seconds the arms stay raised after a hip shot
var _since_damage := 99.0
var _shake := 0.0
var _flash := 0.0
var _recoil := 0.0
var _aim_point := Vector3.ZERO
var _spawn := Vector3.ZERO
var _fire_queued := 0.0          # a click waiting to fire (seconds left)
var _fire_held := false
var _web_mouse := false          # browser: left button comes from WebMouse instead
var _web_last := {}
var debug_events := {"left": 0, "right": 0}   # button presses Godot delivered
var _aim_held := false
var _aim_toggled := false
var _aim_untoggling := false
var _aim_press_time := 0


func _ready() -> void:
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD | Layers.ENEMY
	_spawn = global_position
	_web_mouse = WebMouse.setup()

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)
	_body = Humanoid.build(_visual, HERO_ATLAS)
	_anim = _body.anim
	for w in Weapons.ALL:
		var muzzle := Humanoid.add_gun(_body.hand_r, w.id)
		_muzzles[w.id] = muzzle
		_guns[w.id] = muzzle.get_parent()
		weapons.append({"data": w, "mag": w.mag_size, "reserve": w.start_reserve})
	_select(0, true)

	_pivot = Node3D.new()
	_pivot.position.y = 1.55
	add_child(_pivot)
	# Keep the camera rig independent of the body's rotation.
	_pivot.top_level = true

	_spring = SpringArm3D.new()
	_spring.spring_length = CAM_DISTANCE.x
	_spring.margin = 0.2
	_spring.collision_mask = Layers.WORLD
	_spring.rotation.x = deg_to_rad(-12)
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)

	_cam = Camera3D.new()
	_cam.fov = CAM_FOV.x
	_cam.far = 120
	_spring.add_child(_cam)
	_cam.make_current()


func camera() -> Camera3D:
	return _cam


func weapon() -> Dictionary:
	return weapons[current]


func is_aiming() -> bool:
	return not dead and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (_aim_held or _aim_toggled)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The first click only grabs the mouse, so it never fires a shot.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_aim_held = false
		_aim_toggled = false
		return
	# Mouse buttons are read straight from the events (not polled once per
	# physics tick), so a quick click is never lost, even in slow browsers or
	# while the other button is held.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			debug_events.right += 1
		_on_aim_button(event.pressed)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			debug_events.left += 1
		if not _web_mouse:
			_fire_held = event.pressed
			if event.pressed:
				_fire_queued = FIRE_BUFFER
		return
	if dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := lerpf(MOUSE_SENSITIVITY, AIM_SENSITIVITY, aim_t)
		_pivot.rotate_y(-event.relative.x * sens)
		_spring.rotation.x = clamp(_spring.rotation.x - event.relative.y * sens, deg_to_rad(-70), deg_to_rad(40))
	elif event.is_action_pressed("reload"):
		_start_reload()
	elif event.is_action_pressed("weapon_1"):
		_select(0)
	elif event.is_action_pressed("weapon_2"):
		_select(1)
	elif event.is_action_pressed("weapon_next"):
		_select((current + 1) % weapons.size())
	elif event.is_action_pressed("weapon_prev"):
		_select((current + weapons.size() - 1) % weapons.size())


func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif not dead and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	_poll_web_mouse()
	var aiming := is_aiming()
	aim_t = move_toward(aim_t, 1.0 if aiming else 0.0, delta * 6.0)

	var input := Vector2.ZERO if dead else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (_pivot.global_transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized()
	var running := Input.is_action_pressed("run") and not aiming
	var speed := AIM_SPEED if aiming else (RUN_SPEED if running else WALK_SPEED)

	var combat_facing := aim_t > 0.05 or _arms_up > 0.0
	if dir != Vector3.ZERO:
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		if not combat_facing:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 10.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)
	if combat_facing and not dead:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, _pivot.rotation.y, 18.0 * delta)

	move_and_slide()
	_update_camera(delta)
	_update_aim_point()
	_update_arms(delta)

	if not dead and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var w: Dictionary = weapon().data
		if _fire_queued > 0.0 or (w.automatic and _fire_held):
			if _try_fire():
				_fire_queued = 0.0

	_update_animation()
	_body.material.set_shader_parameter("flash", Color(1, 0.2, 0.2, _flash))


func _tick_timers(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_fire_queued = maxf(_fire_queued - delta, 0.0)
	_swap_left = maxf(_swap_left - delta, 0.0)
	_arms_up = maxf(_arms_up - delta, 0.0)
	_shake = maxf(_shake - delta * 3.0, 0.0)
	_flash = maxf(_flash - delta * 4.0, 0.0)
	_since_damage += delta
	var w: Dictionary = weapon().data
	_bloom = move_toward(_bloom, 0.0, delta * 6.0)
	var move_pen := clampf(Vector2(velocity.x, velocity.z).length() / RUN_SPEED, 0.0, 1.0) * 2.0 * (1.0 - aim_t * 0.7)
	var air_pen := 0.0 if is_on_floor() else 3.0
	spread_deg = lerpf(w.spread_hip, w.spread_aim, aim_t) + _bloom + move_pen + air_pen + aim_shake

	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()

	if not dead and _since_damage > REGEN_DELAY and health < MAX_HEALTH:
		health = minf(health + REGEN_RATE * delta, MAX_HEALTH)


func _update_camera(delta: float) -> void:
	_pivot.global_position = global_position + Vector3(0, 1.55, 0)
	var e := aim_t * aim_t * (3.0 - 2.0 * aim_t)  # smoothstep
	_spring.spring_length = lerpf(CAM_DISTANCE.x, CAM_DISTANCE.y, e)
	_spring.position.x = lerpf(CAM_SHOULDER.x, CAM_SHOULDER.y, e)
	_cam.fov = lerpf(CAM_FOV.x, CAM_FOV.y, e)
	# Recoil kicked the view up when firing; most of it settles back.
	if _recoil > 0.0:
		var step := minf(_recoil, delta * 0.35)
		_spring.rotation.x -= step
		_recoil -= step
	var shake := _shake * _shake * 0.05
	var sway := Vector2.ZERO
	if aim_shake > 0.0:
		var t := Time.get_ticks_msec() / 1000.0
		sway = Vector2(sin(t * 1.3), sin(t * 2.1)) * aim_shake * 0.004
	_cam.h_offset = randf_range(-shake, shake) + sway.x
	_cam.v_offset = randf_range(-shake, shake) + sway.y


func _update_aim_point() -> void:
	var from := _cam.global_position
	var fwd := -_cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 100.0, Layers.WORLD | Layers.ENEMY, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	_aim_point = hit.position if hit else from + fwd * 100.0


func _update_arms(delta: float) -> void:
	var target := 1.0 if (aim_t > 0.3 or _arms_up > 0.0) and not dead and _swap_left <= 0.0 and reload_left <= 0.0 else 0.0
	var arms: AimArms = _body.arms
	arms.influence = move_toward(arms.influence, target, delta * 8.0)
	var chest := global_position + Vector3(0, 1.35, 0)
	arms.aim_dir = (_aim_point - chest).normalized()


func _select(index: int, instant := false) -> void:
	if index == current and not instant:
		return
	current = index
	reload_left = 0.0
	for id in _guns:
		_guns[id].visible = id == weapon().data.id
	if not instant:
		_swap_left = 0.35
		Sfx.play(self, "swap")


func _start_reload() -> void:
	var slot := weapon()
	if dead or reload_left > 0.0 or slot.mag >= slot.data.mag_size or slot.reserve <= 0:
		return
	reload_left = slot.data.reload_time
	Sfx.play(self, "reload")


func _finish_reload() -> void:
	reload_left = 0.0
	var slot := weapon()
	var take := mini(slot.data.mag_size - slot.mag, slot.reserve)
	slot.mag += take
	slot.reserve -= take


func _poll_web_mouse() -> void:
	if not _web_mouse:
		return
	var st := WebMouse.poll()
	if st.is_empty():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or _web_last.is_empty():
		# Clicks made to grab the mouse must not fire.
		_web_last = st
		_fire_held = false
		return
	# Only the left button comes from the page: it is the one that goes
	# missing while right mouse is held. Right mouse still uses Godot events.
	_fire_held = (st.buttons & 1) != 0
	if st.left_presses > _web_last.left_presses:
		_fire_queued = FIRE_BUFFER
	_web_last = st


func debug_text() -> String:
	var t := "WEB HOOK %s  GODOT CLICKS L%d R%d" % ["ON" if _web_mouse else "OFF", debug_events.left, debug_events.right]
	if _web_mouse and not _web_last.is_empty():
		t += "  PAGE CLICKS L%d R%d HELD %d" % [_web_last.left_presses, _web_last.right_presses, _web_last.buttons]
	t += "  AIM %s  MAG %d" % ["ON" if is_aiming() else "OFF", weapon().mag]
	return t


## Hold right mouse to aim, or tap it to toggle aim on and off (handy on
## trackpads, where holding one button while clicking another is awkward).
func _on_aim_button(pressed: bool) -> void:
	print("AIMBTN ", pressed, " t=", Time.get_ticks_msec(), " toggled=", _aim_toggled)
	if pressed:
		_aim_held = true
		_aim_press_time = Time.get_ticks_msec()
		if _aim_toggled:
			_aim_toggled = false
			_aim_untoggling = true
	else:
		_aim_held = false
		var tap := Time.get_ticks_msec() - _aim_press_time < AIM_TAP_MS
		if tap and not _aim_untoggling:
			_aim_toggled = true
		_aim_untoggling = false


## Returns true when the click was used (fired, or clicked empty).
func _try_fire() -> bool:
	if _cooldown > 0.0 or _swap_left > 0.0 or reload_left > 0.0:
		return false
	var slot := weapon()
	var w: Dictionary = slot.data
	if slot.mag <= 0:
		Sfx.play(self, "click")
		_cooldown = 0.25
		_start_reload()
		return true
	slot.mag -= 1
	_cooldown = w.cooldown
	_arms_up = 0.9
	# Snap the body round so the first hip shot still leaves from the gun side.
	_visual.rotation.y = _pivot.rotation.y

	var space := get_world_3d().direct_space_state
	var origin := _cam.global_position
	var basis := _cam.global_basis
	var muzzle: Vector3 = _muzzles[w.id].global_position
	var any_hit := false
	var killed := false
	var headshot := false
	for i in w.pellets:
		var dir := _cone(basis, spread_deg)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * w.range, Layers.WORLD | Layers.ENEMY, [get_rid()])
		var hit := space.intersect_ray(q)
		var end: Vector3 = hit.position if hit else origin + dir * w.range
		if i < 3:
			Fx.tracer(self, muzzle, end)
		if not hit:
			continue
		var target: Object = hit.collider
		if target.has_method("apply_damage"):
			var result: Dictionary = target.apply_damage(w.damage, {
				"position": hit.position, "normal": hit.normal, "direction": dir, "source": self,
			})
			if result.get("hit", false):
				any_hit = true
				killed = killed or result.get("killed", false)
				headshot = headshot or result.get("headshot", false)
		else:
			Fx.impact(self, hit.position, hit.normal, "dust")

	Fx.muzzle_flash(self, muzzle, (_aim_point - muzzle).normalized(), w.id == "shotgun")
	Sfx.play(self, w.sound, null, -2.0)
	_spring.rotation.x = minf(_spring.rotation.x + w.recoil, deg_to_rad(40))
	_recoil += w.recoil * 0.7
	_shake = maxf(_shake, 0.5 if w.id == "shotgun" else 0.25)
	_bloom += w.bloom
	weapon_fired.emit()
	if any_hit:
		hit_confirmed.emit(killed, headshot)
		Sfx.play(self, "kill" if killed else ("headshot" if headshot else "hit"), null, -4.0, 0.0)
	if slot.mag == 0:
		_start_reload()
	return true


func _cone(basis: Basis, deg: float) -> Vector3:
	var a := randf() * TAU
	var r := sqrt(randf()) * deg_to_rad(deg)
	return (basis * Vector3(sin(r) * cos(a), sin(r) * sin(a), -cos(r))).normalized()


## Called by enemies. Returns {hit, killed} like enemy apply_damage.
func apply_damage(amount: float, info: Dictionary) -> Dictionary:
	if dead:
		return {"hit": false}
	health -= amount
	_since_damage = 0.0
	_flash = 0.7
	_shake = maxf(_shake, 0.4)
	var src: Node3D = info.get("source")
	var from_pos: Vector3 = src.global_position if src else global_position
	damaged.emit(amount, from_pos, info.get("kind", "bullet"))
	Sfx.play(self, "hurt", null, -3.0)
	if health <= 0.0:
		health = 0.0
		_die()
		return {"hit": true, "killed": true}
	return {"hit": true, "killed": false}


func _die() -> void:
	dead = true
	reload_left = 0.0
	_body.arms.influence = 0.0
	_anim.play("idle", 0.1)
	_anim.speed_scale = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_body.root, "rotation:x", deg_to_rad(80), 0.6)
	tw.parallel().tween_property(_body.root, "position:y", 0.25, 0.6)
	died.emit()


func respawn() -> void:
	dead = false
	_aim_toggled = false
	_fire_queued = 0.0
	health = MAX_HEALTH
	_since_damage = 99.0
	velocity = Vector3.ZERO
	global_position = _spawn
	_body.root.rotation = Vector3.ZERO
	_body.root.position = Vector3.ZERO
	_anim.speed_scale = 1.0
	for slot in weapons:
		slot.mag = slot.data.mag_size
		slot.reserve = slot.data.start_reserve
	_select(0, true)


## Ammo box: tops up every weapon's reserve. Returns false when already full.
func give_ammo() -> bool:
	var took := false
	for slot in weapons:
		var add: int = slot.data.mag_size * 2
		var before: int = slot.reserve
		slot.reserve = mini(slot.reserve + add, slot.data.max_reserve)
		took = took or slot.reserve > before
	return took


func heal(amount: float) -> bool:
	if health >= MAX_HEALTH:
		return false
	health = minf(health + amount, MAX_HEALTH)
	return true


func _update_animation() -> void:
	if dead:
		return
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	var anim := "idle"
	var anim_speed := 1.0
	if not is_on_floor():
		anim = "jump"
	elif ground_speed > (WALK_SPEED + RUN_SPEED) * 0.5:
		anim = "run"
		anim_speed = ground_speed / RUN_ANIM_SPEED
	elif ground_speed > 0.3:
		anim = "walk"
		anim_speed = ground_speed / WALK_ANIM_SPEED
	if _anim.current_animation != anim:
		_anim.play(anim, 0.15)
	_anim.speed_scale = anim_speed
