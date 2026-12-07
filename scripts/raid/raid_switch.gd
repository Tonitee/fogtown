class_name RaidSwitch
extends Node3D
## A thing in a hideout the player can use with E: the fuse box, the phone
## line junction box, the coal chute. `prompt` returns the HUD text (or ""
## when it can't be used now), `action` does it. An optional kit part is
## drawn at the node.

var reach := 1.4
var prompt: Callable              # func(player) -> String
var action: Callable              # func(player) -> void
var part := ""


func _ready() -> void:
	add_to_group("interactables")
	if part != "":
		EnvProps.add(self, "hideout", part, Vector3.ZERO, 0.0, EnvProps.material("hideout"))


func interact_prompt(player: Node3D) -> String:
	if player.get("vehicle") != null or not prompt.is_valid():
		return ""
	if global_position.distance_to(player.global_position + Vector3(0, 1.0, 0)) > reach:
		return ""
	return prompt.call(player)


func interact(player: Node3D) -> void:
	if action.is_valid():
		action.call(player)
