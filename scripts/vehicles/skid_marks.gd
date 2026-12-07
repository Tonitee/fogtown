class_name SkidMarks
extends Node3D
## Black rubber left on the road by sliding, locked or spinning tyres
## (Antonio, 2026-12-07). Every car feeds its wheels in each physics frame
## (Car._update_marks); each wheel lays a continuous strip whose darkness
## follows how hard the tyre is scrubbing. Strips are cut into chunks of
## CHUNK quads, one mesh each; a finished chunk is never rebuilt, it just
## fades out with its own material after LIFETIME s, and the oldest chunks go
## once there are more than MAX_CHUNKS. All numbers are first guesses.

const WIDTH := 0.2              # tyre print (m)
const STEP := 0.22              # a new quad every this many metres
const CHUNK := 48               # quads per mesh
const MAX_CHUNKS := 60
const LIFETIME := 90.0          # s before a mark starts to fade
const FADE := 30.0
const COLOR := Color(0.035, 0.035, 0.04)
const LIFT := 0.014             # over the surface the car stands on

static var _inst: SkidMarks

## Per (car id, wheel): {"l", "r" (last edge points), "p" (centre), "a" (alpha)}
var _trails := {}
var _chunks: Array = []         # [{mesh, verts, cols, quads, mat, age, done}]
var _open: Dictionary = {}


static func get_for(tree: SceneTree) -> SkidMarks:
	if _inst == null or not is_instance_valid(_inst):
		_inst = SkidMarks.new()
		tree.current_scene.add_child(_inst)
	return _inst


func _ready() -> void:
	top_level = true


## One wheel this frame: where the tyre touches (world), its rolling
## direction, and how strongly it marks (0 = lifts the pen).
func mark(key: String, pos: Vector3, dir: Vector3, strength: float) -> void:
	if strength <= 0.02:
		_trails.erase(key)
		return
	var side := Vector3(-dir.z, 0.0, dir.x).normalized() * (WIDTH * 0.5)
	pos.y += LIFT
	var a := clampf(strength, 0.0, 1.0) * 0.8
	var t: Dictionary = _trails.get(key, {})
	if t.is_empty():
		_trails[key] = {"l": pos - side, "r": pos + side, "p": pos, "a": a}
		return
	if pos.distance_to(t.p) < STEP:
		t.a = maxf(t.a, a)
		return
	if pos.distance_to(t.p) > 3.0:          # teleported or a gap: start afresh
		_trails[key] = {"l": pos - side, "r": pos + side, "p": pos, "a": a}
		return
	_quad(t.l, t.r, pos + side, pos - side, t.a, a)
	t.l = pos - side
	t.r = pos + side
	t.p = pos
	t.a = a


func _quad(l0: Vector3, r0: Vector3, r1: Vector3, l1: Vector3, a0: float, a1: float) -> void:
	if _open.is_empty() or _open.quads >= CHUNK:
		_new_chunk()
	var c0 := Color(COLOR, a0)
	var c1 := Color(COLOR, a1)
	for v in [[l0, c0], [r0, c0], [r1, c1], [l0, c0], [r1, c1], [l1, c1]]:
		_open.verts.append(v[0])
		_open.cols.append(v[1])
	_open.quads += 1
	_rebuild(_open)


func _new_chunk() -> void:
	if not _open.is_empty():
		_open.done = true
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = -1
	mi.material_override = mat
	add_child(mi)
	_open = {"mesh": mi, "verts": PackedVector3Array(), "cols": PackedColorArray(), "quads": 0, "mat": mat, "age": 0.0, "done": false}
	_chunks.append(_open)
	while _chunks.size() > MAX_CHUNKS:
		var old: Dictionary = _chunks.pop_front()
		(old.mesh as Node).queue_free()


func _rebuild(c: Dictionary) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = c.verts
	arr[Mesh.ARRAY_COLOR] = c.cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	(c.mesh as MeshInstance3D).mesh = m


func _process(delta: float) -> void:
	var gone := []
	for c in _chunks:
		if not c.done:
			continue
		c.age += delta
		if c.age > LIFETIME:
			var k: float = 1.0 - (c.age - LIFETIME) / FADE
			if k <= 0.0:
				gone.append(c)
			else:
				(c.mat as StandardMaterial3D).albedo_color = Color(1, 1, 1, k)
	for c in gone:
		_chunks.erase(c)
		(c.mesh as Node).queue_free()
