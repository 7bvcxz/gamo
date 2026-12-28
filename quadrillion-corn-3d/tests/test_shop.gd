extends "res://tests/test_controls.gd"
## Step 06: the four tools in the house, what they cost, whose they are, what is in the hand, and that QA access never touches the player's own game.

const Save := preload("res://src/save.gd")
const PRICES := {"hand": 0, "rake": 10000, "vacuum": 50000, "gun": 150000, "rocket": 500000}

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await ticks(3)
	buying()
	holding()
	saving()
	await slots()
	await qa()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s shop (%d checks)" % ["PASS" if failures == 0 and checks >= 54 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 54 else 99)

func fresh(cents := 0) -> RefCounted:
	var r: RefCounted = load("res://src/rules.gd").new()
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 1)
	r.cents = cents
	return r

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
	ok(ids == ["hand", "rake", "vacuum", "gun", "rocket"], "five tools in the order of the slots: %s" % [ids])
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
	r = fresh(1000000)
	r.pos = Vector3(-4.2, 0.0, 5.0)
	r.yaw = PI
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
	var mine := Save._text(Save.PATH)
	ok(mine != "" and not r.qa, "the player's own game is saved")
	main.set_qa(true)
	await ticks(3)
	ok(r.qa and r.tools.is_empty() and r.cents == 0 and r.tick < 10, "QA access is a game of its own, from the beginning")
	ok(main.hud.corn_icon.scale.x <= 1.36, "nothing on the glass remembers the other run")
	await click_key(KEY_5)
	ok(r.held == "rocket" and r.tools.is_empty() and r.cents == 0, "every tool can be held in it, and none is owned or paid by that")
	before(r, "gun")
	r.cents = 200000
	await ticks(1)
	press(r)
	ok(r.owns("gun") and r.cents == 50000, "what is bought in it is bought at its price")
	main.save()
	ok(Save._text(Save.PATH) == mine and Save._text(Save.QA_PATH) != "", "it is saved beside the player's game, which has not changed by a letter")
	main.set_qa(false)
	await ticks(2)
	ok(not r.qa and r.tools == {"rake": true} and r.held == "rake" and r.cents == 4321, "and leads back to it as it was")
	await click_key(KEY_5)
	ok(r.held == "rake", "where the rocket is locked again")
	Save.clear(Save.QA_PATH)
