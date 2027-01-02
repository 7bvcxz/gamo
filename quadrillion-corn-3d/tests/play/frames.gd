extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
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
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	if OS.get_environment("WORLD") == "rings":
		main.world_layout = "rings"             # the world before 0.1.11, to compare the same views with (#264)
	root.add_child(main)
	await process_frame
	var r: RefCounted = main.rules
	var gate := Vector2(r.pos.x, r.pos.z)
	var edge: Vector2 = r.field.centre(_front(r)) + Vector2(0, 0.9)
	await measure("hub, looking at the field", gate, 0.0, 0.0)
	await measure("at the edge of the corn", edge, 0.0, 0.0)
	await measure("at the edge, turning", edge, 0.0, 1.5)
	await measure("hub, looking at the house", gate, PI, 0.0)
	var big: Dictionary = r.field.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0]
	var middle := Vector2(big["x"], big["z"])
	await measure("in the middle of a field of 10,000, turning", middle, 0.0, 1.5)
	await shot("middle_of_10000")
	var three := _meeting(r.field)
	await measure("where three fields meet, turning", three, 0.0, 1.5)
	await shot("three_fields")
	r.pos.y = 14.0                                     # not a place a player gets to: to look over the squares' joints
	r.pitch = -0.35
	main.view.show_tick()
	await shot("from_above")
	for row in rows:
		print("PLAY %s" % JSON.stringify(row))
	var out := OS.get_environment("PLAY_OUT")
	if out != "":
		var f := FileAccess.open(out + "/frames.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"gpu": RenderingServer.get_video_adapter_name(), "size": str(root.size), "rows": rows}, "  "))
	print("play OK")
	main.queue_free()
	var from := Time.get_ticks_msec()                 # the wind is heard: the sound's own thread lets go of its file a little later
	while Time.get_ticks_msec() - from < 400:
		await process_frame
	quit(0)

func shot(id: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	if OS.get_environment("PLAY_OUT") != "":
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [OS.get_environment("PLAY_OUT"), id], 0.88)

## A place where plants of three fields stand within a few steps.
func _meeting(f: RefCounted) -> Vector2:
	for id in range(f.grid * 8, f.hp.size() - f.grid * 8):
		var seen := {}
		for to: int in [id, id + 6, id - 6, id + 6 * f.grid, id - 6 * f.grid]:
			seen[f.cluster_of[to]] = true
		if not seen.has(0) and seen.size() >= 3:
			return f.centre(id)
	return Vector2.ZERO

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
