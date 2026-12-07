extends Control
## Combat HUD in the clean style (UIKit): drawn sharp over the 480x270 game:
## crosshair that opens with spread, hit markers, health, ammo, damage
## direction arrows, enemy health bars, kill feed and the death screen.
## Life sim: cash, a fullness line under health, what's in your hand,
## E prompts, the deli order menu and NPC subtitles.

const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_RED := Color(0.9, 0.18, 0.15)
const COL_GREEN := Color(0.36, 0.78, 0.3)
const COL_PANEL := Color(0.05, 0.05, 0.06, 0.55)
const COL_FOOD := Color(0.86, 0.6, 0.22)
const COL_CASH := Color(0.62, 0.8, 0.5)

var player: Node3D
var respawn_in := 0.0          # set by main while the death screen shows
var show_start := true         # title screen until the first click
var show_debug := false        # F3: input debug line

var _hit := 0.0
var _hit_kill := false
var _hit_head := false
var _hurt := 0.0
var _chill := 0.0
var _arrows: Array = []        # [{pos, t}]
var _feed: Array = []          # [{text, t, color}]
var _kills := 0
var _shown_health := 100.0
var _t := 0.0
var _sub_speaker := ""
var _sub_text := ""
var _sub_t := 0.0
var _cash_flash := 0.0
## Cash and the kill count stay hidden until they change, while you're
## buying something, or while the weapon wheel is open; these fade them.
const COUNTER_HOLD := 3.0       # seconds a change keeps the counter up (guess)
var _cash_t := 0.0
var _kills_t := 0.0
var _cash_a := 0.0
var _kills_a := 0.0
var _fps_t := 0.0
var _fps := 0
## Rounds shown in the magazine: counts up a round at a time after a
## reload instead of jumping, so you see the bullets go in.
var _shown_mag := 0.0
var _shown_slot := -1
## Health and fullness only show when they're low (LOW_AT of max); these
## fade them in and out instead of popping.
const LOW_AT := 0.3
var _health_a := 0.0
var _food_a := 0.0
var _hp_latched := false
var _food_latched := false
## Stat-up cards (top right), one at a time: [{stat, from, to, t}].
const STAT_CARD_TIME := 3.2
var _stat_cards: Array = []


func setup(p: Node3D) -> void:
	add_to_group("hud")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR      # sharp, smooth text
	player = p
	p.hit_confirmed.connect(_on_hit)
	p.damaged.connect(_on_damaged)
	p.picked_up.connect(_on_picked_up)
	p.cash_changed.connect(_on_cash)
	p.ate.connect(func(id: String): message(("DRANK " if Food.is_drink(id) else "ATE ") + Food.MENU[id].name, COL_FOOD))


## A line of dialogue at the bottom of the screen.
func subtitle(speaker: String, text: String) -> void:
	_sub_speaker = speaker
	_sub_text = text
	_sub_t = 1.5 + text.length() * 0.06


func _on_picked_up(kind: String) -> void:
	if kind == "ammo":
		message("+AMMO", COL_TEXT)
	elif kind == "medkit":
		message("PATCHED UP", COL_GREEN)
	elif Weapons.BY_ID.has(kind):
		message("GOT " + Weapons.BY_ID[kind].name, COL_TEXT)


func _on_cash(amount: int) -> void:
	_cash_flash = 1.0
	_cash_t = COUNTER_HOLD
	if amount > 0:
		message("+$%d" % amount, COL_CASH)


## A stat went up a whole point: a small card with its bar filling in.
func stat_up(stat: String, from: float, to: float) -> void:
	for c in _stat_cards:
		if c.stat == stat:            # already queued: just raise its target
			c.to = to
			return
	_stat_cards.append({"stat": stat, "from": from, "to": to, "t": STAT_CARD_TIME})
	if _stat_cards.size() == 1:
		Sfx.play(player, "swap", null, -12.0)


func message(text: String, color := COL_TEXT) -> void:
	_feed.push_front({"text": text, "t": 2.5, "color": color})
	if _feed.size() > 4:
		_feed.pop_back()


func enemy_killed(enemy: Node) -> void:
	_kills += 1
	_kills_t = COUNTER_HOLD
	message(enemy.display_name + " DOWN", COL_WARN)


func _on_hit(killed: bool, headshot: bool) -> void:
	_hit = 0.22
	_hit_kill = killed
	_hit_head = headshot
	if headshot:
		message("HEADSHOT", COL_RED)


func _on_damaged(amount: float, from_pos: Vector3, kind: String) -> void:
	_hurt = clampf(_hurt + amount / 25.0, 0.0, 1.0)
	_hp_latched = true          # any hit shows health until it's back to full
	if kind == "chill":
		_chill = 1.0
	_arrows.append({"pos": from_pos, "t": 1.2})


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		show_debug = not show_debug


