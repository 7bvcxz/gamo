extends SceneTree
## Contact sheets: every atlas composited over three backgrounds (soil, grass,
## near-black) with the cell borders, anchor crosses and content boxes drawn, so
## halos, clipping and drift are visible instead of argued about.
##   godot --headless --path quadrillion-corn --script res://tools/art/contact.gd -- [outdir]
## Output: evidence/step03/contact-<atlas>-<bg>.png

const BGS := {"soil": Color("#6b4423"), "grass": Color("#7a9a2e"), "dark": Color("#101010")}

func _initialize() -> void:
	var out: String = "evidence/step03"
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/manifest.json"))
	for aname in manifest["atlases"]:
		var info: Dictionary = manifest["atlases"][aname]
		var atlas := Image.load_from_file(ProjectSettings.globalize_path("res://" + info["file"]))
		atlas.convert(Image.FORMAT_RGBA8)
		for bg in BGS:
			var sheet := Image.create(atlas.get_width(), atlas.get_height(), false, Image.FORMAT_RGBA8)
			sheet.fill(BGS[bg])
			sheet.blend_rect(atlas, Rect2i(0, 0, atlas.get_width(), atlas.get_height()), Vector2i.ZERO)
			for sname in manifest["sprites"]:
				var sp: Dictionary = manifest["sprites"][sname]
				if sp["atlas"] != aname:
					continue
				var r: Array = sp["rect"]
				_box(sheet, Rect2i(r[0], r[1], r[2], r[3]), Color(1, 1, 1, 0.35))
				if sp.has("content"):
					var c: Array = sp["content"]
					_box(sheet, Rect2i(c[0], c[1], c[2], c[3]), Color(0.2, 0.9, 1.0, 0.8))
				var a: Array = sp["anchor"]
				_cross(sheet, Vector2i(r[0] + a[0], r[1] + a[1]), Color(1, 0.1, 0.1))
			var path: String = ProjectSettings.globalize_path("res://%s/contact-%s-%s.png" % [out, aname, bg])
			sheet.save_png(path)
			print("wrote ", path)
	quit(0)

func _box(img: Image, r: Rect2i, c: Color) -> void:
	for x in range(r.position.x, r.end.x):
		_px(img, x, r.position.y, c)
		_px(img, x, r.end.y - 1, c)
	for y in range(r.position.y, r.end.y):
		_px(img, r.position.x, y, c)
		_px(img, r.end.x - 1, y, c)

func _cross(img: Image, p: Vector2i, c: Color) -> void:
	for k in range(-5, 6):
		_px(img, p.x + k, p.y, c)
		_px(img, p.x, p.y + k, c)

func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, img.get_pixel(x, y).blend(c))
