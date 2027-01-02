extends "res://tests/test_controls.gd"
## Step 06: the four tools in the house, what they cost, whose they are, what is in the hand, and that QA access never touches the player's own game.

const Save := preload("res://src/save.gd")
const PRICES := {"hand": 0, "rake": 10000, "vacuum": 50000, "gun": 150000, "rocket": 500000}

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	buying()
	demo()
	await demo_seen()
	holding()
	saving()
	await slots()
	await qa()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s shop (%d checks)" % ["PASS" if failures == 0 and checks >= 80 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 80 else 99)

## A run under the paid rule (what a game that is sold will have), or under the demo's.
func fresh(cents := 0, policy := "paid") -> RefCounted:
	var r: RefCounted = load("res://src/rules.gd").new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["policy"]["tools"] = policy
	r.begin(data, 1)
	r.cents = cents
	return r

## Step 17: the demo gives the tools away. The prices stand; a press before a stand makes the tool the player's, whatever is in the purse.
func demo() -> void:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	ok(shipped["policy"]["tools"] == "demo", "the game as it is published has the demo's rule")
	for cents: int in [0, 7, 123456]:
		for id: String in ["rake", "vacuum", "gun", "rocket"]:
			var r := fresh(cents, "demo")
			ok(r.free_tools() and int(r.tool(id)["cents"]) == PRICES[id] and r.data["tools"].map(func(t: Dictionary) -> String: return t["id"]).filter(r.usable) == ["hand"], "%s with %s: the price is what it was, and before the pickup nothing but the hand can be held" % [id, main.hud.money(cents)]) if cents == 0 else null
			step(r, {"tool": id})
			var none: bool = r.held == "hand"
			before(r, id)
			press(r)
			var once: Array = [r.owns(id), r.held, r.cents, r.gifts, said(r, "got"), said(r, "refused"), r.sold, r.made]
			for i in 30:
				press(r)
			ok(none and once == [true, id, cents, {id: true}, 1, 0, 0, 0] and said(r, "got") == 1 and r.cents == cents and r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "got")[0]["cents"] == 0, "%s with %s in the purse: not in the hand before; one press and it is the player's and in the hand, for nothing, told once, and thirty more presses change nothing" % [id, main.hud.money(cents)])
	var r := fresh(0, "demo")
	before(r, "rocket")
	press(r)
	before(r, "rake")
	press(r)
	ok(r.tools == {"rocket": true, "rake": true} and r.held == "rake" and r.next_tool(1) == "rocket", "in any order, the rocket first")
	r = fresh(0, "demo")
	r.pos = Vector3(-4.2, 0.0, 5.0)
	r.yaw = PI
	r.holding = true                                 # the button is down already as they come in: since #298 a stand is within reach at the door, and a new press there would be a press before it
	step(r, {"harvest": true, "move": Vector2(0, 1)}, 240)
	ok(r.offered() == "rake" and r.tools.is_empty(), "walking up with the button held takes nothing")
	step(r, {"harvest": true}, 120)
	ok(r.tools.is_empty(), "nor does holding it on before the stand")
	step(r)
	step(r, {"harvest": true, "move": Vector2(1, 0), "jump": true, "tool": "rake"})
	ok(r.tools == {"rake": true} and said(r, "got") == 1, "a new press does, also in the same tick as a step, a jump and a key for its slot")
	r = fresh(0, "demo")
	before(r, "vacuum")
	r.yaw = 0.0
	press(r)
	before(r, "gun", 3.2)
	press(r)
	r.pos = Vector3(0.4, 0, 2.0)
	r.yaw = 0.0
	press(r)
	ok(not r.tools.has("vacuum") and not r.tools.has("gun") and not r.gifts.has("vacuum") and not r.gifts.has("gun"), "with the back to it, from the other end of the room, or out of the house: nothing of that stand (another stand may be what is looked at then: the house has more of them since #297)")
	r = fresh(0, "demo")
	before(r, "gun")
	press(r)
	step(r, {}, 30)
	step(r, {"harvest": true}, 3)
	ok(r.held == "gun" and r.ammo == 0 and r.shots.is_empty() and said(r, "empty") >= 1, "the gun that was taken for nothing shoots nothing without a corn")
	r.corn = 1
	step(r)
	step(r, {"harvest": true}, 60)
	ok(r.corn == 0 and r.ammo == 0 and said(r, "shot") == 1, "and one corn is one shot (#282)")
	var again := fresh(0, "demo")
	again.from_save(Save.exact(Save.plain(r.to_save())))
	ok(again.owns("gun") and again.gifts == {"gun": true} and again.held == "gun", "saved and read again it is the player's, and known as taken in the demo")
	var paid := fresh(0, "paid")
	paid.from_save(Save.exact(Save.plain(r.to_save())))
	ok(paid.owns("gun") and paid.gifts == {"gun": true} and not paid.free_tools(), "a paid game that reads this save takes nothing away, and knows which tool was a gift")
	before(paid, "rocket")
	paid.qa = true
	press(paid)
	ok(not paid.owns("rocket") and said(paid, "refused") == 1, "but gives nothing more, QA run or not")
	var q := fresh(0, "demo")
	q.qa = true
	step(q, {"tool": "vacuum"})
	ok(q.held == "vacuum" and q.tools.is_empty() and q.gifts.is_empty(), "a QA run under the demo's rule holds what it likes and owns nothing by it")
	for missing: Variant in [null, {}, {"tools": "free"}, {"tools": ""}]:
		var odd: RefCounted = load("res://src/rules.gd").new()
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
		if missing == null:
			data.erase("policy")
		else:
			data["policy"] = missing
		odd.begin(data, 1)
		before(odd, "rake")
		press(odd)
		ok(not odd.free_tools() and not odd.owns("rake"), "data without the word 'demo' (%s) is a paid game" % [missing])

