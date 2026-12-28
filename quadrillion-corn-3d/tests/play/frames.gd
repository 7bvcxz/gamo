extends SceneTree
## How long a frame takes, in the same few views, rendered as fast as it goes (no vsync): the middle and the worst of them, what the card is
## asked to draw, and what the game's own tick costs. Software GL under Xvfb unless a card is there: compare runs with each other, not with a phone.
##   tests/play.sh frames
var main: Node = null
var rows: Array = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var r: RefCounted = main.rules
	var gate := Vector2(r.pos.x, r.pos.z)
	var edge: Vector2 = r.field.centre(_front(r)) + Vector2(0, 0.9)
	await measure("hub, looking at the field", gate, 0.0, 0.0)
	await measure("at the edge of the corn", edge, 0.0, 0.0)
	await measure("at the edge, turning", edge, 0.0, 1.5)
	await measure("hub, looking at the house", gate, PI, 0.0)
	for row in rows:
		print("PLAY %s" % JSON.stringify(row))
	var out := OS.get_environment("PLAY_OUT")
	if out != "":
		var f := FileAccess.open(out + "/frames.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"gpu": RenderingServer.get_video_adapter_name(), "size": str(root.size), "rows": rows}, "  "))
	print("play OK")
	main.queue_free()
	await process_frame
	quit(0)

func _front(r: RefCounted) -> int:
	var c: int = r.field.at(r.place())
	while not r.field.standing(c):
		c -= r.field.grid
	return c

func measure(what: String, at: Vector2, yaw: float, turn: float) -> void:
	var r: RefCounted = main.rules
	r.pos = Vector3(at.x, 0, at.y)
	r.yaw = yaw
	r.pitch = 0.0
	for i in 20:
		await process_frame
	var ms: Array[float] = []
	var tick_ms := 0.0
	var last := Time.get_ticks_usec()
	var from := last
	while last - from < 2500000:
		r.yaw = wrapf(r.yaw + turn / 60.0, -PI, PI)
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		tick_ms = maxf(tick_ms, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		last = now
	ms.sort()
	rows.append({"what": what, "frames": ms.size(), "p50_ms": snappedf(ms[ms.size() / 2], 0.1), "p95_ms": snappedf(ms[int(ms.size() * 0.95)], 0.1), "worst_tick_ms": snappedf(tick_ms, 0.01),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)})
