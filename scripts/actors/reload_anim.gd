class_name ReloadAnim
extends Node
## Per-gun reload choreography: drives ReloadArms hand targets over time,
## moves the gun's parts (slide, magazine, pump), shows loose magazines and
## shells in the left hand, and plays the matching sounds.
##
## Pistol: tilt gun, drop the empty magazine, fetch a fresh one from the
## belt, slam it in, rack the slide.
## Shotgun: tilt gun, then for each shell fetch it from the belt and push
## it into the loading port (ammo counts up one at a time), finish with a
## pump. Firing with shells loaded interrupts it.
##
## Hand positions are in character space (x right, y up from the feet,
## z forward). All timings and positions are first guesses for review.

signal loaded_magazine        # pistol / smg: magazine is in
signal loaded_shell           # shotgun / sniper: one round is in
signal struck                 # punch: fist at full reach
signal used_item              # medkit: dressing applied
signal finished

const PISTOL_TIME := 1.25
const SHOTGUN_INTRO := 0.3
const SHOTGUN_SHELL := 0.5
const SHOTGUN_PUMP := 0.45
const PUNCH_TIME := 0.34
const HEAL_TIME := 1.4

## Punch: [time 0..1, right fist]; the left stays up in a guard.
const PUNCH_RIGHT := [
	[0.00, Vector3(0.13, 1.36, 0.18)],
	[0.32, Vector3(0.03, 1.44, 0.64)],     # full reach: the hit lands here
	[0.45, Vector3(0.04, 1.43, 0.6)],
	[1.00, Vector3(0.13, 1.36, 0.18)],
]
const GUARD_LEFT := Vector3(-0.13, 1.4, 0.24)

## Medkit: the right hand holds the open tin, the left takes a dressing
## and presses it to the chest twice.
const R_MEDKIT := Vector3(0.1, 1.14, 0.3)
const HEAL_LEFT := [
	[0.00, Vector3(-0.02, 1.14, 0.32)],
	[0.18, Vector3(0.06, 1.18, 0.32)],     # into the tin
	[0.35, Vector3(-0.08, 1.36, 0.13)],    # press to the chest
	[0.5, Vector3(-0.04, 1.3, 0.15)],
	[0.65, Vector3(-0.09, 1.38, 0.12)],
	[0.85, Vector3(-0.05, 1.32, 0.14)],
	[1.00, Vector3(-0.02, 1.14, 0.32)],
]

# Where the right hand holds the gun while reloading.
const R_PISTOL := Vector3(0.08, 1.2, 0.34)
const R_SHOTGUN := Vector3(0.16, 1.08, 0.24)
const BELT := Vector3(-0.17, 0.96, 0.08)

## [time 0..1, left hand position]
const PISTOL_LEFT := [
	[0.00, Vector3(-0.04, 1.16, 0.32)],
	[0.12, Vector3(-0.02, 1.16, 0.33)],   # support hand still on the gun: mag drops
	[0.34, BELT],                          # reach for a fresh magazine
	[0.42, BELT],
	[0.62, Vector3(0.06, 1.06, 0.33)],    # line it up under the grip
	[0.70, Vector3(0.07, 1.12, 0.34)],    # slam it in
	[0.80, Vector3(0.07, 1.3, 0.38)],     # over the slide
	[0.88, Vector3(0.07, 1.28, 0.28)],    # rack it back
	[1.00, Vector3(-0.02, 1.16, 0.33)],
]

## One shell cycle, [time 0..1, left hand position]
const SHELL_LEFT := [
	[0.00, Vector3(0.02, 1.02, 0.36)],
	[0.35, BELT],                          # grab a shell
	[0.45, BELT],
	[0.78, Vector3(0.06, 0.98, 0.34)],    # at the loading port
	[0.90, Vector3(0.06, 1.0, 0.4)],      # thumb it in
	[1.00, Vector3(0.02, 1.02, 0.36)],
]

const PUMP_LEFT := [
	[0.0, Vector3(0.02, 1.04, 0.42)],
	[0.4, Vector3(0.02, 1.02, 0.32)],     # pump back
	[0.75, Vector3(0.02, 1.04, 0.43)],    # and forward
	[1.0, Vector3(0.02, 1.04, 0.42)],
]

