extends "res://tests/test_controls.gd"
## Step 19: the title. Each time the game is opened it stands there first: nothing runs, nothing is written, no hand reaches the world. The large
## button leads in: Play on a new farm, Continue on a saved one, which is then exactly what it was. A new farm from here needs the button held.
const Save := preload("res://src/save.gd")

func seconds(s: float) -> void:
	await create_timer(s).timeout

func open() -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	main = load("res://scenes/main.tscn").instantiate()      # as a player opens it: no fixture here
	root.add_child(main)
	await ticks(3)

func at_of(c: Control) -> Vector2:
	return root.get_final_transform() * c.get_global_rect().get_center()

func run() -> void:
	Save.clear(Save.PATH)
	for n in range(1, 12):
		if FileAccess.file_exists(Save._kept(Save.PATH, n)):
			DirAccess.remove_absolute(Save._kept(Save.PATH, n))
	await clean()
	await saved()
	await anew()
	await settings_and_back()
	await shapes()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s title (%d checks)" % ["PASS" if failures == 0 and checks >= 31 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 31 else 99)

func clean() -> void:
	await open()
	var r: RefCounted = main.rules
	main.Words.lang = "en"
	ok(main.titled and main.title.visible and main.title.words() == "Play" and not main.title.again.visible, "opened with no save: the title, with Play and no new-farm button")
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
	ok(Save._text(Save.PATH) == "" and Save._text(Save.PATH + Save.BEFORE) == "", "put away, out of focus, asked to save: no save is written from the title")
	await open()
	ok(main.titled and main.title.words() == "Play", "opened again (a page loaded again): the title again, still with Play")
	main.Words.lang = "ko"
	ok(main.title.words() == "시작", "in Korean: 시작")
	main.Words.lang = "en"
	mouse(true, at_of(main.title.play))
	await ticks(1)
	ok(main.titled, "the button down is not yet in")
	mouse(false, at_of(main.title.play))
	await ticks(3)
	r = main.rules
	ok(not main.titled and not main.title.visible and main.hud.visible and not main.paused and not main.touch.visible, "let go on it: into the game, with no thumbs' buttons for a mouse (that the pointer is caught: tests/play.sh first_sale, where there is one)")
	await ticks(30)
	ok(r.tick > 20 and r.struck_at < 0 and not main._holds and r.guide == 0 and main.hud.guide.visible, "time runs, the click that led in struck nothing, and the first run asks for its first")

## A farm in the middle of everything, saved; opened again: Continue, and it is that farm to the tick.
func saved() -> void:
	var r: RefCounted = main.rules
	r.pos = Vector3(float(r.data["machine"]["x"]), 0, float(r.data["machine"]["z"]) + 1.6)
	r.corn = 37
	r.harvested = 40
	r.struck_at = 5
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
	var kept := Save._text(Save.PATH)
	var was := {"tick": r.tick, "pos": r.pos, "yaw": r.yaw, "pitch": r.pitch, "corn": r.corn, "hopper": r.hopper, "popping": r.popping, "until": r.popping_until, "cents": r.cents, "tools": r.tools.duplicate(), "gifts": r.gifts.duplicate(), "held": r.held, "guide": r.guide, "hp": r.field.hp.duplicate()}
	ok(r.owns("vacuum") and r.popping_until > r.tick and r.guide == 3 and r.hopper > 0, "a farm with a batch in the pot, corn waiting, a tool picked up and the first run at its fourth")
	await open()
	r = main.rules
	ok(main.titled and main.title.words() == "Continue" and main.title.again.visible and main.title.again.position.x < 200.0, "opened again: Continue, and small in the corner a new farm")
	await ticks(200)
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	ok(Save._text(Save.PATH) == kept and r.tick == was["tick"] and r.popping_until == was["until"], "three seconds on the title: the save is the same to the letter, the tick and the pot stand")
	finger(3, at_of(main.title.play) / root.get_final_transform().get_scale(), true)
	await ticks(2)
	finger(3, at_of(main.title.play) / root.get_final_transform().get_scale(), false)
	await ticks(2)
	ok(not main.titled and main.touch.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not main.touch.harvest and main.touch._job.is_empty(), "a finger on Continue: in, with the thumbs' buttons, no pointer caught and no finger left on a button")
	var now := {"tick": r.tick - 2, "pos": r.pos, "yaw": r.yaw, "pitch": r.pitch, "corn": r.corn, "hopper": r.hopper, "popping": r.popping, "until": r.popping_until, "cents": r.cents, "tools": r.tools, "gifts": r.gifts, "held": r.held, "guide": r.guide, "hp": r.field.hp}
	var off: Array = was.keys().filter(func(k: String) -> bool: return k != "tick" and now[k] != was[k])
	ok(off.is_empty() and absi(now["tick"] - int(was["tick"])) <= 2, "the farm is what it was: place, head, bags, the pot and when it ends, money, tools, the first run, every plant (differs: %s)" % [off])
	ok(main.settings.look == 1.7 and main.settings.loud == 0.4, "and the settings are the player's")
	await ticks(int(was["until"]) - r.tick + 2)
	ok(r.made >= 1, "the batch that was in the pot ends when it was due")
	main.touch.visible = false