func _process(delta: float) -> void:
	_t += delta
	_hit = maxf(_hit - delta, 0.0)
	_hurt = maxf(_hurt - delta * 1.5, 0.0)
	_chill = maxf(_chill - delta * 0.8, 0.0)
	for a in _arrows:
		a.t -= delta
	_arrows = _arrows.filter(func(a): return a.t > 0.0)
	for f in _feed:
		f.t -= delta
	_feed = _feed.filter(func(f): return f.t > 0.0)
	_sub_t = maxf(_sub_t - delta, 0.0)
	if not _stat_cards.is_empty():
		_stat_cards[0].t -= delta
		if _stat_cards[0].t <= 0.0:
			_stat_cards.pop_front()
	_cash_flash = maxf(_cash_flash - delta * 1.5, 0.0)
	_cash_t = maxf(_cash_t - delta, 0.0)
	_kills_t = maxf(_kills_t - delta, 0.0)
	# The wheel slows the game down: fade on real time so it's quick anyway.
	var real := delta / maxf(Engine.time_scale, 0.01)
	_fps_t -= real
	if _fps_t <= 0.0:
		_fps_t = 0.25
		_fps = roundi(Engine.get_frames_per_second())
	if player:
		var buying: bool = player.get("menu") != null
		var cash_on: bool = _cash_t > 0.0 or WeaponWheel.open or buying
		var kills_on: bool = _kills_t > 0.0 or WeaponWheel.open
		_cash_a = move_toward(_cash_a, 1.0 if cash_on and not player.dead else 0.0, real * 4.0)
		_kills_a = move_toward(_kills_a, 1.0 if kills_on and not player.dead else 0.0, real * 4.0)
		_shown_health = move_toward(_shown_health, player.health, delta * 60.0)
		# Shown once at or below LOW_AT, and kept up while it refills until full.
		if player.health <= player.MAX_HEALTH * LOW_AT:
			_hp_latched = true
		elif player.health >= player.MAX_HEALTH:
			_hp_latched = false
		if player.fullness <= player.MAX_FULLNESS * LOW_AT:
			_food_latched = true
		elif player.fullness >= player.MAX_FULLNESS:
			_food_latched = false
		# the weapon wheel shows both, whatever they're at
		var hp_low: bool = (_hp_latched or WeaponWheel.open) and not player.dead
		var food_low: bool = (_food_latched or WeaponWheel.open) and not player.dead
		_health_a = move_toward(_health_a, 1.0 if hp_low else 0.0, real * 3.0)
		_food_a = move_toward(_food_a, 1.0 if food_low else 0.0, real * 3.0)
		var slot: Dictionary = player.weapon()
		var mag: float = slot.get("mag", 0)
		if player.current != _shown_slot or mag < _shown_mag:
			_shown_mag = mag             # switching guns or firing: no lag
			_shown_slot = player.current
		else:
			_shown_mag = move_toward(_shown_mag, mag, delta * 40.0)
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	if not player.dead and player.scoped():
		_draw_scope(get_viewport_rect().size)    # in game pixels, before the fine units
	var size := UIKit.begin(self)
	_draw_vignette(size)
	_draw_enemy_bars()
	_draw_raid(size)
	if not player.dead:
		if not player.scoped() and player.vehicle == null and player.bike == null:
			_draw_crosshair(size / 2.0)
		_draw_arrows(size / 2.0)
	_draw_health(size)
	if player.vehicle and player.is_seated():
		_draw_speed(size)
	elif player.is_riding():
		_draw_bike_speed(size)
	elif player.bike == null:
		_draw_ammo(size)
	_draw_feed(size)
	_draw_stat_card(size)
	_draw_jobs(size)
	_draw_marker(size)
	_draw_life(size)
	if show_debug:
		UIKit.rrect(self, Rect2(0, 0, size.x, 36), 0.0, Color(0, 0, 0, 0.6))
		UIKit.text(self, Vector2(12, 26), player.debug_text(), 22, UIKit.YEL, -1, 500, 1, 0.0)
	if player.dead:
		_draw_death(size)
	elif show_start and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_draw_start(size)
	UIKit.end(self)


const K := UIKit.K


## Sniper scope: black all round a circle, thin cross hairs with a gap.
## Drawn in game pixels so the black edge matches the world's pixels.
func _draw_scope(size: Vector2) -> void:
	var c := (size / 2.0).round()
	var r := roundf(size.y * 0.46)
	var black := Color(0.01, 0.01, 0.01)
	_px(Rect2(0, 0, c.x - r, size.y), black)
	_px(Rect2(c.x + r, 0, size.x - c.x - r, size.y), black)
	for y in int(size.y):
		var dy := absf(y + 0.5 - c.y)
		var half := sqrt(maxf(r * r - dy * dy, 0.0)) if dy < r else 0.0
		_px(Rect2(c.x - r, y, r - half, 1), black)
		_px(Rect2(c.x + half, y, r - half, 1), black)
	draw_arc(c, r, 0.0, TAU, 96, Color(0.2, 0.2, 0.2), 1.0, true)
	var line := Color(0.02, 0.02, 0.02, 0.9)
	draw_line(Vector2(c.x - r, c.y), Vector2(c.x - 4, c.y), line, 0.5, true)
	draw_line(Vector2(c.x + 4, c.y), Vector2(c.x + r, c.y), line, 0.5, true)
	draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y - 4), line, 0.5, true)
	draw_line(Vector2(c.x, c.y + 4), Vector2(c.x, c.y + r), line, 0.5, true)
	_px(Rect2(c.x - r, c.y - 1, r * 0.55, 2), line)        # thick outer posts
	_px(Rect2(c.x + r * 0.45, c.y - 1, r * 0.55, 2), line)
	_px(Rect2(c.x - 1, c.y + r * 0.45, 2, r * 0.55), line)
	draw_circle(c, 0.5, UIKit.RED, true, -1.0, true)
	if _hit > 0.0:
		var hc := UIKit.RED if _hit_kill else Color(1, 1, 1)
		for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(c + d * 4, c + d * 7, hc, 0.6, true)


func _px(r: Rect2, c: Color) -> void:
	draw_rect(Rect2(r.position.round(), r.size.round()), c)


## A world point in fine units.
func _screen(world: Vector3) -> Vector2:
	var cam: Camera3D = player.camera()
	return cam.unproject_position(world) * get_viewport_rect().size / get_viewport().get_visible_rect().size * K


