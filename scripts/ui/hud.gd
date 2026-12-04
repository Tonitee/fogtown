extends Control
## Retro combat HUD, drawn by hand at the 480x270 internal resolution:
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
		var hp_low: bool = _hp_latched and not player.dead
		var food_low: bool = _food_latched and not player.dead
		_health_a = move_toward(_health_a, 1.0 if hp_low else 0.0, delta * 3.0)
		_food_a = move_toward(_food_a, 1.0 if food_low else 0.0, delta * 3.0)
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
	var size := get_viewport_rect().size
	_draw_vignette(size)
	_draw_enemy_bars()
	if not player.dead:
		if player.scoped():
			_draw_scope(size)
		elif player.vehicle == null and player.bike == null:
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
		_px(Rect2(0, 0, size.x, 9), Color(0, 0, 0, 0.6))
		PixelFont.draw(self, player.debug_text(), Vector2(3, 2), COL_WARN)
	if player.dead:
		_draw_death(size)
	elif show_start and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_draw_start(size)


## Sniper scope: black all round a circle, thin cross hairs with a gap,
## the shot cone shown as a small ring when it isn't steady.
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
	draw_arc(c, r, 0.0, TAU, 96, Color(0.2, 0.2, 0.2), 2.0, false)
	var line := Color(0.02, 0.02, 0.02, 0.9)
	_px(Rect2(c.x - r, c.y, r - 4, 1), line)
	_px(Rect2(c.x + 5, c.y, r - 5, 1), line)
	_px(Rect2(c.x, c.y - r, 1, r - 4), line)
	_px(Rect2(c.x, c.y + 5, 1, r - 5), line)
	_px(Rect2(c.x - r, c.y - 1, r * 0.55, 3), line)        # thick outer posts
	_px(Rect2(c.x + r * 0.45, c.y - 1, r * 0.55, 3), line)
	_px(Rect2(c.x - 1, c.y + r * 0.45, 3, r * 0.55), line)
	_px(Rect2(c.x, c.y, 1, 1), COL_RED)
	if _hit > 0.0:
		var hc := COL_RED if _hit_kill else COL_TEXT
		for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_px(Rect2(c + d * 6 - Vector2(1, 1), Vector2(2, 2)), hc)


func _px(r: Rect2, c: Color) -> void:
	draw_rect(Rect2(r.position.round(), r.size.round()), c)


# --- crosshair & hit markers -------------------------------------------------
func _draw_crosshair(c: Vector2) -> void:
	var cam: Camera3D = player.camera()
	var half_fov := deg_to_rad(cam.fov) * 0.5
	var gap := clampf(tan(deg_to_rad(player.spread_deg)) / tan(half_fov) * c.y, 2.0, 40.0)
	gap = roundf(gap)
	var aim: float = player.aim_t
	var col := COL_TEXT
	# Only shown while aiming; it fades in as the camera moves to the shoulder.
	col.a = clampf((aim - 0.2) / 0.6, 0.0, 1.0)
	var len := 4.0
	var sh := Color(0, 0, 0, col.a * 0.7)
	for d in ([] if col.a <= 0.0 else [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]):
		var a: Vector2 = c + d * gap
		var b: Vector2 = c + d * (gap + len)
		var r := Rect2(a.min(b), (b - a).abs() + Vector2.ONE)
		_px(Rect2(r.position + Vector2.ONE, r.size), sh)
		_px(r, col)
	if aim > 0.5:
		_px(Rect2(c - Vector2(0, 0), Vector2.ONE), col)

	if _hit > 0.0:
		var hc := COL_RED if _hit_kill else Color(1, 1, 1)
		hc.a = clampf(_hit / 0.12, 0.0, 1.0)
		var r0 := 5.0 if not _hit_head else 6.0
		var n := 4 if not (_hit_kill or _hit_head) else 6
		for dx in [-1, 1]:
			for dy in [-1, 1]:
				for i in n:
					var p := c + Vector2(dx, dy) * (r0 + i)
					_px(Rect2(p, Vector2.ONE), hc)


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
		var tip := c + dir * 46.0
		var base := c + dir * 36.0
		var side := Vector2(-dir.y, dir.x) * 6.0
		var col := COL_RED
		col.a = clampf(a.t, 0.0, 1.0) * 0.9
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), col)


