class_name StaticBatch
## Merges the city's fixed scenery into a few big meshes, once, right after
## the world is built (main.gd).
##
## Every MeshInstance3D is its own draw call, and in the browser (WebGL2)
## draw calls are what the frame time goes on: the city had ~5,000 meshes and
## ~630 draw calls a frame outdoors. Props that never move, hide or change
## material (walls, trees, benches, kerbs, pavements, lamp posts...) are
## gathered per square CELL of the city and per look into one mesh, so a
## whole block's worth of trees is drawn in one call.
##
## Props of one kit that only differ by colour (each tree's own green, each
## house's brick), and ground slabs that only differ by how their texture is
## laid, share one merged mesh: those values ride on the vertices (CUSTOM0,
## CUSTOM1, see _pack) and the shader's `batched` switch reads them from
## there (psx_env, psx, psx_textured, psx_ground).
##
## What is left alone:
## - anything under a node whose script is not in BUILDERS (cars, people,
##   hideouts, doors, pickups, shops with menus...): those scripts may move,
##   hide or recolour their meshes later;
## - meshes with a script, in a group, skinned, hidden, see-through,
##   mirrored or squashed, or whose material reads its own transform or is
##   changed later (lamp halos, water, rust, car lamps, hit flashes).
## A new builder script whose meshes all stay put can join BUILDERS; a mesh
## under a builder that must stay its own node goes in the "no_batch" group.

## Side of the square merge cells, m. Small enough that culling still drops
## the blocks behind you, big enough to cut draw calls by a lot.
const CELL := 24.0

## Scripts that only build fixed scenery under themselves.
const BUILDERS := [
	"res://scripts/main.gd",
	"res://scripts/world/east_district.gd",
	"res://scripts/world/harbor_district.gd",
	"res://scripts/world/race_circuit.gd",
	"res://scripts/world/gas_station.gd",
	"res://scripts/world/supercar_store.gd",
]

const ENV := "res://shaders/psx_env.gdshader"
const FLAT := "res://shaders/psx.gdshader"
const TEXTURED := "res://shaders/psx_textured.gdshader"
const GROUND := "res://shaders/psx_ground.gdshader"
## Shaders whose materials merge as they are (only world/view positions used).
const AS_IS := ["res://shaders/psx_landmark.gdshader"]
## Per-prop uniforms each shader can take from the vertices instead (packed
## by _pack into CUSTOM0 and CUSTOM1).
const PER_PROP := {ENV: ["tint", "paint"], FLAT: ["albedo"], TEXTURED: ["tint"],
	GROUND: ["tile_size", "offset", "tint", "swap_axes"]}

## Switched off by tests that compare the city with and without merging.
static var enabled := true
## Last run's numbers (meshes merged -> chunks made), for tests and probes.
static var merged := 0
static var chunks := 0
static var _shared := {}


## Merges what can be merged under `root`. The merged meshes go in one
## "StaticBatch" node under it; the originals are freed.
static func run(root: Node3D) -> void:
	merged = 0
	chunks = 0
	if not enabled:
		return
	Footsteps.build_now(root)     # it reads the ground slabs: before they merge
	var groups := {}
	_walk(root, root, groups)
	var out := Node3D.new()
	out.name = "StaticBatch"
	root.add_child(out)
	var done := {}
	var cache := {}
	for key in groups:
		var g: Dictionary = groups[key]
		if g.parts.size() < 2:
			continue
		_build(out, g, cache)
		chunks += 1
		for mi in g.members:
			done[mi] = true
	# a mesh with only some surfaces merged would lose the rest: those are
	# rebuilt on their own (rare: kit meshes are one surface each)
	for key in groups:
		var g: Dictionary = groups[key]
		if g.parts.size() < 2 and done.has(g.members[0]):
			_build(out, g, cache)
	for mi in done:
		merged += 1
		if mi.get_child_count() > 0:
			mi.mesh = null          # its children (colliders, smaller props) stay put
		else:
			mi.get_parent().remove_child(mi)
			mi.queue_free()


