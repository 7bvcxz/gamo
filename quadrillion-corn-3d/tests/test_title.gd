extends "res://tests/test_controls.gd"
## Step 19 with the owner's word of 2026-12-29 (#252, #255): the title and the three saves. Each time the game is opened it stands on the title: nothing
## runs, nothing is written, no hand reaches the world. With no save that can be gone on with the menu is New Game, Settings, Exit; with one, Continue
## before them. Both open the three saves. Each save is a farm of its own; only the one that is played is ever written; one that is taken is begun anew
## only after a yes, and what was in it stays beside it; the one save of the builds before is moved into a slot once; a save that can not be read is not
## gone on with and harms no other.
const Save := preload("res://src/save.gd")
const WANT := 127

func seconds(s: float) -> void:
	await create_timer(s).timeout

func open() -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	main = load("res://scenes/main.tscn").instantiate()      # as a player opens it: no fixture here
	main.quits = false                                       # FIXTURE: Exit is pressed here, and the test goes on after it
	root.add_child(main)
	main.Words.lang = "en"
	await ticks(3)

func at_of(c: Control) -> Vector2:
	return root.get_final_transform() * c.get_global_rect().get_center()

func click(c: Control) -> void:
	mouse(true, at_of(c))
	await ticks(1)
	mouse(false, at_of(c))
	await ticks(3)

func tap(c: Control) -> void:
	var at := at_of(c) / root.get_final_transform().get_scale()
	finger(3, at, true)
	await ticks(2)
	finger(3, at, false)
	await ticks(3)

func enter_key() -> void:
	key(KEY_ENTER, true)
	key(KEY_ENTER, false)
	await ticks(3)

## Every save of the game on the disk, with what was put beside them. The settings stay.
func files() -> Array:
	var out := []
	for f: String in DirAccess.get_files_at("user://"):
		if f.begins_with("quadrillion-corn-3d_") and not f.contains("settings"):
			out.append(f)
	out.sort()
	return out

func wipe() -> void:
	for f: String in files():
		DirAccess.remove_absolute("user://" + f)
	Save._stuck.clear()

func text(n: int) -> String:
	return Save._text(Save.slot_path(n))

func texts() -> Array:
	return [text(1), text(2), text(3)]

func shown() -> String:
	var t: Control = main.title
	var list: Array = []
	for w: String in t.MENU:
		if (t.buttons[w] as Button).visible:
			list.append(w)
	list.sort_custom(func(a: String, b: String) -> bool: return (t.buttons[a] as Button).position.y < (t.buttons[b] as Button).position.y)
	return ",".join(list)

func kinds() -> String:
	return ",".join(main.title.slots.map(func(s: Dictionary) -> String: return s["is"]))

## A save as a build before 0.1.9 wrote it: it does not say when.
func old(cents: int) -> String:
	var r: RefCounted = main.Rules.new()
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 5)
	r.cents = cents
	r.tick = 600 + cents
	Save.write(r.to_save(), "user://quadrillion-corn-3d_tmp.json")
	var out := Save._text("user://quadrillion-corn-3d_tmp.json").replace("\"at\":0,", "")
	Save.clear("user://quadrillion-corn-3d_tmp.json")
	return out

func put(n: int, cents: int, at: int) -> void:
	var r: RefCounted = main.Rules.new()
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 5)
	r.cents = cents
	r.tick = 600 + cents
	Save.write(r.to_save(), Save.slot_path(n), at)

func run() -> void:
	wipe()
	await clean()
	await first_save()
	await three()
	await replace()
	await moved_in()
	await bad()
	await qa()
	await settings_and_back()
	await shapes()
	main.queue_free()
	wipe()
	await create_timer(0.4).timeout
	print("%s title (%d checks)" % ["PASS" if failures == 0 and checks >= WANT else "FAILED", checks])
	quit(mini(failures, 100) if checks >= WANT else 99)

