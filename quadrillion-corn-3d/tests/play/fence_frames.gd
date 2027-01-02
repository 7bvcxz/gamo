extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 26 (#259): what the fences cost to draw, in the world of regions (DEVELOPMENT). The same views with the fences drawn and not drawn, in turns
## (A, B, A, B …) so that both meet the same load of the machine; no vsync. Software GL under Xvfb unless a card is there: it compares the two
## with each other and says nothing about a phone.      tests/play.sh fence_frames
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
	return {"p50": ms[ms.size() / 2], "p95": ms[int(ms.size() * 0.95)], "frames": ms.size(), "tick_ms": tick_ms,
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
	var r: RefCounted = main.rules
	var f: Node3D = main.view.fences
	var out := OS.get_environment("PLAY_OUT")
	var rows: Array = []
	# [what, x, z, yaw, turning]
	for v: Array in [["before the first gate, looking at it", -42.0, -55.2, PI * 0.5, 0.0], ["at the crossroads of the three gates, turning", -44.0, -60.0, 0.0, 1.5],
			["along the fence to the Hills, 160 m of it ahead", -46.0, 60.0, 0.0, 0.0], ["in a corner of the world, turning", 108.0, 60.0, 0.0, 1.5], ["before the door, as a game begins", 0.4, 2.0, 0.0, 0.0]]:
		r.pos = Vector3(float(v[1]), 0, float(v[2]))
		r.pitch = 0.0
		var with: Array = []
		var without: Array = []
		for round in 5:
			for drawn: bool in [true, false]:
				f.visible = drawn
				r.yaw = float(v[3])
				(with if drawn else without).append(await frames(1.2, float(v[4])))
		f.visible = true
		r.yaw = float(v[3])
		await process_frame
		await RenderingServer.frame_post_draw
		if out != "":
			root.get_texture().get_image().save_jpg("%s/%02d_with.jpg" % [out, rows.size() + 1], 0.88)
		var row := {"what": v[0], "with_fences_p50_ms": snappedf(middle(with, "p50"), 0.01), "without_p50_ms": snappedf(middle(without, "p50"), 0.01), "with_fences_p95_ms": snappedf(middle(with, "p95"), 0.01), "without_p95_ms": snappedf(middle(without, "p95"), 0.01),
			"draw_calls_with": with[0]["draw_calls"], "draw_calls_without": without[0]["draw_calls"], "triangles_with": with[0]["triangles"], "triangles_without": without[0]["triangles"],
			"worst_tick_ms": snappedf(maxf(middle(with, "tick_ms"), middle(without, "tick_ms")), 0.01), "rounds": 5}
		row["cost_ms"] = snappedf(float(row["with_fences_p50_ms"]) - float(row["without_p50_ms"]), 0.01)
		rows.append(row)
		print("PLAY %s" % JSON.stringify(row))
	var all := {"gpu": RenderingServer.get_video_adapter_name(), "size": str(root.size), "panels": f.panels, "pieces_of_fence_in_the_rules": r.fences.size(), "rows": rows,
		"note": "the same views with the fences drawn and not drawn, five rounds in turns, the middle of the rounds' middles. Software GL unless a card is named: not a phone."}
	if out != "":
		var file := FileAccess.open(out + "/fence_frames.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(all, "  "))
	print("play OK")
	main.queue_free()
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 400:
		await process_frame
	quit(0)
