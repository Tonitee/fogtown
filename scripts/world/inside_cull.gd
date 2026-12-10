class_name InsideCull
extends Node3D
## A room's contents (displays, mannequins, furniture) that only need drawing
## with the camera near the room: from further out the walls and the fog hide
## them, but they were still drawn every frame (the clothes store's racks were
## ~130 draw calls from the street, measured 2026-12-10).
##
## Put the contents under this node (same transform as the building) and give
## it the room box in its own space. Hidden while the camera is more than
## `reach` metres from that box (through the shop window from across the
## street still shows them).

const CHECK_EVERY := 0.25

var box := AABB()
var reach := 15.0
var _t := 0.0


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = CHECK_EVERY
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := to_local(cam.global_position)
	var show := c.distance_to(c.clamp(box.position, box.end)) < reach
	if visible != show:
		visible = show
