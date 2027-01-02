extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 53 (#286): one field seen from always the same places, near and far, with what the picture costs there. Rendered: tests/play.sh far_corn
## It is made to run on an older version of the game as well (only main, rules and the eye are used), so that two versions are seen from the same spot.
## FIXTURE: nobody walks: the player is put there. FIELDS=f01,f02 (default: one of 3,000, 5,000, 7,000 and 10,000), AWAY=3,8,14,... metres from its edge. DUG=1 cuts a hole and a lane into it.
## CARDS=1 draws what is far as pictures of a plant on crossed cards, cut out by their alpha, to compare: two cards a plant, then one, in the places of the shapes. The game does not have them.
## FINEST=1 draws every plant in its nearest shape, however far it is: what the coarser shapes should look like.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

## A place `away` metres from the edge of this field, over ground without corn all the way, and the point of the edge that is looked at: {} for none.
func place(k: int, away: float) -> Dictionary:
	var middle := Vector2.ZERO
	var cells: Array = r.field.cells_of(k)
	for id: int in cells:
		middle += r.field.centre(id)
	middle /= cells.size()
	for n in 64:
		var way := Vector2.from_angle(TAU * n / 64.0)
		var far := 0.0
		for s in range(0, 400):                                   # from its middle to where it ends
			var id: int = r.field.at(middle + way * s * 0.4)
			if id >= 0 and r.field.cluster_of[id] == k + 1:
				far = s * 0.4
		var edge := middle + way * far
		var clear := true
		for s in range(3, ceili(away / 0.4) + 4):
			var p := edge + way * s * 0.4
			var id: int = r.field.at(p)
			if id < 0 or r.field.cluster_of[id] != 0 or absf(r.ground(p) - r.ground(edge)) > 1.5 + away * 0.05:
				clear = false
				break
		if clear:
			return {"at": edge + way * away, "edge": edge}
	return {}

## A plant from its side as a picture, 64 by 160, a pixel 1.7 cm, clear where there is no plant: the triangles of the nearest shape, the farthest first.
func picture(of: ArrayMesh) -> ImageTexture:
	var a := of.surface_get_arrays(0)
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(at.size()))
	var tris: Array = []
	for i in range(0, order.size(), 3):
		tris.append([order[i], order[i + 1], order[i + 2], at[order[i]].z + at[order[i + 1]].z + at[order[i + 2]].z])
	tris.sort_custom(func(x: Array, y: Array) -> bool: return x[3] < y[3])
	var im := Image.create(64, 160, true, Image.FORMAT_RGBA8)
	im.fill(Color(DARK_GREEN, 0.0))
	for t: Array in tris:
		var p: Array = [t[0], t[1], t[2]].map(func(k: int) -> Vector2: return Vector2(32.0 + at[k].x * 40.0, 158.0 - at[k].y * 62.0))
		var c: Color = colours[t[0]].lerp(colours[t[1]], 0.5).lerp(colours[t[2]], 0.33)
		var low := Vector2i((p[0] as Vector2).min(p[1]).min(p[2]).floor()).clampi(0, 159)
		var top := Vector2i((p[0] as Vector2).max(p[1]).max(p[2]).ceil()).clampi(0, 159)
		for y in range(low.y, top.y + 1):
			for x in range(low.x, mini(top.x, 63) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), PackedVector2Array(p)):
					im.set_pixel(x, y, Color(c, 1.0))
	# a picture made smaller keeps as much of the plant: the alpha of each smaller one is raised until as many of its points are drawn as of the first
	im.generate_mipmaps()
	var data := im.get_data()
	var share := 0.0
	for k in im.get_mipmap_count() + 1:
		var from := im.get_mipmap_offset(k)
		var many := maxi(1, 64 >> k) * maxi(1, 160 >> k)
		var alphas: Array = range(many).map(func(i: int) -> int: return data[from + i * 4 + 3])
		alphas.sort()
		if k == 0:
			share = alphas.filter(func(v: int) -> bool: return v >= 128).size() / float(many)
			continue
		var at_least: int = maxi(1, alphas[clampi(int(many * (1.0 - share)), 0, many - 1)])
		for i in many:
			data[from + i * 4 + 3] = mini(255, data[from + i * 4 + 3] * 130 / at_least)
	im = Image.create_from_data(64, 160, true, Image.FORMAT_RGBA8, data)
	return ImageTexture.create_from_image(im)

const DARK_GREEN := Color("39702c")

