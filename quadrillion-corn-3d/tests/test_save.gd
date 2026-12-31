extends "res://tests/kit.gd"
## Step 10: what is put away comes back, to the last plant, tick and cent; and nothing of a player's is ever thrown away or written over.
const Hud := preload("res://src/view/hud.gd")
const FILE := "user://test_save.json"

func _init() -> void:
	small()
	old()
	old_money()
	broken()
	others()
	stuck()
	anew()
	after_another()
	midway()
	great()
	words()
	done("save", ["small", "old", "old money", "broken", "others", "stuck", "anew", "after another", "midway", "great", "words"])

func sweep() -> void:
	Save.clear(FILE)
	for n in range(1, 40):
		for x: String in ["", ".new"]:
			var path := Save._kept(FILE, n) + x
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)

func put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func variables(r: RefCounted) -> String:
	var out := {"hp": r.field.hp, "cut": r.field.cut, "lies": r.field.lies, "lying": [r.field.lying, r.field.lies_in, r.field._heaps], "luck": r.luck.state}
	for p in r.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not p["name"] in ["data", "field", "luck", "news", "news_count", "solids", "heights", "extra", "guide_last", "moved_at", "_seen", "runs", "used", "over_fence", "slips", "_none_at", "_none_in", "_about_at", "_about_reach", "_about", "_about_rough", "_near_from", "_near_reach", "_near_lie", "_kept_when", "_kept", "_near_at", "_near_solids", "_near_fences"]:      # (twenty seconds anew for who comes back, #269; a run and a slip are found anew, #270)
			out[p["name"]] = r.get(p["name"])
	return var_to_str(out)

## A run with something in every place.
func played(seed_of := 5) -> RefCounted:
	var r := fresh(seed_of)
	stand_before(r, front(r))
	steps(r, 150, {"harvest": true})
	r.corn += 37
	r.cents += 12345
	return r

func small() -> void:
	sweep()
	var r := played()
	var from := Time.get_ticks_usec()
	Save.write(r.to_save(), FILE)
	var wrote := (Time.get_ticks_usec() - from) / 1000.0
	var few := Save._text(FILE).length()
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	for id in r.field.hp.size():
		if r.field.cluster_of[id] != 0:
			r.field.hp[id] = [0, 100, 60, 20, 50, 10, 90, 40, 80][dice.randi() % 9]
	r._regrow(r.field.hp)
	Save.write(r.to_save(), FILE)
	var many := Save._text(FILE).length()
	from = Time.get_ticks_usec()
	var again := fresh()
	var begun := (Time.get_ticks_usec() - from) / 1000.0
	from = Time.get_ticks_usec()
	again.from_save(Save.read(FILE))
	var back := (Time.get_ticks_usec() - from) / 1000.0
	ok(few < 8000 and many < 48000 and variables(again) == variables(r), "a save of 62,000 plants is %d letters, and %d when every one is hurt in its own way (it was 166,000)" % [few, many])
	print("PLAY written in %.1f ms; a new world in %.0f ms and the save in it in %.0f ms, headless" % [wrote, begun, back])
	part("small")

func old() -> void:
	sweep()
	var r := played()
	var had: Dictionary = r.to_save()
	had.erase("corn_now")
	had["field_hp"] = r.field.hp
	for k in ["zone", "zone_since", "cleared_at", "early", "small", "ammo", "clip", "shots", "flying"]:      # what Step 07's build did not know
		had.erase(k)
	var text := JSON.stringify({"schema": 2, "rules": Save.plain(had)}, "", true, true)
	put(FILE, text)
	var again := fresh()
	again.from_save(Save.read(FILE))
	ok(again.field.hp == r.field.hp and [again.corn, again.cents, again.harvested, again.tick] == [r.corn, r.cents, r.harvested, r.tick], "a save of schema 2 is read whole")
	Save.write(again.to_save(), FILE)
	ok(Save._text(FILE + Save.BEFORE) == text and Save._text(FILE).begins_with("{\"schema\":%d," % Save.SCHEMA), "and stays beside the first save of this build's schema")
	part("old")

