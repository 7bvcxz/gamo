extends "res://tests/kit.gd"
## Step 35 (#268): a page of upgrades for what is shared, and one for each tool. What a farm of 0.1.11 had paid for does what it did, once; a tool's
## steps are for who has the tool; and what is on no page yet says nothing. The pages themselves are in tests/test_upgrades.gd.
const TOOLS: Array[String] = ["hand", "rake", "vacuum", "gun", "rocket"]
const STRONG := {"hand.damage": 100, "rake.damage": 50, "vacuum.damage": 50}

func _init() -> void:
	an_older_farm()
	who_has_the_tool()
	what_a_step_does()
	reserved()
	done("tabs", ["older farm", "tools", "steps", "reserved"])

func strong(r: RefCounted) -> Dictionary:
	var out := {}
	for k: String in STRONG:
		out[k] = r.value(k)
	return out

## FIXTURE: a save as 0.1.11 wrote it: no bag, one "grip" for the hand, the rake and the vacuum, and the rules of money of that time.
func older(owned: Dictionary, tools := {}) -> Dictionary:
	var was := fresh()
	was.owned = owned.duplicate()
	was.tools = tools.duplicate()
	was._add_up()
	was.cents = 77700
	var s: Dictionary = was.to_save()
	s["econ"] = 2
	s.erase("pen_at")
	return s

func read(s: Dictionary) -> RefCounted:
	var r := fresh()
	r.from_save(s)
	return r

func an_older_farm() -> void:
	var r := read(older({"hand": 1, "quick": 2, "grip": 1}, {"rake": true}))
	ok(strong(r) == STRONG, "who had the strong grip has a strong hand, rake and vacuum, as before: %s" % [strong(r)])
	ok(r.cents == 77700 and r.came_from == 2, "nothing was taken for it, and the farm is known as an older one")
	ok(r.level("bag") == 4, "the bag that goes with $250 is the one it was: %d" % r.level("bag"))
	var again := read(r.to_save())
	ok(again.owned == r.owned and strong(again) == STRONG and again.came_from == again.ECON, "saved and read again it is the same: nothing is added twice")
	again = read(again.to_save())
	ok(strong(again) == STRONG, "nor a third time")
	r = read(older({"hand": 1, "quick": 2, "wide": 2, "kettle": 3}, {}))
	ok(strong(r) == {"hand.damage": 50, "rake.damage": 40, "vacuum.damage": 40} and r.level("quick") == 2 and r.level("wide") == 2 and r.level("kettle") == 3, "who did not have it gets nothing for nothing, and keeps the rest")
	r = read(older({"quick": 3, "feet": 2}, {}))
	ok(["quick", "feet"].all(r.shown), "what was bought is there, whatever stands before it now")
	var now := fresh()
	now.tools = {"rake": true}
	now.owned = {"grip": 1}
	now._add_up()
	r = read(now.to_save())
	ok(strong(r) == {"hand.damage": 40, "rake.damage": 50, "vacuum.damage": 40}, "who buys the strong rake today has a strong rake, and no more, after a save as well")
	part("older farm")

func who_has_the_tool() -> void:
	var r := fresh()
	r.cents = 100000000
	var of := func(tab: String) -> Array: return r.data["upgrades"].filter(func(u: Dictionary) -> bool: return u["tab"] == tab)
	for t: String in TOOLS.slice(1):
		ok(not r.tab_open(t) and not of.call(t).any(func(u: Dictionary) -> bool: return r.shown(u["id"]) or r.buy(u["id"])), "without the %s there is nothing of it to buy" % t)
		r.tools[t] = true
		ok(r.tab_open(t) and of.call(t).filter(func(u: Dictionary) -> bool: return r.shown(u["id"])).size() == 1, "with it, the first step of its page")
	ok(r.cents == 100000000, "and none of that cost anything")
	for paid: bool in [false, true]:
		var p := fresh()
		p.data["policy"]["tools"] = "paid" if paid else "demo"
		p.cents = 9999
		ok(p.free_tools() == not paid and not p.buy("grip") and not p.owns("rake"), "%s: the rake's steps are not a way to a rake" % ("sold for money" if paid else "in the demo"))
	part("tools")

