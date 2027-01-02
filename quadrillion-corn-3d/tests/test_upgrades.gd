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
	await turning()
	await fits()
	await full_pages()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s upgrades (%d checks)" % ["PASS" if failures == 0 and checks >= 90 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 90 else 99)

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
	var nameless: Array = []
	for u: Dictionary in r.data["upgrades"]:              # its card says its name: three of the second robot had none, and their cards were errors (#284)
		var said: Dictionary = preload("res://src/words.gd").WORDS.get("up_" + String(u["id"]), {})
		if String(said.get("en", "")) == "" or String(said.get("ko", "")) == "":
			nameless.append(u["id"])
	ok(nameless.is_empty(), "every one of the %d upgrades has a name, in English and in Korean%s" % [r.data["upgrades"].size(), "" if nameless.is_empty() else ": not %s" % [nameless]])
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
	ok(shown(r) == ["hand", "wide", "fist", "bag"], "the hand opens two of its own, and nothing on another page: %s" % [shown(r)])
	step(r, {"buy": "bag"})
	ok(shown(r) == ["hand", "wide", "fist", "bag", "quick", "kettle", "sack", "purse"], "the bag opens four: %s" % [shown(r)])
	step(r, {"buy": "quick"})
	ok(shown(r).size() == 10 and r.shown("feet") and r.shown("magnet") and not r.shown("yield"), "the next one opens two more, and not what wants another one")
	r.tools["rake"] = true
	ok(shown(r).size() == 11 and r.shown("grip"), "with a rake there is the rake's own too")
	r.tools.erase("rake")
	step(r, {"buy": "quick"})
	var again := fresh()
	again.from_save(r.to_save())
	ok(again.owned == r.owned and again.extra == r.extra and again.value("player.harvest_pct") == 130, "a save brings them back with what they do")
	var odd: Dictionary = r.to_save()
	odd["owned"] = {"hand": 99, "quick": -3, "gone": 2, "kettle": "x"}
	again = fresh()
	again.from_save(odd)
	ok(again.owned == {"hand": 1, "quick": 0} and not again.shown("quick") and again.value("hand.damage") == 50, "a save with nonsense in it gives no more than there is: %s" % [again.owned])

## Everything there is can be reached and paid, and every single step changes a number of the game.
func whole_tree() -> void:
	var r := fresh()
	r.tools = {}
	for t: Dictionary in r.data["tools"]:          # every tool there is (#297: there are more than four to pay for)
		if t["id"] != "hand":
			r.tools[t["id"]] = true
	r.robot = true
	r.porter = true
	var ids := {}
	var places := {}
	for u: Dictionary in r.data["upgrades"]:
		ids[u["id"]] = true
		places[str(u["tab"], u["at"])] = true
		ok(u["adds"].values().all(func(a: Array) -> bool: return a.size() == u["cents"].size() and not a.has(0.0)) and ids.has_all(u["needs"].keys()) and u["needs"].keys().all(func(n: String) -> bool: return r.upgrade(n)["tab"] == u["tab"]), "%s: a gain for each price, and it needs what stands before it on its own page" % u["id"])
	ok(ids.size() == r.data["upgrades"].size() and places.size() == ids.size(), "each has a name and a place of its own on its page")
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
	ok(felling(own(fresh(), {"hand": 1, "fist": 1}))[0] == 1 and felling(own(fresh(), {"hand": 1, "grip": 1, "nozzle": 1}))[0] == 2, "the last hand fells it in one; a strong rake or vacuum does nothing for a hand")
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

