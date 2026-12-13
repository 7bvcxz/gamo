extends SceneTree
## Step 07*: the tutorial enclosure (drawn boundary == collision, one locked gate, no house,
## exactly 100 reachable plants), interpolation, the landscape-only contract, the debug
## schema, and the fixture/observation split.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const World = preload("res://scripts/World.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var k := Kit.new("test_foundation_quality")
	var w := World.new()
	var b: Rect2 = w.bounds("tutorial")
	var a: Dictionary = Defs.AREAS["tutorial"]
	# --- enclosure ---
	k.ok(a["enclosed"], "the tutorial is enclosed")
	k.eq(b, Rect2(0, -3, 12, 15), "the pen is the 12x12 plant grid plus a 3-unit yard in front of the gate")
	var g: Dictionary = a["gate"]
	k.ok(a.has("gate") and g["edge"] == "north" and float(g["from"]) >= 0.0 and float(g["to"]) <= b.size.x and float(g["to"]) - float(g["from"]) >= 1.5, "exactly one gate, on the north wall, wide enough to be a gate")
	var gates: int = 0
	for key in a:
		if key == "gate":
			gates += 1
	k.eq(gates, 1, "one gate entry")
	k.ok(Defs.AREAS["test_plot"].has("gate") == false, "the gate belongs to the tutorial only")
	# collision: the boundary holds on every edge, at the corners and across the gate's span
	var r: float = Defs.PLAYER_RADIUS
	var leaks: int = 0
	var steps: int = 0
	for e in 4:
		for t in range(0, 41):
			var f: float = float(t) / 40.0
			var onwall: Vector2
			var inward: Vector2
			match e:
				0: onwall = Vector2(b.position.x + f * b.size.x, b.position.y); inward = Vector2(0, 1)
				1: onwall = Vector2(b.end.x, b.position.y + f * b.size.y); inward = Vector2(-1, 0)
				2: onwall = Vector2(b.position.x + f * b.size.x, b.end.y); inward = Vector2(0, -1)
				_: onwall = Vector2(b.position.x, b.position.y + f * b.size.y); inward = Vector2(1, 0)
			var inside: Vector2 = onwall + inward * (r + 0.2)
			if not w.is_free("tutorial", inside, r):
				continue          # a point in the corner pad of a prop would be skipped, none exist
			# walk outward at 0.05 steps for 2 units: must never get past the wall
			var p: Vector2 = inside
			for s in 40:
				p = w.slide("tutorial", p, -inward * 0.05, r)
			steps += 1
			if not b.grow(0.0001).has_point(p) or (p - onwall).dot(-inward) > -r + 0.001 + 0.0 and false:
				leaks += 1
			var through: float = (p - onwall).dot(-inward)
			if through > -r + 0.001:
				leaks += 1
	k.ok(steps > 100, "probed %d points along every wall, corners and the gate span" % steps)
	k.eq(leaks, 0, "no probe passes the drawn boundary (the gate is part of the wall: locked)")
	k.ok(w.is_free("tutorial", Vector2(6, 12.0 - r - 0.01), r) and not w.is_free("tutorial", Vector2(6, 12.0 - r + 0.01), r), "the south wall stops exactly one player radius inside the fence line")
	# no house, no exit: nothing in the tutorial but the pen; props near it are scenery outside
	for p: Dictionary in Defs.PROPS:
		if p["sprite"] == "prop/house":
			k.ok(not b.grow(6.0).has_point(p["pos"]), "no house near the tutorial")
		var foot: Vector2 = p["foot"]
		k.ok(not b.intersects(Rect2(p["pos"] - foot * 0.5, foot)), "no prop stands inside the tutorial pen (%s)" % p["sprite"])
	var sim := Sim.new()
	k.ok(sim.gate_locked(), "the gate is locked (no key exists yet)")
	# --- exactly 100 plants, each of them reachable ---
	var info: Dictionary = AreaGen.area_info(a)
	var worst: float = 0.0
	var inside_grid: int = 0
	var walk: Rect2 = b.grow(-r)
	for i in int(a["count"]):
		var pp: Vector2 = AreaGen.plant_pos(info, i)
		if Rect2(Vector2(a["origin"]), Vector2(a["size"])).has_point(pp):
			inside_grid += 1
		# the nearest place the player can stand is a clamp into the walkable rectangle
		var stand := Vector2(clampf(pp.x, walk.position.x, walk.end.x), clampf(pp.y, walk.position.y, walk.end.y))
		worst = maxf(worst, stand.distance_to(pp))
	k.eq(int(a["count"]), 100, "the tutorial has exactly 100 plants")
	k.eq(inside_grid, 100, "all 100 plants are inside the pen")
	k.ok(worst < 0.25, "every plant has a standing place within %.2f units of it (the interaction range will be at least a unit)" % worst)
	var seen := {}
	for i in 100:
		seen[AreaGen.cell_of_plant(info, i)] = true
	k.eq(seen.size(), 100, "100 distinct cells")
	# --- interpolation: a presentation helper that never touches the state ---
	var s := Sim.new()
	k.eq(s.prev_pos, s.pos, "a new game has no motion to smooth")
	s.set_move(Vector2(1, 0))
	var h0: int = s.state_hash()
	var before: Vector2 = s.pos
	s.step()
	k.eq(s.prev_pos, before, "step() remembers where the tick began")
	k.eq(s.render_pos(0.0), before, "alpha 0 is the previous tick")
	k.eq(s.render_pos(1.0), s.pos, "alpha 1 is this tick")
	k.near(s.render_pos(0.5).distance_to(before), s.pos.distance_to(before) * 0.5, 0.0001, "alpha 0.5 is halfway")
	k.eq(s.render_pos(7.0), s.pos, "alpha is clamped")
	var hh: int = s.state_hash()
	s.prev_pos = Vector2(1, 1)
	k.eq(s.state_hash(), hh, "prev_pos is not part of the state hash")
	var ent := Sim.new()
	ent.set_move(Vector2(0, -1))
	for i in 10:
		ent.step()
	ent.enter_area("test_plot")
	k.eq(ent.prev_pos, ent.pos, "an area transition clears the interpolation history")
	var fresh := Sim.new()
	fresh.pos = Vector2(5, 5)
	ent.adopt(fresh)
	k.eq(ent.prev_pos, ent.pos, "load/reset clears the interpolation history")
	# --- the landscape-only and bridge contracts, from the real settings ---
	k.eq(int(ProjectSettings.get_setting("display/window/handheld/orientation")), 0, "native orientation is landscape only (0)")
	var viewport_w: int = int(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var viewport_h: int = int(ProjectSettings.get_setting("display/window/size/viewport_height"))
	k.ok(viewport_w > viewport_h, "the base viewport is landscape")
	k.ok(Defs.FIXTURE_FLAG == "qa=fixture" and Defs.DEV_BRIDGE, "the fixture flag exists in a dev build")
	# --- the real Main: observation without fixtures ---
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in 6:
		await process_frame
	k.ok(not main.fixture_mode, "fixtures are off unless the page asks for them")
	k.ok(not main.dbg.telemetry, "debug is off by default")
	var snap: Dictionary = main.snapshot()
	k.ok(snap["debug"] == null, "debug off: no debug block is built")
	main.dbg.set_panel(true)
	main.dbg.note("hello", {"x": 1})
	var d: Dictionary = main.dbg.block()
	k.eq(d["schema"], 1, "debug schema is versioned")
	for key in ["player", "input", "camera", "area", "counts", "nearby", "collision", "economy", "save", "perf", "events", "unimplemented", "panel"]:
		k.ok(d.has(key), "debug block has " + key)
	k.ok(d["unimplemented"].has("talents") and d["unimplemented"].has("machines") and not d["unimplemented"].has("hp"), "fields not built yet are named, never faked as 0; built ones (hp, harvest, pickup) are real")
	k.ok(d.has("harvest") and d.has("pickup"), "harvest and pickup telemetry exist now")
	k.eq(d["area"]["gate"]["present"], true, "the debug block reports the gate")
	k.ok(d["nearby"]["plants"].size() <= 8, "nearby data is bounded")
	for i in 200:
		main.dbg.note("spam")
	k.ok(main.dbg.ev_log.size() <= main.dbg.LOG_MAX, "the event log is a ring buffer (%d)" % main.dbg.ev_log.size())
	for i in 40:
		await process_frame
	k.ok(main.dbg.trace.size() > 10 and main.dbg.trace.size() <= main.dbg.TRACE_MAX, "frames are traced into a bounded buffer (%d)" % main.dbg.trace.size())
	var blen: int = JSON.stringify(main.dbg.block()).length()
	k.ok(blen < 6500, "the block is small (%d; Step 19 added the chest-pocket and viewport fields, budget 6000 -> 6500)" % blen)
	# portrait: the rotate card holds the game
	var t0: int = main.sim.tick
	root.size = Vector2i(400, 900)
	for i in 4:
		await process_frame
	k.ok(main.portrait, "a tall window is portrait")
	var t1: int = main.sim.tick
	for i in 12:
		await process_frame
	k.ok(main.sim.tick - t1 <= 1, "portrait: the clock does not run (%d ticks)" % (main.sim.tick - t1))
	k.ok(main._rotate.visible, "portrait: the rotate card is shown")
	root.size = Vector2i(960, 540)
	for i in 6:
		await process_frame
	k.ok(not main.portrait and not main._rotate.visible, "landscape again: the card goes away")
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au._exit_tree()
	main.queue_free()
	await create_timer(0.35).timeout
	await process_frame
	quit(k.finish())
