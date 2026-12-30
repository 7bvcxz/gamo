extends "res://tests/test_controls.gd"
## Step 05: the tree of upgrades. First its rules (the money, what is hidden, what each one does to the game), then its page in the real scene.

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	money_rules()
	whole_tree()
	effects()
	await page()
	await fits()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s upgrades (%d checks)" % ["PASS" if failures == 0 and checks >= 53 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 53 else 99)

func fresh() -> RefCounted:
	var r: RefCounted = load("res://src/rules.gd").new()
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 1)
	return r

func shown(r: RefCounted) -> Array:
	return r.data["upgrades"].map(func(u: Dictionary) -> String: return u["id"]).filter(r.shown)

func step(r: RefCounted, more := {}, times := 1) -> void:
	var want: Dictionary = r.NOTHING.duplicate()
	want.merge(more, true)
	for i in times:
		r.step(want)

func money_rules() -> void:
	var r := fresh()
	ok(shown(r) == ["hand", "bag"] and r.price("hand") == 500 and r.price("bag") == 500, "a new game has two upgrades, $5 each: the hand and the bag (#266)")
	r.cents = 499
	step(r, {"buy": "hand"})
	ok(r.cents == 499 and r.level("hand") == 0, "$4.99 do not buy it")
	r.cents = 500
	step(r, {"buy": "hand"}, 50)
	ok(r.cents == 0 and r.level("hand") == 1 and r.value("hand.damage") == 50, "exactly $5 do, once, whatever is pressed fifty ticks long")
	r.cents = 1000000
	step(r, {"buy": "hand"}, 5)
	ok(r.cents == 1000000 and r.level("hand") == 1, "and it is not sold a second time")
	r = fresh()
	r.cents = 1000000
	for id: String in ["quick", "wide", "grip", "yield", "nothing", ""]:
		step(r, {"buy": id})
	ok(r.cents == 1000000 and r.owned.is_empty(), "what is not shown is not for sale, not even for one who knows its name")
	step(r, {"buy": "hand"})
	ok(shown(r) == ["hand", "bag", "quick", "wide", "kettle", "purse"], "the hand opens four: %s" % [shown(r)])
	step(r, {"buy": "quick"})
	ok(shown(r).size() == 7 and r.shown("feet") and not r.shown("grip"), "the next one opens one more, and not what wants two of it")
	step(r, {"buy": "quick"})
	ok(r.shown("grip"), "and the second of it opens that as well")
	var again := fresh()
	again.from_save(r.to_save())
	ok(again.owned == r.owned and again.extra == r.extra and again.value("player.harvest_pct") == 130, "a save brings them back with what they do")
	var odd: Dictionary = r.to_save()
	odd["owned"] = {"hand": 99, "quick": -3, "gone": 2, "kettle": "x"}
	again = fresh()
	again.from_save(odd)
	ok(again.owned == {"hand": 1, "quick": 0} and again.value("hand.damage") == 50, "a save with nonsense in it gives no more than there is: %s" % [again.owned])

## Everything there is can be reached and paid, and every single step changes a number of the game.
func whole_tree() -> void:
	var r := fresh()
	var ids := {}
	var places := {}
	for u: Dictionary in r.data["upgrades"]:
		ids[u["id"]] = true
		places[str(u["at"])] = true
		ok(u["adds"].values().all(func(a: Array) -> bool: return a.size() == u["cents"].size() and not a.has(0.0)) and ids.has_all(u["needs"].keys()), "%s: a gain for each price, and it needs what stands before it" % u["id"])
	ok(ids.size() == r.data["upgrades"].size() and places.size() == ids.size(), "each has a name and a place of its own")
	var spent := 0
	var bought := 0
	var dead := 0
	while bought < 200:
		var next: Array = r.data["upgrades"].filter(func(u: Dictionary) -> bool: return r.shown(u["id"]) and r.price(u["id"]) >= 0)
		if next.is_empty():
			break
		var u: Dictionary = next[0]
		var before: Array = u["adds"].keys().map(func(k: String) -> int: return r.value(k))
		var cost: int = r.price(u["id"])
		r.cents = cost
		step(r, {"buy": u["id"]})
		dead += 1 if r.cents != 0 or u["adds"].keys().map(func(k: String) -> int: return r.value(k)) == before else 0
		spent += cost
		bought += 1
	ok(dead == 0 and r.data["upgrades"].all(func(u: Dictionary) -> bool: return r.level(u["id"]) == u["cents"].size()), "all %d steps can be bought, none is for nothing; together %s" % [bought, main.hud.money(spent)])
	var font: Font = main.tree._font
	var foreign := {}
	r = fresh()
	for u: Dictionary in r.data["upgrades"]:
		for has in u["cents"].size() + 1:
			r.owned[u["id"]] = has
			r._add_up()
			for word: String in main.tree._what_of(r, u) + [main.hud.money(maxi(0, r.price(u["id"])))]:
				for c in word:
					if not font.has_char(c.unicode_at(0)):
						foreign[c] = true
	ok(foreign.is_empty(), "every sign on it is in the game's own font: a browser has no other %s" % [foreign.keys()])
	ok(r.value("player.harvest_pct") <= 200 and r.value("machine.ticks") >= 30, "and nothing becomes instant")

