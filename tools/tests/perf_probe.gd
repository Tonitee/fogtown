extends SceneTree
## Draw-call probe, run in the real game with a GPU context (not --headless):
##   xvfb-run -a godot --rendering-driver opengl3 -s tools/tests/perf_probe.gd
## Stands the player beside street lamps spread over the whole city, looks
## four ways at each, and prints the average draw calls, triangles and
## objects drawn per frame, at 13:00 and at 22:00.
## Env: BATCH=0 (no merging), HOUR=13 (only that hour), SPOTS=12, GRAPHICS=low|high, FPS=1 (also
## print fps; noisy under software rendering).

var player: CharacterBody3D


func _init() -> void:
	StaticBatch.enabled = OS.get_environment("BATCH") != "0"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	current_scene = main
	for i in 10:
		await process_frame
	var gq := OS.get_environment("GRAPHICS")
	if gq != "":
		Graphics.set_quality(Graphics.LOW if gq == "low" else Graphics.HIGH)
	player = get_first_node_in_group("player")
	for h in get_nodes_in_group("hideouts"):
		for g in h.guards + h.dogs:
			g.process_mode = Node.PROCESS_MODE_DISABLED
	for e in get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var lamps: Array = get_nodes_in_group("street_lamp")
	lamps.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.x + a.global_position.z * 0.37 < b.global_position.x + b.global_position.z * 0.37)
	var n := int(OS.get_environment("SPOTS")) if OS.get_environment("SPOTS") != "" else 12
	var spots: Array[Vector3] = []
	for i in n:
		var l: Node3D = lamps[int(float(i) / n * lamps.size())]
		spots.append(l.global_position + Vector3(1.2, 0.2, 1.2))
	var hours := [13.0, 22.0]
	if OS.get_environment("HOUR") != "":
		hours = [float(OS.get_environment("HOUR"))]
	print("PERF meshes=%d spots=%d merged=%d chunks=%d" % [_count(main, "MeshInstance3D"), spots.size(), StaticBatch.merged, StaticBatch.chunks])
	for h in hours:
		WorldClock.minutes = h * 60.0
		var draws := 0.0
		var tris := 0.0
		var objs := 0.0
		var fps := 0.0
		var vis := 0.0
		var shad := 0.0
		var k := 0
		for p in spots:
			for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:
				player.teleport(p, yaw)
				for f in 8:
					await process_frame
				draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				objs += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
				fps += Engine.get_frames_per_second()
				vis += GameView.vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
				shad += GameView.vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
				k += 1
		print("PERF %02d:00 draws=%.0f (camera %.0f, sun shadow %.0f) tris=%.0fk objects=%.0f%s" % [h, draws / k, vis / k, shad / k, tris / k / 1000.0, objs / k,
			(" fps=%.1f" % (fps / k)) if OS.get_environment("FPS") != "" else ""])
	quit()


func _count(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _count(ch, cls)
	return c