## Step 15: a save from when ten corn were ten popcorn, and "yield" one more each. Nothing the player had is taken: money, corn, popcorn that is
## done, upgrades. A batch that was already in the pot ends as it was promised; corn that only waited is corn under today's rules.
func old_money() -> void:
	sweep()
	var was := fresh()
	was.pos = beside(was, "machine", 2.0)
	was.owned = {"hand": 1, "kettle": 1, "yield": 2, "pots": 1}
	was._add_up()
	was.cents = 123456
	was.popcorn = 30
	was.tray = 12
	was.corn = 47
	steps(was, 1)                                    # two pots take twenty, twenty wait, seven stay; the twelve are taken
	was.pos = Vector3(0, 0, 3)
	var saved: Dictionary = was.to_save()
	saved.erase("econ")                              # as a build before 0.1.2 wrote it
	ok(saved["popping"] == 2 and saved["hopper"] == 20 and saved["corn"] == 7, "the old save has two batches in the pots, twenty corn waiting and seven in the bag")
	Save.write(saved, FILE)
	var now := fresh()
	now.from_save(Save.read(FILE))
	ok(now.came_from == 1 and now.econ == now.ECON, "it is known as an older one")
	Save.copy_aside(FILE)                            # what main.gd does then
	Save.write(now.to_save(), FILE)
	ok(Save._text(Save._kept(FILE, 1)) != "" and Save.read(Save._kept(FILE, 1)).get("popping") == 2 and not Save.read(Save._kept(FILE, 1)).has("econ"), "and the save as the older build left it is kept beside the new one")
	ok([now.cents, now.popcorn, now.corn, now.hopper] == [123456, 42, 7, 20] and now.owned == was.owned, "money, finished popcorn, corn and upgrades are what they were")
	ok(now.tray == 2 * 12 and now.popping == 0 and now.popping_until == 0, "the two batches in the pots end as they were promised: twelve popcorn each, at once (%d wait)" % now.tray)
	steps(now, 400)
	ok(now.made == 2 * 12 + 2 and now.hopper == 0, "the twenty that waited are two popcorn, by today's rules")
	now.pos = beside(now, "machine", 2.0)
	steps(now, 2)
	now.pos = beside(now, "stall")
	steps(now, 2)
	ok(now.cents == 123456 + (30 + 12 + 24 + 2) * 1000, "and every old popcorn is sold for $10 like a new one")
	var again := fresh()
	again.from_save(now.to_save())
	ok(again.came_from == again.ECON and again.tray == now.tray and again.made == now.made, "saved again, it is not changed a second time")
	part("old money")

func broken() -> void:
	var r := played()
	var bad := 0
	var kept := 0
	for cut in 12:
		sweep()
		Save.write(r.to_save(), FILE)
		var first := variables(r)
		steps(r, 7)
		Save.write(r.to_save(), FILE)
		var text := Save._text(FILE)
		match cut % 4:
			0: text = text.left(text.length() * (cut + 1) / 14)                              # a write that stopped in the middle
			1: text = text.replace("\"cents\":", "\"cents\":9")                              # a number that is another
			2: text = text.left(900 + cut * 40) + "A" + text.substr(901 + cut * 40)          # one letter
			3: text = "\n\n"
		put(FILE, text)
		var again := fresh()
		var got := Save.read(FILE)
		if got.is_empty():
			bad += 1
			continue
		again.from_save(got)
		bad += 0 if variables(again) == first else 1
		kept += 1 if Save._text(Save._kept(FILE, 1)) == text else 0
		Save.write(again.to_save(), FILE)
		bad += 0 if not Save.read(FILE).is_empty() else 1
	ok(bad == 0 and kept == 12, "twelve broken saves: each time the one before it is read, and the broken one is kept (%d, %d)" % [bad, kept])
	sweep()
	Save.write(r.to_save(), FILE)
	DirAccess.rename_absolute(FILE, FILE + Save.BEFORE)
	ok(not Save.read(FILE).is_empty(), "a crash between the two moves of a save leaves the one before it")
	sweep()
	put(FILE, "{\"sch")
	put(FILE + Save.BEFORE, "nothing")
	ok(Save.read(FILE).is_empty() and Save._text(Save._kept(FILE, 1)) == "{\"sch" and Save._text(Save._kept(FILE, 2)) == "nothing", "both broken: a new game, and both are kept")
	part("broken")

