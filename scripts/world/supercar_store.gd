class_name SupercarStore
extends Node3D
## Prestígio Automóveis: the supercar showroom on the District 4 ring road
## (Antonio, 2026-12-06, from three reference photos: a hypercar, an electric
## saloon and a sport saloon; the models are original designs). A glass-fronted
## box with a polished floor and the three cars on low turntable plinths. Walk
## up to a car and press E: its page lists the colours with the price; picking
## one buys it, and the car waits for you out front on the forecourt. Bought
## cars join your own cars (CarCareer, saved, Max services and tunes them);
## they don't race in the Touring Cup (a series for modified street cars).
##
## Built from boxes in the PS1 palette like Max's garage. All prices, names,
## specs and the place are first guesses awaiting Antonio's OK.
## World coordinates (this node sits at the origin).

const PSX_SHADER := preload("res://shaders/psx.gdshader")

## The building: x 198..226, z -76..-58, glass front (north) to the ring road.
const X0 := 198.0
const X1 := 226.0
const Z0 := -76.0
const Z1 := -58.0
const H := 5.2
const DOOR_X := Vector2(210.5, 213.5)
## Forecourt from the ring road's kerb to the glass; bought cars wait here.
const FORE_Z := -84.9
const DELIVERY := [Vector3(212.0, 0.0, -79.6), Vector3(203.0, 0.0, -79.6), Vector3(221.0, 0.0, -79.6)]
const DELIVERY_YAW := PI / 2           # nose east, along the road

## The cars on show: kit, name, price, blurb, plinth spot (x, z), yaw.
const MODELS := [
	{"kit": "hyper", "name": "STRALE HX", "price": 12000, "spec": "mid-engine hypercar · 230 km/h · two seats",
		"pos": Vector3(203.5, 0.0, -66.5), "yaw": 0.6},
	{"kit": "aero", "name": "LUMEN E7", "price": 4500, "spec": "electric fastback saloon · 170 km/h · glass roof",
		"pos": Vector3(212.0, 0.0, -64.0), "yaw": 0.0},
	{"kit": "gt", "name": "FERRO GT", "price": 6000, "spec": "sport saloon · 180 km/h · four seats",
		"pos": Vector3(220.5, 0.0, -66.5), "yaw": -0.6},
]
const COLOURS := [
	["ROSSO", Color(0.62, 0.06, 0.07)],
	["BORDEAUX", Color(0.36, 0.05, 0.08)],
	["ARGENTO", Color(0.66, 0.68, 0.7)],
	["BIANCO", Color(0.86, 0.87, 0.86)],
	["NERO", Color(0.08, 0.08, 0.09)],
	["BLU NOTTE", Color(0.08, 0.14, 0.32)],
	["GIALLO", Color(0.86, 0.66, 0.08)],
	["VERDE", Color(0.1, 0.32, 0.2)],
]
const SHOW_PAINT := [Color(0.36, 0.05, 0.08), Color(0.86, 0.87, 0.86), Color(0.62, 0.06, 0.07)]
const OPEN_HOURS := Vector2(9.0, 20.0)

const COL_FLOOR := Color(0.78, 0.78, 0.76)
const COL_WALL := Color(0.86, 0.86, 0.84)
const COL_DARK := Color(0.14, 0.14, 0.16)
const COL_STEEL := Color(0.5, 0.52, 0.55)
const COL_PLINTH := Color(0.22, 0.22, 0.24)
const COL_FORE := Color(0.5, 0.5, 0.5)

var player: Node3D
var menu_open := false
var _page := -1                         # which model's page is open
var _displays: Array[Car] = []
var _mats := {}


func _ready() -> void:
	add_to_group("supercar_store")
	_build_forecourt()
	_build_shell()
	_build_sign()
	_build_displays()
	Footsteps.add_zone(self, Vector3((X0 + X1) * 0.5, 0.0, (Z0 + Z1) * 0.5), Vector3(X1 - X0 - 0.6, 1.4, Z1 - Z0 - 0.6), "tile")
	CityMap.add_spot("showroom", Vector3((X0 + X1) * 0.5, 0, Z0 - 3.0))


static func is_open() -> bool:
	return WorldClock.between(OPEN_HOURS.x, OPEN_HOURS.y)


func _process(_delta: float) -> void:
	if menu_open and (player == null or _nearest(player) != _page):
		close_menu()


