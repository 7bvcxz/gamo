extends SceneTree
# Seeded misbehaviour for the isolation tests: writes wherever the test tells it to.
#   PROBE_ABS    an absolute path (e.g. inside another game's real user dir)
#   PROBE_HOME   a path relative to $HOME
func _initialize() -> void:
	for spec in [OS.get_environment("PROBE_ABS"), (OS.get_environment("HOME") + "/" + OS.get_environment("PROBE_HOME")) if OS.get_environment("PROBE_HOME") != "" else ""]:
		if spec == "": continue
		DirAccess.make_dir_recursive_absolute(spec.get_base_dir())
		var f := FileAccess.open(spec, FileAccess.WRITE)
		print("PROBE wrote ", spec, " ok=", f != null)
		if f: f.store_string("probe"); f.close()
	quit()
