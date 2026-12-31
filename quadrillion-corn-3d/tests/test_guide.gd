extends "res://tests/test_controls.gd"
## Step 18: the first run's six things. First by the rules alone (what counts as done, in what order, what a save keeps), then in the real scene
## (by keys from a new game with nothing, and where the panel is on four shapes of glass).

const Save := preload("res://src/save.gd")
const SIX := ["hit", "one", "ten", "pop", "sell", "hand"]

func run() -> void:
	rules_alone()
	out_of_order()
	saves()
	the_bag()
	stuck()
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	await by_hand()
	await late_help()
	await places()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s guide (%d checks)" % ["PASS" if failures == 0 and checks >= 70 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 70 else 99)

func fresh() -> RefCounted:
	var r: RefCounted = load("res://src/rules.gd").new()
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 1)
	return r

func step(r: RefCounted, more := {}, times := 1) -> void:
	var want: Dictionary = r.NOTHING.duplicate()
	want.merge(more, true)
	for i in times:
		r.step(want)

func guided(r: RefCounted) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "guided").map(func(n: Dictionary) -> String: return n["done"])

func beside(r: RefCounted, id: String) -> void:
	r.pos = Vector3(r.data[id]["x"], 0.0, float(r.data[id]["z"]) + float(r.data[id]["half_z"]) + 0.6)
	r.going = Vector2.ZERO

func at(id: String) -> void:
	beside(main.rules, id)

func rules_alone() -> void:
	var r := fresh()
	ok(r.GUIDE == SIX and r.guide == 0 and r.guide_now() == "hit", "six things, in this order, and a new game asks for the first")
	step(r, {"harvest": true}, 30)
	ok(r.guide == 0 and r.struck_at < 0, "the button held where no plant is in reach is not a blow: nothing is done")
	step(r, {"move": Vector2(0, 1)}, 14)
	step(r)
	step(r, {"harvest": true})
	ok(r.guide == 1 and guided(r) == ["hit"] and r.harvested == 0 and r.guide_at == r.tick, "the first blow that reaches a plant: the first is done, in that tick")
	step(r, {"harvest": true}, 125)
	ok(r.harvested == 1 and r.guide == 2 and r.guide_now() == "ten", "the plant falls: the second")
	var page := fresh()
	page.buy("hand")
	page.step(page.NOTHING.duplicate())
	ok(page.guide == 0 and page.level("hand") == 0, "asking for the hand without the money buys nothing and does nothing here")
	r.corn = 9
	r.harvested = 9
	beside(r, "machine")
	step(r, {}, 300)
	ok(r.guide == 2 and r.made == 0, "nine corn at the machine: neither the third nor the fourth")
	r.corn = 10
	r.harvested = 10
	step(r)
	ok(r.guide == 3 and r.guide_now() == "pop" and r.popping_until != 0, "the tenth: the third is done, and the corn is in the machine in the same tick")
	step(r, {}, 179)
	ok(r.guide == 3 and r.made == 0, "while it pops the fourth is not done")
	r.pos = Vector3(9.0, 0, 0.4)
	step(r, {}, 10)
	ok(r.made == 1 and r.tray == 1 and r.guide == 3, "popped with nobody there: it waits in the machine, and the fourth waits with it")
	beside(r, "machine")
	step(r)
	ok(r.popcorn == 1 and r.guide == 4 and r.guide_now() == "sell", "taken out: the fourth")
	beside(r, "stall")
	step(r)
	ok(r.cents == 1000 and r.guide == 5 and r.guide_now() == "hand", "sold for $10: the fifth")
	step(r, {"buy": "wide"})
	ok(r.guide == 5, "a branch that is not there yet cannot be bought, and is not the sixth")
	step(r, {"buy": "hand"})
	ok(r.cents == 500 and r.guide == 6 and r.guide_now() == "" and guided(r) == SIX, "the hand for $5: all six, each told once, and $5 are left")
	var at: int = r.guide_at
	step(r, {"buy": "quick"}, 2)
	step(r, {"harvest": true, "move": Vector2(0, 1)}, 400)
	ok(r.guide == 6 and r.guide_at == at and guided(r) == SIX, "whatever comes after tells nothing again")

