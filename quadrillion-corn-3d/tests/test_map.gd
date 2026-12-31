extends "res://tests/kit.gd"
## Step 30 (#263): the map of the whole world, in the real scene, in the world of regions (DEVELOPMENT). It is drawn from what the rules have:
## one transform puts every place of the world on it, the corn and the gates are on it as they are, and what a field gives is on it only once
## the player knows. Opening it stops the hands and nothing else, finds nothing and writes nothing.
const WEST := PI * 0.5
var main: Node = null

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: Key) -> void:
	for down: bool in [true, false]:
		send(code, down)
		await ticks(2)

func send(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func place_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

## FIXTURE: a field is cut, wholly or its first part, as the rules count it.
func cut(r: RefCounted, id: String, part := 1.0) -> void:
	var k := place_of(r, id)
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in int(cells.size() * part):
		if r.field.hp[cells[i]] != 0:
			r.field.hp[cells[i]] = 0
			r.field.cut[k] += 1
	if part >= 1.0:
		r._find(k, "done")
		r._count_up()
		r.cleared_at[id] = r.tick
		r._done(k)

func near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.05

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                         # what is asked here is not about the enclosure a farm begins in (tests/test_pen.gd)
	main.title_first = false                       # FIXTURE: straight into the game
	main.world_layout = "regions"
	main.luck_seed = 3
	root.add_child(main)
	await ticks(2)
	main.new_game(true)
	await ticks(40)                                # (a run without a screen hears no key in its first twenty ticks or so: the engine's own start, not the game's)
	await it_opens_and_shuts()
	await it_is_the_world()
	await what_is_known()
	await gates_and_keys()
	await rings_of_hills()
	await robots_at_home()
	await on_every_glass()
	await the_keys()
	main.queue_free()
	await create_timer(0.3).timeout
	done("map", ["it_opens_and_shuts", "it_is_the_world", "what_is_known", "gates_and_keys", "rings_of_hills", "robots_at_home", "on_every_glass", "the_keys"])

func it_opens_and_shuts() -> void:
	var r: RefCounted = main.rules
	var m: Control = main.map
	ok(not m.visible and main.page == "" and main.hud.map_button.visible, "in the world of regions the map's button is on the glass, and the map is shut")
	var before: Dictionary = Save.plain(r.to_save())
	var found: Array = r.found.duplicate()
	await key(KEY_M)
	ok(m.visible and main.page == "map" and not main.hud.visible and m.image != null and m.image.get_width() == 440 and m.image.get_height() == 400, "M: the map lies over the world, a dot for every cell of it, 440 by 400, and the rest of the glass is put away")
	var at: Vector3 = r.pos
	var tick: int = r.tick
	for code: Key in [KEY_W, KEY_F, KEY_SPACE]:
		send(code, true)
	await ticks(40)
	for code: Key in [KEY_W, KEY_F, KEY_SPACE]:
		send(code, false)
	ok(r.pos == at and r.struck_at < 0 and r.harvested == 0 and r.tick >= tick + 38, "with the map open the keys of walking, striking and jumping do nothing, and the game's clock goes on (%d ticks)" % (r.tick - tick))
	await key(KEY_M)
	ok(not m.visible and main.page == "" and main.hud.visible, "M again: shut")
	var after: Dictionary = Save.plain(r.to_save())
	for k: String in ["tick", "walked", "zone_since", "luck_state"]:
		before.erase(k)
		after.erase(k)
	ok(after == before and r.found == found, "and the farm is what it was: nothing was found, opened, moved or written by looking at the map")
	await key(KEY_M)
	await key(KEY_ESCAPE)
	ok(not m.visible and not main.paused, "Escape shuts it too, and does not pause the game")
	await key(KEY_M)
	main.go_back()
	await ticks(2)
	ok(not m.visible and not main.paused and main.page == "", "and so does Android's Back, once: the game goes on")
	await key(KEY_M)
	m._close.pressed.emit()
	await ticks(2)
	ok(not m.visible, "and its own button")
	main.touch.visible = true                      # FIXTURE: thumbs on the glass
	await ticks(3)
	var b: Button = main.hud.map_button
	ok(main.touch.job_at(b.get_global_rect().get_center()) == "button:map" and b.size.x >= 72.0, "a thumb on the map's button is a press of it, and it is %d wide" % b.size.x)
	b.pressed.emit()
	await ticks(2)
	ok(m.visible and main.page == "map", "pressed: the map")
	main._go_on()
	main.touch.visible = false
	await ticks(2)
	part("it_opens_and_shuts")

func it_is_the_world() -> void:
	var r: RefCounted = main.rules
	var m: Control = main.map
	var p: RefCounted = r.plan
	await key(KEY_M)
	var worst := 0.0
	for at: Vector2 in [Vector2(0.4, 2.0), Vector2(-48.0, -55.2), Vector2(11.2, -72.0), Vector2(-92.8, 57.6), Vector2(140.0, -220.0), Vector2(-207.9, 95.9)]:
		worst = maxf(worst, m.to_world(m.to_map(at)).distance_to(at))
	ok(worst < 0.001 and m.to_map(Vector2(-208.0, -224.0)).distance_to(m.box.position) < 0.01 and m.to_map(Vector2(144.0, 96.0)).distance_to(m.box.end) < 0.01, "a place of the world is one place of the map and back again: the world's north-west corner is the map's, and its south-east one")
	var dot := func(x: float, z: float) -> Color:
		var c: Vector2 = Vector2(x, z) / p.cell - Vector2(m._first)
		return m.image.get_pixel(int(c.x), int(c.y))
	ok(near(dot.call(11.2, -120.0), m.Look.c(&"map.water")) and near(dot.call(11.2, -72.0), m.Look.c(&"map.bridge")) and near(dot.call(-80.0, -160.0), m.Look.c(&"map.rock")) and near(dot.call(120.0, -120.0), m.Look.c(&"map.sand")) and near(dot.call(135.0, -120.0), m.Look.c(&"map.water")) and near(dot.call(100.0, 50.0), m.Look.c(&"map.trees")), "the dots are the plan's ground: water in the creek and the sea, wood on the bridge, rock on the ridge, sand on the beach, trees in the grove")
	var first: int = r.field.cells_of(place_of(r, "f01"))[0]
	var where: Vector2 = r.field.centre(first)
	ok([0.0, 0.10, 0.26].any(func(dark: float) -> bool: return near(dot.call(where.x, where.y), m.CORN.darkened(dark))), "and the corn: a plant that stands is a green dot")
	var me: Dictionary = m.player()
	ok(me["at"].distance_to(m.to_map(r.place())) < 0.001 and (me["way"] as Vector2).distance_to(Vector2(-sin(r.yaw), -cos(r.yaw))) < 0.001, "the player's mark is where the player is, and points the way they look")
	await key(KEY_M)
	r.pos = Vector3(-126.4, r.ground(Vector2(-126.4, -160.0)), -160.0)       # FIXTURE: set down on the pass, 3.5 m up, looking west
	r.yaw = WEST
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}
	r._fence_up()
	await ticks(2)
	await key(KEY_M)
	me = m.player()
	ok(r.pos.y > 3.0 and me["at"].distance_to(m.to_map(Vector2(-126.4, -160.0))) < 0.001 and (me["way"] as Vector2).distance_to(Vector2(-1, 0)) < 0.001 and (near(dot.call(-126.4, -160.0), m.Look.c(&"map.ridge")) or near(dot.call(-126.4, -160.0), m.Look.c(&"map.ridge").darkened(0.035))), "on the pass, 3.5 m up, looking west: the mark is in the gap of the ridge and points left. Height moves nothing on a map")
	await key(KEY_M)
	main.new_game(true)
	await ticks(4)
	part("it_is_the_world")

