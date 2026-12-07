class_name CarCareer
extends Node
## The detective's car career (Antonio, 2026-12-06): he's an amateur racer
## in a touring series of modified street cars. He never buys race cars:
## they come from race wins, or from his mechanic Max, who phones with a tip
## about a wreck rotting somewhere in the city. A wreck is rusty, beaten up
## and out of gas: buy a gas can at a gas station, pour it in (Car trunk /
## filler, scripts/vehicles/car.gd), and limp it to Max's yard yourself
## (no tow, Antonio 2026-12-06). Leave it in the yard and Max takes it in. Max
## restores it overnight in the colour you pick, then fits parts in stages
## (engine, tyres, brakes, suspension) that change how it drives, and you
## race it in the Touring Cup at the raceway (scripts/career/race_event.gd).
## Win the cup and the organisers hand you a car.
##
## Plan doc: https://claude.ai/artifact/B7SiadKaEXCGVR4jytLNVa
## All prices, times and lines are first guesses.
##
## State is saved in the save file's "career" section (save_state /
## load_state, group "save_state"); the cars it owns are left out of
## SaveGame's parked-car list (Car.career_id).

## A tip's wreck: how beaten up it is (Car.MAX_HEALTH 100) and the yard
## rectangle it counts as delivered in (x0, z0, x1, z1).
const LEAD_HEALTH := 45.0
const YARD_RECT := Rect2(318.0, 93.0, 36.0, 40.0)
const GARAGE_PIN := Vector3(355.5, 2.2, 127.5)   # the driveway
## Any car parked in the yard (Antonio, 2026-12-06): Max fixes it or fills
## the tank, grumbling the whole time. Repair a bit under the pump's $30
## from a wreck, gas the pump's $8 a tank.
const FIX_PRICE := 24
const FUEL_PRICE := 8
const GRUMBLES_FIX := [
	"I'M A RACE MECHANIC, NOT YOUR CORNER BODY SHOP. ...FINE. GIVE ME AN HOUR.",
	"WHO DRIVES LIKE THIS? NO, DON'T TELL ME. I DON'T WANT TO KNOW.",
	"THIS IS A RACE SHOP, DETECTIVE. ...BUT A JOB'S A JOB. HAND ME THE HAMMER.",
	"EVERY DENT IN THIS CITY ENDS UP IN MY YARD. UNBELIEVABLE.",
]
const GRUMBLES_FUEL := [
	"DO I LOOK LIKE A GAS STATION TO YOU? THERE'S ONE IN TOWN, YOU KNOW.",
	"GAS. HE COMES TO A RACE SHOP FOR GAS. ...HAND ME THE JERRY CAN.",
	"I'LL DO IT, BUT I'M CHARGING YOU FOR MY PATIENCE TOO.",
	"NEXT TIME FILL IT AT THE PUMP LIKE A NORMAL PERSON.",
]
const RESTORE_PRICE := 250
const REPAINT_PRICE := 80
const READY_HOUR := 8.0                    # restores are done the next morning
const CALL_HOUR := 14.0                    # Max phones in the afternoon
const PARTS := ["engine", "tyres", "brakes", "suspension"]
const PART_NAMES := {"engine": "ENGINE", "tyres": "TYRES", "brakes": "BRAKES", "suspension": "SUSPENSION"}
const PART_DETAIL := {
	"engine": ["street cams + twin carbs", "ported head + headers", "full race rebuild"],
	"tyres": ["sport tyres", "semi-slicks", "race slicks"],
	"brakes": ["sport pads", "vented discs", "four-pot calipers"],
	"suspension": ["lowering springs", "gas dampers", "coilovers + anti-roll bars"],
}
const PART_PRICES := [120, 240, 400]
const PAINTS := [
	["TOURING RED", Color(0.62, 0.12, 0.1)],
	["RACING WHITE", Color(0.84, 0.83, 0.78)],
	["MIDNIGHT BLUE", Color(0.13, 0.2, 0.38)],
	["BRITISH GREEN", Color(0.12, 0.3, 0.2)],
	["SUNSHINE YELLOW", Color(0.82, 0.66, 0.14)],
	["GUNMETAL", Color(0.28, 0.3, 0.32)],
]

