class_name RaidReport
extends Control
## The police report at the end of a raid (design "Hideout raids", Rating at
## the end): shown once you walk out of a cleared hideout. The game pauses;
## E, Enter, Space, a click or a tap closes it.
## Rating: GHOST (never spotted), CLEAN (spotted, no alarm), LOUD (alarm).

const NOTE := {
	"GHOST": "Never spotted. In and out like you were never there.",
	"CLEAN": "Spotted, but nobody reached the alarm.",
	"LOUD": "The alarm went off. The whole building came for you.",
}

static var open := false

var _r := {}
var _t := 0.0
var _armed := false                # the key that opened nothing yet: close on a fresh press
var _overlay: Control


func _ready() -> void:
	add_to_group("raid_report")
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(BlurBackdrop.new(0.75, 3.5))
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_report)
	add_child(_overlay)


static func rating_color(r: String) -> Color:
	match r:
		"GHOST": return UIKit.SPIRIT
		"CLEAN": return UIKit.CASH
	return UIKit.RED


func show_report(r: Dictionary) -> void:
	if open:
		return
	_r = r
	_t = 0.0
	_armed = false
	open = true
	visible = true
	size = get_viewport_rect().size
	get_tree().paused = true
	Stats.count("raids")
	Sfx.play(self, "swap", null, -6.0)
	_overlay.queue_redraw()


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	get_tree().paused = false


func _process(delta: float) -> void:
	if not open:
		return
	_t += delta
	_overlay.queue_redraw()


func _input(event: InputEvent) -> void:
	if not open:
		return
	var press := false
	var release := false
	if event is InputEventKey and event.physical_keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		press = event.pressed and not event.echo
		release = not event.pressed
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		press = event.pressed
		release = not event.pressed
	elif event is InputEventScreenTouch:
		press = event.pressed
		release = not event.pressed
	else:
		return
	get_viewport().set_input_as_handled()
	# close on the release of a press made while the report was up (so the
	# same E doesn't open a door behind it), and not in its first half second
	if press and _t > 0.5:
		_armed = true
	elif release and _armed:
		close()