func others() -> void:
	sweep()
	var r := played()
	Save.write(r.to_save(), FILE)
	# what a build in between wrote (6: an enclosure, and no hills yet) is one of this game's too, and so is each before it
	var now := Save._text(FILE)
	var unread := range(5, Save.SCHEMA).filter(func(n: int) -> bool:
		Save._keep(FILE, now.replace("{\"schema\":%d," % Save.SCHEMA, "{\"schema\":%d," % n))
		return Save.peek(FILE)["is"] != "good")
	Save._keep(FILE, now)
	ok(unread.is_empty() and Save.READS == Array(range(2, Save.SCHEMA + 1), TYPE_INT, "", null), "every schema from 2 to %d is read%s" % [Save.SCHEMA, "" if unread.is_empty() else ": not %s" % [unread]])
	var later := Save._text(FILE).replace("{\"schema\":%d," % Save.SCHEMA, "{\"schema\":%d," % (Save.SCHEMA + 1))
	Save.write(r.to_save(), FILE)
	put(FILE, later)
	ok(Save.read(FILE).is_empty(), "a save of a newer build is not read, and an older one is not passed off as it")
	for i in 3:
		Save.write(r.to_save(), FILE)
	ok(Save._text(Save._kept(FILE, 1)) == later, "it is kept, to the letter, however often this build saves")
	var map: Dictionary = r.to_save()
	map["map"] = 12345
	var again := fresh()
	again.from_save(map)
	ok(again.corn == r.corn and again.harvested == r.harvested and again.field.cut[0] == 0, "the corn of another map is not laid over this one; the bags are the player's")
	map = r.to_save()
	map["corn"] = -5
	map["corn_now"] = PackedByteArray()
	again = fresh()
	again.from_save(map)
	ok(again.corn == 0 and again.field.cut[0] == 0, "less than nothing is nothing")
	part("others")

func stuck() -> void:
	sweep()
	put(FILE, "a game of another time")
	DirAccess.make_dir_absolute(Save._kept(FILE, 1))                # nothing can be put there
	ok(Save.read(FILE).is_empty() and not Save.write(played().to_save(), FILE) and Save._text(FILE) == "a game of another time", "what cannot be put aside is not written over")
	DirAccess.remove_absolute(Save._kept(FILE, 1))
	Save.clear(FILE)
	ok(Save.write(played().to_save(), FILE), "and when it is gone it is saved again")
	part("stuck")

func anew() -> void:
	sweep()
	var texts: Array = []
	for i in 3:
		Save.write(played(i).to_save(), FILE)
		texts.append(Save._text(FILE))
		Save.put_away(FILE)
		ok(Save.read(FILE).is_empty(), "%d: begun anew" % (i + 1))
	ok(range(3).all(func(i: int) -> bool: return Save._text(Save._kept(FILE, i + 1)) == texts[i]), "the three farms that were are all there")
	part("anew")

