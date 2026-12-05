class_name Bed
extends Node3D
## The apartment's bed. E at its side opens a small menu: sleep until
## MORNING (07:00), AFTERNOON (13:00), NIGHT (21:00) or DAWN (05:00).
## He walks to the bed, sits on the edge and lies down; the screen goes dark
## while the clock runs on to that hour, then he wakes, sits up and gets out
## of bed. Sleeping heals you fully and you wake a little hungrier.
##
## Put this node at the middle of the bed's footprint, local +X toward the
## headboard and the side you get in from along -Z (Apartment does this).
## Guesses for review: the four hours, needing at least an hour to sleep,
## full health on waking, SLEEP_HUNGER (a third of the waking rate).

const TIMES := [["MORNING", 7.0], ["AFTERNOON", 13.0], ["NIGHT", 21.0], ["DAWN", 5.0]]
const MIN_SLEEP := 60.0              # game minutes: closer than this to an hour = greyed out
## Fullness lost per game hour asleep. Awake you lose about 7 an hour
## (player.gd HUNGER_RATE at 50 real seconds per game hour); asleep the body
## burns about a third of that.
const SLEEP_HUNGER := 2.3
const FADE := 1.4
const TICK_TIME := 2.6               # the clock running on in the dark

## Where he stands to get in (local), his back to the bed.
var stand := Vector3(0.03, 0.0, -0.86)
## The area at the bed's side the prompt shows in (local x and z ranges).
var reach_x := Vector2(-1.2, 0.9)
var reach_z := Vector2(-2.0, -0.55)

var player: Node3D
var menu_open := false
var sleeping := false

var _overlay: SleepOverlay
var _hud: Node


func _ready() -> void:
	add_to_group("interactables")
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_overlay = SleepOverlay.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.add_child(_overlay)


func _process(_delta: float) -> void:
	if menu_open and (player == null or not _in_reach(player)):
		close_menu()


func _in_reach(p: Node3D) -> bool:
	var l := to_local(p.global_position)
	return l.x > reach_x.x and l.x < reach_x.y and l.z > reach_z.x and l.z < reach_z.y and absf(l.y) < 1.0


## The prompt sits over the near side of the bed.
func interact_anchor() -> Vector3:
	return to_global(Vector3(0.0, 0.95, -0.45))


# --- interactable --------------------------------------------------------------
func interact_prompt(p: Node3D) -> String:
	player = p
	if menu_open or sleeping or not _in_reach(p):
		return ""
	return "E  SLEEP"


func interact(p: Node3D) -> void:
	player = p
	if p.hands.holding():
		_message("FINISH YOUR FOOD FIRST")
		return
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	menu_open = false
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return "SLEEP UNTIL"


func menu_footer() -> String:
	return "NOW %s" % WorldClock.text()


## [{key, name, status, affordable}] for the HUD's menu list.
func menu_entries() -> Array:
	var out := []
	for i in TIMES.size():
		var m := WorldClock.minutes_until(TIMES[i][1])
		var ok := m >= MIN_SLEEP
		var status := "%02d:00   %d H" % [int(TIMES[i][1]), roundi(m / 60.0)] if ok else "NOW"
		out.append({"key": str(i + 1), "name": TIMES[i][0], "price": 0, "status": status, "affordable": ok})
	return out


func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_choose(event.physical_keycode - KEY_1)
		KEY_E, KEY_BACKSPACE:
			close_menu()
		_:
			return false
	return true


func _choose(i: int) -> void:
	var m := WorldClock.minutes_until(TIMES[i][1])
	if m < MIN_SLEEP:
		return
	close_menu()
	sleep_until(TIMES[i][1])


# --- the night -----------------------------------------------------------------
## Lies down, sleeps until `hour` o'clock (fades out and in), gets up.
func sleep_until(hour: float) -> void:
	if sleeping or player == null:
		return
	var d := global_basis * Vector3(0, 0, -1)
	var down: float = player.bed_lie_down(to_global(stand), atan2(-d.x, -d.z))
	if down < 0.0:
		return
	sleeping = true
	var from := WorldClock.minutes
	var span := WorldClock.minutes_until(hour)
	_overlay.minutes = from
	var tw := create_tween()
	tw.tween_interval(down + 0.8)
	tw.tween_property(_overlay, "alpha", 1.0, FADE).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(t: float): _overlay.minutes = from + span * t, 0.0, 1.0, TICK_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): _wake(hour))
	tw.tween_interval(0.5)
	tw.tween_property(_overlay, "alpha", 0.0, FADE).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.9)
	tw.tween_callback(func():
		var up: float = player.bed_get_up()
		get_tree().create_timer(up).timeout.connect(func(): sleeping = false))


## In the dark: the clock jumps on, the body heals and gets hungrier.
func _wake(hour: float) -> void:
	var span := WorldClock.minutes_until(hour)
	if span > 1440.0 - MIN_SLEEP:
		span = 0.0               # the clock already ran past the hour while he lay down
	var clock := get_tree().get_first_node_in_group("world_clock")
	if clock:
		clock.skip(span)
	var hours := span / 60.0
	player.health = player.MAX_HEALTH
	player.fullness = maxf(player.fullness - SLEEP_HUNGER * hours, 0.0)
	var text := "SLEPT %d H.  %s" % [roundi(hours), WorldClock.text()]
	if player.fullness < player.HUNGRY:
		_message(text + "  WOKE UP HUNGRY", UIKit.FOOD)
	else:
		_message(text)


func _message(text: String, color := Color(0.85, 0.85, 0.8)) -> void:
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	if _hud and _hud.has_method("message"):
		_hud.message(text, color)


## Black screen with the clock running on while he sleeps.
class SleepOverlay extends Control:
	var alpha := 0.0:
		set(v):
			alpha = v
			queue_redraw()
	var minutes := 0.0:
		set(v):
			minutes = v
			queue_redraw()

	func _draw() -> void:
		if alpha <= 0.0:
			return
		var size := UIKit.begin(self)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.016, alpha))
		var a := clampf(alpha * 2.0 - 1.0, 0.0, 1.0)
		if a > 0.0:
			var m := int(fposmod(minutes, 1440.0))
			var c := size / 2.0
			UIKit.text(self, Vector2(c.x, c.y + 20), "%02d:%02d" % [m / 60, m % 60], 120, Color(1, 1, 1, 0.9 * a), 0, 600, 4)
			UIKit.text(self, Vector2(c.x, c.y + 90), "SLEEPING", 26, Color(1, 1, 1, 0.5 * a), 0, 600, 6)
		UIKit.end(self)