## Max's tips, in the order he calls with them. Positions are world x/z.
## "near" is how the waypoint names it.
const TIPS := [
	{"id": "saloon", "name": "SALOON", "kit": "car", "paint": Color(0.46, 0.4, 0.3), "lot": true,
		"lines": ["DETECTIVE, IT'S MAX. LISTEN.",
			"THERE'S AN OLD SALOON ROTTING ON A LOT DOWNTOWN. NOBODY'S CLAIMED IT IN YEARS.",
			"SOLID SHELL UNDER THAT RUST. THE TANK'S DRY, SO BRING A GAS CAN.",
			"DRIVE HER OVER TO MY YARD AND I'LL MAKE HER A RACE CAR."],
		"where": "A LOT DOWNTOWN"},
	{"id": "convertible", "name": "CONVERTIBLE", "kit": "sports", "paint": Color(0.3, 0.32, 0.36),
		"pos": Vector3(196.0, 0.0, 96.0), "yaw": 2.3,
		"lines": ["MAX AGAIN. GOT ANOTHER ONE FOR YOU.",
			"A CONVERTIBLE, LEFT UNDER THE TREES IN THE PARK BY THE RACEWAY.",
			"SOMEBODY'S LOVE ONCE. NO GAS IN HER EITHER. FILL A CAN AND DRIVE HER HERE."],
		"where": "THE PARK BY THE RACEWAY"},
]
## The Touring Cup champion's car.
const PRIZE_CAR := {"id": "cup_saloon", "name": "CUP SALOON", "kit": "car", "paint": Color(0.84, 0.83, 0.78),
	"tune": {"engine": 2, "tyres": 2, "brakes": 1, "suspension": 2}}

## id -> {id, name, kit, paint, tune, state ("lead", "shop", "restoring",
## "ready"), bay (yard index or -1), ready_day, xform (ready cars), fuel,
## health, new_paint (chosen at restore)}
var cars := {}
var nodes := {}                            # id -> Car in the world
var tip_i := 0                             # next tip Max will phone about
var call_day := 1                          # ...on this day, at CALL_HOUR
var cup_round := 1
var cup_points := {}                       # driver name -> points this cup
var cups_won := 0

var garage: MaxGarage
var race: RaceEvent
var _player: Node3D
var _hud: Node
var _lot_spot := Transform3D()
var _calls: Array = []                     # queued calls: [{lines, after}]
var _call: Dictionary = {}                 # the call on the line now
var _call_t := 0.0
var _line_i := 0
var _ring: AudioStreamPlayer
var _overlay: Overlay
var _page := "main"
var _page_car := ""                        # the car a sub-page is about
var _loaded := false
var _delivering := ""


func _ready() -> void:
	add_to_group("car_career")
	add_to_group("save_state")
	add_to_group("trackers")
	garage = MaxGarage.new()
	add_child(garage)
	race = RaceEvent.new()
	race.career = self
	add_child(race)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_overlay = Overlay.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)
	_ring = AudioStreamPlayer.new()
	_ring.stream = _ring_tone()
	_ring.volume_db = -8.0
	_ring.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_ring)
	_pick_lot()
	# no save loaded: a fresh career (load_state runs later if there is one)
	call_deferred("_late_start")


func _late_start() -> void:
	race.circuit = get_tree().get_first_node_in_group("race_circuit") as RaceCircuit
	if not _loaded:
		_spawn_all()


## The downtown lot for the first tip: the vacant lot (main.gd) closest to
## 70 m from the spawn corner, so it's a short drive but out of sight.
func _pick_lot() -> void:
	var main := get_parent()
	var lots: Array = main.get("vacant_lots") if main.get("vacant_lots") != null else []
	var best := Vector3(-60.0, 0, 36.0)
	var best_d := INF
	for p in lots:
		var d := absf((p as Vector3).length() - 70.0)
		if d < best_d:
			best_d = d
			best = p
	_lot_spot = Transform3D(Basis(Vector3.UP, 0.25), best + Vector3(4.6, 0.0, 0.0))


func _tip(id: String) -> Dictionary:
	for t in TIPS:
		if t.id == id:
			return t
	return {}


func _tip_xform(t: Dictionary) -> Transform3D:
	if t.get("lot", false):
		return _lot_spot
	return Transform3D(Basis(Vector3.UP, t.yaw), t.pos)


# --- cars in the world ------------------------------------------------------------
func car_node(id: String) -> Car:
	var c: Car = nodes.get(id)
	return c if is_instance_valid(c) else null


func ready_cars() -> Array:
	var out := []
	for id in cars:
		if cars[id].state == "ready":
			out.append(cars[id])
	return out


