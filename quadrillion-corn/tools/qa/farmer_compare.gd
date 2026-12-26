extends SceneTree
## #188 / #193, the farmer's directions: the farmer the game has beside the candidates of both packs, each drawn as tall as she is in the
## game, on the game's own soil, at the pixel density of a phone (one game pixel = 2.4 device pixels, 844x390 at dpr 3 less the bars).
##   godot --headless --path . --script res://tools/qa/farmer_compare.gd -- <out.png>
const Pack := preload("res://tools/art/pack3.gd")
const GAME_H := 103.0
const DPR := 2.4

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var h: int = int(GAME_H * DPR)
	var sheet := Image.create(1720, h + 40, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#5d3b20"))
	var x: int = 10
	var ch := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/character.png"))
	ch.convert(Image.FORMAT_RGBA8)
	for r: Rect2i in [Rect2i(35, 26, 153, 206), Rect2i(35, 286, 151, 203)]:
		x = _put(sheet, ch.get_region(r), x, h)
	for n: int in [5, 7, 13, 24]:
		x = _put(sheet, Image.load_from_file(ProjectSettings.globalize_path("res://art_src/new_pack_v02/cells/A/%02d.png" % n)), x, h)
	for g: Array in [[2, "row1_1"], [3, "row1_1"], [2, "row2_1"]]:
		var im := Image.load_from_file(ProjectSettings.globalize_path("res://art_src/gridpack_v03/01_character_group_%d.png" % g[0]))
		im.convert(Image.FORMAT_RGBA8)
		var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art_src/gridpack_v03/manifest.json"))
		for a: Dictionary in man["atlases"]:
			for s: Dictionary in a["sprites"]:
				if s["id"] == "pose_group%d_%s" % g:
					var c: Array = s["content_rect"]
					x = _put(sheet, im.get_region(Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3]))), x, h)
	sheet.convert(Image.FORMAT_RGB8)
	sheet.save_png(out)
	quit(0)

func _put(sheet: Image, im: Image, x: int, h: int) -> int:
	im.convert(Image.FORMAT_RGBA8)
	var w: int = int(float(im.get_width()) * h / im.get_height())
	print("source %d px tall -> %d: x%.2f" % [im.get_height(), h, float(h) / im.get_height()])
	im.resize(w, h, Image.INTERPOLATE_LANCZOS)
	sheet.blend_rect(im, Rect2i(0, 0, w, h), Vector2i(x, 20))
	return x + w + 12