# --- crosshair & hit markers -------------------------------------------------
func _draw_crosshair(c: Vector2) -> void:
	var aim: float = player.aim_t
	# Only shown while aiming; it fades in as the camera moves to the shoulder.
	var a := clampf((aim - 0.2) / 0.6, 0.0, 1.0)
	if a > 0.0:
		# just a dot (Antonio: like GTA), with a dark rim so it reads on anything
		UIKit.disc(self, c, 6.5, Color(0, 0, 0, 0.6 * a))
		UIKit.disc(self, c, 4.5, Color(1, 1, 1, 0.95 * a))
	if _hit > 0.0:
		var hc := UIKit.RED if _hit_kill else Color(1, 1, 1)
		hc.a = clampf(_hit / 0.12, 0.0, 1.0)
		var r0 := 18.0 if not _hit_head else 22.0
		var n := 14.0 if not (_hit_kill or _hit_head) else 20.0
		for dx in [-1, 1]:
			for dy in [-1, 1]:
				var d := Vector2(dx, dy).normalized()
				draw_line(c + d * r0, c + d * (r0 + n), hc, 3.0, true)


func _draw_arrows(c: Vector2) -> void:
	var cam: Camera3D = player.camera()
	var fwd := -cam.global_basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var right := cam.global_basis.x
	right.y = 0
	right = right.normalized()
	for a in _arrows:
		var to: Vector3 = a.pos - player.global_position
		to.y = 0
		if to.length() < 0.1:
			continue
		to = to.normalized()
		var ang := atan2(to.dot(right), to.dot(fwd))
		var dir := Vector2(sin(ang), -cos(ang))
		var tip := c + dir * 190.0
		var base := c + dir * 156.0
		var side := Vector2(-dir.y, dir.x) * 22.0
		var col := Color(UIKit.RED, clampf(a.t, 0.0, 1.0) * 0.85)
		draw_colored_polygon(PackedVector2Array([tip, base + side, base + dir * 8.0, base - side]), col)


# --- enemy bars --------------------------------------------------------------
func _draw_enemy_bars() -> void:
	var cam: Camera3D = player.camera()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.hurt_timer <= 0.0:
			continue
		var head: Vector3 = e.global_position + Vector3(0, e.head_height + 0.35, 0)
		if cam.is_position_behind(head):
			continue
		var p := _screen(head)
		var w := 84.0
		UIKit.bar(self, Rect2(p - Vector2(w / 2.0, 0), Vector2(w, 4)), e.health / e.max_health, UIKit.RED, Color(0, 0, 0, 0.45))


# --- hideout raids (scripts/raid) --------------------------------------------------
## Over each guard's head while he's noticing you: "?" filling yellow up to
## suspicion 1, then red; "!" once he has spotted you. And at the top, the
## hideout's alert level with the power, phone and the gang's car.
func _draw_raid(size: Vector2) -> void:
	var cam: Camera3D = player.camera()
	for g in get_tree().get_nodes_in_group("raid_guards") + get_tree().get_nodes_in_group("raid_dogs"):
		if g.suspicion < 0.05 or not g.is_watching():
			continue
		var head: Vector3 = g.global_position + Vector3(0, g.get("meter_height") if g.get("meter_height") != null else 2.25, 0)
		if cam.is_position_behind(head) or head.distance_to(cam.global_position) > 35.0:
			continue
		var p := _screen(head)
		var s: float = g.suspicion
		var spotted: bool = s >= 2.0 or g.is_fighting()
		var col: Color = UIKit.RED if spotted or s >= 1.0 else UIKit.YEL
		var a := clampf(0.35 + s, 0.0, 1.0)
		UIKit.disc(self, p, 15.0, Color(0, 0, 0, 0.45 * a))
		UIKit.ring(self, p, 15.0, Color(col, 0.35 * a), 2.0)
		var frac := 1.0 if spotted else fposmod(minf(s, 1.999), 1.0)
		if frac > 0.0:
			draw_arc(p, 15.0, -PI / 2, -PI / 2 + TAU * frac, 24, Color(col, a), 3.0, true)
		UIKit.text(self, p + Vector2(0, 9), "!" if spotted else "?", 24, Color(col, a), 0, 600)
	var h: Hideout = null
	for n in get_tree().get_nodes_in_group("hideouts"):
		if n.active and not n.cleared:
			h = n
	if h == null:
		return
	var tip := h.hint()
	if tip != "":
		var tw := UIKit.width(tip, 24, 500, 1) + 40.0
		UIKit.rrect(self, Rect2(size.x * 0.5 - tw * 0.5, 30, tw, 40), 20.0, Color(0, 0, 0, 0.45))
		UIKit.text(self, Vector2(size.x * 0.5, 58), tip, 24, Color(1, 1, 1, 0.85), 0, 500, 1)
		return
	if h.alert == Hideout.Alert.CALM and h.power and not h.phone_cut:
		return
	var parts: Array[String] = []
	if h.alert > Hideout.Alert.CALM:
		parts.append(Hideout.ALERT_NAMES[h.alert])
	var t := h.reinforcements_in()
	if t > 0.0:
		parts.append("GANG CAR IN %d:%02d" % [int(t) / 60, int(t) % 60])
	if not h.power:
		parts.append("LIGHTS OUT")
	if h.phone_cut:
		parts.append("PHONE CUT")
	var line := "   ".join(parts)
	var col2: Color = UIKit.RED if h.alert >= Hideout.Alert.SEARCHING else (UIKit.YEL if h.alert > 0 else Color(1, 1, 1, 0.8))
	var w := UIKit.width(line, 24, 600, 2) + 40.0
	UIKit.rrect(self, Rect2(size.x * 0.5 - w * 0.5, 30, w, 40), 20.0, Color(0, 0, 0, 0.45))
	UIKit.text(self, Vector2(size.x * 0.5, 58), line, 24, col2, 0, 600, 2)


