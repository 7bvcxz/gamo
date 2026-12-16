extends SceneTree
## GAMO Studio's clock seam (Main.studio_seam, gamo-studio/architecture/PILOT_CORN.md §2.1). As shipped nothing turns it on:
## the game's own pacer ticks in _process and the seam's physics step is off. Turned on (only Studio's adapter does), one
## physics step is exactly one tick, the game's hold still holds, every event reaches the sink, the view draws the tick's
## state and the world's cosmetic clock is the tick. Turned off, the pacer starts again from now: nothing is caught up.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Store = preload("res://scripts/SaveStore.gd")

var seen: Array = []


func _initialize() -> void:
	_run()


func _sink(ev: Dictionary) -> void:
	seen.append(ev)


func _payload(m: Node) -> String:
	return JSON.stringify(Store.payload(m.sim), "", true).sha256_text()


func _run() -> void:
	var k := Kit.new("test_studio_seam")
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	# ---- as shipped: the pacer ticks, the seam is off
	k.ok(not main.studio_clock and not main.studio_sink.is_valid(), "as shipped the seam is off and no sink is set")
	k.ok(not main.is_physics_processing(), "as shipped the seam's physics step is switched off (Main._ready)")
	k.ok(not main.view.tick_clock, "as shipped the world's cosmetic clock is the wall clock")
	var t0: int = main.sim.tick
	for i in 12:
		await process_frame
	k.ok(main.sim.tick > t0, "as shipped the game's own pacer ticks in _process (%d ticks)" % (main.sim.tick - t0))
	# ---- the seam on: one physics step, one tick, and nothing from the pacer
	main._dev_move = Vector2(1.0, 0.0)                     # walk east, so positions and footstep events change per tick
	main.studio_seam(true, _sink)
	k.ok(main.studio_clock and main.is_physics_processing() and main.view.tick_clock, "the seam on: Studio's clock, the physics step and the tick clock")
	main._last_usec -= 5_000_000                            # a stall in the pacer's terms: under Studio's clock it means nothing
	var t1: int = main.sim.tick
	for i in 30:
		main._physics_process(Defs.TICK)
	k.eq(main.sim.tick - t1, 30, "thirty physics steps are exactly thirty ticks")
	var d0: int = main.dropped_ticks
	var t2: int = main.sim.tick
	main._process(Defs.TICK)
	k.eq(main.sim.tick, t2, "_process runs no tick under Studio's clock (a 5 s pacer stall is not replayed)")
	k.eq(main.dropped_ticks, d0, "and drops none")
	k.ok(seen.size() > 0 and seen.all(func(e: Dictionary) -> bool: return e.has("t") and e.has("tick")), "the sink was offered the ticks' events (%d)" % seen.size())
	k.ok(seen.any(func(e: Dictionary) -> bool: return e["t"] == "step"), "footsteps are among them (the sink sees every event)")
	# ---- presentation from the tick
	k.ok(main.sim.prev_pos != main.sim.pos, "the player moved in the last tick")
	k.eq(main.view.render_pos, main.sim.pos, "the view draws the tick's state (alpha 1, no interpolation)")
	k.eq(main.view.clock_msec(), int(round(float(main.sim.tick) * Defs.TICK * 1000.0)), "the world's cosmetic clock is the tick x 1000/30")
	k.eq(main.view.frame_no(), int(main.sim.tick), "the hint's cadence counts ticks")
	# ---- the game's own hold: a portrait window, noticed while Studio holds the tree (size_changed). The headless window
	# cannot turn, so this Main lives in a SubViewport whose size is the window's
	var sv := SubViewport.new()
	sv.size = Vector2i(960, 540)
	root.add_child(sv)
	var mh: Node = load("res://scenes/Main.tscn").instantiate()
	sv.add_child(mh)
	await process_frame
	mh.studio_seam(true, Callable())
	var t3: int = mh.sim.tick
	mh._physics_process(Defs.TICK)
	k.ok(not mh.portrait and mh.sim.tick == t3 + 1, "landscape: a physics step ticks")
	sv.size = Vector2i(540, 960)
	k.ok(mh.portrait, "a portrait window raises the hold at once, between ticks (the seam listens to size_changed)")
	for i in 10:
		mh._physics_process(Defs.TICK)
	k.eq(mh.sim.tick, t3 + 1, "held: ten physics steps run no tick")
	sv.size = Vector2i(960, 540)
	k.ok(not mh.portrait, "landscape again ends the hold")
	mh._physics_process(Defs.TICK)
	k.eq(mh.sim.tick, t3 + 2, "and the next physics step ticks")
	mh.studio_seam(false, Callable())
	sv.queue_free()
	# ---- the seam off: the pacer starts again from now, nothing banked
	main._acc = 0.5
	main.studio_seam(false, Callable())
	k.ok(not main.studio_clock and not main.is_physics_processing() and not main.studio_sink.is_valid() and not main.view.tick_clock, "the seam off: the pacer's clock, no physics step, no sink")
	k.ok(main._acc == 0.0 and Time.get_ticks_usec() - main._last_usec < 1_000_000, "the pacer restarts from now with nothing banked")
	var t4: int = main.sim.tick
	for i in 12:
		await process_frame
	k.ok(main.sim.tick > t4 and main.sim.tick - t4 <= 12 * Defs.MAX_TICKS_PER_FRAME, "the pacer ticks again (%d ticks in 12 frames)" % (main.sim.tick - t4))
	main.queue_free()
	# ---- two Mains through the seam with the same input reach the same persisted state
	var hashes: Array = []
	for run in 2:
		var m: Node = load("res://scenes/Main.tscn").instantiate()
		root.add_child(m)
		m.studio_seam(true, Callable())
		for i in 240:
			m._dev_move = Vector2(1.0, 0.4) if (i / 60) % 2 == 0 else Vector2(-0.6, -1.0)
			m._physics_process(Defs.TICK)
		hashes.append([int(m.sim.tick), _payload(m)])
		m.queue_free()
		await process_frame
	k.ok(hashes[0][0] == hashes[1][0] and hashes[0][1] == hashes[1][1], "two runs through the seam, same input: the same tick (%d) and persisted state" % hashes[0][0])
	await process_frame
	quit(k.finish())
