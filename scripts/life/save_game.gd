class_name SaveGame
extends Node
## The whole game's progress in one file, user://save.cfg (the page's
## local storage in a browser): where you are, cash, health and hunger,
## guns, ammo and medkits, food in your hand, the clock and the day, the
## contractor's jobs, the parked cars (where you left them, fuel, damage),
## guns lying in the street, the neighbours' errands and the kill count.
## Stats (scripts/life/stats.gd), clothes (scripts/life/wardrobe.gd) and
## settings (scripts/ui/game_settings.gd) keep their own files as before.
##
## Saves by itself: every AUTOSAVE_EVERY seconds, a moment after cash
## changes (buying, jobs, pickups), when the pause menu opens, and when the
## tab is hidden or the window closes. NEW GAME in the pause menu wipes it.
##
## How main.gd uses it: SaveGame.open() first, apply_clock() right after the
## clock is made (so the city's routines start at the saved time), and once
## the world is built, add a SaveGame node (it puts everything else back).
## Things that don't come back on purpose: enemies (they reset as on
## respawn), traffic, bikes (back at their docks), cash and food dropped in
## the street. In a car or on a bike when it saved: you're back on foot next
## to it.

const PATH := "user://save.cfg"
const VERSION := 1
const AUTOSAVE_EVERY := 30.0
const SOON := 1.5                 # seconds after a cash change

static var _cfg: ConfigFile       # the save read at the start of this scene, or null

var player: Node3D
var _t := 0.0
var _soon := -1.0
var _pause_was_open := false


## Reads the save, if there is one. Call before building the world.
static func open() -> void:
	_cfg = null
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK and int(cfg.get_value("meta", "version", 0)) >= 1:
		_cfg = cfg


static func has_save() -> bool:
	return _cfg != null


## The clock and day, straight after the WorldClock is added.
static func apply_clock() -> void:
	if _cfg == null:
		return
	WorldClock.minutes = clampf(float(_cfg.get_value("clock", "minutes", WorldClock.minutes)), 0.0, 1439.9)
	WorldClock.day = maxi(int(_cfg.get_value("clock", "day", 1)), 1)