func clean() -> void:
	await open()
	var r: RefCounted = main.rules
	var t: Control = main.title
	ok(main.titled and t.visible and t.state == "menu" and shown() == "new_game,settings,exit" and main.slot == 0, "opened with no save: the title, with exactly New Game, Settings, Exit, in this order (%s)" % shown())
	ok(not main.hud.visible and not main.touch.visible and not main.sheet.visible and not main.tree.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "nothing of the game's glass is up, and the pointer is free")
	await ticks(120)
	mouse(true, Vector2(640, 200))
	mouse(false, Vector2(640, 200))
	key(KEY_W, true)
	key(KEY_F, true)
	finger(0, Vector2(200, 500), true)
	drag(0, Vector2(200, 420), Vector2(0, -80))
	await ticks(60)
	key(KEY_W, false)
	key(KEY_F, false)
	finger(0, Vector2(200, 420), false)
	ok(r.tick == 0 and r.pos == Vector3(float(r.data["spawn"]["x"]), 0, float(r.data["spawn"]["z"])) and r.struck_at < 0 and r.yaw == 0.0 and not main.touch.visible and main.titled, "three seconds, a click on the picture, W and F held and a finger dragged: no tick, no step, no blow, no thumbs' buttons")
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	main.save()
	ok(files().is_empty(), "put away, out of focus, asked to save: nothing is written from the title (%s)" % [files()])
	await click(t.buttons["new_game"])
	ok(main.titled and t.state == "new" and t.cards.all(func(c: Button) -> bool: return c.visible and not c.disabled) and t.cards.size() == 3 and kinds() == "empty,empty,empty", "New Game opens exactly three saves, all empty")
	ok(files().is_empty(), "opening the list of saves writes nothing")
	await click(t.back)
	ok(t.state == "menu" and files().is_empty(), "the arrow leads back to the menu, and still nothing is written")
	await open()
	t = main.title
	ok(main.titled and shown() == "new_game,settings,exit", "opened again (a page loaded again): the title again, still without Continue")
	main.Words.lang = "ko"
	ok(MENU_KO == Array(t.MENU).map(func(w: String) -> String: return main.Words.say(w)), "in Korean: 이어하기, 새 게임, 설정, 종료")
	main.Words.lang = "en"
	await click(t.buttons["new_game"])
	mouse(true, at_of(t.cards[0]))
	await ticks(1)
	ok(main.titled and files().is_empty(), "the button down on the first save is not yet in")
	mouse(false, at_of(t.cards[0]))
	await ticks(3)
	r = main.rules
	ok(not main.titled and not t.visible and main.hud.visible and not main.paused and not main.touch.visible and main.slot == 1, "let go on it: into the game in save 1, with no thumbs' buttons for a mouse")
	ok(text(1) != "" and text(2) == "" and text(3) == "" and Save.peek(Save.slot_path(1))["at"] > 1700000000, "the save is this farm's from its first moment, it says when, and the other two are empty")
	await ticks(30)
	ok(r.tick > 20 and r.struck_at < 0 and not main._holds and r.guide == 0 and main.hud.guide.visible, "time runs, the click that led in struck nothing, and the first run asks for its first")

const MENU_KO := ["이어하기", "새 게임", "설정", "종료"]

