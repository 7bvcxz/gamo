extends "res://tests/kit.gd"
## Step 52 (#285) in the real scene: one block for the field one is in, nothing of what is given for good while one plays, and all of it on the page of
## upgrades. FIXTURES: fields are cut by the rules' own count without a tool, and the player is set down at them. That nothing is drawn at the top in the
## middle is seen in the pictures of tests/play/glass_frames.gd: nothing is drawn here.
const Words := preload("res://src/words.gd")
const Bonuses := preload("res://src/view/bonuses.gd")
var main: Node = null
var r: RefCounted = null

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func place_of(id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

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

func stand(id: String) -> void:
	var c: Dictionary = r.field.clusters[place_of(id)]
	r.pos = Vector3(float(c["x"]), 0.0, float(c["z"]))
	r.pos.y = r.ground(Vector2(r.pos.x, r.pos.z))
	r.going = Vector2.ZERO
	main.view.resync()
	await ticks(4)

func home() -> void:
	r.pos = Vector3(0.0, 0.0, 3.0)
	r.going = Vector2.ZERO
	main.view.resync()
	await ticks(4)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Words.lang = "en"
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	main.luck_seed = 3
	root.add_child(main)
	await ticks(2)
	main.new_game(true)
	await ticks(4)
	r = main.rules
	r.guide = r.asks.size()
	await one_block()
	await for_good()
	await many()
	main.queue_free()
	await create_timer(0.3).timeout
	done("glass", ["one_block", "for_good", "many"])

## What is written in the block, and how large its plate is.
func block() -> Array:
	return [main.hud.field_text.text, main.hud.field_gives.text if main.hud.field_gives.visible else "", main.hud.field_box.size]

func one_block() -> void:
	await home()
	var out: Array = block()
	ok(r.zone == -1 and out[0] == "" and out[1] == "" and out[2].x < 80.0 and out[2].y < 50.0, "in the yard: the small house, and no words (%s)" % [out])
	await stand("f00")
	var swells := 0                                          # the moment one learns what it gives, the line grows: it stuck out of its plate (#285)
	var out_by := 0.0
	for i in 150:
		await ticks(1)
		await process_frame
		var line: Control = main.hud.field_gives
		if line.visible and line.scale.x > 1.01:
			swells += 1
			out_by = maxf(out_by, line.get_global_rect().end.x - main.hud.plate_of_field.end.x)
	ok(swells > 5 and out_by <= 0.0, "while the line swells (%d ticks) it stays on its plate: at most %.1f points over it" % [swells, out_by])
	var here: Array = block()
	var gift: Dictionary = r.shown_gift(r.zone)
	ok(here[0] == "0 / 100" and here[1] == "%s %s" % [Words.say(gift["stat"]), Bonuses.percent(gift["bp"])] and here[1].ends_with("%"), "in the first field: how much of it is cut, and under it what it gives (%s, %s)" % [here[0], here[1]])
	var box: Rect2 = main.hud.field_box.get_rect()
	ok(box.encloses(main.hud.bonuses.here_box) and here[2].y < 90.0 and here[2].x < 300.0, "both are one block, %d wide and %d high" % [here[2].x, here[2].y])
	ok(main.hud.field_box.find_children("*", "TextureRect", true, false).size() == 1, "with one picture in it, the field's own, and none of what it gives")
	cut("f00", 0.4)
	await ticks(3)
	ok(block()[0] == "40 / 100" and main.hud.field_gives.modulate == Color("c8f7a0"), "forty are cut: it says so, and what counts here alone is green")
	r.gives = r.gives.duplicate()
	r.found.erase("f01")
	await home()
	ok(block() == out, "back in the yard the block is as small as it was: no empty room is left of it")
	var k := place_of("f01")
	ok(not r.known(k) and Bonuses.here(r) == "", "and a field nobody was in is told of nowhere")
	cut("f00")
	await stand("f00")
	ok(block()[0] == "100 / 100" and main.hud.field_gives.modulate == Color("ffe680"), "the whole of it is cut: what it gave is gold")
	part("one_block")

func for_good() -> void:
	var sums: Control = main.tree.sums
	ok(r.lasting.size() == 1 and not sums.is_visible_in_tree(), "one field is done, and while one plays nothing says what is given for good")
	ok(not ("row_box" in main.hud.bonuses) and main.hud.bonuses.get_child_count() == 0 and main.hud.bonuses.mouse_filter == Control.MOUSE_FILTER_IGNORE, "nor is there a place kept for it, or anything that would take a press there")
	cut("f01")
	cut("f02", 0.5)
	await stand("f02")
	var local: String = r.shown_gift(r.zone)["stat"]
	ok(r.local(local) > 0, "in a field that stands, which gives its own only here")
	main._press("upgrades")
	await ticks(4)
	var told: Array = sums.told(r)
	var want: Array = r.lasting.keys().map(func(s: String) -> Array: return [Words.say(s), Bonuses.percent(r.lasting[s])])
	ok(sums.is_visible_in_tree() and told == want and r.lasting.values().reduce(func(a: int, b: int) -> int: return a + b) == r.buff(place_of("f00"))["bp"] + r.buff(place_of("f01"))["bp"], "the page of upgrades has every sum as the rules have it, and nothing of the field one stands in: %s" % [told])
	var written: Array = sums._rows.get_children().map(func(l: Control) -> Array: return [l.get_child(0).text, l.get_child(1).text])
	ok(written == want and sums.find_children("*", "Button", true, false).is_empty(), "that is what is written, and nothing on it can be pressed")
	var cents: int = r.cents
	var levels: Dictionary = r.owned.duplicate()
	var at: Vector2 = root.get_final_transform() * (sums.get_global_rect().get_center())
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		Input.parse_input_event(e)
		await ticks(2)
	ok(main.tree.visible and r.cents == cents and r.owned == levels, "a press on it does nothing at all")
	cut("f02")
	await ticks(3)
	ok(sums.told(r) != told and sums._told == sums.told(r), "a field that is done while the page is open is in it: %s" % [sums._told])
	var last: Array = sums._told
	main._go_on()
	main.save()
	main.new_game(false)
	r = main.rules
	await ticks(4)
	ok(not main.tree.sums.is_visible_in_tree(), "saved and read: still nothing of it while one plays")
	main._press("upgrades")
	await ticks(4)
	ok(main.tree.sums.told(r) == last, "and the page has the same sums, in the same order")
	main._go_on()
	main.new_game(true)
	r = main.rules
	r.guide = r.asks.size()
	await ticks(4)
	main._press("upgrades")
	await ticks(4)
	ok(main.tree.visible and not main.tree.sums.visible, "a new farm: no field is done, and the page has no such corner")
	main._go_on()
	part("for_good")

## More kinds than there are now: they are scrolled to, and the corner is no larger for it.
func many() -> void:
	var sums: Control = main.tree.sums
	r.lasting = {"harvest": 90, "price": 60, "walk": 30}
	main._press("upgrades")
	await ticks(5)
	var three: Vector2 = sums.size
	var rows: Control = sums._rows
	ok(rows.size.y <= sums._scroll.size.y + 0.5 and not sums._scroll.get_v_scroll_bar().visible, "three kinds are seen without scrolling (%s)" % three)
	r.lasting = {"harvest": 90, "price": 60, "walk": 30, "up_bag": 40, "up_feet": 1225, "up_purse": 5, "up_sack": 70, "up_magnet": 10, "up_yield": 1}      # FIXTURE: words the game has, for kinds it has not
	await ticks(5)
	ok(rows.get_child_count() == 9 and sums.size.y < 260.0 and rows.size.y > sums._scroll.size.y + 60.0, "nine kinds: %d high, and the rest is scrolled to" % sums.size.y)
	sums._scroll.scroll_vertical = 10000
	await ticks(3)
	ok(sums._scroll.get_global_rect().grow(1.0).encloses((rows.get_child(8) as Control).get_global_rect()), "the last of them can be read")
	main._go_on()
	part("many")
