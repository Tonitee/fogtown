class_name GunIcons
## Small pixel silhouettes of the selected weapon for the HUD ammo corner.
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


static func size_of(id: String) -> Vector2:
	var rows: Array = ICONS.get(id, [])
	var w := 0
	for r in rows:
		w = maxi(w, (r as String).length())
	return Vector2(w, rows.size())


## Draws the icon with its bottom-right corner at `br`, with a 1 px drop shadow.
static func draw(canvas: CanvasItem, id: String, br: Vector2, col: Color) -> void:
	var rows: Array = ICONS.get(id, [])
	var origin := (br - size_of(id)).round()
	var shadow := Color(0, 0, 0, col.a * 0.6)
	for pass_i in 2:
		var c := shadow if pass_i == 0 else col
		var off := Vector2.ONE if pass_i == 0 else Vector2.ZERO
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
				canvas.draw_rect(Rect2(origin + off + Vector2(x0, y), Vector2(x - x0, 1)), c)
