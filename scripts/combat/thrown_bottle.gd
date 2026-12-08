class_name ThrownBottle
extends RigidBody3D
## An empty bottle thrown to draw a guard away (police tools: distraction).
## It flies, smashes on whatever it hits, and the nearest guard who can hear
## it comes to look (Hideout.distraction).

const NOISE := 14.0              # m, design doc: breaking glass
var _done := false


static func throw(from_node: Node, at: Vector3, vel: Vector3) -> ThrownBottle:
	var b := ThrownBottle.new()
	from_node.get_tree().current_scene.add_child(b)
	b.global_position = at
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(6, 10), randf_range(-2, 2), randf_range(-2, 2))
	return b


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD | Layers.ENEMY
	contact_monitor = true
	max_contacts_reported = 2
	continuous_cd = true
	mass = 0.4
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.035
	cap.height = 0.24
	shape.shape = cap
	add_child(shape)
	var mesh := Food.make("beer")
	mesh.position.y = -0.11
	add_child(mesh)
	body_entered.connect(func(_b): _smash())
	get_tree().create_timer(4.0, false).timeout.connect(_smash)


func _smash() -> void:
	if _done or not is_inside_tree():
		return
	_done = true
	var at := global_position
	Sfx.play(self, "bottle_smash", at, -2.0)
	Fx.impact(self, at, Vector3.UP, "glass")
	for h in get_tree().get_nodes_in_group("hideouts"):
		h.distraction(at, NOISE)
	queue_free()