## A farm in the middle of everything, saved; opened again: Continue, and it is that farm to the tick.
func first_save() -> void:
	var r: RefCounted = main.rules
	r.pos = Vector3(float(r.data["machine"]["x"]), 0, float(r.data["machine"]["z"]) + 1.6)
	r.corn = 37
	r.harvested = 40
	r.landed_at = 5
	await ticks(40)                                  # thirty go in, three pots... one pops, the rest waits
	var s: Vector2 = r.stand(r.tool("vacuum"))
	r.pos = Vector3(s.x, 0, s.y - 1.6)
	r.yaw = PI
	r.pitch = 0.0
	await ticks(2)
	key(KEY_F, true)
	await ticks(2)
	key(KEY_F, false)
	r.cents = 4321
	r.yaw = 2.5
	r.pitch = -0.2
	main.settings.look = 1.7
	main.settings.loud = 0.4
	main._settings_changed()
	await ticks(3)
	main.save()
	var kept := text(1)
	var was := {"tick": r.tick, "pos": r.pos, "yaw": r.yaw, "pitch": r.pitch, "corn": r.corn, "hopper": r.hopper, "popping": r.popping, "until": r.popping_until, "cents": r.cents, "tools": r.tools.duplicate(), "gifts": r.gifts.duplicate(), "held": r.held, "guide": r.guide, "hp": r.field.hp.duplicate()}
	ok(r.owns("vacuum") and r.popping_until > r.tick and r.guide == 3 and r.hopper > 0, "a farm with a batch in the pot, corn waiting, a tool picked up and the first run at its fourth")
	await open()
	r = main.rules
	var t: Control = main.title
	ok(main.titled and shown() == "continue,new_game,settings,exit" and main.slot == 0, "opened again: exactly Continue, New Game, Settings, Exit, in this order (%s)" % shown())
	await ticks(200)
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	ok(text(1) == kept and r.tick == was["tick"] and r.popping_until == was["until"], "three seconds on the title: the save is the same to the letter, and behind the title its tick and its pot stand")
	await click(t.buttons["continue"])
	ok(t.state == "continue" and not t.cards[0].disabled and t.cards[1].disabled and t.cards[2].disabled and t.recent() == 1 and kinds() == "good,empty,empty", "Continue opens the three saves: the one that is taken can be pressed and is marked as the last played, the empty ones can not")
	await click(t.cards[1])
	await tap(t.cards[2])
	ok(main.titled and t.state == "continue" and text(2) == "" and text(3) == "", "a click and a finger on an empty one do nothing")
	await tap(t.cards[0])
	ok(not main.titled and main.slot == 1 and main.touch.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not main.touch.harvest and main.touch._job.is_empty(), "a finger on the save: in, with the thumbs' buttons, no pointer caught and no finger left on a button")
	r = main.rules
	var now := {"tick": r.tick - 3, "pos": r.pos, "yaw": r.yaw, "pitch": r.pitch, "corn": r.corn, "hopper": r.hopper, "popping": r.popping, "until": r.popping_until, "cents": r.cents, "tools": r.tools, "gifts": r.gifts, "held": r.held, "guide": r.guide, "hp": r.field.hp}
	var off: Array = was.keys().filter(func(k: String) -> bool: return k != "tick" and now[k] != was[k])
	ok(off.is_empty() and absi(now["tick"] - int(was["tick"])) <= 2, "the farm is what it was: place, head, bags, the pot and when it ends, money, tools, the first run, every plant (differs: %s)" % [off])
	ok(text(1) == kept, "going on writes nothing by itself: the save and the one before it are as they were")
	ok(main.settings.look == 1.7 and main.settings.loud == 0.4, "and the settings are the player's")
	await ticks(int(was["until"]) - r.tick + 2)
	ok(r.made >= 1, "the batch that was in the pot ends when it was due")
	main.touch.visible = false
	# out by the pause screen's door, and the program opened again
	main.set_paused(true)
	await ticks(2)
	ok(main.sheet._out.visible and main.sheet._again.visible, "the pause screen has a door to the title")
	var at_tick: int = r.tick
	await click(main.sheet._out)
	ok(main.titled and main.title.state == "menu" and not main.paused and not main.sheet.visible and main.slot == 0 and shown() == "continue,new_game,settings,exit", "the door: the title, with Continue")
	ok(int(Save.peek(Save.slot_path(1))["rules"]["tick"]) == at_tick and int(Save.peek(Save.slot_path(1))["rules"]["made"]) >= 1, "and the farm was saved on the way out, to the tick")
	await click(main.title.buttons["exit"])
	ok(main.left, "Exit is there with a save too, and is heard")
	await open()
	await enter_key()
	ok(main.titled and main.title.state == "continue", "Enter is the first of the menu: Continue")
	await enter_key()
	ok(not main.titled and main.slot == 1 and main.rules.tick - at_tick <= 4 and main.rules.cents == 4321 and not main.touch.visible, "Enter again takes the save played last: the farm as it was left, nothing lost")