var active := false
var time_left := 0.0
var total := 0.0

var _kind := ""
var _t := 0.0
var _shells := 0
var _body: Dictionary
var _gun: Node3D
var _held: Node3D               # loose mag/shell in the left hand
var _events_done := {}
var _owner3d: Node3D


func setup(owner3d: Node3D, body: Dictionary) -> void:
	_owner3d = owner3d
	_body = body


## kind: a gun id (pistol, smg: magazine; shotgun, sniper: round by round),
## "punch" or "heal". shells = how many rounds the shotgun / rifle will load.
func start(kind: String, gun: Node3D, shells := 1) -> void:
	_kind = kind
	_gun = gun
	_t = 0.0
	_shells = shells
	_events_done.clear()
	match kind:
		"pistol", "smg":
			total = PISTOL_TIME
		"punch":
			total = PUNCH_TIME
		"heal":
			total = HEAL_TIME
		_:
			total = SHOTGUN_INTRO + shells * SHOTGUN_SHELL + SHOTGUN_PUMP
	time_left = total
	active = true


func cancel() -> void:
	if not active:
		return
	active = false
	time_left = 0.0
	_reset_parts()


func _process(delta: float) -> void:
	var arms: ReloadArms = _body.reload_arms if _body else null
	if arms == null:
		return
	arms.influence = move_toward(arms.influence, 1.0 if active else 0.0, delta * (10.0 if active else 6.0))
	if not active:
		return
	_t += delta
	time_left = maxf(total - _t, 0.0)
	match _kind:
		"pistol", "smg":
			_pistol(arms)
		"punch":
			_punch(arms)
		"heal":
			_heal(arms)
		_:
			_shotgun(arms)
	if _t >= total:
		active = false
		_reset_parts()
		finished.emit()


func _pistol(arms: ReloadArms) -> void:
	var u := _t / PISTOL_TIME
	arms.right_target = R_PISTOL
	arms.right_hand_dir = Vector3(-0.2, 0.7, 1.0)   # muzzle forward and up
	arms.right_pole = Vector3(0.3, -1.0, -0.8)
	arms.left_pole = Vector3(-0.6, -1.0, -0.5)
	arms.left_target = _sample(PISTOL_LEFT, u)
	if _once("drop", u >= 0.12):
		_part("Mag").visible = false
		_drop_mag()
		Sfx.play(_owner3d, "mag_out", null, -4.0)
	if _once("grab", u >= 0.38):
		_hold(Humanoid.make_mag())
	if _once("insert", u >= 0.70):
		_release_held()
		_part("Mag").visible = true
		loaded_magazine.emit()
		Sfx.play(_owner3d, "mag_in", null, -3.0)
	var slide := _part("Slide")
	if slide:
		var back := smoothstep(0.82, 0.88, u) * (1.0 - smoothstep(0.9, 0.95, u))
		slide.position.y = slide.get_meta("base_y", 0.1) - back * 0.045
	if _once("rack", u >= 0.9):
		Sfx.play(_owner3d, "rack", null, -3.0)


func _shotgun(arms: ReloadArms) -> void:
	arms.right_target = R_SHOTGUN
	arms.right_hand_dir = Vector3(-0.35, 0.3, 1.0)  # barrel forward, across the body
	arms.right_pole = Vector3(0.4, -1.0, -0.8)
	arms.left_pole = Vector3(-0.6, -1.0, -0.3)
	var t := _t
	if t < SHOTGUN_INTRO:
		arms.left_target = SHELL_LEFT[0][1]
		return
	t -= SHOTGUN_INTRO
	var shells_time := _shells * SHOTGUN_SHELL
	if t < shells_time:
		var i := int(t / SHOTGUN_SHELL)
		var u := fmod(t, SHOTGUN_SHELL) / SHOTGUN_SHELL
		arms.left_target = _sample(SHELL_LEFT, u)
		if _once("grab%d" % i, u >= 0.4):
			_hold(Humanoid.make_round() if _kind == "sniper" else Humanoid.make_shell())
		if _once("load%d" % i, u >= 0.9):
			_release_held()
			loaded_shell.emit()
			Sfx.play(_owner3d, "shell", null, -3.0)
		return
	var p := clampf((t - shells_time) / SHOTGUN_PUMP, 0.0, 1.0)
	arms.left_target = _sample(PUMP_LEFT, p)
	var pump := _part("Pump")
	if pump:
		var back := smoothstep(0.1, 0.4, p) * (1.0 - smoothstep(0.45, 0.75, p))
		pump.position.y = pump.get_meta("base_y", 0.12) - back * 0.09
	if _once("pump", p >= 0.3):
		Sfx.play(_owner3d, "bolt" if _kind == "sniper" else "pump", null, -2.0)


