extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 01: a new game, played with keys and the mouse until the first ten corn are popped and sold. Rendered and in real time:
##   tests/play.sh first_sale
const Hands := preload("res://tests/play/hands.gd")
var failures := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("PLAY_OUT")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var h := Hands.new(self, main, out)
	var r: RefCounted = main.rules
	await h.ticks(30)
	ok(main.titled and r.tick == 0 and main.title.menu()[0] == "new_game" and main.slot == 0, "the game opens on its title, with New Game first, and no tick has passed in half a second")
	await h.shot("00_title")
	ok(await h.play() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and main.slot == 1, "clicks on New Game and on the first save lead into the game, with the pointer caught")
	ok(r.tick < 40 and r.corn == 0 and r.cents == 0 and r.struck_at < 0, "a new game, and that click struck nothing (tick %d)" % r.tick)
	h.note("begin")
	await h.ticks(20)
	await h.shot("01_spawn")
	await h.ticks(60)                                  # a player looks before moving
	# walk to the corn that is in front, button down
	h.key(KEY_W, true)
	h.button(true)
	var first := 0
	while r.struck_at < 0 and r.tick < 1800:
		await physics_frame
	h.key(KEY_W, false)
	h.note("first blow", {"captured": Input.mouse_mode == Input.MOUSE_MODE_CAPTURED})
	first = r.struck_at
	await h.shot("02_first_blow")
	while r.corn < 1 and r.tick < 3600:
		await physics_frame
	h.note("first corn", {"ticks_after_first_blow": r.tick - first})
	ok(r.tick - first >= 120 and r.tick - first <= 122, "the third blow, two seconds after the first, brings the first corn")
	ok(r.tick <= 30 * 60, "the first corn comes within 30 s")
	await h.ticks(10)
	await h.shot("03_first_corn")
	ok(await h.cut_until(5), "five corn")
	await h.shot("04_five")
	ok(await h.cut_until(10), "ten corn")
	h.note("ten corn", {"walked_m": snappedf(r.walked, 0.1)})
	await h.shot("05_ten")
	var m := Vector2(r.data["machine"]["x"], r.data["machine"]["z"])
	ok(await h.go(m, 2.3), "at the machine")
	await h.ticks(2)
	ok(r.corn == 0 and r.popping_until != 0, "the machine took exactly ten and pops")
	h.note("popping")
	var from: int = r.tick
	await h.ticks(70)
	await h.shot("06_popping")
	while r.popcorn == 0 and r.tick < from + 600:
		await physics_frame
	h.note("popped", {"seconds": snappedf((r.tick - from) / 60.0, 0.01)})
	var when := {}
	for n in r.news:
		when[n["kind"]] = int(n["tick"])
	ok(int(when.get("popped", -1)) - int(when.get("popping", 0)) == 180 and r.popcorn == 1, "three seconds after the machine took the ten corn there is one popcorn")
	await h.shot("07_popped")
	var s := Vector2(r.data["stall"]["x"], r.data["stall"]["z"])
	ok(await h.go(s, 2.5), "at the stall")
	await h.ticks(2)
	h.note("first sale", {"cents": r.cents})
	ok(r.cents == 1000 and r.popcorn == 0, "one popcorn is 10 dollars")
	ok(r.tick <= 90 * 60, "the first sale comes within 90 s: %.1f s" % (r.tick / 60.0))
	await h.shot("08_sold")
	h.let_go()
	while r.tick < 90 * 60 and OS.get_environment("PLAY_FULL") != "":      # the rest of the ninety seconds: go on playing
		await h.cut_until(r.corn + 1, 400)
	await h.shot("09_after")
	h.note("end", {"corn": r.corn, "harvested": r.harvested, "failures": failures})
	h.write(out + "/play.json", {"failures": failures}) if out != "" else null
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