# --- health & hunger: only when low ---------------------------------------------
## Top left, stacked: a thin line and the number, no icon. Hidden until it
## drops to LOW_AT (health: or you get hit), then shown until it's back to
## full (and always while the weapon wheel is open); the line spans the full
## range, so what's left reads as "almost empty". Health is red, fullness
## orange; both pulse gently. Everything sits along the top; the minimap is
## bottom left, except on phones, where it stays top left and this moves right of it.
const TOP_Y := 74.0
const ROW := 34.0


func _left_x() -> float:
	return 300.0 if TouchControls.active else 64.0


## Right edge for the ammo / speed corner (clear of the phone pause button).
func _right_x(size: Vector2) -> float:
	return size.x - (140.0 if TouchControls.active else 64.0)


## Where the left stack (health, food, cash) ends, for what goes under it.
func _left_stack_end() -> float:
	var y := TOP_Y + ROW * (_health_a + _food_a)
	if _cash_a > 0.0:
		y += 58.0 * _cash_a
	return y


func _draw_health(size: Vector2) -> void:
	if _health_a <= 0.0:
		return
	var max_hp: float = player.MAX_HEALTH
	var pulse := 0.8 + 0.2 * sin(_t * 6.0)
	var col := Color(UIKit.RED, _health_a * pulse)
	var y := TOP_Y
	var x := _left_x()
	UIKit.bar(self, Rect2(x, y - 2, 220, 4), player.health / max_hp, col, Color(1, 1, 1, 0.16 * _health_a),
		_shown_health / max_hp, Color(0.55, 0.12, 0.1, _health_a))


func _draw_hunger(size: Vector2) -> void:
	if _food_a <= 0.0:
		return
	var pulse := 0.8 + 0.2 * sin(_t * 4.0)
	var col := Color(UIKit.FOOD, _food_a * pulse)
	var y := TOP_Y + roundf(ROW * _health_a)     # sits under health when both show
	var x := _left_x()
	UIKit.bar(self, Rect2(x, y - 2, 220, 4), player.fullness / player.MAX_FULLNESS, col, Color(1, 1, 1, 0.16 * _food_a))


# --- driving: speed in the corner where the ammo usually is -----------------
func _speed_block(size: Vector2, speed: float, frac: float, gear: String) -> float:
	var sp: Array = GameSettings.speed_text(speed)
	var right := _right_x(size)
	var base := 112.0
	var w := UIKit.text(self, Vector2(right, base), sp[1].to_upper(), 26, UIKit.DIM, 1, 500, 2)
	var w2 := UIKit.text(self, Vector2(right - w - 14, base + 2), sp[0], 76, Color(1, 1, 1, 0.94), 1, 600)
	if gear != "":
		UIKit.text(self, Vector2(right - w - 14 - w2 - 22, base), gear, 34, UIKit.YEL if gear == "R" else UIKit.DIM, 1, 600)
	# a hairline that fills toward top speed
	UIKit.bar(self, Rect2(right - 240, base + 18, 240, 3), frac, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.16))
	return base + 66.0


func _draw_speed(size: Vector2) -> void:
	var car: Car = player.vehicle
	var gear := "R" if car.speed < -0.3 else ("N" if not car.engine_on else "D")
	var y := _speed_block(size, car.speed, clampf(absf(car.speed) / car.top_speed, 0.0, 1.0), gear)
	_draw_car_gauges(car, _right_x(size), y)


## On a bike: just the speed, the same way the car shows it.
func _draw_bike_speed(size: Vector2) -> void:
	var b: Bike = player.bike
	_speed_block(size, b.speed, clampf(b.speed / Bike.SPRINT, 0.0, 1.0), "")


## Gas and engine condition: a label and a thin line each, over the speed.
## A line blinks red when it's nearly gone.
func _draw_car_gauges(car: Car, right: float, y: float) -> void:
	var blink := 0.5 + 0.5 * sin(_t * 8.0)
	var rows := [
		["GAS", car.fuel, car.fuel < Car.LOW_FUEL],
		["CAR", car.health / Car.MAX_HEALTH, car.health / Car.MAX_HEALTH < Car.LIMP_AT],
	]
	for i in rows.size():
		var r: Array = rows[i]
		var ry := y + i * 30.0
		var low: bool = r[2]
		var col := Color(1, 1, 1, 0.8).lerp(UIKit.RED, blink) if low else Color(1, 1, 1, 0.8)
		UIKit.text(self, Vector2(right - 196, UIKit.mid(ry, 22)), r[0], 22, UIKit.RED if low and blink > 0.5 else UIKit.DIM, 1, 600, 2)
		UIKit.bar(self, Rect2(right - 180, ry - 1.5, 180, 3), clampf(r[1], 0.0, 1.0), col, Color(1, 1, 1, 0.16))


# --- ammo: the selected weapon's icon and its round count ---------------------
const AMMO_PX := 48


