class_name Minimap
extends Control
## Round minimap in the top-left corner of the HUD. It turns with the camera
## (what's ahead is always up) and zooms out as you drive faster. Shows the
## streets and buildings, you, cars, enemies close by, the city's key places
## and the contractor's job targets; home and job targets stick to the rim
## when they're off the map. A tap on it opens the full map on phones.

const MAP_SHADER := preload("res://shaders/psx_map.gdshader")
const RADIUS := 31.0
const CENTER := Vector2(6 + 32, 6 + 32)     # HUD pixels
const ZOOM_FOOT := 1.0                       # HUD pixels per metre
const ZOOM_FAST := 0.5
const COL_TEXT := Color(0.92, 0.89, 0.8)
const COL_DIM := Color(0.6, 0.58, 0.52)
const COL_WARN := Color(0.95, 0.75, 0.25)
const COL_CASH := Color(0.62, 0.8, 0.5)
const COL_ENEMY := Color(0.92, 0.22, 0.17)
const COL_SPIRIT := Color(0.62, 0.88, 0.95)

var player: Node3D
var hud: Control

var _map: ColorRect
var _overlay: Control
var _mat: ShaderMaterial
var _zoom := ZOOM_FOOT
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = CENTER - Vector2(RADIUS + 1, RADIUS + 1)
	size = Vector2(RADIUS * 2 + 2, RADIUS * 2 + 2)
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	_mat.set_shader_parameter("circle", true)
	_map = ColorRect.new()
	_map.material = _mat
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.position = Vector2.ONE
	_map.size = Vector2(RADIUS * 2, RADIUS * 2)
	add_child(_map)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.size = size
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(delta: float) -> void:
	_t += delta
	visible = _should_show()
	if not visible:
		return
	if CityMap.texture and _mat.get_shader_parameter("map_tex") != CityMap.texture:
		_mat.set_shader_parameter("map_tex", CityMap.texture)
		_mat.set_shader_parameter("map_size", CityMap.size)
		_mat.set_shader_parameter("rect_size", _map.size)
	var speed := 0.0
	if player.vehicle:
		speed = absf(player.vehicle.speed)
	elif player.bike:
		speed = player.bike.speed
	_zoom = lerpf(_zoom, lerpf(ZOOM_FOOT, ZOOM_FAST, clampf(speed / 18.0, 0.0, 1.0)), clampf(delta * 2.0, 0.0, 1.0))
	CityMap.update_route(_xz(player.global_position))
	_mat.set_shader_parameter("center", CityMap.to_map(_xz(player.global_position)))
	_mat.set_shader_parameter("fwd", _fwd())
	_mat.set_shader_parameter("px_per_m", _zoom)
	_overlay.queue_redraw()
	queue_redraw()


func _should_show() -> bool:
	if player == null or not CityMap.ready():
		return false
	if player.dead or player.scoped():
		return false
	if hud and hud.show_start and not TouchControls.playing():
		return false
	return true


## Camera's flat forward direction: up on the minimap.
func _fwd() -> Vector2:
	var cam: Camera3D = player.camera()
	var f := -cam.global_basis.z
	var v := Vector2(f.x, f.z)
	return v.normalized() if v.length() > 0.01 else Vector2(0, -1)


## Which way the player (or the car they drive) faces, flat on the map.
static func facing(p: Node3D) -> Vector2:
	var f: Vector3
	if p.vehicle:
		f = p.vehicle.global_basis.z
	elif p.get("bike") and p.bike.riding:
		f = p.bike.global_basis.z
	else:
		var v: Node3D = p.get("_visual")
		f = -v.global_basis.z if v else -p.global_basis.z
	return Vector2(f.x, f.z)


static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## World x/z -> offset from the minimap's centre in HUD pixels.
func _to_screen(world: Vector2) -> Vector2:
	var f := _fwd()
	var r := Vector2(-f.y, f.x)
	var d := world - _xz(player.global_position)
	return Vector2(d.dot(r), -d.dot(f)) * _zoom


func _draw() -> void:
	# frame: dark ring with a lighter inner edge
	var c := Vector2(RADIUS + 1, RADIUS + 1)
	draw_circle(c, RADIUS + 1.5, Color(0.02, 0.02, 0.03, 0.85), true, -1.0, false)


func _draw_overlay() -> void:
	var o := _overlay
	var c := Vector2(RADIUS + 1, RADIUS + 1)
	var inner := RADIUS - 4.0
	# your route, under everything else
	CityMap.draw_route(o, func(w: Vector2) -> Vector2: return c + _to_screen(w), c, RADIUS - 2.0)
	# key places
	for s in CityMap.spots:
		var p := _to_screen(s.pos)
		if p.length() <= inner:
			CityMap.draw_icon(o, s.kind, c + p)
		elif s.kind == "home":
			CityMap.draw_icon(o, s.kind, c + p.normalized() * inner, 0.85)
	# cars
	for car in get_tree().get_nodes_in_group("cars"):
		var p := _to_screen(_xz(car.global_position))
		if p.length() > RADIUS - 2.0:
			continue
		var f3: Vector3 = car.global_basis.z     # cars drive along +Z
		var f := _rot_dir(Vector2(f3.x, f3.z))
		var mine: bool = car == player.vehicle
		if mine:
			continue    # you're the arrow
		var col := COL_DIM if not car.get("wrecked") else Color(0.25, 0.22, 0.2)
		CityMap.draw_car(o, c + p, f, col, _zoom)
	# enemies close by
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead:
			continue
		var p := _to_screen(_xz(e.global_position))
		if p.length() > RADIUS - 2.0:
			continue
		CityMap.draw_blip(o, c + p, COL_SPIRIT if e is Yurei else COL_ENEMY)
	# your marker, stuck to the rim when far
	if CityMap.has_waypoint():
		var p := _to_screen(CityMap.waypoint)
		CityMap.draw_icon(o, "mark", c + (p if p.length() <= inner else p.normalized() * inner))
	# job targets, stuck to the rim when far
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs:
		for wp in jobs.waypoints():
			var p := _to_screen(_xz(wp.pos))
			if p.length() > inner:
				p = p.normalized() * inner
			CityMap.draw_diamond(o, c + p, Color(COL_CASH, 0.75 + 0.25 * sin(_t * 4.0)))
	# you
	CityMap.draw_arrow(o, c, _rot_dir(Minimap.facing(player)), COL_WARN)
	# north marker on the rim
	var n := c + _rot_dir(Vector2(0, -1)) * (RADIUS - 0.5)
	o.draw_rect(Rect2((n - Vector2(3, 3)).round(), Vector2(7, 7)), Color(0.02, 0.02, 0.03, 0.9))
	PixelFont.draw(o, "N", (n - Vector2(1, 2)).round(), COL_TEXT, 1, false)
	o.draw_arc(c, RADIUS, 0.0, TAU, 64, Color(COL_DIM, 0.8), 1.0, false)
	# how to open the big map
	var hint := "MAP" if TouchControls.active else "TAB MAP"
	PixelFont.draw_centered(o, hint, c.x, c.y + RADIUS + 3, Color(COL_DIM, 0.7))


## A world direction turned into the minimap's screen space.
func _rot_dir(d: Vector2) -> Vector2:
	var f := _fwd()
	var r := Vector2(-f.y, f.x)
	return Vector2(d.dot(r), -d.dot(f))
