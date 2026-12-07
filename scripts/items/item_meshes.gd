class_name ItemMeshes
## Small hand-held items built in code from textured boxes and cylinders:
## a slice of toast, the deli's paper coffee cup and a bundle of cash.
## Texture regions live in models/items/items_atlas.png, painted by
## tools/items/make_items.py. Each item's origin is where a hand holds it.

const ATLAS := preload("res://models/items/items_atlas.png")
const PSX_TEXTURED := preload("res://shaders/psx_textured.gdshader")
const SIZE := 64.0

## Pixel rects in the atlas: [x, y, w, h]
const RECTS := {
	"toast": [0, 0, 16, 16], "crust": [16, 0, 16, 8], "paper": [32, 0, 16, 16],
	"cup": [0, 16, 32, 16], "lid": [32, 16, 16, 16], "sleeve": [0, 32, 32, 8],
	"coffee": [32, 32, 8, 8], "note": [0, 40, 32, 16], "edge": [32, 40, 16, 8],
	"band": [48, 40, 8, 8], "match": [32, 48, 16, 8], "keytag": [48, 48, 16, 8], "slip": [0, 56, 32, 8],
}

## Clues street gangsters drop (Leads): the name each is read out as.
const CLUES := ["a matchbook", "a key tag", "a delivery slip"]

static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = PSX_TEXTURED
		_mat.set_shader_parameter("albedo_texture", ATLAS)
	return _mat


static func _uv(rect: String) -> Rect2:
	var r: Array = RECTS[rect]
	return Rect2((r[0] + 0.5) / SIZE, (r[1] + 0.5) / SIZE, (r[2] - 1.0) / SIZE, (r[3] - 1.0) / SIZE)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2) -> void:
	# a b c d counter-clockwise seen from outside; uv: a=bottom-left .. d=top-left
	var n := (b - a).cross(d - a).normalized()
	var uvs := [Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position]
	var pts := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n)
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])


## Box centred at `c`. faces: {"top", "bottom", "side", "front"} -> atlas
## rect names ("front" = both the +Z and -Z faces; defaults to "side").
static func _box(st: SurfaceTool, size: Vector3, c: Vector3, faces: Dictionary) -> void:
	var h := size * 0.5
	var top := _uv(faces.get("top", faces.side))
	var bottom := _uv(faces.get("bottom", faces.get("top", faces.side)))
	var side := _uv(faces.side)
	var front := _uv(faces.get("front", faces.side))
	var p := func(x: float, y: float, z: float) -> Vector3: return c + Vector3(x * h.x, y * h.y, z * h.z)
	_quad(st, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), top)
	_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), bottom)
	_quad(st, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), front)
	_quad(st, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), front)
	_quad(st, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), side)
	_quad(st, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), side)


## Tapered cylinder standing on y = y0. The side texture wraps once around.
static func _cyl(st: SurfaceTool, r0: float, r1: float, y0: float, y1: float, sides: int,
		side_rect: String, top_rect := "", bottom_rect := "") -> void:
	var uv := _uv(side_rect)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var u0 := uv.position.x + uv.size.x * i / sides
		var u1 := uv.position.x + uv.size.x * (i + 1) / sides
		_quad(st, Vector3(sin(a0) * r0, y0, cos(a0) * r0), Vector3(sin(a1) * r0, y0, cos(a1) * r0),
				Vector3(sin(a1) * r1, y1, cos(a1) * r1), Vector3(sin(a0) * r1, y1, cos(a0) * r1),
				Rect2(Vector2(u0, uv.position.y), Vector2(u1 - u0, uv.size.y)))
	for cap in [[top_rect, y1, r1, 1.0], [bottom_rect, y0, r0, -1.0]]:
		if cap[0] == "":
			continue
		var cuv := _uv(cap[0])
		var mid := cuv.get_center()
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var pts := [Vector3(0, cap[1], 0), Vector3(sin(a0) * cap[2], cap[1], cos(a0) * cap[2]),
					Vector3(sin(a1) * cap[2], cap[1], cos(a1) * cap[2])]
			var uvs := [mid, mid + Vector2(sin(a0), -cos(a0)) * cuv.size * 0.5,
					mid + Vector2(sin(a1), -cos(a1)) * cuv.size * 0.5]
			var order := [0, 1, 2] if cap[3] > 0.0 else [0, 2, 1]
			for k in order:
				st.set_normal(Vector3(0, cap[3], 0))
				st.set_uv(uvs[k])
				st.add_vertex(pts[k])


static func _finish(st: SurfaceTool, name: String) -> Node3D:
	var root := Node3D.new()
	root.name = name
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = st.commit()
	mi.material_override = material()
	root.add_child(mi)
	return root


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## A thick slice of buttered toast, about 11 x 11 cm, standing up from the
## hand (origin at the bottom crust edge, face toward +Z).
static func toast() -> Node3D:
	var st := _begin()
	# square slice with toasted faces, plus a narrower crown so it reads as bread
	_box(st, Vector3(0.11, 0.09, 0.02), Vector3(0, 0.045, 0), {"side": "crust", "front": "toast"})
	_box(st, Vector3(0.085, 0.022, 0.019), Vector3(0, 0.101, 0), {"side": "crust"})
	return _finish(st, "Toast")


