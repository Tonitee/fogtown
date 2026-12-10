class_name GameView
extends Node
## Renders the 3D world into a texture (used by the blurred menus too).
##
## The window stretches in "viewport" mode on a 480x270 base (Antonio,
## 2026-12-09): the HUD and menus are drawn on the same low-res PS1 picture as
## the world and scaled up with it. The root viewport doesn't render 3D: a
## SubViewport the size of the base (480x270, wider on wide screens) renders
## the shared world through a camera that copies whichever camera is current
## (on foot, car or bike), and that picture is shown full screen with nearest
## filtering, so the world looks exactly as before.

static var texture: ViewportTexture    # the game picture, for blurred menus
static var vp: SubViewport
static var _holds := 0                 # full-screen menus covering the game (BlurBackdrop)

var _cam: Camera3D
var _rect: TextureRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	vp = SubViewport.new()
	vp.own_world_3d = false             # shares the root's World3D
	vp.size = _base_size()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.audio_listener_enable_3d = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_cam = Camera3D.new()
	vp.add_child(_cam)
	_cam.current = true
	texture = vp.get_texture()
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	_rect = TextureRect.new()
	_rect.texture = texture
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_rect)
	get_viewport().disable_3d = true
	get_viewport().size_changed.connect(_on_resized)
	RenderingServer.frame_pre_draw.connect(_sync)


## A full-screen menu covers the game and the game is paused: stop rendering
## the world (its last picture stays in the texture) until release().
static func hold() -> void:
	_holds += 1
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


static func release() -> void:
	_holds = maxi(_holds - 1, 0)
	if vp and _holds == 0:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _on_resized() -> void:
	vp.size = _base_size()
	if _holds > 0:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE   # redraw the frozen picture at the new size


func _exit_tree() -> void:
	_holds = 0
	if RenderingServer.frame_pre_draw.is_connected(_sync):
		RenderingServer.frame_pre_draw.disconnect(_sync)
	if is_inside_tree():
		get_viewport().disable_3d = false


func _base_size() -> Vector2i:
	var s := get_viewport().get_visible_rect().size
	return Vector2i(maxi(roundi(s.x), 1), maxi(roundi(s.y), 1))


## Right before each frame is drawn: match the game's current camera.
func _sync() -> void:
	if not is_instance_valid(_cam):
		return
	var src := get_viewport().get_camera_3d()
	if src == null or src == _cam:
		return
	_cam.global_transform = src.global_transform
	_cam.fov = src.fov
	_cam.near = src.near
	_cam.far = Graphics.far(src.far)   # GRAPHICS LOW draws less far
	_cam.keep_aspect = src.keep_aspect
	_cam.h_offset = src.h_offset
	_cam.v_offset = src.v_offset
	_cam.cull_mask = src.cull_mask
	_cam.environment = src.environment
	_cam.attributes = src.attributes
	_cam.projection = src.projection
	_cam.size = src.size


## A world point on screen, in 480x270 UI units (same as Camera3D.unproject_position before).
static func to_screen(cam: Camera3D, world: Vector3) -> Vector2:
	return cam.unproject_position(world)
