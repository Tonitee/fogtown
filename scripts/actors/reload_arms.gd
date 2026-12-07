class_name ReloadArms
extends SkeletonModifier3D
## Places both hands at target points with a simple two-bone IK, for the
## reload animations. Targets are in character space: x = right,
## y = up (from the feet), z = forward. Poles pick which way elbows bend.
## Blend in and out with the built-in `influence` property.

var right_target := Vector3(0.1, 1.1, 0.3)
var left_target := Vector3(-0.1, 1.1, 0.3)
var right_pole := Vector3(1.0, -1.0, -0.3)
var left_pole := Vector3(-1.0, -1.0, -0.3)
## Which way the right hand (and so the gun barrel) points. ZERO = follow the forearm.
var right_hand_dir := Vector3.ZERO
## false leaves the left arm to the animation (e.g. while carrying food).
var solve_left := true

var _ids := {}


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _ids.is_empty():
		for n in ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
			_ids[n] = sk.find_bone(n)
	if _ids["upper_arm.R"] < 0:
		return
	_solve(sk, "R", _to_skel(right_target), _to_skel(right_pole), _to_skel(right_hand_dir))
	if solve_left:
		_solve(sk, "L", _to_skel(left_target), _to_skel(left_pole), Vector3.ZERO)


## The rig faces +Z with the character's left on +X.
func _to_skel(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


## hand_up (optional): which way the back of the hand (the top of a held gun,
## hand +Z) should face, blended in by up_w; else the roll falls out of the swing.
func _solve(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3, hand_dir: Vector3, hand_up := Vector3.ZERO, up_w := 0.0) -> void:
	var ua: int = _ids["upper_arm." + side]
	var fa: int = _ids["forearm." + side]
	var hand: int = _ids["hand." + side]
	var l1 := sk.get_bone_rest(fa).origin.length()
	var l2 := sk.get_bone_rest(hand).origin.length()
	var parent_g: Transform3D = sk.get_bone_global_pose(sk.get_bone_parent(ua))
	var ua_g: Transform3D = sk.get_bone_global_pose(ua)
	var s := ua_g.origin

	# Elbow position from the triangle shoulder / elbow / wrist.
	var to := target - s
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var elbow := s + dir * a + bend * h

	# Upper arm: swing its axis onto shoulder -> elbow.
	var ua_basis := ua_g.basis.orthonormalized()
	var ua_new := Basis(Quaternion(ua_basis.y.normalized(), (elbow - s).normalized())) * ua_basis
	sk.set_bone_pose_rotation(ua, (parent_g.basis.orthonormalized().inverse() * ua_new).get_rotation_quaternion())

	# Forearm: start from its rest bend, then swing onto elbow -> wrist.
	var fa_rest := sk.get_bone_rest(fa).basis.orthonormalized()
	var fa_g := ua_new * fa_rest
	var fa_new := Basis(Quaternion(fa_g.y.normalized(), (target - elbow).normalized())) * fa_g
	sk.set_bone_pose_rotation(fa, (ua_new.inverse() * fa_new).get_rotation_quaternion())
	var hand_rest := sk.get_bone_rest(hand).basis.orthonormalized()
	if hand_dir == Vector3.ZERO:
		sk.set_bone_pose_rotation(hand, hand_rest.get_rotation_quaternion())
		return
	# Bend the wrist so the hand (and whatever it holds) points along hand_dir.
	var hand_g := fa_new * hand_rest
	var hand_new := Basis(Quaternion(hand_g.y.normalized(), hand_dir.normalized())) * hand_g
	if up_w > 0.0 and hand_up != Vector3.ZERO:
		# roll about the fingers' axis so the back of the hand faces hand_up
		var y := hand_new.y.normalized()
		var want := (hand_up - y * hand_up.dot(y))
		if want.length() > 0.001:
			var z := hand_new.z.normalized()
			var ang := z.signed_angle_to(want.normalized(), y)
			hand_new = Basis(y, ang * clampf(up_w, 0.0, 1.0)) * hand_new
	sk.set_bone_pose_rotation(hand, (fa_new.inverse() * hand_new).get_rotation_quaternion())