## The game plays every farm with one object of the rules (main.gd): nothing of the farm before is in the next, begun or read. (Where the farm before had
## last looked for corn on the ground was, until #279's review: the next one walked over corn at the same place and picked up nothing.)
func after_another() -> void:
	var world := func() -> Dictionary:
		var d := rows()
		regions_world(d)
		return d
	var busy := func(r: RefCounted, seed_of: int) -> void:
		let_out(r)
		var dice := RandomNumberGenerator.new()
		dice.seed = seed_of
		r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
		r.held = "rocket"
		r.tray = 5
		r.made = 5
		r.cents = 5000
		r.corn = r.carry() - 2
		r.pos = Vector3(float(r.field.clusters[0]["x"]), 0.0, float(r.field.clusters[0]["z"]) + 8.0)
		for i in 400:
			r.step(want({"harvest": i % 40 < 30, "move": Vector2.from_angle(dice.randf() * TAU), "look": Vector2(0.03, 0.0)}))
	var other := func(a: RefCounted, b: RefCounted) -> Array:
		var out: Array = []
		for p: Dictionary in a.get_property_list():
			if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not a.get(p["name"]) is Object and var_to_str(a.get(p["name"])) != var_to_str(b.get(p["name"])):
				out.append(p["name"])
		return out
	var one := Rules.new()
	one.begin(world.call(), 3)
	busy.call(one, 1)
	ok(one.field.lying > 20 and one._near_from != Vector2.INF, "a farm with %d corn on the ground" % one.field.lying)
	one.begin(world.call(), 5)
	var new := Rules.new()
	new.begin(world.call(), 5)
	var left: Array = other.call(one, new)
	ok(left.is_empty(), "a farm that is begun after it is as one that is begun alone %s" % [left])
	busy.call(one, 2)
	Save.write(one.to_save(), FILE)
	busy.call(one, 3)
	one.begin(world.call(), 7)
	one.from_save(Save.read(FILE))
	new = Rules.new()
	new.begin(world.call(), 7)
	new.from_save(Save.read(FILE))
	left = other.call(one, new)
	ok(left.is_empty(), "and so is one that is read after it %s" % [left])
	sweep()
	part("after another")

## Twenty-four games of anything at all, put away at some tick of it and gone on with, beside the same game that was never put away.
func midway() -> void:
	sweep()
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var wrong := ""
	var seen := {"pops": 0, "hurt": 0, "ammo": 0, "in the air": 0, "rocket": 0, "jumps": 0, "waits": 0}
	for run in 24:
		var r := fresh(run + 1)
		r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
		r.held = ["hand", "rake", "vacuum", "gun", "rocket", "rocket"][run % 6]
		r.corn = 25
		r.cents = 100000
		r.ammo = run % 8
		r.clip = run * 5 % 8
		r.lasting = {}
		r.pos = beside(r, "machine", 2.0) if run % 4 == 0 else Vector3(dice.randf_range(-6, 6), 0, -8.6)
		var plan: Array = []
		var w := want()
		for i in 420:
			if dice.randi() % 20 == 0:
				w = want({"move": Vector2(dice.randf_range(-1, 1), dice.randf_range(-0.2, 1)).limit_length(1.0), "look": Vector2(dice.randf_range(-0.03, 0.03), dice.randf_range(-0.004, 0.004)), "harvest": dice.randi() % 4 != 0, "jump": dice.randi() % 5 == 0})
			var now := w.duplicate()
			if dice.randi() % 90 == 0:
				now["buy"] = ["hand", "quick", "kettle", "purse"][dice.randi() % 4]
			if dice.randi() % 120 == 0:
				now["tool"] = ["rake", "vacuum", "gun", "rocket"][dice.randi() % 4]
			plan.append(now)
		var at := 60 + dice.randi() % 200
		for i in at:
			r.step(plan[i])
		if run % 6 == 5 and r.flying.is_empty():      # a rocket that is on its way
			r.held = "rocket"
			r.ready_at = 0
			r.pitch = 0.6
			r.holding = false
			r.step(want({"harvest": true}))
		if run % 6 == 3:                                                  # popcorn that flies
			r.held = "gun"
			r.ammo = 5
			r.clip = 5
			r.ready_at = 0
			r.pitch = 0.4
			steps(r, 12, {"harvest": true})
		seen["pops"] += int(r.popping_until != 0)
		seen["hurt"] += int(range(r.field.hp.size()).any(func(id: int) -> bool: return r.field.hp[id] > 0 and r.field.hp[id] < 100))
		seen["ammo"] += int(r.ammo > 0)
		seen["in the air"] += int(not r.shots.is_empty())
		seen["rocket"] += int(not r.flying.is_empty())
		seen["jumps"] += int(r.pos.y > 0.0)
		seen["waits"] += int(r.tick < r.ready_at)
		Save.write(r.to_save(), FILE)
		var again := fresh(99)
		again.from_save(Save.read(FILE))
		if variables(again) != variables(r):
			wrong += "run %d is not the same when it is read; " % run
		for i in range(at, plan.size()):
			r.step(plan[i])
			again.step(plan[i])
		if variables(again) != variables(r):
			wrong += "run %d goes on otherwise; " % run
	ok(wrong == "", "24 games put away in the middle of anything go on as if they had not been %s" % wrong)
	ok(seen.values().all(func(n: int) -> bool: return n > 0), "among them: %s" % [seen])
	part("midway")

