extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 09, all of it marked: the tools are held by QA access and FIXTURE takes the corn of a field away but for its last plants. What is seen is what a
## player sees when the last plants of a field fall by a tool. Rendered:   tests/play.sh feast
const Hands := preload("res://tests/play/hands.gd")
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

func look_at(at: Vector2, height: float, most := 160) -> void:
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

## FIXTURE: a field without its corn, but for the plants of `keep`.
func strip(k: int, keep: Array) -> void:
	var r: RefCounted = main.rules
	var hp: PackedByteArray = r.field.hp.duplicate()
	for id in hp.size():
		if r.field.cluster_of[id] == k + 1 and not keep.has(id):
			hp[id] = 0
	r._regrow(hp)
	r._count_up()
	main.view.resync()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.world_layout = "rings"               # the world before 0.1.11, where the places and the fields' gifts of this script are (#264). What it shows, the feast, is the same in the world of regions; there tests/test_gifts.gd and tests/play/terrain.gd ask for it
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
	var r: RefCounted = main.rules
	await look_at(Vector2(0.4, -60.0), 6.0)
	await still("01_from_the_hub")
	ok(r.zone == -1 and r.bonus("harvest") == 0, "in the hub nothing is added")
	ok(await h.go(Vector2(0.4, -8.6), 0.4), "round the starter field to the first large one")
	await look_at(Vector2(0.4, -60.0), 6.0)
	await still("02_its_own_bonus")
	ok(r.zone == 0 and r.bonus("harvest") == 30, "beside the corn of the first large field: +0.3%")
	await tap(KEY_3)
	h.button(true)
	h.key(KEY_W, true)
	await h.ticks(150)
	h.key(KEY_W, false)
	h.button(false)
	await still("03_within")
	var near: Array = []                             # FIXTURE: what is left of the first field is what stands before the player
	var f: RefCounted = r.field
	var front: Vector2 = r.place() + r.ahead() * 3.4
	for id in f.hp.size():
		if f.hp[id] > 0 and f.cluster_of[id] == 1 and f.centre(id).distance_to(front) < 2.2:
			near.append(id)
	strip(0, near)
	await h.ticks(3)
	await still("04_fixture_the_last_%d" % near.size())
	h.button(true)
	var left := 900
	while not r.cleared(0) and left > 0:
		if r.targets().is_empty():
			var id := -1                              # the nearest of this field: the starter field behind is nearer at times
			for c: int in near:
				if f.hp[c] > 0 and (id < 0 or f.centre(c).distance_squared_to(r.place()) < f.centre(id).distance_squared_to(r.place())):
					id = c
			h.turn_to(f.centre(maxi(id, 0)), 1.0)
			h.key(KEY_W, true)
		else:
			h.key(KEY_W, false)
		await physics_frame
		left -= 1
	h.button(false)
	h.key(KEY_W, false)
	ok(r.cleared(0) and r.lasting == {"harvest": 30}, "the vacuum takes the last %d: 3,000 of 3,000" % near.size())
	var from: int = r.cleared_at["f01"]
	for t: int in [4, 14, 30, 60, 100, 140, 152, 166, 200]:
		while r.tick < from + t:
			await physics_frame
		await still("05_feast_%03d" % (r.tick - from))
	ok(await h.go(Vector2(10.0, -4.0), 0.6), "back to the hub")
	await look_at(Vector2(10.0, -60.0), 6.0)
	await still("06_hub_after")
	ok(r.zone == -1 and r.bonus("harvest") == 30, "in the hub it is still +0.3%")
	strip(3, [])                                     # FIXTURE: a second one of harvest, one of price, one of walk
	strip(1, [])
	strip(2, [])
	r.cleared_at["f02"] = r.tick
	r.cleared_at["f03"] = r.tick
	await h.ticks(60)
	await still("07_two_at_once")
	await h.ticks(150)
	ok(r.lasting == {"harvest": 60, "price": 30, "walk": 30}, "two of harvest, one of price, one of walk: %s" % r.lasting)
	await still("08_all_three")
	r.popcorn += 100                                 # FIXTURE: a hundred popcorn to sell
	var had: int = r.cents
	ok(await h.go(Vector2(float(r.data["stall"]["x"]), float(r.data["stall"]["z"]) + 2.0), 0.6), "to the stall")
	await h.ticks(70)
	ok(r.cents - had == 100300, "a hundred popcorn bring $1,003: %d" % (r.cents - had))
	await still("09_sold")
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	h.write(OS.get_environment("PLAY_OUT") + "/play.json", {"failures": failures})
	await h.end(failures)
