class_name Minimap
extends Control
## Round minimap in the bottom-left corner of the HUD (top left on phones). It turns with the camera
## (what's ahead is always up) and zooms out as you drive faster. Shows the
## streets and buildings, you, cars, enemies close by, the city's key places
## and the contractor's job targets; home and job targets stick to the rim
## when they're off the map. A tap on it opens the full map on phones.

const MAP_SHADER := preload("res://shaders/psx_map.gdshader")
const RADIUS := 28.0
const CENTER := Vector2(37.5, 37.5)         # HUD pixels
const ZOOM_FOOT := 0.8                       # HUD pixels per metre
const ZOOM_FAST := 0.4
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.size = size
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(delta: float) -> void:
	_t += delta
	# Bottom left; on phones it stays top left (the touch buttons own the bottom).
	var c := CENTER if TouchControls.active else Vector2(CENTER.x, get_viewport_rect().size.y - CENTER.y)
	position = c - Vector2(RADIUS + 1, RADIUS + 1)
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
	pass       # no frame: the map fades out at its rim


## Everything on top of the map, in UIKit's fine units.
func _draw_overlay() -> void:
	var o := _overlay
	UIKit.begin(o)
	var K := UIKit.K
	var c := Vector2(RADIUS + 1, RADIUS + 1) * K
	var R := RADIUS * K
	var inner := R - 18.0
	var to := func(w: Vector2) -> Vector2: return c + _to_screen(w) * K
	# your route, under everything else
	CityMap.draw_route_line(o, to, c, R - 8.0, 5.0)
	# key places
	for s in CityMap.spots:
		var p := _to_screen(s.pos) * K
		if p.length() <= inner:
			UIKit.spot(o, s.kind, c + p, 13.0)
		elif s.kind == "home":
			UIKit.spot(o, s.kind, c + p.normalized() * inner, 13.0, 0.85)
	# cars: small dim boxes along their heading
	for car in get_tree().get_nodes_in_group("cars"):
		if car == player.vehicle:
			continue    # you're the arrow
		var p := _to_screen(_xz(car.global_position)) * K
		if p.length() > R - 8.0:
			continue
		var f3: Vector3 = car.global_basis.z     # cars drive along +Z
		var f := _rot_dir(Vector2(f3.x, f3.z)).normalized()
		var r := Vector2(-f.y, f.x)
		var L := 9.0 * _zoom / ZOOM_FOOT
		var W := 4.5 * _zoom / ZOOM_FOOT
		var col := Color(1, 1, 1, 0.35) if not car.get("wrecked") else Color(1, 1, 1, 0.15)
		o.draw_colored_polygon(PackedVector2Array([c + p + f * L + r * W, c + p + f * L - r * W, c + p - f * L - r * W, c + p - f * L + r * W]), col)
	# search circles and found hideouts
	if Leads.me:
		for h in Leads.hideouts(get_tree()):
			var cir: Dictionary = Leads.me.circle(h.hideout_id)
			if not cir.is_empty():
				var cp := _to_screen(cir.center) * K
				var rr: float = cir.radius * _zoom * K
				if cp.length() - rr < R:
					UIKit.ring(o, c + cp, rr, Color(UIKit.YEL, 0.6), 2.0)
			elif not Leads.is_hidden(h) and not h.cleared:
				var hp := _to_screen(_xz(h.door_world())) * K
				if hp.length() <= inner:
					UIKit.disc(o, c + hp, 7.0, UIKit.RED)
	# enemies close by (not the crews of hideouts you haven't found)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead or Leads.hides(e):
			continue
		var p := _to_screen(_xz(e.global_position)) * K
		if p.length() > R - 8.0:
			continue
		UIKit.disc(o, c + p, 5.0, UIKit.SPIRIT if e is Yurei else UIKit.RED)
	# your marker, stuck to the rim when far
	if CityMap.has_waypoint():
		var p := _to_screen(CityMap.waypoint) * K
		UIKit.spot(o, "mark", c + (p if p.length() <= inner else p.normalized() * inner), 13.0)
	# job targets, stuck to the rim when far
	var jobs := get_tree().get_first_node_in_group("daily_jobs") as DailyJobs
	if jobs:
		for wp in jobs.waypoints():
			var p := _to_screen(_xz(wp.pos)) * K
			if p.length() > inner:
				p = p.normalized() * inner
			UIKit.disc(o, c + p, 12.0, Color(UIKit.DARK, 0.85))
			UIKit.icon(o, "pin", c + p, 18.0, Color(UIKit.YEL, 0.75 + 0.25 * sin(_t * 4.0)), 1.9)
	# you
	UIKit.arrow(o, c, 11.0, UIKit.YEL, _rot_dir(Minimap.facing(player)))
	# a faint rim and north
	UIKit.ring(o, c, R - 1.0, Color(1, 1, 1, 0.22), 1.5)
	var n := c + _rot_dir(Vector2(0, -1)).normalized() * (R + 16.0)
	UIKit.text(o, Vector2(n.x, UIKit.mid(n.y, 20)), "N", 20, Color(1, 1, 1, 0.85), 0, 600)
	UIKit.end(o)


## A world direction turned into the minimap's screen space.
func _rot_dir(d: Vector2) -> Vector2:
	var f := _fwd()
	var r := Vector2(-f.y, f.x)
	return Vector2(d.dot(r), -d.dot(f))
