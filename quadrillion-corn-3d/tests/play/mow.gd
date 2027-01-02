extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 07: what the rake and the vacuum do. First with earned money: ten corn by hand, $100, the rake, a path into the field. Then marked as QA, with
## tools that nobody paid: hand, rake and vacuum one after another, each 15 seconds straight into whole corn, with the same hands. Rendered:
##   tests/play.sh mow          FAST=1 leaves out the earning
const Hands := preload("res://tests/play/hands.gd")
const MOW := 15.0
var failures := 0
var main: Node = null
var h: RefCounted = null
var rates := {}

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func still(id: String) -> void:
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

## NOT what a player sees: the same world from above, to show the path that was cut.
func from_above(id: String, x: float) -> void:
	main.set_physics_process(false)
	main.set_process(false)
	main.hud.visible = false
	main.view._hand.visible = false
	main.view.camera.position = Vector3(x, 15.0, -13.5)
	main.view.camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	await h.shot(id)
	main.view._hand.visible = true
	main.hud.visible = true
	main.set_process(true)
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
	h.write(OS.get_environment("PLAY_OUT") + "/play.json", {"failures": failures, "rates": rates})
	await h.end(failures)

func earned() -> void:
	var r: RefCounted = main.rules
	ok(await h.cut_until(10), "ten corn by hand")
	ok(await h.go(Vector2(r.data["machine"]["x"], r.data["machine"]["z"]), 2.3), "at the machine")
	while r.popping_until != 0 or r.tray > 0:
		await physics_frame
	ok(await h.go(Vector2(r.data["stall"]["x"], r.data["stall"]["z"]), 2.5), "at the stall")
	await h.ticks(30)
	ok(r.cents == 1000, "the first $10 are earned")
	var s: Vector2 = r.stand(r.tool("rake"))
	ok(await h.go(s + Vector2(0, -1.6), 0.4), "before the rake")
	await look_at(s, 1.2)
	h.button(true)
	await h.ticks(2)
	h.button(false)
	ok(r.owns("rake") and r.held == "rake" and r.cents == 1000 and not r.qa, "the rake is picked up, under the demo's rule")
	h.note("the rake is bought")
	await mow("earned_rake", 4.4)
	h.let_go()

## QA ACCESS, not play: nothing here is earned or owned, and the player's own save is not touched.
func qa() -> void:
	main.set_qa(true)
	await h.ticks(5)
	h.button(true)
	await h.ticks(2)
	h.button(false)
	for row: Array in [["hand", KEY_1, 4.4], ["rake", KEY_2, -0.4], ["vacuum", KEY_3, -7.6]]:
		await tap(row[1])
		ok(main.rules.held == row[0], "QA: the %s is in the hand" % row[0])
		await mow("qa_%s" % row[0], row[2])
	ok(main.rules.tools.is_empty(), "and none was owned for that")
	ok(rates["qa_rake"]["corn"] > 4 * rates["qa_hand"]["corn"] and rates["qa_vacuum"]["corn"] > 2 * rates["qa_rake"]["corn"], "the rake cuts over four times what the hand does, the vacuum over twice what the rake does")

## Straight on into whole corn from the edge of the field, the button held, for MOW seconds: how much came of it.
func mow(name: String, x: float) -> void:
	var r: RefCounted = main.rules
	ok(await h.go(Vector2(x, -8.4), 0.3), "%s: before whole corn" % name)
	await look_at(Vector2(x, -80.0), -6.0)
	await still(name + "_1_before")
	var from: int = r.tick
	var had: int = r.harvested
	var at: Array = []
	var blows := 0
	var shown := 0
	h.button(true)
	h.key(KEY_W, true)
	while r.tick < from + int(MOW * 60):
		var was: int = r.harvested
		var struck: int = r.struck_at
		await physics_frame
		blows += 1 if r.struck_at != struck else 0
		for i in r.harvested - was:
			at.append(r.tick - from)
		if r.harvested > was and shown == 0 and r.harvested - had >= (3 if name == "qa_hand" else 12):
			shown = 1
			for t in [2, 7, 8]:
				await h.ticks(t)
				await still("%s_2_cut_%02d" % [name, r.tick - r.struck_at])
	h.button(false)
	h.key(KEY_W, false)
	var best := 0
	for i in at.size():
		best = maxi(best, at.filter(func(t: int) -> bool: return t >= at[i] and t < at[i] + 60).size())
	var got: int = r.harvested - had
	rates[name] = {"corn": got, "seconds": MOW, "corn_per_s": snappedf(got / MOW, 0.01), "best_second": best, "blows": blows, "metres": snappedf(-8.4 - r.pos.z, 0.1)}
	h.note(name, rates[name])
	ok(got > 0, "%s: %d corn in %d seconds, %d in the best one" % [name, got, MOW, best])
	await look_at(r.place() + Vector2(0, 8), 0.6)
	await still(name + "_3_the_way_back")
	await from_above(name + "_4_from_above", x)
	ok(await h.go(Vector2(x, -8.4), 0.5), "%s: and back out" % name)
