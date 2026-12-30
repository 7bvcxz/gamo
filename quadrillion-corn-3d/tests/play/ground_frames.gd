extends SceneTree
## Step 28 (#261): what the ground's height costs to draw and to step, in the world of regions (DEVELOPMENT). The same views in the same world
## with its heights and on level ground (main.world_level), in turns, three rounds, each time in a world that is built anew; no vsync. Software
## GL under Xvfb unless a card is there: it compares the two with each other and says nothing about a phone.      tests/play.sh ground_frames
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
	var tick_ms := 0.0
	while last - from < seconds * 1000000.0:
		r.yaw = wrapf(r.yaw + turn / 60.0, -PI, PI)
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		tick_ms = maxf(tick_ms, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		last = now
	ms.sort()
	return {"p50": ms[ms.size() / 2], "p95": ms[int(ms.size() * 0.95)], "tick_ms": tick_ms,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}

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
	main.luck_seed = 7
	root.add_child(main)
	await process_frame
	var out := OS.get_environment("PLAY_OUT")
	# [what, x, z, yaw, turning]
	var views: Array = [["before the door, as a game begins", 0.4, 2.0, 0.0, 0.0], ["on the lane over the hill's foot, turning", -126.4, 50.0, 0.0, 1.5], ["before the ridge, looking at it", -100.0, -130.0, 0.0, 0.0],
		["in the pass", -126.4, -160.0, 0.0, 0.0], ["at the crossroads of the three gates, turning", -44.0, -60.0, 0.0, 1.5], ["by the creek, turning", 4.0, -120.0, 0.0, 1.5]]
	var got := {}
	var built := {}
	for round in 3:
		for level: bool in [true, false]:
			main.world_level = level
			var from := Time.get_ticks_msec()
			main.new_game(true)
			built[level] = (built.get(level, []) as Array) + [Time.get_ticks_msec() - from]
			for i in 20:
				await process_frame
			var r: RefCounted = main.rules
			r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}      # FIXTURE: every gate open, so nobody is sent back before the door
			r._fence_up()
			for v: Array in views:
				r.pos = Vector3(float(v[1]), r.ground(Vector2(float(v[1]), float(v[2]))), float(v[2]))
				r.yaw = float(v[3])
				r.pitch = 0.0
				var key := "%s|%s" % [v[0], "level" if level else "heights"]
				got[key] = (got.get(key, []) as Array) + [await frames(1.0, float(v[4]))]
				if round == 0 and out != "" and not level:
					r.yaw = float(v[3])
					await process_frame
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_jpg("%s/%02d.jpg" % [out, views.find(v) + 1], 0.88)
	var rows: Array = []
	for v: Array in views:
		var a: Array = got["%s|heights" % v[0]]
		var b: Array = got["%s|level" % v[0]]
		var row := {"what": v[0], "heights_p50_ms": snappedf(middle(a, "p50"), 0.01), "level_p50_ms": snappedf(middle(b, "p50"), 0.01), "heights_p95_ms": snappedf(middle(a, "p95"), 0.01), "level_p95_ms": snappedf(middle(b, "p95"), 0.01),
			"triangles_heights": a[0]["triangles"], "triangles_level": b[0]["triangles"], "draw_calls_heights": a[0]["draw_calls"], "draw_calls_level": b[0]["draw_calls"],
			"worst_tick_ms_heights": snappedf(middle(a, "tick_ms"), 0.01), "worst_tick_ms_level": snappedf(middle(b, "tick_ms"), 0.01)}
		row["cost_ms"] = snappedf(float(row["heights_p50_ms"]) - float(row["level_p50_ms"]), 0.01)
		rows.append(row)
		print("PLAY %s" % JSON.stringify(row))
	var all := {"gpu": RenderingServer.get_video_adapter_name(), "size": str(root.size), "ground_pieces": main.view.ground_pieces, "ground_triangles_in_all": main.view.ground_triangles,
		"new_world_ms_heights": built[false], "new_world_ms_level": built[true], "rows": rows,
		"note": "the same views with the ground's heights and on level ground, three rounds in turns, each in a world built anew; the middle of the rounds' middles. Software GL unless a card is named: not a phone."}
	print("PLAY %s" % JSON.stringify({"new_world_ms_heights": built[false], "new_world_ms_level": built[true], "ground_triangles_in_all": main.view.ground_triangles}))
	if out != "":
		var file := FileAccess.open(out + "/ground_frames.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(all, "  "))
	print("play OK")
	main.queue_free()
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 400:
		await process_frame
	quit(0)
