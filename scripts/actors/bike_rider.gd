class_name BikeRider
extends ReloadArms
## Puts the body on a bike: hips on the saddle, hands on the grips, feet on
## the pedals, all by IK from where the bike's parts really are this frame,
## so the feet go round with the cranks and never slide. The bike
## (scripts/vehicles/bike.gd) decides the choreography (riding, a foot down
## at a stop, stepping through the frame to get on) and hands this modifier
## world-space targets through Bike.rider_targets(); this only solves them.
##
## The torso pitches forward from the hips just enough for the arms to reach
## the bars with soft elbows, the head stays level and looks up the road.
## Runs after the animation and the arm modifiers, before HitFlinch.
## Blend in and out with the built-in `influence` property.

## The Bike to ride, or null.
var bike: Node3D

var _leg := {}
var _trunk := {}
const REACH := 0.9          # wrist this fraction of the arm's full length from the shoulder


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or bike == null or not is_instance_valid(bike):
		return
	if _trunk.is_empty():
		for n in ["hips", "spine", "chest", "neck", "head"]:
			_trunk[n] = sk.find_bone(n)
		for n in ["thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]:
			_leg[n] = sk.find_bone(n)
		for n in ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
			_ids[n] = sk.find_bone(n)
		if _trunk.hips < 0:
			_trunk.clear()
			return
	var t: Dictionary = bike.rider_targets()
	var inv := sk.global_transform.affine_inverse()
	var to_s := func(v: Vector3) -> Vector3: return inv * v
	var sb := inv.basis.orthonormalized()

	# --- trunk: hips at the seat, torso leaning toward the bars ---------------
	var hips: int = _trunk.hips
	var hips_rest := sk.get_bone_global_rest(hips)
	var torso: Basis = sb * (t.torso as Basis)
	var hip_pos: Vector3 = to_s.call(t.hips)
	# shoulder midpoint relative to the hips joint, at rest
	var sh_rest := (sk.get_bone_global_rest(_ids["upper_arm.L"]).origin + sk.get_bone_global_rest(_ids["upper_arm.R"]).origin) * 0.5 - hips_rest.origin
	var grip_mid: Vector3 = (to_s.call(t.hand_l) + to_s.call(t.hand_r)) * 0.5
	var arm_len := sk.get_bone_rest(_ids["forearm.L"]).origin.length() + sk.get_bone_rest(_ids["hand.L"]).origin.length()
	var want := arm_len * REACH
	var pitch: float = t.get("pitch", 0.2)
	if t.get("reach", true):
		# bisection: more pitch = shoulders further forward and lower
		var lo := 0.0
		var hi := 1.0
		for i in 12:
			var mid := (lo + hi) * 0.5
			var sh := hip_pos + torso * Basis(Vector3.RIGHT, mid) * sh_rest
			if sh.distance_to(grip_mid) > want:
				lo = mid
			else:
				hi = mid
		pitch = maxf((lo + hi) * 0.5, pitch)
	var hb := torso * Basis(Vector3.RIGHT, pitch * 0.75)
	sk.set_bone_pose_position(hips, hip_pos)
	sk.set_bone_pose_rotation(hips, (hb * hips_rest.basis.orthonormalized()).get_rotation_quaternion())
	_set_global(sk, _trunk.spine, torso * Basis(Vector3.RIGHT, pitch * 0.9))
	_set_global(sk, _trunk.chest, torso * Basis(Vector3.RIGHT, pitch * 1.05))
	# the head stays level-ish and looks along the bike
	var look: Basis = sb * (t.look as Basis)
	_set_global(sk, _trunk.neck, look * Basis(Vector3.RIGHT, pitch * 0.4))
	_set_global(sk, _trunk.head, look * Basis(Vector3.RIGHT, 0.08))

	# --- arms: hands on the grips, elbows soft, out and down ------------------
	_solve(sk, "L", to_s.call(t.hand_l), sb * Vector3(0.9, -1.0, -0.4), Vector3.ZERO)
	_solve(sk, "R", to_s.call(t.hand_r), sb * Vector3(-0.9, -1.0, -0.4), Vector3.ZERO)

	# --- legs: ankles to the pedals (or the ground), knees forward -----------
	_solve_leg(sk, "L", to_s.call(t.foot_l), sb * (t.knee_l as Vector3), sb * (t.toe_l as Vector3))
	_solve_leg(sk, "R", to_s.call(t.foot_r), sb * (t.knee_r as Vector3), sb * (t.toe_r as Vector3))


## Turns a bone so its rest pose, rotated by `rot` (skeleton space), is its
## global orientation.
func _set_global(sk: Skeleton3D, bone: int, rot: Basis) -> void:
	var rest_g := sk.get_bone_global_rest(bone).basis.orthonormalized()
	var parent_g := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (parent_g.inverse() * (rot * rest_g)).get_rotation_quaternion())


## Two-bone leg IK: thigh and shin reach the ankle `target`, the knee bends
## toward `pole`, the foot points along `toe`.
func _solve_leg(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3, toe: Vector3) -> void:
	var th: int = _leg["thigh." + side]
	var sh: int = _leg["shin." + side]
	var ft: int = _leg["foot." + side]
	var l1 := sk.get_bone_rest(sh).origin.length()
	var l2 := sk.get_bone_rest(ft).origin.length()
	var parent_g: Transform3D = sk.get_bone_global_pose(sk.get_bone_parent(th))
	var th_g: Transform3D = sk.get_bone_global_pose(th)
	var s := th_g.origin
	var to := target - s
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var knee := s + dir * a + bend * h
	var ankle := s + dir * d
	var th_basis := th_g.basis.orthonormalized()
	var th_new := Basis(Quaternion(th_basis.y.normalized(), (knee - s).normalized())) * th_basis
	sk.set_bone_pose_rotation(th, (parent_g.basis.orthonormalized().inverse() * th_new).get_rotation_quaternion())
	var sh_rest := sk.get_bone_rest(sh).basis.orthonormalized()
	var sh_g := th_new * sh_rest
	var sh_new := Basis(Quaternion(sh_g.y.normalized(), (ankle - knee).normalized())) * sh_g
	sk.set_bone_pose_rotation(sh, (th_new.inverse() * sh_new).get_rotation_quaternion())
	var ft_rest := sk.get_bone_rest(ft).basis.orthonormalized()
	var ft_g := sh_new * ft_rest
	var ft_new := Basis(Quaternion(ft_g.y.normalized(), toe.normalized())) * ft_g
	sk.set_bone_pose_rotation(ft, (sh_new.inverse() * ft_new).get_rotation_quaternion())
