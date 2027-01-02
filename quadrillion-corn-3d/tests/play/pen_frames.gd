extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 32 (#265): the enclosure a new farm begins in, from every side and all through its fall. Rendered: tests/play.sh pen_frames
## FIXTURE: the player is put where the picture is taken from and the first field is cut by the rule itself; tests/play/pen.gd plays it.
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

func put(x: float, z: float, yaw: float, pitch := 0.0) -> void:
	r.pos = Vector3(x, 0.0, z)
	r.going = Vector2.ZERO
	r.yaw = yaw
	r.pitch = pitch
	main.view.resync()

func seen(id: String, x: float, z: float, yaw: float, pitch := 0.0, wait := 3) -> void:
	put(x, z, yaw, pitch)
	await h.ticks(wait)
	await h.shot(id)
	print("PLAY %s: %d draw calls, %d triangles" % [id, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	r = main.rules
	await h.ticks(20)
	await h.shot("00_title")
	ok(await h.play(), "in by the title")
	ok(r.penned() and main.view.pen != null and not main.hud.map_button.visible, "a new farm stands in its enclosure")
	const W := PI * 0.5
	await seen("01_spawn", 0.4, 2.0, 0.0, 0.0, 30)
	await seen("02_west_and_the_machine", 0.4, 2.0, 0.95)
	await seen("03_east_and_the_stall", 0.4, 2.0, -0.95)
	await seen("04_the_house_behind_the_fence", 0.4, 0.8, PI, 0.15)
	await seen("05_along_the_south", -8.4, 2.0, -W, 0.0)
	await seen("06_close_to_a_panel", 5.4, 1.2, PI, -0.05)
	await seen("07_the_gate_from_beside_the_field", 4.6, -8.6, W, 0.0)
	var k: int = r.pen_field()
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in cells.size() - 1:
		while r.field.standing(cells[i]):
			r._blow(cells[i], {"plant": cells[i], "first": cells[i], "of": 1, "by": "hand", "yaw": 0.0})
	await seen("08_the_gate_without_the_key", -0.6, -7.0 + 0.2, 0.0, -0.05, 40)
	var last: int = cells[cells.size() - 1]
	var at: Vector2 = r.field.centre(last)
	put(at.x, at.y + 0.9, 0.0, -0.1)
	h.button(true)
	for i in 400:
		if not r.field.standing(last):
			break
		await physics_frame
	h.button(false)
	ok(r.pen_key(), "the last plant fell to the hand, and the key is there")
	put(at.x, at.y + 2.6, 0.0, -0.25)
	await h.ticks(60)
	await h.shot("09_the_key_out_of_the_ground")
	await h.ticks(110)
	await h.shot("10_the_key_is_in_the_pocket")
	await seen("11_the_gate_across_the_cut_field", 0.4, 0.6, 0.0, -0.02)
	await seen("12_before_the_gate_with_the_key", 0.1, -7.6, 0.05, -0.08, 20)
	h.button(true)
	await h.ticks(3)
	h.button(false)
	ok(not r.penned() and r.shut_in(), "a press turned it")
	var turned: int = r.pen_at
	for age: int in [12, 34, 58, 70, 84, 110, 140, 160, 230, 330]:
		if age == 84:
			put(0.1, -3.2, 0.3, 0.0)
		if age == 140:
			put(0.1, -3.2, PI - 0.5, 0.0)
		while r.tick - turned < age:
			await physics_frame
		await h.shot("13_fall_%03d" % age)
	ok(not r.shut_in() and main.hud.map_button.visible, "it is down, and the map is there")
	await seen("14_from_the_spawn_after", 0.4, 2.0, 0.0, 0.0)
	await seen("15_the_house_after", 0.4, -1.0, PI, 0.05)
	await seen("16_the_yard_from_outside_after", 11.0, -9.0, 2.4, -0.1)
	main.to_title()
	await h.ticks(20)
	await h.shot("17_title_after")
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