func _draw_ammo(size: Vector2) -> void:
	var slot: Dictionary = player.weapon()
	var w: Dictionary = slot.data
	if w.is_empty():
		return
	var right := _right_x(size)
	var base := 112.0
	var x := right
	if Weapons.is_gun(w):
		# No reload indicator: the count just fills back up.
		var shown := int(_shown_mag)
		# magazine and spare rounds the same size (Antonio 2026-12-05), spare dimmer
		x -= UIKit.text(self, Vector2(x, base), "%d" % slot.reserve, AMMO_PX, Color(1, 1, 1, 0.6), 1, 600)
		x -= 8.0
		x -= UIKit.text(self, Vector2(x, base), "/", AMMO_PX, Color(1, 1, 1, 0.4), 1, 400)
		x -= 8.0
		x -= UIKit.text(self, Vector2(x, base), "%d" % shown, AMMO_PX, Color(1, 1, 1, 0.94) if shown > 0 else UIKit.RED, 1, 600)
		if slot.mag == 0 and slot.reserve == 0 and player.reload_left <= 0.0:
			UIKit.text(self, Vector2(size.x / 2.0, size.y / 2.0 + 110), "NO AMMO", 28, UIKit.RED, 0, 600, 3)
	elif w.id == "medkit":
		x -= UIKit.text(self, Vector2(x, base), "%d" % slot.count, AMMO_PX, Color(1, 1, 1, 0.94) if slot.count > 0 else UIKit.RED, 1, 600)
	else:
		x += 20.0                       # fists: just the icon
	var cell := 4.0
	GunIcons.draw(self, w.id, Vector2(x - 18 - GunIcons.size_of(w.id).x * cell / 2.0, base - AMMO_PX * 0.36), cell, UIKit.TEXT)


# --- life sim: cash, fullness, hands, prompts, shop menu, subtitles --------------
func _draw_life(size: Vector2) -> void:
	_draw_hunger(size)
	# Cash, top left, under whatever lines are showing.
	if _cash_a > 0.0:
		var y := TOP_Y + ROW * (_health_a + _food_a) - 10.0 + 44.0 * 0.72
		var cash_col := Color(1, 1, 1, 0.9).lerp(UIKit.YEL, _cash_flash)
		cash_col.a = _cash_a
		# green dollar sign, white amount
		var dx := UIKit.text(self, Vector2(_left_x(), y), "$", 44, Color(UIKit.CASH, _cash_a), -1, 600)
		UIKit.text(self, Vector2(_left_x() + dx + 2, y), "%d" % player.cash, 44, cash_col, -1, 600)
	if player.dead:
		return
	var cx := size.x / 2.0
	var prompt_y := size.y - 120.0
	# What's in your hand, and what you can do with it.
	var hands: FoodHands = player.hands
	if hands.holding():
		var name: String = Food.MENU[hands.held_id].name
		if hands.state == FoodHands.State.HOLD:
			var items := [["CLICK", "EAT"], ["RIGHT CLICK", "DROP"]] if not TouchControls.active else []
			if Food.is_item(hands.held_id):
				items = [["RIGHT CLICK", "DROP"]] if not TouchControls.active else []
				if player.interact_text != "":
					# the can is also what E uses (pour it, put it in a trunk)
					items.push_front(split_prompt(player.interact_text))
			_prompt_row(cx, prompt_y, name, items)
		else:
			UIKit.text(self, Vector2(cx, UIKit.mid(prompt_y, 28)), name, 28, UIKit.TEXT, 0, 600, 2)
	elif player.interact_text != "":
		# Attached to the thing you can use, over it; at the bottom when
		# there's nothing to point at (driving, riding) or it's off screen.
		var at := _prompt_anchor(size)
		var on_object := at.x >= 0.0
		if not on_object:
			at = Vector2(cx, prompt_y)
		if player.interact_target is WeaponPickup:
			_draw_gun_card(at, player.interact_target, player.interact_text, on_object)
		else:
			var kv := split_prompt(player.interact_text)
			_prompt_row(at.x, at.y, "", [[kv[0], kv[1]]] if not TouchControls.active else [["", kv[1]]])
	if player.menu:
		_draw_menu(size)
	if _sub_t > 0.0:
		var a := clampf(_sub_t * 2.0, 0.0, 1.0)
		var sy := size.y - 225.0
		UIKit.vgrad(self, Rect2(0, sy - 80, size.x, 150), 0.0, 0.0)
		UIKit.text(self, Vector2(cx, sy), _sub_speaker, 24, Color(UIKit.YEL, a), 0, 600, 3, 0.6)
		UIKit.text(self, Vector2(cx, sy + 44), _sentence(_sub_text), 40, Color(1, 1, 1, 0.96 * a), 0, 400, 0, 0.7)


## "E  GET IN" -> ["E", "GET IN"]; a prompt without a key -> ["", text].
static func split_prompt(t: String) -> Array:
	var i := t.find("  ")
	if i > 0 and i <= 12:
		return [t.substr(0, i), t.substr(i).strip_edges()]
	return ["", t]


## Subtitles are written in caps for the old pixel font: read them as a sentence.
static func _sentence(s: String) -> String:
	if s != s.to_upper():
		return s
	var out := ""
	var up := true
	for i in s.length():
		var ch := s[i]
		if up and ch != " ":
			out += ch
			up = false
		else:
			out += ch.to_lower()
		if ch in [".", "!", "?"]:
			up = true
	# "i" alone stays a capital, and so does "OK"
	out = out.replace(" i ", " I ").replace(" i'", " I'").replace(" ok", " OK")
	return out


## One centred row: an optional name, then [key, verb] pairs.
func _prompt_row(cx: float, y: float, name: String, items: Array) -> void:
	var f := 26
	var w := 0.0
	if name != "":
		w += UIKit.width(name, 28, 600, 2) + (36.0 if not items.is_empty() else 0.0)
	for it in items:
		if it[0] != "":
			w += maxf(40.0, UIKit.width(it[0], 22, 600) + 22.0) + 12.0
		w += UIKit.width(it[1], f, 600, 2) + 30.0
	w -= 30.0 if not items.is_empty() else 0.0
	var x := cx - w / 2.0
	if name != "":
		x += UIKit.text(self, Vector2(x, UIKit.mid(y, 28)), name, 28, Color(UIKit.FOOD, 0.95), -1, 600, 2, 0.5) + 36.0
	for it in items:
		if it[0] != "":
			x += UIKit.keycap(self, Vector2(x, y - 20), it[0], 22) + 12.0
		x += UIKit.text(self, Vector2(x, UIKit.mid(y, f)), it[1], f, UIKit.TEXT, -1, 600, 2, 0.5) + 30.0


