class_name AimArms
extends ReloadArms
## Raises both arms into a two-handed gun hold pointing along aim_dir.
## Runs after the AnimationPlayer, so legs keep walking while the arms aim.
## Blend it in and out with the built-in `influence` property.
##
## The hands meet a little short of full reach, so the elbows stay soft
## (a real shooter never locks them), the right elbow out and the support
## elbow down. Each shot pushes the grip back and the muzzle up (`kick`),
## and the arms absorb it over a fraction of a second.

## World-space direction to aim along.
var aim_dir := Vector3.FORWARD
## Recoil: add to it per shot (about 1 for a pistol); it springs back to 0.
var kick := 0.0

var _kick_v := 0.0
var _chest := -1


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _chest < 0:
		_chest = sk.find_bone("chest")
		for n in ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
			_ids[n] = sk.find_bone(n)
	if _chest < 0:
		return
	# recoil spring (critically damped-ish)
	var dt := minf(get_process_delta_time(), 0.05)
	_kick_v += (-260.0 * kick - 26.0 * _kick_v) * dt
	kick += _kick_v * dt
	var dir := (sk.global_basis.orthonormalized().inverse() * aim_dir).normalized()
	var chest: Transform3D = sk.get_bone_global_pose(_chest)
	# Skeleton space: the rig faces +Z with the character's left on +X.
	var right := dir.cross(Vector3.UP).normalized()      # points to his left here
	var k := clampf(kick, -0.5, 1.5)
	var grip := chest.origin + Vector3(0, 0.12 + 0.02 * k, 0) + dir * (0.38 - 0.06 * k) - right * 0.04
	var muzzle := (dir + Vector3.UP * 0.12 * k).normalized()
	# elbows: the gun arm's out to the side and down, the support arm's down
	var pole_r := (-right * 0.8 + Vector3.DOWN).normalized()
	var pole_l := (right * 0.3 + Vector3.DOWN).normalized()
	_solve(sk, "R", grip, pole_r, muzzle)
	_solve(sk, "L", grip + right * 0.03 + dir * 0.02, pole_l, Vector3.ZERO)