## A place of the page on which there is nothing.
func nowhere() -> Vector2:
	for p: Vector2 in [Vector2(60, 400), Vector2(60, 640), Vector2(200, 600), Vector2(60, 250), Vector2(1200, 640)]:
		if main.tree._others("").all(func(o: Rect2) -> bool: return not o.grow(12.0).has_point(p)) and not (card().visible and card().get_rect().grow(4.0).has_point(p)):
			return p
	return Vector2(4, 716)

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
	ok(main.page == "upgrades" and on_page() == ["hand"] and not main.hud.visible, "the page opens with the hand, and nothing else on it")
	ok(node_at("hand").distance_to(root.get_visible_rect().size * 0.5) < 60.0, "in the middle of the screen")
	ok(main.tree._tabs.keys() == ["common", "hand", "rake", "vacuum", "gun", "rocket"], "six tabs, and no word of a seventh: %s" % [main.tree._tabs.keys()])
	await tab("common")
	ok(on_page() == ["bag"], "the page of what all tools share has the bag")
	var place: Vector3 = r.pos
	var before := blows()
	key(KEY_W, true)
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	await click(nowhere())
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
	await looking(r)
	await click(node_at("hand"))
	await ticks(2)
	ok(r.level("hand") == 1 and r.cents == costs[1] + costs[2] + 300, "one click on the node buys once, and nothing asks again: %s are left" % main.hud.money(r.cents))
	await ticks(50)
	ok(on_page() == ["hand", "wide", "fist"], "two branches have grown: %s" % [on_page()])
	await click(node_at("hand"))
	await ticks(3)
	ok(r.cents == costs[1] + costs[2] + 300 and main.tree._shake("hand") == Vector2.ZERO, "all of the hand is bought: a click on it does nothing")
	r.owned["bag"] = 1                          # FIXTURE: what is bought there is bought in fast()
	r._add_up()
	await tab("common")
	await ticks(40)
	await tap("kettle")
	ok(r.level("kettle") == 1 and r.cents == costs[2] + 300, "a short tap of a finger buys once as well: %s" % main.hud.money(r.cents))
	ok(not card().visible, "and leaves no card")
	await ticks(20)
	await tap("purse")
	ok(r.level("purse") == 0 and r.cents == costs[2] + 300 and r.price("purse") > r.cents, "what costs more than there is stays")
	ok(card().visible and card().id == "purse" and card().short() and main.tree._shake("purse") != Vector2.ZERO, "the node shakes its head, and its card says what is missing")
	await tap("quick")
	ok(r.level("quick") == 1 and r.cents == 300 and not card().visible, "a tap on another one buys that, and the card is gone")
	r.owned.erase("quick")                      # FIXTURE: not bought yet, for fast() and keys()
	r._add_up()
	r.cents = costs[2] + 300
	await ticks(20)
	await gestures(r)
	await by_itself(r)
	await fast(r)
	await keys(r)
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

func card() -> Control:
	return main.tree.card

func tap(id: String) -> void:
	finger(0, node_at(id), true)
	await ticks(2)
	finger(0, node_at(id), false)
	await ticks(3)