## The same by the screen: the stands say what they are, and a key and a thumb take a tool.
func demo_seen() -> void:
	main.new_game(true)
	var r: RefCounted = main.rules
	main.Words.lang = "en"
	before(r, "rake")
	await ticks(3)
	ok(main.hud.deal.visible and main.hud.deal_text.text == "$100" and main.hud.deal_free.visible and main.hud.deal_free.text == "DEMO  FREE", "before the rake the glass says $100 and, beside it, DEMO FREE")
	var tags: Dictionary = main.view._stands
	before(r, "rake", 2.6)
	r.yaw = 0.0
	await ticks(3)
	var shown: Array = main.view._tags.filter(func(g: Dictionary) -> bool: return (g["price"] as Label3D).visible and (g["free"] as Label3D).visible and (g["free"] as Label3D).text == "DEMO  FREE").map(func(g: Dictionary) -> String: return (g["price"] as Label3D).text)
	var cheapest: Array = r.data["tools"].filter(func(t: Dictionary) -> bool: return t.has("stand")).map(func(t: Dictionary) -> int: return int(t["cents"]))
	cheapest.sort()
	var at_rake: bool = main.view._tags.any(func(g: Dictionary) -> bool: return (g["price"] as Label3D).text == "$100" and (g["price"] as Label3D).global_position.distance_to(Vector3(r.stand(r.tool("rake")).x, 0.98, r.stand(r.tool("rake")).y - 0.5)) < 0.01)
	ok(tags.size() >= 9 and shown.size() == main.view.TAGS and main.view._boards.visible and main.view._boards.multimesh.visible_instance_count == main.view.TAGS and shown == cheapest.slice(0, main.view.TAGS).map(func(c: int) -> String: return main.hud.money(c)) and at_rake and ["rake", "vacuum", "gun"].all(func(id: String) -> bool: return shown.has(main.hud.money(PRICES[id]))), "every stand has its price and DEMO FREE under it")
	r.tools["rake"] = true                           # (the QA of #298: nothing said whether the tags and the marks follow a purchase)
	await ticks(3)
	var after: Array = main.view._tags.filter(func(g: Dictionary) -> bool: return (g["price"] as Label3D).visible).map(func(g: Dictionary) -> String: return (g["price"] as Label3D).text)
	ok(not after.has("$100") and after == cheapest.slice(1, main.view.TAGS + 1).map(func(c: int) -> String: return main.hud.money(c)) and main.view._ticks.visible and main.view._ticks.multimesh.visible_instance_count == 1,
		"the rake bought, its tag is gone, the next dearest has one, and one stand has its mark: %s" % [after])
	r.tools["solar_lance"] = true
	main._press("upgrades")
	await ticks(4)
	main.tree.turn_to("solar_lance")
	await ticks(4)
	var there: bool = main.tree._nodes.has("cell")
	main.tree.turn_to("common")
	await ticks(4)
	ok(there and not main.tree._nodes.has("cell") and main.tree._nodes.has("bag"), "the buttons of a tool beyond the five are there while its page is open, and gone when another is")
	main._go_on()
	r.tools.erase("solar_lance")
	r.tools.erase("rake")
	r.hold("hand")
	await ticks(3)
	main.Words.lang = "ko"
	before(r, "vacuum")
	await ticks(3)
	ok(main.hud.deal_free.text == "체험판 무료" and main.hud.deal_text.text == "$500", "in Korean: 체험판 무료")
	main.touch.visible = false
	key(KEY_F, true)
	await ticks(2)
	key(KEY_F, false)
	await ticks(2)
	ok(r.owns("vacuum") and r.held == "vacuum" and r.cents == 0 and not main.hud.deal.visible, "the F key takes the vacuum, and the price is gone from the glass")
	before(r, "rocket")
	await ticks(2)
	finger(4, middle(main.touch._hand), true)
	await ticks(2)
	finger(4, middle(main.touch._hand), false)
	await ticks(2)
	ok(r.owns("rocket") and r.held == "rocket" and r.gifts == {"vacuum": true, "rocket": true}, "a thumb on the striking button takes the rocket")
	finger(5, main.hud.bar.slots["gun"].get_global_rect().get_center(), true)
	finger(5, main.hud.bar.slots["gun"].get_global_rect().get_center(), false)
	await ticks(3)
	ok(r.held == "rocket" and not r.owns("gun"), "a thumb on the slot of a tool that was not picked up takes nothing")
	main.save()
	main.new_game(false)
	await ticks(2)
	ok(main.rules.owns("vacuum") and main.rules.owns("rocket") and main.rules.gifts.size() == 2 and not main.rules.qa, "after the game is read again they are there, in the player's own save")
	main.new_game(true)
	main.touch.visible = false
	await ticks(2)