func _draw_report() -> void:
	if not open:
		return
	var o := _overlay
	var size := UIKit.begin(o)
	var w := minf(1500.0, size.x - 200.0)
	var h := minf(980.0, size.y - 60.0)
	var x0 := (size.x - w) * 0.5
	var y0 := (size.y - h) * 0.5
	var a := clampf(_t * 4.0, 0.0, 1.0)
	UIKit.rrect(o, Rect2(x0, y0, w, h), 18.0, Color(UIKit.DARK, 0.88 * a), Color(1, 1, 1, 0.08 * a), 2.0)
	var x := x0 + 70.0
	var y := y0 + 90.0
	UIKit.text(o, Vector2(x, y), "POLICE REPORT", 26, Color(UIKit.DIM, a), -1, 600, 6)
	UIKit.text(o, Vector2(x0 + w - 70, y), "DAY %d" % int(_r.get("day", 0)), 26, Color(UIKit.DIM, a), 1, 600, 4)
	y += 80.0
	UIKit.text(o, Vector2(x, y), "RAID: " + str(_r.get("name", "")), 56, Color(UIKit.WHITE, a), -1, 600, 4)
	y += 40.0
	o.draw_rect(Rect2(x, y, w - 140.0, 2.0), Color(1, 1, 1, 0.12 * a))
	# the rating, stamped in after a beat
	var rating: String = _r.get("rating", "LOUD")
	var rc := rating_color(rating)
	var sa := clampf((_t - 0.35) * 5.0, 0.0, 1.0)
	var sc := 1.0 + (1.0 - sa) * 0.6
	var stamp_c := Vector2(x0 + w - 330.0, y + 190.0)
	o.draw_set_transform(stamp_c / UIKit.K, -0.06, Vector2.ONE * sc / UIKit.K)
	var sw := UIKit.width(rating, 110, 600, 12) + 90.0
	UIKit.rrect(o, Rect2(-sw * 0.5, -95, sw, 170), 14.0, Color(rc, 0.08 * sa), Color(rc, 0.9 * sa), 6.0)
	UIKit.text(o, Vector2(0, UIKit.mid(-10, 110)), rating, 110, Color(rc, sa), 0, 600, 12, 0.0)
	UIKit.begin(o)
	UIKit.text(o, Vector2(stamp_c.x, stamp_c.y + 140), NOTE.get(rating, ""), 22, Color(UIKit.TEXT, sa), 0, 500, 1)
	var best: String = _r.get("best", "")
	if best != "" and best != rating:
		UIKit.text(o, Vector2(stamp_c.x, stamp_c.y + 180), "BEST HERE: " + best, 22, Color(rating_color(best), 0.8 * sa), 0, 600, 3)
	# the numbers
	y += 90.0
	var rows := [
		["ARRESTED", "%d of %d" % [int(_r.arrests), maxi(int(_r.crew), int(_r.arrests) + int(_r.kills))], UIKit.WHITE],
		["KILLED", str(int(_r.kills)), UIKit.WHITE],
		["TIMES SPOTTED", str(int(_r.spotted)), UIKit.WHITE],
		["ALARM", "RAISED" if _r.alarm else "NEVER RAISED", UIKit.RED if _r.alarm else UIKit.CASH],
		["REINFORCEMENTS", "%d CARS" % int(_r.reinforced) if int(_r.reinforced) > 0 else "NONE", UIKit.WHITE],
		["TIME INSIDE", _clock(float(_r.time)), UIKit.WHITE],
	]
	for i in rows.size():
		var ry := y + i * 56.0
		UIKit.text(o, Vector2(x, ry), rows[i][0], 26, Color(UIKit.DIM, a), -1, 600, 3)
		UIKit.text(o, Vector2(x + 520, ry), rows[i][1], 30, Color(rows[i][2], a), 1, 600, 2)
	y += rows.size() * 56.0 + 30.0
	o.draw_rect(Rect2(x, y - 30, w - 140.0, 2.0), Color(1, 1, 1, 0.12 * a))
	UIKit.text(o, Vector2(x, y + 20), "SEIZED", 26, Color(UIKit.DIM, a), -1, 600, 6)
	var seized := []
	seized.append("$%s CASH" % _money(int(_r.cash)))
	if int(_r.guns) > 0:
		seized.append("%d GUN%s" % [int(_r.guns), "" if int(_r.guns) == 1 else "S"])
	if int(_r.ammo) > 0:
		seized.append("%d AMMO BOX%s" % [int(_r.ammo), "" if int(_r.ammo) == 1 else "ES"])
	for e in _r.evidence:
		seized.append(str(e))
	UIKit.text(o, Vector2(x + 200, y + 20), "   ".join(seized), 28, Color(UIKit.WHITE, a), -1, 600, 2)
	y += 70.0
	UIKit.text(o, Vector2(x, y + 20), "ARREST BONUS", 26, Color(UIKit.DIM, a), -1, 600, 6)
	UIKit.text(o, Vector2(x + 200 + 140, y + 20), "+$%s" % _money(int(_r.bonus)), 28, Color(UIKit.CASH, a), 1, 600, 2)
	UIKit.text(o, Vector2(x + 380, y + 20), "($%d A HEAD, PAID AS YOU MADE THEM)" % Hideout.ARREST_BONUS, 22, Color(UIKit.FAINT, a), -1, 500, 2)
	var lead: String = _r.get("lead", "")
	if lead != "":
		y += 70.0
		UIKit.text(o, Vector2(x, y + 20), "NEXT LEAD", 26, Color(UIKit.DIM, a), -1, 600, 6)
		UIKit.text(o, Vector2(x + 200, y + 20), lead, 28, Color(UIKit.YEL, a), -1, 600, 2)
	if _t > 0.5:
		UIKit.hints(o, x, y0 + h - 80, [["E", "CONTINUE"]] if not TouchControls.active else [["", "TAP TO CONTINUE"]])
	UIKit.end(o)


static func _clock(s: float) -> String:
	var t := int(s)
	return "%d:%02d" % [t / 60, t % 60]


static func _money(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
