extends "res://tests/test_controls.gd"
## Step 18: the first run's six things. First by the rules alone (what counts as done, in what order, what a save keeps), then in the real scene
## (by keys from a new game with nothing, and where the panel is on four shapes of glass).

const Save := preload("res://src/save.gd")
const SIX := ["hit", "one", "ten", "pop", "sell", "hand"]

func run() -> void:
	rules_alone()
	out_of_order()
	saves()
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	await by_hand()
	await places()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s guide (%d checks)" % ["PASS" if failures == 0 and checks >= 40 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 40 else 99)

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
	rich.struck_at = 5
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
	r.struck_at = 5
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

## The whole of it by keys, from a new game with nothing: what the panel says at each step, and that it takes no finger and writes nothing.
func by_hand() -> void:
	main.new_game(true)
	main.touch.visible = false
	main.Words.lang = "en"
	var r: RefCounted = main.rules
	var g: Control = main.hud.guide
	await ticks(2)
	ok(g.visible and g.words == "Hit a corn plant" and r.cents == 0 and r.tools.is_empty(), "a new game with nothing: Hit a corn plant")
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
	key(KEY_W, false)
	key(KEY_F, false)
	ok(int(firsts.get("hit", 9999)) < 600 and int(firsts.get("one", 9999)) < 900, "W and F held: the first blow after %.1f s, the first corn after %.1f (under 10 and 15)" % [int(firsts.get("hit", 0)) / 60.0, int(firsts.get("one", 0)) / 60.0])
	ok(said.has("Harvest a corn") and said.has("Harvest corn 1/10") and said.has("Harvest corn 9/10") and not said.has("Harvest corn 0/10"), "it said Harvest a corn, then Harvest corn 1/10 … 9/10")
	await ticks(2)
	ok(g.words == "Make popcorn" and main.view.wanted() == "machine", "ten: Make popcorn, and the arrow is over the machine")
	at("machine")
	await ticks(3)
	ok(g.words == "Popping…" and r.guide == 3, "at the machine: Popping…")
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
	ok(g.visible and g.words == "Cut the whole field %d/100" % r.harvested and main.view.wanted() == "", "then the rest of the first field, counted (%s), and no arrow over the house that nobody gets to" % g.words)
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
	await ticks(g.SAYS + 5)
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
			for stage: int in r.asks.size():
				r.guide = stage
				r.guide_at = -100000
				r.pos = Vector3(r.field.clusters[r.field.starter()]["x"], 0, r.field.clusters[r.field.starter()]["z"])
				await ticks(2)
				var room := Rect2(Vector2.ZERO, t.size)
				var up: Rect2 = main.hud.upgrade.get_rect()
				var others: Array = [t._stop.get_rect(), t._wide.get_rect() if t._wide.visible else Rect2(), up, main.hud.bags.get_rect(), main.hud.bar.get_rect(), t._hand.get_rect(), t._jump.get_rect(), t._base.get_rect(), main.hud.bonuses.here_box, main.hud.field_box.get_rect(), Rect2(t.size * 0.5 - Vector2(40, 40), Vector2(80, 80))]
				if g.box.size.x < 100.0 or g.needs(g.words) > g.box.size.x + 0.5 or not room.encloses(g.box) or g.box.position.y < up.end.y or g.box.position.y > up.end.y + 40.0 or absf(g.box.end.x - up.end.x) > 1.0 or others.any(func(o: Rect2) -> bool: return o.size.x > 0.0 and o.intersects(g.box)):
					over += " %s %d %s" % [lang, stage, g.box]
		ok(over == "", "%s: the panel hangs under the upgrade button, holds all its words, and is on nothing: not the thumbs' buttons, the aim, the bags, the tools or what the field gives%s" % [size, over])
	root.size = Vector2i(1280, 720)
	r.guide = 0
	await ticks(3)