## Three farms, each its own. Only the one that is played is written.
func three() -> void:
	main.to_title()
	await ticks(2)
	var t: Control = main.title
	await click(t.buttons["new_game"])
	ok(kinds() == "good,empty,empty" and not t.cards[0].disabled, "New Game shows the save that is taken as taken")
	await click(t.cards[1])
	var r: RefCounted = main.rules
	ok(not main.titled and main.slot == 2 and r.cents == 0 and r.tick < 10 and r.tools.is_empty() and r.guide == 0, "the second, empty: a new farm at once, with no question")
	r.cents = 222
	r.harvested = 5
	r.corn = 5
	r.guide = 2
	r.pos = Vector3(1.4, 0, 1.2)
	await ticks(5)
	main.to_title()
	await ticks(2)
	await click(t.buttons["new_game"])
	await click(t.cards[2])
	r = main.rules
	ok(main.slot == 3 and r.cents == 0, "the third, empty: another new farm")
	r.cents = 33333
	r.harvested = 900
	r.guide = 5
	r.tools["rake"] = true
	r.held = "rake"
	await ticks(5)
	main.to_title()
	await ticks(2)
	var all := texts()
	var of: Array = [1, 2, 3].map(func(n: int) -> Array:
		var p: Dictionary = Save.peek(Save.slot_path(n))["rules"]
		return [int(p["cents"]), int(p["harvested"]), int(p["guide"]), p["held"]])
	ok(of == [[4321, 40, 3, "vacuum"], [222, 5, 2, "hand"], [33333, 900, 5, "rake"]], "three saves, three farms: money, plants cut, the first run and the tool in the hand each their own (%s)" % [of])
	await click(t.buttons["continue"])
	ok(kinds() == "good,good,good" and t.cards.all(func(c: Button) -> bool: return not c.disabled), "Continue: all three can be gone on with")
	await click(t.cards[1])
	r = main.rules
	ok(main.slot == 2 and r.cents == 222 and r.guide == 2 and r.pos.distance_to(Vector3(1.4, 0, 1.2)) < 0.5, "the second is the second farm, where it was left")
	r.cents = 250
	await ticks(main.SAVE_EVERY + 5)
	ok(text(2) != all[1] and int(Save.peek(Save.slot_path(2))["rules"]["cents"]) == 250 and text(1) == all[0] and text(3) == all[2], "the save that writes itself every ten seconds wrote the second, and the first and the third are the same to the letter")
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	ok(text(1) == all[0] and text(3) == all[2], "nor does putting the game away write another's")
	main.to_title()
	await ticks(2)
	await click(t.buttons["continue"])
	await click(t.cards[2])
	ok(main.slot == 3 and main.rules.cents == 33333 and main.rules.held == "rake", "then the third: its own")
	main.to_title()
	await ticks(2)
	await click(t.buttons["continue"])
	await click(t.cards[0])
	ok(main.slot == 1 and main.rules.cents == 4321 and main.rules.owns("vacuum"), "then the first: its own")
	main.to_title()
	await ticks(2)
	put(3, 33333, int(Time.get_unix_time_from_system()) + 500)
	await open()
	t = main.title
	ok(t.recent() == 3 and main.rules.cents == 33333, "the save that was written last is the one marked, and its farm is behind the title")
	await enter_key()
	await enter_key()
	ok(main.slot == 3 and main.rules.cents == 33333, "and Enter, Enter goes on with it")

## A save that is taken is begun anew only after a yes that names it; what was in it stays beside it; the other two are not touched.
func replace() -> void:
	main.to_title()
	await ticks(2)
	var t: Control = main.title
	var all := texts()
	await click(t.buttons["new_game"])
	await click(t.cards[1])
	ok(main.titled and t.state == "confirm" and t.asked == 2 and t.yes.visible and t.no.visible and texts() == all, "New Game on the second, which is taken: a question that names it, and nothing is written")
	await click(t.cards[0])
	await click(t.cards[1])
	ok(t.state == "confirm" and t.asked == 2 and main.titled, "while it is asked the saves can not be pressed")
	await click(t.no)
	ok(main.titled and t.state == "new" and t.asked == 0 and texts() == all, "Cancel: back to the three saves, all as they were to the letter")
	await click(t.cards[1])
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(2)
	ok(main.titled and t.state == "new" and texts() == all, "Escape is Cancel")
	await enter_key()
	ok(main.titled and t.state == "new" and texts() == all, "with no empty save Enter begins nothing: a save is never begun anew by Enter alone")
	await click(t.cards[1])
	await click(t.yes)
	var r: RefCounted = main.rules
	ok(not main.titled and main.slot == 2 and r.cents == 0 and r.tick < 10 and r.guide == 0, "the yes: a new farm in the second")
	ok(Save._text(Save._kept(Save.slot_path(2), 1)) == all[1] and text(2) != all[1] and text(2) != "", "what was in it is kept beside it, to the letter")
	ok(text(1) == all[0] and text(3) == all[2], "and the first and the third are the same to the letter")