func move(at: Vector2, held := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.relative = Vector2(3, 1)
	e.button_mask = held
	Input.parse_input_event(e)
	Input.flush_buffered_events()                            # now: a movement waits for the next drawn frame, and several ticks may pass before that
	await ticks(3)

## A mouse over a node shows its card, and that costs nothing. What a press has to be, to buy: tests before #278 had it choose, and a button buy.
func looking(r: RefCounted) -> void:
	var had: int = r.cents
	ok(not card().visible, "a page that was opened shows no card")
	r.owned["bag"] = 1                          # FIXTURE: more than one node on the page
	r._add_up()
	await tab("common")
	await ticks(50)
	await move(node_at("quick"))
	ok(card().visible and card().id == "quick" and card()._what == ["100%", "115%"] and r.price("quick") == 500 and card()._needs.size() == 1, "the mouse over a node shows its card: what it is now, what it will be, and what it needed")
	await move(node_at("bag"))
	ok(card().id == "bag" and card()._needs.is_empty(), "over another, the other's")
	r.owned = {"bag": 2, "quick": 2, "purse": 1, "sack": 1, "kettle": 1, "feet": 1}      # FIXTURE: a page with many
	r._add_up()
	await ticks(60)
	var hides := {}
	for id: String in ["bag", "quick", "purse", "sack", "kettle", "feet"]:
		await move(node_at(id))
		await ticks(40)
		var least := 0.0
		for o: Rect2 in main.tree._others(id):
			least += o.intersection(card().get_rect()).get_area()
		hides[id] = roundi(least)
	ok(hides.values().max() <= 5000, "a card lies beside the other nodes and their prices as far as there is room (it hid 8,932 square units of them until #278's review): %s" % [hides])
	r.owned = {"bag": 1}
	r._add_up()
	main.tree.begin(r)
	main.tree.open()
	await tab("common")
	await ticks(50)
	await move(nowhere())
	ok(not card().visible, "and beside them none")
	ok(card().get_children().is_empty() and card().mouse_filter == Control.MOUSE_FILTER_IGNORE, "a card has nothing on it that could be pressed")
	var at: Vector2 = node_at("quick")
	mouse(true, root.get_final_transform() * at)
	await ticks(2)
	await move(nowhere(), MOUSE_BUTTON_MASK_LEFT)
	mouse(false, root.get_final_transform() * nowhere())
	await ticks(3)
	ok(r.cents == had and r.level("quick") == 0, "a press that slides off the node has changed its mind")
	mouse(true, root.get_final_transform() * at)
	await ticks(2)
	await move(nowhere(), MOUSE_BUTTON_MASK_LEFT)
	await move(at, MOUSE_BUTTON_MASK_LEFT)
	mouse(false, root.get_final_transform() * at)
	await ticks(3)
	ok(r.cents == had and r.level("quick") == 0, "also when it comes back to it")
	r.owned = {}
	r._add_up()
	main.tree.begin(r)
	main.tree.open()
	await ticks(20)

## What a finger can do on a node: only a short tap spends. Each of these was tried with money for it.
func gestures(r: RefCounted) -> void:
	var had: int = r.cents
	r.cents = 1000000
	await ticks(20)
	var at: Vector2 = node_at("quick")
	var spent := func() -> bool: return r.cents != 1000000 or r.level("quick") > 0
	finger(0, at, true)
	await ticks(main.tree.HOLD - 4)
	ok(not card().visible, "a finger that has just come down shows nothing yet")
	await ticks(8)
	ok(card().visible and card().id == "quick" and card().mouse_filter == Control.MOUSE_FILTER_STOP, "one that stays shows the card")
	finger(0, at, false)
	await ticks(4)
	ok(not spent.call() and card().visible and main.tree._shake("quick") == Vector2.ZERO, "and buys nothing when it goes; the card stays")
	var under: Vector2 = card().get_global_rect().get_center()
	finger(0, under, true)
	await ticks(2)
	finger(0, under, false)
	await ticks(3)
	ok(not spent.call() and card().visible, "nothing is pressed through the card")
	finger(0, nowhere(), true)
	await ticks(2)
	finger(0, nowhere(), false)
	await ticks(3)
	ok(not card().visible and main.page == "upgrades", "a press beside everything takes it away, and the page stays")
	finger(0, at, true)
	await ticks(30)
	finger(0, at, false)
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(2)
	ok(not card().visible and main.page == "upgrades", "Escape, or Android's Back, takes the card away first")
	finger(0, at, true)
	await ticks(2)
	drag(0, at + Vector2(30, 0), Vector2(30, 0))
	await ticks(2)
	drag(0, at, Vector2(-30, 0))
	finger(0, at, false)
	await ticks(3)
	ok(not spent.call(), "a finger that wanders is no tap, not even back on the node")
	finger(0, at, true)
	await ticks(2)
	drag(0, at + Vector2(6, 4), Vector2(6, 4))
	finger(0, at + Vector2(6, 4), false)
	await ticks(3)
	ok(r.level("quick") == 1 and r.cents == 1000000 - 500, "one that trembles is")
	r.owned["quick"] = 0
	r._add_up()
	r.cents = 1000000
	await ticks(20)
	finger(0, at, true)
	await ticks(3)
	finger(0, at, false, true)
	await ticks(3)
	ok(not spent.call(), "a touch that the system takes back buys nothing")
	finger(0, at, true)
	main.tree.taken_back()                                  # as a browser's page says it, before the engine hands the touch on as let go
	finger(0, at, false)
	await ticks(20)
	ok(not spent.call(), "nor one of which only the browser says so")
	finger(0, at, true)
	finger(1, at + Vector2(40, 0), true)
	await ticks(3)
	finger(1, at + Vector2(40, 0), false)
	finger(0, at, false)
	await ticks(3)
	ok(not spent.call(), "nor do two fingers that pinch")
	finger(0, at, true)
	await ticks(2)
	key(KEY_1, true)
	key(KEY_1, false)
	await ticks(2)
	finger(0, at, false)
	await ticks(20)
	ok(not spent.call() and main.tree._tab == "hand", "nor one under which the page was turned")
	key(KEY_Q, true)
	key(KEY_Q, false)
	await ticks(4)
	finger(0, at, true)
	await ticks(2)
	finger(0, at, false)
	await ticks(3)
	ok(not spent.call() and main.tree._tab == "common", "nor one that lands in the moment in which a page has come")
	await ticks(20)
	finger(1, nowhere(), true)                       # a thumb that holds the phone
	await ticks(3)
	finger(0, at, true)
	await ticks(3)
	finger(0, at, false)
	await ticks(3)
	finger(1, nowhere(), false)
	ok(r.level("quick") == 1 and r.cents == 1000000 - 500, "but a tap beside a thumb that rests on the glass is one")
	r.owned.erase("quick")
	r._add_up()
	r.cents = had
	await ticks(20)

## A finger that bounces, and a second purchase that is meant.
func fast(r: RefCounted) -> void:
	var had: int = r.cents
	r.cents = 1000000
	await ticks(20)
	var at: Vector2 = node_at("bag")
	var was: int = r.level("bag")
	for i in 3:
		await click(at)
	ok(r.level("bag") == was + 1, "three clicks within a quarter of a second buy one step")
	await ticks(20)
	await click(at)
	await ticks(2)
	ok(r.level("bag") == was + 2, "the next one, when it is meant, the next")
	await ticks(20)
	mouse(true, root.get_final_transform() * at)
	await ticks(60)
	mouse(false, root.get_final_transform() * at)
	await ticks(3)
	ok(r.level("bag") == was + 3, "a mouse button that is held long buys one, when it is let go: a mouse has seen the card already")
	r.owned["bag"] = 1
	r._add_up()
	r.cents = had
	await ticks(20)

func strike(code: Key) -> void:
	key(code, true)
	key(code, false)
	await ticks(3)

## A button that is hidden or loses the focus is let go by the engine, and nobody has let anything go; a finger that comes back beside a pressed node does
## not begin that press anew; and what was held when the page went does not eat the next tap. Found by random hands (#278).
func by_itself(r: RefCounted) -> void:
	var beside := nowhere()
	var tab: Vector2 = main.tree._tabs["common"].get_global_rect().get_center()
	var had := [r.owned.duplicate(), r.cents, r.pen_at]
	r.pen_at = r.PEN_GONE                                    # FIXTURE: out of the first enclosure, where there is a map
	for c: Array in [
		["a mouse button held on it, and M opens the map", 0, func(at: Vector2) -> void:
			await click_down(at)
			await strike(KEY_M)
			ok(main.page == "map", "(the map is open)")
			mouse(false, root.get_final_transform() * beside)],
		["a finger on it, and M", 0, func(at: Vector2) -> void:
			finger(0, at, true)
			await ticks(3)
			await strike(KEY_M)
			finger(0, beside, false)],
		["a finger that lets go somewhere else, though nobody told of its way there", 0, func(at: Vector2) -> void:
			finger(0, at, true)
			await ticks(3)
			finger(0, beside, false)],
		["a tap of a second finger on it, while the thumb that rested beside goes", 1, func(at: Vector2) -> void:
			finger(0, beside, true)
			await ticks(4)
			finger(1, at, true)
			await ticks(3)
			finger(0, beside, false)
			await ticks(4)
			finger(1, at, false)],
		["a second finger that lets go somewhere else, though nobody told of its way there", 0, func(at: Vector2) -> void:
			finger(0, beside, true)
			await ticks(4)
			finger(1, at, true)
			await ticks(3)
			finger(1, at + Vector2(0, 200), false)
			await ticks(3)
			finger(0, beside, false)],
		["a mouse button held on it, and Enter, held from before, let go", 0, func(at: Vector2) -> void:
			await strike(KEY_E)
			key(KEY_ENTER, true)
			await ticks(2)
			await strike(KEY_Q)
			await ticks(20)
			await click_down(at)
			key(KEY_ENTER, false)
			await ticks(3)
			mouse(false, root.get_final_transform() * beside)],
		["a mouse button held on it, and an arrow key", 0, func(at: Vector2) -> void:
			await click_down(at)
			await strike(KEY_RIGHT)
			mouse(false, root.get_final_transform() * beside)],
		["a mouse button held on it, and a finger on another", 0, func(at: Vector2) -> void:
			await click_down(at)
			finger(0, node_at("bag"), true)
			await ticks(3)
			mouse(false, root.get_final_transform() * beside)
			finger(0, node_at("bag"), false)],
		["a second finger on it that wandered off, while the first comes back on the open tab", 0, func(at: Vector2) -> void:
			finger(0, beside, true)
			await ticks(3)
			finger(1, at, true)
			await ticks(2)
			drag(1, at + Vector2(200, 60), Vector2(200, 60))
			finger(0, beside, false)
			await ticks(3)
			finger(0, tab, true)
			await ticks(3)
			finger(1, at + Vector2(200, 60), false)
			await ticks(3)
			finger(0, tab, false)],
		["Enter on it, and the mouse is nudged meanwhile", 1, func(_at: Vector2) -> void:
			(main.tree._nodes["quick"] as Button).grab_focus()
			key(KEY_ENTER, true)
			await ticks(2)
			await move(Vector2(700, 600))
			key(KEY_ENTER, false)],
		["a second finger held it while the page went; then one tap", 1, func(at: Vector2) -> void:
			(main.tree._nodes["bag"] as Button).grab_focus()
			await ticks(2)
			finger(0, beside, true)
			await ticks(3)
			finger(1, at, true)
			await ticks(3)
			await strike(KEY_ESCAPE)
			finger(0, beside, false)
			finger(1, at, false)
			await ticks(5)
			main._press("upgrades")
			await ticks(60)
			await tap("quick")],
	]:
		await back_on_the_page()
		r.owned = {"hand": 1, "bag": 1}
		r._add_up()
		r.cents = 1000000
		await ticks(40)
		await (c[2] as Callable).call(node_at("quick"))
		await ticks(6)
		var bought: int = r.level("quick") + r.level("bag") - 1
		ok(bought == c[1] and (c[1] == 1 or r.cents == 1000000), "%s: %s (%s)" % [c[0], ["nothing is bought", "one is bought"][c[1]], r.owned])
	await back_on_the_page()
	r.owned = had[0]
	r.cents = had[1]
	r.pen_at = had[2]
	r._add_up()
	await ticks(40)

func back_on_the_page() -> void:
	if main.page == "map":
		await strike(KEY_M)
	if main.page != "upgrades":
		main._press("upgrades")
	await ticks(2)
	main.tree.let_go()
	(main.tree._nodes["bag"] as Button).grab_focus()
	await ticks(2)

func click_down(at: Vector2) -> void:
	await move(at)
	mouse(true, root.get_final_transform() * at)
	await ticks(3)

func keys(r: RefCounted) -> void:
	main.tree.let_go()
	(main.tree._nodes["bag"] as Button).grab_focus()
	await strike(KEY_LEFT)
	ok(card().id == "quick" and r.level("quick") == 0, "the arrow keys look at one after another: %s" % card().id)
	key(KEY_ENTER, true)
	var held := InputEventKey.new()
	held.keycode = KEY_ENTER
	held.physical_keycode = KEY_ENTER
	held.pressed = true
	held.echo = true
	for i in 30:
		Input.parse_input_event(held.duplicate())
		await ticks(1)
	key(KEY_ENTER, false)
	await ticks(3)
	ok(r.level("quick") == 1 and r.cents == 300, "Enter buys it, once, however long it is held")
	ok(card().visible and card().id == "quick" and card().short(), "and its card goes on to the next step")

func tab(id: String) -> void:
	await click(main.tree._tabs[id].get_global_rect().get_center())
	await ticks(3)

## From page to page (#268): by a finger, by Q and E, by a tool's own key. Never a purchase.
func turning() -> void:
	var r: RefCounted = main.rules
	r.owned = {"hand": 1, "bag": 1}
	r.tools = {}
	r._add_up()
	r.cents = 1000000
	main.tree.begin(r)
	main._press("upgrades")
	await ticks(50)
	ok(main.tree._tab == "common", "with the hand bought, the page of what is shared is the first")
	await tab("rake")
	ok(main.tree._tab == "common" and r.cents == 1000000 and on_page().has("bag"), "the tab of a tool that is not the player's does not open")
	r.tools = {"rake": true, "rocket": true}
	await tab("rake")
	ok(main.tree._tab == "rake" and on_page() == ["grip"], "with the rake it does, and has the rake's first step: %s" % [on_page()])
	await ticks(40)
	var spot: Vector2 = node_at("grip")
	await tab("rocket")
	ok(on_page() == ["reload"] and not card().visible and r.cents == 1000000, "another page has its own")
	await tab("rake")
	await click(spot)
	ok(r.cents == 1000000 and r.level("grip") == 0, "a node does nothing in the moment in which its page has come")
	await ticks(20)
	await click(spot)
	await ticks(2)
	ok(r.cents == 990000 and r.level("grip") == 1 and r.value("rake.damage") == 50, "and is bought after it, once")
	await strike(KEY_E)
	ok(main.tree._tab == "rocket", "E goes on, past the tools that are not here: %s" % main.tree._tab)
	await strike(KEY_E)
	await strike(KEY_Q)
	await strike(KEY_Q)
	ok(main.tree._tab == "rake", "round, and Q back: %s" % main.tree._tab)
	await strike(KEY_1)
	await strike(KEY_5)
	ok(main.tree._tab == "rocket" and main.rules.held == "hand" and r.cents == 990000, "a tool's own key leads to its page, and takes nothing into the hand")
	await strike(KEY_4)
	ok(main.tree._tab == "rocket", "but not to that of a tool that is not here")
	main._go_on()
	main._press("upgrades")
	await ticks(3)
	ok(main.tree._tab == "rocket" and r.cents == 990000 and main.tree._pinned == "", "opened again it is the same page, and nothing was bought")
	main._go_on()

## Everything on the screen at once, on every kind of screen, large enough for a thumb, no node on another's words.
func fits() -> void:
	var r: RefCounted = main.rules
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = u["cents"].size() - 1 if u["cents"].size() > 1 else 1
	r._add_up()
	r.cents = 123456789
	r.lasting = {"harvest": 1225, "price": 90, "walk": 30}      # and with all that is given for good in its corner (#285)
	for s: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(390, 844), Vector2i(1024, 768), Vector2i(800, 360)]:
		root.size = s
		await ticks(3)
		main._press("upgrades")
		main.show_now()
		await ticks(5)
		var corner: Rect2 = main.tree.sums.get_global_rect()
		var glass := root.get_visible_rect()
		var close: Rect2 = main.tree.get_child(1).get_global_rect()
		var purse: Rect2 = main.tree._money.get_global_rect()
		var tabs: Array = main.tree._tabs.values().map(func(b: Button) -> Rect2: return b.get_global_rect())
		var touching := range(tabs.size()).any(func(n: int) -> bool: return range(n).any(func(k: int) -> bool: return tabs[n].intersects(tabs[k])))
		ok(tabs.size() == 6 and not touching and tabs.all(func(t: Rect2) -> bool: return glass.encloses(t) and not t.intersects(close) and not t.intersects(purse) and t.size.x * s.y / glass.size.y >= 40.0), "%s: six tabs, each %.0f pixels wide, off the money and the way out" % [s, tabs[0].size.x * s.y / glass.size.y])
		var bad: Array = []
		var out: Array = []
		var least := INF
		for t: String in main.tree._tabs:
			main.tree.turn_to(t)
			await ticks(2)
			var boxes: Array = []
			var mine: Array = r.data["upgrades"].filter(func(u: Dictionary) -> bool: return u["tab"] == t)
			for u: Dictionary in mine:
				var side: float = main.tree.NODE * main.tree._big
				var at: Vector2 = main.tree._place(u)
				boxes.append(Rect2(at - Vector2(side * 0.72, side * 0.62), Vector2(side * 1.44, side * 1.80)))
			var apart := not range(boxes.size()).any(func(n: int) -> bool: return range(n).any(func(k: int) -> bool: return boxes[n].intersects(boxes[k])))
			var pixels: float = main.tree.NODE * main.tree._big * s.y / glass.size.y
			corner = main.tree.sums.get_global_rect()
			if corner.size.x < 100.0 or not glass.encloses(corner) or (tabs + boxes + [close, purse]).any(corner.intersects):
				out.append([t, "on what is given for good", corner])
			if not apart or pixels < 40.0 or on_page().size() != mine.size() or not boxes.all(func(b: Rect2) -> bool: return glass.encloses(b) and not tabs.any(b.intersects) and not b.intersects(close)):
				out.append([t, apart, pixels])
			for u: Dictionary in mine:
				var full: int = r.level(u["id"])
				for n in ([full] if u["cents"].size() == 1 else [full, full + 1]):      # with a next step, and with all of it bought
					r.owned[u["id"]] = n
					r.cents = 100 if n == full else 123456789                # and short of money: the tallest card
					main.tree.pin(u["id"])
					await ticks(1)
					var c := Rect2(card().position, card().size)
					var node: Vector2 = main.tree._place(u)
					var ring: float = main.tree.NODE * main.tree._big * 0.5
					if not glass.grow(-8.0).encloses(c) or c.grow(ring - 1.0).has_point(node) or c.intersects(close) or c.intersects(purse) or c.intersects(corner) or tabs.any(c.intersects) or card()._wide(preload("res://src/words.gd").say("up_" + u["id"]), 30) > 210.0:
						bad.append([u["id"], n, c, node])
					least = minf(least, card().TALL - card().size.y)
				r.owned[u["id"]] = full
			main.tree.let_go()
		ok(out.is_empty(), "%s: on each page all of it is on the glass, apart, off the tabs and the way out, and large enough for a thumb %s" % [s, out])
		ok(bad.is_empty() and absf(least) < 0.01, "%s: every card is whole on the glass, off its own node, the tabs, the money and the way out %s" % [s, bad.slice(0, 3)])
		main._go_on()
	root.size = Vector2i(1280, 720)

