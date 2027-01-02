extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 02: a way cut into the corn with keys and the mouse, seen before and after; then, as a labelled fixture, a whole field of 10,000 cleared
## while every frame is timed. Rendered and in real time:   tests/play.sh fields
const Hands := preload("res://tests/play/hands.gd")
const ROUTE := 14                              # plants cut by hand, straight ahead
var failures := 0
var main: Node = null
var h: RefCounted = null
var traces: Array = []

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("PLAY_OUT")
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, out)
	h.big_bag()
	var r: RefCounted = main.rules
	var f: RefCounted = r.field
	h.note("begin", {"plants": f.hp.size() - f.hp.count(0), "fields": f.clusters.size(), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)})
	await h.ticks(20)
	await h.shot("01_hub")
	# a way straight ahead, by hand
	h.key(KEY_W, true)
	while r.aimed() < 0 and r.tick < 1200:
		await physics_frame
	h.key(KEY_W, false)
	await h.shot("02_before")
	var from: Vector2 = r.place()
	h.button(true)
	h.key(KEY_W, true)
	while r.harvested < ROUTE and r.tick < 60 * 60 * 2:
		await physics_frame
	h.key(KEY_W, false)
	h.button(false)
	h.note("route cut", {"plants": r.harvested, "metres": snappedf(from.distance_to(r.place()), 0.1)})
	ok(r.harvested == ROUTE and from.distance_to(r.place()) > (ROUTE - 3) * f.cell, "a way of %.1f m is cut by hand" % from.distance_to(r.place()))
	await h.shot("03_inside")
	ok(await h.walk_to(from + Vector2(0, 1.0), 0.4, 900), "and it leads back out")
	for i in 90:
		h.turn_to(from + Vector2(0, -12), 1.2)
		await physics_frame
	await h.shot("04_after")
	h.let_go()
	await fixture()
	h.note("end", {"failures": failures})
	h.write(out + "/play.json", {"failures": failures, "traces": traces, "gpu": RenderingServer.get_video_adapter_name(), "size": str(root.size)})
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)

## FIXTURE, not play: the player is put before the field of 10,000 and it is cut by the test, not earned.
func fixture() -> void:
	var r: RefCounted = main.rules
	var f: RefCounted = r.field
	var k: int = f.clusters.find(f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0])
	var plants := PackedInt32Array()
	for id in f.cluster_of.size():
		if f.cluster_of[id] == k + 1:
			plants.append(id)
	var middle := Vector2(f.clusters[k]["x"], f.clusters[k]["z"])
	for id in plants:                              # a clearing to stand in
		if f.centre(id).distance_to(middle) < 6.0:
			f.hit(id, 100)
	r.pos = Vector3(middle.x, 0, middle.y + 4.0)
	r.yaw = 0.0
	r.pitch = 0.0
	main.show_now()
	await h.ticks(10)
	await h.shot("05_fixture_middle_of_10000")
	await trace("in the middle of 10,000, turning", 150, func(_i: int) -> void: r.yaw = wrapf(r.yaw + 0.042, -PI, PI))
	r.yaw = 0.0
	var at := [0]
	plants.reverse()
	await trace("49 plants cut in one tick, each half second", 150, func(i: int) -> void:
		if i % 30 == 0:
			cut(plants, at, 49))
	await trace("250 plants cut a tick until 10,000 are gone", 60, func(_i: int) -> void: cut(plants, at, 250))
	ok(f.cut[k] == 10000, "the whole field is cut: %d" % f.cut[k])
	await h.ticks(30)
	ok(main.view.corn.drawn() == f.hp.size() - f.hp.count(0), "and the picture has what stands: %d" % main.view.corn.drawn())
	await h.shot("06_fixture_cleared")

func cut(plants: PackedInt32Array, at: Array, many: int) -> void:
	var r: RefCounted = main.rules
	var n := 0
	while n < many and at[0] < plants.size():
		if r.field.hit(plants[at[0]], 100):
			main.view.corn.fell(plants[at[0]])
			n += 1
		at[0] += 1

func trace(what: String, ticks: int, each: Callable) -> void:
	var ms: Array[float] = []
	var worst_tick := 0.0
	var last := Time.get_ticks_usec()
	for i in ticks:                                # drawn frames: when one is late the engine makes several ticks in a row, and those cost nothing
		each.call(i)
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append(snappedf((now - last) / 1000.0, 0.1))
		last = now
		worst_tick = maxf(worst_tick, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var sorted := ms.duplicate()
	sorted.sort()
	var row := {"p50_ms": sorted[sorted.size() / 2], "p95_ms": sorted[int(sorted.size() * 0.95)], "max_ms": sorted[-1], "worst_tick_ms": snappedf(worst_tick, 0.01),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}
	h.note(what, row)
	row["what"] = what
	row["ms"] = ms
	traces.append(row)