## The one save of the builds before there were slots.
func moved_in() -> void:
	main.to_title()
	await ticks(2)
	wipe()
	var before := old(111)
	var last := old(777)
	Save._keep(Save.PATH, last)
	Save._keep(Save.PATH + Save.BEFORE, before)
	await open()
	var t: Control = main.title
	ok(text(1) == last and Save._text(Save.slot_path(1) + Save.BEFORE) == before and text(2) == "" and text(3) == "", "a save of 0.1.8 and the one before it: both are in the first slot, to the letter, and in no other")
	ok(Save._text(Save.PATH) == "" and Save._text(Save.PATH + Save.BEFORE) == "" and Save._text(Save._kept(Save.PATH, 1)) == last, "its old place is empty, and it lies beside its old place")
	ok(shown() == "continue,new_game,settings,exit" and kinds() == "good,empty,empty" and main.rules.cents == 777, "the title offers it: Continue")
	var listed := files()
	await open()
	ok(files() == listed and text(1) == last and text(2) == "", "opened again: nothing moves a second time")
	await enter_key()
	await enter_key()
	ok(main.slot == 1 and main.rules.cents == 777 and main.rules.tick >= 1377, "and it is gone on with as it was")
	main.to_title()
	await ticks(2)
	# the game ended between the copy and the leaving
	wipe()
	Save._keep(Save.PATH, last)
	Save._keep(Save.slot_path(1), last)
	await open()
	ok(text(1) == last and text(2) == "" and text(3) == "" and Save._text(Save.PATH) == "", "copied, but not yet gone from its old place: it is not copied into a second slot")
	# an older build of the game wrote its one save again, beside slots that are taken
	wipe()
	put(1, 5, 100)
	Save._keep(Save.PATH, last)
	await open()
	ok(int(Save.peek(Save.slot_path(1))["rules"]["cents"]) == 5 and text(2) == last and text(3) == "", "beside a first slot that is taken it goes into the second, and the first is not touched")
	wipe()
	put(1, 5, 100)
	put(2, 6, 200)
	put(3, 7, 300)
	var all := texts()
	Save._keep(Save.PATH, last)
	await open()
	ok(texts() == all and Save._text(Save.PATH) == last, "beside three that are taken it stays where it is, and none of the three is written over")

