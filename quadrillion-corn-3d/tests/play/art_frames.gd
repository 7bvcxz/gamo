extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 29 (#262): what the trees, the rocks and the water cost to draw, and what they look like, in the world of regions (DEVELOPMENT). The same
## views with them drawn and not drawn, in turns (A, B, A, B …), five rounds; no vsync. A picture of each view is kept. Software GL under Xvfb
## unless a card is there: it compares the two with each other and says nothing about a phone.      tests/play.sh art_frames
var main: Node = null

func _initialize() -> void:
	run.call_deferred()

func frames(seconds: float, turn: float) -> Dictionary:
	var r: RefCounted = main.rules
	for i in 12:
		await process_frame
	var ms: Array[float] = []
	var last := Time.get_ticks_usec()
	var from := last
	while last - from < seconds * 1000000.0:
		r.yaw = wrapf(r.yaw + turn / 60.0, -PI, PI)
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
	ms.sort()
	return {"p50": ms[ms.size() / 2], "p95": ms[int(ms.size() * 0.95)], "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}

func middle(rows: Array, key: String) -> float:
	var all: Array = rows.map(func(x: Dictionary) -> float: return x[key])
	all.sort()
	return all[all.size() / 2]

func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game
	main.world_layout = "regions"
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.luck_seed = 3
	root.add_child(main)
	await process_frame
	main.new_game(true)
	for i in 20:
		await process_frame
	var r: RefCounted = main.rules
	r.guide = r.asks.size()
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1"]}      # FIXTURE: the first gate passed (its fence low), the second and third open
	r._fence_up()
	main.view.resync()
	var v: Node3D = main.view
	var out := OS.get_environment("PLAY_OUT")
	const W := PI * 0.5
	# [name, x, z, yaw, pitch, turning]
	var views: Array = [["spawn", 0.4, 2.0, 0.0, 0.0, 0.0], ["the grove of Homestead", 66.0, 40.0, -W - 0.5, 0.05, 0.0], ["the great oak at the crossroads", -30.0, -40.0, 0.7, 0.1, 0.0],
		["the crossroads: a passed gate, a low fence, two open gates", -44.0, -60.0, 0.9, 0.0, 0.0], ["the Hills: a clearing, turning", -150.0, -52.0, W + 2.6, 0.05, 1.5], ["the tree on the hill", -126.4, 30.0, W, 0.08, 0.0],
		["the Ridge: pines, boulders and the pass", -126.4, -110.0, 0.4, 0.08, 0.0], ["the top of the pass, looking back", -126.4, -160.0, PI, -0.05, 0.0], ["the Coast from the third gate", -40.0, -72.0, -W, 0.0, 0.0],
		["the bridge ahead", 0.0, -72.0, -W, -0.05, 0.0], ["on the bridge, the creek underfoot", 11.0, -72.0, 0.0, -0.3, 0.0], ["the creek from its bank, turning", 5.5, -130.0, -W + 0.6, -0.15, 1.5],
		["the beach and the sea", 112.0, -150.0, -W, -0.05, 0.0], ["palms and rocks on the sand", 118.0, -110.0, 0.3, 0.0, 0.0]]
	var rows: Array = []
	for view: Array in views:
		r.pos = Vector3(float(view[1]), r.ground(Vector2(float(view[1]), float(view[2]))), float(view[2]))
		r.pitch = float(view[4])
		var with: Array = []
		var without: Array = []
		for round in 5:
			for drawn: bool in [true, false]:
				v.landmarks.visible = drawn
				v.water.visible = drawn
				r.yaw = float(view[3])
				(with if drawn else without).append(await frames(0.8, float(view[5])))
		v.landmarks.visible = true
		v.water.visible = true
		r.yaw = float(view[3])
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		if out != "":
			root.get_texture().get_image().save_jpg("%s/%02d.jpg" % [out, rows.size() + 1], 0.9)
		var row := {"what": view[0], "with_p50_ms": snappedf(middle(with, "p50"), 0.01), "without_p50_ms": snappedf(middle(without, "p50"), 0.01), "with_p95_ms": snappedf(middle(with, "p95"), 0.01), "without_p95_ms": snappedf(middle(without, "p95"), 0.01),
			"draw_calls_with": with[0]["draw_calls"], "draw_calls_without": without[0]["draw_calls"], "triangles_with": with[0]["triangles"], "triangles_without": without[0]["triangles"]}
		row["cost_ms"] = snappedf(float(row["with_p50_ms"]) - float(row["without_p50_ms"]), 0.01)
		rows.append(row)
		print("PLAY %s" % JSON.stringify(row))
	if out != "":
		var file := FileAccess.open(out + "/art_frames.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"gpu": RenderingServer.get_video_adapter_name(), "size": str(root.size), "landmarks": v.landmarks.shown, "water_triangles": v.water.triangles, "rows": rows,
			"note": "the same views with the trees, rocks and water drawn and not drawn, five rounds in turns, the middle of the rounds' middles. Software GL unless a card is named: not a phone."}, "  "))
	print("play OK")
	main.queue_free()
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 400:
		await process_frame
	quit(0)