# --- enemy bars --------------------------------------------------------------
func _draw_enemy_bars() -> void:
	var cam: Camera3D = player.camera()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.hurt_timer <= 0.0:
			continue
		var head: Vector3 = e.global_position + Vector3(0, e.head_height + 0.35, 0)
		if cam.is_position_behind(head):
			continue
		var p := cam.unproject_position(head)
		var w := 22.0
		var r := Rect2(p - Vector2(w / 2.0, 0), Vector2(w, 3))
		_px(r.grow(1), Color(0, 0, 0, 0.6))
		_px(Rect2(r.position, Vector2(w * e.health / e.max_health, 3)), COL_RED)


# --- health & hunger: only when low ---------------------------------------------
## Bottom left, stacked: a tiny glyph and a short thin line. Hidden until
## it drops to LOW_AT (health: or you get hit), then shown until it's back
## to full; the line still spans the full range, so what's left
## reads as "almost empty". Both pulse gently.
func _draw_health(size: Vector2) -> void:
	if _health_a <= 0.0:
		return
	var max_hp: float = player.MAX_HEALTH
	var pulse := 0.75 + 0.25 * sin(_t * 6.0)
	var col := Color(COL_RED, _health_a * pulse)
	var y := size.y - 25.0               # just above the cash
	_glyph(GLYPH_HEALTH, Vector2(8, y - 2), col)
	_low_bar(Rect2(16, y, 48, 2), _shown_health / max_hp, player.health / max_hp, col)


func _draw_hunger(size: Vector2) -> void:
	if _food_a <= 0.0:
		return
	var pulse := 0.75 + 0.25 * sin(_t * 4.0)
	var col := Color(COL_FOOD, _food_a * pulse)
	var y := size.y - 25.0 - roundf(6.0 * _health_a)     # sits above health when both show
	_glyph(GLYPH_FOOD, Vector2(8, y - 2), col)
	_low_bar(Rect2(16, y, 48, 2), -1.0, player.fullness / player.MAX_FULLNESS, col)


const GLYPH_HEALTH := [".#.", "###", ".#."]
const GLYPH_FOOD := ["#.#", "###", ".#."]   # a bowl


func _glyph(rows: Array, at: Vector2, col: Color) -> void:
	for y in rows.size():
		for x in (rows[y] as String).length():
			if rows[y][x] == "#":
				_px(Rect2(at + Vector2(x + 1, y + 1), Vector2.ONE), Color(0, 0, 0, col.a * 0.6))
				_px(Rect2(at + Vector2(x, y), Vector2.ONE), col)


## A thin line: dark track, an optional trail (damage just taken), the fill.
func _low_bar(r: Rect2, trail: float, fill: float, col: Color) -> void:
	_px(r, Color(0.08, 0.08, 0.08, 0.6 * col.a))
	if trail > fill:
		_px(Rect2(r.position, Vector2(roundf(r.size.x * clampf(trail, 0.0, 1.0)), r.size.y)), Color(0.5, 0.1, 0.08, col.a))
	_px(Rect2(r.position, Vector2(maxf(1.0, roundf(r.size.x * clampf(fill, 0.0, 1.0))), r.size.y)), col)