func what_is_known() -> void:
	var r: RefCounted = main.rules
	var m: Control = main.map
	await key(KEY_M)
	var all: Array = m.fields()
	ok(all.size() == 14 and all.all(func(f: Dictionary) -> bool: return not f["done"] and f["part"] == 0.0), "a new farm: fourteen fields on the map, and nothing is cut")
	ok(all.filter(func(f: Dictionary) -> bool: return f["locked"]).size() == 10 and r.found.is_empty(), "ten of them in regions that are locked, drawn paler; and the map being open has found none")
	ok(m.gates().map(func(x: Dictionary) -> String: return x["state"]) == ["locked", "locked", "locked"] and m.gates().all(func(x: Dictionary) -> bool: return not x["next"]) and r.keys_held() == 0, "three gates, locked; with no key none is marked as the one to go to")
	var truth: Dictionary = r.gives.duplicate()
	ok(all.all(func(f: Dictionary) -> bool: return not f.has("stat") and not str(f).contains(truth[f["id"]]) or truth[f["id"]] == ""), "nothing of what a field really gives is in what the map has of it")
	await key(KEY_M)
	var first := front(r)
	stand_before(r, first, 1.2)
	await ticks(3)
	cut(r, "f01", 0.5)
	await key(KEY_M)
	all = m.fields()
	var f00: Dictionary = all.filter(func(f: Dictionary) -> bool: return f["id"] == "f00")[0]
	var f01: Dictionary = all.filter(func(f: Dictionary) -> bool: return f["id"] == "f01")[0]
	ok(r.known(place_of(r, "f00")) and absf(float(f01["part"]) - 0.5) < 0.001 and not str(all).contains("harvest"), "after standing at the first field, and half of another cut from afar: the half is on the map, and the gift of neither, though the first one's is known (#285)")
	var cells: PackedInt32Array = r.field.cells_of(place_of(r, "f01"))
	var dot := func(c: int) -> Color:
		var at: Vector2 = r.field.centre(c) / r.plan.cell - Vector2(m._first)
		return m.image.get_pixel(int(at.x), int(at.y))
	var straw := func(c: int) -> bool: return [0.0, 0.10, 0.26].any(func(dark: float) -> bool: return near(dot.call(c), m.CUT.darkened(dark)))
	ok(straw.call(cells[0]) and not straw.call(cells[-1]), "its cut cells are straw on the map and its standing ones green")
	await key(KEY_M)
	cut(r, "f01")
	await key(KEY_M)
	f01 = m.fields().filter(func(f: Dictionary) -> bool: return f["id"] == "f01")[0]
	ok(f01["done"] and straw.call(cells[-1]), "cut to the end: it is done on the map")
	await key(KEY_M)
	main.save()
	main.new_game(false)
	await ticks(3)
	await key(KEY_M)
	var again: Array = main.map.fields()
	ok(again.filter(func(f: Dictionary) -> bool: return f["done"]).map(func(f: Dictionary) -> String: return f["id"]) == ["f01"], "saved and read: the same field is done on the map, and no other")
	await key(KEY_M)
	part("what_is_known")