func step(r: RefCounted, more := {}, times := 1) -> void:
	var want: Dictionary = r.NOTHING.duplicate()
	want.merge(more, true)
	for i in times:
		r.step(want)

## Before the stand of a tool, looking at it.
func before(r: RefCounted, id: String, far := 1.6) -> void:
	var s: Vector2 = r.stand(r.tool(id))
	r.pos = Vector3(s.x, 0.0, s.y - far)
	r.yaw = PI
	r.pitch = 0.0
	r.going = Vector2.ZERO

func press(r: RefCounted) -> void:
	step(r)
	step(r, {"harvest": true})

func said(r: RefCounted, kind: String) -> int:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == kind).size()

func buying() -> void:
	var r := fresh()
	var ids: Array = r.data["tools"].map(func(t: Dictionary) -> String: return t["id"])
	ok(ids.slice(0, 5) == ["hand", "rake", "vacuum", "gun", "rocket"], "the five first tools in the order of the slots: %s" % [ids])
	ids = ids.slice(0, 5)                            # (the tools after them are tests/test_arsenal.gd's)
	ok(ids.all(func(id: String) -> bool: return int(r.tool(id)["cents"]) == PRICES[id]), "for $100, $500, $1,500 and $5,000, and the hand for nothing")
	ok(r.held == "hand" and ids.filter(r.usable) == ["hand"], "a new game has the hand alone")
	for id: String in ["rake", "vacuum", "gun", "rocket"]:
		var cost: int = PRICES[id]
		r = fresh(cost - 1)
		before(r, id)
		ok(r.offered() == id, "%s stands before the player" % id)
		press(r)
		ok(not r.owns(id) and r.cents == cost - 1 and r.held == "hand" and said(r, "refused") == 1, "%s is not sold for a cent less than %s" % [id, main.hud.money(cost)])
		r.cents += 1
		press(r)
		ok(r.owns(id) and r.cents == 0 and r.held == id, "for %s it is, and it is in the hand" % main.hud.money(cost))
		r.cents = cost * 3
		for i in 40:
			press(r)
		ok(r.cents == cost * 3 and said(r, "got") == 1, "%s is paid once, for good" % id)
	r = fresh(0)                                     # (the QA of #298) a press that a stand refuses is the stand's: the tool in the hand does nothing with it
	r.tools["returning_disc"] = true
	r.hold("returning_disc")
	step(r, {}, 30)
	before(r, "rake")
	press(r)
	step(r, {}, 3)
	ok(said(r, "refused") == 1 and r.flung.is_empty() and not r.owns("rake"), "without the money the stand refuses, and the disc in the hand is not thrown through the shop")
	r = fresh(1000000)
	r.pos = Vector3(-4.2, 0.0, 5.0)
	r.yaw = PI
	r.holding = true                                 # the button is down already as they come in: since #298 a stand is within reach at the door, and a new press there would be a press before it
	step(r, {"harvest": true, "move": Vector2(0, 1)}, 240)
	ok(r.offered() == "rake" and not r.owns("rake") and r.cents == 1000000, "whoever walks up with the button held buys nothing")
	step(r)
	step(r, {"harvest": true})
	ok(r.owns("rake"), "a new press does")
	r = fresh(1000000)
	before(r, "rake")
	r.yaw = 0.0
	press(r)
	ok(r.offered() == "" and r.cents == 1000000, "nor does a press with the back to it")
	before(r, "gun", 3.2)
	press(r)
	ok(r.cents == 1000000, "nor one from the other end of the room")
	step(r, {"tool": "rocket"})
	ok(r.held == "hand", "what is not owned is not taken into the hand, whoever asks")

