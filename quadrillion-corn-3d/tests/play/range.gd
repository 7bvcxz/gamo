extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 08, all of it marked as QA: nobody earned the gun or the rocket here. One corn cut by hand and six more given, seven popcorn at the dummies, each for a corn (#282); then three rockets into
## whole corn from the hub. Rendered:   tests/play.sh range
const Hands := preload("res://tests/play/hands.gd")
const Throw := preload("res://tests/throw.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func still(id: String) -> void:
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func look_at(at: Vector2, height: float, most := 120) -> void:
	for i in most:
		if h.turn_to(at, height):
			break
		await physics_frame
	await h.ticks(2)

func tap(code: Key) -> void:
	h.key(code, true)
	await h.ticks(2)
	h.key(code, false)
	await h.ticks(20)

func told(kind: String) -> int:
	return main.rules.news.filter(func(n: Dictionary) -> bool: return n["kind"] == kind).size()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.world_layout = "rings"               # the world before 0.1.11, where the places and the fields' gifts of this script are (#264). What it shows, the tools' reach, is the same in the world of regions; there tests/test_gifts.gd and tests/play/terrain.gd ask for it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	main.set_qa(true)
	await h.ticks(5)
	h.button(true)
	await h.ticks(2)
	h.button(false)
	await gun()
	await rocket()
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	h.write(OS.get_environment("PLAY_OUT") + "/play.json", {"failures": failures})
	await h.end(failures)

func gun() -> void:
	var r: RefCounted = main.rules
	ok(await h.cut_until(1), "one corn by hand")
	var d: Array = r.data["dummies"]
	ok(await h.go(Vector2(d[1]["x"], 3.6), 0.5), "before the dummies")
	await tap(KEY_4)
	await look_at(Vector2(d[1]["x"], d[1]["z"]), 0.9)
	await still("01_gun_and_dummies")
	h.button(true)
	await h.ticks(2)
	h.button(false)
	ok(r.corn == 1 and r.clip == 7, "making it ready takes no corn")
	r.corn = 7                                            # FIXTURE: six more, for seven shots
	await h.ticks(16)
	await still("02_loading")
	await h.ticks(30)
	await still("03_loaded")
	var n := 0
	for i: int in [1, 0, 2]:                              # two or three at each
		await look_at(Vector2(d[i]["x"], d[i]["z"]), 0.9)
		h.button(true)
		await h.ticks(12 if i == 1 else 20)
		h.button(false)
		if i == 1:
			await still("04_popcorn_flies")
		await h.ticks(14)
		n += 1
		await still("05_dummy_%d" % n)
	h.button(true)
	await h.ticks(60)
	h.button(false)
	ok(told("shot") == 7 and r.ammo == 0 and r.corn == 0, "seven corn are seven shots and no more: %d" % told("shot"))
	ok(told("bonk") >= 5, "%d of them hit a dummy" % told("bonk"))
	h.note("gun", {"shots": told("shot"), "hits": told("bonk")})
	await still("06_empty")

## The look goes to where one that is thrown comes down on the nearest corn (#272).
func aim() -> void:
	for i in 120:
		var to: Dictionary = Throw.next(main.rules, h.nearest_plant(main.rules.place()))
		if h._turn(to["yaw"], to["pitch"]):
			return
		await physics_frame

func rocket() -> void:
	var r: RefCounted = main.rules
	ok(await h.go(Vector2(-10.6, -3.2), 0.5), "in the hub, six metres before the corn")
	await tap(KEY_5)
	await aim()
	for shot in 3:
		while r.tick < r.ready_at:
			await physics_frame
		await h.ticks(3)
		var where: Vector3 = Throw.lands(r)["at"]              # (#272: the picture does not say it beforehand; the rules can be asked)
		var lit: int = r.patch(Vector2i(r.field.column(where.x), r.field.column(where.z)), r.rows("rocket")).filter(r.strikeable).size()
		var had: int = r.harvested
		await still("%d1_aimed" % (shot + 1))
		h.button(true)
		await h.ticks(2)
		h.button(false)
		var fired: int = r.struck_at
		ok(not r.flying.is_empty(), "rocket %d is on its way" % (shot + 1))
		await h.ticks(5)
		await still("%d2_flies" % (shot + 1))
		while not r.flying.is_empty():
			await physics_frame
		var landed: int = r.tick
		if shot < 2:
			for t: int in [1, 4, 7, 13, 19]:
				await h.ticks(t)
				await still("%d3_burst_%02d" % [shot + 1, r.tick - landed])
		var frames: Array = []                                # the third is let burst without a picture taken: how long its frames are
		while shot == 2 and r.tick < landed + 48:
			var t0 := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			frames.append((Time.get_ticks_usec() - t0) / 1000.0)
		frames.sort()
		ok(r.harvested - had == lit and lit > (35 if shot == 0 else 0), "it cut the %d that stood in the round patch it came down in, all at once" % lit)      # the first with more than half of its 69 cells in the field (it may come down by the edge); the others where some was cut before
		h.note("rocket %d" % (shot + 1), {"cut": r.harvested - had, "in_the_patch": lit, "flight_ticks": landed - fired, "corn": r.corn})
		if shot == 2:
			h.note("frames of a burst, software GL", {"frames": frames.size(), "p50_ms": snappedf(frames[frames.size() / 2], 0.1), "max_ms": snappedf(frames[-1], 0.1)})
		if shot < 2:
			ok(await h.go(r.place() + Vector2(0, -4.2), 0.6), "nearer")
			await aim()
	main.set_physics_process(false)                       # NOT what a player sees: from above
	main.set_process(false)
	main.hud.visible = false
	main.view._hand.visible = false
	main.view.camera.position = Vector3(r.pos.x, 26.0, r.pos.z - 8.0)
	main.view.camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	await h.shot("9_from_above")
	main.set_process(true)
	main.set_physics_process(true)
