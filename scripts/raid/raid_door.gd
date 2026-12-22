class_name RaidDoor
extends Node3D
## A hinged door in a hideout. E opens and closes it; a locked one needs the
## lockpick first (hold still for LOCKPICK_TIME with the kneeling clip).
## Guards carry keys: they open any door on their way and it shuts behind
## them (still locked if it was). Opening or closing makes a little noise,
## a forced lock makes more.

const LOCKPICK_TIME := 3.2       # seconds kneeling at the lock (guess)
const KICK_TIME := 0.9           # the kick_door clip
const KICK_CONTACT := 0.48       # of it: the heel hits the lock side
const KICK_NOISE := 18.0         # design doc
const KICK_SPEED := 4.6          # m/s: you have to be sprinting at it
const SWING_TIME := 0.55
const REACH := 1.5

var hideout: Node                # Hideout (noise, alert)
var kind := "wood"
var width := 0.9
var height := 2.1
var open_angle := 1.6            # radians, sign = swing side
var locked := false
var door_name := ""

var is_open := false
var _leaf: Node3D
var _body: AnimatableBody3D
var _tween: Tween
var _guard_hold := 0.0           # a guard is walking through: stays open this long
var _closed_yaw := 0.0


func setup(data: Dictionary, owner_hideout: Node) -> void:
	hideout = owner_hideout
	door_name = data.name
	kind = data.kind
	width = data.width
	height = data.height
	open_angle = data.open
	locked = data.locked
	position = data.hinge
	_closed_yaw = data.yaw
	rotation.y = _closed_yaw


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("raid_doors")
	_leaf = Node3D.new()
	add_child(_leaf)
	var part := "door_gate" if kind == "gate" else ("door_metal" if kind == "metal" else "door_wood")
	var mi := EnvProps.add(_leaf, "hideout", part, Vector3.ZERO, 0.0,
			EnvProps.material("hideout", kind == "gate"))
	mi.scale = Vector3(width, height, 1.0) if kind != "gate" else Vector3(width, 1.0, 1.0)
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false     # follows the leaf's swing straight away
	_body.collision_layer = Layers.WORLD
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, 0.06)
	cs.shape = box
	cs.position = Vector3(width * 0.5, height * 0.5, 0)
	_body.add_child(cs)
	_leaf.add_child(_body)


func body() -> PhysicsBody3D:
	return _body


func centre() -> Vector3:
	return global_transform * Vector3(width * 0.5, 1.0, 0)


## Only runs while a guard holds the door (guard_pass).
func _physics_process(delta: float) -> void:
	if _guard_hold <= 0.0:
		set_physics_process(false)
	else:
		_guard_hold -= delta
		if _guard_hold <= 0.0 and is_open and not _someone_in_doorway():
			_swing(false, null)
		elif _guard_hold <= 0.0 and is_open:
			_guard_hold = 0.5


func _someone_in_doorway() -> bool:
	var c := centre()
	for g in get_tree().get_nodes_in_group("raid_guards"):
		if (g as Node3D).global_position.distance_to(c) < 1.0:
			return true
	var p := get_tree().get_first_node_in_group("player") as Node3D
	return p != null and p.global_position.distance_to(c) < 0.8


## A guard walking through: opens it (keys) and lets it shut behind him.
func guard_pass() -> void:
	if not is_open:
		_swing(true, null)
	_guard_hold = 2.0
	set_physics_process(true)


func interact_prompt(player: Node3D) -> String:
	if player.get("vehicle") != null or centre().distance_to(player.global_position + Vector3(0, 1.0, 0)) > REACH:
		return ""
	if is_open:
		return "E  CLOSE"
	if kind != "gate" and _sprinting(player):
		return "E  KICK IT IN"
	return "E  PICK THE LOCK" if locked else "E  OPEN"


func _sprinting(player: Node3D) -> bool:
	var v: Vector3 = player.get("velocity") if player.get("velocity") != null else Vector3.ZERO
	return Vector2(v.x, v.z).length() > KICK_SPEED


func interact(player: Node3D) -> void:
	if is_open:
		_swing(false, player)
		return
	if kind != "gate" and _sprinting(player):
		_kick(player)
		return
	if not locked:
		_swing(true, player)
		return
	# kneel at the lock, on this side of the door
	var c := centre()
	var n := global_basis.z
	var side := signf((player.global_position - c).dot(n))
	if side == 0.0:
		side = 1.0
	var at := c + n * side * 0.55
	at.y = player.global_position.y
	var face := atan2(n.x * side, n.z * side)       # look at the door (-Z forward)
	if player.has_method("raid_action"):
		player.raid_action("lockpick", at, face, LOCKPICK_TIME, {LOCKPICK_TIME - 0.1: func():
			locked = false
			Sfx.play(self, "pickup", global_position, -6.0)
			if hideout:
				hideout.noise(c, 2.0, player)
			_swing(true, player)})


## Kicked in: instant and loud. The lock gives, the leaf slams open, every
## guard within 18 m hears it, and kicking the front door rings the alarm
## at once (going in loud on purpose).
func _kick(player: Node3D) -> void:
	var c := centre()
	var n := global_basis.z
	var side := signf((player.global_position - c).dot(n))
	if side == 0.0:
		side = 1.0
	var at := c + n * side * 0.78
	at.y = player.global_position.y
	var face := atan2(n.x * side, n.z * side)
	if not player.has_method("raid_action"):
		return
	player.raid_action("kick_door", at, face, KICK_TIME, {KICK_TIME * KICK_CONTACT: func():
		locked = false
		Sfx.play(self, "door_kick", c, 0.0)
		# swings away from the kicker, hard, and bounces a little
		var away := open_angle
		is_open = true
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_leaf, "rotation:y", away * 1.05, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_leaf, "rotation:y", away * 0.92, 0.25).set_trans(Tween.TRANS_SINE)
		if hideout:
			hideout.noise(c, KICK_NOISE, player, true)
			if hideout.has_method("door_world") and hideout.door_world().distance_to(c) < 2.0:
				hideout.raise(Hideout.Alert.ALARM)})


## by: the player (makes a little noise guards can hear) or null (a guard).
func _swing(open: bool, by: Node3D) -> void:
	is_open = open
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_leaf, "rotation:y", open_angle if open else 0.0, SWING_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if hideout and by:
		hideout.noise(centre(), 3.0, by)
