extends SceneTree
## Same views with and without StaticBatch, to check merging changes nothing:
##   xvfb-run -a godot --rendering-driver opengl3 -s tools/tests/batch_shots.gd
## Env: OUT=/tmp/shots (folder), BATCH=0 to switch merging off, HOUR=13,
## GRAPHICS=low.
## Saves OUT/<spot>_<view>.png from the 480x270 game picture.

func _init() -> void:
	StaticBatch.enabled = OS.get_environment("BATCH") != "0"
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/shots"
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	current_scene = main
	for i in 10:
		await process_frame
	if OS.get_environment("GRAPHICS") == "low":
		Graphics.set_quality(Graphics.LOW)
	var hour := float(OS.get_environment("HOUR")) if OS.get_environment("HOUR") != "" else 13.0
	for n in ["enemies", "traffic", "npcs"]:
		for e in get_nodes_in_group(n):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	for h in get_nodes_in_group("hideouts"):
		for g in h.guards + h.dogs:
			g.process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterBody3D = get_first_node_in_group("player")
	var lamps: Array = get_nodes_in_group("street_lamp")
	lamps.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.x + a.global_position.z * 0.37 < b.global_position.x + b.global_position.z * 0.37)
	for i in 8:
		var l: Node3D = lamps[int(i / 8.0 * lamps.size())]
		for v in 2:
			WorldClock.minutes = hour * 60.0
			player.teleport(l.global_position + Vector3(1.2, 0.2, 1.2), v * PI * 0.75)
			for f in 40:
				WorldClock.minutes = hour * 60.0
				await process_frame
			GameView.vp.get_texture().get_image().save_png("%s/%d_%d.png" % [out, i, v])
	print("SHOTS saved to ", out, " merged=", StaticBatch.merged)
	quit()