func holding() -> void:
	var r := fresh()
	r.tools = {"rake": true, "gun": true}
	r.corn = 23
	r.popcorn = 7
	r.cents = 1234
	step(r, {"tool": "gun"})
	ok(r.held == "gun", "an owned tool comes into the hand")
	step(r, {"tool": "vacuum"})
	ok(r.held == "gun", "one that is not stays where it is")
	ok(r.next_tool(1) == "hand" and r.next_tool(-1) == "rake", "the wheel goes round the owned ones alone")
	for i in 200:
		step(r, {"tool": ["hand", "rake", "gun"][i % 3]})
	ok([r.corn, r.popcorn, r.cents] == [23, 7, 1234], "two hundred changes lose no corn, no popcorn and no cent")
	# a change of tools is no faster hand
	r = fresh()
	r.tools = {"rake": true}
	to_corn_of(r)
	step(r, {"harvest": true})
	ok(r.struck_at == r.tick, "a blow")
	var from: int = r.tick
	while r.tick < from + 200 and said(r, "hit") < 2:
		step(r, {"harvest": true, "tool": "rake" if r.held == "hand" else "hand"})
	step(r, {"tool": "hand"})
	while r.tick < from + 400 and said(r, "hit") < 2:
		step(r, {"harvest": true})
	ok(r.struck_at - from >= 60, "changing back and forth between two blows makes them no quicker: %d ticks" % (r.struck_at - from))

func to_corn_of(r: RefCounted) -> void:
	var f: RefCounted = r.field
	for i in f.hp.size():
		if f.hp[i] > 0 and f.centre(i).distance_to(r.place()) < 12.0 and not f.standing(i + f.grid):
			r.pos = Vector3(f.centre(i).x, 0.0, f.centre(i).y + 1.0)
			break
	r.yaw = 0.0
	r.pitch = -0.1
	r.going = Vector2.ZERO

func saving() -> void:
	var r := fresh()
	r.tools = {"rake": true, "rocket": true}
	r.held = "rocket"
	r.looked = 500000
	var again := fresh()
	again.from_save(r.to_save())
	ok(again.tools == r.tools and again.held == "rocket" and again.looked == 500000, "a save brings the tools back, and the one in the hand")
	var odd: Dictionary = r.to_save()
	odd["tools"] = {"rake": 1, "gun": true, "spoon": true, "vacuum": "yes"}
	odd["held"] = "vacuum"
	again = fresh()
	again.from_save(odd)
	ok(again.tools == {"gun": true} and again.held == "hand", "nonsense in it gives no tool: %s" % [again.tools])

func click_key(code: Key) -> void:
	key(code, true)
	key(code, false)
	await ticks(2)