# --- driving: speed in the corner where the ammo usually is -----------------
func _draw_speed(size: Vector2) -> void:
	var car: Car = player.vehicle
	var sp: Array = GameSettings.speed_text(car.speed)
	var right := size.x - 8.0
	var y := size.y - 22.0
	_px(Rect2(right - 64, y - 4, 67, 20), COL_PANEL)
	var gear := "R" if car.speed < -0.3 else ("N" if not car.engine_on else "D")
	PixelFont.draw(self, gear, Vector2(right - 60, y + 6), COL_WARN if gear == "R" else COL_DIM)
	var num: String = sp[0]
	var unit: String = sp[1]
	PixelFont.draw(self, unit, Vector2(right - PixelFont.width(unit), y + 6), COL_DIM)
	PixelFont.draw(self, num, Vector2(right - PixelFont.width(unit) - PixelFont.width(num, 2) - 3, y + 2), COL_TEXT, 2)
	# a bar that fills toward top speed
	var t := clampf(absf(car.speed) / car.top_speed, 0.0, 1.0)
	_px(Rect2(right - 60, y + 14, 60, 2), Color(0.2, 0.2, 0.2, 0.8))
	_px(Rect2(right - 60, y + 14, 60 * t, 2), COL_WARN.lerp(COL_RED, t * t))
	_draw_car_gauges(car, right, y - 20)


## On a bike: just the speed, the same way the car shows it.
func _draw_bike_speed(size: Vector2) -> void:
	var b: Bike = player.bike
	var sp: Array = GameSettings.speed_text(b.speed)
	var right := size.x - 8.0
	var y := size.y - 22.0
	_px(Rect2(right - 64, y - 4, 67, 20), COL_PANEL)
	var num: String = sp[0]
	var unit: String = sp[1]
	PixelFont.draw(self, unit, Vector2(right - PixelFont.width(unit), y + 6), COL_DIM)
	PixelFont.draw(self, num, Vector2(right - PixelFont.width(unit) - PixelFont.width(num, 2) - 3, y + 2), COL_TEXT, 2)
	var t := clampf(b.speed / Bike.SPRINT, 0.0, 1.0)
	_px(Rect2(right - 60, y + 14, 60, 2), Color(0.2, 0.2, 0.2, 0.8))
	_px(Rect2(right - 60, y + 14, 60 * t, 2), COL_WARN)


## Gas and engine condition, in a small panel over the speedo. Each bar
## blinks red when it's nearly gone.
func _draw_car_gauges(car: Car, right: float, y: float) -> void:
	_px(Rect2(right - 64, y, 67, 15), COL_PANEL)
	var blink := 0.5 + 0.5 * sin(_t * 8.0)
	var rows := [
		["GAS", car.fuel, COL_WARN, car.fuel < Car.LOW_FUEL],
		["CAR", car.health / Car.MAX_HEALTH, COL_GREEN, car.health / Car.MAX_HEALTH < Car.LIMP_AT],
	]
	for i in rows.size():
		var r: Array = rows[i]
		var ry := y + 3 + i * 6
		var low: bool = r[3]
		var col: Color = (r[2] as Color).lerp(COL_RED, blink) if low else r[2]
		PixelFont.draw(self, r[0], Vector2(right - 60, ry - 1), COL_RED if low and blink > 0.5 else COL_DIM)
		var bar := Rect2(right - 44, ry, 44, 3)
		_px(bar, Color(0.2, 0.2, 0.2, 0.8))
		_px(Rect2(bar.position, Vector2(roundf(bar.size.x * clampf(r[1], 0.0, 1.0)), bar.size.y)), col)


# --- ammo: the selected weapon's icon and its round count ---------------------
func _draw_ammo(size: Vector2) -> void:
	var slot: Dictionary = player.weapon()
	var w: Dictionary = slot.data
	if w.is_empty():
		return
	var right := size.x - 8.0
	var base := size.y - 8.0           # bottom line of the corner
	var x := right
	if Weapons.is_gun(w):
		# No reload indicator: the count just fills back up.
		var shown := int(_shown_mag)
		var res_text := "%d" % slot.reserve
		x -= PixelFont.width(res_text)
		PixelFont.draw(self, res_text, Vector2(x, base - 5), COL_DIM)
		x -= PixelFont.width("/") + 1
		PixelFont.draw(self, "/", Vector2(x, base - 5), COL_DIM)
		var mag_text := "%d" % shown
		x -= PixelFont.width(mag_text, 2) + 3      # room for the big digits' shadow
		PixelFont.draw(self, mag_text, Vector2(x, base - 10), COL_TEXT if shown > 0 else COL_RED, 2)
		if slot.mag == 0 and slot.reserve == 0 and player.reload_left <= 0.0:
			PixelFont.draw_centered(self, "NO AMMO", size.x / 2.0, size.y / 2.0 + 18, COL_RED)
	elif w.id == "medkit":
		var n_text := "%d" % slot.count
		x -= PixelFont.width(n_text, 2)
		PixelFont.draw(self, n_text, Vector2(x, base - 10), COL_TEXT if slot.count > 0 else COL_RED, 2)
	else:
		x += 6                         # fists: just the icon
	GunIcons.draw(self, w.id, Vector2(x - 6, base), COL_TEXT)