# --- building ------------------------------------------------------------------------
func _mat(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PSX_SHADER
		m.set_shader_parameter("albedo", col)
		_mats[key] = m
	return _mats[key]


func _box(center: Vector3, size: Vector3, col: Color, solid := true, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = maxi(0, ceili(size.x / 4.0) - 1)
	bm.subdivide_depth = maxi(0, ceili(size.z / 4.0) - 1)
	bm.subdivide_height = maxi(0, ceili(size.y / 4.0) - 1)
	mi.mesh = bm
	mi.material_override = mat if mat else _mat(col)
	mi.position = center
	mi.visibility_range_end = 120.0
	add_child(mi)
	if solid:
		EnvProps.add_collider(self, center - Vector3(0, size.y * 0.5, 0), 0.0, [[size, Vector3(0, size.y * 0.5, 0)]])
	return mi


func _glass_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.32, 0.42, 0.48, 0.28)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Concrete forecourt from the kerb to the glass, with bay lines.
func _build_forecourt() -> void:
	var conc := GroundKit.mat("asphalt", Vector2(4, 4))
	GroundKit.slab(self, X0 - 2.0, FORE_Z, X1 + 2.0, Z0, conc, 0.05)
	var body := StaticBody3D.new()
	body.position = Vector3((X0 + X1) * 0.5, 0.025, (FORE_Z + Z0) * 0.5)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(X1 - X0 + 4.0, 0.05, Z0 - FORE_Z)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	for x in [198.5, 207.5, 216.5, 225.5]:
		_box(Vector3(x, 0.056, -79.6), Vector3(0.12, 0.01, 4.6), Color(0.86, 0.84, 0.76), false)


func _build_shell() -> void:
	var t := 0.3
	var cx := (X0 + X1) * 0.5
	var cz := (Z0 + Z1) * 0.5
	_box(Vector3(cx, H * 0.5, Z1 - t * 0.5), Vector3(X1 - X0, H, t), COL_WALL)          # back
	_box(Vector3(X0 + t * 0.5, H * 0.5, cz), Vector3(t, H, Z1 - Z0), COL_WALL)          # sides
	_box(Vector3(X1 - t * 0.5, H * 0.5, cz), Vector3(t, H, Z1 - Z0), COL_WALL)
	# glass front: mullions, a band over the glass, the doorway in the middle
	var glass := _glass_mat()
	for seg in [[X0, DOOR_X.x], [DOOR_X.y, X1]]:
		var w: float = seg[1] - seg[0]
		_box(Vector3((seg[0] + seg[1]) * 0.5, 2.0, Z0 + 0.05), Vector3(w, 4.0, 0.06), Color.WHITE, true, glass)
	var x := X0
	while x <= X1 + 0.01:
		_box(Vector3(x, 2.0, Z0 + 0.05), Vector3(0.12, 4.0, 0.14), COL_DARK, false)
		x += 3.5
	for dx in [DOOR_X.x, DOOR_X.y]:
		_box(Vector3(dx, 2.0, Z0 + 0.05), Vector3(0.14, 4.0, 0.16), COL_DARK, false)
	_box(Vector3(cx, (4.0 + H) * 0.5, Z0 + 0.15), Vector3(X1 - X0, H - 4.0, 0.3), COL_DARK, false)
	_box(Vector3(cx, 0.05, Z0 + 0.05), Vector3(X1 - X0, 0.1, 0.16), COL_DARK, false)
	# roof with a deep canopy over the forecourt edge
	_box(Vector3(cx, H + 0.15, cz - 1.0), Vector3(X1 - X0 + 0.8, 0.3, Z1 - Z0 + 2.0), COL_DARK, false)
	# polished floor and a darker strip round the walls
	_box(Vector3(cx, 0.06, cz), Vector3(X1 - X0 - 0.4, 0.02, Z1 - Z0 - 0.4), COL_FLOOR, false)
	_box(Vector3(cx, 0.065, Z1 - 1.0), Vector3(X1 - X0 - 0.6, 0.02, 1.4), COL_PLINTH, false)
	# sales desk at the back with two chairs and a screen
	_box(Vector3(cx, 0.5, Z1 - 2.2), Vector3(3.2, 1.0, 0.9), COL_DARK)
	_box(Vector3(cx, 1.02, Z1 - 2.2), Vector3(3.3, 0.04, 1.0), COL_STEEL, false)
	_box(Vector3(cx + 0.6, 1.3, Z1 - 2.35), Vector3(0.7, 0.45, 0.04), Color(0.1, 0.2, 0.3), false)
	for k in [-0.8, 0.8]:
		_box(Vector3(cx + k, 0.25, Z1 - 3.3), Vector3(0.5, 0.5, 0.5), Color(0.5, 0.12, 0.1), false)
	# a couple of potted plants by the glass
	for p in [Vector3(X0 + 1.0, 0, Z0 + 1.0), Vector3(X1 - 1.0, 0, Z0 + 1.0)]:
		_box(p + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), COL_DARK)
		_box(p + Vector3(0, 0.95, 0), Vector3(0.8, 0.8, 0.8), Color(0.2, 0.36, 0.18), false)
	# ceiling light strips and real light
	for z in [-72.0, -66.0, -61.0]:
		_box(Vector3(cx, H - 0.1, z), Vector3(X1 - X0 - 3.0, 0.06, 0.25), Color(0.98, 0.98, 0.95), false)
	for lx in [204.0, 212.0, 220.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(lx, H - 0.8, -66.0)
		lamp.light_color = Color(1.0, 0.97, 0.92)
		lamp.light_energy = 1.3
		lamp.omni_range = 10.0
		add_child(lamp)


func _build_sign() -> void:
	var label := Label3D.new()
	label.text = "PRESTÍGIO AUTOMÓVEIS"
	label.font = load("res://fonts/BarlowCondensed-600.woff")
	label.font_size = 96
	label.pixel_size = 0.0075
	label.modulate = Color(0.92, 0.9, 0.84)
	label.outline_size = 0
	label.shaded = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.position = Vector3((X0 + X1) * 0.5, 4.62, Z0 - 0.02)
	label.rotation.y = PI
	add_child(label)


## The three cars on plinths. Display cars can't be driven, towed or shot up.
func _build_displays() -> void:
	for i in MODELS.size():
		var m: Dictionary = MODELS[i]
		var pl := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 3.0
		cm.bottom_radius = 3.0
		cm.height = 0.14
		cm.radial_segments = 16
		cm.rings = 1
		pl.mesh = cm
		pl.material_override = _mat(COL_PLINTH)
		pl.position = m.pos + Vector3(0, 0.07, 0)
		add_child(pl)
		var c := Car.new(SHOW_PAINT[i], m.kit)
		add_child(c)
		c.global_transform = Transform3D(Basis(Vector3.UP, m.yaw), m.pos + Vector3(0, 0.14, 0))
		c.remove_from_group("interactables")
		c.remove_from_group("cars")
		c.fuel = 0.0
		c.hold = true
		c.process_mode = Node.PROCESS_MODE_DISABLED
		_displays.append(c)
		var spot := DisplaySpot.new()
		spot.store = self
		spot.index = i
		spot.position = m.pos + Vector3(0, 1.0, 0)
		add_child(spot)


# --- interactable: E at a car on show ------------------------------------------------------
## Index of the display car the player stands next to, or -1.
func _nearest(p: Node3D) -> int:
	for i in _displays.size():
		if _displays[i]._footprint_distance(p.global_position) < 1.3:
			return i
	return -1


func prompt_for(i: int, p: Node3D) -> String:
	if menu_open or p.get("vehicle") != null or p.hands.holding() or _nearest(p) != i:
		return ""
	player = p
	return "E  %s  $%d" % [MODELS[i].name, MODELS[i].price]


func open_page(i: int, p: Node3D) -> void:
	player = p
	if not is_open():
		_hud_message("SHOWROOM OPENS AT 9 AM")
		return
	_page = i
	menu_open = true
	p.menu = self
	Sfx.play(self, "swap", null, -10.0)


func close_menu() -> void:
	menu_open = false
	_page = -1
	if player and player.menu == self:
		player.menu = null


func menu_title() -> String:
	return "%s · $%d" % [MODELS[_page].name, MODELS[_page].price] if _page >= 0 else ""


func menu_entries() -> Array:
	if _page < 0:
		return []
	var price: int = MODELS[_page].price
	var cash: int = player.cash if player else 0
	var out := []
	for k in COLOURS.size():
		out.append({"key": str(k + 1), "name": "BUY IN " + COLOURS[k][0], "price": price,
			"affordable": cash >= price, "swatch": COLOURS[k][1]})
	return out


func menu_footer() -> String:
	return String(MODELS[_page].spec).to_upper() if _page >= 0 else ""


func menu_hints() -> Array:
	return [["E", "LEAVE"]]


func menu_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	var k: int = event.physical_keycode
	if k == KEY_E or k == KEY_BACKSPACE:
		close_menu()
		return true
	if k >= KEY_1 and k <= KEY_9:
		menu_pick(k - KEY_1)
		return true
	return false


func menu_pick(i: int) -> void:
	if _page < 0 or i < 0 or i >= COLOURS.size():
		return
	var m: Dictionary = MODELS[_page]
	if player.cash < int(m.price):
		_hud_message("THE %s IS $%d" % [m.name, m.price])
		return
	var career := get_tree().get_first_node_in_group("car_career")
	if career == null:
		return
	player.add_cash(-int(m.price))
	Sfx.play(player, "register", null, -6.0)
	var spot := _free_delivery_spot()
	career.add_bought_car(m.kit, m.name, COLOURS[i][1], Transform3D(Basis(Vector3.UP, DELIVERY_YAW), spot))
	close_menu()
	_hud_message("YOUR %s IS WAITING OUT FRONT" % m.name)
	_display_paint(_page, COLOURS[i][1])


## A free bay on the forecourt (else the first one).
func _free_delivery_spot() -> Vector3:
	for s in DELIVERY:
		var free := true
		for c in get_tree().get_nodes_in_group("cars"):
			if (c as Node3D).global_position.distance_to(s) < 3.0:
				free = false
				break
		if free:
			return s
	return DELIVERY[0]


func _display_paint(_i: int, _col: Color) -> void:
	pass                                  # the show car keeps its colour


func _hud_message(text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.message(text)


## One per car on show: the E prompt sits at the car, so the player picks it
## by distance like any other interactable.
class DisplaySpot extends Node3D:
	var store: SupercarStore
	var index := 0

	func _ready() -> void:
		add_to_group("interactables")

	func interact_prompt(p: Node3D) -> String:
		return store.prompt_for(index, p)

	func interact(p: Node3D) -> void:
		store.open_page(index, p)
