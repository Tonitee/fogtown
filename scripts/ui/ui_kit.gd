class_name UIKit
## The clean UI style ("direction A"): one condensed sans (Barlow Condensed),
## white at about 80% with yellow only for what's active or selected, no
## boxes, thin line icons, soft dark gradients where text needs help.
##
## UI scripts work in 480x270 units (the game's pixels). A _draw() calls
## UIKit.begin(self) and then draws in K times finer units (1920x1080 on a
## 16:9 screen); begin() returns that size. Everything ends up on the low-res
## 480x270 PS1 picture, so tiny text is raised to MIN_TEXT to stay readable.

const K := 4.0

const WHITE := Color(1, 1, 1)
const TEXT := Color(1, 1, 1, 0.82)
const DIM := Color(1, 1, 1, 0.5)
const FAINT := Color(1, 1, 1, 0.3)
const YEL := Color8(242, 193, 78)
const RED := Color8(230, 72, 60)
const FOOD := Color8(230, 160, 70)
const CASH := Color8(98, 196, 92)
const SPIRIT := Color8(150, 215, 230)
const DARK := Color(0.047, 0.055, 0.067)

static var _fonts := {}
static var _vars := {}
static var _boxes := {}


static func begin(ci: CanvasItem) -> Vector2:
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / K)
	return ci.get_viewport_rect().size * K


static func end(ci: CanvasItem) -> void:
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- type -------------------------------------------------------------------------
## weight 400, 500 or 600; spacing = extra pixels between letters.
static func font(weight := 500, spacing := 0) -> Font:
	var key := weight * 1000 + spacing
	if _vars.has(key):
		return _vars[key]
	if not _fonts.has(weight):
		var ff: FontFile = load("res://fonts/BarlowCondensed-%d.woff" % weight)
		ff.multichannel_signed_distance_field = true
		ff.msdf_pixel_range = 12
		ff.msdf_size = 48
		_fonts[weight] = ff
	var fv := FontVariation.new()
	fv.base_font = _fonts[weight]
	fv.spacing_glyph = spacing
	_vars[key] = fv
	return fv


static func width(s: String, size: int, weight := 500, spacing := 0) -> float:
	size = px(size)
	return font(weight, spacing).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x - spacing


## Draws s with its baseline at pos.y. align: -1 left, 0 centre, 1 right.
## Returns the width. Every text gets a crisp dark outline (Antonio's rule);
## shadow 0.0 turns it off (dark letters on a light key).
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color, align := -1, weight := 500, spacing := 0, shadow := 0.35) -> float:
	size = px(size)
	var f := font(weight, spacing)
	var w := width(s, size, weight, spacing)
	var p := pos
	if align == 0:
		p.x -= w / 2.0
	elif align == 1:
		p.x -= w
	if shadow > 0.0 and col.a > 0.0:
		ci.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline_px(size), Color(0, 0, 0, 0.85 * col.a))
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


## The UI is drawn on the low-res PS1 picture (480x270): text smaller than
## MIN_TEXT fine units (about 6.5 game pixels) turns to mush, so it is raised.
const MIN_TEXT := 26
const MIN_KEY := 30

static func px(size: int) -> int:
	return maxi(size, MIN_TEXT)


## Outline thickness for a text size (fine units, total width).
static func outline_px(size: int) -> int:
	return clampi(roundi(size * 0.16), 4, 14)


## Baseline that puts capital letters' middle on y.
static func mid(y: float, size: int) -> float:
	return y + size * 0.35


# --- shapes ---------------------------------------------------------------------------
static func box(r: Rect2, radius: float, fill: Color, border := Color(0, 0, 0, 0), bw := 0.0) -> StyleBoxFlat:
	var key := "%d|%s|%s|%d" % [roundi(radius), fill.to_html(), border.to_html(), roundi(bw * 10)]
	var sb: StyleBoxFlat = _boxes.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = fill
		sb.draw_center = fill.a > 0.0
		sb.set_corner_radius_all(roundi(radius))
		sb.corner_detail = 8
		sb.anti_aliasing = true
		sb.anti_aliasing_size = 1.0
		if bw > 0.0:
			sb.set_border_width_all(roundi(bw))
			sb.border_color = border
		_boxes[key] = sb
	return sb


static func rrect(ci: CanvasItem, r: Rect2, radius: float, fill: Color, border := Color(0, 0, 0, 0), bw := 0.0) -> void:
	box(r, radius, fill, border, bw).draw(ci.get_canvas_item(), r)


