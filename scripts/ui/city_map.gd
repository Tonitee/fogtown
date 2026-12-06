class_name CityMap
## The city map, shared by the HUD minimap and the full-screen map (M).
##
## build() reads the finished world once and paints a small "kind" image at
## one pixel per metre: water, dirt lots, paving, roads, trees and building
## footprints, plus each building's height. Nothing about the layout is typed
## in twice: ground slabs are found by their ground texture, buildings by
## their collision boxes. shaders/psx_map.gdshader turns the kinds into
## colours, with roof edges, drop shadows and 15-bit colour dithering.
##
## Places worth finding (home, deli, jobs, the harbor's landmarks) are
## registered with add_spot(); district names with add_label().

const GROUND_SHADER := "res://shaders/psx_ground.gdshader"
const WATER_SHADER := "res://shaders/psx_water.gdshader"
const MARGIN := 18.0             # metres of surroundings kept round the land

## Kinds, stored in the image's red channel (the shader has the palette).
enum { VOID, WATER, DECK, LOT, PAVING, ROAD, TREE, BUILDING, GRASS, BIKE }

const TEX_KIND := {
	"lot": LOT, "sidewalk": PAVING, "cobble": PAVING, "road": ROAD, "crosswalk": ROAD, "asphalt": ROAD,
	"grass": GRASS, "bike_lane": BIKE, "bike_lane_mark": BIKE,
}

## Map icons: 5x5 glyphs on a coloured tag. [glyph rows, colour, legend name]
const ICONS := {
	"home": ["00100", "01110", "11111", "01010", "01110", Color8(236, 196, 84), "HOME"],
	"deli": ["01010", "00000", "11110", "11101", "11110", Color8(220, 150, 60), "DELI"],
	"jobs": ["11111", "11111", "00100", "00100", "00100", Color8(150, 200, 120), "JOBS"],
	"gas": ["11100", "10101", "11101", "11101", "11110", Color8(214, 92, 64), "GAS AND REPAIRS"],
	"clothes": ["11011", "11111", "01110", "01110", "01110", Color8(170, 140, 210), "CLOTHING"],
	"police": ["00100", "11111", "01110", "01010", "10001", Color8(110, 150, 220), "POLICE POST"],
	"market": ["11111", "10101", "00000", "11111", "10001", Color8(200, 160, 90), "OLD MARKET"],
	"ferry": ["01110", "00100", "10101", "10101", "01110", Color8(120, 180, 190), "FERRY"],
	"ship": ["00100", "00110", "00100", "11111", "01110", Color8(150, 160, 170), "FREIGHTER"],
	"power": ["00110", "01100", "11110", "00110", "01100", Color8(200, 70, 60), "POWER STATION"],
	"bar": ["11111", "10001", "01010", "00100", "01110", Color8(200, 90, 80), "RITA'S BAR"],
	"race": ["10101", "01010", "10101", "01010", "10000", Color8(225, 225, 220), "RACEWAY"],
	"garage": ["01100", "11100", "01110", "00111", "00011", Color8(110, 170, 210), "MAX'S GARAGE"],
	"showroom": ["00000", "01110", "11111", "01010", "00000", Color8(230, 200, 120), "SUPERCAR SHOWROOM"],
	"mark": ["11110", "11111", "11110", "10000", "10000", Color8(236, 110, 190), "YOUR MARKER"],
}

static var texture: ImageTexture
static var origin := Vector2.ZERO     # world x/z of the image's top-left corner
static var size := Vector2.ONE        # image size in pixels = metres
static var spots: Array = []          # [{kind, pos: Vector2 (world x/z)}]
static var labels: Array = []         # [{text, pos: Vector2}]

## The player's own marker (world x/z, INF when none) and the route to it:
## world x/z points along streets and paths, from the player to the marker.
const COL_MARK := Color8(242, 193, 78)       # your marker: the UI's one accent
const ARRIVE := 6.0                   # metres: close enough, marker goes away
## Path cost per kind: roads first, then pavements, then dirt lots.
const STEP_COST := {DECK: 1.6, LOT: 2.6, PAVING: 1.6, ROAD: 1.0, TREE: 2.0, GRASS: 2.4, BIKE: 1.4}
static var waypoint := Vector2.INF
static var route := PackedVector2Array()
static var _kinds := PackedByteArray()
static var _astar: AStarGrid2D
static var _route_from := Vector2.INF
static var _route_ms := 0


