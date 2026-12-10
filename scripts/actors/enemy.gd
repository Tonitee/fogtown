class_name Enemy
extends CharacterBody3D
## Shared enemy plumbing: health, hit flash, death and respawn.
## Subclasses implement _think(delta), _on_hurt() and _on_death().

signal killed(enemy: Enemy)

@export var max_health := 100.0
@export var display_name := "ENEMY"
## Seconds after death before this enemy comes back (keeps the test loop going).
@export var respawn_time := 12.0
## Chance to drop a bundle of cash on death, and how much (min, max dollars).
@export var cash_chance := 0.5
@export var cash_range := Vector2i(3, 10)

var health := 100.0
var dead := false
var player: Node3D
var hurt_timer := 0.0        # HUD shows a health bar while > 0
var head_height := 1.75      # where the HUD health bar floats

var _spawn := Transform3D()
var _flash := 0.0
var _flash_color := Color(1, 1, 1)
var _flash_shown := -1.0
## Call _set_flash every tick even with no hit flash (the yurei fades its
## opacity through it). Others only touch their materials while flashing.
var flash_every_tick := false


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = Layers.ENEMY
	collision_mask = Layers.WORLD | Layers.PLAYER
	_spawn = global_transform
	health = max_health
	_build()


func _physics_process(delta: float) -> void:
	_flash = maxf(_flash - delta * 6.0, 0.0)
	hurt_timer = maxf(hurt_timer - delta, 0.0)
	if flash_every_tick or _flash > 0.0 or _flash_shown != 0.0:
		_set_flash(Color(_flash_color, _flash))
		_flash_shown = _flash
	if dead:
		return
	_think(delta)


## info: {position, normal, direction, source}. Returns {hit, killed, headshot}.
func apply_damage(amount: float, info: Dictionary) -> Dictionary:
	if dead or not _vulnerable():
		return {"hit": false}
	var headshot := _is_headshot(info.get("position", global_position))
	if headshot:
		amount *= 2.0
	health -= amount
	hurt_timer = 2.5
	_flash = 1.0
	Fx.impact(self, info.get("position", global_position), -info.get("direction", Vector3.FORWARD), _blood_kind())
	_on_hurt(info)
	if health <= 0.0:
		health = 0.0
		dead = true
		collision_layer = 0
		_on_death(info)
		_maybe_drop_cash()
		killed.emit(self)
		get_tree().create_timer(respawn_time, false).timeout.connect(_respawn_if_dead)
		return {"hit": true, "killed": true, "headshot": headshot}
	return {"hit": true, "killed": false, "headshot": headshot}


func _maybe_drop_cash() -> void:
	if randf() >= cash_chance:
		return
	var drop := Area3D.new()
	drop.set_script(load("res://scripts/combat/pickup.gd"))
	drop.set("kind", "cash")
	drop.set("amount", randi_range(cash_range.x, cash_range.y))
	drop.set("respawns", false)
	get_tree().current_scene.add_child(drop)
	drop.global_position = Vector3(global_position.x - 0.5, 0.0, global_position.z + 0.4)


func _respawn_if_dead() -> void:
	if dead:
		reset()


## Back to full health at the spawn point.
func reset() -> void:
	dead = false
	health = max_health
	hurt_timer = 0.0
	velocity = Vector3.ZERO
	global_transform = _spawn
	collision_layer = Layers.ENEMY
	_on_reset()


func _chest(node: Node3D) -> Vector3:
	# Sat in a car, the player's chest is down at window height.
	var seated: bool = node.get("vehicle") != null
	return node.global_position + Vector3(0, 0.55 if seated else 1.3, 0)


## Line of sight. The car the player is driving doesn't block it, so gangsters
## open fire on a car with you in it (the bodywork takes the bullets).
func _can_see(target: Node3D, eye_height := 1.6) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, eye_height, 0), _chest(target), Layers.WORLD)
	var car: Node = target.get("vehicle")
	if car is CollisionObject3D:
		q.exclude = [(car as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _face(dir: Vector3, node: Node3D, delta: float, rate := 10.0) -> void:
	dir.y = 0
	if dir.length() < 0.01:
		return
	node.rotation.y = lerp_angle(node.rotation.y, atan2(-dir.x, -dir.z), rate * delta)


## True while this enemy is actively fighting the player (blocks health regen).
func is_engaging() -> bool:
	return false


# --- for subclasses ---------------------------------------------------------
func _build() -> void:
	pass


func _think(_delta: float) -> void:
	pass


func _vulnerable() -> bool:
	return true


func _is_headshot(_pos: Vector3) -> bool:
	return false


func _blood_kind() -> String:
	return "blood"


func _set_flash(_c: Color) -> void:
	pass


func _on_hurt(_info: Dictionary) -> void:
	pass


func _on_death(_info: Dictionary) -> void:
	pass


func _on_reset() -> void:
	pass
