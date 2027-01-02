extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 04: twenty corn by hand, into the machine, off for more while it works, back, over the counter. Rendered, with real inputs:
##   tests/play.sh hub
const Hands := preload("res://tests/play/hands.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

## A picture of the tick it is named after: the rules wait while it is taken.
func still(id: String) -> void:
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func when(kind: String) -> int:
	for i in range(main.rules.news.size() - 1, -1, -1):
		if main.rules.news[i]["kind"] == kind:
			return int(main.rules.news[i]["tick"])
	return -1

func after(kind: String, n: int) -> void:
	for i in 1200:
		if when(kind) >= 0 and main.rules.tick - when(kind) >= n:
			return
		await physics_frame
	ok(false, "%s never came" % kind)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	var r: RefCounted = main.rules
	var m := Vector2(r.data["machine"]["x"], r.data["machine"]["z"])
	var s := Vector2(r.data["stall"]["x"], r.data["stall"]["z"])
	ok(await h.cut_until(22, 9000), "twenty-two corn by hand")
	h.note("22 corn")
	ok(await h.go(m, 2.5), "at the machine")
	h.turn_to(m, 2.2)
	await after("loaded", 14)
	h.turn_to(m, 2.2)
	await still("01_loading")
	ok(r.corn == 2 and r.hopper == 10 and r.popping_until != 0, "two batches went in, two corn stayed")
	for i in 20:
		h.turn_to(m, 1.9)
		await physics_frame
	await after("loaded", 120)
	await still("02_popping")
	# off to the stall side and back: the machine works alone
	ok(await h.go(Vector2(-10.6, -2.4), 0.6), "away from it")
	for i in 40:
		h.turn_to(m, 1.6)
		await physics_frame
	await after("popped", 40)
	h.note("first batch done, nobody there", {"tray": r.tray, "popping": r.popping_until != 0})
	await still("03_from_afar")
	ok(r.tray == 1 and r.popcorn == 0 and r.popping_until != 0, "one popcorn waits and the next ten corn pop, with nobody there")
	for i in 600:
		if r.tray < 20:
			await physics_frame
	for i in 40:
		h.turn_to(m, 1.6)
		await physics_frame
	await still("04_twenty_wait")
	ok(await h.go(m, 2.5), "back at the machine")
	await after("collected", 12)
	await still("05_collecting")
	ok(r.popcorn == 2, "both are taken")
	var left: int = r.tick
	ok(await h.go(s, 2.6), "at the stall")
	h.note("across the hub", {"seconds": snappedf((r.tick - left) / 60.0, 0.1)})
	for t in [6, 18, 30, 60]:
		h.turn_to(s, 1.3)
		await after("sold", t)
		await still("06_sale_%02d" % t)
	ok(r.cents == 2000 and r.popcorn == 0 and r.sold == 2, "two popcorn are $20, once")
	h.note("sold", {"cents": r.cents})
	h.key(KEY_TAB, true)
	h.key(KEY_TAB, false)
	await h.ticks(3)
	ok(main.page == "upgrades" and main.tree.visible, "the upgrade key opens its page")
	await h.shot("07_upgrades")
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	h.write(OS.get_environment("PLAY_OUT") + "/play.json", {"failures": failures})
	await h.end(failures)