## Screen point (fine units) just over the thing you can interact with, or
## (-1, -1) when there's none, it's behind you or off screen.
func _prompt_anchor(size: Vector2) -> Vector2:
	if not is_instance_valid(player.interact_target):
		return Vector2(-1, -1)          # (a pick-up just taken and freed)
	var t := player.interact_target as Node3D
	if t == null or player.vehicle or player.is_riding():
		return Vector2(-1, -1)
	var world := _anchor_world(t)
	var cam: Camera3D = player.camera()
	if cam.is_position_behind(world):
		return Vector2(-1, -1)
	var p := _screen(world)
	if not Rect2(Vector2(120, 120), size - Vector2(240, 240)).has_point(p):
		return Vector2(-1, -1)
	return p


## A point a little over the top of an interactable: its own interact_anchor()
## if it has one, else the top of its meshes (measured once, kept as meta).
static func _anchor_world(n: Node3D) -> Vector3:
	if n.has_method("interact_anchor"):
		return n.interact_anchor()
	if not n.has_meta("ui_anchor_h"):
		var top := -INF
		for v in n.find_children("*", "VisualInstance3D", true, false):
			var vi := v as VisualInstance3D
			if not vi.visible:
				continue
			var ab: AABB = vi.global_transform * vi.get_aabb()
			top = maxf(top, ab.end.y)
		var h := clampf(top - n.global_position.y, 0.3, 2.2) if top > -INF else 1.0
		n.set_meta("ui_anchor_h", h)
	return n.global_position + Vector3(0, float(n.get_meta("ui_anchor_h")) + 0.15, 0)


## Gun on the ground: its icon and name, and the action under them
## (E TAKE / E SWAP / E TAKE AMMO; no key on touch screens), centred on `at`
## (the row's middle), so it sits over the gun. No box.
func _draw_gun_card(at: Vector2, pickup: WeaponPickup, prompt: String, _on_object := true) -> void:
	var name: String = pickup.gun_name()
	var action := "TAKE AMMO" if prompt.contains("AMMO") else ("SWAP" if prompt.contains("SWAP") else "TAKE")
	var cx := at.x
	var y := at.y - 50.0
	var cell := 4.0
	var iw := GunIcons.size_of(pickup.gun_id).x * cell
	var nw := UIKit.width(name, 36, 600, 2)
	var x := cx - (iw + 18.0 + nw) / 2.0
	GunIcons.draw(self, pickup.gun_id, Vector2(x + iw / 2.0, y - 12), cell, UIKit.TEXT)
	UIKit.text(self, Vector2(x + iw + 18.0, y), name, 36, Color(1, 1, 1, 0.95), -1, 600, 2, 0.6)
	_prompt_row(cx, at.y, "", [["E" if not TouchControls.active else "", action]])


## A shop or job board, right of centre: one line per entry, greyed out when
## you can't take it. A soft shade behind instead of a box. Menus may add
## menu_title(), menu_footer(), menu_hints() ([[key, verb], ...]) and
## per-entry "detail", "status" (+ "status_col") and "selected" (yellow).
## The rectangles of the lines are left on the menu as meta "menu_rows" (for
## mouse hover).
func _draw_menu(size: Vector2) -> void:
	var m: Node = player.menu
	var entries: Array = m.menu_entries()
	var title: String = m.menu_title() if m.has_method("menu_title") else "DELI"
	var footer: String = m.menu_footer() if m.has_method("menu_footer") else ""
	var x0 := size.x / 2.0 + 170.0
	var w := 520.0
	var rows := 0
	for e in entries:
		rows += 2 if e.has("detail") else 1
	var h := 120.0 + rows * 50.0 + (40.0 if footer != "" else 0.0)
	var y := size.y / 2.0 - h / 2.0 - 30.0
	UIKit.hgrad(self, Rect2(x0 - 140, y - 60, size.x - x0 + 140, h + 120), 0.0, 0.55)
	UIKit.text(self, Vector2(x0, y + 30), title, 26, UIKit.YEL, -1, 600, 5)
	y += 88.0
	var rects := []
	for e in entries:
		var ok: bool = e.affordable
		var sel: bool = e.get("selected", false)
		var a := 0.95 if ok else 0.4
		rects.append(Rect2(x0 - 24, y - 44, w + 48, 50))
		var kw := UIKit.keycap(self, Vector2(x0, y - 30), e.key, 22, Color(1, 1, 1, 0.8 * a + 0.1), 38.0)
		var name_col := Color(UIKit.YEL, maxf(a, 0.7)) if sel else Color(1, 1, 1, a)
		UIKit.text(self, Vector2(x0 + kw + 16, y), e.name, 34, name_col, -1, 500, 2)
		var price: String = e.get("status", "")
		if price == "":
			# green dollar sign, white amount (red when you can't pay)
			var pc := Color(1, 1, 1, a) if ok else Color(UIKit.RED, 0.8)
			var nw := UIKit.text(self, Vector2(x0 + w, y), "%d" % e.price, 34, pc, 1, 600)
			UIKit.text(self, Vector2(x0 + w - nw - 2, y), "$", 34, Color(UIKit.CASH, a), 1, 600)
		else:
			var pc: Color = e.get("status_col", UIKit.YEL if e.status == "ON IT" else UIKit.DIM)
			UIKit.text(self, Vector2(x0 + w, y), price, 34, pc, 1, 600)
		y += 50.0
		if e.has("detail"):
			UIKit.text(self, Vector2(x0 + kw + 16, y - 12), _sentence(e.detail), 26, UIKit.DIM, -1, 400)
			y += 50.0
	m.set_meta("menu_rows", rects)
	if footer != "":
		UIKit.text(self, Vector2(x0, y), footer, 22, UIKit.DIM, -1, 600, 2)
		y += 40.0
	var hints: Array = m.menu_hints() if m.has_method("menu_hints") else ([["E", "LEAVE"]] if not TouchControls.active else [["", "BACK TO LEAVE"]])
	UIKit.hints(self, x0, y, hints, 22)


