class_name WorldClock
extends Node
## Time of day for the city's routines (the Harbor neighbours keep hours).
## One game day lasts DAY_LENGTH real seconds, the same as the contractor's
## job day (scripts/life/daily_jobs.gd). The game starts at START_HOUR.
## F8 jumps an hour ahead (a test key). Sleeping in the apartment's bed
## (scripts/world/bed.gd) skips ahead with skip().
## Day length, start hour and the F8 key are first guesses for review.

signal jumped

const DAY_LENGTH := 20.0 * 60.0
const START_HOUR := 8.0
const MINUTES_PER_SECOND := 1440.0 / DAY_LENGTH

## Minutes since midnight (0 .. 1440), and the day count.
static var minutes := START_HOUR * 60.0
static var day := 1


func _ready() -> void:
	add_to_group("world_clock")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	minutes = START_HOUR * 60.0
	day = 1


func _process(delta: float) -> void:
	_advance(delta * MINUTES_PER_SECOND)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F8:
		_advance(60.0)
		jumped.emit()
		var hud := get_tree().get_first_node_in_group("hud")
		if hud and hud.has_method("message"):
			hud.message("TIME  " + text(), Color(0.8, 0.8, 0.7))


## Jumps `m` game minutes ahead (sleeping): the city's routines catch up,
## and the contractor's job day moves on by the same time.
func skip(m: float) -> void:
	_advance(m)
	var jobs := get_tree().get_first_node_in_group("daily_jobs")
	if jobs and jobs.has_method("skip"):
		jobs.skip(m / MINUTES_PER_SECOND)
	jumped.emit()


## Game minutes from now until the clock next reads `h` o'clock (0 .. 1440).
static func minutes_until(h: float) -> float:
	return fposmod(h * 60.0 - minutes, 1440.0)


func _advance(m: float) -> void:
	minutes += m
	while minutes >= 1440.0:
		minutes -= 1440.0
		day += 1


static func hour() -> float:
	return minutes / 60.0


## "18:05"
static func text() -> String:
	var m := int(minutes)
	return "%02d:%02d" % [m / 60, m % 60]


## True if the clock is inside [from_h, to_h); the span may wrap past midnight.
static func between(from_h: float, to_h: float) -> bool:
	var h := hour()
	if from_h <= to_h:
		return h >= from_h and h < to_h
	return h >= from_h or h < to_h


## Game minutes since from_h (0 .. 1440), counting across midnight.
static func since(from_h: float) -> float:
	return fposmod(minutes - from_h * 60.0, 1440.0)