## A save that can not be read is not gone on with, and harms no other.
func bad() -> void:
	wipe()
	put(1, 5, 100)
	put(3, 7, 300)
	Save._keep(Save.slot_path(2), "{\"schema\":4,\"rules\":{\"cents\":")
	var all := texts()
	await open()
	var t: Control = main.title
	ok(kinds() == "good,broken,good" and shown() == "continue,new_game,settings,exit" and texts() == all, "a broken second save: it is shown as what it is, the other two as theirs, and looking moves nothing")
	await click(t.buttons["continue"])
	await click(t.cards[1])
	ok(main.titled and t.cards[1].disabled and not t.cards[0].disabled and not t.cards[2].disabled and texts() == all, "it can not be gone on with; the other two can")
	await click(t.cards[2])
	ok(main.slot == 3 and main.rules.cents == 7 and text(2) == all[1] and text(1) == all[0], "the third goes on, and the broken one and the first lie as they lay")
	main.to_title()
	await ticks(2)
	await click(t.buttons["new_game"])
	await click(t.cards[1])
	ok(t.state == "confirm" and t.asked == 2, "to begin in the broken one, a yes is asked: something is in it")
	await click(t.yes)
	ok(main.slot == 2 and Save._text(Save._kept(Save.slot_path(2), 1)) == all[1] and text(1) == all[0], "after the yes it is put beside the new farm, to the letter, not thrown away")
	main.to_title()
	await ticks(2)
	wipe()
	Save._keep(Save.slot_path(1), "not a save")
	await open()
	ok(kinds() == "broken,empty,empty" and shown() == "new_game,settings,exit", "only a broken save: no Continue")
	# the save before the last is what a broken one falls back to
	wipe()
	put(1, 41, 100)
	put(1, 42, 200)
	Save._keep(Save.slot_path(1), "torn")
	await open()
	t = main.title
	ok(kinds() == "good,empty,empty" and bool(t.slots[0]["before"]) and shown().begins_with("continue") and text(1) == "torn", "a torn save with a whole one before it: it can be gone on with, and looking moved nothing")
	await enter_key()
	await enter_key()
	ok(main.slot == 1 and main.rules.cents == 41 and Save._text(Save._kept(Save.slot_path(1), 1)) == "torn", "it goes on from the one before, and the torn one is put beside it")
	main.to_title()
	await ticks(2)
	wipe()
	put(1, 9, 50)
	var newer := text(1).replace("\"schema\":%d" % Save.SCHEMA, "\"schema\":99")
	Save.clear(Save.slot_path(1))
	Save._keep(Save.slot_path(1), newer)
	await open()
	ok(kinds() == "other,empty,empty" and shown() == "new_game,settings,exit" and text(1) == newer, "a save of a newer build: not gone on with, and not touched")

## What is done with QA access is beside the player's saves, slot by slot.
func qa() -> void:
	wipe()
	await open()
	await click(main.title.buttons["new_game"])
	await click(main.title.cards[0])
	main.rules.cents = 5
	main.save()
	var mine := text(1)
	main.set_qa(true)
	main.rules.cents = 77
	main.save()
	ok(text(1) == mine and Save._text(Save.slot_path(1, true)) != "" and int(Save.peek(Save.slot_path(1, true))["rules"]["cents"]) == 77, "with QA access the run is saved in a place of its own, and the player's save has not changed by a letter")
	main.set_qa(false)
	ok(main.rules.cents == 5 and not main.rules.qa, "back: the player's own farm")
	main.to_title()
	await ticks(2)
	Save.clear(Save.slot_path(1))
	await open()
	ok(shown() == "new_game,settings,exit" and kinds() == "empty,empty,empty", "a QA run alone is no save of the player's: no Continue")