## Wipes the progress (save, stats, clothes; settings stay) and starts over.
static func new_game(tree: SceneTree) -> void:
	for p in [PATH, Stats.PATH, Wardrobe.PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	Stats.reset()
	Wardrobe.reset()
	_cfg = null
	# Writing a file makes the browser commit the deletions to its storage.
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", 0)
	cfg.save(PATH)
	tree.reload_current_scene()


func _ready() -> void:
	add_to_group("save_game")
	process_mode = Node.PROCESS_MODE_ALWAYS
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D
	if _cfg != null:
		_apply_world()
	if player and player.has_signal("cash_changed"):
		player.cash_changed.connect(func(_a): _soon = SOON)
	var jobs := get_tree().get_first_node_in_group("daily_jobs")
	if jobs:
		jobs.changed.connect(func(): _soon = SOON)
	if OS.has_feature("web"):
		_hook_page_hide()


func _process(delta: float) -> void:
	var paused := get_tree().paused
	# The pause menu opening is the usual last thing before closing the tab.
	if paused and not _pause_was_open:
		save_now()
	_pause_was_open = paused
	if paused:
		return
	_t += delta
	if _soon >= 0.0:
		_soon -= delta
		if _soon < 0.0:
			save_now()
	if _t >= AUTOSAVE_EVERY:
		save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		save_now()


# --- browser: save when the tab is hidden or closed ------------------------------------
var _js_hidden: JavaScriptObject


func _hook_page_hide() -> void:
	_js_hidden = JavaScriptBridge.create_callback(func(_args): save_now())
	var window := JavaScriptBridge.get_interface("window")
	var document := JavaScriptBridge.get_interface("document")
	if window:
		window.addEventListener("pagehide", _js_hidden)
	if document:
		document.addEventListener("visibilitychange", _js_hidden)


# --- writing --------------------------------------------------------------------------
func save_now() -> void:
	_t = 0.0
	_soon = -1.0
	if player == null or not is_instance_valid(player):
		return
	# Dead: keep the last save; the next one comes after waking up at home.
	if player.get("dead"):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	cfg.set_value("meta", "saved_at", int(Time.get_unix_time_from_system()))
	cfg.set_value("clock", "minutes", snappedf(WorldClock.minutes, 0.01))
	cfg.set_value("clock", "day", WorldClock.day)
	_write_player(cfg)
	_write_jobs(cfg)
	_write_cars(cfg)
	_write_ground_guns(cfg)
	_write_neighbours(cfg)
	# anything else that keeps its own state (the race circuit's best lap)
	for n in get_tree().get_nodes_in_group("save_state"):
		n.save_state(cfg)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and "_kills" in hud:
		cfg.set_value("hud", "kills", hud._kills)
	cfg.save(PATH)
	Stats.save()


func _write_player(cfg: ConfigFile) -> void:
	var p := player
	var pos: Vector3 = p.global_position
	var car: Car = p.vehicle if p.vehicle else p._boarding
	if car and is_instance_valid(car):
		pos = car.to_global(Car.DOOR) + Vector3(0, 0.1, 0)     # on foot by the driver's door
	elif p.bike:
		pos.y = (p.bike as Node3D).global_position.y + 0.1
	cfg.set_value("player", "position", pos)
	cfg.set_value("player", "yaw", p.facing())
	cfg.set_value("player", "health", p.health)
	cfg.set_value("player", "fullness", p.fullness)
	cfg.set_value("player", "cash", p.cash)
	cfg.set_value("player", "suppressor", 2 if p.suppressed else (1 if p.has_suppressor else 0))
	cfg.set_value("player", "current", p.current)
	var slots := []
	for s in p.weapons:
		var d: Dictionary = s.data
		var out := {"id": d.get("id", "")}
		for k in ["mag", "reserve", "count"]:
			if s.has(k):
				out[k] = s[k]
		slots.append(out)
	cfg.set_value("player", "weapons", slots)
	var hands: FoodHands = p.hands
	if hands.holding() and hands.held_id != "":
		cfg.set_value("player", "food", hands.held_id)
		cfg.set_value("player", "bites", hands.bites_left)


func _write_jobs(cfg: ConfigFile) -> void:
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs == null:
		return
	cfg.set_value("jobs", "day", jobs.day)
	cfg.set_value("jobs", "day_left", jobs.day_left)
	var list := []
	for j in jobs.jobs:
		var out := {}
		for k in ["kind", "title", "where", "detail", "reward", "pos", "yaw", "size", "status"]:
			if j.has(k):
				out[k] = j[k]
		if j.kind == "crew" and j.status == DailyJobs.Status.ACTIVE:
			var left := 0
			for g in j.crew:
				if is_instance_valid(g) and not g.dead:
					left += 1
			out.left = left
		list.append(out)
	cfg.set_value("jobs", "list", list)


func _write_cars(cfg: ConfigFile) -> void:
	var list := []
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		if car == null or car.traffic_owned or car.career_id != "":
			continue
		var entry := {"home": car._home.origin, "fuel": car.fuel, "health": car.health,
			"xform": car.global_transform, "trunk": car.trunk.duplicate(true)}
		if car.wrecked or car.exploded:
			# What the tow truck would do: back where it was parked, fixed.
			entry.xform = car._home
			entry.health = Car.MAX_HEALTH
			entry.fuel = maxf(car.fuel, 0.4)
		list.append(entry)
	cfg.set_value("world", "cars", list)


func _write_ground_guns(cfg: ConfigFile) -> void:
	var list := []
	for n in get_tree().get_nodes_in_group("interactables"):
		var g := n as WeaponPickup
		if g and not g.is_queued_for_deletion() and g.mag + g.reserve > 0:
			list.append({"id": g.gun_id, "mag": g.mag, "reserve": g.reserve, "pos": g.global_position})
	cfg.set_value("world", "ground_guns", list)


func _write_neighbours(cfg: ConfigFile) -> void:
	var done := {}
	for n in get_tree().get_nodes_in_group("neighbours"):
		if "_errand_done_day" in n and n._errand_done_day >= 0:
			done[n.id] = n._errand_done_day
	cfg.set_value("world", "errands_done", done)


# --- reading --------------------------------------------------------------------------
func _apply_world() -> void:
	_read_cars()
	_read_jobs()
	_read_ground_guns()
	_read_neighbours()
	for n in get_tree().get_nodes_in_group("save_state"):
		n.load_state(_cfg)
	_read_player()
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and "_kills" in hud:
		hud._kills = int(_cfg.get_value("hud", "kills", 0))
	# The city's routines and the sky catch up with the saved time.
	var clock := get_tree().get_first_node_in_group("world_clock")
	if clock:
		clock.jumped.emit()


func _read_player() -> void:
	var p := player
	if p == null or not _cfg.has_section("player"):
		return
	p.cash = maxi(int(_cfg.get_value("player", "cash", p.cash)), 0)
	var sup := int(_cfg.get_value("player", "suppressor", 0))
	p.has_suppressor = sup > 0
	p.suppressed = sup > 1
	p._apply_suppressor()
	p.health = clampf(float(_cfg.get_value("player", "health", p.health)), 1.0, p.MAX_HEALTH)
	p.fullness = clampf(float(_cfg.get_value("player", "fullness", p.fullness)), 0.0, p.MAX_FULLNESS)
	var slots: Array = _cfg.get_value("player", "weapons", [])
	var cur := int(_cfg.get_value("player", "current", 0))
	if slots.size() == 4:
		# before the holster / slings (2026-12-07): gun, gun, medkit, fists.
		# Each gun goes to a slot it fits; a second handgun can't, so it's left out.
		var guns: Array = [slots[0], slots[1]]
		var cur_id: String = slots[cur].get("id", "") if cur >= 0 and cur < 4 else ""
		slots = [{"id": ""}, {"id": ""}, {"id": ""}, slots[2], slots[3]]
		for g in guns:
			for i in Weapons.slots_for(g.get("id", "")):
				if slots[i].id == "":
					slots[i] = g
					break
		cur = Weapons.SLOT_FISTS
		for i in slots.size():
			if cur_id != "" and slots[i].get("id", "") == cur_id:
				cur = i
	if slots.size() == p.weapons.size():
		for i in slots.size():
			var s: Dictionary = slots[i]
			var id: String = s.get("id", "")
			if Weapons.BY_ID.has(id) and i in Weapons.slots_for(id):
				var data: Dictionary = Weapons.BY_ID[id]
				p.weapons[i] = {"data": data, "mag": clampi(int(s.get("mag", 0)), 0, data.mag_size),
					"reserve": clampi(int(s.get("reserve", 0)), 0, data.max_reserve)}
			elif id == "medkit" and i == Weapons.SLOT_HEAL:
				p.weapons[i] = {"data": Weapons.MEDKIT, "count": maxi(int(s.get("count", 0)), 0)}
			elif id == "fists" and i == Weapons.SLOT_FISTS:
				p.weapons[i] = {"data": Weapons.FISTS}
			elif i in Weapons.GUN_SLOTS:
				p.weapons[i] = {"data": {}}
	if cur < 0 or cur >= p.weapons.size() or not p.slot_usable(cur):
		cur = p._first_gun()
	p.current = -1
	p._select(cur, true)
	var food: String = _cfg.get_value("player", "food", "")
	if food != "" and Food.MENU.has(food) and p.hands.hold(food):
		p.hands.bites_left = clampi(int(_cfg.get_value("player", "bites", 1)), 1, Food.MENU[food].bites)
	var pos = _cfg.get_value("player", "position", null)
	if pos is Vector3 and pos.y > -5.0:
		p.teleport(pos, float(_cfg.get_value("player", "yaw", 0.0)))


func _read_jobs() -> void:
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs == null or not _cfg.has_section("jobs"):
		return
	var list: Array = _cfg.get_value("jobs", "list", [])
	if list.size() != DailyJobs.SLOTS:
		return
	jobs.day = maxi(int(_cfg.get_value("jobs", "day", 1)), 1)
	jobs.day_left = clampf(float(_cfg.get_value("jobs", "day_left", DailyJobs.DAY_LENGTH)), 0.1, DailyJobs.DAY_LENGTH)
	jobs.jobs = []
	for saved in list:
		var j: Dictionary = (saved as Dictionary).duplicate()
		var left := int(j.get("left", j.get("size", 0)))
		j.erase("left")
		j.crew = []
		jobs.jobs.append(j)
		if j.status != DailyJobs.Status.ACTIVE:
			continue
		if j.kind == "crew":
			if left <= 0:
				j.status = DailyJobs.Status.DONE      # already paid the frame they went down
				continue
			j.size = left                              # only the ones still standing come back
			jobs._spawn_crew(j)
		else:
			jobs._spawn_drop(j)
	jobs.changed.emit()


func _read_cars() -> void:
	var list: Array = _cfg.get_value("world", "cars", [])
	if list.is_empty():
		return
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		if car == null or car.traffic_owned or car.career_id != "":
			continue
		for e in list:
			if (e.home as Vector3).distance_to(car._home.origin) < 0.5:
				car.global_transform = e.xform
				car.fuel = clampf(float(e.fuel), 0.0, 1.0)
				car.health = clampf(float(e.health), 1.0, Car.MAX_HEALTH)
				car.trunk = e.get("trunk", []).duplicate(true)
				car._update_smoke()
				break


func _read_ground_guns() -> void:
	for g in _cfg.get_value("world", "ground_guns", []):
		if Weapons.BY_ID.has(g.id):
			var p := WeaponPickup.spawn(self, g.id, int(g.mag), int(g.reserve), g.pos + Vector3(0, 0.3, 0))
			p.global_position = g.pos


func _read_neighbours() -> void:
	var done: Dictionary = _cfg.get_value("world", "errands_done", {})
	for n in get_tree().get_nodes_in_group("neighbours"):
		if done.has(n.id) and "_errand_done_day" in n:
			n._errand_done_day = int(done[n.id])
