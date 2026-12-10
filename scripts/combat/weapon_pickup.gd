class_name WeaponPickup
extends Area3D
## A gun lying on the street: dropped by a dead gangster, or put down by
## the player (G, or swapping it for another gun). It stays there with the
## rounds that were left in it.
## Press E next to it to take it (see player.take_weapon). Walking over a
## gun you already carry empties its rounds into your reserve.
## Only the newest MAX_ON_GROUND guns are kept, so a long fight can't
## litter the city forever.

const MAX_ON_GROUND := 24
const REACH := 1.6
const DRAW_RANGE := 25.0

static var _all: Array[WeaponPickup] = []

var gun_id := "pistol"
var mag := 0
var reserve := 0


## Puts a gun on the ground near `pos` (snapped down onto whatever is below).
static func spawn(ctx: Node, id: String, rounds_in_mag: int, rounds_spare: int, pos: Vector3) -> WeaponPickup:
	var p := WeaponPickup.new()
	p.gun_id = id
	p.mag = rounds_in_mag
	p.reserve = rounds_spare
	ctx.get_tree().current_scene.add_child(p)
	var space := (ctx as Node3D).get_world_3d().direct_space_state if ctx is Node3D else null
	var ground := pos
	if space:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 1.0, 0), pos + Vector3(0, -3.0, 0), Layers.WORLD)
		var hit := space.intersect_ray(q)
		if hit:
			ground = hit.position
	p.global_position = ground
	p.rotation.y = randf() * TAU
	return p


func _ready() -> void:
	add_to_group("interactables")
	collision_layer = Layers.PICKUP
	collision_mask = Layers.PLAYER
	monitoring = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.8
	shape.shape = sphere
	shape.position.y = 0.3
	add_child(shape)
	# Laid flat: the gun's barrel (+Y) points along -Z and its top (+Z) up.
	var holder := Node3D.new()
	holder.rotation.x = -PI / 2
	holder.position.y = 0.05 if gun_id != "sniper" else 0.06
	add_child(holder)
	Humanoid.add_gun(holder, gun_id)
	# a gun on the ground is a few pixels past this; each was ~5 draw calls
	# wherever it lay in view (24 of them ~120, measured 2026-12-10)
	for mi in holder.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).visibility_range_end = DRAW_RANGE
	body_entered.connect(_on_body_entered)

	_all.append(self)
	while _all.size() > MAX_ON_GROUND:
		var old: WeaponPickup = _all.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _exit_tree() -> void:
	_all.erase(self)


func _on_body_entered(body: Node) -> void:
	if body.has_method("absorb_ammo"):
		body.absorb_ammo(self)


func gun_name() -> String:
	return Weapons.BY_ID[gun_id].name


func interact_prompt(player: Node3D) -> String:
	if player.get("vehicle") != null or global_position.distance_to(player.global_position) > REACH:
		return ""
	if player.gun_slot_of(gun_id) >= 0:
		return "E  TAKE %s AMMO" % gun_name() if mag + reserve > 0 else ""
	var full: bool = player.free_slot_for(gun_id) < 0
	return ("E  SWAP FOR " if full else "E  TAKE ") + gun_name()


func interact(player: Node3D) -> void:
	# hideout guns are picked up by hand (scripts/raid): reach, grab, take
	if has_meta("hand_pick") and player.has_method("raid_action"):
		if not RaidLoot.reach_for(player, global_position, "pickup_long" if gun_id != "pistol" else "",
				func(): if is_instance_valid(self): player.take_weapon(self)):
			player.take_weapon(self)
		return
	player.take_weapon(self)