## Four plants on cards: `each` of them across one another.
func cards(paint: Material, cell: float, each: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var foot := Vector3((i % 2 - 0.5) * cell, 0.0, (i / 2 - 0.5) * cell)
		for k in each:
			var side := Vector3(cos(i * 1.1 + 0.3 + k * PI / 2.0), 0.0, sin(i * 1.1 + 0.3 + k * PI / 2.0)) * 0.8
			for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_color(Color.WHITE)
				st.set_normal(Vector3(0.3, 0.85, 0.3).normalized())
				st.set_uv(Vector2(c.x, 1.0 - c.y))
				st.add_vertex(foot + side * (c.x - 0.5) * 2.0 + Vector3(0, c.y * 2.58, 0))
	var out := st.commit()
	out.surface_set_material(0, paint)
	return out

func use_cards(v: Node) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	var code: String = v.far.shader.code
	code = code.replace("void fragment() {\n\tALBEDO = shade;", "uniform sampler2D plant : source_color, filter_linear_mipmap, repeat_disable;\nvoid fragment() {\n\tvec4 of_it = texture(plant, UV);\n\tALBEDO = shade * of_it.rgb * 1.7;\n\tALPHA = of_it.a;\n\tALPHA_SCISSOR_THRESHOLD = 0.5;")
	assert("ALPHA_SCISSOR" in code)
	paint.shader.code = code
	for u: String in ["tints", "cell"]:
		paint.set_shader_parameter(u, v.far.get_shader_parameter(u))
	paint.set_shader_parameter("plant", picture(v.looks["whole"]))
	v.looks["clump"] = cards(paint, r.field.cell, 2)
	v.looks["bare"] = cards(paint, r.field.cell, 1)
	v.looks["hedge"] = cards(paint, r.field.cell, 1)
	v._eye = Vector2(INF, INF)

## Seconds of the processor that this game has used so far. What other work the machine does changes it little, the clock on the wall a lot.
func used() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0.0
	var parts := f.get_line().get_slice(") ", 1).split(" ")
	return (float(parts[11]) + float(parts[12])) / 100.0

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	if "title_first" in main:
		main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	main.set_qa(true)
	r = main.rules
	r.pen_at = r.PEN_GONE
	main.hud.visible = false
	for part in main.view.camera.get_children():                    # what is in the hand
		if part is Node3D:
			part.visible = false
	if OS.get_environment("FINEST") == "1":
		main.view.corn.reach = 40.0
	if OS.get_environment("CARDS") == "1":
		use_cards(main.view.corn)
	var wanted: Array = Array(OS.get_environment("FIELDS").split(",", false))
	if wanted.is_empty():
		for size: int in [3000, 5000, 7000, 10000]:
			for c: Dictionary in r.field.clusters:
				if int(c["size"]) == size and not place(r.field.clusters.find(c), 60.0).is_empty():
					wanted.append(c["id"])
					break
	var dists: Array = Array((OS.get_environment("AWAY") if OS.get_environment("AWAY") != "" else "2,7,11,15,20,28,36,48,64,90").split(",")).map(func(s: String) -> float: return float(s))
	var rows: Array = []
	for id: String in wanted:
		var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)
		for away: float in dists:
			var p := place(k, away)
			if p.is_empty():
				print("PLAY %s has no open place at %d m" % [id, away])
				continue
			var at: Vector2 = p["at"]
			var to: Vector2 = p["edge"] - at
			r.pos = Vector3(at.x, r.ground(at), at.y)
			r.yaw = atan2(-to.x, -to.y)
			r.pitch = -0.02
			if OS.get_environment("DUG") == "1":
				for id2: int in r.field.cells_of(k):
					var q: Vector2 = r.field.centre(id2) - p["edge"]
					var along: float = q.dot(to.normalized())
					var side: float = absf(q.dot(to.normalized().orthogonal()))
					if side < 1.4 or Vector2(along - 9.0, side).length() < 4.5:
						r.field.hp[id2] = 0
					elif side < 6.0 and side > 4.0:
						r.field.hp[id2] = r.field.full / 4
			main.view.resync()
			await h.ticks(3)
			main.set_physics_process(false)
			for i in 3:
				await process_frame
			var from := used()
			for i in 24:
				await process_frame
				await RenderingServer.frame_post_draw
			var row := {"field": id, "size": r.field.clusters[k]["size"], "away_m": away, "triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), "draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), "cpu_ms": snappedf((used() - from) / 0.024, 0.1)}
			rows.append(row)
			print("PLAY ", JSON.stringify(row))
			await h.shot("%s_%03d" % [id, away])
			ok(row["triangles"] <= 200000 and row["draw_calls"] <= 220, "%s from %d m is not too much to draw: %d triangles, %d things" % [id, away, row["triangles"], row["draw_calls"]])
			if "drawn" in h and away >= 28.0 and OS.get_environment("CARDS") != "1":
				var seen: int = await h.drawn(main.view.corn)
				ok(seen > 400, "and its corn is in the picture (%d points of it)" % seen)
			main.set_physics_process(true)
	h.write(OS.get_environment("PLAY_OUT") + "/far_corn.json", {"places": rows})
	print("play OK" if failures == 0 else "play FAILED: %d" % failures)
	await h.end(failures)