## Each tool's page changes that tool: what is struck, how often, how far. What the others do stays as it was.
func what_a_step_does() -> void:
	var bare := fresh()
	var facts := func(r: RefCounted, t: String) -> Array:
		var out: Array = [r.value(t + ".cooldown_ticks"), r.reach_of(t), r.value("rocket.speed_pct") if t == "rocket" else 0]
		out.append_array([r.value("gun.shots"), r.value("gun.load_ticks")] if t == "gun" else [r.value(t + ".damage")])
		if r.data[t].has("rows") or r.data[t].has("across"):
			out.append(r.rows(t))
		if t == "hand":
			out.append(r.value("hand.targets"))
		return out
	for t: String in TOOLS:
		var r := fresh()
		for u: Dictionary in r.data["upgrades"]:
			if u["tab"] == t:
				r.owned[u["id"]] = u["cents"].size()
		r._add_up()
		ok(TOOLS.all(func(o: String) -> bool: return (facts.call(r, o) != facts.call(bare, o)) == (o == t)), "the whole page of the %s changes the %s only: %s" % [t, t, facts.call(r, t)])
	ok(bare.rows("rake") == [3, 3, 3] and bare.rows("vacuum") == [1, 3, 5, 7, 9] and bare.rows("rocket") == [5, 7, 9, 9, 9, 9, 9, 7, 5], "with nothing bought they strike what the owner decided")
	ok(bare.rows_of("rake", 2, 0) == [5, 5, 5] and bare.rows_of("vacuum", 0, 1) == [1, 3, 5, 7, 9, 11] and bare.disc(11) == [5, 7, 9, 11, 11, 11, 11, 11, 9, 7, 5], "wider, one row deeper, larger all round")
	for row: Array in [["rake", {"tines": 1}, 15], ["vacuum", {"cone": 1}, 36], ["rocket", {"blast": 1}, 97]]:
		var r := fresh()
		r.tools = {row[0]: true}
		r.owned = row[1]
		r._add_up()
		r.held = row[0]
		var most := 0
		for id in r.field.hp.size():
			if r.field.standing(id) and r.field.hp[id] > 0 and r.field.cluster_of[id] != r.field.starter() + 1:
				most = maxi(most, (r.patch(r.cell_of(id), r.rows("rocket")) if row[0] == "rocket" else r.footprint(id, r.rows(row[0]), Vector2(0, -1))).filter(r.strikeable).size())
				if most == row[2]:
					break
		ok(most == row[2], "the larger %s takes up to %d plants at once: %d" % [row[0], row[2], most])
	part("steps")

## A page that is there only once its thing is the player's: until then in the data, and nowhere else.
func reserved() -> void:
	var r := fresh()
	ok(r.data["tabs"].any(func(t: Dictionary) -> bool: return t["id"] == "robot") and not r.tabs().any(func(t: Dictionary) -> bool: return t["id"] == "robot") and not r.tab_open("robot"), "the robot's page is kept for later, and nothing shows it")
	ok(r.tabs().map(func(t: Dictionary) -> String: return t["id"]) == ["common", "hand", "rake", "vacuum", "gun", "rocket"], "the six there are, in the order of the slots")
	r.robot = true
	ok(r.tabs().map(func(t: Dictionary) -> String: return t["id"]) == ["common", "hand", "rake", "vacuum", "gun", "rocket", "robot"] and r.tab_open("robot"), "with a robot there is a seventh, the last")
	ok(r.data["upgrades"].all(func(u: Dictionary) -> bool: return r.data["tabs"].any(func(t: Dictionary) -> bool: return t["id"] == u["tab"])), "and every upgrade is on one of the pages of the data (the page of a tool beyond the five is there once the tool is the player's: tests/test_arsenal.gd)")
	part("reserved")
