class_name Humanoid
## Builds the shared character body (hero mesh + rig + animations) for the
## player and human NPCs. NPCs get a recoloured atlas from
## tools/hero/make_atlas.py and optional props such as a hat.

const HERO_SCENE := preload("res://models/hero/hero.glb")
const PSX_TEXTURED := preload("res://shaders/psx_textured.gdshader")
const PSX := preload("res://shaders/psx.gdshader")


## Returns {root, anim, skeleton, carry, holster, arms, reload_arms, flinch, material, hand_r, hand_l, head}.
## `scene` swaps in another body built on the same skeleton and animations
## (e.g. models/gangster/gangster.glb from tools/hero/build_gangster.py).
## `keep_wardrobe`: keep every clothing cut on the body so it can change
## clothes later (you and your character screen). Everyone else keeps only
## what they wear once they're dressed (Wardrobe.trim, end of this frame).
static func build(parent: Node3D, atlas: Texture2D, scene: PackedScene = HERO_SCENE, keep_wardrobe := false) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var hero := scene.instantiate()
	hero.rotation.y = PI  # modelled facing +Z; characters move along -Z
	root.add_child(hero)

	var mat := ShaderMaterial.new()
	mat.shader = PSX_TEXTURED
	mat.set_shader_parameter("albedo_texture", atlas)
	# body + clothing cuts (only the hero's own jacket, jeans and sneakers
	# show until Wardrobe.dress puts something else on)
	var wear := Wardrobe.prepare(hero, mat)

	var anim: AnimationPlayer = hero.find_child("AnimationPlayer", true, false)
	for anim_name in ["idle", "walk", "jog", "run", "walk_armed", "jog_armed", "run_armed", "crouch_idle", "crouch_walk", "fall", "car_sit", "sit", "sit_bar", "fish", "bike", "walk_slow", "drag"] + STRAFE_CLIPS:
		if anim.has_animation(anim_name):
			anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	anim.play("idle")
	# everyone breathes on their own clock
	anim.seek(randf() * anim.current_animation_length, true)

	var sk: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	# Modifiers run in child order: carry the gun, then aim over it, then reload.
	var carry := CarryArms.new()
	carry.influence = 0.0
	sk.add_child(carry)
	# Drawing / holstering a gun takes over the arms from the carry pose.
	var holster := HolsterArms.new()
	holster.influence = 0.0
	holster.carry = carry
	sk.add_child(holster)
	var arms := AimArms.new()
	arms.influence = 0.0
	sk.add_child(arms)
	# Runs after AimArms: the reload choreography wins while it plays.
	var reload_arms := ReloadArms.new()
	reload_arms.influence = 0.0
	sk.add_child(reload_arms)

	# Last: bullet hits jolt the trunk on top of everything else.
	var flinch := HitFlinch.new()
	sk.add_child(flinch)

	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand.R"
	sk.add_child(hand)
	var hand_l := BoneAttachment3D.new()
	hand_l.bone_name = "hand.L"
	sk.add_child(hand_l)
	var head := BoneAttachment3D.new()
	head.bone_name = "head"
	sk.add_child(head)

	var body := {"root": root, "anim": anim, "skeleton": sk, "arms": arms, "carry": carry, "holster": holster, "reload_arms": reload_arms, "flinch": flinch, "material": mat, "hand_r": hand, "hand_l": hand_l, "head": head}
	body.merge(wear)
	if not keep_wardrobe:
		Wardrobe.trim.call_deferred(body)
	return body


## Hit flash on the body and whatever cloth it wears.
static func set_flash(body: Dictionary, c: Color) -> void:
	(body.material as ShaderMaterial).set_shader_parameter("flash", c)
	if body.get("skin_material") != null:
		(body.skin_material as ShaderMaterial).set_shader_parameter("flash", c)
	for slot in body.get("cloth", {}):
		(body.cloth[slot] as ShaderMaterial).set_shader_parameter("flash", c)


## Aiming footwork, one clip per 45 degrees of travel, counter-clockwise from
## straight ahead (tools/hero/build_hero.py). Every locomotion clip lands the
## left foot at time 0, so switching keeps the stride phase.
const STRAFE_CLIPS := ["strafe_f", "strafe_fl", "strafe_l", "strafe_bl", "strafe_b", "strafe_br", "strafe_r", "strafe_fr"]
const LOCO_CLIPS := ["walk", "jog", "run", "walk_armed", "jog_armed", "run_armed", "crouch_walk", "strafe_f", "strafe_fl", "strafe_l", "strafe_bl", "strafe_b", "strafe_br", "strafe_r", "strafe_fr"]


