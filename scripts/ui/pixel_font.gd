class_name PixelFont
## A 3x5 bitmap font drawn with rectangles, so HUD text stays crisp at the
## game's 480x270 internal resolution. Uppercase, digits and a few symbols.

const W := 3
const H := 5

const GLYPHS := {
	"A": "010101111101101", "B": "110101110101110", "C": "011100100100011",
	"D": "110101101101110", "E": "111100110100111", "F": "111100110100100",
	"G": "011100101101011", "H": "101101111101101", "I": "111010010010111",
	"J": "001001001101010", "K": "101101110101101", "L": "100100100100111",
	"M": "101111111101101", "N": "110101101101101", "O": "010101101101010",
	"P": "110101110100100", "Q": "010101101110011", "R": "110101110101101",
	"S": "011100010001110", "T": "111010010010010", "U": "101101101101111",
	"V": "101101101101010", "W": "101101111111101", "X": "101101010101101",
	"Y": "101101010010010", "Z": "111001010100111",
	"0": "111101101101111", "1": "010110010010111", "2": "110001010100111",
	"3": "110001010001110", "4": "101101111001001", "5": "111100110001110",
	"6": "011100111101111", "7": "111001010010010", "8": "111101111101111",
	"9": "111101111001110",
	"/": "001001010100100", ":": "000010000010000", "-": "000000111000000",
	".": "000000000000010", "!": "010010010000010", "+": "000010111010000",
	"'": "010010000000000", "?": "110001010000010", "%": "101001010100101",
	"<": "001010100010001", ">": "100010001010100", "(": "010100100100010",
	")": "010001001001010", "$": "011100010001110", ",": "000000000010100",
	" ": "000000000000000",
}


static func width(text: String, scale := 1) -> int:
	return maxi(text.length() * (W + 1) - 1, 0) * scale


static func draw(ci: CanvasItem, text: String, pos: Vector2, color: Color, scale := 1, shadow := true) -> void:
	if shadow:
		_draw(ci, text, pos + Vector2(scale, scale), Color(0, 0, 0, color.a * 0.8), scale)
	_draw(ci, text, pos, color, scale)


static func draw_centered(ci: CanvasItem, text: String, center_x: float, y: float, color: Color, scale := 1, shadow := true) -> void:
	draw(ci, text, Vector2(roundf(center_x - width(text, scale) / 2.0), y), color, scale, shadow)


static func _draw(ci: CanvasItem, text: String, pos: Vector2, color: Color, scale: int) -> void:
	var x := pos.x
	for ch in text.to_upper():
		var g: String = GLYPHS.get(ch, GLYPHS["?"])
		if ch == "$":
			# an S with the stroke poking out top and bottom
			ci.draw_rect(Rect2(x + scale, pos.y - scale, scale, scale), color)
			ci.draw_rect(Rect2(x + scale, pos.y + 5 * scale, scale, scale), color)
		for i in 15:
			if g[i] == "1":
				ci.draw_rect(Rect2(x + (i % 3) * scale, pos.y + (i / 3) * scale, scale, scale), color)
		x += (W + 1) * scale
