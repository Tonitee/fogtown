class_name BlurBackdrop
extends Control
## The game picture, blurred and darkened, drawn behind its parent's own
## drawing (pause menu, map). Full screen; ignores the mouse.
##
## Kept light: the menus pause the game, so the picture doesn't change while
## this shows. The blur is worked out once, at the game's own 480x270, into a
## small picture of its own; the world stops rendering (GameView.hold) and the
## screen just shows that small picture, smoothly scaled up. No per-frame blur
## at full screen resolution.

const SHADER := preload("res://shaders/ui_blur.gdshader")

var _vp: SubViewport
var _blur: ColorRect
var _view: TextureRect
var _held := false
var _redo := 0             # frames left to (re)render the blur


func _init(dark := 0.5, radius := 3.0) -> void:
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("dark", dark)
	m.set_shader_parameter("radius", radius)
	_blur = ColorRect.new()
	_blur.material = m
	_vp.add_child(_blur)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)


func _ready() -> void:
	(_blur.material as ShaderMaterial).set_shader_parameter("game", GameView.texture)
	get_viewport().size_changed.connect(func(): _redo = 3)


func _exit_tree() -> void:
	if _held:
		_held = false
		GameView.release()


func _process(_delta: float) -> void:
	var on := is_visible_in_tree()
	if on != _held:
		_held = on
		if on:
			GameView.hold()
			_redo = 3
		else:
			GameView.release()
	if not on:
		return
	if _redo > 0:
		# A few frames, so the (possibly resized) game picture is in before the last one.
		_redo -= 1
		if GameView.vp:
			_vp.size = GameView.vp.size
		_blur.size = Vector2(_vp.size)
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