func settings_and_back() -> void:
	wipe()
	put(1, 5, 100)
	await open()
	var t: Control = main.title
	await click(t.buttons["settings"])
	ok(main.titled and main.paused and main.sheet.visible and main.sheet.get_index() > t.get_index() and not main.hud.visible, "Settings opens the settings over the title")
	ok(not main.sheet._out.visible and not main.sheet._again.visible and not main.sheet._qa.visible, "there they have no door, no new farm and no QA: there is no farm that is played")
	main.settings.look = 2.2
	main.sheet.changed.emit()
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	ok(main.titled and not main.paused and not main.sheet.visible and t.visible and t.state == "menu" and not main.hud.visible, "Escape closes them: the title again")
	var again: RefCounted = main.Settings.new()
	again.read()
	ok(again.look == 2.2, "what was set is kept, for every save")
	main.set_paused(true)
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok(main.titled and not main.paused, "Android's Back on the settings leads back to the title")
	await click(t.buttons["new_game"])
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok(main.titled and t.state == "menu" and not main.left, "and on the three saves back to the menu")
	await click(t.buttons["exit"])
	ok(main.left and main.titled, "Exit is heard (FIXTURE: the test told the program not to end)")
	await enter_key()
	await enter_key()
	ok(not main.titled and main.slot == 1, "Enter, Enter: in")
	main.set_paused(true)
	await ticks(2)
	main._go_on()
	await ticks(2)
	ok(not main.titled and not main.title.visible and not main.paused, "the pause screen of the game is not the title: going on leads into the game")
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await ticks(3)
	ok(not main.titled and not main.title.visible, "nor does putting the game away and coming back bring the title")
	main.settings.look = 1.0
	main._settings_changed()
	# with keys alone: an arrow finds the first button, the arrows walk on to every other thing on the page, Enter presses, left and right move a slider
	main.set_paused(true)
	await ticks(2)
	var sheet: Control = main.sheet
	ok(root.gui_get_focus_owner() == null, "the page opens with nothing in the focus")
	await tapped(KEY_DOWN)
	ok(root.gui_get_focus_owner() == sheet._play, "an arrow leads to the button that goes on")
	await tapped(KEY_DOWN)
	ok(root.gui_get_focus_owner() == sheet.slider, "the next to the slider under it (%s)" % [root.gui_get_focus_owner()])
	await tapped(KEY_RIGHT)
	ok(main.settings.look > 1.01, "to the right the head turns faster (%.2f)" % main.settings.look)
	await tapped(KEY_LEFT)
	var found := {}
	for i in 60:
		found[root.gui_get_focus_owner()] = true
		await tapped(KEY_TAB)
	var all: Array = [sheet._play, sheet.themes, sheet.slider, sheet._again, sheet._out, sheet._sound, sheet.loud, sheet._music, sheet.music_loud, sheet._sway, sheet._swap] + sheet._keys.values()
	if sheet._qa.visible:                      # only in a build under test, as this is
		all.append(sheet._qa)
	ok(all.all(func(c: Control) -> bool: return found.has(c)) and found.size() == all.size(), "Tab leads to all %d things of the page and to nothing behind it (%d)" % [all.size(), found.size()])
	sheet._music.grab_focus()
	await tapped(KEY_ENTER)
	ok(not main.settings.music, "Enter presses what is in the focus: no music")
	await tapped(KEY_ENTER)
	ok(main.settings.music and main.paused, "and again: music")
	sheet._play.grab_focus()
	var at: Vector3 = main.rules.pos
	await tapped(KEY_SPACE)
	await ticks(20)
	ok(not main.paused and root.gui_get_focus_owner() == null and main.rules.pos.distance_to(at) < 0.05, "Space on the big button goes on, and the player does not jump for it (%s, %s, %s)" % [main.paused, root.gui_get_focus_owner(), main.rules.pos.distance_to(at)])
	# a phone: the settings opened by a finger on the title are a phone's
	main.to_title()
	await ticks(2)
	await tap(main.title.buttons["settings"])
	ok(main.paused and not sheet._grid.visible and sheet._buzz.visible, "opened by a finger on the title: no keys, and the button of the phone's shaking")
	main._go_on()
	await click(main.title.buttons["settings"])
	ok(main.paused and sheet._grid.visible and not sheet._buzz.visible, "opened by a mouse: the keys")
	main._go_on()
	await ticks(2)
	# keys alone get to the settings from the title too
	ok(main.titled and main.title.state == "menu", "the menu")
	await tapped(KEY_ESCAPE)
	ok(main.titled and main.paused and sheet.visible, "Escape on the menu opens the settings")
	await tapped(KEY_ESCAPE)
	ok(main.titled and not main.paused and not sheet.visible and main.title.state == "menu", "and Escape shuts them")
	await tap(main.title.buttons["settings"])
	main._go_on()
	await ticks(2)
	await tapped(KEY_ESCAPE)
	ok(main.paused and sheet._grid.visible and not sheet._buzz.visible, "opened by Escape after a finger had opened them: the keys")
	await tapped(KEY_ESCAPE)
	# an action waits for its key, and the hand goes elsewhere: the next key is not for it
	main.set_paused(true)
	await ticks(2)
	var had: Dictionary = main.settings.keys.duplicate()
	await click(sheet._keys["harvest"])
	ok(sheet.asks == "harvest", "an action asks for its key")
	await click(sheet._sound)
	ok(sheet.asks == "", "a press on something else: it asks no more")
	await click(sheet._sound)
	await tapped(KEY_TAB)
	ok(main.settings.keys == had, "and Tab is not made its key")
	await click(sheet._keys["harvest"])
	await tapped(KEY_G)
	ok(main.settings.keys["harvest"] == KEY_G, "a key that is pressed while it asks is (%s)" % [main.settings.keys["harvest"]])
	await click(sheet._keys["harvest"])
	await tapped(had["harvest"])
	ok(main.settings.keys == had, "and back")
	main._go_on()
	await ticks(2)
	# a key that is held while the game begins or goes on is not the world's until it is pressed anew
	key(KEY_SPACE, true)
	key(had["harvest"], true)
	await ticks(2)
	await enter_key()
	await enter_key()
	ok(not main.titled, "in, with Space and the key of harvesting held since the title")
	ok(await quiet(), "nobody jumps or strikes for them (%.2f m, %d)" % [highest, main.rules.struck_at])
	key(KEY_SPACE, false)
	key(had["harvest"], false)
	await ticks(2)
	main.set_paused(true)
	await ticks(2)
	key(KEY_SPACE, true)
	key(had["harvest"], true)
	await ticks(2)
	await tapped(KEY_ESCAPE)
	ok(not main.paused and await quiet(), "nor for keys that went down on the pause page (%.2f m)" % highest)
	key(KEY_SPACE, false)
	key(had["harvest"], false)
	await ticks(2)
	main.rules.struck_at = -1000
	key(KEY_SPACE, true)
	key(had["harvest"], true)
	await quiet()
	ok(highest > 0.3 and main.rules.struck_at > 0, "pressed anew they do both (%.2f m, %d)" % [highest, main.rules.struck_at])
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)      # the window is left with them held, and they are let go elsewhere
	await ticks(60)
	main.rules.struck_at = -1000
	ok(await quiet(), "and not when the window was left with them (%.2f m)" % highest)
	key(KEY_SPACE, false)
	key(had["harvest"], false)
	await ticks(2)

