class_name NeighbourDrop
extends Node3D
## A doorstep for a neighbour's errand (Dona Celeste's shopping bag): walk up
## and press E. No model of its own; the map marker shows where it is.

signal done

const REACH := 2.2

var prompt := "E  DROP OFF"


func _ready() -> void:
	add_to_group("interactables")


func interact_prompt(p: Node3D) -> String:
	if p.vehicle != null or p.global_position.distance_to(global_position) > REACH:
		return ""
	return prompt


func interact(_p: Node3D) -> void:
	Sfx.play(self, "swap", null, -6.0)
	done.emit()
	CityMap.clear_waypoint()
	queue_free()
