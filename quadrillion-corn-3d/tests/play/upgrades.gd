extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 05: the first $10 earned by hand, the first two upgrades bought with it, and the same ten corn again. Rendered, with real inputs:
##   tests/play.sh upgrades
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

## Ten corn, from the first blow to the last.
func ten() -> float:
	var r: RefCounted = main.rules
	var had: int = r.corn
	h.button(true)
	await h.cut_until(had + 1)
	var from: int = r.tick
	await h.cut_until(had + 10)
	return (r.tick - from) / 60.0

func sell() -> void:
	var r: RefCounted = main.rules
	var m := Vector2(r.data["machine"]["x"], r.data["machine"]["z"])
	var s := Vector2(r.data["stall"]["x"], r.data["stall"]["z"])
	ok(await h.go(m, 2.3), "at the machine")
	while r.popping_until != 0 or r.tray > 0:
		await physics_frame
	ok(await h.go(s, 2.5), "at the stall")
	await h.ticks(50)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	var r: RefCounted = main.rules
	var slow: float = await ten()
	await sell()
	h.note("first sale", {"cents": r.cents, "nine_more_corn_s": slow})
	ok(r.cents == 1000, "the first $10 are earned")
	await still("01_something_to_buy")
	h.key(KEY_TAB, true)
	h.key(KEY_TAB, false)
	await h.ticks(20)
	await still("02_the_hand_alone")
	ok(await h.buy("hand") and r.cents == 500, "the hand for $5")
	h.note("first upgrade")
	for t in [8, 14, 12]:
		await h.ticks(t)
		await still("03_growing_%02d" % (r.tick - int(r.news[-1]["tick"])))
	ok(await h.buy("wide") and r.cents == 100, "and a second hand for $4 of the $5 that are left")
	await h.ticks(45)
	await still("04_more_behind_them")
	await h.close_page()
	ok(main.page == "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "back in the world, the pointer caught again")
	ok(await h.go(r.field.centre(h.nearest_plant(r.place())), 2.0), "back at the corn")
	var fast: float = await ten()
	h.note("ten corn again", {"nine_more_corn_s": fast})
	ok(fast < slow * 0.75, "the same nine corn take %.1f s and no longer %.1f" % [fast, slow])
	await sell()
	h.note("second sale", {"cents": r.cents})
	h.key(KEY_TAB, true)
	h.key(KEY_TAB, false)
	await h.ticks(30)
	await still("05_second_visit")
	# FIXTURE from here, not play: the whole tree, to look at
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = maxi(1, u["cents"].size() - 1)
	r._add_up()
	r.cents = 7512345
	await h.ticks(80)
	await still("06_fixture_whole_tree")
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	h.write(OS.get_environment("PLAY_OUT") + "/play.json", {"failures": failures})
	await h.end(failures)
