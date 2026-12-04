class_name StatBar
## A thin, minimal stat bar, shared by the HUD's stat-up line and the
## character screen: a faint track and a gold fill. fill and old are 0..1;
## the part between them (just gained) is drawn brighter, and `glow` (0..1)
## lights up the tip while a point is being added.

const COL_TRACK := Color(1, 1, 1, 0.14)
const COL_FILL := Color(0.9, 0.7, 0.26)
const COL_NEW := Color(1.0, 0.94, 0.7)


static func draw(ci: CanvasItem, r: Rect2, fill: float, old := -1.0, alpha := 1.0, glow := 0.0) -> void:
	if old < 0.0:
		old = fill
	fill = clampf(fill, 0.0, 1.0)
	old = clampf(minf(old, fill), 0.0, 1.0)
	var w := r.size.x
	# a 1 px shadow keeps it readable over the bright city
	ci.draw_rect(Rect2(r.position + Vector2(0, 1), r.size), Color(0, 0, 0, 0.45 * alpha))
	ci.draw_rect(r, Color(COL_TRACK, COL_TRACK.a * alpha))
	var old_px := roundf(w * old)
	var fill_px := roundf(w * fill)
	if old_px > 0.0:
		ci.draw_rect(Rect2(r.position, Vector2(old_px, r.size.y)), Color(COL_FILL, alpha))
	if fill_px > old_px:
		ci.draw_rect(Rect2(r.position + Vector2(old_px, 0), Vector2(fill_px - old_px, r.size.y)), Color(COL_NEW, alpha))
	if glow > 0.0 and fill_px > 0.0:
		# a bright tip that flares and fades, 1 px taller than the bar
		var tip := Rect2(r.position.x + fill_px - 2, r.position.y - 1, 3, r.size.y + 2)
		ci.draw_rect(tip, Color(COL_NEW, alpha * glow))
		ci.draw_rect(tip.grow_individual(3, 0, 0, 0), Color(COL_NEW, alpha * glow * 0.25))