func _punch(arms: ReloadArms) -> void:
	var u := _t / PUNCH_TIME
	arms.right_target = _sample(PUNCH_RIGHT, u)
	arms.right_hand_dir = Vector3(0.0, 0.25, 1.0)
	arms.right_pole = Vector3(1.0, -1.0, -0.4)
	arms.left_target = GUARD_LEFT
	arms.left_pole = Vector3(-1.0, -1.0, -0.4)
	# the punch comes from the hips: a small wind-up, then the trunk turns
	# the right shoulder through and leans into it, and recovers
	var turn := -0.10 * smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.12, 0.32, u)) \
		+ 0.38 * smoothstep(0.12, 0.32, u) * (1.0 - smoothstep(0.5, 1.0, u))
	var lean := 0.12 * smoothstep(0.12, 0.32, u) * (1.0 - smoothstep(0.5, 1.0, u))
	(_body.flinch as HitFlinch).drive = Vector3(lean, turn, 0.0)
	if _once("hit", u >= 0.32):
		struck.emit()


func _heal(arms: ReloadArms) -> void:
	var u := _t / HEAL_TIME
	arms.right_target = R_MEDKIT
	arms.right_hand_dir = Vector3(-0.3, 1.0, 0.4)
	arms.right_pole = Vector3(0.6, -1.0, -0.6)
	arms.left_pole = Vector3(-0.8, -1.0, -0.4)
	arms.left_target = _sample(HEAL_LEFT, u)
	if _once("open", u >= 0.15):
		Sfx.play(_owner3d, "bandage", null, -3.0)
	if _once("apply", u >= 0.8):
		used_item.emit()


## Smoothly interpolates [t, Vector3] keys.
func _sample(keys: Array, u: float) -> Vector3:
	u = clampf(u, 0.0, 1.0)
	for i in range(1, keys.size()):
		if u <= keys[i][0]:
			var t0: float = keys[i - 1][0]
			var t1: float = keys[i][0]
			var f := smoothstep(0.0, 1.0, (u - t0) / maxf(t1 - t0, 0.0001))
			return (keys[i - 1][1] as Vector3).lerp(keys[i][1], f)
	return keys[keys.size() - 1][1]


func _once(key: String, cond: bool) -> bool:
	if cond and not _events_done.has(key):
		_events_done[key] = true
		return true
	return false


func _part(part: String) -> Node3D:
	return _gun.get_node_or_null(part) as Node3D if _gun else null


func _hold(item: Node3D) -> void:
	_release_held()
	_held = item
	_body.hand_l.add_child(item)
	item.position = Vector3(0, 0.09, 0.02)


func _release_held() -> void:
	if _held:
		_held.queue_free()
		_held = null


## The empty magazine falls out of the grip and bounces on the street.
func _drop_mag() -> void:
	var mag_part := _part("Mag")
	if mag_part == null:
		return
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.03, 0.1, 0.04)
	shape.shape = box
	rb.add_child(shape)
	var mesh := Humanoid.make_mag()
	rb.add_child(mesh)
	_owner3d.get_tree().current_scene.add_child(rb)
	rb.global_transform = mag_part.global_transform
	rb.linear_velocity = -mag_part.global_basis.z * 1.2 + Vector3(0, -0.5, 0)
	rb.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	_owner3d.get_tree().create_timer(5.0, false).timeout.connect(rb.queue_free)


func _reset_parts() -> void:
	_release_held()
	if _body and _body.has("flinch"):
		(_body.flinch as HitFlinch).drive = Vector3.ZERO
	if _gun == null:
		return
	var mag := _part("Mag")
	if mag:
		mag.visible = true
	for part in ["Slide", "Pump"]:
		var n := _part(part)
		if n:
			n.position.y = n.get_meta("base_y", n.position.y)