## Things done early count when their turn comes, several in one tick are several steps, and no order locks the game.
func out_of_order() -> void:
	var r := fresh()
	r.tools = {"rocket": true}
	r.held = "rocket"
	r.pos = Vector3(0.4, 0, -8.8)
	step(r, {"harvest": true}, 200)
	ok(r.harvested == 10 and r.guide == 3 and guided(r) == ["hit", "one", "ten"], "a rocket as the first blow fells %d at once: the first three are done together, in order" % r.harvested)
	for tool: String in ["rocket", "gun"]:             # (#272) what is thrown at the sky or shot into it reaches no plant
		var up := fresh()
		up.tools = {tool: true}
		up.held = tool
		up.corn = 5
		up.pos = Vector3(9.0, 0, 0.4)
		up.yaw = PI * 0.75
		up.pitch = 0.5
		step(up, {"harvest": true}, 90)
		ok(up.struck_at >= 0 and up.harvested == 0 and up.guide == 0 and up.guide_now() == "hit", "the %s fired into the sky: no plant was hit, and hitting one is still asked for" % tool)
	var gear := fresh()
	var s: Vector2 = gear.stand(gear.tool("vacuum"))
	gear.pos = Vector3(s.x, 0, s.y - 1.6)
	gear.yaw = PI
	step(gear)
	step(gear, {"harvest": true})
	ok(gear.owns("vacuum") and gear.guide == 0 and gear.guide_now() == "hit", "picking up a tool first is nobody's step: the first is still asked for")
	var rich := fresh()
	rich.cents = 500
	step(rich, {"buy": "hand"})
	ok(rich.level("hand") == 1 and rich.guide == 0, "the hand bought before anything else: the sixth waits for its turn")
	rich.landed_at = 5
	rich.harvested = 10
	rich.made = 1
	rich.sold = 1
	step(rich)
	ok(rich.guide == 6 and guided(rich) == SIX and rich.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "guided").all(func(n: Dictionary) -> bool: return n["tick"] == rich.tick), "then everything at once in one tick: six steps, none lost")
	var gun := fresh()
	gun.harvested = 10
	gun.struck_at = 5
	gun.corn = 3                                     # seven went into the gun
	beside(gun, "machine")
	step(gun, {}, 400)
	ok(gun.guide == 3 and gun.made == 0, "corn that was shot away is not popcorn: the fourth waits until ten more are brought")
	gun.corn = 10
	step(gun, {}, 200)
	ok(gun.guide == 4, "and is done when they are")

func saves() -> void:
	var r := fresh()
	r.harvested = 10
	r.landed_at = 5
	r.corn = 10
	beside(r, "machine")
	step(r, {}, 60)
	ok(r.guide == 3 and r.popping_until != 0, "in the middle of the fourth, while it pops")
	var again := fresh()
	again.from_save(Save.exact(Save.plain(r.to_save())))
	ok(again.guide == 3 and again.guide_at == r.guide_at and again.popping_until == r.popping_until and guided(again).is_empty(), "read again: the same step, the same pot, and nothing is told anew")
	step(again, {}, 130)
	ok(again.guide == 4 and guided(again) == ["pop"], "and it goes on from there")
	var old: Dictionary = Save.exact(Save.plain(r.to_save()))
	old.erase("guide")
	old.erase("guide_at")
	old["owned"] = {"hand": 1, "quick": 2}
	old["sold"] = 40
	old["made"] = 40
	var veteran := fresh()
	veteran.from_save(old)
	ok(veteran.guide == 6 and veteran.guide_now() == "" and guided(veteran).is_empty() and veteran.tick - veteran.guide_at > 10000, "a farm from before there was a first run, with all of it behind: nothing is asked and nothing is said")
	old["owned"] = {}
	old["sold"] = 0
	old["made"] = 0
	var early := fresh()
	early.from_save(old)
	ok(early.guide == 3 and early.guide_now() == "pop", "one that had cut ten and no more is asked for the fourth")
	var begun := fresh()
	begun.from_save(Save.exact(Save.plain(veteran.to_save())))
	begun.begin(begun.data, 2)
	ok(begun.guide == 0 and begun.guide_now() == "hit", "a new game begins with the first again")

func _want(more: Dictionary) -> Dictionary:
	var w: Dictionary = main.rules.NOTHING.duplicate()
	w.merge(more, true)
	return w

