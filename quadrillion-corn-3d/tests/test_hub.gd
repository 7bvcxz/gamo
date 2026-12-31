extends "res://tests/test_controls.gd"
## Step 04 in the real scene: the machine while the game stands, the upgrade button, and that all sounds together never clip.

const Feel := preload("res://src/view/feel.gd")
func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	await carried()
	await standing()
	await button()
	await sounds()
	main.queue_free()
	await create_timer(0.4).timeout               # the audio thread lets go of what it played in its next mix
	print("%s hub (%d checks)" % ["PASS" if failures == 0 and checks >= 24 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 24 else 99)

## All that is written and drawn in the lower-left row: the texts of its numbers, or what is wrong with it.
func two() -> Array:
	var texts: Array = []
	var pictures := 0
	var rest: Array = main.hud.bags.get_children()
	while not rest.is_empty():
		var c: Control = rest.pop_front()
		if not c.is_visible_in_tree():
			return ["%s is there and not seen" % c]
		if c is Label:
			texts.append((c as Label).text)
		elif c is TextureRect:
			pictures += 1
		elif not c is BoxContainer or c.get_child_count() == 0:
			return ["%s is a third thing" % c]
		rest.append_array(c.get_children())
	return texts if pictures == 2 else ["%d pictures" % pictures]

## The lower-left has two numbers, the corn and the popcorn that are carried, whatever the bag, the hands and the machine are at (the owner, 2026-12-31).
func carried() -> void:
	var r: RefCounted = main.rules
	ok(two() == ["0", "0"], "a new game: two pictures and two numbers, 0 and 0: %s" % [two()])
	var plate: float = main.hud.bags.size.x
	r.corn = r.carry()
	await ticks(2)
	ok(two() == ["10", "0"] and main.hud.corn_text.get_theme_color("font_color") != Color.WHITE and main.hud.popcorn_text.get_theme_color("font_color") == Color.WHITE, "a full bag is ten and orange, without how many it holds: %s" % [two()])
	r.corn = 937
	r.popcorn = 57
	await ticks(2)
	ok(two() == ["937", "57"] and main.hud.popcorn_text.get_theme_color("font_color") != Color.WHITE, "more than they are for, from an older farm: %s" % [two()])
	var half := ""
	for row: Array in [[40, 2], [8, 2], [4999, 500], [0, 0], [40, 2], [1, 57]]:      # (as after the first page)
		r.corn = row[0]
		r.popcorn = row[1]
		main.hud.visible = false                                     # behind the first page, where a farm is read
		await ticks(3)
		main.hud.visible = true
		await ticks(4)
		for l: Label in [main.hud.corn_text, main.hud.popcorn_text]:
			if not main.hud.plate_of_bags.encloses(l.get_global_rect()):
				half = "%s: plate %s, number %s" % [row, main.hud.plate_of_bags, l.get_global_rect()]
	ok(half == "", "the dark plate is behind both numbers, whatever they were before %s" % half)
	r.corn = 7
	r.popcorn = 0
	r.hopper = 4000
	r.tray = 1234
	await ticks(30)
	ok(r.popping_until != 0 and two() == ["7", "0"], "thousands in the machine, and it pops: still what is carried and no more: %s" % [two()])
	ok(main.hud.plate_of_bags.size.x < plate + 60.0, "and the row is no wider than its two numbers")
	r.corn = 0
	r.hopper = 0
	r.tray = 0
	r.popping = 0
	r.popping_until = 0
	await ticks(2)
	# a corn for which there is no place shakes the row, and not at every corn
	r.corn = r.carry()
	to_corn()
	await ticks(2)
	var shook := 0
	var had: int = r.harvested
	var last := -1
	for id: int in r.field.cells_of(r.pen_field()).slice(0, 90):      # FIXTURE: the first field's plants, one after another as fast as a vacuum has them
		r.field.hp[id] = 1
		r._blow(id, {"plant": id, "first": id, "of": 1, "by": "hand", "yaw": 0.0})
		await ticks(2)
		if main.hud._spilt_at != last:
			last = main.hud._spilt_at
			shook += 1
	ok(r.harvested == had + 90 and r.corn == r.carry() and shook >= 2 and shook <= 5, "ninety corn in three seconds that find no place shake it %d times" % shook)
	r.corn = 0
	await ticks(60)

func at(id: String) -> void:
	var r: RefCounted = main.rules
	r.pos = Vector3(r.data[id]["x"], 0.0, r.data[id]["z"] + r.data[id]["half_z"] + 0.6)
	r.going = Vector2.ZERO

func standing() -> void:
	var r: RefCounted = main.rules
	at("machine")
	r.corn = 20
	await ticks(60)
	var left: int = r.popping_until - r.tick
	main.set_paused(true)
	await ticks(200)
	ok(r.popping_until - r.tick == left and r.made == 0, "two hundred ticks of pause are none for the machine")
	main.set_paused(false)
	while r.popcorn == 0 and r.tick < 2000:
		await physics_frame
	ok(r.popping_until - r.tick == 180 and r.popcorn == 1, "then the batch ends and the next begins")
	await ticks(50)                                # (it is seen to come down and into the hand: #281)
	ok(r.popping_until != 0 and two() == ["%d" % r.corn, "1"], "while it pops, the lower-left says what is carried and nothing of the machine: %s" % [two()])
	at("stall")
	await ticks(2)
	ok(r.cents == 1000 and main.hud.gain.visible and main.hud.gain.text == "+$10", "a sale is shown beside the money: %s" % main.hud.gain.text)
	await ticks(100)
	ok(main.hud.cash.text == "$10" and not main.hud.gain.visible, "and then the money is what it is: %s" % main.hud.cash.text)

func button() -> void:
	var r: RefCounted = main.rules
	to_corn()
	var up: Control = main.hud.upgrade
	ok(up.get_global_rect().position.y >= main.hud.cash.get_global_rect().end.y - 14.0 and up.get_global_rect().end.x <= root.get_visible_rect().size.x, "the upgrade button is under the money, on the screen")
	var before := blows()
	var yaw: float = r.yaw
	var there := up.get_global_rect().get_center()
	var heard := [0]
	(up as Button).pressed.connect(func() -> void: heard[0] += 1)
	(up as Button).button_down.connect(func() -> void: heard[0] += 1)
	finger(0, there, true)
	await ticks(3)
	ok(main.page == "", "a finger that lands on it opens nothing yet")
	finger(0, there, false)
	await ticks(3)
	ok(main.page == "upgrades" and main.tree.visible and not main.sheet.visible and not main.paused, "when it leaves the tree is open and the world goes on")
	ok(heard[0] == 0, "it was opened once: the mouse the engine makes of a finger is not heard as well")
	ok(blows() == before and r.yaw == yaw, "the finger struck nothing and turned nothing")
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	await ticks(3)
	ok(main.page == "" and not main.tree.visible, "its key closes it")
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	await ticks(3)
	ok(main.tree.visible, "and opens it")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	ok(not main.paused and not main.tree.visible and not main.sheet.visible, "Escape closes it too, and leaves no pause screen")
	finger(0, there, true)
	await ticks(1)
	drag(0, there + Vector2(-300, 200), Vector2(-300, 200))
	await ticks(1)
	finger(0, there + Vector2(-300, 200), false)
	await ticks(3)
	ok(main.page == "", "a finger that slides off it changes its mind")

func sounds() -> void:
	var s: Node = main.sound
	var heard: Dictionary = Feel.table()["events"].duplicate()
	for k: String in heard.keys():
		if not heard[k].has("sounds"):
			heard.erase(k)
	s.played.clear()
	var worst := 0.0
	for i in 240:                                 # far more at once than any play: four of everything on every second tick
		if i % 2 == 0:
			for k: String in heard:
				for n in 4:
					s._play_event(heard[k], n, 1.0)
		worst = maxf(worst, s.peak())
		await physics_frame
	ok(worst > 0.5 and worst <= s.most + 0.0001, "everything at once reaches %.3f of full scale and never more than %.2f" % [worst, s.most])
	s.gain = 0.0
	var was: Dictionary = s.played.duplicate()
	s.play("sale", 0.5)
	ok(s.played == was, "turned off, nothing is played")
	s.gain = 1.0
	await ticks(90)
	s.played.clear()
	var r: RefCounted = main.rules
	at("machine")
	r.corn = 10
	await ticks(200)
	at("stall")
	await ticks(90)                               # (what is heard of it is heard as it is seen to come: #281)
	ok(["feed_1", "done", "coin", "sale"].all(func(id: String) -> bool: return s.played.has(id)) and ["pop_1", "pop_2", "pop_3", "pop_4"].any(func(id: String) -> bool: return s.played.has(id)), "a batch and its sale are heard: %s" % [s.played])
