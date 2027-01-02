extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 03: what a blow looks like tick by tick, the pause screen, and (with SIZE of a phone) the thumbs' buttons while three fingers are down.
##   tests/play.sh feel          SIZE=1266x585 tests/play.sh feel          SIZE=585x1266 tests/play.sh feel
const Hands := preload("res://tests/play/hands.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null

func _initialize() -> void:
	run.call_deferred()

func finger(id: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = root.get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)

func drag(id: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	e.position = root.get_final_transform() * at
	e.relative = root.get_final_transform().basis_xform(by)
	Input.parse_input_event(e)

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	var r: RefCounted = main.rules
	if root.size.x == 1280:
		await blows(r)
	else:
		await thumbs(r)
	main.set_paused(true)
	await h.ticks(2)
	await h.shot("pause")
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)

func blows(r: RefCounted) -> void:
	h.key(KEY_W, true)
	h.button(true)
	while r.struck_at < 0 and r.tick < 1200:
		await physics_frame
	h.key(KEY_W, false)
	# the rules wait while a picture is taken: every one is of the tick it is named after
	var from: int = r.struck_at
	for at: int in [2, 6, 12, 50, 58, 60, 62, 120, 124, 130, 140, 150]:
		while r.tick - from < at:
			await physics_frame
		main.set_physics_process(false)
		await h.shot("blow_%03d" % at)
		main.set_physics_process(true)
	ok(r.harvested == 1, "the third blow fells the plant")
	await h.cut_until(6)
	h.button(false)
	h.key(KEY_S, true)
	await h.ticks(110)
	h.key(KEY_S, false)
	await h.shot("the_way_made")

func thumbs(r: RefCounted) -> void:
	var t: Control = main.touch
	var low := Vector2(190, t.size.y - 190)
	finger(0, low, true)
	for i in 6:
		drag(0, low + Vector2(0, -16 * (i + 1)), Vector2(0, -16))
		await physics_frame
	while r.aimed() < 0 and r.tick < 1200:
		await physics_frame
	var strike: Vector2 = t._hand.position + t._hand.size * 0.5
	finger(1, strike, true)
	while r.harvested < 2 and r.tick < 2400:
		await physics_frame
	ok(r.harvested == 2, "two thumbs walk and cut: %d" % r.harvested)
	await h.ticks(4)
	await h.shot("thumbs")
	finger(1, strike, false)
	finger(0, low, false)
	await h.ticks(5)
	ok(r.going == Vector2.ZERO or r.going.length() < 3.0, "and stop")
	await h.shot("thumbs_away")
