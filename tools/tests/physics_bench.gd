extends SceneTree
## CPU cost of physics, run headless in the real game:
##   godot --headless -s tools/tests/physics_bench.gd
## Compare engines by dropping an override.cfg next to project.godot with
##   [physics]
##   3d/physics_engine="GodotPhysics3D"
## Walks the player around a street and Bar Gaivota (crews awake) and prints,
## per physics tick, the engine step and the physics scripts, plus the cost of
## one never-stuck check. Env: FRAMES (per spot, default 600).


func _init() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	current_scene = main
	WorldClock.minutes = 13.0 * 60.0
	var probe: Node = load("res://tools/tests/physics_probe.gd").new()
	get_root().add_child(probe)
	for i in 30:
		await process_frame
	var frames := int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 600
	print(await probe.run_spots(self, frames))
	quit(0)
