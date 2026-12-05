extends SceneTree
## Captures clean 3D frames (no UI) + the current UI for the modern-UI mockups.
## OUT env = output dir. SHOT env = which set.

var out := ""
var main: Node
var f := 0
var step := 0
var shots: Array = []

func _init() -> void:
	out = OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	var touch := OS.get_environment("FOG_TOUCH") == "1"
	if touch:
		TouchControls.active = true
		TouchControls.touched = true
		DisplayServer.window_set_size(Vector2i(1560, 720))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	WorldClock.minutes = float(OS.get_environment("HOUR")) * 60.0 if OS.get_environment("HOUR") != "" else 16.5 * 60.0


func _layers(on: bool) -> void:
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = on


func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("saved ", name, " ", img.get_size())


func _process(_d: float) -> bool:
	f += 1
	if not TouchControls.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var p = main.get("_player")
	var hud = main.get("_hud")
	if hud:
		hud.show_start = false
	if f == 5:
		var px := float(OS.get_environment("PX")) if OS.get_environment("PX") != "" else 3.0
		var pz := float(OS.get_environment("PZ")) if OS.get_environment("PZ") != "" else 14.0
		var yaw := float(OS.get_environment("YAW")) if OS.get_environment("YAW") != "" else 0.0
		p.teleport(Vector3(px, 0.1, pz), yaw)
		p.health = 24.0
		p.fullness = 60.0
		p.cash = 340
	if f == 90:
		_layers(false)
	if f == 92:
		_save("clean")
		_layers(true)
	if f == 94:
		_save("current_hud")
		# map data
		var img: Image = CityMap.texture.get_image()
		img.save_png(out + "/citymap.png")
		var meta := {"origin": [CityMap.origin.x, CityMap.origin.y], "size": [CityMap.size.x, CityMap.size.y],
			"player": [p.global_position.x, p.global_position.z],
			"spots": CityMap.spots.map(func(s): return {"kind": s.kind, "pos": [s.pos.x, s.pos.y]}),
			"labels": CityMap.labels.map(func(s): return {"text": s.text, "pos": [s.pos.x, s.pos.y]})}
		var fa := FileAccess.open(out + "/citymap.json", FileAccess.WRITE)
		fa.store_string(JSON.stringify(meta))
		fa.close()
		var ms = get_first_node_in_group("_none")
		for n in main.find_children("*", "MapScreen", true, false):
			ms = n
		ms.show_map()
	if f == 100:
		_save("current_map")
		for n in main.find_children("*", "MapScreen", true, false):
			n._set_tab(1)
	if f == 120:
		_save("current_char")
		for n in main.find_children("*", "CharacterView", true, false):
			n._vp.get_texture().get_image().save_png(out + "/hero.png")
		for n in main.find_children("*", "MapScreen", true, false):
			n.hide_map()
	if f == 126:
		var pm = main.get("_pause")
		pm._open()
	if f == 130:
		_save("current_pause")
		return true
	return false
