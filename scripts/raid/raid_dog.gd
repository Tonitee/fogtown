class_name RaidDog
extends Enemy
## The dog handler's guard dog (models/animals/dog.glb, clips in
## dog_anims.res). It heels at its handler's side on his rounds, or lies at a
## post when it has none (the courtyard dog).
##
## Its nose is the problem: it smells you within SMELL m on its floor, walls,
## crouching and darkness don't matter. The scent first makes it track you,
## nose down, growling; if you stay it stands and barks, which tells the crew
## where you are (the same as a guard spotting you). Once the crew is
## fighting, or you hurt it, it runs you down and bites.
## Two quiet answers: drop food where it can smell it (it goes to eat and its
## nose is busy for a while), or arrest its handler: with him down it stays
## by him, out of the fight.

enum Mode { HEEL, POST, TRACK, BARK, ATTACK, EAT, STAY }

const SMELL := 6.0
const SMELL_EATING := 2.0
const FOOD_SMELL := 11.0
const EAT_TIME := 14.0
const SIGHT := 12.0
const FOV_COS := 0.5
const CLOSE := 1.8                 # sensed at once this close
const CHASE := 7.0
const BITE := 14.0
const BITE_RANGE := 1.35
const BITE_GAP := 1.2
const CLIP_SPEED := {"sniff": 0.6, "walk": 1.3, "trot": 3.2, "gallop": 8.0}
const ANIMS := preload("res://models/animals/dog_anims.res")
const MODEL := preload("res://models/animals/dog.glb")
const ATLAS := preload("res://models/animals/dog_atlas.png")

var hideout: Node
var handler: Node                  # a RaidGuard, or null for a post dog
var mode := Mode.HEEL
var suspicion := 0.0
var meter_height := 1.25           # where the HUD's ?/! sits
var post := Vector3.INF            # global; where a post dog lies

var _visual: Node3D
var _ap: AnimationPlayer
var _mat: ShaderMaterial
var _clip := ""
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _goal := Vector3.INF
var _speed := 0.0
var _scent := Vector3.ZERO
var _bark_t := 0.0
var _bite_t := 0.0
var _lunge_t := -1.0
var _growl_t := 0.0
var _food: Node3D = null
var _eat_t := 0.0
var _still_t := 0.0
var _sense_t := 0.0


func _build() -> void:
	display_name = "GUARD DOG"
	max_health = 55.0
	health = max_health
	respawn_time = 1.0e9
	cash_chance = 0.0
	head_height = 1.0
	add_to_group("raid_dogs")
	var shape := CollisionShape3D.new()
	# an upright capsule: its round bottom rides up door sills and stair
	# lips (a box snags); the head and tail may brush walls
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 0.74
	shape.shape = cap
	shape.position = Vector3(0, 0.37, 0)
	add_child(shape)
	_visual = Node3D.new()
	_visual.rotation.y = PI            # the model faces +Z; actors face -Z
	add_child(_visual)
	var dog: Node3D = MODEL.instantiate()
	_visual.add_child(dog)
	_mat = ShaderMaterial.new()
	_mat.shader = Humanoid.PSX_TEXTURED
	_mat.set_shader_parameter("albedo_texture", ATLAS)
	for mi in dog.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _mat
	_ap = AnimationPlayer.new()
	dog.add_child(_ap)
	_ap.root_node = NodePath("..")
	_ap.add_animation_library("", ANIMS)
	_play("idle")


func _ready() -> void:
	super._ready()
	player = get_tree().get_first_node_in_group("player")
	for d in get_tree().get_nodes_in_group("raid_doors"):
		add_collision_exception_with(d.body())
	if handler == null:
		mode = Mode.POST
		if post == Vector3.INF:
			post = global_position


func _set_flash(c: Color) -> void:
	if _mat:
		_mat.set_shader_parameter("flash", c)


func _is_headshot(pos: Vector3) -> bool:
	return pos.distance_to(global_position + (-global_basis.z) * 0.55 + Vector3(0, 0.8, 0)) < 0.16


func is_engaging() -> bool:
	return mode == Mode.ATTACK


## Out of the fight for good (its handler is down): the hideout can clear.
func is_threat() -> bool:
	return not dead and mode != Mode.STAY


func is_watching() -> bool:
	return not dead and mode in [Mode.HEEL, Mode.POST, Mode.TRACK, Mode.BARK, Mode.EAT]


func is_fighting() -> bool:
	return mode == Mode.ATTACK or mode == Mode.BARK


