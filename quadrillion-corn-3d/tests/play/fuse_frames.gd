extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 49 (#282): the popcorn gun and the spark at its fuse, from the eye that holds it. All of it FIXTURE (QA hands). In the sun, against the sun, before
## the corn, in the house under its lamp; ready, made ready, shooting, empty; walking; the same tick twice (it stands when the game stands).
## Rendered:   tests/play.sh fuse_frames        SIZE=844x390 or 390x844 for the shapes of a phone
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

func at(x: float, z: float, yaw: float, pitch := -0.04) -> void:
	main.rules.pos = Vector3(x, main.rules.ground(Vector2(x, z)), z)
	main.rules.yaw = yaw
	main.rules.pitch = pitch

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false                    # FIXTURE: straight into the game
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	main.set_qa(true)
	var r: RefCounted = main.rules
	r.guide = 99
	r.corn = 25
	r.hold("gun")
	for row: Array in [["1_with_the_sun", 6.0, 3.0, 2.4], ["2_against_the_sun", 6.0, 3.0, -0.75], ["3_before_corn", 2.0, -6.6, 0.0], ["4_in_the_house", 0.0, 12.0, PI]]:
		at(row[1], row[2], row[3])
		await h.ticks(50)
		for i in 4:
			await still("%s_%d" % [row[0], i])
			await h.ticks(11)
	at(6.0, 3.0, 2.4)
	await h.ticks(30)
	var had: int = r.corn
	h.button(true)
	await h.ticks(18)
	await still("5_made_ready")
	await h.ticks(24)
	await still("6_first_shot")
	await h.ticks(50)
	h.button(false)
	await h.ticks(4)
	await still("7_after_some")
	var shot: int = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "shot").size()
	ok(shot > 4 and had - r.corn == shot, "%d shots, and %d corn less" % [shot, had - r.corn])
	r.corn = 0
	h.button(true)
	await h.ticks(5)
	h.button(false)
	await still("8_empty")
	var before: Image = null
	main.set_physics_process(false)                       # the tick stands: so does the spark
	for i in 2:
		for n in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		var now := root.get_texture().get_image()
		if i == 1:
			ok(now.get_region(Rect2i(now.get_width() / 2, now.get_height() / 3, now.get_width() / 2, now.get_height() * 2 / 3)).compute_image_metrics(before, false)["max"] <= 2.0, "while the tick stands, nothing on the gun moves")
		before = now.get_region(Rect2i(now.get_width() / 2, now.get_height() / 3, now.get_width() / 2, now.get_height() * 2 / 3))
	main.set_physics_process(true)
	r.hold("hand")
	await h.ticks(30)
	ok(not main.view._fuse.is_visible_in_tree(), "with something else in the hand nothing glows")
	await still("9_another_tool")
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
