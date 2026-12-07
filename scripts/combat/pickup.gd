extends Area3D
## Walk-over pickup. kind "ammo" refills reserve ammo, "cash" is a bundle
## of notes worth `amount` (enemies sometimes drop one). ("health" still
## works but isn't placed: health comes back on its own out of combat.)
## Placed pickups come back after a while; dropped ones vanish after 30 s.

@export var kind := "ammo"
@export var respawns := true
@export var respawn_time := 15.0
@export var amount := 0

var _visual: Node3D
var _active := true
var _t := 0.0


func _ready() -> void:
	collision_layer = Layers.PICKUP
	collision_mask = Layers.PLAYER
	monitoring = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0 if kind == "cash" else 0.7   # cash is small: be generous
	shape.shape = sphere
	shape.position.y = 0.4
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)
	if kind == "cash":
		var wad := ItemMeshes.cash()
		wad.scale = Vector3.ONE * 1.8   # a bit bigger than life so it reads on the street
		wad.position.y = 0.15
		_visual.add_child(wad)
	elif kind == "clue":
		_visual.add_child(ItemMeshes.clue(clue_item()))
	elif kind == "health":
		Humanoid._box(_visual, Vector3(0.4, 0.28, 0.28), Vector3(0, 0.3, 0), Color(0.85, 0.85, 0.8))
		Humanoid._box(_visual, Vector3(0.24, 0.07, 0.29), Vector3(0, 0.3, 0), Color(0.75, 0.1, 0.1))
		Humanoid._box(_visual, Vector3(0.07, 0.2, 0.29), Vector3(0, 0.3, 0), Color(0.75, 0.1, 0.1))
	else:
		Humanoid._box(_visual, Vector3(0.42, 0.24, 0.28), Vector3(0, 0.3, 0), Color(0.3, 0.33, 0.22))
		Humanoid._box(_visual, Vector3(0.44, 0.05, 0.3), Vector3(0, 0.4, 0), Color(0.75, 0.6, 0.2))
	body_entered.connect(_on_body_entered)
	if not respawns:
		get_tree().create_timer(30.0, false).timeout.connect(queue_free)


## Which clue this is (by where it lies, so it stays the same thing).
func clue_item() -> String:
	return ItemMeshes.CLUES[absi(hash(name)) % ItemMeshes.CLUES.size()]


func _read_clue() -> bool:
	if Leads.me == null:
		return false
	var said := Leads.me.clue(clue_item())
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("message"):
		hud.message(said)
	return true


func _process(delta: float) -> void:
	_t += delta
	_visual.rotation.y += delta * 1.5
	_visual.position.y = 0.1 + sin(_t * 3.0) * 0.06


func _on_body_entered(body: Node) -> void:
	if not _active or not body.has_method("give_ammo"):
		return
	var used: bool
	match kind:
		"health": used = body.heal(35.0)
		"cash": used = body.give_cash(amount)
		"clue": used = _read_clue()
		_: used = body.give_ammo()
	if not used:
		return
	Sfx.play(self, "cash" if kind == "cash" else ("drop" if kind == "clue" else "pickup"))
	if body.has_signal("picked_up"):
		body.emit_signal("picked_up", kind)
	if not respawns:
		queue_free()
		return
	_active = false
	_visual.visible = false
	await get_tree().create_timer(respawn_time, false).timeout
	_active = true
	_visual.visible = true
	# Someone already standing on it gets it straight away.
	for b in get_overlapping_bodies():
		_on_body_entered(b)