## Cards beside everything there can be on the two fullest pages (#278's review: with six nodes nothing was hidden, with nine a card lay on a whole price).
func full_pages() -> void:
	var r: RefCounted = main.rules
	if main.page != "upgrades":
		main._press("upgrades")
		await ticks(60)
	# FIXTURE: every node of the two fullest pages is there, on a large glass and a small one
	r.lasting = {"harvest": 90, "price": 60, "walk": 30}
	r.own_robot()
	r.own_porter()
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = 1
	r._add_up()
	var full := {}
	var glass: Vector2i = root.size
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		await ticks(6)
		for page: String in ["common", "robot"]:
			main.tree.turn_to(page)
			await ticks(80)
			for u: Dictionary in main.tree._on_page():
				main.tree.pin(u["id"])
				await ticks(40)
				var one := 0.0
				for o: Rect2 in main.tree._others(u["id"]):
					one += o.intersection(card().get_rect()).get_area() / (main.tree._big * main.tree._big)
				full["%s %s %d" % [page, u["id"], size.x]] = roundi(one)
	root.size = glass
	var said := full.keys().filter(func(k: String) -> bool: return full[k] > 0).map(func(k: String) -> String: return "%s: %d" % [k, full[k]])
	ok(full.size() >= 28 and full.values().max() <= 6000, "with every node there, on two glasses, a card hides at most %d square units of the others (%s)" % [full.values().max(), ", ".join(said)])
