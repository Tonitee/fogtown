class_name Humanoid
## Builds the shared character body (hero mesh + rig + animations) for the
## player and human NPCs. NPCs get a recoloured atlas from
## tools/hero/make_atlas.py and optional props such as a hat.

const HERO_SCENE := preload("res://models/hero/hero.glb")
const PSX_TEXTURED := preload("res://shaders/psx_textured.gdshader")
const PSX := preload("res://shaders/psx.gdshader")


## Returns {root, anim, skeleton, arms, reload_arms, material, hand_r, hand_l, head}.
static func build(parent: Node3D, atlas: Texture2D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var hero := HERO_SCENE.instantiate()
	hero.rotation.y = PI  # modelled facing +Z; characters move along -Z
	root.add_child(hero)

	var mat := ShaderMaterial.new()
	mat.shader = PSX_TEXTURED
	mat.set_shader_parameter("albedo_texture", atlas)
	for mesh in hero.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = mat

	var anim: AnimationPlayer = hero.find_child("AnimationPlayer", true, false)
	for anim_name in ["idle", "walk", "run", "crouch_idle", "crouch_walk", "fall"]:
		if anim.has_animation(anim_name):
			anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	anim.play("idle")

	var sk: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	var arms := AimArms.new()
	arms.influence = 0.0
	sk.add_child(arms)
	# Runs after AimArms: the reload choreography wins while it plays.
	var reload_arms := ReloadArms.new()
	reload_arms.influence = 0.0
	sk.add_child(reload_arms)

	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand.R"
	sk.add_child(hand)
	var hand_l := BoneAttachment3D.new()
	hand_l.bone_name = "hand.L"
	sk.add_child(hand_l)
	var head := BoneAttachment3D.new()
	head.bone_name = "head"
	sk.add_child(head)

	return {"root": root, "anim": anim, "skeleton": sk, "arms": arms, "reload_arms": reload_arms, "material": mat, "hand_r": hand, "hand_l": hand_l, "head": head}


static func psx_mat(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PSX
	m.set_shader_parameter("albedo", color)
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = psx_mat(color)
	mi.mesh = b
	mi.position = pos
	parent.add_child(mi)
	return mi


## A low-poly gun held in the right hand. The hand bone's +Y runs down the
## fingers, so the barrel follows +Y and the top of the gun is +Z.
## Moving parts are named for the reload animations: pistol "Slide" and
## "Mag", shotgun "Pump". Returns the muzzle marker.
static func add_gun(hand: Node3D, kind: String) -> Node3D:
	var gun := Node3D.new()
	gun.name = "Gun"
	hand.add_child(gun)
	var metal := Color(0.12, 0.12, 0.13)
	var muzzle := Marker3D.new()
	if kind == "shotgun":
		_box(gun, Vector3(0.05, 0.62, 0.06), Vector3(0, 0.28, 0.03), metal)                 # barrel
		_box(gun, Vector3(0.06, 0.22, 0.07), Vector3(0, 0.12, 0.08), Color(0.32, 0.2, 0.1)).name = "Pump"
		_box(gun, Vector3(0.06, 0.3, 0.09), Vector3(0, -0.1, -0.02), Color(0.35, 0.22, 0.11)) # stock
		muzzle.position = Vector3(0, 0.6, 0.03)
	else:
		_box(gun, Vector3(0.04, 0.2, 0.05), Vector3(0, 0.1, 0.04), metal).name = "Slide"
		_box(gun, Vector3(0.035, 0.05, 0.1), Vector3(0, 0.01, 0.0), Color(0.2, 0.15, 0.1))  # grip
		_box(gun, Vector3(0.03, 0.04, 0.03), Vector3(0, 0.01, -0.06), Color(0.3, 0.3, 0.32)).name = "Mag"  # base plate
		muzzle.position = Vector3(0, 0.21, 0.04)
	gun.add_child(muzzle)
	return muzzle


static func add_fedora(head: Node3D, color: Color) -> void:
	var hat := Node3D.new()
	hat.position = Vector3(0, 0.2, 0)
	head.add_child(hat)
	var brim := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.17
	bm.bottom_radius = 0.17
	bm.height = 0.02
	bm.radial_segments = 8
	bm.material = psx_mat(color.darkened(0.2))
	brim.mesh = bm
	hat.add_child(brim)
	var crown := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.085
	cm.bottom_radius = 0.11
	cm.height = 0.13
	cm.radial_segments = 6
	cm.material = psx_mat(color)
	crown.mesh = cm
	crown.position.y = 0.07
	hat.add_child(crown)
	var band := MeshInstance3D.new()
	var bandm := CylinderMesh.new()
	bandm.top_radius = 0.108
	bandm.bottom_radius = 0.112
	bandm.height = 0.03
	bandm.radial_segments = 6
	bandm.material = psx_mat(Color(0.08, 0.07, 0.06))
	band.mesh = bandm
	band.position.y = 0.025
	hat.add_child(band)


## Loose magazine / shell meshes for the reload animations.
static func make_mag() -> Node3D:
	var n := Node3D.new()
	_box(n, Vector3(0.03, 0.04, 0.1), Vector3.ZERO, Color(0.14, 0.14, 0.15))
	_box(n, Vector3(0.032, 0.042, 0.015), Vector3(0, 0, -0.05), Color(0.3, 0.3, 0.32))
	return n


static func make_shell() -> Node3D:
	var n := Node3D.new()
	_box(n, Vector3(0.025, 0.06, 0.025), Vector3(0, 0.01, 0), Color(0.62, 0.1, 0.08))
	_box(n, Vector3(0.027, 0.018, 0.027), Vector3(0, -0.028, 0), Color(0.75, 0.6, 0.25))
	return n
