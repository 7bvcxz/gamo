extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## The map as a picture, a pixel a cell:  godot --headless --path . --script res://tests/play/draw_map.gd -- <file.png> [seed ...]
const Rules := preload("res://src/rules.gd")
## The data of the world that is published: the world of regions, since 0.1.11 (#264).
func world() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	return data

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := args.slice(1) if args.size() > 1 else PackedStringArray(["0"])
	var sheet: Image = null
	for i in seeds.size():
		var data: Dictionary = world()
		if seeds[i] != "0":
			data["world"]["seed"] = seeds[i].to_int()
		var from := Time.get_ticks_usec()
		var r := Rules.new()
		r.begin(data, 1)
		var ms := (Time.get_ticks_usec() - from) / 1000.0
		var g: int = r.field.grid
		if sheet == null:
			sheet = Image.create(g * seeds.size(), g, false, Image.FORMAT_RGB8)
		for id in r.field.cluster_of.size():
			var k: int = r.field.cluster_of[id]
			var c := Color("a5c27a") if k == 0 else Color.from_hsv(fmod(k * 0.381, 1.0), 0.65, 0.55 + 0.4 * (int(r.field.clusters[k - 1]["size"]) / 10000.0))
			var at: Vector2 = r.field.centre(id)
			for s in r.solids:
				if s.has_point(at):
					c = Color("7c4f2a")
			sheet.set_pixel(id % g + g * i, id / g, c)
		print("seed %s: %.0f ms, %s" % [seeds[i], ms, r.field.clusters.map(func(x: Dictionary) -> String: return "%s %d" % [x["id"], x["size"]])])
	sheet.save_png(args[0])
	var r := Rules.new()                               # the game's own map in words, for a test in a browser to compare with
	r.begin(world(), 1)
	var f := FileAccess.open(args[0].get_basename() + ".json", FileAccess.WRITE)
	var doors := {}                                    # for each field, a place to stand before it: the first ground without corn south of its middle, its corn to the north
	for c: Dictionary in r.field.clusters:
		var at: int = r.field.at(Vector2(float(c["x"]), float(c["z"])))
		while r.field.standing(at) or not r.field.standing(at - r.field.grid):
			at += r.field.grid
		doors[c["id"]] = [r.field.centre(at).x, r.field.centre(at).y]
	f.store_string(JSON.stringify({"mark": r.field.mark(), "fields": r.field.clusters, "doors": doors}))
	f.close()
	quit()