static func reset() -> void:
	spots.clear()
	labels.clear()
	texture = null
	waypoint = Vector2.INF
	route = PackedVector2Array()
	_astar = null


static func add_spot(kind: String, world: Vector3) -> void:
	spots.append({"kind": kind, "pos": Vector2(world.x, world.z)})


static func add_label(text: String, world: Vector3) -> void:
	labels.append({"text": text, "pos": Vector2(world.x, world.z)})


static func ready() -> bool:
	return texture != null


## World x/z -> position in map metres from the image corner.
static func to_map(world: Vector2) -> Vector2:
	return world - origin


# --- building the image ----------------------------------------------------------
static func build(root: Node) -> void:
	var grounds: Array = []      # [{kind, top, corners: PackedVector2Array}]
	var waters: Array = []
	var blocks: Array = []       # [{kind, top, corners}]
	var trees: Array = []        # [Vector2]
	_collect(root, grounds, waters, blocks, trees)

	# The map covers the land (not the endless river plane) plus a margin.
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for g in grounds:
		for c in g.corners:
			lo = lo.min(c)
			hi = hi.max(c)
	if lo.x == INF:
		return
	lo = (lo - Vector2.ONE * MARGIN).floor()
	hi = (hi + Vector2.ONE * MARGIN).ceil()
	origin = lo
	size = hi - lo
	var img := Image.create_empty(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	img.fill(_px(VOID, 0.0))

	for w in waters:
		_fill(img, w.corners, _px(WATER, 0.0))
	# Low slabs first: the quay under the paving, the paving under the roads.
	grounds.sort_custom(func(a, b): return a.top < b.top)
	for b in blocks:
		if b.kind == DECK:
			_fill(img, b.corners, _px(DECK, 0.0))
	for g in grounds:
		_fill(img, g.corners, _px(g.kind, 0.0))
	for b in blocks:
		if b.kind == DECK:      # piers stick out over the water, past the quay
			_fill_if(img, b.corners, _px(DECK, 0.0), WATER)
	for t in trees:
		var p: Vector2 = (t - origin).floor()
		for d in [Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var q: Vector2 = p + d
			if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y:
				img.set_pixel(int(q.x), int(q.y), _px(TREE, 0.0))
	blocks.sort_custom(func(a, b): return a.top < b.top)
	for b in blocks:
		if b.kind == BUILDING:
			_fill(img, b.corners, _px(BUILDING, b.top))
	texture = ImageTexture.create_from_image(img)
	_kinds.resize(int(size.x * size.y))
	var raw := img.get_data()
	for i in _kinds.size():
		_kinds[i] = roundi(raw[i * 4] / 16.0)


## Kind in red, height (0..51 m) in green, a little per-pixel grain in blue.
static func _px(kind: int, height: float) -> Color:
	return Color8(kind * 16, clampi(roundi(height * 5.0), 0, 255), 0)


static func _collect(node: Node, grounds: Array, waters: Array, blocks: Array, trees: Array) -> void:
	if node is MeshInstance3D:
		_from_mesh(node, grounds, waters)
	elif node is StaticBody3D:
		_from_body(node, blocks, trees)
	for c in node.get_children():
		_collect(c, grounds, waters, blocks, trees)


static func _from_mesh(mi: MeshInstance3D, grounds: Array, waters: Array) -> void:
	var mesh := mi.mesh
	var mat: Material = mi.material_override
	if mat == null and mesh != null and mesh.get_surface_count() > 0:
		mat = mesh.surface_get_material(0)
	if not (mat is ShaderMaterial) or (mat as ShaderMaterial).shader == null:
		return
	var path: String = (mat as ShaderMaterial).shader.resource_path
	var half: Vector2
	var top: float
	if mesh is BoxMesh:
		half = Vector2(mesh.size.x, mesh.size.z) * 0.5
		top = mi.global_position.y + mesh.size.y * 0.5
	elif mesh is PlaneMesh:
		half = mesh.size * 0.5
		top = mi.global_position.y
	elif mesh is ArrayMesh and path == GROUND_SHADER:
		_from_triangles(mi, mat, grounds)      # curved ground (the race track)
		return
	else:
		return
	var corners := _corners(mi.global_transform, half, Vector3.ZERO)
	if path == WATER_SHADER:
		waters.append({"corners": corners})
	elif path == GROUND_SHADER:
		var tex: Texture2D = mat.get_shader_parameter("albedo_texture")
		if tex == null:
			return
		var kind: int = TEX_KIND.get(tex.resource_path.get_file().get_basename(), -1)
		if kind >= 0:
			grounds.append({"kind": kind, "top": top, "corners": corners})


## Each triangle of a flat ArrayMesh with a ground texture (the race track)
## becomes its own little footprint. Neighbouring triangles are merged into
## strips of about 8 m first, so the map build stays quick.
static func _from_triangles(mi: MeshInstance3D, mat: ShaderMaterial, grounds: Array) -> void:
	var tex: Texture2D = mat.get_shader_parameter("albedo_texture")
	if tex == null:
		return
	var kind: int = TEX_KIND.get(tex.resource_path.get_file().get_basename(), -1)
	if kind < 0:
		return
	var xf := mi.global_transform
	for s in mi.mesh.get_surface_count():
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in range(0, verts.size() - 2, 3):
			var tri := PackedVector2Array()
			var top := -INF
			for k in 3:
				var w: Vector3 = xf * verts[i + k]
				tri.append(Vector2(w.x, w.z))
				top = maxf(top, w.y)
			grounds.append({"kind": kind, "top": top, "corners": tri})


## Collision boxes taller than a person are buildings and walls; ones lying
## flat at the waterline are piers. Thin invisible walls (river edges, pier
## rails) and things floating overhead (arches, lintels) are left off.
static func _from_body(body: StaticBody3D, blocks: Array, trees: Array) -> void:
	for cs in body.get_children():
		if not (cs is CollisionShape3D) or cs.shape == null:
			continue
		var xf: Transform3D = cs.global_transform
		if cs.shape is CylinderShape3D:
			trees.append(Vector2(xf.origin.x, xf.origin.z))
			continue
		if not (cs.shape is BoxShape3D) or absf(xf.basis.y.normalized().y) < 0.99:
			continue
		var s: Vector3 = cs.shape.size * xf.basis.get_scale()
		var bottom := xf.origin.y - s.y * 0.5
		var top := xf.origin.y + s.y * 0.5
		if minf(s.x, s.z) < 0.7:
			continue
		var corners := _corners(xf, Vector2(cs.shape.size.x, cs.shape.size.z) * 0.5, Vector3.ZERO)
		if top > 1.8 and bottom < 4.5:
			blocks.append({"kind": BUILDING, "top": top, "corners": corners})
		elif top <= 0.05 and top > -0.6 and s.y < 1.0:
			blocks.append({"kind": DECK, "top": top, "corners": corners})


static func _corners(xf: Transform3D, half: Vector2, off: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector3 = xf * (off + Vector3(c.x * half.x, 0, c.y * half.y))
		out.append(Vector2(p.x, p.z))
	return out


## Fills a footprint. Straight ones (nearly everything) use fill_rect.
static func _fill(img: Image, corners: PackedVector2Array, col: Color) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in corners:
		lo = lo.min(c - origin)
		hi = hi.max(c - origin)
	var e := corners[1] - corners[0]
	var straight := corners.size() == 4 and (absf(e.x) < 0.01 or absf(e.y) < 0.01)
	var x0 := clampi(roundi(lo.x), 0, int(size.x))
	var y0 := clampi(roundi(lo.y), 0, int(size.y))
	var x1 := clampi(roundi(hi.x), 0, int(size.x))
	var y1 := clampi(roundi(hi.y), 0, int(size.y))
	if x1 <= x0 or y1 <= y0:
		# thinner than a metre: still worth one pixel
		x1 = mini(x0 + 1, int(size.x))
		y1 = mini(y0 + 1, int(size.y))
		if x1 <= x0 or y1 <= y0:
			return
	if straight:
		img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), col)
		return
	var poly := PackedVector2Array()
	for c in corners:
		poly.append(c - origin)
	for y in range(y0, y1):
		for x in range(x0, x1):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly):
				img.set_pixel(x, y, col)


