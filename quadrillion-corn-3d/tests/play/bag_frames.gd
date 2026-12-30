extends SceneTree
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
	ok(await h.cut_until(10), "the tenth by hand")
	for t: int in [4, 18]:
		while since("full") < t:
			await physics_frame
		await h.shot("02_full_%02d_ticks" % t)
	await h.ticks(60)
	ok(r.corn == 10 and r.room() == 0 and main.hud.carry_text.text == "/10", "ten of ten")
	var id: int = h.nearest_plant(r.place())
	while not h.turn_to(r.field.centre(id), 1.2) and r.tick < 3600:
		await physics_frame
	var hp: int = r.field.hp[id]
	await press()
	for t: int in [3, 8]:
		while since("no_room") < t:
			await physics_frame
		await h.shot("03_a_blow_in_vain_%02d_ticks" % t)
	ok(r.field.hp[id] == hp, "a full bag strikes nothing")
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
	await h.shot("06_and_the_rest_stands")
	ok(r.harvested == had + 3 and r.corn == 50, "three fell, and the bag has fifty of fifty (%d, %d)" % [r.harvested - had, r.corn])
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