# --- contractor jobs: tracker and waypoints --------------------------------------
func _draw_jobs(size: Vector2) -> void:
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs == null or player.dead:
		return
	var lines: Array = []
	for j in jobs.active_jobs():
		lines.append(jobs.tracker_line(j))
	var wps: Array = jobs.waypoints()
	# other goals with a line in the tracker and a pin (Max's tips: car career)
	for t in get_tree().get_nodes_in_group("trackers"):
		lines.append_array(t.tracker_lines())
		wps.append_array(t.waypoints())
	var y := _left_stack_end() + 40.0
	var x := _left_x()
	for line in lines:
		UIKit.disc(self, Vector2(x + 5, y - 10), 5.0, UIKit.YEL)
		UIKit.text(self, Vector2(x + 22, y), line, 26, UIKit.TEXT, -1, 600, 2, 0.6)
		y += 38.0
	for wp in wps:
		_draw_waypoint(size, wp.pos, wp.label, UIKit.YEL)


## Your own map marker (set on the city map), drawn like a job target.
func _draw_marker(size: Vector2) -> void:
	if player.dead or not CityMap.has_waypoint() or player.scoped():
		return
	var w: Vector2 = CityMap.waypoint
	_draw_waypoint(size, Vector3(w.x, player.global_position.y + 1.2, w.y), "MARKER", UIKit.YEL)


## A pin over the target, clamped to the screen edge when it's off-screen.
func _draw_waypoint(size: Vector2, pos: Vector3, label: String, tint: Color) -> void:
	var cam: Camera3D = player.camera()
	var behind := cam.is_position_behind(pos)
	var p := _screen(pos)
	var margin := 70.0
	var inside := not behind and Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2).has_point(p)
	if not inside:
		var c := size / 2.0
		var d := p - c
		if behind:
			d = -d
			if d.length() < 1.0:
				d = Vector2(0, 1)
		var s := minf((c.x - margin) / maxf(absf(d.x), 0.001), (c.y - margin) / maxf(absf(d.y), 0.001))
		p = c + d * s
	var dist := roundi(player.global_position.distance_to(pos))
	var a := 0.8 + 0.2 * sin(_t * 4.0)
	UIKit.disc(self, p, 20.0, Color(UIKit.DARK, 0.6 * a))
	UIKit.icon(self, "pin", p, 28, Color(tint, a), 1.9)
	var text := "%s  %d M" % [label, dist]
	var half := UIKit.width(text, 22, 600, 2) / 2.0 + 8.0
	UIKit.text(self, Vector2(clampf(p.x, half, size.x - half), p.y + 46), text, 22, Color(1, 1, 1, 0.85 * a), 0, 600, 2, 0.6)


# --- kill feed / messages ------------------------------------------------------
## Under the ammo or speed corner, top right: FPS, kills, stat-up cards.
func _right_column_y() -> float:
	if player.vehicle and player.is_seated():
		return 268.0                  # under the speed and the gas / car lines
	return 176.0
func _draw_feed(size: Vector2) -> void:
	var top := _right_column_y()
	if GameSettings.show_fps:
		var fps := "%d FPS" % _fps
		var fc := Color(1, 1, 1, 0.8) if _fps >= 55 else (UIKit.YEL if _fps >= 30 else UIKit.RED)
		UIKit.text(self, Vector2(_right_x(size), top), fps, 24, fc, 1, 600, 2)
		top += 34.0
	if _kills_a > 0.0:
		UIKit.text(self, Vector2(_right_x(size), top), "KILLS  %d" % _kills, 24, Color(1, 1, 1, 0.82 * _kills_a), 1, 600, 2)
	var y := 190.0
	for f in _feed:
		var col: Color = UIKit.RED if f.color == COL_RED else Color(1, 1, 1, 0.92)
		col.a *= clampf(f.t, 0.0, 1.0)
		UIKit.text(self, Vector2(size.x / 2.0, y), f.text, 28, col, 0, 600, 3, 0.6)
		y += 38.0


