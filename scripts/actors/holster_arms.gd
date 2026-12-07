class_name HolsterArms
extends ReloadArms
## Draws a gun off the body and puts it back (Antonio 2026-12-07), over
## whatever the legs are doing, so you can draw on the move.
##
## Draw: the right hand leaves its swing, reaches the gun where it rides
## (GunMounts), closes on the grip (`grabbed`: the gun moves to the hand),
## pulls it clear along the way it sits (up out of the holster, up over the
## shoulder, out and round from the small of the back), brings it to the
## front and settles into the CarryArms pose; the left hand comes up to the
## fore-end of a long gun at the end. Holstering plays the same path
## backwards (`stowed` when the gun is back in place) and lets the hand go.
##
## Keys: t (0..1 of the draw), ref and point. ref "P" = where the
## animation has the hand right now, "M" = offset from the mount (character
## space, turns with the mount's bone; zero = on the grip, gun lined up
## with the mount), "C" = a point that moves with the chest, "K" = the
## gun's carry pose. dir = where the fingers (the barrel) point. pole = which
## way the elbow goes. Times and paths are first guesses for review.

signal grabbed
signal stowed
signal done

const ELBOW_OUT := Vector3(1.0, -1.0, -0.4)    # CarryArms' right pole

const DRAW := {
	"hip": {
		"time": 0.62, "holster": 0.66, "grab": 0.4, "left": -1.0,
		"keys": [
			{"t": 0.0, "ref": "P"},
			{"t": 0.4, "ref": "M", "at": Vector3.ZERO, "pole": Vector3(1.0, -0.2, -1.0)},
			{"t": 0.6, "ref": "M", "at": Vector3(0.01, 0.15, 0.02), "dir": Vector3(0.0, -1.0, 0.15), "upw": 0.6, "pole": Vector3(1.0, -0.4, -1.0)},
			{"t": 0.8, "ref": "C", "at": Vector3(0.2, 1.1, 0.14), "dir": Vector3(-0.05, -0.45, 1.0), "pole": ELBOW_OUT},
			{"t": 1.0, "ref": "K"},
		],
	},
	"back_a": {
		"time": 0.95, "holster": 1.0, "grab": 0.42, "left": 0.7,
		"keys": [
			{"t": 0.0, "ref": "P"},
			{"t": 0.22, "ref": "M", "at": Vector3(0.06, 0.2, 0.16), "dir": Vector3(0.0, -0.4, -1.0), "pole": Vector3(0.8, 1.0, 0.5)},
			{"t": 0.42, "ref": "M", "at": Vector3.ZERO, "pole": Vector3(0.8, 1.0, 0.4)},
			{"t": 0.6, "ref": "M", "at": Vector3(0.1, 0.3, 0.12), "dir": Vector3(0.4, -0.85, -0.35), "upw": 0.5, "pole": Vector3(1.0, 0.7, 0.2)},
			{"t": 0.8, "ref": "C", "at": Vector3(0.3, 1.18, 0.1), "dir": Vector3(0.15, -0.45, 1.0), "pole": Vector3(1.0, -0.5, -0.3)},
			{"t": 1.0, "ref": "K"},
		],
	},
	"back_b": {
		"time": 0.9, "holster": 0.95, "grab": 0.4, "left": 0.68,
		"keys": [
			{"t": 0.0, "ref": "P"},
			{"t": 0.2, "ref": "M", "at": Vector3(0.1, 0.02, 0.14), "dir": Vector3(0.0, -0.7, -0.7), "pole": Vector3(1.0, 0.0, -0.6)},
			{"t": 0.4, "ref": "M", "at": Vector3.ZERO, "pole": Vector3(1.0, 0.1, -0.5)},
			{"t": 0.58, "ref": "M", "at": Vector3(0.16, 0.02, 0.15), "dir": Vector3(0.15, 0.85, -0.5), "upw": 0.5, "pole": Vector3(1.0, -0.3, -0.5)},
			{"t": 0.78, "ref": "C", "at": Vector3(0.3, 1.05, 0.12), "dir": Vector3(0.05, 0.55, 0.85), "pole": Vector3(1.0, -0.8, -0.4)},
			{"t": 1.0, "ref": "K"},
		],
	},
}

