class_name CarryArms
extends ReloadArms
## Holds the current gun naturally while walking, running, standing or
## jumping (not aiming): a one-handed low carry for the pistol, a two-handed
## low ready for the SMG, shotgun and sniper. Runs before AimArms and
## ReloadArms, so aiming and reloading blend over it.
##
## Hand points are in character space at rest (x right, y up from the feet,
## z forward) and are carried along with the chest bone, so the gun bobs,
## leans and turns with the torso of whatever animation is playing.
## Blend in and out with the built-in `influence` property.

## Carry pose per gun: right wrist, barrel direction, left wrist (null =
## left arm keeps the animation's swing), and how far the right hand pumps
## forward / back with the stride (metres, at full run).
const POSES := {
	"pistol": {
		"right": Vector3(0.2, 1.04, 0.22), "dir": Vector3(-0.1, -0.6, 1.0),
		"left": null, "pump": 0.07,
	},
	"smg": {
		"right": Vector3(0.13, 1.09, 0.22), "dir": Vector3(-0.12, -0.45, 1.0),
		"left": Vector3(0.0, 1.05, 0.27), "pump": 0.0,
	},
	"shotgun": {
		"right": Vector3(0.17, 1.08, 0.12), "dir": Vector3(-0.42, -0.32, 1.0),
		"left": Vector3(-0.04, 1.0, 0.39), "pump": 0.0,
	},
	"sniper": {
		"right": Vector3(0.17, 1.08, 0.1), "dir": Vector3(-0.45, -0.3, 1.0),
		"left": Vector3(-0.08, 1.0, 0.42), "pump": 0.0,
	},
}

## Gun id from POSES; unknown ids (fists, medkit) carry nothing.
var kind := "pistol"
## Gait phase in radians (0..TAU over one stride) and how much of a run it
## is (0 = standing, 1 = full run); the owner sets both from its animation.
var phase := 0.0
var stride := 0.0

var _chest := -1
var _r := Vector3.ZERO
var _l := Vector3.ZERO
var _d := Vector3.FORWARD
var _has_pose := false


static func carries(id: String) -> bool:
	return POSES.has(id)


## Rest-space carry hands for a gun at this point of the stride (before the
## chest follow): {right, dir, left (null = free)}. HolsterArms ends a draw here.
static func pose_at(id: String, phase: float, stride: float) -> Dictionary:
	var pose: Dictionary = POSES[id]
	var pump: float = pose.pump * stride * sin(phase)
	return {"right": (pose.right as Vector3) + Vector3(0, absf(pump) * 0.3, pump),
		"dir": (pose.dir as Vector3).normalized(), "left": pose.left}


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or not POSES.has(kind):
		return
	if _chest < 0:
		_chest = sk.find_bone("chest")
		if _chest < 0:
			return
	var pose: Dictionary = POSES[kind]
	var want_r: Vector3 = pose.right
	var pump: float = pose.pump * stride * sin(phase)
	want_r += Vector3(0, absf(pump) * 0.3, pump)
	var want_d: Vector3 = (pose.dir as Vector3).normalized()
	var want_l: Vector3 = pose.left if pose.left != null else Vector3.ZERO
	# Ease between guns instead of snapping on a swap.
	var t := 1.0 if not _has_pose else clampf(get_process_delta_time() * 14.0, 0.0, 1.0)
	_r = _r.lerp(want_r, t)
	_d = _d.slerp(want_d, t).normalized()
	_l = _l.lerp(want_l, t)
	_has_pose = true

	# Move the rest-space points along with the chest.
	var chest_now := sk.get_bone_global_pose(_chest)
	var chest_rest := sk.get_bone_global_rest(_chest)
	var follow := chest_now * chest_rest.affine_inverse()
	right_target = _to_skel(follow * _to_skel(_r))
	right_hand_dir = _to_skel(follow.basis * _to_skel(_d))
	solve_left = pose.left != null
	left_target = _to_skel(follow * _to_skel(_l))
	right_pole = Vector3(1.0, -1.0, -0.4)
	left_pole = Vector3(-1.0, -1.2, -0.2)
	super._process_modification()