## Like _fill, but only over pixels of one kind (piers only where it's water).
static func _fill_if(img: Image, corners: PackedVector2Array, col: Color, only: int) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in corners:
		lo = lo.min(c - origin)
		hi = hi.max(c - origin)
	for y in range(clampi(roundi(lo.y), 0, int(size.y)), clampi(roundi(hi.y), 0, int(size.y))):
		for x in range(clampi(roundi(lo.x), 0, int(size.x)), clampi(roundi(hi.x), 0, int(size.x))):
			var poly := corners
			var w := Vector2(x + 0.5, y + 0.5) + origin
			if roundi(img.get_pixel(x, y).r8 / 16.0) == only and Geometry2D.is_point_in_polygon(w, poly):
				img.set_pixel(x, y, col)


# --- marker and route -------------------------------------------------------------
static func has_waypoint() -> bool:
	return waypoint != Vector2.INF


static func set_waypoint(world: Vector2) -> void:
	waypoint = world
	route = PackedVector2Array()
	_route_from = Vector2.INF


static func clear_waypoint() -> void:
	waypoint = Vector2.INF
	route = PackedVector2Array()


## Called every frame with the player's position: drops the marker on
## arrival, and finds the route again after moving a few metres.
static func update_route(player_world: Vector2, force := false) -> void:
	if not has_waypoint():
		return
	if player_world.distance_to(waypoint) < ARRIVE:
		clear_waypoint()
		return
	var now := Time.get_ticks_msec()
	if not force and _route_from != Vector2.INF and (player_world.distance_to(_route_from) < 3.0 or now - _route_ms < 400):
		return
	_route_from = player_world
	_route_ms = now
	route = find_route(player_world, waypoint)


