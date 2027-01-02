extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 52 (#285): what lies on the glass, moment by moment, the map, and what is given for good on the page of upgrades. Rendered: tests/play.sh glass_frames
## FIXTURE: the player is set down beside the fields, corn is cut by the rules without a tool, and keys and money are given. The page, the map and the way
## back are opened by the keys a player presses.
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

func tap(code: Key) -> void:
	h.key(code, true)
	await h.ticks(3)
	h.key(code, false)
	await h.ticks(4)

func place_of(id: String) -> int:
	for k in r.field.clusters.size():
		if r.field.clusters[k]["id"] == id:
			return k
	return -1

func cut(id: String, share := 1.0) -> void:
	var k := place_of(id)
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in int(cells.size() * share):
		if r.field.hp[cells[i]] != 0:
			r.field.hp[cells[i]] = 0
			r.field.cut[k] += 1
	if share >= 1.0:
		r._find(k, "done")
		r.cleared_at[id] = r.tick
		r._count_up()
		r._done(k)
	main.view.resync()

func stand(id: String, off := Vector2.ZERO) -> void:
	var c: Dictionary = r.field.clusters[place_of(id)]
	r.pos = Vector3(float(c["x"]) + off.x, 0.0, float(c["z"]) + off.y)
	r.going = Vector2.ZERO
	main.show_now()

## Whether nothing lies on the glass between the field's block and the keys: a plain board is put behind all of it, and looked at.
func clear_at_the_top() -> bool:
	var glass: Vector2 = main.hud.size
	var board := ColorRect.new()
	board.color = Color(1, 0, 1)
	board.position = Vector2(glass.x * 0.24, 0)
	board.size = Vector2(glass.x * 0.38, 84)
	main.hud.add_child(board)
	main.hud.move_child(board, 0)
	await h.ticks(4)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var one: float = image.get_width() / glass.x
	var other := 0
	for y in range(2, int(80 * one), 2):
		for x in range(int((board.position.x + 2) * one), int((board.position.x + board.size.x - 2) * one), 2):
			var c := image.get_pixel(x, y)
			other += 1 if c.g > 0.08 or c.r < 0.9 or c.b < 0.9 else 0
	board.queue_free()
	await h.ticks(2)
	print("  %d of the points looked at are not the board's" % other)
	return other == 0

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.luck_seed = 3                                # the same gifts, and so the same pictures, each time
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	r = main.rules
	r.guide = 9
	await h.ticks(30)
	await h.shot("01_in_the_yard")
	await tap(KEY_M)
	await h.shot("02_a_new_map")
	await tap(KEY_M)
	stand("f00")
	await h.ticks(12)
	await h.shot("03_a_field_is_found")
	await h.ticks(90)
	cut("f00", 0.4)
	await h.ticks(20)
	await h.shot("04_in_it")
	var before: Dictionary = r.lasting.duplicate()
	cut("f00")
	for t: int in [40, 100, 40, 12, 20]:
		await h.ticks(t)
		await h.shot("05_the_feast_%d" % (r.tick - int(r.cleared_at["f00"])))
	await h.ticks(200)
	await h.shot("06_after_it")
	ok(before.is_empty() and r.lasting.size() == 1, "what the first field gave counts for good")
	r.cents = 400000
	for id: String in ["f01", "f02", "f03", "f04"]:
		if place_of(id) >= 0:
			cut(id)
	for id: String in ["hand", "bag", "quick"]:
		r.buy(id)
	await h.ticks(700)
	stand("f01", Vector2(0, 2))
	await h.ticks(60)
	await h.shot("07_a_field_that_is_done")
	r.pos = Vector3(0, 0, 3)
	main.show_now()
	await h.ticks(30)
	await h.shot("08_in_the_yard_again")
	var whole: Array = range(r.field.clusters.size()).filter(func(k: int) -> bool: return r.field.cut[k] >= r.field.cells_of(k).size())      # what a field gives is another in each farm: how much is known, and not of how many kinds
	var given := 0
	for bp: int in r.lasting.values():
		given += bp
	ok(whole.size() >= 5 and given == whole.reduce(func(sum: int, k: int) -> int: return sum + int(r.buff(k)["bp"]), 0), "%d whole fields gave %s for good" % [whole.size(), r.lasting])
	ok(await clear_at_the_top(), "and nothing at all is drawn at the top in the middle")
	await tap(KEY_TAB)
	await h.ticks(60)
	await h.shot("09_the_upgrades")
	for tab: String in ["hand", "rake"]:
		main.tree.turn_to(tab)
		await h.ticks(70)
		await h.shot("10_the_upgrades_%s" % tab)
	await tap(KEY_TAB)
	r.open_gate("g1")
	cut("f05", 0.55)
	await h.ticks(30)
	await tap(KEY_M)
	await h.ticks(30)
	await h.shot("11_the_map_later")
	await tap(KEY_M)
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