## Direction of travel relative to where the body faces (radians, + = left).
static func travel_angle(facing: Basis, velocity: Vector3) -> float:
	var local := facing.orthonormalized().inverse() * velocity
	return atan2(-local.x, -local.z)


## Picks the strafe clip nearest the direction of travel. `residual` is the
## leftover angle (at most 22.5 deg) to turn the legs by so the clip's steps
## run exactly along the travel line and the feet stay planted.
static func strafe_clip(facing: Basis, velocity: Vector3) -> Dictionary:
	var a := travel_angle(facing, velocity)
	var sector := int(round(a / (PI / 4.0)))
	return {"anim": STRAFE_CLIPS[posmod(sector, 8)], "residual": a - sector * PI / 4.0}


## Cross-fades to a clip; going from one walking clip to another picks up at
## the same point of the stride instead of restarting it (no foot swap).
static func play_loco(anim: AnimationPlayer, clip: String, blend: float) -> void:
	if anim.current_animation == clip:
		return
	var from := anim.current_animation
	var phase := 0.0
	if from in LOCO_CLIPS and clip in LOCO_CLIPS and anim.current_animation_length > 0.0:
		phase = anim.current_animation_position / anim.current_animation_length
	anim.play(clip, blend)
	if phase > 0.0:
		anim.seek(phase * anim.current_animation_length, true)


## Bullet hit: jolt the trunk. `travel` = world direction the shot moves.
static func flinch(body: Dictionary, travel: Vector3, strength := 1.0) -> void:
	var root: Node3D = body.root
	var local := root.global_basis.orthonormalized().inverse() * travel
	# root faces -Z: his forward = -z, his right = +x
	(body.flinch as HitFlinch).hit(Vector3(local.x, 0, -local.z), strength)


