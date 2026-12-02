class_name AimArms
extends SkeletonModifier3D
## Raises both arms into a two-handed gun hold pointing along aim_dir.
## Runs after the AnimationPlayer, so legs keep walking while the arms aim.
## Blend it in and out with the built-in `influence` property.

## World-space direction to aim along.
var aim_dir := Vector3.FORWARD

var _ids := {}


func _cache(sk: Skeleton3D) -> void:
	for n in ["chest", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
		_ids[n] = sk.find_bone(n)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _ids.is_empty():
		_cache(sk)
	if _ids["chest"] < 0:
		return
	var dir := (sk.global_basis.orthonormalized().inverse() * aim_dir).normalized()
	var chest: Transform3D = sk.get_bone_global_pose(_ids["chest"])
	# Both hands meet at a grip point in front of the chest, a bit to the
	# right (gun side) and a little below the shoulders.
	var right := dir.cross(Vector3.UP).normalized()
	var grip := chest.origin + Vector3(0, 0.12, 0) + dir * 0.42 - right * 0.04
	for side in ["R", "L"]:
		var ua: int = _ids["upper_arm." + side]
		var fa: int = _ids["forearm." + side]
		var hand: int = _ids["hand." + side]
		var parent_g: Transform3D = sk.get_bone_global_pose(sk.get_bone_parent(ua))
		var ua_g: Transform3D = sk.get_bone_global_pose(ua)
		var want := (grip - ua_g.origin).normalized()
		var cur_y := ua_g.basis.y.normalized()
		var swing := Basis(Quaternion(cur_y, want)) * ua_g.basis.orthonormalized()
		var local := parent_g.basis.orthonormalized().inverse() * swing
		sk.set_bone_pose_rotation(ua, local.get_rotation_quaternion())
		sk.set_bone_pose_rotation(fa, sk.get_bone_rest(fa).basis.get_rotation_quaternion())
		sk.set_bone_pose_rotation(hand, sk.get_bone_rest(hand).basis.get_rotation_quaternion())