# --- life sim: cash, fullness, hands, prompts, shop menu, subtitles --------------
func _draw_life(size: Vector2) -> void:
	_draw_hunger(size)
	# Cash, bottom left, level with the ammo count.
	if _cash_a > 0.0:
		var cash_col := COL_TEXT.lerp(COL_CASH, _cash_flash)
		cash_col.a = _cash_a
		PixelFont.draw(self, "$", Vector2(8, size.y - 18), Color(COL_CASH, _cash_a), 2)
		PixelFont.draw(self, str(player.cash), Vector2(17, size.y - 18), cash_col, 2)
	if player.dead:
		return
	var cx := size.x / 2.0
	# What's in your hand, and what you can do with it.
	var hands: FoodHands = player.hands
	if hands.holding():
		var name: String = Food.MENU[hands.held_id].name
		var line := name + "    CLICK EAT   RIGHT CLICK DROP" if hands.state == FoodHands.State.HOLD else name
		var w := PixelFont.width(line) + 10
		_px(Rect2(cx - w / 2.0, size.y - 21, w, 11), COL_PANEL)
		PixelFont.draw_centered(self, line, cx, size.y - 18, COL_FOOD)
	elif player.interact_target is WeaponPickup:
		_draw_gun_card(size, player.interact_target, player.interact_text)
	elif player.interact_text != "":
		var w := PixelFont.width(player.interact_text) + 10
		_px(Rect2(cx - w / 2.0, size.y - 21, w, 11), COL_PANEL)
		PixelFont.draw_centered(self, player.interact_text, cx, size.y - 18, COL_TEXT)
	if player.menu:
		_draw_menu(size)
	if _sub_t > 0.0:
		var c := COL_TEXT
		c.a = clampf(_sub_t * 2.0, 0.0, 1.0)
		var line := _sub_speaker + ": " + _sub_text
		var w := PixelFont.width(line) + 10
		_px(Rect2(cx - w / 2.0, size.y - 46, w, 11), Color(0, 0, 0, 0.5 * c.a))
		PixelFont.draw(self, _sub_speaker + ":", Vector2(cx - w / 2.0 + 5, size.y - 43), Color(COL_WARN, c.a))
		PixelFont.draw(self, _sub_text, Vector2(cx - w / 2.0 + 5 + PixelFont.width(_sub_speaker + ": "), size.y - 43), c)


## Gun on the ground: a small card with its icon and name, and the action
## underneath (E TAKE / E SWAP / E TAKE AMMO; no key on touch screens).
func _draw_gun_card(size: Vector2, pickup: WeaponPickup, prompt: String) -> void:
	var name: String = pickup.gun_name()
	var action := "TAKE AMMO" if prompt.contains("AMMO") else ("SWAP" if prompt.contains("SWAP") else "TAKE")
	if not TouchControls.active:
		action = "E  " + action
	var icon := GunIcons.size_of(pickup.gun_id)
	var text_w := maxf(PixelFont.width(name, 2), PixelFont.width(action))
	var w := 6.0 + icon.x + 7.0 + text_w + 7.0
	var h := 24.0
	var pos := Vector2(roundf(size.x / 2.0 - w / 2.0), size.y - 8.0 - h)
	_px(Rect2(pos, Vector2(w, h)), Color(0.05, 0.05, 0.06, 0.7))
	_px(Rect2(pos, Vector2(1, h)), COL_WARN)                   # thin accent edge
	GunIcons.draw(self, pickup.gun_id, pos + Vector2(6.0 + icon.x, roundf(h / 2.0 + icon.y / 2.0)), COL_TEXT)
	var tx := pos.x + 6.0 + icon.x + 7.0
	PixelFont.draw(self, name, Vector2(tx, pos.y + 4), COL_TEXT, 2)
	PixelFont.draw(self, action, Vector2(tx, pos.y + 16), COL_DIM)