func gates_and_keys() -> void:
	var r: RefCounted = main.rules
	var m: Control = main.map
	await key(KEY_M)
	var g: Array = m.gates()
	var near := INF
	var off := 0.0
	for i in g.size():
		off = maxf(off, (g[i].get("mark", g[i]["at"]) as Vector2).distance_to(g[i]["at"]))
		for j in i:
			near = minf(near, (g[i].get("mark", g[i]["at"]) as Vector2).distance_to(g[j].get("mark", g[j]["at"])))
	ok(near >= 27.0 and off < 24.0, "three gates at one crossing are three marks, each beside its gate (%.0f units apart, %.0f from it at most)" % [near, off])
	ok(g.map(func(x: Dictionary) -> String: return x["state"]) == ["locked", "locked", "locked"] and r.keys_held() == 1 and g[0]["next"], "a field was done above: one point, and that is a key (the first costs one). The first gate is marked")
	var line: float = m.to_map(Vector2(-48.0, 0.0)).x
	ok(absf((g[0]["at"] as Vector2).x - line) < 0.01 and absf((g[2]["at"] as Vector2).x - line) < 0.01 and absf((g[1]["at"] as Vector2).y - m.to_map(Vector2(0.0, -64.0)).y) < 0.01, "each stands on the fence it is in")
	await key(KEY_M)
	cut(r, "f00")
	await key(KEY_M)
	g = m.gates()
	ok(r.keys_held() == 1 and r.points() == 2 and g[0]["next"] and not g[1]["next"] and g[0]["state"] == "locked", "a second field done: still one key (the second costs two more). The first gate is the one that is marked, no other, and it is still locked")
	await key(KEY_M)
	r.open_gate("g1")
	await key(KEY_M)
	ok(m.gates()[0]["state"] == "open" and m.fields().filter(func(f: Dictionary) -> bool: return f["locked"]).size() == 7, "opened: an open gate on the map, and the Hills are no longer pale")
	await key(KEY_M)
	r.pos = Vector3(-46.0, 0, -55.2)
	r.yaw = WEST
	Input.action_press("move_forward")
	await ticks(70)
	Input.action_release("move_forward")
	await key(KEY_M)
	ok(r.gate_state(0) == r.CROSSED and m.gates()[0]["state"] == "passed", "walked through: a gate that was passed")
	await key(KEY_M)
	part("gates_and_keys")

