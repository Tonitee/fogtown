extends RigidBody3D
## Food lying on the street after it was dropped. Walk up and press E to
## pick it back up. Disappears after a while. An empty coffee cup has no
## food_id and is just litter.

var food_id := ""
var lifetime := 45.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD
	mass = 0.2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.08, 0.12, 0.08) if food_id != "" and Food.is_drink(food_id) else Vector3(0.1, 0.11, 0.06)
	shape.shape = box
	shape.position.y = 0.055
	if Food.is_item(food_id):              # the gas can hangs below its handle origin
		box.size = Vector3(0.13, 0.25, 0.26)
		shape.position.y = -0.155
		mass = 1.5
	add_child(shape)
	if food_id != "":
		add_to_group("interactables")
		if not Food.is_drink(food_id) and not Food.is_item(food_id):
			add_to_group("dog_food")       # a raid's guard dog goes for it
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)


func interact_prompt(player: Node3D) -> String:
	if player.hands.holding() or global_position.distance_to(player.global_position) > 1.6:
		return ""
	return "E  PICK UP " + Food.MENU[food_id].name


func interact(player: Node3D) -> void:
	if player.hands.hold(food_id):
		Sfx.play(self, "drop", null, -8.0)
		queue_free()