func own(r: RefCounted, some: Dictionary) -> RefCounted:
	r.owned = some
	r._add_up()
	return r

## Blows to fell one plant, and ticks between the first and the last of them.
func felling(r: RefCounted) -> Array:
	var f: RefCounted = r.field
	var id := -1
	for i in f.hp.size():
		if f.hp[i] > 0 and f.centre(i).distance_to(r.place()) < 12.0 and not f.standing(i + f.grid):
			id = i
			break
	r.pos = Vector3(f.centre(id).x, 0.0, f.centre(id).y + 1.0)
	r.yaw = 0.0
	r.pitch = -0.1
	r.going = Vector2.ZERO
	var from: int = r.tick
	var blows := 0
	for i in 400:
		var was: int = r.struck_at
		step(r, {"harvest": true})
		blows += 1 if r.struck_at != was else 0
		if f.hp[id] == 0:
			break
	return [blows, r.tick - from, r.harvested, id]

func batch(r: RefCounted, corn: int, long: int) -> Array:
	r.pos = Vector3(r.data["machine"]["x"], 0.0, r.data["machine"]["z"] + r.data["machine"]["half_z"] + 0.6)
	r.corn = corn
	step(r)
	step(r, {}, long)
	return [r.made, r.hopper]

func effects() -> void:
	var bare := felling(fresh())
	var hand := felling(own(fresh(), {"hand": 1}))
	ok(bare[0] == 3 and hand[0] == 2, "a plant falls in three blows, and in two after the first upgrade")
	var quick := felling(own(fresh(), {"hand": 1, "quick": 4}))
	ok(quick[0] == 2 and quick[1] < hand[1], "a quick hand takes %d ticks for them, not %d" % [quick[1], hand[1]])
	ok(felling(own(fresh(), {"hand": 1, "grip": 1}))[0] == 1, "the last hand fells it in one")
	ok(hand[2] == 1 and felling(own(fresh(), {"hand": 1, "wide": 1}))[2] == 2 and felling(own(fresh(), {"hand": 1, "wide": 2}))[2] == 3, "a wide hand takes the plants beside it: one, two, three at once")
	ok(batch(fresh(), 40, 180)[0] == 1 and batch(own(fresh(), {"kettle": 4}), 40, 180)[0] == 3, "a hot kettle makes three batches in the time of one")
	ok(batch(own(fresh(), {"yield": 5}), 10, 180) == [1, 0], "no upgrade makes more than one popcorn of ten corn")
	var long_arm := own(fresh(), {"yield": 5})
	var short_arm := fresh()
	long_arm.pos = Vector3(long_arm.data["machine"]["x"], 0.0, long_arm.data["machine"]["z"] + 6.0)
	short_arm.pos = long_arm.pos
	long_arm.corn = 10
	short_arm.corn = 10
	step(long_arm)
	step(short_arm)
	ok(long_arm.zone_of("machine") == 6.6 and long_arm.hopper + long_arm.popping * 10 == 10 and short_arm.corn == 10 and short_arm.zone_of("machine") == 2.6, "a longer reach loads the machine from six metres away, where bare hands do not")
	ok(batch(own(fresh(), {"pots": 2}), 60, 180) == [4, 0], "four pots pop four batches together and put the next two on")
	var r := own(fresh(), {"purse": 5})
	r.popcorn = 10
	r.pos = Vector3(r.data["stall"]["x"], 0.0, r.data["stall"]["z"] + r.data["stall"]["half_z"] + 0.6)
	step(r)
	ok(r.cents == 15000, "ten popcorn at $15")
	var ways: Array = [fresh(), own(fresh(), {"feet": 3})].map(func(w: RefCounted) -> float:
		var from: Vector2 = w.place()
		step(w, {"move": Vector2(1, 0)}, 60)
		return w.place().distance_to(from))
	ok(absf(ways[1] / ways[0] - 1.24) < 0.02, "faster feet: %.2f m a second, not %.2f" % [ways[1], ways[0]])

func click(at: Vector2) -> void:
	# the window's own pixels: a headless window is not as large as the canvas
	var there: Vector2 = root.get_final_transform() * at
	mouse(true, there)
	await ticks(1)
	mouse(false, there)
	await ticks(1)