## A* over the map's pixels, a metre per step. Buildings, water and the
## edge of the world block the way; roads cost least.
static func find_route(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	if _kinds.is_empty():
		return PackedVector2Array()
	if _astar == null:
		_build_astar()
	var a := _nearest_open(Vector2i((from_world - origin).floor()))
	var b := _nearest_open(Vector2i((to_world - origin).floor()))
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	var cells := _astar.get_id_path(a, b, true)
	var out := PackedVector2Array()
	var last_dir := Vector2i.ZERO
	for i in cells.size():
		# keep only the corners (and the ends) so the line stays light
		var dir: Vector2i = cells[i + 1] - cells[i] if i + 1 < cells.size() else Vector2i.ZERO
		if i == 0 or i == cells.size() - 1 or dir != last_dir:
			out.append(Vector2(cells[i]) + Vector2(0.5, 0.5) + origin)
		last_dir = dir
	return out


static func _build_astar() -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, int(size.x), int(size.y))
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	var w := int(size.x)
	for i in _kinds.size():
		var k := _kinds[i]
		var cell := Vector2i(i % w, i / w)
		if not STEP_COST.has(k):
			_astar.set_point_solid(cell, true)
		elif k != ROAD:
			_astar.set_point_weight_scale(cell, STEP_COST[k])


