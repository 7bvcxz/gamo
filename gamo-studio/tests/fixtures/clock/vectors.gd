extends SceneTree
## T-CLK-ACCUM: evaluate the SDK runner's own static target_ticks and parse_speed on vectors written
## by the test (int64 values travel as strings: JSON numbers are doubles), so the runner's integer
## arithmetic is compared with BigInt and its speed grammar with src/core/clock.mjs.

func _initialize() -> void:
	var r: GDScript = load(OS.get_environment("GS_RUNNER"))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("GS_IN")))
	var out := {"targets": [], "speeds": []}
	for v: Array in data["targets"]:
		out["targets"].append(str(r.target_ticks(String(v[0]).to_int(), int(v[1]), int(v[2]), int(v[3]))))
	for t: String in data["speeds"]:
		out["speeds"].append(r.parse_speed(t))
	var f := FileAccess.open(OS.get_environment("GS_OUT"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit(0)
