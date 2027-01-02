extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 47 (#280): the hands' three popcorn, on the glass: some, full, what waits in the machine, the sale; the two new nodes; and an arm of eight metres.
##   tests/play.sh popcorn_frames        SIZE=844x390 for a phone's shape
## FIXTURE: what is in the machine, the money and the upgrades are set here. How it goes from nothing is tests/play/session.gd.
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

func stand(id: String, off: Vector2) -> void:
	var b: Dictionary = r.data[id]
	var at := Vector2(float(b["x"]), float(b["z"])) + off
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.yaw = atan2(off.x, off.y)
	r.pitch = -0.12
	r.going = Vector2.ZERO

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	r = main.rules
	r.guide = r.asks.size()
	if root.size.y < 500:                                   # a phone's glass: a finger touches it once, and the thumbs' layout is there
		for down in [true, false]:
			var e := InputEventScreenTouch.new()
			e.position = Vector2(root.size) * Vector2(0.45, 0.3)
			e.pressed = down
			Input.parse_input_event(e)
			await h.ticks(3)
	await h.ticks(20)
	r.tools = {"rake": true, "rocket": true}
	r.owned = {"hand": 1, "bag": 1, "quick": 1}
	r._add_up()
	r.made = 10
	r.tray = 10
	r.corn = 7
	stand("machine", Vector2(0.4, 3.4))
	await h.ticks(8)
	await h.shot("10_before_the_machine")
	stand("machine", Vector2(0.4, 2.2))
	await h.ticks(6)
	await h.shot("11_three_go_into_the_hands")
	await h.ticks(60)
	ok(r.popcorn == 3 and r.tray == 7, "three are taken, seven wait in the machine")
	await h.shot("12_full_and_seven_wait")
	stand("stall", Vector2(0.3, 2.3))
	await h.ticks(12)
	await h.shot("13_sold")
	await h.ticks(60)
	ok(r.popcorn == 0 and r.cents == 3000, "three are sold for $%d" % (r.cents / 100))
	r.cents = 9000
	main._press("upgrades")
	main.tree.turn_to("common")
	await h.ticks(50)
	await h.shot("20_the_shared_page")
	for id: String in ["sack", "magnet"]:
		main.tree.pin(id)
		await h.ticks(20)
		await h.shot("21_card_%s" % id)
	main.tree.let_go()
	r.owned = {"hand": 1, "bag": 6, "quick": 2, "feet": 1, "kettle": 2, "pots": 1, "yield": 1, "purse": 1, "sack": 3, "magnet": 4}
	r._add_up()
	await h.ticks(40)
	await h.shot("22_the_page_later")
	main._go_on()
	await h.ticks(10)
	var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f03")
	var ids: PackedInt32Array = r.field.cells_of(k)
	for id in ids:
		if r.field.hp[id] > 0:
			r.field.hit(id, 100000)
			r.field.lay(id)
	main.view.resync() if main.view.has_method("resync") else null
	var c: Vector2 = r.field.centre(ids[ids.size() / 2])
	r.corn = r.carry()                                      # FIXTURE: a full bag for the first picture, so that all of it lies
	r.pos = Vector3(c.x, r.ground(c), c.y)
	r.pitch = -0.35
	await h.ticks(20)
	await h.shot("30_all_lies")
	r.corn = 0
	for i in 4:
		await h.ticks(26)
		await h.shot("31_eight_metres_%d" % i)
	ok(r.corn > 250, "%d are in the bag two seconds later" % r.corn)
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
