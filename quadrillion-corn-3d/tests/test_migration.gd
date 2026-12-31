extends "res://tests/kit.gd"
## Step 31 (#264): a farm of the world before (two rings, 0.1.0–0.1.10) in the world of regions (0.1.11). Each of the three saves on its own:
## what it had is what it has (the corn of every field plant for plant, money, tools, upgrades, the first run, what was given for good), the
## player stands before the door, the gates are locked and the keys that its done fields are worth are in the pocket, and the save as the old
## build left it lies beside it, to the letter. The saves here are made by this build's own rules in the old world and written as 0.1.10 wrote
## them (schema 4, a byte for every cell, no ledger): FIXTURES of what an old build leaves, not files from a player's device.
var main: Node = null

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func place_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

func hist(r: RefCounted) -> Dictionary:
	var out := {}
	for k in r.field.clusters.size():
		var h := {}
		for c in r.field.cells_of(k):
			h[int(r.field.hp[c])] = int(h.get(int(r.field.hp[c]), 0)) + 1
		out[r.field.clusters[k]["id"]] = h
	return out

## A farm of the old world: so many fields cut wholly, some half, some money, tools and upgrades. What 0.1.10 would have written of it, as text.
func old_farm(n: int) -> Dictionary:
	var r := fresh(n)
	var dice := RandomNumberGenerator.new()
	dice.seed = 100 + n
	var whole: Array = [["f00"], ["f00", "f01", "f03", "f07"], ["f00", "f01", "f02", "f03", "f04", "f05", "f06", "f08"]][n - 1]
	var half: Array = [["f01"], ["f02", "f11"], ["f09", "f13"]][n - 1]
	for k in r.field.clusters.size():
		var id: String = r.field.clusters[k]["id"]
		for c in r.field.cells_of(k):
			if id in whole:
				r.field.hp[c] = 0
			elif id in half:
				var d := dice.randf()
				r.field.hp[c] = 0 if d < 0.5 else (60 if d < 0.6 else (20 if d < 0.65 else 100))
	r._regrow(r.field.hp)
	r._count_up()
	for id: String in whole:
		r.cleared_at[id] = 1000 * (whole.find(id) + 1)
	r.cents = [4200, 987600, 1234567800][n - 1]
	r.corn = 7 * n
	r.popcorn = 3 * n
	r.tools = [{}, {"rake": true, "vacuum": true}, {"rake": true, "vacuum": true, "gun": true, "rocket": true}][n - 1]
	r.gifts = r.tools.duplicate()
	r.held = ["hand", "vacuum", "rocket"][n - 1]
	r.owned = [{"hand": 1}, {"hand": 1, "quick": 2, "feet": 1}, {"hand": 1, "quick": 6, "wide": 2, "feet": 3, "yield": 2, "purse": 4, "grip": 1}][n - 1]
	r._add_up()
	r.guide = [3, 6, 6][n - 1]
	r.tick = 60000 * n
	r.harvested = 100 * n * n
	r.pos = [Vector3(1.0, 0, -6.0), Vector3(60.0, 0, -70.0), Vector3(-90.0, 0, 80.0)][n - 1]      # where the third stood there is a locked region now, where the second stood a fence
	var save: Dictionary = Save.plain(r.to_save())
	for newer: String in ["ledger", "found", "gives", "pen_at"]:
		save.erase(newer)                              # 0.1.10 wrote none of these
	save["econ"] = 2                                 # and this for the rules of money: one "grip" was the hand's, the rake's and the vacuum's (#268)
	var body := JSON.stringify(save, "", true, true)
	return {"rules": r, "text": "{\"schema\":4,\"sum\":\"" + body.md5_text() + "\",\"at\":" + str(1766000000 + n) + ",\"rules\":" + body + "}", "whole": whole, "half": half}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var old: Array = [old_farm(1), old_farm(2), old_farm(3)]
	for n in 3:
		Save._keep(Save.slot_path(n + 1), old[n]["text"])
	ok(Save.peek(Save.slot_path(2))["is"] == "good" and Save.SCHEMA == 8 and Save.READS.has(4), "three saves as 0.1.10 left them (schema 4) lie in the three places; this build writes schema %d and reads 4" % Save.SCHEMA)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)                           # through the title, as a player comes
	await ticks(6)
	ok(main.titled and main.saves().map(func(s: Dictionary) -> String: return s["is"]) == ["good", "good", "good"], "the title has all three to go on with")
	for n: int in [2, 1, 3]:
		await one(n, old[n - 1], old)
	# the old build, and the way back
	var was: RefCounted = old[1]["rules"]
	var back := fresh(9)
	var kept: Dictionary = Save._open(Save._text(Save._kept(Save.slot_path(2), 1)))
	back.from_save(kept["rules"])
	ok(kept["is"] == "good" and back.field.hp == was.field.hp and back.cents == was.cents and back.pos == was.pos and back.plan == null, "the copy that lies beside the second save is read by the old world as the farm it was, to the plant and to the place: nothing is lost by the move")
	var newer := Save._text(Save.slot_path(2))
	ok(newer.begins_with("{\"schema\":8,") and not [2, 3, 4].has(7), "what this build wrote there is schema 7, which 0.1.10 (it reads 2, 3 and 4) does not take for a save of its own: it offers no farm there, and writes over nothing")
	main.queue_free()
	await create_timer(0.3).timeout
	done("migration", ["slot 1", "slot 2", "slot 3"])

