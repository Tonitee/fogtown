class_name ParcelDrop
extends Node3D
## The doorstep for a parcel job: walk up and press E to drop the parcel off.
## No model of its own; the HUD waypoint shows where it is.

const REACH := 2.2

var job: Dictionary
var jobs: DailyJobs


func _ready() -> void:
	add_to_group("interactables")


func interact_prompt(p: Node3D) -> String:
	if p.vehicle != null or p.global_position.distance_to(global_position) > REACH:
		return ""
	return "E  DROP OFF PARCEL"


func interact(_p: Node3D) -> void:
	Sfx.play(self, "swap", null, -6.0)
	jobs.deliver(job)