# =================================================================== thinking
func _think(delta: float) -> void:
	if hideout == null:
		return
	_bite_t -= delta
	_growl_t -= delta
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	if mode != Mode.STAY and mode != Mode.ATTACK and _handler_down():
		_stay()
	if mode == Mode.ATTACK and hideout.cleared and (handler == null or _handler_down()):
		_stay()
	if mode != Mode.STAY and mode != Mode.ATTACK and _crew_fighting():
		_attack()
	if mode in [Mode.HEEL, Mode.POST, Mode.TRACK, Mode.EAT]:
		_sense(delta)
	var move := Vector3.ZERO
	match mode:
		Mode.HEEL:
			move = _heel(delta)
		Mode.POST:
			move = _go_and_settle(post, "lie", delta)
		Mode.TRACK:
			move = _track(delta)
		Mode.BARK:
			move = _barking(delta)
		Mode.ATTACK:
			move = _chase(delta)
		Mode.EAT:
			move = _eating(delta)
		Mode.STAY:
			move = _go_and_settle(handler.global_position if is_instance_valid(handler) else global_position, "lie", delta, 1.1)
	var flat := Vector3(move.x, 0, move.z)
	if flat.length() > 0.01:
		flat = flat.normalized() * _speed
		_face(flat, self, delta, 8.0)
	else:
		_speed = 0.0
	velocity.x = move_toward(velocity.x, flat.x, 14.0 * delta)
	velocity.z = move_toward(velocity.z, flat.z, 14.0 * delta)
	move_and_slide()
	_animate()


func _handler_down() -> bool:
	if handler == null:
		return false
	return not is_instance_valid(handler) or handler.dead or handler.is_body()


func _crew_fighting() -> bool:
	if hideout.alert >= Hideout.Alert.ALARM and hideout.player_inside():
		return true
	return handler != null and is_instance_valid(handler) and not handler.dead and handler.is_fighting()


func _sense(delta: float) -> void:
	_sense_t -= delta
	if _sense_t <= 0.0:
		_sense_t = 0.2
		if mode != Mode.EAT:
			_look_for_food()
	if player == null or player.get("dead") or not hideout.trespassing():
		suspicion = maxf(0.0, suspicion - 0.2 * delta)
		if mode == Mode.TRACK and suspicion < 0.3:
			_back_to_routine()
		return
	var to: Vector3 = player.global_position - global_position
	var d := to.length()
	var same_floor := absf(to.y) < 1.8
	var rate := 0.0
	var nose := SMELL_EATING if mode == Mode.EAT else SMELL
	if same_floor and d < nose:
		rate = 0.45 + 1.3 * (1.0 - d / nose)
	if same_floor and d < CLOSE:
		rate = 6.0
	if rate == 0.0 and mode != Mode.EAT and d < SIGHT and _sees(to):
		rate = 0.7
	if rate > 0.0:
		suspicion = minf(2.0, suspicion + rate * delta)
		_scent = player.global_position
		if suspicion >= 2.0:
			_bark()
		elif suspicion >= 1.0 and mode != Mode.TRACK:
			_start_track()
	else:
		suspicion = maxf(0.0, suspicion - 0.12 * delta)
		if mode == Mode.TRACK and suspicion < 0.3:
			_back_to_routine()