static func _walk(node: Node, root: Node, groups: Dictionary) -> void:
	if node != root:
		var s: Script = node.get_script()
		if s and not (s.resource_path in BUILDERS):
			return
		if node is PhysicsBody3D and (not node is StaticBody3D or node is AnimatableBody3D):
			return
		if node is Skeleton3D or node is BoneAttachment3D or node.is_in_group("no_batch"):
			return
		if node is Node3D and not (node as Node3D).visible:
			return
		if node is MeshInstance3D:
			_consider(node, groups)
	for c in node.get_children():
		_walk(c, root, groups)


static func _consider(mi: MeshInstance3D, groups: Dictionary) -> void:
	if mi.get_script() or mi.get_class() != "MeshInstance3D":
		return
	for g in mi.get_groups():
		if not String(g).begins_with("_"):
			return
	var mesh := mi.mesh
	if mesh == null or mi.skin != null or mi.material_overlay != null:
		return
	if mi.transparency > 0.0 or mi.visibility_range_begin > 0.0:
		return
	var xf := mi.global_transform
	var sc := xf.basis.get_scale()
	# mirrored or squashed: normals would need more than a rotation
	if xf.basis.determinant() <= 0.0 or absf(sc.x - sc.y) > 0.001 * sc.x or absf(sc.x - sc.z) > 0.001 * sc.x:
		return
	if mesh is ArrayMesh:
		if (mesh as ArrayMesh).get_blend_shape_count() > 0:
			return
	elif not mesh is PrimitiveMesh:
		return
	var looks := []
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var look := _look(mi.get_active_material(s))
		if look.is_empty():
			return
		looks.append(look)
	var centre := xf * mesh.get_aabb().get_center()
	var cell := Vector2i(floori(centre.x / CELL), floori(centre.z / CELL))
	var vis_end := snappedf(mi.visibility_range_end, 0.5)
	for s in mesh.get_surface_count():
		var look: Dictionary = looks[s]
		var key := [cell, mi.layers, mi.cast_shadow, vis_end, look.key]
		if not groups.has(key):
			groups[key] = {"cell": cell, "mat": look.mat, "colours": look.colours.size() > 0,
				"vis_end": vis_end, "margin": mi.visibility_range_end_margin,
				"layers": mi.layers, "shadow": mi.cast_shadow, "members": [], "parts": []}
		var g: Dictionary = groups[key]
		g.parts.append([mesh, s, xf, look.colours])
		if not g.members.has(mi):
			g.members.append(mi)


## How a surface is drawn, as {key, mat (for the merged mesh), colours (the
## per-prop colours that go on its vertices)}; empty = must stay its own mesh.
static func _look(mat: Material) -> Dictionary:
	if mat is StandardMaterial3D:
		var bm := mat as StandardMaterial3D
		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or bm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return {}
		return {"key": mat.get_instance_id(), "mat": mat, "colours": []}
	if not mat is ShaderMaterial or (mat as ShaderMaterial).shader == null:
		return {}
	var sm := mat as ShaderMaterial
	var path := sm.shader.resource_path
	if path in AS_IS:
		return {"key": mat.get_instance_id(), "mat": mat, "colours": []}
	if not PER_PROP.has(path):
		return {}
	# changed later on purpose (rusty barn finds, car lamps, hit flashes)
	for p in ["rust", "head_lamps", "tail_lamps", "reverse_lamps"]:
		var v = sm.get_shader_parameter(p)
		if v != null and float(v) != 0.0:
			return {}
	var flash = sm.get_shader_parameter("flash")
	if flash is Vector4 and flash.w != 0.0:
		return {}
	# everything but the colours decides which merged mesh it joins
	var parts := [path]
	var cols := _pack(path, sm)
	for u in sm.shader.get_shader_uniform_list():
		var n: String = u.name
		var v = sm.get_shader_parameter(n)
		if n in PER_PROP[path]:
			continue
		elif v is Object:
			parts.append([n, v.get_instance_id() if v else 0])
		else:
			parts.append([n, v])
	var key := str(parts)
	if not _shared.has(key):
		var m := sm.duplicate() as ShaderMaterial
		m.set_shader_parameter("batched", true)
		_shared[key] = m
	return {"key": key, "mat": _shared[key], "colours": cols}


