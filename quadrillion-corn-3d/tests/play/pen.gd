extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 32 (#265): a new farm from the title to the fall of its first enclosure, played with keys and the mouse: ten corn, the first popcorn, the first
## sale, the hand for $5, the whole first field, the key, the gate; then out into the farm, to the title and back. Nothing is given and nothing is
## set by this script. Rendered: tests/play.sh pen        PLAY_ARGS="--fixed-fps 60" and DRAW=0: the same as fast as the machine goes, HANDS=slow: a slower player
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0
var draw := true
var at := {}

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func mark(what: String) -> void:
	at[what] = snappedf(r.tick / 60.0, 0.1)
	h.note(what, {"cut": r.field.cut[r.pen_field()], "cents": r.cents})

func think() -> void:
	await h.ticks(45 if OS.get_environment("HANDS") == "slow" else 12)

func shot(id: String) -> void:
	if draw:
		await h.shot(id)

func spot(id: String) -> Vector2:
	return Vector2(float(r.data[id]["x"]), float(r.data[id]["z"]))

## What is in the bag is popped and sold.
func sell() -> void:
	await think()
	ok(await h.go(spot("machine"), 2.3), "to the machine")
	var from: int = r.tick
	while (r.popping_until != 0 or r.tray > 0 or r.hopper >= r.value("machine.corn")) and r.tick < from + 1200:
		await physics_frame
	await think()
	ok(await h.go(spot("stall"), 2.5), "to the stall")
	await h.ticks(3)

func run() -> void:
	draw = OS.get_environment("DRAW") != "0"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.view.visible = draw
	root.disable_3d = not draw
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	if OS.get_environment("HANDS") == "slow":
		h.turn_speed = deg_to_rad(110.0)
	r = main.rules
	await h.ticks(20)
	await shot("00_title")
	ok(main.titled and await h.play(), "from the title, by its buttons")
	ok(r.penned() and r.corn == 0 and r.cents == 0 and r.tools.is_empty(), "a new farm, in its enclosure, with nothing")
	await h.ticks(30)
	await shot("01_begin")
	ok(await h.cut_until(10), "ten corn by hand")
	mark("ten_corn")
	await sell()
	ok(r.cents == 1000 and r.sold == 1, "ten corn were one popcorn, and that was $10")
	mark("first_sale")
	await shot("02_sold")
	await think()
	ok(await h.buy("hand") and r.level("hand") == 1 and r.cents == 500, "the hand for $5")
	ok(await h.buy("bag") and r.carry() == 25 and r.cents == 0, "and the bag for the other $5: it holds 25 (#266)")
	await h.close_page()
	mark("first_upgrade")
	var k: int = r.pen_field()
	var shown := false
	var trips := 0
	while not r.cleared(k) and r.tick < 20 * 3600:      # the rest of the field, with the button held, as anybody would
		if r.room() == 0 and OS.get_environment("OVER") != "1":      # full: to the machine and back. Nobody has to wait there, or sell. OVER=1: who cuts on, and leaves the rest where it falls (#279)
			if trips == 0:
				await h.ticks(20)
				await shot("02b_the_bag_is_full")
			trips += 1
			await think()
			if not await h.go(spot("machine"), 2.3) or r.room() == 0:
				break
			await think()
			if not await h.go(r.field.centre(h.nearest_plant(r.place())), 2.0, 2400, true):
				break
		if not await h.cut_more(1):
			break
		if not shown and r.field.cut[k] >= 60:
			shown = true
			await shot("03_the_field_grows_thin")
	h.let_go()
	ok(r.cleared(k) and r.pen_key() and r.penned(), "all 100 are cut, and the key is there (%d times to the machine with a full bag)" % trips)
	mark("field_done")
	await h.ticks(70)
	await shot("04_the_key")
	await h.ticks(110)
	ok(main.hud.keys.held_box.size.x > 0.0, "it is on the glass")
	var gate: Vector2 = r.pen["gate"]["at"]
	ok(await h.go(gate + Vector2(0, 1.5), 0.6), "to the gate")
	await h.face(gate, 1.1)
	await h.ticks(4)
	ok(r.pen_faced() and main.hud.turn.visible, "it is faced, and the glass shows the key and a press")
	var hole: Vector2 = main.view.camera.unproject_position(Vector3(gate.x, 1.2, gate.y)) * main.hud.size / Vector2(root.size)
	ok(not main.hud.turn.get_rect().grow(20.0).has_point(hole), "and what it shows is not over the keyhole (%s, %s)" % [main.hud.turn.get_rect(), hole])
	mark("at_the_gate")
	await shot("05_before_the_gate")
	h.button(true)
	await h.ticks(3)
	h.button(false)
	ok(not r.penned() and r.shut_in(), "one press turns the key")
	mark("turned")
	var turned: int = r.pen_at
	for age: int in [30, 62, 76, 100, 130]:
		while r.tick - turned < age:
			await physics_frame
		await shot("06_fall_%03d" % age)
	while r.shut_in():
		await physics_frame
	mark("down")
	ok(at["down"] - at["turned"] < 3.0, "the fence is down %.1f s after the press" % (at["down"] - at["turned"]))
	h.key(KEY_W, true)
	await h.ticks(90)
	h.key(KEY_W, false)
	ok(not r.in_pen(r.place()), "and one walks out over it, to %s" % r.place())
	await shot("07_outside")
	await h.ticks(150)
	await shot("08_the_key_of_the_regions")
	ok(r.keys_held() == 1 and r.ledger["opened"] == [], "the regions' own first key is in the pocket, unspent")
	# to the title and back: it stays down
	main.to_title()
	await h.ticks(20)
	ok(await h.play(), "to the title, and on with the same farm")
	r = main.rules
	ok(not r.shut_in() and not r.pen_key() and r.keys_held() == 1 and r.level("hand") == 1 and r.carry() == 25, "the enclosure is gone for good, and everything else is as it was")
	ok(await h.go(Vector2(0, 7.0), 0.6), "and the house can be walked into")
	await shot("09_in_the_house")
	h.write(OS.get_environment("PLAY_OUT") + "/pen%s.json" % ("_slow" if OS.get_environment("HANDS") == "slow" else ""), {"kind": "scripted hands, a new farm from the title, nothing given", "seconds_of_the_game": at, "walked_m": snappedf(r.walked, 1.0), "failures": failures})
	print("PLAY %s" % JSON.stringify(at))
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
