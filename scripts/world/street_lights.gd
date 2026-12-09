class_name StreetLights
extends Node
## Street lamps at night. Each lamp is a Marker3D in group "street_lamp" at
## its lantern (see add_lamp), with a glowing glass pane and a soft halo that
## the fog can't hide. Real light is the expensive part on the web build, so
## only a small pool of OmniLights exists; every few frames they hop to the
## lamps nearest the camera. Brightness follows the night_glow of DayNight.

const POOL := 6
const SODIUM := Color(1.0, 0.72, 0.42)
const RANGE := 16.0
const ENERGY := 4.0
## Lantern glass and halo look, shared by every lamp.
static var _glass_mat: StandardMaterial3D
static var _halo_mat: StandardMaterial3D

var _pool: Array[OmniLight3D] = []
var _lamps: Array[Node3D] = []
var _rescan := 0.0


## A lamp whose lantern glass (facing down) sits at `head`, in parent space.
static func add_lamp(parent: Node3D, head: Vector3) -> void:
	_make_materials()
	var m := Marker3D.new()
	m.position = head
	m.add_to_group("street_lamp")
	parent.add_child(m)
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 0.7)
	glass.mesh = q
	glass.rotation.x = PI / 2           # face the street below
	glass.position.y = -0.03
	glass.material_override = _glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(glass)
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(3.2, 3.2)
	halo.mesh = hq
	halo.position.y = -0.35
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(halo)


static func _make_materials() -> void:
	if _glass_mat:
		return
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass_mat.albedo_color = Color(0.35, 0.33, 0.3)
	_glass_mat.disable_fog = true
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_mat.disable_fog = true
	_halo_mat.no_depth_test = false
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.25, Color(1, 1, 1, 0.45))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32
	_halo_mat.albedo_texture = tex
	_halo_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_halo_mat.albedo_color = Color(SODIUM, 0.0)
	# far halos melt away instead of shining through the whole district
	_halo_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_halo_mat.distance_fade_min_distance = 70.0
	_halo_mat.distance_fade_max_distance = 30.0


func _ready() -> void:
	_make_materials()
	for i in POOL:
		var l := OmniLight3D.new()
		l.light_color = SODIUM
		l.omni_range = RANGE
		l.omni_attenuation = 1.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_pool.append(l)


func _process(delta: float) -> void:
	var night := DayNight.night
	_glass_mat.albedo_color = Color(0.35, 0.33, 0.3).lerp(Color(1.0, 0.86, 0.6), night)
	_halo_mat.albedo_color = Color(SODIUM, 0.55 * night)
	_rescan -= delta
	if _rescan > 0.0:
		return
	_rescan = 0.25
	if _lamps.is_empty():
		for n in get_tree().get_nodes_in_group("street_lamp"):
			_lamps.append(n)
	var cam := get_viewport().get_camera_3d()
	if night < 0.02 or cam == null:
		for l in _pool:
			l.visible = false
		return
	var from := cam.global_position
	var near := _lamps.duplicate()
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for i in POOL:
		var l := _pool[i]
		if i >= Graphics.lamp_lights() or i >= near.size() or near[i].global_position.distance_to(from) > 60.0:
			l.visible = false
			continue
		l.visible = true
		l.global_position = near[i].global_position + Vector3(0, -2.5, 0)
		l.light_energy = ENERGY * night