## A thin line bar: track, then the filled part. Rounded ends.
static func bar(ci: CanvasItem, r: Rect2, frac: float, col: Color, track := Color(1, 1, 1, 0.16), trail := -1.0, trail_col := Color(0, 0, 0, 0)) -> void:
	var rad := r.size.y / 2.0
	rrect(ci, r, rad, track)
	if trail > frac:
		rrect(ci, Rect2(r.position, Vector2(maxf(r.size.y, r.size.x * clampf(trail, 0.0, 1.0)), r.size.y)), rad, trail_col)
	if frac > 0.0:
		rrect(ci, Rect2(r.position, Vector2(maxf(r.size.y, r.size.x * clampf(frac, 0.0, 1.0)), r.size.y)), rad, col)


static func ring(ci: CanvasItem, c: Vector2, r: float, col: Color, w := 2.0) -> void:
	ci.draw_arc(c, r, 0.0, TAU, maxi(24, int(r)), col, w, true)


static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, col, true, -1.0, true)


## Soft dark band from alpha a0 at the top of r to a1 at its bottom.
static func vgrad(ci: CanvasItem, r: Rect2, a0: float, a1: float, col := Color(0, 0, 0)) -> void:
	var c0 := Color(col, a0)
	var c1 := Color(col, a1)
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c0, c0, c1, c1]))


## Horizontal version: a0 at the left edge, a1 at the right.
static func hgrad(ci: CanvasItem, r: Rect2, a0: float, a1: float, col := Color(0, 0, 0)) -> void:
	var c0 := Color(col, a0)
	var c1 := Color(col, a1)
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c0, c1, c1, c0]))


## Soft round shade that fades to nothing at its edge (behind a corner's text).
## One textured quad (a radial gradient made once), not hundreds of polygons.
static var _blob_tex: GradientTexture2D


static func blob(ci: CanvasItem, c: Vector2, radius: Vector2, alpha: float) -> void:
	if _blob_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 0.75, 1.0])
		g.colors = PackedColorArray([Color(0, 0, 0, 1.0), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.22), Color(0, 0, 0, 0.0)])
		_blob_tex = GradientTexture2D.new()
		_blob_tex.gradient = g
		_blob_tex.fill = GradientTexture2D.FILL_RADIAL
		_blob_tex.fill_from = Vector2(0.5, 0.5)
		_blob_tex.fill_to = Vector2(1.0, 0.5)
		_blob_tex.width = 256
		_blob_tex.height = 256
	ci.draw_texture_rect(_blob_tex, Rect2(c - radius, radius * 2.0), false, Color(1, 1, 1, alpha))


## A keyboard key to press: a filled light key with a darker lip under it and
## its letter in dark. Returns its width.
const KEY_FACE := Color(0.93, 0.93, 0.9)
const KEY_LIP := Color(0.55, 0.56, 0.56)
const KEY_INK := Color(0.07, 0.08, 0.09)


static func keycap(ci: CanvasItem, pos: Vector2, key: String, size: int, col := Color(1, 1, 1, 0.86), h := 40.0) -> float:
	size = maxi(size, MIN_KEY)       # dark letters on the low-res key need a little more size
	var w := maxf(h, width(key, size, 600) + 22.0)
	var a := 1.0 if col.a >= 0.5 else col.a * 1.5     # always solid unless greyed out
	var lip := roundf(h * 0.12)
	rrect(ci, Rect2(pos + Vector2(-2, -2), Vector2(w + 4, h + lip + 4)), 9.0, Color(0, 0, 0, 0.55 * a))
	rrect(ci, Rect2(pos + Vector2(0, lip), Vector2(w, h)), 7.0, Color(KEY_LIP, a))
	rrect(ci, Rect2(pos, Vector2(w, h)), 7.0, Color(KEY_FACE, a))
	text(ci, Vector2(pos.x + w / 2.0, mid(pos.y + h / 2.0, size)), key, size, Color(KEY_INK, a), 0, 600, 0, 0.0)
	return w


## Key hints along the bottom: [[key, label], ...] starting at x.
static func hints(ci: CanvasItem, x: float, y: float, items: Array, size := 24, col := Color(1, 1, 1, 0.62)) -> void:
	for it in items:
		if it[0] != "":
			x += keycap(ci, Vector2(x, y), it[0], size, col, 38.0) + 12.0
		x += text(ci, Vector2(x, mid(y + 19.0, size)), it[1], size, col, -1, 500, 2, 0.3) + 44.0