## A shop or job board: one line per entry, greyed out when you can't take it.
## Menus may add menu_title(), menu_footer() and per-entry "detail"/"status".
func _draw_menu(size: Vector2) -> void:
	var m: Node = player.menu
	var entries: Array = m.menu_entries()
	var title: String = m.menu_title() if m.has_method("menu_title") else "DELI"
	var footer: String = m.menu_footer() if m.has_method("menu_footer") else ""
	var col_title := COL_FOOD if title == "DELI" else COL_CASH
	var w := 120.0
	var rows := 0
	for e in entries:
		rows += 2 if e.has("detail") else 1
		w = maxf(w, PixelFont.width("%s  %s" % [e.key, e.name]) + 40.0)
	var h := 30.0 + rows * 10.0 + (10.0 if footer != "" else 0.0)
	var pos := Vector2(size.x / 2.0 + 40, size.y / 2.0 - h / 2.0 - 10)
	_px(Rect2(pos, Vector2(w, h)), Color(0.07, 0.05, 0.04, 0.85))
	_px(Rect2(pos, Vector2(w, 1)), col_title)
	_px(Rect2(pos + Vector2(0, h - 1), Vector2(w, 1)), col_title)
	PixelFont.draw(self, title, pos + Vector2(6, 5), col_title, 2)
	var y := pos.y + 19
	for e in entries:
		var c := COL_TEXT if e.affordable else COL_DIM
		PixelFont.draw(self, "%s  %s" % [e.key, e.name], Vector2(pos.x + 6, y), c)
		var price: String = e.get("status", "")
		if price == "":
			price = "$%d" % e.price
		var pc := c if e.affordable or e.has("status") else COL_RED
		if e.get("status", "") != "":
			pc = COL_WARN if e.status == "ON IT" else COL_DIM
		elif e.has("detail"):
			pc = COL_CASH
		PixelFont.draw(self, price, Vector2(pos.x + w - 6 - PixelFont.width(price), y), pc)
		y += 10
		if e.has("detail"):
			PixelFont.draw(self, e.detail, Vector2(pos.x + 18, y - 2), COL_DIM)
			y += 10
	if footer != "":
		PixelFont.draw(self, footer, Vector2(pos.x + 6, y + 1), COL_DIM)
		y += 10
	PixelFont.draw(self, "E  LEAVE", Vector2(pos.x + 6, y + 1), COL_DIM)


# --- contractor jobs: tracker and waypoints --------------------------------------
func _draw_jobs(size: Vector2) -> void:
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs == null or player.dead:
		return
	var active := jobs.active_jobs()
	var y := 8.0
	var x := 80.0     # right of the minimap
	for j in active:
		var line := jobs.tracker_line(j)
		_px(Rect2(x - 2, y - 2, PixelFont.width(line) + 14, 9), COL_PANEL)
		_px(Rect2(x, y, 3, 5), COL_CASH)
		PixelFont.draw(self, line, Vector2(x + 6, y), COL_TEXT)
		y += 10.0
	var cam: Camera3D = player.camera()
	for wp in jobs.waypoints():
		_draw_waypoint(size, cam, wp.pos, wp.label)


## Your own map marker (set on the city map), drawn like a job target.
func _draw_marker(size: Vector2) -> void:
	if player.dead or not CityMap.has_waypoint() or player.scoped():
		return
	var w: Vector2 = CityMap.waypoint
	_draw_waypoint(size, player.camera(), Vector3(w.x, player.global_position.y + 1.2, w.y), "MARKER", CityMap.COL_MARK)


