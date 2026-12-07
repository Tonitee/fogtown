class_name GunMounts
## Where the guns you carry sit on the body while they're not in your hand
## (Antonio 2026-12-07): the handgun rides in a belt holster on the right
## hip, muzzle down; the two long guns are slung across the back in an X,
## each on its own strap that crosses the chest the other way.
##   back_a: grip behind the right shoulder, muzzle down towards the left
##           hip. Drawn by reaching up over the right shoulder.
##   back_b: grip at the small of the back on the right, muzzle up behind
##           the left shoulder. Drawn by reaching back to the right hip and
##           swinging it round under the arm.
## Like RDR2 / Uncharted / Tarkov: sidearm on the hip, long arms on slings.
##
## Points are in character space at rest (x right, y up from the feet,
## z forward). "barrel" is where the muzzle points, "top" where the top of
## the gun (sights, scope) faces; the hand grips the gun at its origin.
## Every number here is a first guess for Antonio's review.

const MOUNTS := {
	"hip": {"bone": "hips", "at": Vector3(0.215, 0.95, -0.025), "barrel": Vector3(0.0, -1.0, -0.12), "top": Vector3(0.0, 0.12, 1.0)},
	"back_a": {"bone": "chest", "at": Vector3(0.12, 1.33, -0.195), "barrel": Vector3(-0.45, -0.89, 0.0), "top": Vector3(-0.89, 0.45, 0.0)},
	"back_b": {"bone": "chest", "at": Vector3(0.15, 0.99, -0.245), "barrel": Vector3(-0.45, 0.89, 0.0), "top": Vector3(0.89, 0.45, 0.0)},
}

## Which mount each loadout slot uses (Weapons.SLOT_*).
const SLOT_MOUNT := {0: "hip", 1: "back_a", 2: "back_b"}

## The slings, as strap paths in character space: front diagonal, over
## the shoulder, down the back to where the gun rides.
const STRAPS := {
	"back_a": [Vector3(-0.17, 0.93, 0.155), Vector3(-0.02, 1.16, 0.178), Vector3(0.1, 1.36, 0.16),
		Vector3(0.13, 1.47, 0.07), Vector3(0.13, 1.47, -0.06), Vector3(0.12, 1.4, -0.16)],
	"back_b": [Vector3(0.17, 0.93, 0.155), Vector3(0.02, 1.16, 0.178), Vector3(-0.1, 1.36, 0.16),
		Vector3(-0.13, 1.47, 0.07), Vector3(-0.13, 1.47, -0.06), Vector3(-0.12, 1.4, -0.17)],
}
const STRAP_COLOR := Color(0.13, 0.11, 0.09)
const LEATHER := Color(0.09, 0.07, 0.06)


## Character space -> skeleton space (the rig faces +Z with his left on +X).
static func to_skel(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


## The mount's transform in skeleton space with the body at rest.
static func rest_skel(mount: String) -> Transform3D:
	var m: Dictionary = MOUNTS[mount]
	var y := to_skel(m.barrel).normalized()
	var z := to_skel(m.top)
	z = (z - y * z.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), to_skel(m.at))


## Builds the holster, the slings and a stowed copy of every gun that can
## ride on each mount. Returns {mount: {"node", "guns": {id: Node3D}, "gear": [Node3D]}}.
static func build(body: Dictionary) -> Dictionary:
	var sk: Skeleton3D = body.skeleton
	var bones := {}
	var out := {}
	for mount in MOUNTS:
		var m: Dictionary = MOUNTS[mount]
		var bone_name: String = m.bone
		if not bones.has(bone_name):
			var att := BoneAttachment3D.new()
			att.bone_name = bone_name
			sk.add_child(att)
			bones[bone_name] = att
		var bone := sk.find_bone(bone_name)
		var rest := sk.get_bone_global_rest(bone)
		var node := Node3D.new()
		node.name = "Mount_" + mount
		(bones[bone_name] as Node3D).add_child(node)
		node.transform = rest.affine_inverse() * rest_skel(mount)
		var guns := {}
		var ids: Array = ["pistol"] if mount == "hip" else ["shotgun", "smg", "sniper"]
		for id in ids:
			var muzzle := Humanoid.add_gun(node, id)
			var gun := muzzle.get_parent() as Node3D
			gun.name = "Stowed_" + id
			gun.visible = false
			guns[id] = gun
		var gear: Array[Node3D] = []
		if mount == "hip":
			gear.append(_holster(node))
		else:
			var strap := Node3D.new()
			strap.name = "Sling_" + mount
			(bones[bone_name] as Node3D).add_child(strap)
			strap.transform = rest.affine_inverse()
			_strap(strap, STRAPS[mount])
			gear.append(strap)
		for g in gear:
			g.visible = false
		out[mount] = {"node": node, "guns": guns, "gear": gear}
	return out


## Open-top belt holster round the slide, muzzle down (mount space: the
## barrel runs +Y, the top of the slide faces +Z, the grip sticks out above).
static func _holster(mount: Node3D) -> Node3D:
	var h := Node3D.new()
	h.name = "Holster"
	mount.add_child(h)
	Humanoid._box(h, Vector3(0.056, 0.17, 0.078), Vector3(0, 0.125, 0.038), LEATHER)       # body
	Humanoid._box(h, Vector3(0.06, 0.022, 0.082), Vector3(0, 0.05, 0.038), Color(0.12, 0.1, 0.08))  # mouth welt
	Humanoid._box(h, Vector3(0.05, 0.03, 0.07), Vector3(0, 0.215, 0.036), LEATHER)         # toe
	# belt loop: flat paddle against the hip, holding it a finger off the jacket
	Humanoid._box(h, Vector3(0.014, 0.07, 0.05), Vector3(0.034, 0.075, 0.03), Color(0.07, 0.06, 0.05))
	return h


## A flat strap along a path of points (character space, at rest),
## its broad face turned away from the spine.
static func _strap(parent: Node3D, pts: Array) -> void:
	for i in range(pts.size() - 1):
		var a := to_skel(pts[i])
		var b := to_skel(pts[i + 1])
		var mid := (a + b) * 0.5
		var y := (b - a).normalized()
		var out := mid - Vector3(0, mid.y, 0)
		out = (out - y * out.dot(y))
		if out.length() < 0.001:
			out = Vector3.UP
		var z := out.normalized()
		var mi := Humanoid._box(parent, Vector3(0.038, (b - a).length() + 0.012, 0.012), mid, STRAP_COLOR)
		mi.basis = Basis(y.cross(z), y, z)
		# a buckle half way down the front
		if i == 0:
			var buckle := Humanoid._box(parent, Vector3(0.046, 0.026, 0.016), b.lerp(a, 0.25), Color(0.4, 0.38, 0.34))
			buckle.basis = mi.basis