## Both robots, wherever they are in the yard: the marks of the machine and the stall and the faces of the two lie on nothing of each other (#285's review:
## at home both stood on the machine's mark, and one on the other).
## The rings of two hills do not go through each other, and none leaves its region (#288).
func rings_of_hills() -> void:
	var m: Control = main.map
	await key(KEY_M)
	var plan: RefCounted = main.rules.plan
	var hills: Array = plan.data["terrain"].filter(func(t: Dictionary) -> bool: return t["kind"] == "hill")
	var lines: Array = []                            # [hill, line]
	for t: Dictionary in hills:
		for part_of: float in [0.82, 0.52, 0.24]:
			for from: float in [-PI * 1.25, -PI * 0.25]:
				for line: PackedVector2Array in m.contour(t, float(t["radius"]) * part_of, from):
					lines.append([t["id"], line])
	var crossed := 0
	for a in lines.size():
		for b in a:
			if lines[a][0] == lines[b][0]:
				continue
			for i in range(1, (lines[a][1] as PackedVector2Array).size()):
				for j in range(1, (lines[b][1] as PackedVector2Array).size()):
					if Geometry2D.segment_intersects_segment(lines[a][1][i - 1], lines[a][1][i], lines[b][1][j - 1], lines[b][1][j]) != null:
						crossed += 1
	var out := 0
	for l: Array in lines:
		for at: Vector2 in l[1]:
			out += 0 if m.box.grow(0.5).has_point(at) else 1
	ok(lines.size() >= hills.size() * 4 and crossed == 0 and out == 0, "%d lines of %d hills on the map, none through another's and none off the paper" % [lines.size(), hills.size()])
	await key(KEY_M)
	part("rings_of_hills")

func robots_at_home() -> void:
	var r: RefCounted = main.rules
	var m: Control = main.map
	r.own_robot()                                  # FIXTURE: both are bought
	r.own_porter()
	await ticks(2)
	await key(KEY_M)
	var d: Dictionary = r.data
	var machine: Vector2 = m.to_map(Vector2(float(d["machine"]["x"]), float(d["machine"]["z"])))
	var stall: Vector2 = m.to_map(Vector2(float(d["stall"]["x"]), float(d["stall"]["z"])))
	var home: Array = [r.porter_bot.at, r.bot.at]
	var wrong := ""
	var farthest := 0.0
	for at: Array in [home, [Vector2(float(d["machine"]["x"]), float(d["machine"]["z"])), Vector2(float(d["machine"]["x"]), float(d["machine"]["z"]))], [Vector2(float(d["stall"]["x"]), float(d["stall"]["z"])), home[1]], [home[0], Vector2(40, 60)]]:
		r.porter_bot.at = at[0]
		r.bot.at = at[1]
		var faces: Array = m.robots() if m.has_method("robots") else [[r.porter_bot, m.to_map(at[0])], [r.bot, m.to_map(at[1])]]
		for face: Array in faces:
			farthest = maxf(farthest, (face[1] as Vector2).distance_to(m.to_map(face[0].at)))
			if (face[1] as Vector2).distance_to(machine) < 26.0 or (face[1] as Vector2).distance_to(stall) < 24.0:
				wrong += " a mark %s" % [at]
		if (faces[0][1] as Vector2).distance_to(faces[1][1]) < 29.0:
			wrong += " each other %s" % [at]
		if at[1] == Vector2(40, 60) and (faces[1][1] as Vector2) != m.to_map(at[1]):
			wrong += " moved with nothing near it"
	r.porter_bot.at = home[0]
	r.bot.at = home[1]
	ok(wrong == "" and farthest < 90.0, "both robots at home, at the machine and at the stall: their faces hide neither mark nor each other, and are %d units from where they are at most%s" % [roundi(farthest), wrong])
	await key(KEY_M)
	part("robots_at_home")