## Top right, under the counters, no panel: the stat's name, its number
## rolling up to the new value with a "+1", and a thin bar whose tip grows
## and flares as the point goes in.
func _draw_stat_card(size: Vector2) -> void:
	if _stat_cards.is_empty() or player.dead or MapScreen.open:
		return
	var c: Dictionary = _stat_cards[0]
	var age := STAT_CARD_TIME - float(c.t)
	var a := clampf(age * 4.0, 0.0, 1.0) * clampf(float(c.t) * 2.5, 0.0, 1.0)
	var w := 360.0
	var right := _right_x(size)
	var x := right - w + (1.0 - smoothstep(0.0, 0.3, age)) * 40.0     # slides in from the right
	var y := _right_column_y() + 34.0 * (int(GameSettings.show_fps) + int(_kills_a > 0.0)) + 40.0
	var info: Dictionary = Stats.INFO[c.stat]
	UIKit.text(self, Vector2(x, y), info.name, 30, Color(1, 1, 1, 0.92 * a), -1, 600, 3)
	# the number rolls: the old one slides up and out, the new one up and in
	var roll := smoothstep(0.55, 0.85, age)
	var old_n := "%d" % floori(c.from)
	var new_n := "%d" % floori(c.to)
	var nx := x + w
	if roll < 1.0:
		UIKit.text(self, Vector2(nx, y - roll * 20.0), old_n, 40, Color(1, 1, 1, a * (1.0 - roll)), 1, 600)
	if roll > 0.0:
		var col := UIKit.YEL.lerp(Color(1, 1, 1), smoothstep(1.2, 2.2, age))
		UIKit.text(self, Vector2(nx, y + (1.0 - roll) * 20.0), new_n, 40, Color(col, a * roll), 1, 600)
	# "+1" pops in beside the number and drifts up a little
	var gained := floori(c.to) - floori(c.from)
	var pa := smoothstep(0.5, 0.7, age) * (1.0 - smoothstep(2.0, 2.6, age))
	UIKit.text(self, Vector2(nx - UIKit.width(new_n, 40, 600) - 14, y - smoothstep(0.5, 2.6, age) * 12.0), "+%d" % gained, 28, Color(UIKit.YEL, a * pa), 1, 600)
	# the bar grows from the old value to the new one; its tip flares
	var fill := lerpf(c.from, c.to, smoothstep(0.45, 1.0, age)) / Stats.MAX
	var glow := smoothstep(0.45, 0.6, age) * (1.0 - smoothstep(1.0, 2.0, age))
	StatBar.draw(self, Rect2(x, y + 18, w, 3), fill, float(c.from) / Stats.MAX, a, glow)


# --- full-screen effects ---------------------------------------------------------
func _draw_vignette(size: Vector2) -> void:
	var a := _hurt * 0.5
	if player.health < 30.0 and not player.dead:
		a = maxf(a, 0.18 + 0.1 * sin(_t * 6.0))
	if a > 0.0:
		_frame(size, Color(0.6, 0.0, 0.0), a, 130.0)
	if _chill > 0.0:
		UIKit.rrect(self, Rect2(Vector2.ZERO, size), 0.0, Color(0.4, 0.75, 0.8, _chill * 0.18))
		_frame(size, Color(0.6, 0.9, 1.0), _chill * 0.45, 100.0)


## Soft edges that fade toward the centre.
func _frame(size: Vector2, col: Color, a: float, depth: float) -> void:
	UIKit.vgrad(self, Rect2(0, 0, size.x, depth), a, 0.0, col)
	UIKit.vgrad(self, Rect2(0, size.y - depth, size.x, depth), 0.0, a, col)
	UIKit.hgrad(self, Rect2(0, 0, depth, size.y), a, 0.0, col)
	UIKit.hgrad(self, Rect2(size.x - depth, 0, depth, size.y), 0.0, a, col)


func _draw_death(size: Vector2) -> void:
	UIKit.rrect(self, Rect2(Vector2.ZERO, size), 0.0, Color(0.08, 0.0, 0.0, 0.55))
	UIKit.text(self, Vector2(size.x / 2.0, size.y / 2.0 - 10), "LIGHTS OUT", 120, Color(UIKit.RED, 0.95), 0, 600, 8, 0.5)
	UIKit.text(self, Vector2(size.x / 2.0, size.y / 2.0 + 56), "WAKING UP AT HOME IN %d" % ceili(respawn_in), 28, UIKit.TEXT, 0, 600, 3)


func _draw_start(size: Vector2) -> void:
	UIKit.rrect(self, Rect2(Vector2.ZERO, size), 0.0, Color(0, 0, 0, 0.5))
	UIKit.hgrad(self, Rect2(0, 0, size.x * 0.6, size.y), 0.45, 0.0)
	var x := 150.0
	var y := size.y / 2.0 - 230.0
	UIKit.text(self, Vector2(x, y), "FOGTOWN", 120, Color(1, 1, 1, 0.96), -1, 600, 10, 0.5)
	UIKit.text(self, Vector2(x + 4, y + 44), "COMBAT TEST", 24, UIKit.YEL, -1, 600, 5)
	var touch := TouchControls.active
	UIKit.text(self, Vector2(x, y + 130), "TAP TO PLAY" if touch else "CLICK TO PLAY", 52, Color(1, 1, 1, 0.95), -1, 500, 3)
	var lines := [
		["LEFT THUMB", "MOVE, PUSH FAR TO RUN"], ["RIGHT SIDE", "SWIPE TO LOOK"], ["AIM", "HOLD OR TAP"],
		["FIRE", "SLIDE TO AIM"], ["E", "TALK, CARS, BIKES"], ["MINIMAP", "CITY MAP"],
	] if touch else [
		["WASD", "MOVE"], ["SHIFT", "RUN"], ["SPACE", "JUMP"], ["C", "CROUCH"], ["RIGHT MOUSE", "AIM, HOLD OR TAP"],
		["LEFT MOUSE", "SHOOT"], ["R", "RELOAD"], ["Q", "WEAPON WHEEL"], ["E", "TALK, CARS, BIKES"], ["TAB", "CITY MAP"], ["ESC", "PAUSE"],
	]
	var ly := y + 190.0
	for l in lines:
		UIKit.keycap(self, Vector2(x, ly), l[0], 20, Color(1, 1, 1, 0.7), 34.0)
		UIKit.text(self, Vector2(x + 190, UIKit.mid(ly + 17, 24)), l[1], 24, UIKit.TEXT, -1, 500, 2)
		ly += 44.0
	UIKit.text(self, Vector2(x, ly + 30), "The contractor on the corner has jobs.", 28, UIKit.DIM, -1, 400)