## A pastel: a fried half-moon pastry, about 14 x 8 cm, standing up from the
## hand like the toast (origin at the straight edge).
static func pastel() -> Node3D:
	var st := _begin()
	_box(st, Vector3(0.14, 0.05, 0.03), Vector3(0, 0.025, 0), {"side": "crust", "front": "crust"})
	_box(st, Vector3(0.10, 0.025, 0.026), Vector3(0, 0.062, 0), {"side": "crust"})
	_box(st, Vector3(0.05, 0.012, 0.022), Vector3(0, 0.08, 0), {"side": "crust"})
	return _finish(st, "Pastel")


## Paper coffee cup with a sleeve and a lid, 12 cm tall; origin at its base.
static func coffee() -> Node3D:
	var st := _begin()
	_cyl(st, 0.033, 0.042, 0.0, 0.11, 8, "cup", "", "lid")
	_cyl(st, 0.0375, 0.0415, 0.035, 0.075, 8, "sleeve")
	_cyl(st, 0.045, 0.044, 0.11, 0.122, 8, "lid", "lid")
	return _finish(st, "Coffee")


## A folded wad of notes with a paper band: 13 x 6 x 2.5 cm.
static func cash() -> Node3D:
	var st := _begin()
	_box(st, Vector3(0.13, 0.025, 0.06), Vector3(0, 0.0125, 0), {"side": "edge", "top": "note"})
	_box(st, Vector3(0.025, 0.027, 0.062), Vector3(0, 0.0125, 0), {"side": "band"})
	# one loose note curling off the top
	_box(st, Vector3(0.12, 0.003, 0.055), Vector3(0.01, 0.028, 0.004), {"side": "edge", "top": "note"})
	return _finish(st, "Cash")


## Square of wax paper the toast sits on at the counter.
static func paper() -> Node3D:
	var st := _begin()
	_box(st, Vector3(0.16, 0.003, 0.16), Vector3.ZERO, {"side": "paper", "top": "paper"})
	return _finish(st, "Paper")


## A one-gallon gas can: red moulded plastic, a carry handle along the top,
## a yellow flexible spout at the front and a vent cap at the back. About
## 26 x 13 x 24 cm. Origin at the middle of the handle grip (where the hand
## closes), so it hangs below the hand. Flat PS1 colours, no texture.
## `full` only changes the sound and name in game; it looks the same.
static func gas_can(_full := true) -> Node3D:
	var root := Node3D.new()
	root.name = "GasCan"
	var red := _flat(Color(0.62, 0.1, 0.07))
	var dark := _flat(Color(0.4, 0.06, 0.05))
	var yellow := _flat(Color(0.78, 0.62, 0.12))
	var black := _flat(Color(0.1, 0.1, 0.1))
	_flat_box(root, Vector3(0.13, 0.22, 0.26), Vector3(0, -0.165, 0), red)          # body
	_flat_box(root, Vector3(0.135, 0.02, 0.265), Vector3(0, -0.2, 0), dark)          # moulded rib
	_flat_box(root, Vector3(0.11, 0.025, 0.24), Vector3(0, -0.04, 0), red)           # shoulder
	_flat_box(root, Vector3(0.03, 0.03, 0.16), Vector3(0, 0.0, 0), red)              # handle grip
	for z in [-0.07, 0.07]:
		_flat_box(root, Vector3(0.03, 0.04, 0.03), Vector3(0, -0.02, z), red)       # handle posts
	_flat_box(root, Vector3(0.045, 0.03, 0.045), Vector3(0, -0.035, 0.115), black)   # spout collar
	var spout := _flat_box(root, Vector3(0.026, 0.026, 0.14), Vector3(0, 0.0, 0.16), yellow)
	spout.rotation.x = -0.7                                                           # angled up and out
	_flat_box(root, Vector3(0.03, 0.02, 0.03), Vector3(0, -0.03, -0.11), yellow)     # vent cap
	return root


static var _flat_mats := {}


static func _flat(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if not _flat_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/psx.gdshader")
		m.set_shader_parameter("albedo", col)
		_flat_mats[key] = m
	return _flat_mats[key]


static func _flat_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


## A clue lying on the ground: a matchbook, a key tag or a folded delivery
## slip, life size (5 to 9 cm), shown bigger like the cash so it reads.
static func clue(which: String) -> Node3D:
	var st := _begin()
	match which:
		"a matchbook":
			_box(st, Vector3(0.05, 0.008, 0.038), Vector3(0, 0.004, 0), {"side": "match", "top": "match"})
		"a key tag":
			_box(st, Vector3(0.06, 0.004, 0.028), Vector3(0, 0.002, 0), {"side": "keytag", "top": "keytag"})
		_:
			_box(st, Vector3(0.09, 0.004, 0.05), Vector3(0, 0.002, 0), {"side": "slip", "top": "slip"})
	var n := _finish(st, "Clue")
	n.scale = Vector3.ONE * 2.2
	n.position.y = 0.08
	return n
