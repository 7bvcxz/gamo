extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 33 (#266): the bag on the glass, moment by moment, and a rocket that lands with three places left. Rendered: tests/play.sh bag_frames
## FIXTURE: what is in the bag and the tool in the hand are set here; tests/play/pen.gd plays a bag filled by hand.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func since(kind: String) -> int:
	for i in range(r.news.size() - 1, -1, -1):
		if r.news[i]["kind"] == kind:
			return r.tick - int(r.news[i]["tick"])
	return 100000

func press() -> void:
	h.button(true)
	await h.ticks(2)
	h.button(false)

## How many points of each slot are another when there is no picture of a lock: with the locks drawn, many in those that are locked and none in the others.
func locks() -> Dictionary:
	var bar: Control = main.hud.bar
	main.set_paused(true)                     # (nothing in the world moves between the two pictures)
	main.sheet.visible = false
	main.view.visible = false                 # (the wind goes on)
	bar.visible = true                        # (it is put away in a pause)
	var got := []
	var lock: Texture2D = bar._lock
	for t: Texture2D in [lock, ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))]:
		bar._lock = t
		bar.queue_redraw()
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		got.append(root.get_texture().get_image())
	bar._lock = lock
	main.view.visible = true
	main.set_paused(false)
	var out := {}
	for id: String in bar.slots:
		var at: Rect2i = Rect2i(root.get_final_transform() * (bar.slots[id] as Control).get_global_rect())
		var n := 0
		for y in range(at.position.y, at.end.y):
			for x in range(at.position.x, at.end.x):
				n += 1 if (got[0].get_pixel(x, y) - got[1].get_pixel(x, y)).get_luminance() != 0.0 else 0
		out[id] = n
	return out

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	r = main.rules
	r.corn = 9
	await h.ticks(20)
	await h.shot("01_nine")
	var locked := await locks()
	ok(locked.size() == 5 and locked.keys().all(func(id: String) -> bool: return (int(locked[id]) > 60) == not r.usable(id)), "a lock lies on each tool that cannot be held yet, and on no other: %s" % [locked])
	ok(await h.cut_until(10), "the tenth by hand")
	for t: int in [4, 18]:
		while since("full") < t:
			await physics_frame
		await h.shot("02_full_%02d_ticks" % t)
	await h.ticks(60)
	ok(r.corn == 10 and r.room() == 0 and main.hud.corn_text.text == "10", "ten, and full")
	var had_ten: int = r.harvested
	h.button(true)
	while r.harvested == had_ten and r.tick < 7200:
		var id: int = h.nearest_plant(r.place())
		h.step_up_to(id)
		await physics_frame
	h.let_go()
	for t: int in [4, 14, 40]:
		while since("harvested") < t:
			await physics_frame
		await h.shot("03_one_more_%02d_ticks" % t)
	await h.ticks(30)
	ok(r.corn == 10 and r.harvested == had_ten + 1 and r.field.lying == 1, "one more is cut with a full bag, and lies there")
	# a vacuum among them, with a full bag
	r.tools["vacuum"] = true
	h.key(KEY_3, true)
	await h.ticks(2)
	h.key(KEY_3, false)
	h.button(true)
	for i in 600:
		h.step_up_to(h.nearest_plant(r.place()))
		await physics_frame
		if i == 240:
			await h.shot("03b_a_vacuum_with_a_full_bag")
	h.let_go()
	await h.ticks(45)
	await h.shot("03c_what_it_left")
	ok(r.corn == 10 and r.harvested > had_ten + 5 and r.field.lying == r.harvested - had_ten, "the vacuum cuts on with it, too: %d lie" % r.field.lying)
	# a rocket with three places left
	r.tools["rocket"] = true
	r.owned["bag"] = 2
	r._add_up()
	r.corn = 47
	h.key(KEY_5, true)
	await h.ticks(2)
	h.key(KEY_5, false)
	r.pos = Vector3(float(r.data["spawn"]["x"]), 0.0, float(r.data["spawn"]["z"]))
	r.yaw = 0.0
	r.pitch = -0.12
	main.view.resync()
	await h.ticks(50)
	await h.shot("04_before_the_rocket")
	var had: int = r.harvested
	await press()
	while r.flying.is_empty() and r.tick < 7200:
		await physics_frame
	while not r.flying.is_empty():
		await physics_frame
	await h.ticks(6)
	await h.shot("05_three_of_them")
	await h.ticks(50)
	await h.shot("06_and_it_all_lies")
	ok(r.harvested > had + 3 and r.corn >= 47, "all that it reached fell, and none of it went into the bag by itself (%d, %d)" % [r.harvested - had, r.corn])
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
