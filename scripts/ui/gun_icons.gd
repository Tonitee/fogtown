class_name GunIcons
## Small solid pixel silhouettes of the weapons (wheel, ammo corner, gun cards).
## One HUD pixel per "#", muzzle pointing right.

const ICONS := {
	"pistol": [
		"..############",
		".#############",
		".####..#......",
		".########.....",
		".####.........",
		".####.........",
		"####..........",
		"####..........",
	],
	"shotgun": [
		".........#####................",
		"##.......#####################",
		"#####...######################",
		"##############...#######......",
		"##########.#.....#######......",
		"#######..##...................",
		"####..........................",
	],
	"smg": [
		"......#.........#...",
		"...################.",
		"#.##################",
		"####################",
		"#..#######.##.......",
		"#....#.##..##.......",
		".....####..##.......",
		"......###..##.......",
		"......###...##......",
	],
	"sniper": [
		"..........##########...........",
		"...........#......#............",
		"#.......#######################",
		"####...###########.............",
		"##########.##..................",
		"########...#...................",
		"#####..........................",
	],
	"fists": [
		".##.##.#.",
		"#########",
		"#########",
		"#.#.#.###",
		"#########",
		".#######.",
		"..#####..",
	],
	"medkit": [
		"...###...",
		"#########",
		"####.####",
		"###...###",
		"####.####",
		"#########",
		"#########",
	],
}


static func has(id: String) -> bool:
	return ICONS.has(id)


static func size_of(id: String) -> Vector2:
	var rows: Array = ICONS.get(id, [])
	var w := 0
	for r in rows:
		w = maxi(w, (r as String).length())
	return Vector2(w, rows.size())


## Draws the icon centred at c with each icon pixel `cell` units wide (UIKit's
## fine units: 4.0 = one game pixel), over a dark copy one cell down-right so it
## reads on any background. Solid pixels, no outline strokes.
static func draw(canvas: CanvasItem, id: String, c: Vector2, cell: float, col: Color) -> void:
	var rows: Array = ICONS.get(id, [])
	var origin := c - size_of(id) * cell / 2.0
	var shadow := Color(0, 0, 0, col.a * 0.7)
	for pass_i in 2:
		var pc := shadow if pass_i == 0 else col
		var off := Vector2.ONE * cell * 0.5 if pass_i == 0 else Vector2.ZERO
		for y in rows.size():
			var row: String = rows[y]
			var x := 0
			while x < row.length():
				if row[x] != "#":
					x += 1
					continue
				var x0 := x          # one rect per run of filled pixels
				while x < row.length() and row[x] == "#":
					x += 1
				canvas.draw_rect(Rect2(origin + off + Vector2(x0, y) * cell, Vector2(x - x0, 1) * cell), pc)