## One of the death clips, falling away from the shot.
static func death_clip(body: Dictionary, travel: Vector3) -> String:
	var root: Node3D = body.root
	var local := root.global_basis.orthonormalized().inverse() * travel
	return "die_fwd" if local.z < 0.0 else "die_back"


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
## Moving parts are named for the reload animations: "Slide" (racked back),
## "Mag" (swapped) and "Pump" (pulled back: shotgun pump, rifle bolt); each
## remembers its rest height in meta "base_y". Returns the muzzle marker.
## kind: pistol, shotgun, smg, sniper or medkit (no muzzle use).
static func add_gun(hand: Node3D, kind: String) -> Node3D:
	var gun := Node3D.new()
	gun.name = "Gun"
	hand.add_child(gun)
	var metal := Color(0.12, 0.12, 0.13)
	var wood := Color(0.35, 0.22, 0.11)
	var muzzle := Marker3D.new()
	match kind:
		"shotgun":
			_box(gun, Vector3(0.05, 0.62, 0.06), Vector3(0, 0.28, 0.03), metal)                 # barrel
			_part(_box(gun, Vector3(0.06, 0.22, 0.07), Vector3(0, 0.12, 0.08), Color(0.32, 0.2, 0.1)), "Pump")
			_box(gun, Vector3(0.06, 0.3, 0.09), Vector3(0, -0.1, -0.02), wood)                  # stock
			muzzle.position = Vector3(0, 0.6, 0.03)
		"smg":
			# Machine pistol: boxy receiver over the hand, magazine in the grip
			# sticking out below, folded wire stock along the left side.
			_box(gun, Vector3(0.05, 0.27, 0.07), Vector3(0, 0.1, 0.05), metal)                  # receiver
			_box(gun, Vector3(0.026, 0.06, 0.026), Vector3(0, 0.255, 0.05), Color(0.08, 0.08, 0.09))  # barrel stub
			_part(_box(gun, Vector3(0.022, 0.04, 0.022), Vector3(0, 0.07, 0.095), Color(0.3, 0.3, 0.32)), "Slide")  # cocking knob
			_box(gun, Vector3(0.036, 0.05, 0.1), Vector3(0, 0.01, 0.0), Color(0.16, 0.15, 0.14))   # grip
			_part(_box(gun, Vector3(0.03, 0.04, 0.1), Vector3(0, 0.01, -0.09), Color(0.24, 0.24, 0.26)), "Mag")
			_box(gun, Vector3(0.012, 0.2, 0.012), Vector3(-0.032, -0.02, 0.06), Color(0.2, 0.2, 0.21))  # stock wire
			_box(gun, Vector3(0.012, 0.012, 0.05), Vector3(-0.032, -0.12, 0.045), Color(0.2, 0.2, 0.21))  # butt plate
			muzzle.position = Vector3(0, 0.29, 0.05)
		"sniper":
			# Bolt-action rifle: wooden stock and fore-end, long barrel, scope.
			_box(gun, Vector3(0.055, 0.34, 0.1), Vector3(0, -0.17, 0.0), wood)                  # butt stock
			_box(gun, Vector3(0.05, 0.24, 0.06), Vector3(0, 0.08, 0.06), metal)                 # receiver
			_box(gun, Vector3(0.055, 0.3, 0.055), Vector3(0, 0.34, 0.04), wood)                 # fore-end
			_box(gun, Vector3(0.028, 0.42, 0.028), Vector3(0, 0.56, 0.07), metal)               # barrel
			_box(gun, Vector3(0.034, 0.26, 0.034), Vector3(0, 0.1, 0.13), Color(0.07, 0.07, 0.08))  # scope tube
			_box(gun, Vector3(0.048, 0.04, 0.048), Vector3(0, -0.03, 0.13), Color(0.07, 0.07, 0.08))  # eyepiece
			_box(gun, Vector3(0.05, 0.05, 0.05), Vector3(0, 0.24, 0.13), Color(0.07, 0.07, 0.08))   # objective
			_box(gun, Vector3(0.042, 0.005, 0.042), Vector3(0, 0.266, 0.13), Color(0.35, 0.5, 0.55))  # lens glint
			_part(_box(gun, Vector3(0.06, 0.02, 0.02), Vector3(0.045, 0.0, 0.07), Color(0.3, 0.3, 0.32)), "Pump")  # bolt handle
			muzzle.position = Vector3(0, 0.78, 0.07)
		"medkit":
			# Dented first-aid tin with a red cross on both faces.
			_box(gun, Vector3(0.14, 0.1, 0.05), Vector3(0, 0.05, 0.03), Color(0.78, 0.76, 0.66))
			_box(gun, Vector3(0.075, 0.022, 0.054), Vector3(0, 0.05, 0.03), Color(0.7, 0.12, 0.1))
			_box(gun, Vector3(0.022, 0.075, 0.054), Vector3(0, 0.05, 0.03), Color(0.7, 0.12, 0.1))
			_box(gun, Vector3(0.144, 0.012, 0.054), Vector3(0, 0.098, 0.03), Color(0.5, 0.48, 0.42))  # lid rim
			muzzle.position = Vector3(0, 0.1, 0.03)
		_:
			_part(_box(gun, Vector3(0.04, 0.2, 0.05), Vector3(0, 0.1, 0.04), metal), "Slide")
			_box(gun, Vector3(0.035, 0.05, 0.1), Vector3(0, 0.01, 0.0), Color(0.2, 0.15, 0.1))  # grip
			_part(_box(gun, Vector3(0.03, 0.04, 0.03), Vector3(0, 0.01, -0.06), Color(0.3, 0.3, 0.32)), "Mag")  # base plate
			muzzle.position = Vector3(0, 0.21, 0.04)
			if kind == "pistol":
				# the suppressor (police tools): a matte tube screwed on the
				# muzzle, hidden until fitted (set_suppressor)
				var sup := Node3D.new()
				sup.name = "Suppressor"
				sup.visible = false
				gun.add_child(sup)
				_box(sup, Vector3(0.034, 0.15, 0.034), Vector3(0, 0.285, 0.04), Color(0.07, 0.07, 0.075))
				_box(sup, Vector3(0.038, 0.012, 0.038), Vector3(0, 0.216, 0.04), Color(0.16, 0.16, 0.17))   # thread collar
				_box(sup, Vector3(0.038, 0.01, 0.038), Vector3(0, 0.356, 0.04), Color(0.12, 0.12, 0.13))    # end cap
				muzzle.set_meta("base", muzzle.position)
	gun.add_child(muzzle)
	return muzzle


## Shows or hides the pistol's suppressor on a gun built by add_gun and
## moves its muzzle to the end of it.
static func set_suppressor(gun: Node3D, on: bool) -> void:
	var sup := gun.get_node_or_null("Suppressor") as Node3D
	if sup == null:
		return
	sup.visible = on
	for c in gun.get_children():
		if c is Marker3D and c.has_meta("base"):
			c.position = c.get_meta("base") + (Vector3(0, 0.15, 0) if on else Vector3.ZERO)


static func _part(n: Node3D, part_name: String) -> void:
	n.name = part_name
	n.set_meta("base_y", n.position.y)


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


## A loose rifle round (brass case, dark tip) for the sniper reload.
static func make_round() -> Node3D:
	var n := Node3D.new()
	_box(n, Vector3(0.014, 0.06, 0.014), Vector3(0, 0.0, 0), Color(0.72, 0.56, 0.24))
	_box(n, Vector3(0.01, 0.02, 0.01), Vector3(0, 0.038, 0), Color(0.3, 0.22, 0.15))
	return n