## A diamond over the target, clamped to the screen edge when it's off-screen.
func _draw_waypoint(size: Vector2, cam: Camera3D, pos: Vector3, label: String, tint := COL_CASH) -> void:
	var behind := cam.is_position_behind(pos)
	var p := cam.unproject_position(pos) * size / get_viewport().get_visible_rect().size
	var margin := 14.0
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
	p = p.round()
	var dist := roundi(player.global_position.distance_to(pos))
	var col := tint
	col.a = 0.75 + 0.25 * sin(_t * 4.0)
	for i in 4:   # stepped diamond
		_px(Rect2(p.x - i, p.y - 3 + i, 1 + i * 2, 1), col)
		_px(Rect2(p.x - i, p.y + 3 - i, 1 + i * 2, 1), col)
	_px(Rect2(p.x - 1, p.y - 1, 3, 3), Color(0.05, 0.08, 0.04, 0.8))
	var text := "%s %dM" % [label, dist]
	var half := PixelFont.width(text) / 2.0 + 2.0
	PixelFont.draw_centered(self, text, clampf(p.x, half, size.x - half), p.y + 6, Color(COL_TEXT, col.a))


# --- kill feed / messages ------------------------------------------------------
func _draw_feed(size: Vector2) -> void:
	var top := 8.0
	if GameSettings.show_fps:
		var fps := "%d FPS" % _fps
		var fc := COL_GREEN if _fps >= 55 else (COL_WARN if _fps >= 30 else COL_RED)
		PixelFont.draw(self, fps, Vector2(size.x - 8 - PixelFont.width(fps), top), fc)
		top += 9.0
	if _kills_a > 0.0:
		var label := "KILLS %d" % _kills
		PixelFont.draw(self, label, Vector2(size.x - 8 - PixelFont.width(label), top), Color(COL_TEXT, _kills_a))
	var y := 40.0
	for f in _feed:
		var col: Color = f.color
		col.a = clampf(f.t, 0.0, 1.0)
		PixelFont.draw_centered(self, f.text, size.x / 2.0, y, col)
		y += 8.0


## Top right, under the counters, no panel: the stat's name, its number
## rolling up to the new value with a "+1", and a thin bar whose tip grows
## and flares as the point goes in.
func _draw_stat_card(size: Vector2) -> void:
	if _stat_cards.is_empty() or player.dead or MapScreen.open:
		return
	var c: Dictionary = _stat_cards[0]
	var age := STAT_CARD_TIME - float(c.t)
	var a := clampf(age * 4.0, 0.0, 1.0) * clampf(float(c.t) * 2.5, 0.0, 1.0)
	var w := 92.0
	var right := size.x - 8
	var x := right - w + (1.0 - smoothstep(0.0, 0.3, age)) * 10.0     # slides in from the right
	var y := 30.0
	var info: Dictionary = Stats.INFO[c.stat]
	PixelFont.draw(self, info.name, Vector2(x, y), Color(COL_TEXT, a))
	# the number rolls: the old one slides up and out, the new one up and in
	var roll := smoothstep(0.55, 0.85, age)
	var old_n := "%d" % floori(c.from)
	var new_n := "%d" % floori(c.to)
	var nx := x + w
	if roll < 1.0:
		PixelFont.draw(self, old_n, Vector2(nx - PixelFont.width(old_n), y - roundf(roll * 5.0)), Color(COL_TEXT, a * (1.0 - roll)))
	if roll > 0.0:
		var pulse := 1.0 + 0.6 * (1.0 - smoothstep(0.85, 1.4, age))
		PixelFont.draw(self, new_n, Vector2(nx - PixelFont.width(new_n), y + roundf((1.0 - roll) * 5.0)), Color(COL_WARN.lerp(COL_TEXT, smoothstep(1.2, 2.2, age)) * Color(pulse, pulse, pulse, 1.0), a * roll))
	# "+1" pops in beside the number and drifts up a little
	var gained := floori(c.to) - floori(c.from)
	var plus := "+%d" % gained
	var pa := smoothstep(0.5, 0.7, age) * (1.0 - smoothstep(2.0, 2.6, age))
	PixelFont.draw(self, plus, Vector2(nx - PixelFont.width(new_n) - 4 - PixelFont.width(plus), y - roundf(smoothstep(0.5, 2.6, age) * 3.0)), Color(COL_WARN, a * pa))
	# the bar grows from the old value to the new one; its tip flares
	var fill := lerpf(c.from, c.to, smoothstep(0.45, 1.0, age)) / Stats.MAX
	var glow := smoothstep(0.45, 0.6, age) * (1.0 - smoothstep(1.0, 2.0, age))
	StatBar.draw(self, Rect2(x, y + 8, w, 2), fill, float(c.from) / Stats.MAX, a, glow)