## A touring class number from the parts: stock saloon 100.
func rating(c: Dictionary) -> int:
	var t: Dictionary = c.tune
	var base: int = {"sports": 120, "hyper": 190, "aero": 150, "gt": 160}.get(c.kit, 100)
	return base + int(t.engine) * 12 + int(t.tyres) * 9 + int(t.brakes) * 5 + int(t.suspension) * 6


## A car bought at the supercar store (scripts/world/supercar_store.gd): it's
## yours from now on, parked where the store left it.
func add_bought_car(kit: String, car_name: String, paint: Color, xf: Transform3D) -> void:
	var n := 1
	while cars.has("buy_%s_%d" % [kit, n]):
		n += 1
	var c := {"id": "buy_%s_%d" % [kit, n], "name": car_name, "kit": kit, "paint": paint, "state": "ready",
		"tune": {"engine": 0, "tyres": 0, "brakes": 0, "suspension": 0}, "bay": -1, "bought": true,
		"xform": xf, "fuel": 1.0, "health": Car.MAX_HEALTH}
	cars[c.id] = c
	_spawn(c)


## Cars that may enter the Touring Cup: the restored street cars and the
## cup's own prize, not showroom supercars.
func touring_cars() -> Array:
	return ready_cars().filter(func(c): return not c.get("bought", false))


func _spawn_all() -> void:
	for id in cars:
		_spawn(cars[id])


func _spawn(c: Dictionary) -> Car:
	# the same car moves on through its states (the player may be looking
	# right at it), unless it never existed or changed body
	var car := car_node(c.id)
	if car and car.kit != c.kit:
		car.queue_free()
		car = null
	if car == null:
		car = Car.new(c.paint, c.kit)
		car.career_id = c.id
		get_parent().add_child(car)
	car.paint = c.paint
	car.velocity = Vector3.ZERO
	var xf: Transform3D
	match c.state:
		"lead":
			xf = c.get("xform", _tip_xform(_tip(c.id)))
		"shop", "restoring":
			xf = MaxGarage.bay_transform() if _bay_free_for(c.id) else MaxGarage.yard_transform(_yard_bay(c))
		_:
			xf = c.get("xform", MaxGarage.yard_transform(_yard_bay(c)))
	car.global_transform = xf
	car._home = MaxGarage.yard_transform(_yard_bay(c)) if c.state == "ready" else xf
	car.apply_tune(c.tune)
	car.trunk = c.get("trunk", []).duplicate(true)
	if c.state == "lead":
		car.fuel = float(c.get("fuel", 0.0))
		car.health = clampf(float(c.get("health", LEAD_HEALTH)), 1.0, Car.MAX_HEALTH)
		car.call_deferred("_update_smoke")
	elif c.state == "ready":
		car.fuel = float(c.get("fuel", 0.8))
		car.health = clampf(float(c.get("health", Car.MAX_HEALTH)), 1.0, Car.MAX_HEALTH)
		car.call_deferred("_update_smoke")
	car.call_deferred("set_rusty", c.state != "ready")
	nodes[c.id] = car
	return car


## Only one car fits on the lift: the oldest one in the shop.
func _bay_free_for(id: String) -> bool:
	for k in cars:
		var o: Dictionary = cars[k]
		if o.state in ["shop", "restoring"]:
			return k == id
	return false


func _yard_bay(c: Dictionary) -> int:
	if int(c.get("bay", -1)) >= 0:
		return c.bay
	var used := []
	for k in cars:
		used.append(int(cars[k].get("bay", -1)))
	for i in MaxGarage.YARD_Z.size():
		if not used.has(i):
			c.bay = i
			return i
	c.bay = 0
	return 0


# --- the clock: calls and restores ---------------------------------------------------
func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		_hud = get_tree().get_first_node_in_group("hud")
		return
	# Max calls with the next tip once nothing's waiting on you
	if tip_i < TIPS.size() and not _lead_open() and _call.is_empty() and _calls.is_empty():
		if WorldClock.day > call_day or (WorldClock.day == call_day and WorldClock.hour() >= CALL_HOUR):
			_new_lead(TIPS[tip_i])
	# restores finish in the morning
	for id in cars:
		var c: Dictionary = cars[id]
		if c.state == "restoring" and (WorldClock.day > int(c.ready_day) or \
				(WorldClock.day == int(c.ready_day) and WorldClock.hour() >= READY_HOUR)):
			_finish_restore(c)
		elif c.state == "lead":
			_tick_lead(c)
	_tick_call(delta)


