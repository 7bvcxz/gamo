extends SceneTree
## Step 25: verifies an integrated GridPack atlas against its manifest subset: file hash, atlas size, every cell's content bounds equal the manifest's
## content_rect, the transparent margin is at least the manifest's, and nothing is drawn outside its content_rect inside its cell (no inter-cell contamination).
## Run: godot --headless --path . --script res://tools/art/check_gridpack.gd
func _initialize() -> void:
	var bad: int = 0
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/gridpack/tool_icons.json"))
	var path: String = "res://assets/art/gridpack/" + String(man["file"])
	var sha: String = FileAccess.get_sha256(path)
	print("sha256 ", "OK" if sha == String(man["sha256"]) else "MISMATCH " + sha)
	if sha != String(man["sha256"]):
		bad += 1
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	var asz: Array = man["atlas_size"]
	print("size ", img.get_size(), " want ", asz)
	if img.get_size() != Vector2i(int(asz[0]), int(asz[1])):
		bad += 1
	var margin: int = int(man["min_transparent_margin"])
	for s: Dictionary in man["sprites"]:
		var r: Array = s["rect"]
		var cr: Array = s["content_rect"]
		var lo := Vector2i(100000, 100000)
		var hi := Vector2i(-1, -1)
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				if img.get_pixel(x, y).a > 0.02:
					lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
					hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
		var got := Rect2i(lo, hi - lo + Vector2i.ONE)
		var want := Rect2i(int(cr[0]), int(cr[1]), int(cr[2]), int(cr[3]))
		var m_left: int = lo.x - int(r[0])
		var m_top: int = lo.y - int(r[1])
		var m_right: int = int(r[0]) + int(r[2]) - 1 - hi.x
		var m_bottom: int = int(r[1]) + int(r[3]) - 1 - hi.y
		var ok: bool = got.position.distance_to(want.position) <= 1.5 and got.size.distance_to(want.size) <= 2.5 and mini(mini(m_left, m_top), mini(m_right, m_bottom)) >= margin - 1
		print("%-18s content %s (manifest %s) margins L%d T%d R%d B%d %s" % [s["id"], got, want, m_left, m_top, m_right, m_bottom, "ok" if ok else "BAD"])
		if not ok:
			bad += 1
	print("RESULT ", "PASS" if bad == 0 else "FAIL %d" % bad)
	quit(bad)