## A new farm of the world of regions, in its enclosure, with the six behind it.
func past_the_hand() -> RefCounted:
	var r: RefCounted = load("res://src/rules.gd").new()
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	rows["world"]["layout"] = "regions"
	rows["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	r.begin(rows, 1)
	r.harvested = 12
	r.landed_at = 5
	r.made = 1
	r.sold = 1
	r.cents = 1000
	step(r)
	step(r, {"buy": "hand"})
	return r

## The first bag is offered once there is nothing but the field to do, and never stands in the way (#269).
func the_bag() -> void:
	var r := past_the_hand()
	ok(r.guide == 6 and r.guide_now() == "field" and r.mission() == "bag", "the hand is bought and $5 are left: the bag is offered, over the step that is the field")
	step(r, {}, r.BAG_FOR)
	ok(r.mission() == "field" and r.level("bag") == 0 and r.cents == 500, "not taken for forty seconds it goes, and nothing was bought")
	r = past_the_hand()
	r.cents = 499
	ok(r.mission() == "field", "without the money for it there is no offer")
	r = past_the_hand()
	for id: int in r.field.cells_of(r.pen_field()):
		while r.field.standing(id):
			r.corn = 0
			r._blow(id, {"plant": id, "first": id, "of": 1, "by": "hand", "yaw": 0.0})
	step(r)
	ok(r.guide_now() == "gate" and r.mission() == "gate", "the field is done first: the gate, and no word of the bag")
	r = past_the_hand()
	r.owned = {"hand": 1, "bag": 1}
	ok(r.mission() == "field", "who bought it before the hand is not asked for it")
	var again: RefCounted = load("res://src/rules.gd").new()
	r = past_the_hand()
	again.begin(r.data, 1)
	again.from_save(Save.exact(Save.plain(r.to_save())))
	ok(again.mission() == "bag" and not again.stuck(), "put away in the middle of it and read again, it is offered still")
	step(again, {"buy": "bag"})
	ok(again.guide == 6 and again.mission() == "field" and guided(again) == ["bag"], "and bought, it is done, and the field is next")

## Twenty seconds without a move towards what is asked, and not a tick earlier; a move begins them anew (#269).
func stuck() -> void:
	var r := fresh()
	step(r, {}, r.HELP_AFTER - 5)
	ok(not r.stuck(), "nineteen seconds of nothing: no help")
	step(r, {}, 10)
	ok(r.stuck(), "twenty: help")
	r.landed_at = r.tick
	step(r)
	ok(not r.stuck() and r.guide == 1, "a blow: none")
	step(r, {}, r.HELP_AFTER + 1)
	ok(r.stuck(), "twenty more")
	var again := fresh()
	again.from_save(Save.exact(Save.plain(r.to_save())))
	step(again)
	ok(not again.stuck(), "who comes back has twenty seconds again")
	var near: int = r.nearest_left()
	ok(r.field.standing(near) and Array(r.field.cells_of(r.field.starter())).all(func(id: int) -> bool: return not r.field.standing(id) or r.place().distance_to(r.field.centre(id)) >= r.place().distance_to(r.field.centre(near)) - 0.001), "the nearest plant that is left of the first field")
	r.guide = r.asks.size()
	step(r, {}, r.HELP_AFTER + 5)
	ok(not r.stuck(), "after the first run nobody is stuck")

## The whole of it by keys, from a new game with nothing: what the panel says at each step, and that it takes no finger and writes nothing.
func by_hand() -> void:
	main.new_game(true)
	main.touch.visible = false
	main.Words.lang = "en"
	var r: RefCounted = main.rules
	var g: Control = main.hud.guide
	await ticks(2)
	ok(g.visible and g.words == "Hit a corn plant" and g.more == "Stand close and swing." and g.help == "" and g.part < 0.0 and r.cents == 0 and r.tools.is_empty(), "a new game with nothing: Hit a corn plant")
	var cents: int = r.cents
	var click := InputEventMouseButton.new()             # a click on the panel is a click on the world behind it
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = g.box.get_center()
	click.pressed = true
	ok(g.mouse_filter == Control.MOUSE_FILTER_IGNORE and g.get_child_count() == 0, "the panel takes no pointer and has nothing in it that could")
	key(KEY_W, true)
	key(KEY_F, true)
	var firsts := {}
	var said := {}
	while r.harvested < 10 and r.tick < 6000:
		await ticks(1)
		for k: String in ["hit", "one"]:
			if not firsts.has(k) and r.guide_done(k):
				firsts[k] = r.tick
		said[g.words] = true
		said[g.more] = true
	key(KEY_W, false)
	key(KEY_F, false)
	ok(int(firsts.get("hit", 9999)) < 600 and int(firsts.get("one", 9999)) < 900, "W and F held: the first blow after %.1f s, the first corn after %.1f (under 10 and 15)" % [int(firsts.get("hit", 0)) / 60.0, int(firsts.get("one", 0)) / 60.0])
	ok(said.has("Harvest a corn") and said.has("Harvest corn 1/10") and said.has("Harvest corn 9/10") and not said.has("Harvest corn 0/10") and said.has("Keep hitting until it falls.") and said.has("Ten corn make one popcorn."), "it said Harvest a corn, then Harvest corn 1/10 … 9/10")
	await ticks(2)
	ok(g.words == "Make popcorn" and main.view.wanted() == "machine", "ten: Make popcorn, and the arrow is over the machine")
	at("machine")
	await ticks(3)
	ok(g.words == "Popping…" and r.guide == 3 and g.part >= 0.0 and g.part < 0.1, "at the machine: Popping…, and how far it is")
	r.pos = Vector3(9.0, 0, 0.4)
	await ticks(190)
	ok(g.words == "Take the popcorn" and main.view.wanted() == "machine", "done, and nobody there: Take the popcorn")
	at("machine")
	await ticks(3)
	ok(g.words == "Sell popcorn" and main.view.wanted() == "stall", "taken: Sell popcorn, and the arrow is over the stall")
	at("stall")
	await ticks(3)
	ok(r.cents == 1000 and r.guide == 5 and main.view.wanted() == "", "sold for $10; no arrow over the house while the hand is not bought")
	await ticks(g.SAYS + 20)
	ok(g.words == "Upgrade your hand" and main.hud.upgrade.scale.x > 1.0, "Upgrade your hand, and the button breathes")
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	await ticks(20)
	ok(main.page == "upgrades" and r.guide == 5, "opening the page is not buying")
	(main.tree._nodes["hand"] as Button).grab_focus()
	for i in 2:                                            # it is chosen, and bought
		key(KEY_ENTER, true)
		key(KEY_ENTER, false)
		await ticks(3)
	for i in 2:                                            # back to the tree, and to the corn
		key(KEY_ESCAPE, true)
		key(KEY_ESCAPE, false)
		await ticks(3)
	ok(r.level("hand") == 1 and r.cents == 500 and r.guide == 6 and g.visible and r.tick < 90 * 60 + 400, "the hand is bought for $5: all six, and the panel says so once more")
	await ticks(g.SAYS + 5)
	ok(g.words == "Get a bigger bag" and g.more == "Carry more. You may skip it." and r.guide == 6, "with $5 left the first bag is offered, and is no step")
	r.step(_want({"buy": "bag"}))
	await ticks(1)
	ok(r.cents == 0 and r.guide == 6 and r.guide_last == "bag" and guided(r).count("bag") == 1, "it is bought, and said to be done, once")
	await ticks(g.SAYS + 5)
	ok(g.visible and g.words == "Cut the whole field %d/100" % r.harvested and absf(g.part - r.harvested / 100.0) < 0.001 and main.view.wanted() == "", "then the rest of the first field, counted (%s), and no arrow over the house that nobody gets to" % g.words)
	for id: int in r.field.cells_of(r.pen_field()):         # FIXTURE: the rule itself cuts it. tests/play/pen.gd plays it
		while r.field.standing(id):
			r.corn = 0                                         # as if it had been carried away each time: the bag holds ten (#266)
			r._blow(id, {"plant": id, "first": id, "of": 1, "by": "hand", "yaw": 0.0})
	await ticks(g.SAYS + 5)
	ok(r.guide == 7 and g.words == "Open the gate" and main.view.gate_spot() == null and not main.hud.map_button.visible, "all of it cut: Open the gate, while the key is still where the last plant stood")
	await ticks(150)
	ok(main.view.gate_spot() is Vector3 and main.hud.keys.held_box.size.x > 0.0, "the key is in the pocket and on the glass, and the way to the gate is shown")
	r.corn = 0                                             # (with corn in the bag the arrow would be over the machine)
	r.open_pen()
	await ticks(g.SAYS - 10)
	ok(r.guide == 8 and g.visible and g.modulate.a == 1.0, "it is turned, and the panel says so")
	await ticks(10 + g.FADES / 2)
	ok(g.visible and g.modulate.a > 0.0 and g.modulate.a < 1.0, "it fades")
	await ticks(g.FADES)
	ok(r.guide == 8 and not g.visible and g.box == Rect2() and main.view.wanted() == "house", "it is turned: the panel is gone, and the arrow shows the house with the free tools")
	await ticks(120)
	ok(not r.shut_in() and main.hud.map_button.visible, "the fence is down, and the map is there")
	main.save()
	main.new_game(false)
	await ticks(3)
	ok(main.rules.guide == 8 and not main.hud.guide.visible, "after the game is read again it is still gone")
	main.Words.lang = "ko"
	main.new_game(true)
	await ticks(2)
	ok(main.hud.guide.words == "옥수수를 치세요" and main.rules.guide == 0, "a new game asks again, in Korean: 옥수수를 치세요")

## The same in the scene: a line more, by the name of the key or for the thumb, and the arrow over the nearest plant.
func late_help() -> void:
	var r: RefCounted = main.rules
	var g: Control = main.hud.guide
	main.Words.lang = "en"
	r.moved_at = r.tick - r.HELP_AFTER + 30
	await ticks(10)
	ok(g.help == "" and main.view.wanted() == "", "before the twenty seconds: nothing")
	await ticks(30)
	ok(g.help == "Click, or press F." and main.view.wanted() == "plant" and main.view._arrow.visible, "after them: what to press, and an arrow over a plant: %s" % g.help)
	var c: Vector2 = r.field.centre(r.nearest_left())
	ok(Vector2(main.view._arrow.position.x, main.view._arrow.position.z).distance_to(c) < 0.01, "the nearest one")
	main.touch.visible = true
	await ticks(2)
	ok(g.help == "Press the big hand.", "with thumbs on the glass, the thumb's button: %s" % g.help)
	main.touch.visible = false
	r.landed_at = r.tick
	await ticks(2)
	ok(g.help == "" and main.view.wanted() == "", "a blow, and both are gone")

## On four shapes of glass, with the starter field's bonus on and thumbs on the glass: under the upgrade button, on the glass, on nothing else.
func places() -> void:
	var t: Control = main.touch
	var r: RefCounted = main.rules
	var g: Control = main.hud.guide
	t.visible = true
	for size: Vector2i in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = size
		await ticks(3)
		var over := ""
		for lang: String in ["en", "ko"]:
			main.Words.lang = lang
			for stage: int in r.asks.size() + 2:
				r.guide = mini(stage, r.asks.size() - 1) if stage < 9 else 6
				r.guide_at = -100000 if stage < 9 else r.tick - g.SAYS - 20      # the tenth: the bag that is offered
				r.moved_at = -100000 if stage < 8 else r.tick + 100000            # with the line for who is stuck, and at last without it
				r.owned = {}
				r.cents = 500
				r.landed_at = -1000                                              # so that the first is not done
				r._seen = hash(r._so_far())
				r.pos = Vector3(r.field.clusters[r.field.starter()]["x"], 0, r.field.clusters[r.field.starter()]["z"])
				await ticks(2)
				var room := Rect2(Vector2.ZERO, t.size)
				var up := Rect2(main.hud.upgrade.position, main.hud.upgrade.size)      # (it breathes: its rect does too)
				var others: Array = [t._stop.get_rect(), t._wide.get_rect() if t._wide.visible else Rect2(), up, main.hud.bags.get_rect(), main.hud.bar.get_rect(), t._hand.get_rect(), t._jump.get_rect(), t._base.get_rect(), main.hud.bonuses.here_box, main.hud.field_box.get_rect(), Rect2(t.size * 0.5 - Vector2(40, 40), Vector2(80, 80))]
				if g.box.size.x < 100.0 or (g.help == "") != (stage >= 8) or (stage == 9) != (r.mission() == "bag") or g.needs(g.words, g.more, g.help) > g.box.size.x + 0.5 or not room.encloses(g.box) or g.box.position.y < up.end.y or g.box.position.y > up.end.y + 40.0 or absf(g.box.end.x - up.end.x) > 1.0 or others.any(func(o: Rect2) -> bool: return o.size.x > 0.0 and o.intersects(g.box)):
					over += " %s %d %s %s on %s" % [lang, stage, g.box, g.help, range(others.size()).filter(func(i: int) -> bool: return others[i].intersects(g.box))]
		ok(over == "", "%s: the panel hangs under the upgrade button, holds all its words, and is on nothing: not the thumbs' buttons, the aim, the bags, the tools or what the field gives%s" % [size, over])
	root.size = Vector2i(1280, 720)
	r.guide = 0
	await ticks(3)
