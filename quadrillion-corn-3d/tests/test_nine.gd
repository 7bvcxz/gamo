extends "res://tests/test_theme.gd"
## Step 61 (#294): the nine themes together, as a player has them. All nine are finished and can be put on one after the other at the title and back to the
## first; a farm out of an old save is the same to the letter after it has worn each of them in the pause; and a theme whose pack does not come leaves the
## one that is worn and says why, whichever of the eight it is. (That the same hands do the same in each: tests/test_dresses.gd, the sitting.)
const Saves := preload("res://src/save.gd")
var took := {}                             # id -> ms from the asking to the wearing, at the title

func add_themes() -> void:
	pass

## All that is written and drawn in the lower-left row: the texts of its numbers, or what is wrong with it (as tests/test_hub.gd has it).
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

func usual_next_time() -> void:
	var s := Settings.new()
	s.read()
	s.theme = &"golden_harvest"
	s.write()

func run() -> void:
	var book: Array = JSON.parse_string(FileAccess.get_file_as_string(Wardrobe.CATALOGUE))["themes"]
	var ids: Array = book.map(func(t: Dictionary) -> StringName: return StringName(t["id"]))
	ok(ids.size() == 9 and ids[0] == &"golden_harvest" and book.all(func(t: Dictionary) -> bool: return t["ready"]), "nine themes, the usual one first, and each can be chosen: %s" % [ids])
	ok(book.slice(1).all(func(t: Dictionary) -> bool: return (load(t["profile"]) as Resource).get("state") == "whole" and t.has("pack") and ResourceLoader.exists("res://assets/themes/%s.webp" % t["id"])), "each of the eight that are not the usual one calls itself whole, has a pack and a picture for its card")
	# at the title: one after the other, and back to the first
	usual_next_time()
	await begin(true)
	await ticks(20)
	var wrong := []
	for id: StringName in ids.slice(1) + [ids[0]]:
		main.wardrobe.wear(id)
		if not (await until(idle, 8000) and worn() == id and Look.worn().wrong.is_empty()):
			wrong.append("%s: %s" % [id, main.wardrobe.states[id]])
		took[id] = main.wardrobe.took_ms
		await ticks(3)
	ok(wrong.is_empty(), "at the title each is put on after the other, and the usual one again: %s" % [wrong])
	var first := nodes()
	for id: StringName in [ids[4], ids[7], ids[0]]:
		main.wardrobe.wear(id)
		await until(idle, 8000)
		await ticks(3)
	ok(absi(nodes() - first) <= 2, "and going round again leaves no more behind: %d nodes, then %d" % [first, nodes()])
	await done()
	# a farm that was saved by an older build, under each of them
	for old: String in ["public_12", "old_2000"]:
		usual_next_time()
		var f := FileAccess.open(Saves.slot_path(1), FileAccess.WRITE)
		f.store_string(FileAccess.get_file_as_string("res://tests/saves/%s.json" % old))
		f.close()
		await begin(true)
		await ticks(10)
		main.choose(1, false)
		await until(func() -> bool: return not main.titled, 3000)
		await ticks(5)
		main.set_paused(true)
		var farm := letters()
		var book_of_rules := JSON.stringify(main.rules.data, "", true, true).sha256_text()      # (prices, times, sizes: what the rules were given)
		var tick: int = main.rules.tick
		var other := []
		var glass := []
		for id: StringName in ids.slice(1) + [ids[0]]:
			main.wardrobe.wear(id)
			await until(idle, 8000)
			main.hud.show_tick(main.rules, true, false)
			var hud: Array = two()
			if hud.map(func(t: String) -> String: return t.replace(",", "")) != ["%d" % main.rules.corn, "%d" % main.rules.popcorn] or main.hud.bonuses.get_child_count() != 0 or "row_box" in main.hud.bonuses or main.tree.sums.is_visible_in_tree():
				glass.append("%s: %s, %d under the field's block" % [id, hud, main.hud.bonuses.get_child_count()])
			if not (await until(idle, 8000) and worn() == id) or letters() != farm or main.rules.tick != tick or JSON.stringify(main.rules.data, "", true, true).sha256_text() != book_of_rules:
				other.append(String(id))
			await ticks(2)
		ok(farm.length() > 400 and other.is_empty(), "the farm of %s (%d letters, tick %d) is the same to the letter under each of the nine, put on in the pause: %s" % [old, farm.length(), tick, other])
		ok(glass.is_empty(), "and in each of them the lower-left has the two numbers that are carried and nothing else, and nothing is stacked at the top or kept room for (#295): %s" % [glass])
		main.hud.show_tick(main.rules, true, false)
		ok(worn() == &"golden_harvest" and main.hud.field_gives.get_theme_color("font_color") == Look.c(&"text.main"), "and back in the usual theme nothing written keeps the colour another theme gave it (#293's review: a line stayed dark)")
		main.save()
		ok(Saves.read(Saves.slot_path(1)).size() > 0 and JSON.stringify(Saves.read(Saves.slot_path(1)), "", true, true) == farm, "and it is written back as it was")
		await done()
		Saves.clear(Saves.slot_path(1))
	# a pack that does not come
	usual_next_time()
	await begin(true)
	await ticks(10)
	var stays := []
	for t: Dictionary in main.wardrobe.all:
		if t["id"] == "golden_harvest":
			continue
		var id := StringName(t["id"])
		var has: Dictionary = t["pack"]
		t["pack"] = {"file": "nowhere-%s.pack" % id, "bytes": has["bytes"], "sha256": has["sha256"]}
		main.wardrobe.wear(id)
		await until(idle, 8000)
		var how: Dictionary = main.wardrobe.states[id]
		if worn() != &"golden_harvest" or how["is"] != "failed" or String(how["why"]) == "" or Look.now.id != &"golden_harvest":
			stays.append("%s: %s, worn %s" % [id, how, worn()])
		t["pack"] = has
	ok(stays.is_empty(), "a pack that is not there, of each of the eight: the usual theme stays, and it is said why: %s" % [stays])
	main.wardrobe.wear(ids[8])
	ok(await until(idle, 8000) and worn() == ids[8], "and after that one that is whole comes")
	await done()
	usual_next_time()
	main = null
	await create_timer(0.3).timeout
	print("NINE %s" % JSON.stringify(took))
	print("%s nine (%d checks)" % ["PASS" if failures == 0 and checks >= 13 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 13 else 99)