## Your arrow: a filled chevron pointing along dir (screen space).
static func arrow(ci: CanvasItem, c: Vector2, size: float, col: Color, dir := Vector2(0, -1)) -> void:
	var f := dir.normalized() if dir.length() > 0.001 else Vector2(0, -1)
	var r := Vector2(-f.y, f.x)
	var pts := PackedVector2Array()
	for p in [Vector2(0, -1), Vector2(0.62, 0.75), Vector2(0, 0.42), Vector2(-0.62, 0.75)]:
		pts.append(c + (r * p.x - f * p.y) * size)
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(0, 0, 0, 0.55 * col.a), 1.5, true)


# --- line icons (24-unit grid) --------------------------------------------------------
static func _arc(cx: float, cy: float, r: float, a0: float, a1: float, n := 20) -> Array:
	var out := []
	for i in n + 1:
		var a := deg_to_rad(a0 + (a1 - a0) * i / n)
		out.append(Vector2(cx + r * cos(a), cy + r * sin(a)))
	return out


static func _heart() -> Array:
	var pts := []
	for i in 41:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		pts.append(Vector2(12 + x * 0.62, 11.5 - y * 0.62))
	return pts


static func _v(arr: Array) -> Array:
	var out := []
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out


static var _icons := {}


static func _build_icons() -> void:
	var L := func(a: Array) -> Array: return ["line", _v(a)]
	_icons = {
		"heart": [["line", _heart()]],
		"bowl": [["line", _arc(12, 11, 8, 0, 180) + [Vector2(4, 11), Vector2(20, 11)]], L.call([[9, 3], [9, 7]]), L.call([[13, 3], [13, 7]])],
		"pistol": [L.call([[2, 7], [21, 7], [21, 11], [11, 11], [10, 13], [9.5, 19], [4.5, 19], [6, 11], [2, 11], [2, 7]]), L.call([[10, 13], [13, 13], [13, 11]])],
		"shotgun": [L.call([[0.5, 8.5], [23.5, 8.5], [23.5, 11], [12, 11], [9, 13], [3.5, 16.5], [1.5, 13.5], [5, 11], [0.5, 11], [0.5, 8.5]]), L.call([[14, 11], [14, 13], [20, 13], [20, 11]])],
		"smg": [L.call([[3, 7], [20, 7], [20, 10.5], [14, 10.5], [14, 18], [11, 18], [11, 10.5], [8, 10.5], [7, 15], [3.5, 15], [4.5, 10.5], [3, 10.5], [3, 7]]), L.call([[20, 8.75], [23, 8.75]])],
		"sniper": [L.call([[0.5, 10], [23.5, 10], [23.5, 12.5], [11, 12.5], [7, 15], [2, 16.5], [1, 13], [5, 12.5], [0.5, 12.5], [0.5, 10]]), ["rrect", 8, 6, 16, 9, 1.5], L.call([[12, 9], [12, 10]])],
		"fists": [["rrect", 5, 7, 19, 18, 4], L.call([[8.5, 7], [8.5, 11]]), L.call([[12, 7], [12, 11]]), L.call([[15.5, 7], [15.5, 11]]), L.call([[5, 13], [10, 13], [11, 16]])],
		"medkit": [["rrect", 3, 6, 21, 20, 2.5], L.call([[9, 6], [9, 3.5], [15, 3.5], [15, 6]]), L.call([[12, 9.5], [12, 16.5]]), L.call([[8.5, 13], [15.5, 13]])],
		"car": [L.call([[2, 16], [2, 12], [5, 11], [8, 6], [16, 6], [19, 11], [22, 12], [22, 16], [19, 16]]), L.call([[9.5, 16], [14.5, 16]]), L.call([[5, 16], [2, 16]]), ["circle", 7.2, 16.5, 2.3], ["circle", 16.8, 16.5, 2.3], L.call([[5, 11], [19, 11]])],
		"bike": [["circle", 6, 15, 4], ["circle", 18, 15, 4], L.call([[6, 15], [10, 8], [16, 8], [18, 15]]), L.call([[10, 8], [12.5, 15], [16, 8]]), L.call([[9, 5.5], [11.5, 5.5]]), L.call([[16, 8], [15, 5], [17.5, 5]])],
		"pin": [["line", _arc(12, 9.5, 6.5, 145, 395) + [Vector2(12, 21), _arc(12, 9.5, 6.5, 145, 146)[0]]], ["circle", 12, 9.5, 2.2]],
		"jobs": [["rrect", 3, 8, 21, 19, 2], L.call([[9, 8], [9, 5], [15, 5], [15, 8]]), L.call([[3, 13], [21, 13]])],
		"user": [["circle", 12, 8, 4], ["line", _arc(12, 21, 8, 180, 360)]],
		"home": [L.call([[3, 11], [12, 3.5], [21, 11]]), L.call([[5.5, 9.5], [5.5, 20], [18.5, 20], [18.5, 9.5]]), L.call([[10, 20], [10, 14], [14, 14], [14, 20]])],
		"deli": [L.call([[5, 8], [6.5, 20], [14.5, 20], [16, 8], [5, 8]]), ["line", _arc(16.5, 12, 3, -80, 80)], L.call([[9, 3], [9, 5.5]]), L.call([[12, 3], [12, 5.5]])],
		"gas": [["rrect", 4, 4, 14, 20, 1.5], L.call([[6.5, 7], [11.5, 7], [11.5, 11], [6.5, 11], [6.5, 7]]), L.call([[14, 9], [17.5, 9], [19, 11], [19, 17], [17, 17]])],
		"garage": [L.call([[4.5, 19.5], [13.5, 10.5]]), L.call([[6.5, 21], [15, 12.5]]), ["line", _arc(16.5, 7.5, 5.0, 100, 390)]],
		"clothes": [L.call([[8.5, 4], [3, 8], [5.5, 12.5], [7.5, 11.5], [7.5, 20.5], [16.5, 20.5], [16.5, 11.5], [18.5, 12.5], [21, 8], [15.5, 4], [8.5, 4]]), ["line", _arc(12, 4, 3.5, 0, 180)]],
		"police": [L.call([[12, 3], [20, 6], [19, 13], [12, 21], [5, 13], [4, 6], [12, 3]]), L.call([[12, 8], [13.2, 11], [16, 11], [13.8, 13], [14.6, 16], [12, 14.3], [9.4, 16], [10.2, 13], [8, 11], [10.8, 11], [12, 8]])],
		"market": [L.call([[3, 9], [5, 4], [19, 4], [21, 9]]), L.call([[3, 9], [21, 9]]), L.call([[5, 9], [5, 20], [19, 20], [19, 9]]), L.call([[10, 20], [10, 14], [14, 14], [14, 20]])],
		"ferry": [L.call([[3, 14], [21, 14], [18, 19], [6, 19], [3, 14]]), L.call([[7, 14], [7, 9], [17, 9], [17, 14]]), L.call([[11, 9], [11, 5]])],
		"ship": [L.call([[2, 13], [22, 13], [19, 19], [5, 19], [2, 13]]), L.call([[14, 13], [14, 6], [19, 6], [19, 13]]), L.call([[5, 13], [5, 10], [11, 10], [11, 13]])],
		"power": [L.call([[13, 2.5], [6, 13.5], [11.5, 13.5], [10.5, 21.5], [18, 10.5], [12.5, 10.5], [13, 2.5]])],
		"bar": [L.call([[5, 4], [19, 4], [12, 12], [5, 4]]), L.call([[12, 12], [12, 20]]), L.call([[8, 20], [16, 20]])],
		"race": [L.call([[5, 21], [5, 3]]), L.call([[5, 4], [19, 4], [19, 13], [5, 13]]), ["rrect", 5, 4, 12, 8.5, 0.1], ["rrect", 12, 8.5, 19, 13, 0.1]],
		"mark": [L.call([[6, 21], [6, 3]]), L.call([[6, 4], [18, 4], [15, 8], [18, 12], [6, 12]])],
		"map": [L.call([[3, 6], [9, 4], [15, 6], [21, 4], [21, 18], [15, 20], [9, 18], [3, 20], [3, 6]]), L.call([[9, 4], [9, 18]]), L.call([[15, 6], [15, 20]])],
		"jump": [L.call([[12, 18], [12, 4]]), L.call([[6.5, 9.5], [12, 4], [17.5, 9.5]]), L.call([[5, 21], [19, 21]])],
		"crouch": [L.call([[12, 3], [12, 15]]), L.call([[6.5, 9.5], [12, 15], [17.5, 9.5]]), L.call([[5, 20], [19, 20]])],
		"reload": [["line", _arc(12, 12, 7.5, -60, 230)], L.call([[19.5, 3.5], [15.8, 5.6], [19.4, 9]])],
		"aim": [["circle", 12, 12, 7.5], L.call([[12, 1.5], [12, 7]]), L.call([[12, 17], [12, 22.5]]), L.call([[1.5, 12], [7, 12]]), L.call([[17, 12], [22.5, 12]])],
		"fire": [["circle", 12, 12, 8.5], ["dot", 12, 12, 2.8]],
		"hand": [L.call([[8, 13], [8, 5.5], [10.5, 5.5], [10.5, 11], [10.5, 3.5], [13, 3.5], [13, 11], [13, 4.5], [15.5, 4.5], [15.5, 11.5], [15.5, 7], [18, 7], [18, 15], [15, 21], [10, 21], [5, 15.5], [5.5, 12.5], [8, 14]])],
		"talk": [L.call([[4, 5], [20, 5], [20, 16], [11, 16], [6, 20], [7, 16], [4, 16], [4, 5]])],
		"pause": [L.call([[9, 5], [9, 19]]), L.call([[15, 5], [15, 19]])],
		"swap": [L.call([[4, 8], [20, 8]]), L.call([[16, 4], [20, 8], [16, 12]]), L.call([[20, 16], [4, 16]]), L.call([[8, 12], [4, 16], [8, 20]])],
		"eat": [L.call([[7, 3], [7, 21]]), L.call([[4, 3], [4, 8], [10, 8], [10, 3]]), L.call([[16, 21], [16, 3], [19, 7], [19, 13], [16, 13]])],
		"drop": [L.call([[12, 3], [12, 15]]), L.call([[7, 10], [12, 15], [17, 10]]), L.call([[4, 20], [20, 20]])],
		"back": [L.call([[20, 12], [4, 12]]), L.call([[10, 6], [4, 12], [10, 18]])],
		"left": [L.call([[15, 4], [7, 12], [15, 20]])],
		"right": [L.call([[9, 4], [17, 12], [9, 20]])],
		"gas_pedal": [["rrect", 7, 3, 17, 21, 3], L.call([[10, 8], [14, 8]]), L.call([[10, 12], [14, 12]]), L.call([[10, 16], [14, 16]])],
		"brake": [["rrect", 4, 8, 20, 18, 3], L.call([[8, 13], [16, 13]])],
		"handbrake": [L.call([[6, 20], [17, 5]]), ["circle", 18, 4, 2.2], L.call([[3, 21], [11, 21]])],
		"bell": [L.call([[6, 17], [6, 11]]), ["line", _arc(12, 11, 6, 180, 360)], L.call([[18, 11], [18, 17]]), L.call([[4, 17], [20, 17]]), L.call([[10.5, 19.5], [13.5, 19.5]])],
		"phone": [["rrect", 6.5, 2.5, 17.5, 21.5, 2.5], L.call([[10.5, 18.5], [13.5, 18.5]])],
		"spirit": [["line", _arc(12, 10, 6, 180, 360) + [Vector2(18, 20), Vector2(16, 18), Vector2(14, 20), Vector2(12, 18), Vector2(10, 20), Vector2(8, 18), Vector2(6, 20), Vector2(6, 10)]]],
	}


