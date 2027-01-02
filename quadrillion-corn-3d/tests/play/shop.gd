extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 06: the first $10 are earned by hand; then the rake is picked up in the house (the demo gives the tools away: Step 17). Then, marked as QA and with no money, every tool in the hand. Rendered:
##   tests/play.sh shop          FAST=1 leaves out the earning and begins with the QA part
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

func look_at(at: Vector2, height: float, most := 90) -> void:
	for i in most:
		if h.turn_to(at, height):
			break
		await physics_frame
	await h.ticks(2)

func tap(code: Key) -> void:
	h.key(code, true)
	await h.ticks(2)
	h.key(code, false)
	await h.ticks(2)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	if OS.get_environment("FAST") == "":
		await earned()
	await qa()
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	h.write(OS.get_environment("PLAY_OUT") + "/play.json", {"failures": failures})
	await h.end(failures)

func earned() -> void:
	var r: RefCounted = main.rules
	ok(await h.cut_until(10), "ten corn by hand")
	ok(await h.go(Vector2(r.data["machine"]["x"], r.data["machine"]["z"]), 2.3), "at the machine")
	while r.popping_until != 0 or r.tray > 0:
		await physics_frame
	ok(await h.go(Vector2(r.data["stall"]["x"], r.data["stall"]["z"]), 2.5), "at the stall")
	await h.ticks(60)
	ok(r.cents == 1000, "the first $10 are earned")
	ok(main.view.wanted() == "" and r.guide == 5, "no arrow over the house yet: the first run asks for the hand")
	ok(await h.buy("hand"), "the hand for $5")
	await h.close_page()
	await h.ticks(4)
	ok(main.view.wanted() == "house" and r.guide == r.asks.size(), "the first run is done, and the arrow is over the house")
	await look_at(Vector2(0, 1.6), 3.0)
	await still("01_something_in_the_house")
	h.note("off to the house")
	ok(await h.go(Vector2(0, 4.6), 0.6), "in the house")
	await look_at(Vector2(0, 8.6), 1.1)
	await still("02_four_tools")
	var s: Vector2 = r.stand(r.tool("rake"))
	ok(await h.go(s + Vector2(0, -1.6), 0.4), "before the rake")
	await look_at(s, 1.2)
	await still("03_before_the_rake")
	h.button(true)
	await h.ticks(2)
	h.button(false)
	ok(r.owns("rake") and r.cents == 500 and r.gifts == {"rake": true} and r.held == "rake", "one press takes it, under the demo's rule: the $5 are still there")
	h.note("the rake is bought", {"cents": r.cents})
	for t in [6, 16]:
		await h.ticks(t)
		await still("04_got_%02d" % t)
	await tap(KEY_1)
	await h.ticks(20)
	ok(r.held == "hand", "1 takes the hand again")
	await tap(KEY_2)
	await h.ticks(20)
	await still("05_rake_in_the_hand")
	h.let_go()

## QA ACCESS, not play: nothing here is earned, and the player's own save is not touched.
func qa() -> void:
	var r: RefCounted = main.rules
	main.set_qa(true)
	await h.ticks(5)
	h.button(true)                                      # the first click only catches the pointer
	await h.ticks(2)
	h.button(false)
	ok(r.qa and r.tools.is_empty(), "a QA run begins")
	await look_at(r.place() + Vector2(0, -6), 1.3)
	var n := 1
	for id: String in ["hand", "rake", "vacuum", "gun", "rocket"]:
		await tap(KEY_1 + n - 1)
		await h.ticks(24)
		ok(r.held == id, "%d is the %s" % [n, id])
		await still("06_qa_%d_%s" % [n, id])
		n += 1
	r.cents = 200000                                    # FIXTURE: money for three of the four
	ok(await h.go(Vector2(0, 4.2), 0.6), "in the house")
	await look_at(Vector2(0, 8.6), 1.1)
	await still("07_qa_money_for_three")
