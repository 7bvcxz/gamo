extends SceneTree
## The real Main scene, instantiated and run for a few real frames: the clock
## ticks, a stall is dropped rather than replayed, the snapshot is complete.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var k := Kit.new("test_main_scene")
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame
	k.ok(main.sim.tick > 0, "the simulation advanced with real frames")
	k.ok(main.frames >= 15, "frames counted")
	# A long stall must not be replayed tick by tick.
	var before: int = main.sim.tick
	main._last_usec -= 5_000_000   # pretend 5 s passed in one frame
	await process_frame
	var ran: int = main.sim.tick - before
	k.ok(ran <= Defs.MAX_TICKS_PER_FRAME, "a 5 s stall runs at most MAX_TICKS_PER_FRAME ticks (ran %d)" % ran)
	k.ok(main.dropped_ticks > 100, "the rest of the stall is counted as dropped (%d)" % main.dropped_ticks)
	# Touch probe counts a press once, with a viewport fraction.
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = main.get_viewport_rect().size * Vector2(0.8, 0.7)
	main._input(ev)
	k.eq(main.touches, 1, "one finger down is one touch")
	k.near(main.last_touch.x, 0.8, 0.001, "touch x as a fraction")
	k.near(main.last_touch.y, 0.7, 0.001, "touch y as a fraction")
	ev.pressed = false
	main._input(ev)
	k.eq(main.touches, 1, "releasing does not count")
	var snap: Dictionary = main.snapshot()
	for key in ["tick", "hash", "viewport", "version", "stage", "touches"]:
		k.ok(snap.has(key), "snapshot has " + key)
	k.eq(snap["stage"], Defs.BUILD_STAGE, "dev build marker in the snapshot")
	# a touch above started the autoload's wind bed: let it go before the engine exits
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au._exit_tree()
	main.queue_free()
	await create_timer(0.35).timeout
	await process_frame
	quit(k.finish())
