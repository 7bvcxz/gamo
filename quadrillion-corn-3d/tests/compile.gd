extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Every script of the game is compiled, those no other test opens too. Exit 1 names the ones that are not.
func _initialize() -> void:
	var bad := 0
	var folders := ["res://src", "res://src/view", "res://tests", "res://tests/play"]
	for folder: String in folders:
		for f in DirAccess.get_files_at(folder):
			if f.ends_with(".gd"):
				var s: GDScript = load(folder + "/" + f)
				if s == null or not s.can_instantiate():
					bad += 1
					print("FAIL %s/%s does not compile" % [folder, f])
	print("compile %s" % ("OK" if bad == 0 else "FAILED %d" % bad))
	quit(bad)