func great() -> void:
	sweep()
	const Q := 1000000000000000               # 10^15
	var r := fresh()
	r.corn = Q
	r.popcorn = Q
	r.cents = Q * 100
	r.harvested = Q
	r.sold = Q
	r.made = Q
	r.corn += 1
	r.cents += 1
	Save.write(r.to_save(), FILE)
	var again := fresh()
	again.from_save(Save.read(FILE))
	ok([again.corn, again.popcorn, again.cents, again.harvested, again.sold, again.made] == [Q + 1, Q, Q * 100 + 1, Q, Q, Q], "a quadrillion and one comes back as a quadrillion and one")
	again.data["player"]["carry"] = Q * 3              # a bag for it: with the published one nothing more would go in (tests/test_carry.gd)
	stand_before(again, front(again))
	steps(again, 130, {"harvest": true})
	ok(again.corn == Q + 2 and again.harvested == Q + 1, "and one more corn is one more")
	again.pos = beside(again, "stall")
	var had: int = again.cents
	steps(again, 1)
	ok(again.cents == had + Q * int(again.data["stall"]["cents"]) and again.popcorn == 0 and again.sold == Q * 2, "a quadrillion popcorn are sold in one tick, to the cent")
	again.pos = beside(again, "machine", 2.0)
	steps(again, 400)
	ok(again.corn + again.hopper + again.popping * 10 + (again.made - Q) * 10 == Q + 2, "and in the machine no corn is lost or won")
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	r = fresh()
	r.pos = beside(r, "stall")
	r.lasting = {"price": 30}
	var all := 0
	for i in 20000:                                # growth in twenty thousand steps, each larger than the last
		var n := 1 + dice.randi() % (1 + i * i)
		r.popcorn = n
		r._sell()
		all += n
	ok(r.sold == all and r.cents * 10000 + r.small == all * 1000 * 10030, "20,000 growing sales, %d popcorn: the sum is the sum, to a ten-thousandth of a cent" % all)
	part("great")

func words() -> void:
	var got: Array = [0, 7, 999, 1000, 9999999, 10000000, 12345678, 999999999, 1000000000, 1239999999, 999999999999999, 1000000000000000, 1500000000000000000, 9223372036854775807].map(func(n: int) -> String: return Hud.number(n))
	ok(got == ["0", "7", "999", "1,000", "9,999,999", "10.0M", "12.3M", "999M", "1.00B", "1.23B", "999T", "1.00Qa", "1.50Qi", "9.22Qi"], "numbers: %s" % [got])
	got = [500, 1003, 100000000, 999999999, 1000000000, 100000000000000000].map(func(n: int) -> String: return Hud.money(n))
	ok(got == ["$5", "$10.03", "$1,000,000", "$9,999,999.99", "$10.0M", "$1.00Qa"], "money: %s" % [got])
	part("words")
