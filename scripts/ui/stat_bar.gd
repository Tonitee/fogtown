class_name StatBar
## A thin, minimal stat bar, shared by the HUD's stat-up line and the
## character screen: a faint track and a fill. Draw it in UIKit's fine
## units. fill and old are 0..1; the part between them (just gained) is
## drawn in yellow, and `glow` (0..1) lights up the tip while a point goes in.

const COL_TRACK := Color(1, 1, 1, 0.14)
const COL_FILL := Color(1, 1, 1, 0.78)


static func draw(ci: CanvasItem, r: Rect2, fill: float, old := -1.0, alpha := 1.0, glow := 0.0, col := COL_FILL) -> void:
	if old < 0.0:
		old = fill
	fill = clampf(fill, 0.0, 1.0)
	old = clampf(minf(old, fill), 0.0, 1.0)
	var w := r.size.x
	var rad := r.size.y / 2.0
	UIKit.rrect(ci, r, rad, Color(COL_TRACK, COL_TRACK.a * alpha))
	if fill > 0.0:
		UIKit.rrect(ci, Rect2(r.position, Vector2(maxf(r.size.y, w * fill), r.size.y)), rad, Color(UIKit.YEL, alpha))
	if old > 0.0:
		UIKit.rrect(ci, Rect2(r.position, Vector2(maxf(r.size.y, w * old), r.size.y)), rad, Color(col, col.a * alpha))
	if glow > 0.0 and fill > 0.0:
		var tip := Vector2(r.position.x + w * fill, r.position.y + rad)
		UIKit.disc(ci, tip, r.size.y * 2.5, Color(UIKit.YEL, alpha * glow * 0.35))
		UIKit.disc(ci, tip, r.size.y * 1.2, Color(1, 0.95, 0.75, alpha * glow))
