extends "res://tests/test_theme.gd"
## Step 57 (#290): the page of the nine themes, with real presses of a mouse, a finger and keys. That each says what it is (worn, can be put on, on its way, did
## not come, not made yet); that nothing is put on by looking, and nothing but the setting is written when it is; that no press gets through to the farm or
## the title behind it; the way in and out; the few seconds of music that only sound when they are asked for and never over other music; that it is
## there from the title and in a paused game in the middle of everything, again and again, and each of the three saves is what it was.
const NINE := ["golden_harvest", "midnight_harvest", "neon_corn", "corn_laboratory", "corn_odyssey", "corn_sketchbook", "pure_corn", "monochrome", "tiny_clay_farm"]
const DRAFT := &"midnight_harvest"
const Save := preload("res://src/save.gd")
var lab: Control = null

func run() -> void:
	await what_each_is()
	await by_keys()
	await by_fingers()
	await a_little_music()
	await in_a_game()
	await each_save()
	main = null
	await create_timer(0.3).timeout
	print("%s lab (%d checks)" % ["PASS" if failures == 0 and checks >= 45 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 45 else 99)

## The game's own nine and none of the other test's.
func add_themes() -> void:
	pass

func open_it(titled: bool) -> void:
	await begin(titled)
	lab = main.lab

func press(b: Control) -> void:
	var at := root.get_final_transform() * b.get_global_rect().get_center()
	mouse(true, at)
	await ticks(1)
	mouse(false, at)
	await ticks(3)

func touch_it(b: Control) -> void:
	var at := b.get_global_rect().get_center()
	finger(3, at, true)
	await ticks(2)
	finger(3, at, false)
	await ticks(3)

func type(code: Key) -> void:
	key(code, true)
	await ticks(1)
	key(code, false)
	await ticks(2)

func settings_file() -> Dictionary:
	var t := FileAccess.get_file_as_string(Settings.PATH) if FileAccess.file_exists(Settings.PATH) else ""
	return JSON.parse_string(t) if t != "" else {}

func what_each_is() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	await open_it(true)
	await press(main.title.buttons["settings"])
	ok(main.paused and main.sheet.visible and main.sheet.themes.is_visible_in_tree(), "the settings of the title have a button with the theme that is worn on it")
	await press(main.sheet.themes)
	ok(lab.visible and not main.sheet.visible and main.titled, "it opens the page of themes, in the settings' place")
	ok(lab.cards.keys().map(func(id: StringName) -> String: return String(id)) == NINE and lab.cards.values().all(func(b: Button) -> bool: return b.is_visible_in_tree()), "there are nine")
	ok(main.wardrobe.all.slice(0, 9).map(func(t: Dictionary) -> String: return t["name"]).all(func(n: String) -> bool: return n.length() > 3), "each has its name")
	ok(lab.chosen == &"golden_harvest" and lab.on.disabled and not lab.off.visible, "the one that is worn is the one that is shown large, and it can not be put on again")
	var here: Array = NINE.filter(func(id: String) -> bool: return lab.finished(StringName(id)))
	var pictures: Array = NINE.filter(func(id: String) -> bool: return lab.picture_of(StringName(id)) != null)
	ok(here == pictures and "golden_harvest" in here, "whatever is finished has a picture out of the game, and whatever is not has none that would say it is: %s, %s" % [here, pictures])
	ok(NINE.all(func(id: String) -> bool: return id in here or main.wardrobe.entry(StringName(id)).get("sketch", []).size() == 7), "and a drawing stands for it")
	for i in 200:
		await process_frame
	ok(worn() == &"golden_harvest" and main.wardrobe.fetched == 0 and lab.hears == &"" and not main.music.trying(), "looking at them puts nothing on, fetches nothing and plays nothing")
	for id: String in NINE:
		if id in here or id == String(DRAFT):
			continue
		await press(lab.cards[StringName(id)])
		var shut: bool = lab.chosen == StringName(id) and lab.on.disabled and not lab.hear.visible
		await press(lab.on)
		ok(shut and worn() == &"golden_harvest" and idle(), "%s is not made yet: it is shown, and has no button that would do anything" % id)
	ok(settings_file().is_empty(), "and nothing was written")
	# one with a pack; in a build under test a draft can be tried
	await press(lab.cards[DRAFT])
	ok(not lab.on.disabled and worn() == &"golden_harvest", "a press on a card is no more than a look at it")
	mouse(true, root.get_final_transform() * lab.on.get_global_rect().get_center())
	await process_frame
	mouse(false, root.get_final_transform() * lab.on.get_global_rect().get_center())
	await until(func() -> bool: return main.wardrobe.busy(), 10)
	ok(main.wardrobe.wanted == DRAFT and lab.off.visible, "the button puts it on: it is on its way, and there is one to call it off")
	var parts := []
	while main.wardrobe.busy():
		parts.append(lab.part(DRAFT))
		await process_frame
	ok(worn() == DRAFT and lab.on.disabled and not lab.off.visible and settings_file().get("theme") == String(DRAFT), "it is worn, and is the player's setting")
	var sorted := parts.duplicate()
	sorted.sort()
	ok(parts == sorted and parts.size() > 3 and parts[0] < 0.5 and parts[-1] >= 0.85, "how far it was only ever grew, over %d frames: %s" % [parts.size(), parts.map(func(p: float) -> float: return snappedf(p, 0.01))])
	ok(lab.visible and main.titled and main.paused, "the page is still open")
	await press(lab.cards[&"golden_harvest"])
	await press(lab.on)
	await until(idle)
	ok(worn() == &"golden_harvest" and settings_file().get("theme") == "golden_harvest", "and back to the usual one, at any time")
	# called off
	main.wardrobe._kept = []
	lab.choose(DRAFT)
	lab.on.pressed.emit()
	await process_frame
	var on_its_way: bool = lab.busy(DRAFT) and lab.off.visible
	lab.off.pressed.emit()
	await ticks(20)
	ok(on_its_way and worn() == &"golden_harvest" and idle() and not lab.off.visible and not lab.on.disabled and lab.state(DRAFT) == "", "called off: nothing is on its way, the one before stays, and it can be asked for again")
	# one that does not come
	main.wardrobe._kept = []
	main.wardrobe.folder = "user://nothing_is_here/"
	lab.on.pressed.emit()
	await until(idle)
	ok(worn() == &"golden_harvest" and lab.state(DRAFT) == "failed" and not lab.on.disabled and settings_file().get("theme") == "golden_harvest", "one that does not come says so, leaves what is worn, and can be asked for once more")
	main.wardrobe.folder = ""
	lab.on.pressed.emit()
	await until(idle)
	ok(worn() == DRAFT, "and then it comes")
	main.wardrobe.wear(&"golden_harvest")
	await until(idle)
	# the player's own did not come at the start: they can take the usual one for good, and they can while theirs is on its way
	main.wardrobe._kept = []
	main.settings.theme = DRAFT
	main.settings.write()
	lab.choose(&"golden_harvest")
	lab._place()
	ok(not lab.on.disabled, "worn only because theirs did not come, the usual one can be taken")
	await press(lab.on)
	ok(settings_file().get("theme") == "golden_harvest" and lab.on.disabled, "and is theirs from now on")
	main.settings.theme = DRAFT
	main.wardrobe.wear(DRAFT)
	await process_frame
	await press(lab.on)
	await ticks(30)
	ok(worn() == &"golden_harvest" and idle() and settings_file().get("theme") == "golden_harvest", "also while theirs is on its way: that one does not come, now or the next time")
	# out again
	await press(lab.back)
	ok(not lab.visible and main.sheet.visible and main.paused, "the cross leads back to the settings")
	await press(main.sheet._play)
	ok(main.titled and not main.paused and main.title.state == "menu", "and those to the title")
	ok(Save.peek(main.slot_path(1))["is"] == "empty", "no farm was begun by any of it")
	await done()

func by_keys() -> void:
	await open_it(true)
	await type(KEY_ESCAPE)
	await type(KEY_DOWN)
	await type(KEY_RIGHT)
	ok(root.gui_get_focus_owner() == main.sheet.themes, "with keys: beside the button that goes on is the themes' (%s)" % [root.gui_get_focus_owner()])
	await type(KEY_ENTER)
	ok(lab.visible, "Enter opens them")
	await type(KEY_RIGHT)
	ok(root.gui_get_focus_owner() == lab.cards[&"golden_harvest"], "the first arrow leads to the one that is worn")
	await type(KEY_RIGHT)
	ok(lab.chosen == DRAFT and worn() == &"golden_harvest", "the next to the one beside it, and it is shown large")
	var seen := {}
	for way: Key in [KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_RIGHT, KEY_UP, KEY_UP, KEY_LEFT]:
		await type(way)
		seen[lab.chosen] = true
	ok(seen.size() >= 7 and lab.chosen == DRAFT, "arrows lead to all of them: %d seen, and back to %s" % [seen.size() + 1, lab.chosen])
	await type(KEY_ENTER)
	ok(root.gui_get_focus_owner() == lab.on and idle(), "Enter on it goes to the button, and puts nothing on yet")
	await type(KEY_ENTER)
	ok(main.wardrobe.wanted == DRAFT, "Enter once more puts it on")
	await until(idle)
	ok(worn() == DRAFT and main.titled and Save.peek(main.slot_path(1))["is"] == "empty", "and none of it was heard by the title behind it")
	await type(KEY_ESCAPE)
	ok(not lab.visible and main.sheet.visible and root.gui_get_focus_owner() == main.sheet.themes, "Escape is one page back, to the button one came from")
	await type(KEY_ESCAPE)
	ok(not main.paused and main.titled, "and once more to the title")
	main.wardrobe.wear(&"golden_harvest")
	await until(idle)
	await done()

func by_fingers() -> void:
	await open_it(true)
	await touch_it(main.title.buttons["settings"])
	ok(main.paused and not main.sheet._grid.visible, "with a finger: the settings of a phone")
	ok([main.sheet._sway, main.sheet._sound, main.sheet._music, main.sheet._buzz, main.sheet.themes].all(func(b: Control) -> bool: return minf(b.size.x, b.size.y) * 360.0 / 720.0 >= 48.0), "its buttons are 48 points and more on a glass 360 high (they were 32)")
	await touch_it(main.sheet.themes)
	await touch_it(lab.cards[&"pure_corn"])
	ok(lab.visible and lab.chosen == &"pure_corn", "a finger shows one")
	var small: Array = (lab.cards.values() + [lab.on, lab.hear, lab.back]).filter(func(b: Button) -> bool: return b.visible and minf(b.size.x, b.size.y) * 0.5 < 38.0)
	ok(small.is_empty(), "nothing on the page is smaller than a finger: %s" % [small])
	main.go_back()
	ok(not lab.visible and main.sheet.visible, "the phone's own Back is one page back")
	main.go_back()
	ok(main.titled and not main.paused, "and once more")
	await done()

func a_little_music() -> void:
	await open_it(true)
	main.settings.music = true
	main.settings.music_loud = 1.0
	main._settings_changed()
	main.set_paused(true)
	main.show_themes(true)
	var m: Node = main.music
	for i in 200:
		await process_frame
	var all_at_most := 0.0
	await press(lab.hear)
	ok(lab.hears == &"golden_harvest" and lab.hears_now and m.trying(), "the headphones play a little of it, once they are pressed")
	for i in 120:
		await process_frame
		var other := 0.0
		for id: String in m.share:
			other = maxf(other, m.level(id))
		all_at_most = maxf(all_at_most, pow(other, 2.0) + pow(sin(m._try_in * PI * 0.5), 2.0))
	ok(m.level("title") < 0.01 and m._try_in == 1.0 and all_at_most < 1.05, "in the place of what sounded, and never over it: %.2f in power at the most" % all_at_most)
	await press(lab.cards[DRAFT])
	ok(lab.hears == &"" and not m.trying(), "another card: no more of it")
	ok(main.wardrobe.fetched == 0, "and the other's was not asked for by that")
	await press(lab.hear)
	await until(func() -> bool: return lab.hears_now)
	ok(m.trying() and m._try.stream.get_length() > 10.0 and not main.wardrobe.is_here(DRAFT), "that one's is a small file of its own: %.1f s, and its pack stays where it is" % m._try.stream.get_length())
	m.try_left = 0.7
	await until(func() -> bool: return not m.trying())
	await ticks(60)
	ok(lab.hears == &"" and m._try == null and m.level("title") > 0.9, "after ten seconds it is over by itself, and what sounded before comes back")
	await press(lab.hear)
	await until(func() -> bool: return lab.hears_now)
	await press(lab.on)
	ok(not m.trying() and lab.hears == &"", "who puts it on hears it no more as a try")
	await until(idle)
	await press(lab.hear)
	await press(lab.back)
	ok(not m.trying() and lab.hears == &"", "nor who leaves the page")
	main.wardrobe._heard = {}
	main.show_themes(true)
	main.wardrobe.folder = "user://nothing_is_here/"
	lab.hear.pressed.emit()
	await ticks(10)
	ok(lab.hears == &"" and not m.trying(), "where it does not come nothing is heard, and the button is as before")
	main.wardrobe.folder = ""
	lab.shut()
	main.settings.music = false
	main._settings_changed()
	main.show_themes(true)
	ok(lab.hear.disabled and m.gain == 0.0, "who has silenced the music is not played any")
	main.wardrobe.wear(&"golden_harvest")
	await until(idle)
	ok(main.settings.music == false and settings_file().get("music") == false and m.gain == 0.0 and m.find_children("*", "AudioStreamPlayer", true, false).all(func(p: AudioStreamPlayer) -> bool: return not p.playing), "and another theme leaves it silent")
	main.settings.music = true
	main._settings_changed()
	await done()

## In the middle of a game: corn on the ground, popcorn in the machine, both robots at work, a rocket in the air.
func in_a_game() -> void:
	await open_it(false)
	var r: RefCounted = main.rules
	r.qa = true
	r.guide = r.asks.size()
	r.cents = 9000000
	r.own_robot()
	r.porter = true
	r.corn = 30
	r.hold("rocket")
	to_corn()
	r.pos.z += 5.0
	r.pitch = 0.3
	key(KEY_F, true)
	for i in 200:
		await physics_frame
		if r.flying.size() == 1 and r.tick > int(r.flying[0]["fired"]) + 4:
			break
	key(KEY_F, false)
	await type(KEY_ESCAPE)
	ok(main.paused and r.flying.size() == 1, "paused with a rocket in the air")
	var before := letters()
	var tick: int = r.tick
	await press(main.sheet.themes)
	ok(lab.visible and lab.chosen == &"golden_harvest", "the pause page has the same button")
	for i in 5:
		await press(lab.cards[[DRAFT, &"golden_harvest"][i % 2]])
		await press(lab.on)
		await until(idle)
	for code: Key in [KEY_W, KEY_F, KEY_SPACE, KEY_2, KEY_M, KEY_TAB, KEY_R]:
		await type(code)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await ticks(5)
	ok(lab.visible and main.paused and main.page == "" and worn() == DRAFT, "five changes, seven keys of the game and a window that was left later the page is still open")
	ok(letters() == before and r.tick == tick and r.flying.size() == 1, "and nothing in the farm is another, not even a tick: the rocket hangs where it was")
	if lab.visible and root.gui_get_focus_owner() != null:
		root.gui_release_focus()
	await type(KEY_ESCAPE)
	await type(KEY_ESCAPE)
	ok(not main.paused and not lab.visible, "Escape and Escape: on with it")
	await ticks(120)
	ok(r.flying.is_empty() and r.harvested > 0 and r.held == "rocket" and r.tick > tick + 100, "the rocket bursts, and cuts %d" % r.harvested)
	ok(main.view.robot != null and main.view.porter != null and worn() == DRAFT, "the robots go on, in the other theme")
	await done()

## The setting goes with the player and not with a save.
func each_save() -> void:
	await open_it(true)
	for n in range(1, 4):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.slot_path(n)))
	main._show_title()
	var was := {}
	for n in range(1, 4):
		main.choose(n, true)
		main.rules.cents = n * 111
		await ticks(20)
		main.to_title()
		was[n] = FileAccess.get_file_as_string(main.slot_path(n))
	main.set_paused(true)
	main.show_themes(true)
	lab.choose(DRAFT)
	lab.on.pressed.emit()
	await until(idle)
	ok(range(1, 4).all(func(n: int) -> bool: return FileAccess.get_file_as_string(main.slot_path(n)) == was[n] and was[n].length() > 100), "put on from the title: the three saves are the same to the letter")
	main._go_on()
	for n in range(1, 4):
		main.choose(n, false)
		ok(worn() == DRAFT and main.rules.cents == n * 111 and not JSON.stringify(main.rules.to_save()).contains("midnight"), "save %d opens in it, with its own money, and knows nothing of it" % n)
		main.to_title()
	await done()
	Look.wear(Dress.of(load(Profile.DEFAULT)))
	main = load("res://scenes/main.tscn").instantiate()
	main.quits = false
	root.add_child(main)
	await until(func() -> bool: return worn() == DRAFT)
	ok(worn() == DRAFT and main.titled, "the next time the game is opened it comes by itself")
	await done()
	Look.wear(Dress.of(load(Profile.DEFAULT)))
	main = load("res://scenes/main.tscn").instantiate()
	main.quits = false
	root.add_child(main)
	await until(func() -> bool: return main.wardrobe.busy(), 30)
	main.title._to("continue")
	main.title.pick(2)
	var at_once: bool = not main.titled
	await until(func() -> bool: return not main.titled)
	ok(not at_once and worn() == DRAFT and main.slot == 2 and main.rules.cents == 222 and idle(), "who goes on in the first moment waits for it that moment, and plays in it")
	var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"theme": "of_a_later_version", "music": false}))
	f.close()
	await done()
	Look.wear(Dress.of(load(Profile.DEFAULT)))
	main = load("res://scenes/main.tscn").instantiate()
	main.quits = false
	root.add_child(main)
	await ticks(20)
	ok(worn() == &"golden_harvest" and idle() and not main.settings.music, "one that this build does not know is the usual one, and the rest of the setting is believed")
	main.show_themes(true)
	ok(not main.lab.visible, "and without the settings under it the page does not open")
	await done()