# --- full-screen effects ---------------------------------------------------------
func _draw_vignette(size: Vector2) -> void:
	var a := _hurt * 0.5
	if player.health < 30.0 and not player.dead:
		a = maxf(a, 0.18 + 0.1 * sin(_t * 6.0))
	if a > 0.0:
		_frame(size, Color(0.6, 0.0, 0.0, a), 26)
	if _chill > 0.0:
		_px(Rect2(Vector2.ZERO, size), Color(0.4, 0.75, 0.8, _chill * 0.18))
		_frame(size, Color(0.6, 0.9, 1.0, _chill * 0.45), 20)


## Stepped border that gets more transparent toward the centre.
func _frame(size: Vector2, col: Color, depth: int) -> void:
	var steps := 4
	for i in steps:
		var c := col
		c.a *= 1.0 - float(i) / steps
		var d := float(depth) / steps
		var o := i * d
		_px(Rect2(o, o, size.x - 2 * o, d), c)
		_px(Rect2(o, size.y - o - d, size.x - 2 * o, d), c)
		_px(Rect2(o, o + d, d, size.y - 2 * o - 2 * d), c)
		_px(Rect2(size.x - o - d, o + d, d, size.y - 2 * o - 2 * d), c)


func _draw_death(size: Vector2) -> void:
	_px(Rect2(Vector2.ZERO, size), Color(0.08, 0.0, 0.0, 0.55))
	PixelFont.draw_centered(self, "LIGHTS OUT", size.x / 2.0, size.y / 2.0 - 20, COL_RED, 4)
	PixelFont.draw_centered(self, "WAKING UP AT HOME IN %d" % ceili(respawn_in), size.x / 2.0, size.y / 2.0 + 6, COL_TEXT)


func _draw_start(size: Vector2) -> void:
	_px(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var cx := size.x / 2.0
	var y := size.y / 2.0 - 54
	PixelFont.draw_centered(self, "FOGTOWN", cx, y, COL_WARN, 3)
	PixelFont.draw_centered(self, "COMBAT TEST", cx, y + 20, COL_DIM)
	var touch := TouchControls.active
	PixelFont.draw_centered(self, "TAP TO PLAY" if touch else "CLICK TO PLAY", cx, y + 34, COL_TEXT, 2)
	var lines := [
		"LEFT THUMB MOVE   PUSH FAR TO RUN",
		"SWIPE RIGHT SIDE TO LOOK",
		"AIM  HOLD OR TAP    FIRE  SLIDE TO AIM",
		"E TALK AND CARS   EAT AND DROP WHEN HOLDING FOOD",
		"THE CONTRACTOR ON THE CORNER HAS JOBS",
		"TAP THE MINIMAP FOR THE CITY MAP   II PAUSE",
	] if touch else [
		"WASD MOVE   SHIFT RUN   SPACE JUMP",
		"CTRL OR C CROUCH",
		"RIGHT MOUSE AIM  HOLD OR TAP",
		"LEFT MOUSE SHOOT",
		"R RELOAD   HOLD Q WEAPON WHEEL",
		"E TALK   CLICK EAT   RIGHT CLICK OR G DROP",
		"THE CONTRACTOR ON THE CORNER HAS JOBS",
		"TAB CITY MAP   ESC PAUSE AND SETTINGS",
	]
	for i in lines.size():
		PixelFont.draw_centered(self, lines[i], cx, y + 56 + i * 9, COL_TEXT)
