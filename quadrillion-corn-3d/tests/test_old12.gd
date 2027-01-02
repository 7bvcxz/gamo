extends "res://tests/kit.gd"
## Three saves written by the published 0.1.12's own rules and save.gd (schema 7), in all three places, gone on with in the real scene (#295). Written by the
## independent QA of Step 62, who found with it that the save as 0.1.12 left it was gone after the game was left twice; taken over as it was.
var main: Node = null
func ticks(n: int) -> void:
	for i in n:
		await physics_frame
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var dir := "res://tests/saves"
	var names := ["v0112_300", "v0112_9000", "v0112_30000"]
	var texts: Array = names.map(func(n: String) -> String: return FileAccess.get_file_as_string("%s/%s.json" % [dir, n]))
	ok([1, 2, 3].all(func(n: int) -> bool: return Save._text(Save.slot_path(n)) == "" and Save._text(Save._kept(Save.slot_path(n), 1)) == ""), "the home this is run in is an empty one: in one that was used before, what is kept there already would pass for this run's")
	for n in 3:
		Save._keep(Save.slot_path(n + 1), texts[n])
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await ticks(6)
	ok(main.saves().map(func(s: Dictionary) -> String: return s["is"]) == ["good", "good", "good"], "three 0.1.12 saves on the title")
	for n in 3:
		var was: Dictionary = JSON.parse_string(texts[n])["rules"]
		main.choose(n + 1, false)
		await ticks(4)
		var r: RefCounted = main.rules
		var got := [r.corn, r.popcorn, r.ammo, r.cents, r.harvested, r.sold, r.made]
		var want_ := ["corn", "popcorn", "ammo", "cents", "harvested", "sold", "made"].map(func(k: String) -> int: return int(was[k]))
		ok(got == want_, "%s: [corn, popcorn, ammo, cents, harvested, sold, made] %s as it was %s" % [names[n], got, want_])
		ok(r.field.lying == 0, "  nothing lies on the ground that lay nowhere (%d)" % r.field.lying)
		var less := []
		for u: String in was["owned"]:
			if r.level(u) != int(was["owned"][u]): less.append([u, int(was["owned"][u]), r.level(u)])
		ok(less.is_empty() and r.tools.keys().size() == (was["tools"] as Dictionary).size(), "  upgrades and tools as they were %s" % [less])
		ok(r.robot == bool(was["robot"]) and (r.bot != null) == r.robot, "  the harvest robot is %s; the porter: %s" % [r.robot, r.porter_bot != null])
		ok(r.popcorn_carry() == 3 + r.level("sack") and r.popcorn_room() == 0, "  the hand holds %d now and has no room for popcorn while it has %d" % [r.popcorn_carry(), r.popcorn])
		var others := [1, 2, 3].filter(func(m: int) -> bool: return m > n + 1)
		ok(others.all(func(m: int) -> bool: return Save._text(Save.slot_path(m)) == texts[m - 1]), "  the saves not yet opened are untouched")
		# fire: the old ammo first, then corn one for one
		if r.bot != null and not r.bot.rests: r.step(want({"rest": true}))
		r.step(want({"tool": "gun"}))
		for i in 60: r.step(want())
		var corn0: int = r.corn
		var ammo0: int = r.ammo
		var news0: int = r.news_count
		var fired := 0
		var bag0: int = r.corn
		for i in 2000:
			if r.ammo == 0 and fired >= ammo0 + 2: break
			r.step(want({"harvest": true}))
			fired = told(r, news0).count("shot") if r.news_count - news0 <= r.news.size() else fired
		ok(r.ammo == 0 and r.corn == bag0 - (fired - ammo0), "  the gun: %d old shots for nothing, then one corn a shot (fired %d, corn %d to %d)" % [ammo0, fired, corn0, r.corn])
		# sell: everything of the old hand is paid, then three
		var b: Dictionary = r.data["stall"]
		r.pos = Vector3(float(b["x"]), 0, float(b["z"]) + float(b["half_z"]) + 0.6)
		var sold0: int = r.sold
		var pop0: int = r.popcorn
		var cents0: int = r.cents
		for i in 30: r.step(want())
		ok(r.sold == sold0 + pop0 and r.popcorn == 0 and r.cents - cents0 >= pop0 * 1000, "  all %d popcorn of the old hand are sold for $%.2f" % [pop0, (r.cents - cents0) / 100.0])
		main.to_title()
		await ticks(4)
		main.choose(n + 1, false)
		await ticks(4)
		ok(main.rules.sold == sold0 + pop0 and main.rules.ammo == 0 and main.rules.popcorn == 0, "  saved, and gone on with again: the same")
		main.to_title()
		await ticks(4)
		var path := Save.slot_path(n + 1)
		ok(Save._text(Save._kept(path, 1)) == texts[n], "  after two leavings the save as 0.1.12 left it still lies beside it, under a name nothing writes over")
	main.queue_free()
	await create_timer(0.3).timeout
	part("saves")
	done("old12", ["saves"])