func _lead_open() -> bool:
	for id in cars:
		if cars[id].state in ["lead", "shop"]:
			return true
	return false


func _new_lead(t: Dictionary) -> void:
	tip_i += 1
	var c := {"id": t.id, "name": t.name, "kit": t.kit, "paint": t.paint, "state": "lead",
		"tune": {"engine": 0, "tyres": 0, "brakes": 0, "suspension": 0}, "bay": -1}
	cars[t.id] = c
	_spawn(c)
	phone(t.lines + ["I'LL PUT IT ON YOUR MAP."])


## A wreck on its way to Max: parked in his yard with nobody in it, Max
## takes it in. Wrecked on the way and left far behind: it turns up back
## where it was found (a guess, so the tip can't be lost).
func _tick_lead(c: Dictionary) -> void:
	var car := car_node(c.id)
	if car == null or _delivering != "":
		return
	var at := Vector2(car.global_position.x, car.global_position.z)
	if YARD_RECT.has_point(at) and car.driver == null and absf(car.speed) < 0.5 and not car.wrecked:
		if _player.get("vehicle") != null:
			return
		_delivering = c.id
		say("MAX: THERE SHE IS! LEAVE HER WITH ME, DETECTIVE. COME IN AND WE'LL TALK.")
		fade(func():
			_delivering = ""
			c.state = "shop"
			c.erase("xform")
			c.trunk = car.trunk.duplicate(true)
			_spawn(c), "MAX ROLLS IT INTO THE SHOP", 1.2)
	elif (car.wrecked or car.exploded) and car.driver == null \
			and _player.global_position.distance_to(car.global_position) > 80.0:
		c.erase("xform")
		c.erase("fuel")
		c.erase("health")
		c.trunk = []
		car.repair()
		_spawn(c)


func _finish_restore(c: Dictionary) -> void:
	c.state = "ready"
	c.paint = c.get("new_paint", c.paint)
	c.erase("xform")
	c.fuel = 1.0
	c.health = Car.MAX_HEALTH
	var car := _spawn(c)
	car.global_transform = MaxGarage.yard_transform(_yard_bay(c))
	car._home = car.global_transform
	car.repair()
	call_day = WorldClock.day + 1
	phone(["DETECTIVE! THE %s IS DONE." % c.name, "COME AND LOOK AT HER. SHE'S IN MY YARD."])


# --- phone ------------------------------------------------------------------------------
## Max calls: the phone rings for a couple of seconds, he talks (subtitles),
## he hangs up. Calls queue up behind one another.
func phone(lines: Array) -> void:
	_calls.append({"lines": lines})


func _tick_call(delta: float) -> void:
	if race.racing:
		# no calls in a race: one already ringing waits for the flag
		if _ring.playing:
			_ring.stop()
		_overlay.call_state = ""
		return
	if _call.is_empty():
		if _calls.is_empty() or _player.dead or race.racing:
			return
		_call = _calls.pop_front()
		_call_t = -2.4                           # ringing
		_line_i = -1
		_ring.play()
	_call_t += delta
	if _call_t < 0.0:
		_overlay.call_state = "ringing"
		if not _ring.playing:
			_ring.play()
		return
	if _ring.playing:
		_ring.stop()
	_overlay.call_state = "talking"
	var lines: Array = _call.lines
	if _line_i < 0 or _call_t > _line_len(lines[_line_i]):
		_line_i += 1
		_call_t = 0.0
		if _line_i >= lines.size():
			_call = {}
			_overlay.call_state = ""
			return
		say(lines[_line_i])


func _line_len(s: String) -> float:
	return 1.5 + s.length() * 0.06


