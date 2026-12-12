extends SceneTree
## The sound files, audited by tools/audio/audit.py (peak, clipping, DC, one-shot
## length, click-free edges, the loop seam, rumble share), and the audit's own
## test: it must reject a clipped file and a loop with a hard seam.
const Kit = preload("res://tests/kit.gd")

func _initialize() -> void:
	var k := Kit.new("test_audio_assets")
	var root_dir: String = ProjectSettings.globalize_path("res://")
	var out: Array = []
	var code: int = OS.execute("python3", [root_dir + "tools/audio/audit.py"], out, true)
	var report: Variant = JSON.parse_string("".join(out))
	k.eq(code, 0, "the shipped audio passes the audit")
	k.ok(typeof(report) == TYPE_DICTIONARY, "the audit printed a report")
	if typeof(report) == TYPE_DICTIONARY:
		k.eq(report["failures"], [], "no violations in the shipped files")
		k.ok(int(report["files"]) >= 25, "every file was audited (%d)" % int(report["files"]))
		var wind: Dictionary = report["report"]["wind_loop"]
		k.ok(float(wind["loop_seam"]) < 0.01, "the wind loop's seam is continuous (%.4f)" % float(wind["loop_seam"]))
		k.ok(float(wind["rms_dbfs"]) < -25.0, "the bed is quiet (rms %.1f dBFS)" % float(wind["rms_dbfs"]))
		k.ok(float(wind["below_150hz_share"]) < 0.35, "the bed is not rumble")
		for name in report["report"]:
			k.ok(float(report["report"][name]["peak_dbfs"]) <= -1.0, "%s peaks under -1 dBFS" % name)
	# the audit must be able to fail
	var out2: Array = []
	var bad: int = OS.execute("python3", [root_dir + "tools/audio/audit.py", "--dir", root_dir + "tests/fixtures/audio_bad"], out2, true)
	k.eq(bad, 1, "the audit rejects a clipped file and a hard-seam loop")
	var text: String = "".join(out2)
	k.ok(text.contains("clipped") and text.contains("loop seam"), "and says why (clipping, loop seam)")
	var credits: String = FileAccess.get_file_as_string("res://assets/audio/CREDITS.md")
	for f in DirAccess.get_files_at("res://assets/audio"):
		if f.ends_with(".wav"):
			var stem: String = f.get_basename().rstrip("0123456789").rstrip("_")
			k.ok(credits.contains(stem), "%s has provenance in CREDITS.md" % f)
	quit(k.finish())
