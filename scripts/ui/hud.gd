extends Control
## Retro combat HUD, drawn by hand at the 480x270 internal resolution:
## crosshair that opens with spread, hit markers, health, ammo, damage
## direction arrows, enemy health bars, kill feed and the death screen.

const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_RED := Color(0.9, 0.18, 0.15)
const COL_HEALTH := Color(0.82, 0.78, 0.62)
const COL_PANEL := Color(0.05, 0.05, 0.06, 0.55)

var player: Node3D
var respawn_in := 0.0          # set by main while the death screen shows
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


func setup(p: Node3D) -> void:
	player = p
	p.hit_confirmed.connect(_on_hit)
	p.damaged.connect(_on_damaged)
	p.picked_up.connect(func(kind: String): message("+AMMO" if kind == "ammo" else "+HEALTH", COL_TEXT))


func message(text: String, color := COL_TEXT) -> void:
	_feed.push_front({"text": text, "t": 2.5, "color": color})
	if _feed.size() > 4:
		_feed.pop_back()


func enemy_killed(enemy: Node) -> void:
	_kills += 1
	message(enemy.display_name + " DOWN", COL_WARN)


func _on_hit(killed: bool, headshot: bool) -> void:
	_hit = 0.22
	_hit_kill = killed
	_hit_head = headshot
	if headshot:
		message("HEADSHOT", COL_RED)


func _on_damaged(amount: float, from_pos: Vector3, kind: String) -> void:
	_hurt = clampf(_hurt + amount / 25.0, 0.0, 1.0)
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
	if player:
		_shown_health = move_toward(_shown_health, player.health, delta * 60.0)
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var size := get_viewport_rect().size
	_draw_vignette(size)
	_draw_enemy_bars()
	if not player.dead:
		_draw_crosshair(size / 2.0)
		_draw_arrows(size / 2.0)
	_draw_health(size)
	_draw_ammo(size)
	_draw_feed(size)
	if show_debug:
		_px(Rect2(0, 0, size.x, 9), Color(0, 0, 0, 0.6))
		PixelFont.draw(self, player.debug_text(), Vector2(3, 2), COL_WARN)
	if player.dead:
		_draw_death(size)
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_draw_start(size)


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
	col.a = 0.55 + 0.45 * aim
	var len := 4.0
	var sh := Color(0, 0, 0, col.a * 0.7)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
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


# --- health ------------------------------------------------------------------
func _draw_health(size: Vector2) -> void:
	var x := 8.0
	var y := size.y - 22.0
	_px(Rect2(x - 3, y - 4, 112, 20), COL_PANEL)
	var hp: float = player.health
	var low := hp < 30.0
	var col := COL_HEALTH
	if low and fmod(_t, 0.6) < 0.3:
		col = COL_RED
	PixelFont.draw(self, "HP", Vector2(x, y), COL_DIM)
	PixelFont.draw(self, str(int(ceil(hp))), Vector2(x, y + 6), col, 1)
	# Ten chunky segments; the trailing "ghost" shows damage just taken.
	var bx := x + 16.0
	for i in 10:
		var seg := Rect2(bx + i * 9, y + 1, 7, 9)
		var lo := i * 10.0
		_px(seg, Color(0.15, 0.15, 0.16, 0.9))
		if _shown_health > lo:
			var f := clampf((_shown_health - lo) / 10.0, 0.0, 1.0)
			_px(Rect2(seg.position, Vector2(7, 9) * Vector2(f, 1)), Color(0.55, 0.15, 0.12))
		if hp > lo:
			var f2 := clampf((hp - lo) / 10.0, 0.0, 1.0)
			_px(Rect2(seg.position, Vector2(7, 9) * Vector2(f2, 1)), col)


# --- ammo --------------------------------------------------------------------
func _draw_ammo(size: Vector2) -> void:
	var slot: Dictionary = player.weapon()
	var w: Dictionary = slot.data
	var right := size.x - 8.0
	var y := size.y - 22.0
	_px(Rect2(right - 104, y - 4, 107, 20), COL_PANEL)
	PixelFont.draw(self, w.name, Vector2(right - 100, y), COL_DIM)
	var mag_col := COL_TEXT if slot.mag > 0 else COL_RED
	var mag_text := "%d" % slot.mag
	var res_text := "/%d" % slot.reserve
	var mx := right - PixelFont.width(res_text) - PixelFont.width(mag_text, 2) - 2
	PixelFont.draw(self, mag_text, Vector2(mx, y + 2), mag_col, 2)
	PixelFont.draw(self, res_text, Vector2(right - PixelFont.width(res_text), y + 6), COL_DIM)
	# One pip per round in the magazine.
	var pip_w := 2.0 if w.mag_size > 8 else 4.0
	for i in w.mag_size:
		var c := COL_WARN if i < slot.mag else Color(0.2, 0.2, 0.2, 0.8)
		_px(Rect2(right - 100 + i * (pip_w + 1), y + 8, pip_w, 4), c)
	if player.reload_left > 0.0:
		var t: float = 1.0 - player.reload_left / maxf(player.reload_total, 0.01)
		var cx := size.x / 2.0
		PixelFont.draw_centered(self, "RELOADING", cx, size.y / 2.0 + 18, COL_WARN)
		_px(Rect2(cx - 20, size.y / 2.0 + 25, 40, 2), Color(0, 0, 0, 0.6))
		_px(Rect2(cx - 20, size.y / 2.0 + 25, 40 * t, 2), COL_WARN)
	elif slot.mag == 0 and slot.reserve == 0:
		PixelFont.draw_centered(self, "NO AMMO", size.x / 2.0, size.y / 2.0 + 18, COL_RED)
	# Weapon slots
	for i in player.weapons.size():
		var sel: bool = i == player.current
		var label := "%d %s" % [i + 1, player.weapons[i].data.name]
		PixelFont.draw(self, label, Vector2(right - PixelFont.width(label), y - 22 + i * 7), COL_TEXT if sel else Color(COL_DIM, 0.6))


# --- kill feed / messages ------------------------------------------------------
func _draw_feed(size: Vector2) -> void:
	var label := "KILLS %d" % _kills
	PixelFont.draw(self, label, Vector2(size.x - 8 - PixelFont.width(label), 8), COL_TEXT)
	var y := 40.0
	for f in _feed:
		var col: Color = f.color
		col.a = clampf(f.t, 0.0, 1.0)
		PixelFont.draw_centered(self, f.text, size.x / 2.0, y, col)
		y += 8.0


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
	PixelFont.draw_centered(self, "BACK ON THE STREET IN %d" % ceili(respawn_in), size.x / 2.0, size.y / 2.0 + 6, COL_TEXT)


func _draw_start(size: Vector2) -> void:
	_px(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var cx := size.x / 2.0
	var y := size.y / 2.0 - 54
	PixelFont.draw_centered(self, "FOGTOWN", cx, y, COL_WARN, 3)
	PixelFont.draw_centered(self, "COMBAT TEST", cx, y + 20, COL_DIM)
	PixelFont.draw_centered(self, "CLICK TO PLAY", cx, y + 34, COL_TEXT, 2)
	var lines := [
		"WASD MOVE   SHIFT RUN   SPACE JUMP",
		"CTRL OR C CROUCH",
		"RIGHT MOUSE AIM  HOLD OR TAP",
		"LEFT MOUSE SHOOT",
		"R RELOAD   1 2 OR WHEEL SWITCH GUN",
		"ESC FREE THE MOUSE",
	]
	for i in lines.size():
		PixelFont.draw_centered(self, lines[i], cx, y + 56 + i * 9, COL_TEXT)
