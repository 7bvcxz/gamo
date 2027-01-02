extends "res://tests/test_controls.gd"
## What is seen and heard, as far as it can be counted without a glass: that the picture follows the rules' places, that nothing in the air grows with what
## is cut, that what is warmed up at the start is gone again, and that the player's own loudness and shaking are kept. How it looks is for tests/play.sh views.
const Farm := preload("res://src/view/farm.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Flights := preload("res://src/view/flights.gd")
const Build := preload("res://tools/build_ground.gd")
const CornView := preload("res://src/view/corn_view.gd")
const Settings := preload("res://src/settings.gd")
const Sound := preload("res://src/view/sound.gd")

func triangles(m: Mesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                         # what is asked here is not about the enclosure a farm begins in (tests/test_pen.gd)
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(2)
	var v: Node3D = main.view
	var r: RefCounted = main.rules
	var tells: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ground/yard.json"))
	ok(tells["drawn_from"] == Build.drawn_from(r.data), "the yard's ground was drawn from where the buildings are now (if not: tools/build_ground.gd)")
	var spawn := Vector2(r.data["spawn"]["x"], r.data["spawn"]["z"])
	var half := atan(tan(deg_to_rad(74.0) * 0.5) * 16.0 / 9.0)
	var beside_it := ["machine", "stall"].map(func(id: String) -> float: return absf(atan2(float(r.data[id]["x"]) - spawn.x, spawn.y - float(r.data[id]["z"]))))
	ok(v.camera.fov == 74.0 and beside_it.all(func(a: float) -> bool: return a < half - 0.1), "the first picture of a wide screen has the machine and the stall in it: %d and %d of %d degrees" % (beside_it + [half]).map(func(a: float) -> int: return int(rad_to_deg(a))))
	var words: GDScript = load("res://src/words.gd")
	var korean: Font = load("res://assets/fonts/NotoSansKR-subset.ttf")
	var missing := ""
	for key: String in words.WORDS:
		for letter: String in String(words.WORDS[key]["ko"]):
			if letter.unicode_at(0) > 127 and not korean.has_char(letter.unicode_at(0)):
				missing += letter
		if not (words.WORDS[key] as Dictionary).has_all(["en", "ko"]):
			missing += " " + key
	ok(missing == "" and ThemeDB.fallback_font.fallbacks.has(korean), "every Korean letter of the words is in the font, and the font is behind the engine's own (missing: '%s'; if not: tools/build_font.cjs)" % missing)
	# Step 20: the hand is one skin in each of its poses. Whole: every edge of the skin is the edge of exactly two triangles, so there is no open
	# end, no hole and no part that is only stuck into another. Smooth: a normal of length one in every corner. And not too much to draw.
	var gear: GDScript = load("res://src/view/gear.gd")
	var hands := {}
	for pose: String in ["open", "grip", "pole"]:
		var m: ArrayMesh = load("res://assets/hand/%s.res" % pose)
		var a: Array = m.surface_get_arrays(0)
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cloth := 280 * 3                              # the sleeve and the cuffs come last (tools/build_hand.gd)
		var edges := {}
		for i in range(0, index.size() - cloth, 3):
			for k in 3:
				var p := index[i + k]
				var q := index[i + (k + 1) % 3]
				var key := mini(p, q) * 100000 + maxi(p, q)
				edges[key] = int(edges.get(key, 0)) + 1
		var open_edges: int = edges.values().filter(func(n: int) -> bool: return n == 1).size()      # an edge of one triangle is an open end. Where two fingers touch, an edge can be that of four: a fold, not a hole
		var folds: int = edges.values().filter(func(n: int) -> bool: return n > 2).size()
		var unit: bool = Array(a[Mesh.ARRAY_NORMAL]).all(func(n: Vector3) -> bool: return absf(n.length() - 1.0) < 0.02)
		var box := AABB(at[0], Vector3.ZERO)
		for p: Vector3 in at:
			box = box.expand(p)
		hands[pose] = [index.size() / 3, open_edges, unit, at.size(), folds]
	ok(hands.values().all(func(h: Array) -> bool: return h[1] == 0 and h[2] and h[0] <= 6000 and h[0] >= 3000 and h[4] < 80), "the hand's three poses are each one closed skin with a smooth normal in every corner, of 3,000 to 6,000 triangles: %s (triangles, open edges, unit normals, corners, folds where fingers touch; if not: tools/build_hand.gd)" % [hands])
	ok(r.data["tools"].all(func(t: Dictionary) -> bool: return gear.HOLDS.has(t["id"]) and hands.has(gear.HOLDS[t["id"]])), "every tool is held in one of them")
	var drawn := {}
	for t: Dictionary in r.data["tools"].filter(func(t: Dictionary) -> bool: return t.has("stand")):
		var s := Shapes.new()
		Farm.board(s, r.data, t["id"], Vector3.ZERO)
		drawn[t["id"]] = Array(s._colour).count(Color("ffd23f")) / 6
	ok(drawn == {"rake": 9, "vacuum": 25, "gun": 0, "rocket": 69, "orbit_reapers": 28, "solar_lance": 21, "crescent_scythe": 19, "chain_spark": 8, "returning_disc": 21, "harvest_roller": 7, "petal_burst": 21, "quake_ring": 28}, "the boards in the house show the cells that each tool takes (the reapers the 28 cells their ring reaches round the holder, the lance a lane three cells wide): %s" % drawn)
	var back_row: float = r.data["tools"].filter(func(t: Dictionary) -> bool: return t.has("stand")).map(func(t: Dictionary) -> float: return float(t["stand"][1])).max()
	ok(r.data["tools"].filter(func(t: Dictionary) -> bool: return t.has("stand")).all(func(t: Dictionary) -> bool: return float(t["stand"][1]) == back_row or Farm.stand_faces(r.data, r.stand(t)) != 0.0), "and every stand of the game is in the back row or along a side wall (#298), under its own board on the wall")
	var air := FileAccess.get_file_as_string("res://src/view/air.gdshaderinc")
	var says := func(what: String) -> Vector3:
		var n := air.get_slice(" vec3 %s = vec3(" % what, 1).get_slice(")", 0).split_floats(",")
		return Vector3(n[0], n[1], n[2])
	var light := func(c: Color, much: float) -> Vector3:
		var l := c.srgb_to_linear() * much
		return Vector3(l.r, l.g, l.b)
	var env: Environment = v._day.filter(func(n: Node) -> bool: return n is WorldEnvironment)[0].environment
	var sun: DirectionalLight3D = v._day.filter(func(n: Node) -> bool: return n is DirectionalLight3D)[0]
	var off: float = [says.call("TO_SUN").distance_to(Farm.to_sun()), says.call("air_sun").distance_to(light.call(sun.light_color, sun.light_energy)), says.call("air_around").distance_to(light.call(env.ambient_light_color, env.ambient_light_energy)),
		says.call("air_far").distance_to(light.call(env.fog_light_color, 1.0)), absf(float(air.get_slice("air_thick = ", 1).get_slice(";", 0)) - env.fog_density) * 100.0].max()
	ok(off < 0.002 and sun.basis.z.distance_to(Farm.to_sun()) < 0.001, "the corn's own light and air are those of the world (%.4f off at the most)" % off)
	var paints: Array = ["paint", "paint_out"].map(func(n: String) -> Array: return Array(FileAccess.get_file_as_string("res://src/view/%s.gdshader" % n).split("\n")).filter(func(l: String) -> bool: return l.begins_with("uniform vec3")).map(func(l: String) -> String: return l.get_slice(";", 0)))
	ok(paints[0].size() == 2 and paints[0] == paints[1], "what stands outside has the light of the sky and the ground that the rest has")
	var side: float = r.field.grid * r.field.cell
	if r.plan != null:                              # the world of regions (published since 0.1.11): the ground is pieces of terrain. Seen from above they cover the world once, with no hole
		var pieces: Array = v.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.mesh != null and n.mesh.get_surface_count() == 1 and n.mesh.surface_get_material(0) is ShaderMaterial and n.mesh.surface_get_material(0).get_shader_parameter("yard_box") != null)
		var flat := 0.0
		for piece: MeshInstance3D in pieces:
			var at: PackedVector3Array = piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var by: PackedInt32Array = piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
			for k in range(0, by.size(), 3):
				flat += absf((at[by[k + 1]] - at[by[k]]).cross(at[by[k + 2]] - at[by[k]]).y) * 0.5
		ok(pieces.size() == v.ground_pieces and pieces.size() >= 8 and absf(flat - side * side) < 1.0, "the ground has no hole and lies nowhere twice: its %d pieces cover %.0f m2 as seen from above, which is the world" % [pieces.size(), flat])
		ok((pieces[0] as MeshInstance3D).mesh.surface_get_material(0).shader.code.contains("#define FIELDS"), "and it is drawn with the fields' own ground, yard and all")
	else:
		var floors: Array = v.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.mesh != null and n.mesh.get_surface_count() == 2 and n.mesh.surface_get_material(0).get_shader_parameter("yard_box") != null)
		var covers: Array = []
		for i in 2:
			var at: PackedVector3Array = floors[0].mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var by: PackedInt32Array = floors[0].mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX]
			var much := 0.0
			for k in range(0, by.size(), 3):
				much += (at[by[k + 1]] - at[by[k]]).cross(at[by[k + 2]] - at[by[k]]).length() * 0.5
			covers.append(much)
		var yard: Vector4 = floors[0].mesh.surface_get_material(0).get_shader_parameter("yard_box")
		ok(floors.size() == 1 and absf(covers[0] + covers[1] - side * side) < 1.0 and absf(covers[1] - yard.z * yard.w * 0.94 * 0.94) < 0.1, "the ground has no hole and lies nowhere twice: %.0f m2 of fields and %.0f of yard" % covers)
		ok(floors[0].mesh.surface_get_material(1).shader.code.get_slice("#ifdef FIELDS", 0).count("texture(") == 2 and not floors[0].mesh.surface_get_material(1).shader.code.contains("#define FIELDS") and floors[0].mesh.surface_get_material(0).shader.code.contains("#define FIELDS") and FileAccess.get_file_as_string("res://src/view/ground.gdshader").contains("vec2(%.2f), in_yard" % v.YARD_EDGE), "and inside the yard a dot asks two pictures and not four")
	var sizes := [triangles(CornView.corn_mesh(null)), triangles(CornView.plain_mesh(null)), triangles(CornView.thin_mesh(null)), triangles(CornView.clump_mesh(null, 0.8)), triangles(CornView.clump_mesh(null, 0.8, true)), triangles(CornView.hedge_mesh(null, 0.8))]
	ok(sizes[0] <= 120 and sizes[1] <= 24 and sizes[2] <= 8 and sizes[3] <= 32 and sizes[4] <= 16 and sizes[5] <= 8, "a plant is %d triangles before the eye, %d a few steps off and then %d, four of them %d, %d and %d far away" % sizes)

	await seconds(0.4)
	ok(v._warm == 0 and v._copies.is_empty() and [v._cobs, v._stems, v._bits, v._mist].all(func(m: MultiMesh) -> bool: return m.visible_instance_count == 0), "what was drawn once to be ready is gone again")

	var wrong := 0
	var grass: Array = v.sown(r.data, v.TUFTS, 0.25, r.plan)
	for t: Transform3D in grass:
		wrong += 1 if Farm.path(r.data, Vector2(t.origin.x, t.origin.z)) < 0.2 or Farm.built(r.data, Vector2(t.origin.x, t.origin.z)) else 0
	ok(grass.size() == v.TUFTS and wrong == 0, "%d tufts of grass, none on a path or in a building" % grass.size())

	var widest := 0.0
	for i in range(1, 400):
		widest = maxf(widest, rad_to_deg(2.0 * atan(0.16 * 2.3 * Flights.near(i * 0.05) / (i * 0.05))))
	ok(widest < 9.0 and Flights.near(8.0) == 1.0, "no popcorn of the rocket's burst is wider than %.1f of the picture's 74 degrees, however near it lands" % widest)

	ok(v._stubble.visible_instance_count == 0, "no stubble where nothing was cut")
	var f: RefCounted = r.field
	var plant: int = f.at(r.place())
	while not f.standing(plant):
		plant -= f.grid
	var row: Array = []
	for i in 9:
		row.append(plant - i * f.grid)
	r.pos = Vector3(f.centre(plant).x, 0, f.centre(plant).y + 1.0)
	for id: int in row:
		f.hit(id, 100)
		r.harvested += 1
		r._tell("harvested", {"plant": id, "first": row[0], "of": 9, "by": "rocket", "from": [f.centre(row[4]).x, f.centre(row[4]).y], "yaw": 0.0})
	await ticks(2)
	ok(v._stubble.visible_instance_count > 0 and v._stubble.visible_instance_count <= 9, "stubs stand where it was (%d)" % v._stubble.visible_instance_count)

	var s: Node = main.sound
	ok(s._wind.stream is AudioStreamWAV and s._wind.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and s._wind.stream.loop_end > 170000, "the wind closes on itself")
	for voice: Node in s._voices:
		voice.stop()
	ok(is_equal_approx(s.peak(), Sound.WIND[1] * Sound.PEAK) and s.get_child_count() == s.voices + s.around + s._loops.size() + 1, "it has its place among %d voices, whatever is heard" % (s.voices + s.around))
	main.set_paused(true)
	var sheet: Control = main.sheet
	sheet.loud.value = 0.5
	ok(is_equal_approx(s.gain, 0.25) and main.settings.sound, "the slider in the middle is a quarter")
	sheet.loud.value = 0.0
	ok(s.gain == 0.0 and not main.settings.sound, "all the way to the left is silence")
	sheet._sound.pressed.emit()
	ok(s.gain > 0.0 and main.settings.sound and sheet.loud.value == 0.5, "and its button brings the sound back")
	sheet.loud.value = 0.75
	sheet._buzz.pressed.emit()
	var again := Settings.new()
	again.read()
	ok(is_equal_approx(again.loud, 0.75) and again.sound and not again.buzz, "both are kept for the next time")
	sheet._buzz.pressed.emit()
	main._go_on()

	main.touch.visible = true
	for size: Vector2i in [Vector2i(585, 1266), Vector2i(1266, 585)]:
		root.size = size
		var big: Dictionary = f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == (5000 if r.plan != null else 10000))[0]      # a large field one may be in: in the world of regions the largest of the first region (the one of 10,000 is behind three gates)
		r.pos = Vector3(big["x"], 0, big["z"])
		main.show_now()
		await ticks(3)
		var chip := Rect2(main.hud.field_box.position, Vector2(250, 86))      # the count and, under it, as wide as "Harvest Speed +12.25%" makes it
		var stop: Rect2 = main.touch._stop.get_global_rect()
		var bags: Rect2 = main.hud.bags.get_global_rect()
		ok(r.zone >= 0 and not chip.intersects(stop) and not chip.intersects(bags) and Rect2(Vector2.ZERO, main.hud.size).encloses(chip), "at %s a field's bonus lies on nothing else" % size)
	root.size = Vector2i(1280, 720)

	s.felt = 0
	main.touch.visible = false
	await strike(r)
	ok(s.felt == 0, "no phone in the hand, nothing shakes")
	main.touch.visible = true
	main.show_now()
	await strike(r)
	ok(s.felt == 1, "with thumbs on the glass a blow is felt (%d)" % s.felt)
	s.felt = 0
	var from: int = r.tick
	for i in 30:                                # a refusal in every tick for half a second
		r._tell("refused", {})
		await ticks(1)
	var most: int = ceili((r.tick - from + 1) / float(Sound.BUZZ_GAP))
	ok(s.felt >= 2 and s.felt <= most, "whatever happens, there is a pause between two (%d in %d ticks)" % [s.felt, r.tick - from])
	main.settings.buzz = false
	s.felt = 0
	await strike(r)
	ok(s.felt == 0, "and not when the player turned it off")
	main.queue_free()
	await seconds(0.3)                          # the speakers' own thread lets go of what was playing
	print("%s art (%d checks)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(mini(failures, 100))

func seconds(s: float) -> void:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < s * 1000.0:
		await process_frame

func strike(r: RefCounted) -> void:
	var p: int = r.field.at(r.place())
	while not r.field.standing(p):
		p -= r.field.grid
	r.pos = Vector3(r.field.centre(p).x, 0, r.field.centre(p).y + 0.9)
	r.yaw = 0.0
	r.pitch = 0.0
	var was: int = r.struck_at
	main._holds = true
	for i in 100:
		await ticks(1)
		if r.struck_at != was:
			break
	main._holds = false
	await ticks(2)
	ok(r.struck_at != was, "a blow is struck")