var carry: CarryArms

var _active := false
var _draw := true
var _mount := ""
var _gun := ""
var _t := 0.0
var _total := 1.0
var _event_done := false
var _bones := {}


func busy() -> bool:
	return _active


## True while drawing and the hand already has the gun (or holstering and it
## doesn't yet): the gun is in the hand.
func gun_in_hand() -> bool:
	return _event_done if _draw else not _event_done


func play(mount: String, gun: String, draw: bool) -> void:
	_mount = mount
	_gun = gun
	_draw = draw
	_t = 0.0
	var def: Dictionary = DRAW[mount]
	_total = def.time if draw else def.holster
	_event_done = false
	_active = true
	influence = 1.0


## Calls it off on the spot (getting into a car, dying); the caller snaps
## the guns to where they belong.
func stop() -> void:
	_active = false
	influence = 0.0


func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	var u := clampf(_t / _total, 0.0, 1.0)
	var grab: float = DRAW[_mount].grab
	if not _event_done and (u >= grab if _draw else u >= 1.0 - grab):
		_event_done = true
		if _draw:
			grabbed.emit()
		else:
			stowed.emit()
	if u >= 1.0:
		_active = false
		influence = 0.0
		done.emit()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or not _active:
		return
	if _bones.is_empty():
		for n in ["chest", "hips", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
			_bones[n] = sk.find_bone(n)
			_ids[n] = _bones[n]
	if _bones.chest < 0:
		return
	var def: Dictionary = DRAW[_mount]
	var u := clampf(_t / _total, 0.0, 1.0)
	var k := u if _draw else 1.0 - u          # holstering runs the draw backwards

	# right hand: a smooth path through all the keys (velocity carries
	# through each one, it eases out of the first and into the last)
	var keys: Array = def.keys
	var ev := []
	for key in keys:
		ev.append(_eval(sk, key, "R"))
	var i := 1
	while i < keys.size() - 1 and k > keys[i].t:
		i += 1
	var t0: float = keys[i - 1].t
	var t1: float = keys[i].t
	var f := clampf((k - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
	var pos := _hermite(ev, keys, i, f)
	var e := smoothstep(0.0, 1.0, f)
	var a: Dictionary = ev[i - 1]
	var b: Dictionary = ev[i]
	var dir := _nlerp(a.dir, b.dir, e)
	var up := _nlerp(a.up, b.up, e)
	var upw := lerpf(a.upw, b.upw, e)
	var pole := _nlerp(a.pole, b.pole, e)
	_solve(sk, "R", pos, pole, dir, up, upw)

	# left hand: free until late in the draw, then onto the fore-end
	var lf: float = def.left
	if lf >= 0.0 and k > lf:
		var target := CarryArms.pose_at(_gun, carry.phase if carry else 0.0, carry.stride if carry else 0.0)
		if target.left != null:
			var w := smoothstep(lf, 1.0, k)
			var now := _hand_now(sk, "L")
			var follow := _follow(sk, "chest")
			var want: Vector3 = follow * GunMounts.to_skel(target.left)
			var want_pole: Vector3 = follow.basis * GunMounts.to_skel(Vector3(-1.0, -1.2, -0.2))
			_solve(sk, "L", now.pos.lerp(want, w), _nlerp(now.pole, want_pole, w), Vector3.ZERO)


## How a bone has moved from its rest place this frame.
func _follow(sk: Skeleton3D, bone: String) -> Transform3D:
	var b: int = _bones[bone]
	return sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse()


## The hand as the animation (and the carry pose) left it: position,
## fingers' direction and the elbow's side.
func _hand_now(sk: Skeleton3D, side: String) -> Dictionary:
	var hand := sk.get_bone_global_pose(_bones["hand." + side])
	var fore := sk.get_bone_global_pose(_bones["forearm." + side])
	var upper := sk.get_bone_global_pose(_bones["upper_arm." + side])
	var mid := (upper.origin + hand.origin) * 0.5
	var pole := fore.origin - mid
	if pole.length() < 0.001:
		pole = Vector3(0, -1, -0.3)
	return {"pos": hand.origin, "dir": hand.basis.y.normalized(), "pole": pole.normalized()}


func _eval(sk: Skeleton3D, key: Dictionary, side: String) -> Dictionary:
	var out := {"pos": Vector3.ZERO, "dir": Vector3.ZERO, "up": Vector3.ZERO, "upw": 0.0, "pole": Vector3.ZERO}
	match key.ref:
		"P":
			var now := _hand_now(sk, side)
			out.pos = now.pos
			out.dir = now.dir
			out.pole = now.pole
		"M":
			var m: Dictionary = GunMounts.MOUNTS[_mount]
			var follow := _follow(sk, m.bone)
			var mx := follow * GunMounts.rest_skel(_mount)
			var at: Vector3 = key.get("at", Vector3.ZERO)
			out.pos = mx.origin + follow.basis * GunMounts.to_skel(at)
			out.dir = follow.basis * GunMounts.to_skel(key.dir) if key.has("dir") else mx.basis.y
			out.up = mx.basis.z
			out.upw = key.get("upw", 1.0 if at == Vector3.ZERO else 0.0)
			out.pole = _pole(sk, key)
		"C":
			var follow := _follow(sk, "chest")
			out.pos = follow * GunMounts.to_skel(key.at)
			out.dir = follow.basis * GunMounts.to_skel(key.dir)
			out.pole = _pole(sk, key)
		"K":
			var follow := _follow(sk, "chest")
			var target := CarryArms.pose_at(_gun, carry.phase if carry else 0.0, carry.stride if carry else 0.0)
			out.pos = follow * GunMounts.to_skel(target.right)
			out.dir = follow.basis * GunMounts.to_skel(target.dir)
			out.pole = (follow.basis * GunMounts.to_skel(ELBOW_OUT)).normalized()
	return out


func _pole(sk: Skeleton3D, key: Dictionary) -> Vector3:
	var p: Vector3 = key.get("pole", ELBOW_OUT)
	return (_follow(sk, "chest").basis * GunMounts.to_skel(p)).normalized()


## Cubic Hermite through the key positions; tangents from the neighbours
## (zero at both ends, softened on the grip so the hand settles on it).
func _hermite(ev: Array, keys: Array, i: int, f: float) -> Vector3:
	var p0: Vector3 = ev[i - 1].pos
	var p1: Vector3 = ev[i].pos
	var dt: float = keys[i].t - keys[i - 1].t
	var m0 := _tangent(ev, keys, i - 1) * dt
	var m1 := _tangent(ev, keys, i) * dt
	var f2 := f * f
	var f3 := f2 * f
	return (2.0 * f3 - 3.0 * f2 + 1.0) * p0 + (f3 - 2.0 * f2 + f) * m0 + (-2.0 * f3 + 3.0 * f2) * p1 + (f3 - f2) * m1


func _tangent(ev: Array, keys: Array, j: int) -> Vector3:
	if j <= 0 or j >= keys.size() - 1:
		return Vector3.ZERO
	var m := ((ev[j + 1].pos as Vector3) - (ev[j - 1].pos as Vector3)) / maxf(keys[j + 1].t - keys[j - 1].t, 0.0001)
	if keys[j].ref == "M" and keys[j].get("at", Vector3.ONE) == Vector3.ZERO:
		m *= 0.25
	return m


static func _nlerp(a: Vector3, b: Vector3, t: float) -> Vector3:
	if a == Vector3.ZERO:
		return b
	if b == Vector3.ZERO:
		return a
	var v := a.lerp(b, t)
	return v.normalized() if v.length() > 0.001 else b
