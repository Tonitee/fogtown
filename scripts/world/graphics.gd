class_name Graphics
## Draw distances and the GRAPHICS setting (pause menu > Settings).
##
## HIGH is the full look. LOW is for phones and weak laptops in the browser:
## no sun shadows (that pass draws everything near you a second time), props,
## people and cars stop being drawn sooner (LOW_RANGE of their usual
## distance), the camera draws 80 m instead of 120 m, and only the 2 nearest
## street lamps light the street instead of 6. The fog hides most of it.
##
## Draw distances follow the fog: anything that moves (people, cars, bikes,
## pickups) gets the same distance as the city's props (EnvProps.VIEW_DISTANCE,
## where the fog has swallowed ~93% of it), unless its code set its own.
## install() watches every node added to the game, so new cars, guards and
## dropped guns get theirs too.

const HIGH := 0
const LOW := 1
## Visibility ranges on LOW, as a share of the HIGH distance.
const LOW_RANGE := 0.65
## How far the camera draws on LOW, m.
const LOW_FAR := 80.0
const LOW_LAMPS := 2
const HIGH_LAMPS := 6

static var _tree: SceneTree


static func low() -> bool:
	return GameSettings.graphics_low


## FrameProbe ?probe=walk&noshadow: sun shadows off to measure what they cost.
static var probe_no_shadows := false

static func shadows() -> bool:
	return not GameSettings.graphics_low and not probe_no_shadows


## How many street lamps near the camera cast real light (StreetLights).
static func lamp_lights() -> int:
	return LOW_LAMPS if GameSettings.graphics_low else HIGH_LAMPS


## The camera's far plane for a camera that asks for `far`.
static func far(far_m: float) -> float:
	return minf(far_m, LOW_FAR) if GameSettings.graphics_low else far_m


static func set_quality(q: int) -> void:
	GameSettings.graphics_low = q == LOW
	if _tree:
		_fit_all(_tree.root)


## Call once when the game starts (main.gd): fits what exists and anything
## added later.
static func install(tree: SceneTree) -> void:
	if _tree != tree:
		_tree = tree
		tree.node_added.connect(func(n: Node) -> void:
			if n is GeometryInstance3D:
				_fit.call_deferred(n))
	_fit_all(tree.root)


static func _fit_all(n: Node) -> void:
	if n is GeometryInstance3D:
		_fit(n)
	for c in n.get_children():
		_fit_all(c)


static func _fit(gi: GeometryInstance3D) -> void:
	if not is_instance_valid(gi) or not gi.is_inside_tree():
		return
	if not gi.has_meta("draw_range"):
		var base := gi.visibility_range_end
		if base <= 0.0 and _moves(gi):
			base = EnvProps.VIEW_DISTANCE
			gi.visibility_range_end_margin = 5.0
		gi.set_meta("draw_range", base)
	var r: float = gi.get_meta("draw_range")
	if r > 0.0:
		gi.visibility_range_end = r * (LOW_RANGE if GameSettings.graphics_low else 1.0)


## Part of something that moves about the city (a person, car, bike or a gun
## on the ground). Their own little previews (wardrobe, map) have their own
## world and camera and are left alone.
static func _moves(gi: Node) -> bool:
	if gi.get_viewport() != _tree.root and not (gi.get_viewport() == GameView.vp):
		return false
	var n := gi.get_parent()
	while n:
		if n is CharacterBody3D or n is RigidBody3D or n is Area3D:
			return not n.is_in_group("player")
		n = n.get_parent()
	return false
