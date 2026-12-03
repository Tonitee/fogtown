class_name HitFlinch
extends SkeletonModifier3D
## A bullet hit jolts the upper body away from the shot: the chest and head
## snap back (or forward, or twist for a side hit) and spring back within
## about a third of a second. Added on top of whatever is playing, after the
## aim and reload IK, so the gun jolts with the body.

const STIFFNESS := 170.0
const DAMPING := 15.0

## Current offset (x = pitch back+, y = twist, z = side lean) and its speed.
var _off := Vector3.ZERO
## Extra trunk rotation driven directly by actions such as a punch
## (x = bend forward, y = turn left/right shoulder forward, z = side), radians.
var drive := Vector3.ZERO
var _vel := Vector3.ZERO
var _ids := {}


## dir_local: direction the shot travels, in the character's frame
## (x = his right, z = his forward). strength ~1 for a pistol round.
func hit(dir_local: Vector3, strength := 1.0) -> void:
	var d := dir_local.normalized()
	# pushed along the bullet: from the front (travelling -z) bends him back
	_vel += Vector3(-d.z * 9.0, d.x * 6.0, -d.x * 5.0) * clampf(strength, 0.3, 2.0)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var dt := get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
	dt = minf(dt, 0.05)
	_vel += (-STIFFNESS * _off - DAMPING * _vel) * dt
	_off += _vel * dt
	if _off.length() < 0.001 and _vel.length() < 0.01 and drive.length() < 0.001:
		return
	if _ids.is_empty():
		for n in ["spine", "chest", "neck", "head"]:
			_ids[n] = sk.find_bone(n)
	# spread over the spine: most in the chest, the head lags a little more
	for n in _ids:
		var w: float = {"spine": 0.25, "chest": 0.45, "neck": 0.15, "head": 0.25}[n]
		var b: int = _ids[n]
		if b < 0:
			continue
		var q := sk.get_bone_pose_rotation(b)
		# bone local axes on this rig: x = pitch (+ forward), y = twist, z = side
		var add := Quaternion.from_euler((Vector3(-_off.x, _off.y, _off.z) + drive) * w)
		sk.set_bone_pose_rotation(b, q * add)