## The per-prop values of a material as one or two Colors, in the layout the
## shader reads from CUSTOM0 / CUSTOM1 when `batched` is on.
static func _pack(path: String, sm: ShaderMaterial) -> Array:
	if path == GROUND:
		var tile = _param(sm, "tile_size", Vector2(4, 4))
		var off = _param(sm, "offset", Vector2.ZERO)
		var tint := _rgb(_param(sm, "tint", Vector3.ONE))
		var swap := 1.0 if _param(sm, "swap_axes", false) else 0.0
		return [Color(tile.x, tile.y, off.x, off.y), Color(tint.r, tint.g, tint.b, swap)]
	var out := []
	for n in PER_PROP[path]:
		out.append(_rgb(_param(sm, n, Vector3.ONE)))
	return out


## A shader parameter, or the shader's default when the material never set it.
static func _param(sm: ShaderMaterial, n: String, fallback: Variant) -> Variant:
	var v = sm.get_shader_parameter(n)
	if v == null:
		v = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), n)
	return v if v != null else fallback


static func _rgb(v: Variant) -> Color:
	if v is Vector3:
		return Color(v.x, v.y, v.z)
	return v if v is Color else Color.WHITE


## A kit mesh surface's vertices, normals, UVs and indices, read once per run
## (the same bench or tree is in hundreds of places).
static func _source(mesh: Mesh, s: int, cache: Dictionary) -> Array:
	var key := [mesh.get_instance_id(), s]
	if cache.has(key):
		return cache[key]
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	if n.size() != v.size():
		n.resize(v.size())
		n.fill(Vector3.UP)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	if uv.size() != v.size():
		uv.resize(v.size())
		uv.fill(Vector2.ZERO)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size():
			idx[i] = i
	var src := [v, n, uv, idx]
	cache[key] = src
	return src


## One merged mesh from a group's parts. The arrays are joined directly:
## positions and normals are moved in bulk (Transform3D * array runs in the
## engine), only the indices are offset one by one. SurfaceTool.append_from
## took ~6x longer (~2 s of every start in the browser, measured 2026-12-10).
static func _build(out: Node3D, g: Dictionary, cache := {}) -> void:
	# the chunk's origin sits mid-cell: visibility ranges count from it
	var origin := Vector3((g.cell.x + 0.5) * CELL, 0.0, (g.cell.y + 0.5) * CELL)
	var to_local := Transform3D(Basis(), -origin)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var cols := PackedColorArray()
	var paints := PackedColorArray()
	for p in g.parts:
		var src := _source(p[0], p[1], cache)
		var xf: Transform3D = to_local * p[2]
		var base := verts.size()
		verts.append_array(xf * (src[0] as PackedVector3Array))
		# props are never mirrored or squashed (_consider), so the basis turns the
		# normals right; like SurfaceTool did, they keep the prop's uniform scale
		# as their length (the merged city looks exactly as before)
		normals.append_array(Transform3D(xf.basis, Vector3.ZERO) * (src[1] as PackedVector3Array))
		uvs.append_array(src[2])
		var from: PackedInt32Array = src[3]
		var at := index.size()
		index.resize(at + from.size())
		for i in from.size():
			index[at + i] = from[i] + base
		if g.colours:
			var n: int = (src[0] as PackedVector3Array).size()
			var c: Array = p[3]
			var run := PackedColorArray()
			run.resize(n)
			run.fill(c[0])
			cols.append_array(run)
			if c.size() > 1:
				run.fill(c[1])
				paints.append_array(run)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var flags := 0
	if g.colours:
		if cols.size() != verts.size():
			push_error("StaticBatch: vertex count mismatch, colours dropped")
		else:
			# full floats, so the colours come out exactly as the uniforms were
			arrays[Mesh.ARRAY_CUSTOM0] = cols.to_byte_array().to_float32_array()
			flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
			if paints.size() == cols.size():
				arrays[Mesh.ARRAY_CUSTOM1] = paints.to_byte_array().to_float32_array()
				flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.surface_set_material(0, g.mat)
	var mi := MeshInstance3D.new()
	mi.name = "Chunk"
	mi.mesh = mesh
	mi.position = origin
	mi.layers = g.layers
	mi.cast_shadow = g.shadow
	if g.vis_end > 0.0:
		# a prop at the far corner of the cell must not vanish sooner than before
		mi.visibility_range_end = g.vis_end + CELL * 0.71
		mi.visibility_range_end_margin = g.margin
	out.add_child(mi)
