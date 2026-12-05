class_name BlurBackdrop
extends ColorRect
## The game picture, blurred and darkened, drawn behind its parent's own
## drawing (pause menu, map). Full screen; ignores the mouse.

const SHADER := preload("res://shaders/ui_blur.gdshader")


func _init(dark := 0.5, radius := 3.0) -> void:
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("dark", dark)
	m.set_shader_parameter("radius", radius)
	material = m


func _ready() -> void:
	(material as ShaderMaterial).set_shader_parameter("game", GameView.texture)
