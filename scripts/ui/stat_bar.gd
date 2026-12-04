class_name StatBar
## A stat bar in ten notches, shared by the HUD's stat-up card and the
## character screen. fill and old are 0..1; the part between them (just
## gained) is drawn brighter.

const COL_EMPTY := Color(0.16, 0.15, 0.14)
const COL_FILL := Color(0.85, 0.66, 0.24)
const COL_NEW := Color(1.0, 0.92, 0.62)
const NOTCHES := 10


static func draw(ci: CanvasItem, r: Rect2, fill: float, old := -1.0, alpha := 1.0) -> void:
	if old < 0.0:
		old = fill
	var gap := 1.0
	var seg := (r.size.x - gap * (NOTCHES - 1)) / NOTCHES
	ci.draw_rect(Rect2(r.position - Vector2.ONE, r.size + Vector2(2, 2)), Color(0, 0, 0, 0.6 * alpha))
	for i in NOTCHES:
		var x0 := roundf(r.position.x + i * (seg + gap))
		var x1 := roundf(r.position.x + i * (seg + gap) + seg)
		var cell := Rect2(x0, r.position.y, x1 - x0, r.size.y)
		ci.draw_rect(cell, Color(COL_EMPTY, alpha))
		# how much of this notch is filled, and how much of that is new
		var lo := float(i) / NOTCHES
		var f := clampf((fill - lo) * NOTCHES, 0.0, 1.0)
		var o := clampf((old - lo) * NOTCHES, 0.0, 1.0)
		if f > 0.0:
			ci.draw_rect(Rect2(cell.position, Vector2(roundf(cell.size.x * f), cell.size.y)), Color(COL_NEW, alpha))
		if o > 0.0:
			ci.draw_rect(Rect2(cell.position, Vector2(roundf(cell.size.x * minf(o, f)), cell.size.y)), Color(COL_FILL, alpha))
		# a darker bottom row gives each notch a little depth
		ci.draw_rect(Rect2(cell.position + Vector2(0, cell.size.y - 1), Vector2(cell.size.x, 1)), Color(0, 0, 0, 0.35 * alpha))
