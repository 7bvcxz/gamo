extends SceneTree
## Camera calibration aid: draws the projected ground grid over a reference image
## so the elevation/yaw in spec.json can be judged against real fence lines and
## paths instead of guessed.
##   godot --headless --path quadrillion-corn --script res://tools/art/overlay.gd -- \
##       --ref 3 --elev 35 --yaw 40 --scale 95 --origin 700,262 --out evidence/step03/overlay.png
## Projection: rotate the top-down plane by yaw, squash y by sin(elevation).

func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i: int = args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var refs := ["gameplay-01-early-farm", "gameplay-02-mid-farm", "gameplay-03-late-popcorn"]
	var ref: int = int(_arg(args, "--ref", "3"))
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/spec.json"))
	var elev: float = float(_arg(args, "--elev", str(spec["camera"]["elevation_deg"])))
	var yaw: float = float(_arg(args, "--yaw", str(spec["camera"]["yaw_deg"])))
	var scale: float = float(_arg(args, "--scale", "95"))
	var o: PackedStringArray = _arg(args, "--origin", "700,262").split(",")
	var origin := Vector2(float(o[0]), float(o[1]))
	var out: String = _arg(args, "--out", "evidence/step03/overlay-ref%d-e%d-y%d.png" % [ref, int(elev), int(yaw)])
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://art_src/reference/%s.png" % refs[ref - 1]))
	img.convert(Image.FORMAT_RGBA8)
	var ph: float = deg_to_rad(yaw)
	var sn: float = sin(deg_to_rad(elev))
	var ax := Vector2(cos(ph), sin(ph) * sn) * scale
	var ay := Vector2(-sin(ph), cos(ph) * sn) * scale
	for i in range(-12, 13):
		_line(img, origin + ay * i - ax * 12.0, origin + ay * i + ax * 12.0, Color(1, 0.1, 0.9, 0.9) if i == 0 else Color(0.1, 0.9, 1, 0.55))
		_line(img, origin + ax * i - ay * 12.0, origin + ax * i + ay * 12.0, Color(1, 0.1, 0.9, 0.9) if i == 0 else Color(0.1, 0.9, 1, 0.55))
	var path: String = ProjectSettings.globalize_path("res://" + out)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	print("wrote ", path, "  elev=", elev, " yaw=", yaw, " x-axis slope=", ax.y / ax.x, " y-axis slope=", ay.y / ay.x)
	quit(0)

func _line(img: Image, a: Vector2, b: Vector2, c: Color) -> void:
	var n: int = int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
	for i in range(n):
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		var x: int = int(p.x)
		var y: int = int(p.y)
		if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
			img.set_pixel(x, y, img.get_pixel(x, y).blend(c))