static func _ring_tone() -> AudioStreamWAV:
	# a two-tone landline-style ring: 0.4 s on, 0.2 s off, twice, then a gap
	var rate := 22050
	var data := PackedByteArray()
	var n := int(rate * 2.4)
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var cyc := fmod(t, 1.2)
		var on := cyc < 0.4 or (cyc > 0.6 and cyc < 1.0)
		var v := 0.0
		if on:
			v = (sin(TAU * 440.0 * t) + sin(TAU * 480.0 * t)) * 0.22
			v = clampf(v * 1.6, -0.4, 0.4)
		data.encode_s16(i * 2, int(v * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


func say(text: String) -> void:
	if _hud and _hud.has_method("subtitle"):
		_hud.subtitle("MAX", text)


func message(text: String) -> void:
	if _hud and _hud.has_method("message"):
		_hud.message(text, Color(1.0, 0.75, 0.3))


func max_greeting() -> String:
	for id in cars:
		if cars[id].state == "shop":
			return "THERE SHE IS. TALK TO ME ABOUT THE %s." % cars[id].name
	if not ready_cars().is_empty():
		return "AFTERNOON, DETECTIVE. WANT TO MAKE IT FASTER?"
	return "DETECTIVE. NOTHING ON THE LIFT FOR YOU YET."


## Black fade out, run `then` while it's dark (with a caption), fade back in.
func fade(then: Callable, caption := "", hold := 1.0) -> void:
	var tw := create_tween()
	_overlay.caption = caption
	tw.tween_property(_overlay, "black", 1.0, 0.5)
	tw.tween_callback(then)
	tw.tween_interval(hold)
	tw.tween_property(_overlay, "black", 0.0, 0.6)


# --- trackers (HUD) -----------------------------------------------------------------
func tracker_lines() -> Array:
	var out := []
	for id in cars:
		var c: Dictionary = cars[id]
		match c.state:
			"lead":
				var car := car_node(id)
				if car and car.driver != null:
					out.append("DRIVE THE %s TO MAX'S GARAGE" % c.name)
				elif car and car.fuel <= 0.0:
					out.append("MAX'S TIP: A %s AT %s" % [c.name, _tip(c.id).where])
					if not _has_gas():
						out.append("OUT OF GAS: BUY A GAS CAN AT A GAS STATION")
					else:
						out.append("POUR THE GAS IN (LEFT REAR, BY THE FILLER)")
				else:
					out.append("DRIVE THE %s TO MAX'S GARAGE" % c.name)
			"shop":
				out.append("SEE MAX ABOUT THE %s" % c.name)
			"restoring":
				out.append("%s READY DAY %d, 8 AM" % [c.name, int(c.ready_day)])
	return out


## Holding a full gas can, or one is in the wreck's trunk.
func _has_gas() -> bool:
	if _player and _player.hands.held_id == "gas_can":
		return true
	for id in cars:
		var car := car_node(id)
		if car and cars[id].state == "lead":
			for e in car.trunk:
				if e.get("id", "") == "gas_can":
					return true
	return false


func _nearest_pump(from: Vector3) -> Node3D:
	var best: Node3D
	var best_d := INF
	for n in get_tree().get_nodes_in_group("interactables"):
		if n is GasPump:
			var d := from.distance_squared_to((n as Node3D).global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


func waypoints() -> Array:
	var out := []
	for id in cars:
		var c: Dictionary = cars[id]
		if c.state == "lead":
			var car := car_node(id)
			if car == null:
				continue
			if car.driver != null or car.fuel > 0.0:
				out.append({"pos": GARAGE_PIN, "label": "MAX'S"})
			if car.driver == null:
				out.append({"pos": car.global_position + Vector3(0, 1.6, 0), "label": "WRECK"})
			if car.fuel <= 0.0 and not _has_gas() and _player:
				var pump := _nearest_pump(_player.global_position)
				if pump:
					out.append({"pos": pump.global_position + Vector3(0, 2.0, 0), "label": "GAS"})
		elif c.state == "shop" and garage.max_npc and MaxGarage.is_open():
			out.append({"pos": garage.max_npc.global_position + Vector3(0, 2.2, 0), "label": "MAX"})
	return out


# --- Max's menu -----------------------------------------------------------------------
func menu_open_page() -> void:
	_page = "main"
	_page_car = ""


func menu_title() -> String:
	match _page:
		"paint":
			return "RESTORE THE " + cars[_page_car].name
		"repaint":
			return "REPAINT THE " + cars[_page_car].name
		"tune":
			return "PARTS FOR THE " + cars[_page_car].name
		"pick":
			return "WHICH CAR?"
	return "MAX'S GARAGE"


## Each entry carries "do" (what picking it does) for menu_pick.
func _rows() -> Array:
	var out := []
	match _page:
		"main":
			for id in cars:
				var c: Dictionary = cars[id]
				if c.state == "shop":
					out.append({"name": "RESTORE THE " + c.name, "detail": "strip, weld, rebuild, paint. ready tomorrow 8 AM",
						"price": RESTORE_PRICE, "affordable": _player.cash >= RESTORE_PRICE, "do": ["paint", id]})
				elif c.state == "restoring":
					out.append({"name": "THE " + c.name, "detail": "in the shop till day %d, 8 AM" % int(c.ready_day),
						"price": 0, "affordable": false, "status": "IN THE SHOP", "do": []})
			for car in _yard_cars():
				var nm := _car_label(car)
				var fix := ceili((1.0 - car.health / Car.MAX_HEALTH) * FIX_PRICE - 0.01)
				if fix > 0:
					out.append({"name": "FIX UP THE " + nm, "detail": "%d%% damaged, parked in the yard" % roundi(100.0 - car.health),
						"price": fix, "affordable": _player.cash >= fix, "do": ["fix", car]})
				var gas := ceili((1.0 - car.fuel) * FUEL_PRICE - 0.01)
				if gas > 0:
					out.append({"name": "FILL UP THE " + nm, "detail": "tank %d%%" % roundi(car.fuel * 100.0),
						"price": gas, "affordable": _player.cash >= gas, "do": ["fuel", car]})
			if not ready_cars().is_empty():
				out.append({"name": "PARTS AND TUNING", "detail": "engine, tyres, brakes, suspension",
					"price": 0, "affordable": true, "status": ">", "status_col": UIKit.WHITE, "do": ["pick", "tune"]})
				out.append({"name": "REPAINT A CAR", "detail": "any colour on the chart",
					"price": REPAINT_PRICE, "affordable": _player.cash >= REPAINT_PRICE, "do": ["pick", "repaint"]})
			if out.is_empty():
				out.append({"name": "NOTHING ON THE LIFT", "detail": "I'll call you when I hear of a car",
					"price": 0, "affordable": false, "status": "—", "do": []})
		"pick":
			for c in ready_cars():
				out.append({"name": "THE " + c.name, "detail": "rating %d" % rating(c), "price": 0, "affordable": true,
					"status": ">", "status_col": UIKit.WHITE, "do": [_page_car, c.id]})
		"paint", "repaint":
			var price := RESTORE_PRICE if _page == "paint" else REPAINT_PRICE
			for p in PAINTS:
				var same: bool = _page == "repaint" and (p[1] as Color).is_equal_approx(cars[_page_car].paint)
				var row := {"name": p[0], "price": price, "affordable": _player.cash >= price and not same,
					"swatch": p[1], "do": ["paint_pick", p[1]]}
				if same:
					row.status = "NOW"
				out.append(row)
		"tune":
			var c: Dictionary = cars[_page_car]
			for part in PARTS:
				var stage := int(c.tune[part])
				if stage >= 3:
					out.append({"name": "%s  STAGE 3" % PART_NAMES[part], "detail": PART_DETAIL[part][2], "price": 0,
						"affordable": false, "status": "MAXED", "do": []})
				else:
					var price: int = PART_PRICES[stage]
					out.append({"name": "%s  STAGE %d" % [PART_NAMES[part], stage + 1], "detail": PART_DETAIL[part][stage],
						"price": price, "affordable": _player.cash >= price, "do": ["part", part]})
	return out


func menu_entries() -> Array:
	var rows := _rows()
	for i in rows.size():
		rows[i].key = str(i + 1) if not rows[i].do.is_empty() else "-"
	return rows


func menu_footer() -> String:
	match _page:
		"tune":
			var c: Dictionary = cars[_page_car]
			return "RATING %d  ·  ENGINE %d  TYRES %d  BRAKES %d  SUSP %d" % [rating(c), c.tune.engine, c.tune.tyres, c.tune.brakes, c.tune.suspension]
		"paint":
			return "PICK A COLOUR. SHE'LL BE READY TOMORROW AT 8."
	return "OPEN 7 AM TO 9 PM"


func menu_hints() -> Array:
	if _page == "main":
		return [["E", "LEAVE"]]
	return [["BACKSPACE", "BACK"], ["E", "LEAVE"]]


func menu_back() -> bool:
	if _page == "main":
		return false
	_page = "main"
	_page_car = ""
	return true


func menu_pick(i: int) -> void:
	var rows := _rows()
	if i >= rows.size() or rows[i].do.is_empty():
		return
	var row: Dictionary = rows[i]
	var d: Array = row.do
	match d[0]:
		"paint":
			_page = "paint"
			_page_car = d[1]
		"pick":
			_page = "pick"
			_page_car = d[1]                         # what we'll do with the car
		"tune", "repaint":
			_page = d[0]
			_page_car = d[1]
		"fix", "fuel":
			var car: Car = d[1]
			if not is_instance_valid(car):
				return
			if not row.affordable:
				say("NO MONEY, NO SERVICE. EVEN FOR YOU.")
				return
			_player.add_cash(-int(row.price))
			Sfx.play(_player, "register", null, -8.0)
			var grumble: Array = GRUMBLES_FIX if d[0] == "fix" else GRUMBLES_FUEL
			var line: String = grumble[randi() % grumble.size()]
			if car.career_id != "" and d[0] == "fix":
				line = "YOU'RE RACING HER, NOT DEMOLISHING HER. ...LEAVE IT TO ME."
			fade(func():
				if not is_instance_valid(car):
					return
				if d[0] == "fix":
					car.repair()
				else:
					car.fuel = 1.0, "MAX GETS TO WORK, MUTTERING", 0.8)
			say(line)
		"paint_pick":
			if not row.affordable:
				say("THAT'S MORE THAN YOU'VE GOT, KID." if _player.cash < int(row.price) else "SHE'S ALREADY THAT COLOUR.")
				return
			var c: Dictionary = cars[_page_car]
			_player.add_cash(-int(row.price))
			Sfx.play(_player, "register", null, -8.0)
			if _page == "paint":
				c.new_paint = d[1]
				c.state = "restoring"
				c.ready_day = WorldClock.day + 1 if WorldClock.hour() >= READY_HOUR else WorldClock.day
				say("%s. GOOD CHOICE. COME BACK IN THE MORNING." % row.name)
			else:
				c.paint = d[1]
				var car := car_node(c.id)
				if car:
					car.paint = c.paint
					car.set_rusty(false)
				say("FRESH PAINT. DON'T SCRATCH IT.")
			_page = "main"
			_page_car = ""
		"part":
			if not row.affordable:
				say("COME BACK WHEN YOU'VE GOT THE MONEY.")
				return
			var c: Dictionary = cars[_page_car]
			_player.add_cash(-int(row.price))
			Sfx.play(_player, "register", null, -8.0)
			c.tune[d[1]] = int(c.tune[d[1]]) + 1
			var car := car_node(c.id)
			if car:
				car.apply_tune(c.tune)
			say(_part_line(d[1], int(c.tune[d[1]])))
		_:
			# from the "pick" page: d = [what, car id]
			_page = d[0]
			_page_car = d[1]


## Cars standing in Max's yard he can work on: anything not driven, not
## a wreck still waiting to be restored.
func _yard_cars() -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group("cars"):
		var car := n as Car
		if car == null or car.driver != null or car.rusty or car.exploded or car.autopilot != null:
			continue
		if YARD_RECT.has_point(Vector2(car.global_position.x, car.global_position.z)):
			out.append(car)
	return out


func _car_label(car: Car) -> String:
	if car.career_id != "" and cars.has(car.career_id):
		return cars[car.career_id].name
	return "CONVERTIBLE" if car.kit == "sports" else "SALOON"


func _part_line(part: String, stage: int) -> String:
	match part:
		"engine":
			return ["", "THAT'LL WAKE HER UP.", "LISTEN TO THAT. MUSIC.", "THAT'S A RACE ENGINE NOW. TREAT HER RIGHT."][stage]
		"tyres":
			return "MORE RUBBER ON THE ROAD. SHE'LL HOLD THE CORNERS."
		"brakes":
			return "NOW YOU CAN BRAKE LATER THAN THE OTHER GUY."
	return "SITS LOWER, ROLLS LESS. YOU'LL FEEL IT IN THE ESSES."


# --- touring cup --------------------------------------------------------------------
func cup_add_points(name: String, pts: int) -> void:
	cup_points[name] = int(cup_points.get(name, 0)) + pts


func cup_standings_line() -> String:
	if cup_points.is_empty():
		return "4 CARS · POINTS 10 / 6 / 4 / 3 · CHAMPION WINS A CAR"
	var names := cup_points.keys()
	names.sort_custom(func(a, b): return cup_points[a] > cup_points[b])
	var parts := []
	for n in names:
		parts.append("%s %d" % [n, cup_points[n]])
	return "STANDINGS  " + "  ·  ".join(parts)


func cup_round_done() -> void:
	if cup_round < 3:
		cup_round += 1
		return
	# the cup is over: champion?
	var best := ""
	var best_p := -1
	for n in cup_points:
		if int(cup_points[n]) > best_p:
			best_p = cup_points[n]
			best = n
	cup_round = 1
	cup_points.clear()
	if best == "YOU":
		cups_won += 1
		if not cars.has(PRIZE_CAR.id):
			var c := {"id": PRIZE_CAR.id, "name": PRIZE_CAR.name, "kit": PRIZE_CAR.kit, "paint": PRIZE_CAR.paint,
				"tune": PRIZE_CAR.tune.duplicate(), "state": "ready", "bay": -1, "fuel": 1.0}
			cars[c.id] = c
			_spawn(c)
		phone(["CHAMPION! I HEARD IT ON THE RADIO, KID!", "THE ORGANISERS LEFT YOUR PRIZE IN MY YARD. A CUP SALOON, ALREADY PREPARED.",
			"A NEW CUP STARTS WHENEVER YOU'RE READY."])
	else:
		phone(["TOUGH CUP. %s TOOK IT." % best, "NEW CUP, NEW CHANCE. LET'S MAKE YOUR CAR FASTER."])


# --- save ----------------------------------------------------------------------------
func save_state(cfg: ConfigFile) -> void:
	var list := []
	for id in cars:
		var c: Dictionary = cars[id].duplicate(true)
		var car := car_node(id)
		if car:
			c.trunk = car.trunk.duplicate(true)
		if car and c.state == "lead" and not (car.wrecked or car.exploded):
			c.xform = car.global_transform
			c.fuel = car.fuel
			c.health = car.health
		if car and c.state == "ready":
			c.xform = car._home if (car.wrecked or car.exploded) else car.global_transform
			c.fuel = car.fuel if not car.wrecked else 0.4
			c.health = car.health if not car.wrecked else Car.MAX_HEALTH
			if race.racing and car == race._player_car:
				c.xform = Transform3D(Basis(Vector3.UP, -PI / 2), RaceEvent.PARK)
		list.append(c)
	cfg.set_value("career", "cars", list)
	cfg.set_value("career", "tip_i", tip_i)
	cfg.set_value("career", "call_day", call_day)
	cfg.set_value("career", "cup_round", cup_round)
	cfg.set_value("career", "cup_points", cup_points)
	cfg.set_value("career", "cups_won", cups_won)


func load_state(cfg: ConfigFile) -> void:
	_loaded = true
	cars.clear()
	for c in cfg.get_value("career", "cars", []):
		cars[c.id] = c
	tip_i = int(cfg.get_value("career", "tip_i", 0))
	call_day = int(cfg.get_value("career", "call_day", 1))
	cup_round = int(cfg.get_value("career", "cup_round", 1))
	cup_points = cfg.get_value("career", "cup_points", {})
	cups_won = int(cfg.get_value("career", "cups_won", 0))
	for id in nodes:
		if is_instance_valid(nodes[id]):
			nodes[id].queue_free()
	nodes.clear()
	_spawn_all()


## Phone card (top centre) and the black fade.
class Overlay extends Control:
	var call_state := "":
		set(v):
			call_state = v
			queue_redraw()
	var black := 0.0:
		set(v):
			black = v
			queue_redraw()
	var caption := ""
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if call_state != "":
			queue_redraw()

	func _draw() -> void:
		var size := UIKit.begin(self)
		if call_state != "":
			var w := 300.0
			var r := Rect2(size.x * 0.5 - w * 0.5, 24, w, 64)
			UIKit.rrect(self, r, 14.0, Color(0.03, 0.035, 0.045, 0.82))
			var pulse := 0.5 + 0.5 * sin(_t * 10.0) if call_state == "ringing" else 1.0
			UIKit.disc(self, r.position + Vector2(36, 32), 18.0, Color(UIKit.CASH, 0.5 + 0.5 * pulse))
			UIKit.icon(self, "talk", r.position + Vector2(36, 32), 22, UIKit.WHITE, 1.8)
			UIKit.text(self, r.position + Vector2(66, 30), "MAX", 28, UIKit.WHITE, -1, 600, 3)
			UIKit.text(self, r.position + Vector2(66, 54), "CALLING..." if call_state == "ringing" else "ON THE LINE", 20, UIKit.DIM, -1, 600, 3)
		if black > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.016, black))
			if caption != "" and black > 0.5:
				UIKit.text(self, size * 0.5 + Vector2(0, 10), caption, 34, Color(1, 1, 1, (black - 0.5) * 1.8), 0, 600, 5)
		UIKit.end(self)