func on_every_glass() -> void:
	var m: Control = main.map
	var wrong := ""
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(2340, 1080), Vector2i(1280, 960), Vector2i(844, 390), Vector2i(2208, 1768)]:
		for thumbs: bool in [false, true]:
			root.size = size
			main.touch.visible = thumbs
			await ticks(4)
			var glass := Rect2(Vector2.ZERO, main.hud.size)
			var b: Rect2 = main.hud.map_button.get_rect()
			var others: Array = [main.hud.purse.get_rect(), main.hud.upgrade.get_rect(), main.hud.guide.box, main.hud.field_box.get_rect(), main.hud.bags.get_rect(), main.hud.bar.get_rect(), main.hud.keys.box, main.hud.keys.held_box]
			if thumbs:
				others.append_array([main.touch._stop.get_rect(), main.touch._hand.get_rect(), main.touch._jump.get_rect(), main.touch._base.get_rect()])
			if not glass.encloses(b) or others.any(func(o: Rect2) -> bool: return o.size.x > 0.0 and o.intersects(b)):
				wrong += " button %s %s" % [size, thumbs]
			await key(KEY_M)
			if not m.visible or not glass.encloses(m.box.grow(18.0)) or m.box.size.y < glass.size.y * 0.7 or not glass.encloses(Rect2(m._close.position, m._close.size)) or Rect2(m._close.position, m._close.size).intersects(m.box):
				wrong += " map %s %s %s" % [size, thumbs, m.box]
			await key(KEY_M)
	ok(wrong == "", "on five glasses (16:9, a long phone, a tablet, a small phone, a fold), with thumbs and without: the map's button lies on nothing else, the whole world is on the map with room round it, and the button that shuts it is beside it%s" % wrong)
	root.size = Vector2i(1280, 720)
	main.touch.visible = false
	await ticks(3)
	main.world_layout = "rings"
	main.new_game(true)
	await ticks(3)
	await ticks(20)
	await key(KEY_M)
	var by_key: String = main.page
	main._press("map")                             # and what the button would do, were it there
	await ticks(2)
	var at: Vector3 = main.rules.pos
	Input.action_press("move_forward")
	await ticks(20)
	Input.action_release("move_forward")
	ok(not main.map.visible and by_key == "" and main.page == "" and not main.hud.map_button.visible and main.rules.pos != at, "in the published world of two rings there is no map: no button, M does nothing, and the hands are not taken from the world")
	main.world_layout = "regions"
	main.new_game(true)
	await ticks(3)
	part("on_every_glass")

func the_keys() -> void:
	var Settings: GDScript = load("res://src/settings.gd")
	var s: RefCounted = Settings.new()
	ok(s.keys["map"] == KEY_M and s.keys.values().count(KEY_M) == 1, "the map's key is M, and M is no other action's")
	s.bind("map", KEY_N)
	ok(s.keys["map"] == KEY_N and not KEY_M in s.keys.values(), "it can be given another key, as every action")
	s.bind("jump", KEY_N)
	ok(s.keys["jump"] == KEY_N and s.keys["map"] == KEY_SPACE, "and a key that is taken from it leaves it the other's: no key does two things")
	# a player's own keys from before there was a map, with M on the jump
	var path: String = Settings.PATH
	var had: String = Save._text(path)
	var old: Dictionary = Settings.KEYS.duplicate()
	old.erase("map")
	old["jump"] = KEY_M
	Save._keep(path, JSON.stringify({"look": 1.0, "keys": old}))
	var mine: RefCounted = Settings.new()
	mine.read()
	ok(mine.keys["jump"] == KEY_M and mine.keys["map"] == KEY_N and mine.keys["move_forward"] == KEY_W, "a player who had put the jump on M before there was a map keeps it there, and the map gets the next free key: N")
	Save._keep(path, had)
	var Pause: GDScript = load("res://src/view/pause.gd")
	ok(Pause.ROWS.any(func(row: Array) -> bool: return "map" in row) and Pause.PICTURE.has("map"), "and the map's key is among those that the pause page lets one choose")
	part("the_keys")