func anew() -> void:
	main.save()
	var kept := Save._text(Save.PATH)
	await open()
	var b: Button = main.title.again
	mouse(true, at_of(b))
	await ticks(4)
	mouse(false, at_of(b))
	await ticks(4)
	ok(main.titled and Save._text(Save.PATH) == kept, "a click on the new farm does nothing")
	mouse(true, at_of(b))
	await seconds(2.4)
	mouse(false, at_of(b))
	await seconds(0.3)
	ok(main.titled and main.title._held == 0.0 and Save._text(Save.PATH) == kept and main.rules.cents == 4321, "held for two seconds and a half and let go: nothing, and what was held is forgotten")
	mouse(true, at_of(b))
	await seconds(3.3)
	mouse(false, at_of(b))
	await ticks(3)
	ok(not main.titled and main.rules.cents == 0 and main.rules.tools.is_empty() and main.rules.guide == 0 and main.rules.tick < 60, "held for three: a new farm, and in it")
	ok(Save._text(Save._kept(Save.PATH, 1)) == kept, "the old farm is kept beside it, to the letter")

func settings_and_back() -> void:
	main.save()
	await open()
	mouse(true, at_of(main.title.gear))
	mouse(false, at_of(main.title.gear))
	await ticks(3)
	ok(main.titled and main.paused and main.sheet.visible and main.sheet.get_index() > main.title.get_index() and not main.hud.visible, "the small wheel opens the settings over the title")
	main.settings.look = 2.2
	main.sheet.changed.emit()
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	ok(main.titled and not main.paused and not main.sheet.visible and main.title.visible and main.rules.tick < 60 and not main.hud.visible, "Escape closes them: the title again, and no tick has passed")
	var again: RefCounted = main.Settings.new()
	again.read()
	ok(again.look == 2.2, "what was set is kept")
	main.set_paused(true)
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok(main.titled and not main.paused, "Android's Back on the settings leads back to the title")
	key(KEY_ENTER, true)
	key(KEY_ENTER, false)
	await ticks(3)
	ok(not main.titled, "Enter is the large button")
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

## On four shapes of glass: the name and the buttons are on the glass, none on another, the large one large enough for a thumb.
func shapes() -> void:
	main.save()
	await open()
	for size: Vector2i in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = size
		await ticks(3)
		var t: Control = main.title
		var room := Rect2(Vector2.ZERO, t.size)
		var all: Array = [t.play.get_rect(), t.gear.get_rect(), t.again.get_rect()]
		var apart := true
		for a in all.size():
			for b in a:
				apart = apart and not (all[a] as Rect2).grow(10.0).intersects(all[b])
		var px: Vector2 = t.play.size * root.get_final_transform().get_scale()
		ok(all.all(func(x: Rect2) -> bool: return room.encloses(x)) and apart and px.x >= 180.0 and px.y >= 44.0 and t.play.position.y > t.size.y * 0.45, "%s: the three buttons are on the glass and apart, and the large one is %d by %d px, in the lower half" % [size, px.x, px.y])
	root.size = Vector2i(1280, 720)
	await ticks(3)
	main.titled = false                                # so that leaving writes what a player's leaving would