func on_page() -> Array:
	return main.tree._nodes.keys().filter(func(id: String) -> bool: return main.tree._nodes[id].is_visible_in_tree())

func node_at(id: String) -> Vector2:
	return main.tree._nodes[id].get_global_rect().get_center()

func page() -> void:
	var r: RefCounted = main.rules
	to_corn()
	await ticks(2)
	r.cents = 10000
	r.hopper = 10
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	await ticks(2)
	ok(main.page == "upgrades" and on_page() == ["hand", "bag"] and not main.hud.visible, "the page opens with the hand and the bag, and nothing else")
	ok(((node_at("hand") + node_at("bag")) * 0.5).distance_to(root.get_visible_rect().size * 0.5) < 60.0, "the two of them in the middle of the screen")
	var place: Vector3 = r.pos
	var before := blows()
	key(KEY_W, true)
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	await click(Vector2(200, 600))
	await ticks(30)
	key(KEY_W, false)
	ok(r.pos == place and blows() == before, "keys and clicks on the page neither walk, jump nor strike")
	ok(r.popping_until > 0 or r.made > 0, "and the machine goes on working")
	r.owned = {}
	r._add_up()
	var costs := [r.price("hand"), int(r.upgrade("kettle")["cents"][0]), int(r.upgrade("quick")["cents"][0])]      # and 300 cents more: less than the purse
	r.cents = costs[0] + costs[1] + costs[2] + 300
	main.show_now()
	await ticks(2)
	await click(node_at("hand"))
	await ticks(2)
	ok(r.level("hand") == 1 and r.cents == costs[1] + costs[2] + 300, "one click buys once: %s are left" % main.hud.money(r.cents))
	await ticks(50)
	ok(on_page() == ["hand", "bag", "quick", "wide", "kettle", "purse"], "four branches have grown: %s" % [on_page()])
	finger(0, node_at("kettle"), true)
	await ticks(2)
	finger(0, node_at("kettle"), false)
	await ticks(3)
	ok(r.level("kettle") == 1 and r.cents == costs[2] + 300, "a finger buys once as well: %s" % main.hud.money(r.cents))
	await click(node_at("purse"))
	await ticks(2)
	ok(r.level("purse") == 0 and r.cents == costs[2] + 300 and r.price("purse") > r.cents, "what costs more than there is stays")
	(main.tree._nodes["hand"] as Button).grab_focus()
	key(KEY_LEFT, true)
	key(KEY_LEFT, false)
	await ticks(1)
	key(KEY_ENTER, true)
	key(KEY_ENTER, false)
	await ticks(3)
	ok(r.level("quick") == 1 and r.cents == 300, "the arrow keys and Enter buy too")
	await ticks(50)
	var there := on_page()
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(2)
	ok(main.page == "" and main.hud.visible and not main.paused, "Escape leads back to the corn")
	await ticks(2)
	ok(r.pos.distance_to(place) < 0.01 and blows() == before, "and nothing that was pressed on the page happens there")
	main._press("upgrades")
	await ticks(1)
	ok(on_page() == there and there.size() == 9 and there.all(func(id: String) -> bool: return main.tree._out(id) == 1.0), "opened again it is as it was, grown: %d" % there.size())
	main._go_on()

## Everything on the screen at once, on every kind of screen, large enough for a thumb, no node on another's words.
func fits() -> void:
	var r: RefCounted = main.rules
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = u["cents"].size() - 1 if u["cents"].size() > 1 else 1
	r._add_up()
	r.cents = 123456789
	for s: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(390, 844), Vector2i(1024, 768), Vector2i(800, 360)]:
		root.size = s
		await ticks(3)
		main._press("upgrades")
		main.show_now()
		await ticks(3)
		var glass := root.get_visible_rect()
		var boxes: Array = []
		for u: Dictionary in r.data["upgrades"]:
			var side: float = main.tree.NODE * main.tree._big
			var at: Vector2 = main.tree._place(u)
			boxes.append(Rect2(at - Vector2(side * 0.72, side * 0.62), Vector2(side * 1.44, side * 1.72)))
		var apart := true
		for i in boxes.size():
			for j in i:
				apart = apart and not boxes[i].intersects(boxes[j])
		var close: Rect2 = main.tree.get_child(1).get_global_rect()
		var pixels: float = main.tree.NODE * main.tree._big * s.y / glass.size.y
		ok(boxes.all(func(b: Rect2) -> bool: return glass.encloses(b) and not b.intersects(close)) and apart, "%s: all %d are on the glass, apart from each other and from the way out" % [s, boxes.size()])
		ok(pixels >= 40.0, "%s: each is %.0f pixels wide" % [s, pixels])
		main._go_on()
	root.size = Vector2i(1280, 720)