func _sees(to: Vector3) -> bool:
	if (-global_basis.z).dot(Vector3(to.x, 0, to.z).normalized()) < FOV_COS:
		return false
	var eye := global_position + Vector3(0, 0.75, 0)
	var q := PhysicsRayQueryParameters3D.create(eye, player.global_position + Vector3(0, 1.0, 0), Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _look_for_food() -> void:
	var best: Node3D = null
	var bd := FOOD_SMELL
	for f in get_tree().get_nodes_in_group("dog_food"):
		var n := f as Node3D
		if not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		var d := n.global_position.distance_to(global_position)
		if d < bd and absf(n.global_position.y - global_position.y) < 1.8:
			bd = d
			best = n
	if best:
		_food = best
		_eat_t = EAT_TIME
		mode = Mode.EAT
		_goal_to(best.global_position)


# =================================================================== modes
func _back_to_routine() -> void:
	mode = Mode.HEEL if handler != null else Mode.POST
	_goal = Vector3.INF
	_path = PackedVector3Array()


func _start_track() -> void:
	mode = Mode.TRACK
	_goal_to(_scent)
	_growl(true)


func _bark() -> void:
	if mode == Mode.BARK:
		return
	mode = Mode.BARK
	_bark_t = 0.0
	hideout.on_spotted(self)
	_alert_crew(_scent)


func _attack() -> void:
	mode = Mode.ATTACK
	suspicion = 2.0
	_goal = Vector3.INF


func _stay() -> void:
	mode = Mode.STAY
	suspicion = 0.0
	_goal = Vector3.INF
	_path = PackedVector3Array()
	if hideout.has_method("on_neutralised"):
		hideout.on_neutralised(self)


## A barking dog brings the crew: they come where it is pointing.
func _alert_crew(at: Vector3) -> void:
	for g in hideout.guards:
		if not is_instance_valid(g) or g.dead:
			continue
		if g.global_position.distance_to(global_position) < 18.0 and absf(g.global_position.y - global_position.y) < 2.5:
			g.alerted_by_shout(at)
	hideout.noise(global_position, 14.0, null, false)


func _heel(delta: float) -> Vector3:
	if not is_instance_valid(handler):
		return Vector3.ZERO
	var hb: Basis = handler.global_basis
	var spot: Vector3 = handler.global_position + hb.x * -0.75 + hb.z * 0.35
	var d := Vector2(spot.x - global_position.x, spot.z - global_position.z).length()
	var hv: Vector3 = handler.velocity
	if d < 0.45 and Vector2(hv.x, hv.z).length() < 0.2:
		_still_t += delta
		return Vector3.ZERO
	_still_t = 0.0
	var spd := 1.35 if d < 2.5 else 3.2
	if absf(spot.y - global_position.y) < 0.6 and d < 3.0 and _clear_line(spot):
		_speed = spd
		return spot - global_position
	if _goal == Vector3.INF or _goal.distance_to(spot) > 1.0:
		_goal_to(spot)
	return _follow(spd)


func _go_and_settle(at: Vector3, clip: String, delta: float, near := 0.4) -> Vector3:
	var d := Vector2(at.x - global_position.x, at.z - global_position.z).length()
	if d < near:
		_still_t += delta
		return Vector3.ZERO
	_still_t = 0.0
	if _goal == Vector3.INF or _goal.distance_to(at) > 0.8:
		_goal_to(at)
	return _follow(1.35)


func _track(_delta: float) -> Vector3:
	if _goal.distance_to(_scent) > 1.5:
		_goal_to(_scent)
	if global_position.distance_to(_scent) < 1.6:
		_growl(false)
		return Vector3.ZERO
	_growl(false)
	return _follow(0.6)


func _barking(delta: float) -> Vector3:
	_bark_t -= delta
	if player and not player.get("dead"):
		_face(player.global_position - global_position, self, delta, 6.0)
		if hideout.trespassing() and global_position.distance_to(player.global_position) < SMELL * 1.5:
			_scent = player.global_position
	if _bark_t <= 0.0:
		_bark_t = randf_range(0.5, 0.75)
		Sfx.play(self, "dog_bark", global_position + Vector3(0, 0.7, 0), 2.0, 0.1)
		hideout.noise(global_position, 14.0, null, false)
	# the barking only stops once the crew is on it, or you are long gone
	if player == null or global_position.distance_to(player.global_position) > 20.0:
		suspicion = maxf(0.0, suspicion - 0.25 * delta)
		if suspicion < 1.0:
			_back_to_routine()
	return Vector3.ZERO


func _chase(delta: float) -> Vector3:
	if player == null or player.get("dead"):
		mode = Mode.BARK
		return Vector3.ZERO
	var target: Vector3 = player.global_position
	var d := global_position.distance_to(target)
	if _lunge_t >= 0.0:
		_lunge_t += delta
		_face(target - global_position, self, delta, 10.0)
		if _lunge_t >= 0.32 and _lunge_t - delta < 0.32 and d < BITE_RANGE + 0.3 and player.get("vehicle") == null:
			player.apply_damage(BITE, {"source": self, "kind": "bite", "position": target + Vector3(0, 0.6, 0)})
			Sfx.play(self, "dog_snarl", global_position + Vector3(0, 0.6, 0), 2.0, 0.08)
		if _lunge_t > 0.85:
			_lunge_t = -1.0
		_speed = 2.0 if _lunge_t < 0.4 else 0.0
		return (target - global_position) if _lunge_t < 0.4 else Vector3.ZERO
	if player.get("vehicle") != null:
		_bark_t -= delta
		if _bark_t <= 0.0:
			_bark_t = 0.6
			Sfx.play(self, "dog_bark", global_position + Vector3(0, 0.7, 0), 2.0, 0.1)
		if d < 3.0:
			return Vector3.ZERO
	if d < BITE_RANGE and _bite_t <= 0.0:
		_bite_t = BITE_GAP
		_lunge_t = 0.0
		_play("lunge", 0.08)
		return Vector3.ZERO
	if d < BITE_RANGE * 0.8:
		return Vector3.ZERO
	if _growl_t <= 0.0:
		_growl_t = randf_range(1.2, 2.0)
		Sfx.play(self, "dog_snarl", global_position + Vector3(0, 0.6, 0), -2.0, 0.08)
	if absf(target.y - global_position.y) < 0.6 and d < 4.0 and _clear_line(target):
		_speed = CHASE if d > 2.5 else 3.2
		return target - global_position
	if _goal == Vector3.INF or _goal.distance_to(target) > 1.0 or _path.is_empty():
		_goal_to(target)
	return _follow(CHASE)


func _clear_line(target: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.4, 0), target + Vector3(0, 0.4, 0), Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _eating(delta: float) -> Vector3:
	if not is_instance_valid(_food) or _food.is_queued_for_deletion():
		_food = null
		_back_to_routine()
		return Vector3.ZERO
	var d := Vector2(_food.global_position.x - global_position.x, _food.global_position.z - global_position.z).length()
	if d > 0.55:
		if _goal.distance_to(_food.global_position) > 0.5:
			_goal_to(_food.global_position)
		return _follow(3.2)
	_face(_food.global_position - global_position, self, delta, 6.0)
	_eat_t -= delta
	if _eat_t <= 0.0:
		_food.queue_free()
		_food = null
		_back_to_routine()
	return Vector3.ZERO


func _growl(force: bool) -> void:
	if force or _growl_t <= 0.0:
		_growl_t = randf_range(2.0, 3.5)
		Sfx.play(self, "dog_growl", global_position + Vector3(0, 0.6, 0), -4.0, 0.06)


# =================================================================== paths
func _goal_to(at: Vector3) -> void:
	_goal = at
	_path = hideout.path(global_position, at)
	_path_i = 0
	_repath = 0.8


func _follow(speed: float) -> Vector3:
	_repath -= get_physics_process_delta_time()
	if _repath <= 0.0 and _goal != Vector3.INF:
		_path = hideout.path(global_position, _goal)
		_path_i = 0
		_repath = 0.8
	while _path_i < _path.size():
		var p := _path[_path_i]
		var d := Vector2(p.x - global_position.x, p.z - global_position.z)
		if d.length() > 0.3:
			_speed = speed
			return Vector3(d.x, 0, d.y)
		_path_i += 1
	return Vector3.ZERO


# =================================================================== body
func _animate() -> void:
	if _lunge_t >= 0.0:
		return
	var v := Vector2(velocity.x, velocity.z).length()
	if v > 0.15:
		var clip := "walk"
		if mode == Mode.TRACK or v < 0.9:
			clip = "sniff"
		elif v > 5.0:
			clip = "gallop"
		elif v > 2.2:
			clip = "trot"
		_play(clip, 0.25)
		_ap.speed_scale = clampf(v / float(CLIP_SPEED[clip]), 0.4, 1.6)
		return
	_ap.speed_scale = 1.0
	match mode:
		Mode.BARK:
			_play("bark", 0.2)
		Mode.EAT:
			_play("sniff", 0.3)
			_ap.speed_scale = 0.0 if _eat_t < EAT_TIME else 1.0     # head down, eating
		Mode.TRACK:
			_play("sniff", 0.3)
			_ap.speed_scale = 0.0
		Mode.POST, Mode.STAY:
			_play("lie" if _still_t > 1.0 else "idle", 0.5)
		Mode.HEEL:
			_play("sit" if _still_t > 3.0 else "idle", 0.5)
		_:
			_play("idle", 0.3)


func _play(clip: String, blend := 0.2) -> void:
	if clip == _clip:
		return
	_clip = clip
	_ap.play(clip, blend)


func _on_hurt(_info: Dictionary) -> void:
	if mode != Mode.ATTACK:
		hideout.on_spotted(self)
		_alert_crew(player.global_position if player else global_position)
		_attack()


func _on_death(_info: Dictionary) -> void:
	velocity = Vector3.ZERO
	_ap.speed_scale = 1.0
	_play("lie", 0.15)
	var tw := create_tween()
	tw.tween_property(_visual, "rotation:z", PI * 0.45, 0.35).set_delay(0.1)
	tw.parallel().tween_property(_visual, "position:y", 0.12, 0.35).set_delay(0.1)
	if hideout and hideout.has_method("on_neutralised"):
		hideout.on_neutralised(self)