var highest := 0.0
## Forty ticks before a plant that can be reached: nobody left the ground and nobody struck.
func quiet() -> bool:
	highest = 0.0
	var r: RefCounted = main.rules
	for id: int in r.field.cells_of(r.pen_field()):      # FIXTURE: before the first plant that stands, a step to the south of it
		if r.field.hp[id] > 0:
			var c: Vector2 = r.field.centre(id)
			r.pos = Vector3(c.x, r.ground(Vector2(c.x, c.y + 0.9)) if r.has_method("ground") else r.pos.y, c.y + 0.9)
			r.yaw = 0.0
			r.pitch = -0.1
			break
	ok(not r.targets().is_empty(), "a plant is in reach")
	var from: float = r.pos.y
	var struck: int = r.struck_at
	for i in 40:
		await ticks(1)
		highest = maxf(highest, main.rules.pos.y - from)
	return highest < 0.05 and main.rules.struck_at == struck

func tapped(code: Key) -> void:
	key(code, true)
	await ticks(2)
	key(code, false)
	await ticks(2)

## On five shapes of glass, on each page: every button is on the glass, none on another, and large enough for a thumb.
func shapes() -> void:
	wipe()
	put(1, 123456, 100)
	put(2, 5, 200)
	await open()
	var t: Control = main.title
	for size: Vector2i in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(2340, 1080)]:
		root.size = size
		await ticks(3)
		for page: String in ["menu", "new", "continue", "confirm"]:
			t.asked = 2 if page == "confirm" else 0
			t.state = page
			t.place()
			await ticks(1)
			var room := Rect2(Vector2.ZERO, t.size)
			var all: Array = []
			for b: Button in t.get_children():
				if b.visible:
					all.append(b.get_rect())
			var apart := true
			for a in all.size():
				for b in a:
					apart = apart and not (all[a] as Rect2).grow(6.0).intersects(all[b])
			var least := 1e9
			for x: Rect2 in all:
				least = minf(least, minf(x.size.x, x.size.y) * root.get_final_transform().get_scale().y)
			var count: int = {"menu": 4, "new": 4, "continue": 4, "confirm": 5}[page]
			ok(all.size() == count and all.all(func(x: Rect2) -> bool: return room.encloses(x)) and apart and least >= 40.0, "%s, %s: %d buttons, on the glass and apart, the smallest %d px" % [size, page, all.size(), least])
	t.asked = 0
	t.state = "menu"
	t.place()
	root.size = Vector2i(1280, 720)
	await ticks(3)