static func _open(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= int(size.x) or c.y >= int(size.y):
		return false
	return STEP_COST.has(_kinds[c.y * int(size.x) + c.x])


## The cell itself if you can walk there, else the closest one that you can
## (inside your apartment block, or a marker dropped on a roof or the river).
static func _nearest_open(c: Vector2i) -> Vector2i:
	if _open(c):
		return c
	for r in range(1, 40):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := c + Vector2i(dx, dy)
				if _open(q) and Vector2(dx, dy).length() < best_d:
					best = q
					best_d = Vector2(dx, dy).length()
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## The route as a line, in whatever screen space `xf` maps world x/z into.
## Dots every few pixels, like a dotted line on a paper map.
static func draw_route(ci: CanvasItem, xf: Callable, clip_center := Vector2.INF, clip_r := 0.0, width := 1.0) -> void:
	if route.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in route:
		pts.append(xf.call(p))
	var col := Color(COL_MARK, 0.95)
	var shade := Color(0, 0, 0, 0.55)
	var gap := 3.0 + width
	var t := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		while t < seg:
			var p := a.lerp(b, t / seg).round()
			if clip_center == Vector2.INF or p.distance_to(clip_center) <= clip_r:
				ci.draw_rect(Rect2(p + Vector2.ONE, Vector2(width, width)), shade)
				ci.draw_rect(Rect2(p, Vector2(width, width)), col)
			t += gap
		t -= seg


## The route as a smooth yellow line (clean UI). xf maps world x/z to the
## canvas; points farther than clip_r from clip_center are left out.
static func draw_route_line(ci: CanvasItem, xf: Callable, clip_center := Vector2.INF, clip_r := 0.0, width := 6.0) -> void:
	if route.size() < 2:
		return
	var runs: Array = []
	var cur := PackedVector2Array()
	for i in route.size() - 1:
		var a: Vector2 = xf.call(route[i])
		var b: Vector2 = xf.call(route[i + 1])
		var n := maxi(1, ceili(a.distance_to(b) / 6.0))
		for j in n + (1 if i == route.size() - 2 else 0):
			var p := a.lerp(b, float(j) / n)
			if clip_center == Vector2.INF or p.distance_to(clip_center) <= clip_r:
				cur.append(p)
			elif cur.size() > 0:
				runs.append(cur)
				cur = PackedVector2Array()
	if cur.size() > 0:
		runs.append(cur)
	for r in runs:
		if r.size() > 1:
			ci.draw_polyline(r, Color(0, 0, 0, 0.45), width + 4.0, true)
			ci.draw_polyline(r, Color(COL_MARK, 0.95), width, true)


# --- drawing helpers shared by the minimap and the map screen ----------------------
## A map icon: a 7x7 coloured tag with a dark glyph, centred on `at`.
static func draw_icon(ci: CanvasItem, kind: String, at: Vector2, alpha := 1.0) -> void:
	var icon: Array = ICONS.get(kind, ICONS["home"])
	var col: Color = icon[5]
	var p := (at - Vector2(3, 3)).round()
	ci.draw_rect(Rect2(p - Vector2.ONE, Vector2(9, 9)), Color(0, 0, 0, 0.75 * alpha))
	ci.draw_rect(Rect2(p, Vector2(7, 7)), Color(col, alpha))
	var ink := Color(0.08, 0.07, 0.06, alpha)
	for r in 5:
		var row: String = icon[r]
		for c in 5:
			if row[c] == "1":
				ci.draw_rect(Rect2(p + Vector2(1 + c, 1 + r), Vector2.ONE), ink)


static func icon_name(kind: String) -> String:
	return ICONS[kind][6] if ICONS.has(kind) else kind.to_upper()


## The player: a stepped arrowhead pointing along `dir` (screen space).
static func draw_arrow(ci: CanvasItem, at: Vector2, dir: Vector2, col: Color) -> void:
	var f := dir.normalized()
	var s := Vector2(-f.y, f.x)
	var tip := at + f * 5.0
	var l := at - f * 3.0 + s * 3.5
	var r := at - f * 3.0 - s * 3.5
	var notch := at - f * 1.0
	var outline := PackedVector2Array([tip + f, l + (l - at).normalized(), notch - f, r + (r - at).normalized()])
	ci.draw_colored_polygon(outline, Color(0, 0, 0, 0.8))
	ci.draw_colored_polygon(PackedVector2Array([tip, l, notch, r]), col)


## A car: a small box turned to its heading.
static func draw_car(ci: CanvasItem, at: Vector2, fwd: Vector2, col: Color, scale := 1.0) -> void:
	var f := fwd.normalized() * 2.2 * scale
	var s := Vector2(-fwd.y, fwd.x).normalized() * 1.0 * scale
	var pts := PackedVector2Array([at + f + s, at + f - s, at - f - s, at - f + s])
	var o := PackedVector2Array()
	for p in pts:
		o.append(at + (p - at) * 1.0 + (p - at).normalized() * 1.0)
	ci.draw_colored_polygon(o, Color(0, 0, 0, 0.7))
	ci.draw_colored_polygon(pts, col)


## Enemy blip: gangsters red, spirits pale blue.
static func draw_blip(ci: CanvasItem, at: Vector2, col: Color) -> void:
	var p := at.round()
	ci.draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), Color(0, 0, 0, 0.8))
	ci.draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), col)


## Job target: the HUD's stepped diamond.
static func draw_diamond(ci: CanvasItem, at: Vector2, col: Color) -> void:
	var p := at.round()
	for i in 4:
		ci.draw_rect(Rect2(p.x - i, p.y - 3 + i, 1 + i * 2, 1), col)
		ci.draw_rect(Rect2(p.x - i, p.y + 3 - i, 1 + i * 2, 1), col)
	ci.draw_rect(Rect2(p.x - 1, p.y - 1, 3, 3), Color(0.05, 0.08, 0.04, 0.8))
