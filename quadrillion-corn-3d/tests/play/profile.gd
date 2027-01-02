extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 10: what the large world costs, by QA access and FIXTURE places: standing, walking and mowing through several fields, a rocket every two seconds,
## turning in the middle of 10,000, all 62,000 cut; and what a save costs in the running game. Rendered, by software GL: compare runs with each other.
##   tests/play.sh profile        THEME=neon_corn: in that theme
const Hands := preload("res://tests/play/hands.gd")
const Save := preload("res://src/save.gd")
## EVERY=1 with PLAY_ARGS="--fixed-fps 60": every tick is drawn, so the most is the most. Without it a machine that draws slowly sees a part of the
## ticks and misses the peak: the usual theme passed at 197,512 on a tree that reached 204,765 (#294 and its review). The lane and the checkpoint measure so.
var EVERY := OS.get_environment("EVERY") == "1"
var failures := 0
var main: Node = null
var h: RefCounted = null
var rows: Array = []

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func at(list: Array, part: float) -> float:
	return snappedf(list[mini(list.size() - 1, int(list.size() * part))], 0.01)

func measure(what: String, seconds: float, each := Callable()) -> Dictionary:
	var r: RefCounted = main.rules
	var had: int = r.harvested
	var ms: Array = []
	var tick_ms: Array = []
	var calls := 0.0
	var triangles := 0.0
	var nodes := 0.0
	var fields: Dictionary = {}
	var from := Time.get_ticks_usec()
	var last := from
	while (ms.size() < int(seconds * 60.0) if EVERY else last - from < seconds * 1000000.0) or (what.ends_with("turning") and ms.size() < 210):      # and once wholly round: a slow machine saw a quarter of it (#274)
		if each.is_valid():
			each.call()
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
		tick_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		calls = maxf(calls, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		triangles = maxf(triangles, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		nodes = maxf(nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		fields[r.zone] = true
	ms.sort()
	tick_ms.sort()
	var row := {"what": what, "frames": ms.size(), "frame_p50_ms": at(ms, 0.5), "frame_p95_ms": at(ms, 0.95), "frame_max_ms": at(ms, 1.0), "tick_p50_ms": at(tick_ms, 0.5), "tick_p95_ms": at(tick_ms, 0.95), "tick_max_ms": at(tick_ms, 1.0),
		"draw_calls": calls, "triangles": triangles, "nodes": nodes, "static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1), "video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"cut": r.harvested - had, "fields": fields.keys().filter(func(k: int) -> bool: return k >= 0).size()}
	rows.append(row)
	print("PLAY %s" % JSON.stringify(row))
	return row

## The dearest place of the world that anyone stood in (#287's review): the field south of the yard, over which one sees the house, the stall, both robots, the
## hills with their trees and all the first region's corn at once.
func behind_the_house(seconds: float) -> void:
	if OS.get_environment("LONG") != "":        # LONG=20: as many seconds at each place, to look for the most there can be
		seconds = float(OS.get_environment("LONG"))
	var r: RefCounted = main.rules
	if r.plan == null:
		return
	r.own_robot()
	r.own_porter()
	r.tray = maxi(r.tray, 40)
	var hp: PackedByteArray = r.field.hp.duplicate()       # (what the rest of this play cut has grown again)
	for id in hp.size():
		if r.field.cluster_of[id] > 0:
			hp[id] = 100
	r._regrow(hp)
	r._count_up()
	await place(Vector2(-22.0, 37.2), 0.0, 0.0)
	await measure("behind the house with both robots, turning", seconds, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
	await h.shot("6_behind_the_house")
	# and with the launcher in use while one looks about (#287's second review: standing it was within the limits, and throwing it was not)
	for spot: Array in [[Vector2(-22.0, 37.2), -0.17], [Vector2(-22.0, 28.0), -0.35], [Vector2(12.0, -30.0), 1.92]]:
		r._regrow(hp.duplicate())
		r._count_up()
		r.tray = 40
		main.show_now()
		r.hold("rocket")
		var from: Vector2 = spot[0]
		r.pos = Vector3(from.x, r.ground(from), from.y)
		await h.ticks(30)
		h.button(true)
		var began: int = r.tick
		await measure("throwing at %d, %d" % [int(from.x), int(from.y)], seconds, func() -> void:
			r.pos = Vector3(from.x, r.ground(from), from.y)
			r.pitch = -0.06
			r.yaw = float(spot[1]) + 0.5 * sin((r.tick - began) / 54.0))
		h.button(false)
		await h.ticks(20)

## Behind the house, where most is in the picture: each part of the world hidden in turn, and how many triangles go with it.
func parts() -> void:
	var r: RefCounted = main.rules
	r.own_robot()
	r.own_porter()
	r.tray = maxi(r.tray, 40)
	await place(Vector2(12.0, -30.0), 1.92)
	var most := 0.0
	var yaw := 1.92
	for i in 24:                                # where it is most, looking about as the measurement does
		r.yaw = 1.92 + 0.5 * sin(i * TAU / 24.0)
		r.pitch = -0.06
		main.show_now()
		await h.ticks(3)
		var n := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		if n > most:
			most = n
			yaw = r.yaw
	r.yaw = yaw
	main.show_now()
	await h.ticks(4)
	print("PARTS all %d at yaw %.2f" % [int(most), yaw])
	var told := []
	for n: Node in main.view.get_children():
		if not (n is Node3D) or not (n as Node3D).visible:
			continue
		(n as Node3D).visible = false
		await h.ticks(3)
		told.append([int(most - Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), "%s (%s)" % [n.name, (n.get_script() as Script).resource_path.get_file() if n.get_script() != null else n.get_class()]])
		(n as Node3D).visible = true
		await h.ticks(2)
	told.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for t: Array in told.slice(0, 16):
		print("PARTS %7d  %s" % t)

func saves(what: String) -> void:
	var r: RefCounted = main.rules
	var ms: Array = []
	for i in 40:
		var from := Time.get_ticks_usec()
		main.save()
		ms.append((Time.get_ticks_usec() - from) / 1000.0)
	ms.sort()
	var letters := Save._text(main._path()).length()
	var from := Time.get_ticks_usec()
	var got := Save.read(main._path())
	var read := (Time.get_ticks_usec() - from) / 1000.0
	from = Time.get_ticks_usec()
	r.from_save(got)
	var into := (Time.get_ticks_usec() - from) / 1000.0
	from = Time.get_ticks_usec()
	main.view.resync()
	var drawn := (Time.get_ticks_usec() - from) / 1000.0
	var row := {"what": what, "letters": letters, "save_p50_ms": at(ms, 0.5), "save_max_ms": at(ms, 1.0), "read_ms": snappedf(read, 0.1), "into_the_rules_ms": snappedf(into, 0.1), "into_the_picture_ms": snappedf(drawn, 0.1)}
	rows.append(row)
	print("PLAY %s" % JSON.stringify(row))
	ok(letters < 65536, "a save is small: %d letters" % letters)

func place(to: Vector2, yaw: float, clear := 3.0) -> void:         # FIXTURE: there, in a clearing
	var r: RefCounted = main.rules
	for id in r.field.hp.size():
		if r.field.hp[id] > 0 and r.field.centre(id).distance_to(to) < clear:
			r.field.hit(id, 100)
	r.pos = Vector3(to.x, 0, to.y)
	r.going = Vector2.ZERO
	r.yaw = yaw
	r.pitch = -0.1
	main.show_now()
	await h.ticks(20)

func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	if OS.get_environment("WORLD") == "rings":
		main.world_layout = "rings"             # the world before 0.1.11, to compare with (#264)
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	var theme := StringName(OS.get_environment("THEME"))
	if theme != &"":                            # (#291) what another theme costs, in the same places
		main.set_paused(true)                   # (in the middle of play it would wait for the next page)
		main.wardrobe.wear(theme)
		for i in 3000:
			if main.wardrobe.busy():
				await process_frame
		main.set_paused(false)
		ok(main.wardrobe.worn() == theme, "all of this in %s" % theme)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	main.set_qa(true)
	var r: RefCounted = main.rules
	var f: RefCounted = r.field
	await h.ticks(30)
	if r.penned():                              # Step 32 (#265): the enclosure a farm begins in, and its fall. FIXTURE: the gate is opened here, not by play (tests/play/pen.gd plays it)
		await measure("in the first enclosure, turning", 4.0, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
		r.yaw = 0.0
		r.pen_at = r.tick
		await measure("the enclosure falls", 3.5)
		for i in 60:                            # (a machine that draws on one core is not there yet)
			if r.shut_in():
				await h.ticks(10)
		ok(not r.shut_in(), "and is down")
		main.set_qa(true)
	await measure("a new game, standing", 4.0)
	if OS.get_environment("PARTS") == "1":      # PARTS=1: what the costliest picture is made of, part by part (#294)
		await parts()
		h.end(failures)
		return
	if OS.get_environment("SOME") == "1":       # for the fast lane: the two places where most is in the picture
		var first: Dictionary = f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 5000)[0]
		await had_in_hand()                      # first: what having used them leaves on the glass (two places in the row, the page of tools) is there for all that follows
		await place(Vector2(first["x"], first["z"]), 0.0)
		await rockets(8.0)
		first = f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0]
		await place(Vector2(first["x"], first["z"]), 0.0)
		await measure("in the middle of 10,000, turning", 4.0, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
		await behind_the_house(4.0)
		await arsenal(4.0)                       # last: what they cut lies on the ground, and the rows before are measured on the farm they were always measured on
		await limits()
		return
	saves("a new game's save")
	await place(Vector2(0.4, -48.0), 0.0)
	r.hold("vacuum")
	h.button(true)
	h.key(KEY_W, true)
	var began: int = r.tick
	var all := await measure("through several fields with the vacuum on, 20 s", 20.0, func() -> void: r.yaw = 0.9 * sin((r.tick - began + 290) / 220.0) + 0.5)      # (the same swing whatever was measured before it: 290 is the tick it began at until Step 32)
	h.key(KEY_W, false)
	h.button(false)
	await h.shot("1_mown")
	ok(all["cut"] > (100 if r.plan == null else 60) and all["fields"] >= (2 if r.plan == null else 1), "%d plants of %d fields" % [all["cut"], all["fields"]])      # (in the world of regions the fields do not touch: twenty seconds of mowing stay in one)
	var open_field: Dictionary = f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 5000)[0]      # the first field of 5,000: in the world of regions it is in the first region, where corn can be struck from the first moment
	await place(Vector2(59.0, -63.0) if r.plan == null else Vector2(float(open_field["x"]), float(open_field["z"])), 0.0)
	all = await rockets(12.0)
	await h.shot("2_rockets")
	ok(all["cut"] >= 5 * 40, "%d plants by rockets" % all["cut"])
	if r.data["rocket"].has("most"):                       # (#272) the whole page of the rocket: a round patch of 97, more often than one flight lasts, thrown high
		r.owned = {"reload": 2, "thrust": 2, "blast": 1}
		r._add_up()
		await place(r.place(), 0.0)
		r.pitch = 0.9
		h.button(true)
		began = r.tick
		all = await measure("the largest rocket thrown high, as often as it goes, 12 s", 12.0, func() -> void: r.yaw = 0.35 + (r.tick - began) / 80 * 0.7)
		h.button(false)
		await h.ticks(200)
		ok(all["cut"] >= 60, "%d plants by the largest" % all["cut"])      # 80 in every run since it begins the same way in each; it was 18 to 115
		r.owned = {}
		r._add_up()
	var big: Dictionary = f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0]      # (in the world of regions it is behind three gates: the picture of it is the same)
	await place(Vector2(big["x"], big["z"]), 0.0)
	await measure("in the middle of 10,000, turning", 6.0, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
	saves("a save after 600 plants")
	var was: PackedByteArray = f.hp.duplicate()               # FIXTURE: every plant of the world hurt, each to another health (#271)
	for id in was.size():
		if was[id] > 0:
			f.hp[id] = 1 + id * 37 % 99
	main.show_now()
	await h.ticks(20)
	await measure("in the middle of 10,000 and all 62,000 of the world hurt, turning", 6.0, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
	await h.shot("5_all_hurt")
	r._regrow(was)
	r._count_up()
	main.show_now()
	await h.ticks(20)
	var hp: PackedByteArray = f.hp.duplicate()                # FIXTURE: most of the world is cut, at random, and what stands is hurt
	var dice := RandomNumberGenerator.new()
	dice.seed = 2
	for id in hp.size():
		if hp[id] > 0:
			hp[id] = [0, 0, 100, 60, 20][dice.randi() % 5]
	r._regrow(hp)
	r._count_up()
	main.show_now()
	await h.ticks(20)
	await measure("a world full of holes, turning", 6.0, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
	await h.shot("3_holes")
	saves("a save of a world full of holes")
	hp.fill(0)
	r._regrow(hp)
	r._count_up()
	main.show_now()
	await h.ticks(20)
	await measure("all 62,000 cut, turning", 6.0, func() -> void: r.yaw = wrapf(r.yaw + 0.03, -PI, PI))
	await h.shot("4_all_cut")
	await behind_the_house(6.0)                 # the last: from here on there are two robots
	await arsenal(4.0)
	await limits()

## The tools beyond the five have been in the hand and the page of all tools was open (#297): FIXTURE, they are given. Nothing is cut.
func had_in_hand() -> void:
	var r: RefCounted = main.rules
	for id: String in ["orbit_reapers", "solar_lance"]:
		r.tools[id] = true
	r.hold("orbit_reapers")
	await h.ticks(20)
	main._press("tools")
	await h.ticks(10)
	main._go_on()
	r.hold("hand")
	await h.ticks(20)

## The tools beyond the five, used (#297): the budget is for a farm in which they are used, and not only for one that has them. FIXTURE: they are given.
func arsenal(long: float) -> void:
	var r: RefCounted = main.rules
	for id: String in ["orbit_reapers", "solar_lance"]:
		r.tools[id] = true
	var c: Dictionary = r.field.clusters[0]
	r.pos = Vector3(float(c["x"]), 0.0, float(c["z"]) + 8.0)
	r.pos.y = r.ground(r.place())
	r.yaw = 0.0
	r.pitch = -0.05
	main.show_now()
	r.hold("orbit_reapers")
	await h.ticks(20)
	h.button(true)
	await h.ticks(3)
	h.button(false)
	main._press("tools")                       # and the page of all tools was open once
	await h.ticks(10)
	main._go_on()
	await measure("the reapers turning, walking into the corn, the row with its two places", long, func() -> void: main._down["move_forward"] = true; Input.action_press("move_forward"))
	Input.action_release("move_forward")
	r.hold("solar_lance")
	await h.ticks(20)
	var began: int = r.tick
	await measure("a pulse of the lance, and looking along its lane", long, func() -> void:
		if r.tick - began == 6:
			main._taps = true)
	for id: String in ["crescent_scythe", "chain_spark", "returning_disc", "petal_burst", "quake_ring", "harvest_roller"]:      # (#298) each of the three used again and again where it stands, and its page of upgrades opened once
		r.tools[id] = true
		r.hold(id)
		await h.ticks(20)
		main._press("upgrades")
		await h.ticks(6)
		main.tree.turn_to(id)
		await h.ticks(6)
		main._go_on()
		var from: int = r.tick
		await measure("%s used every second" % id, long, func() -> void:
			if (r.tick - from) % 60 == 6:
				main._taps = true)


func rockets(long: float) -> Dictionary:
	var r: RefCounted = main.rules
	r.hold("rocket")
	h.button(true)
	var began: int = r.tick
	var all := await measure("a rocket every two seconds", long, func() -> void: r.yaw = (r.tick - began) / 120 * 0.9)      # (from the tick it began at: by the game's own the first throw went another way in every run)
	h.button(false)
	return all

func limits() -> void:
	if EVERY and not OS.get_environment("PLAY_ARGS").contains("--fixed-fps"):      # (#298) without it the ticks that are drawn depend on how busy the machine is, and the most differs by 3,000 triangles from run to run
		ok(false, "EVERY=1 is measured with PLAY_ARGS=\"--fixed-fps 60\": without it this run's numbers cannot be compared with any other")
	var most := 0.0
	for row: Dictionary in rows:
		if row.has("nodes"):
			most = maxf(most, row["nodes"])
			var most_of := 191000 if EVERY and OS.get_environment("SOME") == "1" and OS.get_environment("LONG") == "" else 200000      # the short look leaves room for what twenty seconds at the same place find: 9,100 more (#294's review)
			ok(row["draw_calls"] <= 220 and row["triangles"] <= most_of, "%s: %d draw calls, %d triangles (of %d)" % [row["what"], row["draw_calls"], row["triangles"], most_of])      # 220 since Step 31 (#264): 0.1.10 itself drew 199 to 214 in the three dense scenes here, and the S23 holds 60 frames a second at these counts
	ok(most <= 780, "never more than %d nodes" % most)      # 780 since #287: a farm of 0.1.12 begins with 646, of Steps 45 to 53 with 681 (14 of the second robot, 7 of its page and the field's block, 7 sounds, 7 of the drops and what flies) and now with 692 (what is seen from near alone is a node of its own, so that it is not drawn from afar: +11 nodes, -40,000 triangles); 760 was the most in a dense field. 705 since #276: 5 more, the players of the two pieces and the button and slider of the music. 700 since #275: 18 of the robot and 11 of its page, most of them hidden until it is bought. 670 since #271, which added none: 661 was measured before and after it, the first enclosure and what came with it (#265 to #270) are the rest. 650 since Step 31: the world is 2.7 times the area, and what is not in the picture is a node that is not drawn (0.1.10: 429)
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	var out := FileAccess.open(OS.get_environment("PLAY_OUT") + "/profile.json", FileAccess.WRITE)
	out.store_string(JSON.stringify({"card": RenderingServer.get_video_adapter_name(), "size": str(root.size), "rows": rows}, "  "))
	out.close()
	await h.end(failures)
