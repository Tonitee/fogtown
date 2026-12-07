class_name Stats
## The detective's stats. They grow by doing, not by spending points:
## sprinting and cycling build Agility, punching and hauling build Strength,
## landing shots builds Shooting, time behind the wheel builds Driving,
## talking and trading builds Charm, and dealing with the city's spirits and
## secrets builds Wits. Each goes 0 to 100; the bar on the character screen
## has ten notches and the HUD shows a small card each time a stat goes up
## a whole point. Saved to user://stats.cfg (local storage in the browser).
##
## Every number here is a first guess, tuned so a stat maxes out in roughly
## 10 to 15 hours of doing that thing (the game plan's pacing target), and
## gains shrink a little as a stat gets higher.

const PATH := "user://stats.cfg"
const MAX := 100.0

## Order on the character screen. Each: name, how it grows, what it does.
const LIST := ["agility", "strength", "shooting", "driving", "charm", "wits"]
const INFO := {
	"agility": {"name": "AGILITY", "grow": "SPRINT, JUMP, RIDE BIKES", "does": "SPRINT SPEED"},
	"strength": {"name": "STRENGTH", "grow": "LAND PUNCHES, CARRY LOADS", "does": "PUNCH DAMAGE"},
	"shooting": {"name": "SHOOTING", "grow": "HIT TARGETS, HEADSHOTS", "does": "STEADIER AIM, LESS KICK"},
	"driving": {"name": "DRIVING", "grow": "DRIVE CARS, NO CRASHING", "does": "SHARPER STEERING"},
	"charm": {"name": "CHARM", "grow": "TALK TO PEOPLE, BUY, HELP", "does": "SOON: BETTER PRICES"},
	"wits": {"name": "WITS", "grow": "SPIRITS, TIPS, COLD CASES", "does": "SOON: SENSE SPIRITS"},
}

## Per-action gains (stat points, before the high-level slowdown).
const GAIN := {
	"sprint_m": 0.004,        # agility per metre sprinted (250 m = +1 at first)
	"jump": 0.03,             # agility
	"bike_m": 0.0025,         # agility per metre pedalled
	"punch": 0.25,            # strength per punch that lands
	"carry": 0.6,             # strength per load delivered (parcels, bags)
	"hit": 0.08,              # shooting per bullet hit
	"headshot": 0.25,         # shooting, on top of the hit
	"kill": 0.3,              # shooting (gun) or strength (fists)
	"drive_m": 0.0015,        # driving per metre driven (about 670 m = +1)
	"crash": -0.15,           # driving: hard crashes cost a little
	"race": 1.0,              # driving, a touring race finished
	"talk": 0.3,              # charm per conversation (one per person per hour)
	"buy": 0.15,              # charm per purchase
	"job": 0.5,               # charm, a job finished for someone
	"spirit": 1.5,            # wits per spirit put down
	"lore": 0.4,              # wits: stories, tips, cold cases
}

## Life totals for the character screen.
const TOTALS := ["run_m", "drive_m", "bike_m", "shots", "hits", "headshots", "kills", "punches", "meals", "jobs", "talks"]

static var values := {}          # stat -> 0..100 (float)
static var totals := {}          # counters (run_m, drive_m, ...)
static var _loaded := false
static var _dirty := false
static var _save_t := 0.0
static var _talked := {}         # person -> "day:hour" of the last chat that counted


static func load_stats() -> void:
	if _loaded:
		return
	_loaded = true
	for s in LIST:
		values[s] = 0.0
	for t in TOTALS:
		totals[t] = 0.0
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for s in LIST:
			values[s] = clampf(float(cfg.get_value("stats", s, 0.0)), 0.0, MAX)
		for t in TOTALS:
			totals[t] = maxf(float(cfg.get_value("totals", t, 0.0)), 0.0)


## New game: back to zero (the file is deleted by SaveGame.new_game).
static func reset() -> void:
	_loaded = false
	_dirty = false
	_talked = {}
	values = {}
	totals = {}


static func save() -> void:
	load_stats()
	var cfg := ConfigFile.new()
	for s in LIST:
		cfg.set_value("stats", s, snappedf(values[s], 0.001))
	for t in TOTALS:
		cfg.set_value("totals", t, snappedf(totals[t], 0.01))
	cfg.save(PATH)
	_dirty = false
	_save_t = 0.0


## Called every frame by the player: small, frequent gains (metres run) are
## written out at most every 20 seconds.
static func tick(delta: float) -> void:
	if not _dirty:
		return
	_save_t += delta
	if _save_t > 20.0:
		save()


static func value(stat: String) -> float:
	load_stats()
	return values.get(stat, 0.0)


## 0..1, for effects: how far along a stat is.
static func frac(stat: String) -> float:
	return value(stat) / MAX


## 1.0 at zero, 1.0 + bonus at the top.
static func mult(stat: String, bonus: float) -> float:
	return 1.0 + bonus * frac(stat)


## Raise (or lower) a stat. A whole-point step shows the HUD card and saves.
static func gain(stat: String, amount: float) -> void:
	load_stats()
	if not values.has(stat) or amount == 0.0:
		return
	var before: float = values[stat]
	if amount > 0.0:
		amount *= 1.0 - 0.5 * before / MAX      # half as fast near the top
	var after := clampf(before + amount, 0.0, MAX)
	values[stat] = after
	_dirty = true
	if floori(after) > floori(before):
		save()
		var hud := _hud()
		if hud and hud.has_method("stat_up"):
			hud.stat_up(stat, before, after)


static func count(total: String, amount := 1.0) -> void:
	load_stats()
	totals[total] = totals.get(total, 0.0) + amount
	_dirty = true


## Charm from talking counts once per person per in-game hour, so you
## can't farm it by mashing the same line.
static func talked(person: String, amount := -1.0) -> void:
	var stamp := "%d:%d" % [WorldClock.day, int(WorldClock.hour())]
	count("talks")
	if _talked.get(person, "") == stamp:
		return
	_talked[person] = stamp
	gain("charm", GAIN.talk if amount < 0.0 else amount)


static func _hud() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group("hud") if tree else null