func one(n: int, old: Dictionary, all: Array) -> void:
	var was: RefCounted = old["rules"]
	var others: Dictionary = {}
	for m in range(1, 4):
		if m != n:
			others[m] = Save._text(Save.slot_path(m))
	main.choose(n, false)
	await ticks(4)
	var r: RefCounted = main.rules
	ok(not main.titled and r.plan != null and r.carried == "rings", "save %d is gone on with: in the world of regions, carried from the world of two rings" % n)
	ok(hist(r) == hist(was) and r.field.hp.count(0) == r.field.hp.size() - (62100 - Array(was.field.cut).reduce(func(a: int, b: int) -> int: return a + b, 0)), "  every field has as many plants standing, struck and cut as it had (%d cut in all), and no plant is anywhere else" % Array(was.field.cut).reduce(func(a: int, b: int) -> int: return a + b, 0))
	var worn: Array = range(r.field.hp.size()).filter(func(c: int) -> bool: return r.field.hp[c] > 0 and r.field.hp[c] < 100)
	var one_of: int = worn[worn.find_custom(func(c: int) -> bool: return r.field.hp[c] == 20)]
	main.view.corn.near(r.field.centre(one_of), true)
	main.view.corn.refresh(true, r.tick)
	ok(worn.size() > 100 and main.view.corn.says(one_of).slice(0, 2) == [0.8, 0.8], "  its %d worn plants look as worn as they are (#271)" % worn.size())
	main.view.corn.near(r.place(), true)
	main.view.corn.refresh(true, r.tick)
	var bought: Dictionary = r.owned.duplicate()
	ok(int(bought.get("fist", 0)) == int(was.owned.get("grip", 0)) and int(bought.get("nozzle", 0)) == int(was.owned.get("grip", 0)) and r.value("hand.damage") == (100 if was.owned.has("grip") else 50) and r.value("rake.damage") == r.value("vacuum.damage") and r.value("rake.damage") == (50 if was.owned.has("grip") else 40), "slot %d: the strong grip is a strong hand, rake and vacuum, for who had it" % n)
	bought.erase("fist")
	bought.erase("nozzle")
	bought.erase("bag")
	ok(r.level("bag") == [1, 2, 8][n - 1], "  the bag it would have had, for nothing (#266): it holds %d" % r.carry())
	ok(r.cents == was.cents and r.corn == was.corn and r.popcorn == was.popcorn and r.tools == was.tools and r.gifts == was.gifts and r.held == was.held and bought == was.owned and r.guide == (was.guide if was.guide < 6 else r.asks.size()) and not r.shut_in() and r.tick >= was.tick and r.tick <= was.tick + 12 and r.harvested == was.harvested, "  money ($%d), the bags, the tools (%s), the upgrades, the first run (%d of 6), the clock and the count are what they were" % [was.cents / 100, was.tools.keys(), was.guide])
	ok(r.lasting == was.lasting and r.gives == was.gives, "  what was given for good is given, once (%s), and every field gives what it gave: an old farm is not dealt anew" % [r.lasting])
	var done_now: Array = range(r.field.clusters.size()).filter(r.cleared).map(func(k: int) -> String: return r.field.clusters[k]["id"])
	var points: int = (old["whole"] as Array).size()
	var keys := 0
	var left := points
	for need: int in r.plan.key_needs():
		if left >= need:
			left -= need
			keys += 1
	ok(done_now.size() == points and r.points() == points and r.keys_made() == keys and r.keys_held() == keys and r.ledger["opened"].is_empty() and r.ledger["crossed"].is_empty(), "  its %d done fields are %d points: %d keys in the pocket, no gate open: the gates are for the player to open" % [points, points, keys])
	var known: Array = r.found.duplicate()
	known.sort()
	var cut_in: Array = (old["whole"] as Array) + (old["half"] as Array)
	cut_in.sort()
	ok(known == cut_in, "  the fields it had cut in are known (%s), the others are for finding" % [known])
	ok(r.region() == "homestead" and r.pos.distance_to(Vector3(float(r.data["spawn"]["x"]), 0, float(r.data["spawn"]["z"]))) < 0.01 and r.pos.y == r.ground(r.place()), "  the player, who stood at %s in the old world, stands before the door" % was.pos)
	var beside: String = Save._text(Save._kept(Save.slot_path(n), 1))
	ok(beside == old["text"], "  the save as 0.1.10 left it lies beside it, to the letter")
	var same := true
	for m: int in others:
		same = same and Save._text(Save.slot_path(m)) == others[m]
	ok(same, "  and the other two saves were not touched")
	# a little play, a save, and on again: carried once
	Input.action_press("move_forward")
	await ticks(30)
	Input.action_release("move_forward")
	main.to_title()
	await ticks(4)
	var text := Save._text(Save.slot_path(n))
	ok(main.titled and text.begins_with("{\"schema\":8,") and text.contains("\"fields\"") and not text.contains("\"corn_now\""), "  left for the title: the save is this build's now, its corn written field by field")
	main.choose(n, false)
	await ticks(4)
	r = main.rules
	ok(r.carried == "" and hist(r) == hist(was) and r.cents == was.cents and r.keys_held() == keys and Save._text(Save._kept(Save.slot_path(n), 2)) == "" and Save._text(Save._kept(Save.slot_path(n), 1)) == old["text"], "  gone on with again: the same farm, carried no second time, and one copy of the old one beside it, not two")
	main.to_title()
	await ticks(4)
	part("slot %d" % n)