## Draws a line icon centred at c, `size` units across.
static func icon(ci: CanvasItem, name: String, c: Vector2, size: float, col: Color, stroke := 1.6) -> void:
	if _icons.is_empty():
		_build_icons()
	var parts: Array = _icons.get(name, [])
	var k := size / 24.0
	var o := c - Vector2(12, 12) * k
	var w := maxf(1.0, stroke * k)
	for p in parts:
		match p[0]:
			"line":
				var pts := PackedVector2Array()
				for v in p[1]:
					pts.append(o + v * k)
				ci.draw_polyline(pts, col, w, true)
			"circle":
				ci.draw_arc(o + Vector2(p[1], p[2]) * k, p[3] * k, 0.0, TAU, 32, col, w, true)
			"dot":
				ci.draw_circle(o + Vector2(p[1], p[2]) * k, p[3] * k, col, true, -1.0, true)
			"rrect":
				var r := Rect2(o + Vector2(p[1], p[2]) * k, Vector2(p[3] - p[1], p[4] - p[2]) * k)
				rrect(ci, r, p[5] * k, Color(0, 0, 0, 0), col, w)


static func has_icon(name: String) -> bool:
	if _icons.is_empty():
		_build_icons()
	return _icons.has(name)


## Map place kinds (CityMap.add_spot) to icons and names.
const SPOT_ICON := {"home": "home", "deli": "deli", "jobs": "jobs", "gas": "gas", "clothes": "clothes", "police": "police", "market": "market",
	"ferry": "ferry", "ship": "ship", "power": "power", "bar": "bar", "race": "race", "mark": "mark", "garage": "garage", "showroom": "car"}


## A place on a map: dark disc with its icon. Selected: yellow ring and icon.
static func spot(ci: CanvasItem, kind: String, c: Vector2, r: float, alpha := 1.0, selected := false) -> void:
	disc(ci, c, r, Color(0.047, 0.055, 0.067, 0.88 * alpha))
	if selected:
		ring(ci, c, r, Color(YEL, alpha), 2.5)
	icon(ci, SPOT_ICON.get(kind, "pin"), c, r * 1.15, Color(YEL if selected or kind == "mark" else WHITE, 0.92 * alpha), 1.8)
