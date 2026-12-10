class_name ShaderWarmup
extends Node
## Compiles the game's shaders behind the loading screen instead of mid-game.
##
## The Compatibility renderer builds a shader program the first time a
## material is drawn in a new situation (lit by a lamp or not, a car's spot
## light, skinned or not, sun shadows on or off). In the browser on Windows
## each compile goes WebGL -> Direct3D and blocks the frame: walking round the
## city in Chrome hitched 0.4-2.5 s at every new street, up to 48 s with a
## cold cache (measured 2026-12-10, FrameProbe walk). The world only uses ~17
## shaders, so this puts one piece of every material kind found in the world
## (plus a dressed person, for the skinned versions) in front of the camera,
## lights them every way the city does for a few frames under a black
## "LOADING" screen, then takes them away. The browser keeps the compiled
## programs between visits, so later starts are quicker.

const FRAMES_PER_SETUP := 2

signal done

## True from the start of the game until the shaders are built (FrameProbe waits).
static var running := false
## How long the last warm-up took, ms, and how many material kinds (FrameProbe).
static var last_ms := 0
static var last_kinds := 0

var _overlay: CanvasLayer
var _stage: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	running = true
	_overlay = CanvasLayer.new()
	_overlay.layer = 190
	add_child(_overlay)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(black)
	var label := Label.new()
	label.text = "LOADING"
	label.set_anchors_preset(Control.PRESET_CENTER)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay.add_child(label)
	get_tree().paused = true
	_run.call_deferred()


func _run() -> void:
	# let StaticBatch and the hideouts' guards land first: their materials count too
	for i in 3:
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_finish(t0, 0)
		return
	_stage = Node3D.new()
	_stage.name = "ShaderWarmup"
	get_tree().current_scene.add_child(_stage)
	_stage.global_transform = cam.global_transform.translated_local(Vector3(0, 0, -3.0))
	var reps := _representatives(false)
	var skinned := _representatives(true)
	var i := 0
	for src in reps:
		var mi := _copy(src)
		mi.position = Vector3((i % 8 - 3.5) * 0.25, (i / 8 % 6 - 2.5) * 0.2, -float(i / 48) * 0.1)
		mi.scale = Vector3.ONE * _fit_scale(src.mesh)
		_stage.add_child(mi)
		i += 1
	# skinned versions (people, the dog): every kind found on a body, worn by
	# one person here (same rig: the skins bind to its bones)
	var holder := Node3D.new()
	holder.position = Vector3(0, -0.9, -0.5)
	_stage.add_child(holder)
	var body := Humanoid.build(holder, Wardrobe.ATLASES.hero)
	Wardrobe.dress(body, {}, true)
	if body.has("hand_r"):
		Humanoid.add_gun(body.hand_r, "pistol")
	var sk: Skeleton3D = body.skeleton
	for src in skinned:
		var mi := _copy(src)
		mi.skin = src.skin
		sk.add_child(mi)
		mi.skeleton = mi.get_path_to(sk)
	# particles (instanced drawing) and 3D text have shaders of their own
	for cls in ["CPUParticles3D", "Label3D", "Sprite3D"]:
		var found := get_tree().current_scene.find_children("*", cls, true, false)
		if not found.is_empty():
			var d: Node3D = (found[0] as Node).duplicate(0)
			d.position = Vector3(0, 0.3, 0)
			_stage.add_child(d)
	var omni := OmniLight3D.new()
	omni.omni_range = 6.0
	omni.position = Vector3(0, 0.5, 1.0)
	_stage.add_child(omni)
	var spot := SpotLight3D.new()
	spot.spot_range = 8.0
	spot.position = Vector3(0, 0, 2.0)
	_stage.add_child(spot)
	var sun := _sun()
	var sun_shadow := sun.shadow_enabled if sun else false
	for setup in [[false, false], [true, false], [false, true], [true, true]]:
		omni.visible = setup[0]
		spot.visible = setup[1]
		for shadow in ([false, true] if sun else [false]):
			if sun:
				sun.shadow_enabled = shadow
			for f in FRAMES_PER_SETUP:
				await RenderingServer.frame_post_draw
	if sun:
		sun.shadow_enabled = sun_shadow
	_finish(t0, reps.size() + skinned.size())


func _finish(t0: int, n: int) -> void:
	if _stage:
		_stage.queue_free()
	last_ms = Time.get_ticks_msec() - t0
	last_kinds = n
	print("ShaderWarmup: %d material kinds + skinned, %d ms" % [n, Time.get_ticks_msec() - t0])
	get_tree().paused = false
	running = false
	done.emit()
	queue_free()


## One mesh for every kind of material in the world: same shader, same
## settings (texture or not, transparency, culling...) compile the same.
func _copy(src: MeshInstance3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	mi.material_override = src.material_override
	for s in src.get_surface_override_material_count():
		mi.set_surface_override_material(s, src.get_surface_override_material(s))
	mi.cast_shadow = src.cast_shadow
	mi.transparency = src.transparency
	return mi


func _representatives(skinned: bool) -> Array[MeshInstance3D]:
	var seen := {}
	var out: Array[MeshInstance3D] = []
	for n in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or (mi.get_parent() is Skeleton3D) != skinned:
			continue
		var key := ""
		if mi.material_override:
			key = _key(mi.material_override)
		else:
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s)
				key += (_key(m) if m else "none") + ";"
		key += "|tr" if mi.transparency > 0.0 else ""
		if not seen.has(key):
			seen[key] = true
			out.append(mi)
	return out


func _key(m: Material) -> String:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "sh:%d" % (sh.get_instance_id() if sh else 0)
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return "std:%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [b.shading_mode, b.transparency, b.cull_mode,
			b.texture_filter, int(b.albedo_texture != null), int(b.vertex_color_use_as_albedo), b.blend_mode,
			b.billboard_mode, int(b.emission_enabled), int(b.no_depth_test), b.depth_draw_mode,
			int(b.fixed_size), int(b.disable_receive_shadows)]
	return m.get_class()


func _fit_scale(mesh: Mesh) -> float:
	var s := mesh.get_aabb().get_longest_axis_size()
	return 0.2 / s if s > 0.2 else 1.0


func _sun() -> DirectionalLight3D:
	for n in get_tree().current_scene.find_children("*", "DirectionalLight3D", true, false):
		if (n as DirectionalLight3D).visible:
			return n
	return null