func slots() -> void:
	var r: RefCounted = main.rules
	r.tools = {"rake": true, "vacuum": true}
	r.held = "hand"
	main.touch.visible = false
	await ticks(2)
	await click_key(KEY_3)
	ok(r.held == "vacuum", "the 3 key takes the third")
	await click_key(KEY_5)
	ok(r.held == "vacuum", "the 5 key does nothing while the fifth is not owned")
	await click_key(KEY_2)
	ok(r.held == "rake", "2 is the rake")
	await click_key(KEY_1)
	ok(r.held == "hand", "1 the hand")
	ok(main.hud.bar.keys == ["1", "2", "3", "4", "5"], "each slot has its key's name")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	Input.parse_input_event(wheel)
	Input.flush_buffered_events()
	await ticks(2)
	ok(r.held == "rake", "the wheel takes the next")
	for s: Vector2i in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(800, 360), Vector2i(1280, 720)]:
		root.size = s
		main.touch.visible = true
		await ticks(4)
		var glass := root.get_visible_rect()
		var all: Array = main.hud.bar.slots.values().map(func(c: Control) -> Rect2: return c.get_global_rect())
		var taken: Array = [main.touch._hand, main.touch._jump, main.touch._stop, main.touch._base, main.hud.upgrade].map(func(c: Control) -> Rect2: return c.get_global_rect())
		var free: bool = all.all(func(a: Rect2) -> bool: return glass.encloses(a) and not taken.any(func(b: Rect2) -> bool: return a.intersects(b)))
		ok(free and all[0].size.x * s.y / glass.size.y >= 42.0, "%s: the slots are on the glass, clear of every other button, %.0f pixels wide" % [s, all[0].size.x * s.y / glass.size.y])
	var yaw: float = r.yaw
	var there: Vector2 = main.hud.bar.slots["vacuum"].get_global_rect().get_center()
	finger(0, there, true)
	await ticks(2)
	finger(0, there, false)
	await ticks(3)
	ok(r.held == "vacuum" and r.yaw == yaw, "a thumb on the third slot takes it, and turns nothing")
	there = main.hud.bar.slots["rocket"].get_global_rect().get_center()
	finger(0, there, true)
	await ticks(2)
	finger(0, there, false)
	await ticks(3)
	ok(r.held == "vacuum", "one on a locked slot does not")
	main.set_paused(true)
	await click_key(KEY_1)
	ok(not main.hud.bar.visible, "the slots are away while the game is paused")
	main.set_paused(false)
	await ticks(3)
	ok(r.held == "vacuum", "a number pressed on the pause screen changes nothing")

func qa() -> void:
	var r: RefCounted = main.rules
	r.tools = {"rake": true}
	r.held = "rake"
	r.cents = 4321
	r.tick = 90000                                  # an old run: its ticks are far beyond those of the next
	r._tell("harvested", {"plant": r.field.hp.find(100), "first": r.field.hp.find(100), "of": 1, "by": "hand", "yaw": 0.0})
	await ticks(3)
	main.save()
	var mine := Save._text(Save.slot_path(1))
	ok(mine != "" and not r.qa, "the player's own game is saved")
	main._deaf_until = r.tick + main.DEAF_AFTER_CATCH      # as a pointer that was taken at this tick of a long game leaves it
	main.set_qa(true)
	await ticks(3)
	ok(r.qa and r.tools.is_empty() and r.cents == 0 and r.tick < 10, "QA access is a game of its own, from the beginning")
	ok(main._deaf_until <= r.tick + main.DEAF_AFTER_CATCH, "and the mouse turns the head in it at once: the ticks in which it was not heard were the other game's (it was deaf until tick %d)" % main._deaf_until)
	ok(main.hud.corn_icon.scale.x <= 1.36, "nothing on the glass remembers the other run")
	await click_key(KEY_5)
	ok(r.held == "rocket" and r.tools.is_empty() and r.cents == 0, "every tool can be held in it, and none is owned or paid by that")
	before(r, "gun")
	r.cents = 200000
	await ticks(1)
	press(r)
	ok(r.owns("gun") and r.cents == 200000 and r.gifts == {"gun": true}, "what is picked up in it is picked up as in the demo: for nothing, and its money is its own")
	main.save()
	ok(Save._text(Save.slot_path(1)) == mine and Save._text(Save.slot_path(1, true)) != "", "it is saved beside the player's game, which has not changed by a letter")
	main.set_qa(false)
	await ticks(2)
	ok(not r.qa and r.tools == {"rake": true} and r.held == "rake" and r.cents == 4321, "and leads back to it as it was")
	await click_key(KEY_5)
	ok(r.held == "rake", "where the rocket is locked again")
	Save.clear(Save.slot_path(1, true))
