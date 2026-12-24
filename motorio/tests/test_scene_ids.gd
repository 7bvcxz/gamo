extends SceneTree

## Every node of a scene has its own number written down (#230).
##
## Where it is not, Godot 4.7 makes one up each time the game is exported, so two builds of one commit differ in `Main.scn` and nobody can
## say from the outside that a build is the build of its source.

var failures := 0

func _initialize() -> void:
	var seen := {}
	for path in _scenes("res://"):
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if not line.begins_with("[node "):
				continue
			var found := RegEx.create_from_string("unique_id=(\\d+)").search(line)
			_assert(found != null, "%s: %s" % [path, line])
			if found != null:
				_assert(not seen.has(path + found.get_string(1)), "%s: %s is used once" % [path, found.get_string(1)])
				seen[path + found.get_string(1)] = true
	_assert(seen.size() >= 10, "the scenes were read (%d nodes)" % seen.size())
	print("PASS test_scene_ids" if failures == 0 else "FAIL test_scene_ids (%d)" % failures)
	quit(failures)

func _scenes(dir: String) -> Array[String]:
	var out: Array[String] = []
	for name in DirAccess.get_directories_at(dir):
		if not name.begins_with("."):
			out.append_array(_scenes(dir.path_join(name)))
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".tscn"):
			out.append(dir.path_join(name))
	return out

func _assert(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
	else:
		failures += 1
		print("  FAIL %s" % label)
