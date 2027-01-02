extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 26 (#259): the gate and the fence by real key and mouse events, in the rendered game, in the world of regions (DEVELOPMENT: not what is
## published). The hands walk from the door to the first gate, press before it without a key and with one, walk through, and jump the fence both
## ways. FIXTURE, and the only one: the two fields that make the first key are cut by the script (cutting 3,100 plants by hand takes 27 minutes
## of the game's clock; tests/play/session.gd WORLD=regions does that, and takes the key by play).
##   tests/play.sh gates            DRAW=0 PLAY_ARGS="--fixed-fps 60" tests/play.sh gates     without pictures, as fast as the machine goes
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	failures += 0 if condition else 1
	print("%s %s" % ["ok" if condition else "FAIL", what])

func look(at: Vector2, height := 1.1) -> void:
	for i in 400:
		if h.turn_to(at, height):
			break
		await physics_frame
	await h.ticks(2)

func tap() -> void:
	h.button(true)
	await h.ticks(4)
	h.button(false)
	await h.ticks(4)

## Forward for so many ticks; the jump key goes down at one of them.
func forward(n: int, jump_at := -1) -> void:
	h.key(KEY_W, true)
	for i in n:
		if i == jump_at:
			h.key(KEY_SPACE, true)
		if i == jump_at + 4:
			h.key(KEY_SPACE, false)
		await physics_frame
	h.key(KEY_W, false)
	h.key(KEY_SPACE, false)
	await h.ticks(20)

func told(kind: String, since: int) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == kind)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_layout = "regions"                       # DEVELOPMENT (#257)
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.luck_seed = 7
	root.add_child(main)
	await process_frame
	var draw := OS.get_environment("DRAW") != "0"
	main.view.visible = draw
	root.disable_3d = not draw
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT") if draw else "")
	h.big_bag()
	r = main.rules
	ok(await h.play(), "into the game by the title's own buttons")
	r = main.rules
	ok(r.keyed() and r.region() == "homestead" and r.fences.size() > 10, "a new game in the world of regions: Homestead, with its fences")
	var gate: Dictionary = r.plan.gate_place(r.plan.gates[0])
	var mid: Vector2 = gate["at"]
	var before: Vector2 = mid - (gate["through"] as Vector2) * 2.0
	var from: int = r.tick
	ok(await h.go(before, 0.5, 4800), "from the door to the first gate on foot, by the lanes: %.0f m in %.1f s" % [r.walked, (r.tick - from) / 60.0])
	h.note("at the gate", {"walk_s": (r.tick - from) / 60.0, "walked_m": r.walked})
	await look(mid)
	await h.shot("01_before_the_locked_gate")
	# no key
	var seq: int = r.news_count
	await tap()
	await h.ticks(6)
	await h.shot("02_a_press_without_a_key")
	ok(told("locked", seq).size() == 1 and r.gate_state(0) == r.LOCKED and r.corn == 0 and r.keys_held() == 0, "a click before it without a key: the gate says no, once, and stays shut")
	# against the gate and the fence beside it, with jumps
	await forward(90, 20)
	ok(r.region() == "homestead" and r.pos.x > mid.x + 0.35, "walking into the locked gate and jumping at it: still in Homestead, %.2f m before its line" % (r.pos.x - mid.x))
	# FIXTURE: the first key
	for id: String in ["f00", "f01"]:
		var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)
		for c in r.field.cells_of(k):
			r.field.hp[c] = 0
		r.field.cut[k] = int(r.field.clusters[k]["size"])
		r._done(k)
	main.view.resync()
	ok(r.keys_held() == 1, "(FIXTURE: two fields are cut by the script: one key)")
	await h.ticks(270)
	ok(await h.go(before, 0.5, 1200), "back before the gate")
	await look(mid)
	await h.shot("03_with_the_key_before_the_gate")
	# the button held from before does nothing; a click does
	seq = r.news_count
	await tap()
	ok(told("gate", seq).size() == 1 and r.gate_state(0) == r.OPEN and r.keys_held() == 0 and r.keys_spent() == 1, "a click before it with the key: the key is turned, one, and the gate is open")
	await h.ticks(8)
	await h.shot("04_the_leaves_swing")
	await h.ticks(30)
	await h.shot("05_open_and_the_fence_as_tall_as_before")
	await tap()
	ok(r.keys_spent() == 1 and told("gate", seq).size() == 1, "a second click turns nothing more")
	# through it
	seq = r.news_count
	h.key(KEY_W, true)
	for i in 400:
		if r.region() == "hills":
			break
		await physics_frame
	await h.ticks(18)
	await h.shot("06_through_the_gate_the_fence_goes_down")
	for i in 40:
		await physics_frame
	h.key(KEY_W, false)
	ok(r.region() == "hills" and r.gate_state(0) == r.CROSSED and told("crossed", seq).size() == 1, "walked through with W held: in the Hills, and the gate is passed")
	await h.ticks(60)
	await h.shot("07_in_the_hills")
	# over the fence, both ways, by Space
	var side := Vector2(mid.x - 3.0, mid.y + 20.0)            # 20 m south of the gate, in the Hills, before the fence
	ok(await h.go(side, 0.5, 2400), "along the fence in the Hills, 20 m from the gate")
	await look(Vector2(mid.x + 12.0, side.y), 1.6)
	await h.shot("08_before_the_low_fence")
	await forward(70)
	ok(r.region() == "hills" and r.pos.x < mid.x - 0.35, "walking into the low fence without a jump: it holds (%.2f m before its line)" % (mid.x - r.pos.x))
	ok(await h.go(side, 0.5, 600), "(back three metres)")
	await look(Vector2(mid.x + 12.0, side.y), 1.6)
	h.key(KEY_W, true)
	for i in 400:
		if mid.x - r.pos.x < 1.0:
			break
		await physics_frame
	h.key(KEY_SPACE, true)
	await h.ticks(8)
	await h.shot("09_over_the_fence_in_the_air")
	h.key(KEY_SPACE, false)
	await h.ticks(60)
	h.key(KEY_W, false)
	ok(r.region() == "homestead", "running at it and pressing Space a metre before it: over, into Homestead")
	await h.shot("10_landed_in_homestead")
	await look(Vector2(mid.x - 12.0, r.pos.z), 1.6)
	h.key(KEY_W, true)
	for i in 400:
		if r.pos.x - mid.x < 1.0:
			break
		await physics_frame
	h.key(KEY_SPACE, true)
	await h.ticks(8)
	h.key(KEY_SPACE, false)
	await h.ticks(60)
	h.key(KEY_W, false)
	ok(r.region() == "hills", "and the same back: over, into the Hills")
	# through the gate home, and the fence to the Coast, which has no gate
	ok(await h.go(Vector2(20.0, -61.6), 0.6, 4800), "back through the gate and along to the fence between Homestead and the Coast")
	var jumped := 0
	for i in 3:
		await look(Vector2(r.pos.x, -80.0), 1.6)
		await forward(50, 6 + i * 6)
		jumped += 1 if r.region() != "homestead" else 0
		await h.go(Vector2(20.0, -61.0), 0.6, 600)
	ok(jumped == 0 and r.region() == "homestead", "three runs with a jump at that fence: none over")
	await look(Vector2(r.pos.x, -80.0), 1.6)
	await h.shot("11_the_tall_fence_to_the_coast")
	h.note("the end", {"ledger": r.ledger, "tick": r.tick})
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
