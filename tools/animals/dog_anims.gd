extends SceneTree
## Turns models/animals/dog_anims.json (written by build_dog.py) into
## models/animals/dog_anims.res, an AnimationLibrary for the dog scene.
## Blender (x, y, z) -> Godot (x, z, -y); quaternions the same way.
## Run: godot --headless -s tools/animals/dog_anims.gd

func _init() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://models/animals/dog_anims.json"))
	var dog: Node3D = (load("res://models/animals/dog.glb") as PackedScene).instantiate()
	var fps := float(data["fps"])
	var lib := AnimationLibrary.new()
	var clips: Dictionary = data["clips"]
	for clip in clips:
		var c: Dictionary = clips[clip]
		var anim := Animation.new()
		anim.length = (float(c["frames"]) - 1.0) / fps
		anim.loop_mode = Animation.LOOP_LINEAR if c["loop"] else Animation.LOOP_NONE
		var tracks: Dictionary = c["tracks"]
		for obj in tracks:
			var node := dog.find_child(String(obj).validate_node_name(), true, false)
			if node == null:
				push_error("no node " + obj)
				continue
			var path := NodePath(String(dog.get_path_to(node)))
			var t: Dictionary = tracks[obj]
			if not (t["rot"] as Dictionary).is_empty():
				var ti := anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(ti, path)
				for f in t["rot"]:
					var q: Array = t["rot"][f]
					anim.rotation_track_insert_key(ti, (float(f) - 1.0) / fps,
						Quaternion(q[1], q[3], -q[2], q[0]).normalized())
			if not (t["loc"] as Dictionary).is_empty():
				var ti := anim.add_track(Animation.TYPE_POSITION_3D)
				anim.track_set_path(ti, path)
				for f in t["loc"]:
					var l: Array = t["loc"][f]
					anim.position_track_insert_key(ti, (float(f) - 1.0) / fps, Vector3(l[0], l[2], -l[1]))
		anim.optimize()
		lib.add_animation(clip, anim)
	print("clips ", lib.get_animation_list())
	ResourceSaver.save(lib, "res://models/animals/dog_anims.res")
	dog.free()
	quit()
