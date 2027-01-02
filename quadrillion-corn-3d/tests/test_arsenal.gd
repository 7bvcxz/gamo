extends "res://tests/kit.gd"
## Step 63 (#296): the registry of tools, and that all the game does with five tools it does with nineteen.
## FIXTURE: the fourteen that are designed and not made (data `arsenal.planned`) are made tools of this test only, each a rake by another name, so that
## the house, the keys, the hand, the save and the rule of what a struck plant does are tried with nineteen before one of them exists. The game never
## does this: the part "registry" holds it to that.
const MADE: Array[String] = ["orbit_reapers", "solar_lance", "crescent_scythe", "chain_spark", "returning_disc", "harvest_roller", "petal_burst", "quake_ring"]      # the tools beyond the five that are made, in the order of the data: a Step that makes one adds it here (#297)
const FIRST := {"hand": [0, 1, "blow"], "rake": [10000, 2, "rows"], "vacuum": [50000, 3, "rows"], "gun": [150000, 4, "shoot"], "rocket": [500000, 5, "blast"]}

## Nineteen tools: the five, and the fourteen as rakes of their own name and price.
func with_all(d: Dictionary) -> void:
	for p: Dictionary in d["arsenal"]["planned"]:
		var t: Dictionary = p.duplicate()
		t["act"] = "rows"
		t["icon"] = "rake"
		t["shape"] = "rake"
		t["corn"] = "ground"
		d[t["id"]] = d["rake"].duplicate(true)
		d["tools"].append(t)

func paid(d: Dictionary) -> void:
	with_all(d)
	d["policy"]["tools"] = "paid"

## The places inside the house that a player can stand on, reached on foot from its door: a cell a tenth of a metre wide, by its column and row.
func floor_of(d: Dictionary, stands: Array) -> Dictionary:
	var h: Dictionary = d["house"]
	var r := float(d["player"]["radius_m"])
	var half := float(h["stand_half"]) + r
	var free := func(c: Vector2i) -> bool:
		var p := Vector2(c) * 0.1
		if p.x < float(h["x0"]) + r or p.x > float(h["x1"]) - r or p.y < float(h["z0"]) - 0.6 or p.y > float(h["z1"]) - r:
			return false
		if p.y < float(h["z0"]) + r and absf(p.x) > 2.2 - r:      # the front wall, but for the door
			return false
		return not stands.any(func(s: Vector2) -> bool: return absf(p.x - s.x) < half and absf(p.y - s.y) < half)
	var door := Vector2i(0, roundi((float(h["z0"]) - 0.5) * 10.0))
	var seen := {door: true}
	var todo: Array[Vector2i] = [door]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not seen.has(c + step) and free.call(c + step):
				seen[c + step] = true
				todo.append(c + step)
	return seen

## Put the player where they can take this tool from its stand: on the nearest place of the floor, looking at it.
func before(r: RefCounted, floor: Dictionary, id: String) -> bool:
	var s: Vector2 = r.stand(r.tool(id))
	var best := Vector2.INF
	for c: Vector2i in floor:
		var p := Vector2(c) * 0.1
		if p.distance_to(s) < best.distance_to(s) and p.y > float(r.data["house"]["z0"]) + 0.3:
			best = p
	if best == Vector2.INF:
		return false
	r.pos = Vector3(best.x, 0.0, best.y)
	r.going = Vector2.ZERO
	var to := (s - best).normalized()
	r.yaw = atan2(-to.x, -to.y)
	r.pitch = 0.0
	return best.distance_to(s) <= float(r.data["house"]["reach_m"])

func _initialize() -> void:
	registry()
	house()
	nineteen()
	contract()
	saves()
	await page()
	done("arsenal", ["registry", "house", "nineteen", "contract", "saves", "page"])

func registry() -> void:
	var d := rows()
	var tools: Array = d["tools"]
	var planned: Array = d["arsenal"]["planned"]
	var first: Array = tools.slice(0, 5).map(func(t: Dictionary) -> Array: return [t["id"], int(t["cents"]), int(t.get("key", 0)), t["act"]])
	ok(tools.slice(5).map(func(t: Dictionary) -> int: return int(t["cents"])) == [650000, 6000000, 25000, 120000, 280000, 90000, 200000, 400000], "they cost $6,500, $60,000, $250, $1,200, $2,800, $900, $2,000 and $4,000: a price is changed here, on purpose, or not at all")
	ok(tools.slice(5).map(func(t: Dictionary) -> String: return t["id"]) == MADE and tools.slice(5).all(func(t: Dictionary) -> bool: return not t.has("key") and t.has("stand") and t.has("tab") and d.has(t["id"]) and t.get("corn") == "ground"),
		"after them come the tools that are made since, each without one of the five keys, with a stand, a page of upgrades, numbers of its own, and what it cuts falls: %s" % [MADE])
	ok(first == FIRST.keys().map(func(id: String) -> Array: return [id, FIRST[id][0], FIRST[id][1], FIRST[id][2]]),
		"the five first tools are the game's tools, with the names, the prices, the keys 1-5 and the ways they had: %s" % [first])
	ok(tools.all(func(t: Dictionary) -> bool: return t["act"] in Rules.ACTS and t.has("icon") and t.has("role") and t.has("tier")),
		"every tool of the game has a way the rules know (%s), a picture, a role and a tier" % [Rules.ACTS])
	var ids: Array = (tools + planned).map(func(t: Dictionary) -> String: return t["id"])
	var other: Array = d["upgrades"].map(func(u: Dictionary) -> String: return u["id"]) + d["tabs"].map(func(t: Dictionary) -> String: return t["id"]).filter(func(id: String) -> bool: return not FIRST.has(id))
	ok(planned.size() == 14 - MADE.size() and ids.size() == 19 and ids.all(func(id: String) -> bool: return ids.count(id) == 1 and id.is_valid_ascii_identifier() and id == id.to_lower() and (FIRST.has(id) or id in MADE or not id in other)),
		"the rest of the fourteen are designed: nineteen names in all, each its own, none an upgrade's or a page's: %s" % [planned.map(func(t: Dictionary) -> String: return t["id"])])
	var roles: Array = d["arsenal"]["roles"]
	var tiers: Array = d["arsenal"]["tiers"].map(func(t: Dictionary) -> int: return int(t["id"]))
	ok((tools + planned).all(func(t: Dictionary) -> bool: return t["role"] in roles and int(t["tier"]) in tiers),
		"each has a role and a tier of the registry's own lists")
	var prices: Array = planned.map(func(t: Dictionary) -> int: return int(t["cents"]))
	var by_tier: Array = planned.map(func(t: Dictionary) -> Array: return [int(t["tier"]), int(t["cents"])])
	var sorted := by_tier.duplicate()
	sorted.sort()
	ok(prices.all(func(c: int) -> bool: return c > 0 and c % 100 == 0 and prices.count(c) == 1 and not c in FIRST.values().map(func(f: Array) -> int: return f[0])) and by_tier == sorted,
		"each of the fourteen has a price of its own in whole dollars, none that of another tool, and a dearer tier is never cheaper: %s" % [prices.map(func(c: int) -> int: return c / 100)])
	ok(planned.all(func(t: Dictionary) -> bool: return not t.has("key") and not t.has("act") and t.has("step")) and planned.filter(func(t: Dictionary) -> bool: return t["role"] == "utility").all(func(t: Dictionary) -> bool: return not t.has("corn")),
		"none of them has one of the five keys or a way of working yet, each names the Step that makes it, and the one that cuts nothing makes no corn")
	var wants: Array = (d["arsenal"]["template"] as Dictionary).keys()
	ok(tools.all(func(t: Dictionary) -> bool: return t.keys().all(func(k: String) -> bool: return k in wants)) and planned.all(func(t: Dictionary) -> bool: return t.keys().all(func(k: String) -> bool: return k in wants or k == "step")),
		"no tool says a thing the template does not explain: %s" % [wants])
	var moved := fresh(1, func(x: Dictionary) -> void: x["tools"].insert(1, {"id": "first_of_all", "icon": "rake", "cents": 100, "act": "rows", "role": "sweep", "tier": 1}))
	ok(range(1, 6).map(moved.keyed_tool) == FIRST.keys(), "FIXTURE: with another tool put before the rake in the list, 2 is still the rake: a key is the data's word and not a place in a list")
	var page_of: Control = load("res://src/view/picker.gd").new()
	var plain := fresh()
	page_of.build()
	page_of.begin(plain)
	page_of._sort()
	ok(page_of.order == FIRST.keys() + MADE, "the page of all tools has the game's own tools on it and no other: %s" % [page_of.order])
	page_of.free()
	# and the game has five, whatever is designed
	var r := fresh()
	r.qa = true
	ok(r.data["tools"].size() == 5 + MADE.size() and planned.all(func(t: Dictionary) -> bool: return r.tool(t["id"]).is_empty() and not r.usable(t["id"]) and not r.hold(t["id"])) and r.held == "hand",
		"what is only designed is no tool of the game: it is not in its list, and not even a QA run can hold it")
	part("registry")

func house() -> void:
	var d := rows()
	var all: Array = (d["tools"] + d["arsenal"]["planned"]).filter(func(t: Dictionary) -> bool: return t.has("stand"))
	var stands: Array = all.map(func(t: Dictionary) -> Vector2: return Vector2(float(t["stand"][0]), float(t["stand"][1])))
	var h: Dictionary = d["house"]
	var half := float(h["stand_half"])
	ok(all.size() == 18 and stands.all(func(s: Vector2) -> bool: return s.x - half >= float(h["x0"]) and s.x + half <= float(h["x1"]) and s.y - half >= float(h["z0"]) and s.y + half <= float(h["z1"])),
		"eighteen stands, every one inside the house")
	var apart := true
	for i in stands.size():
		for j in i:
			apart = apart and (absf(stands[i].x - stands[j].x) >= 2.0 * half + 0.45 or absf(stands[i].y - stands[j].y) >= 2.0 * half + 0.45)
	ok(apart, "no two of them nearer than a hand's width: each is looked at alone")
	var rake_at: Array = d["tools"].filter(func(t: Dictionary) -> bool: return t.has("stand") and t.has("key")).map(func(t: Dictionary) -> Array: return t["stand"])
	ok(rake_at == [[-4.2, 11.0], [-1.4, 11.0], [1.4, 11.0], [4.2, 11.0]], "the four that stood there stand where they stood: %s" % [rake_at])
	var floor := floor_of(d, stands)
	var reach := float(h["reach_m"])
	var far: Array = []
	for t: Dictionary in all:
		var s := Vector2(float(t["stand"][0]), float(t["stand"][1]))
		var near := INF
		for c: Vector2i in floor:
			near = minf(near, (Vector2(c) * 0.1).distance_to(s))
		if near > reach - 0.9:
			far.append([t["id"], snappedf(near, 0.01)])
	ok(far.is_empty(), "each can be walked up to from the door, with all eighteen standing, to well within the arm's reach of %.1f m: %s" % [reach, far])
	var way := range(roundi(float(h["z0"]) * 10.0) - 4, 101).all(func(z: int) -> bool: return range(-6, 7).all(func(x: int) -> bool: return floor.has(Vector2i(x, z))))
	ok(way, "and from the door straight to the back there is a way more than a metre wide: nothing stands in the door")
	part("house")

func nineteen() -> void:
	var r := let_out(fresh(1, with_all))
	r.data["player"]["carry"] = 10
	var ids: Array = r.data["tools"].map(func(t: Dictionary) -> String: return t["id"])
	ok(ids.size() == 19 and r.solids.size() >= 18, "FIXTURE: a farm with nineteen tools begins, and each stand is in the way as a stand is")
	ok(range(1, 6).map(r.keyed_tool) == FIRST.keys() and r.quick() == FIRST.keys() and r.keyed_tool(6) == "", "the five keys are the five first tools', and no sixth: %s" % [r.quick()])
	r.guide = r.asks.size()                            # (the first run is done; the rules do not ask for it: what keeps a new player from the house is the enclosure)
	var floor := floor_of(r.data, ids.filter(func(id: String) -> bool: return r.tool(id).has("stand")).map(func(id: String) -> Vector2: return r.stand(r.tool(id))))
	var got: Array = []
	var wrong: Array = []
	for id: String in ids:
		if id == "hand":
			continue
		if not before(r, floor, id) or r.offered() != id:
			wrong.append([id, "offered", r.offered(), r.place(), r.stand(r.tool(id)), r.ahead()])
			continue
		steps(r, 2)
		steps(r, 1, {"harvest": true})
		steps(r, 2)
		if r.owns(id) and r.gifts.get(id) == true and r.held == id and r.cents == 0:
			got.append(id)
		else:
			wrong.append([id, r.owns(id), r.held])
	ok(got.size() == 18 and wrong.is_empty(), "in the demo each of the eighteen is taken from its own stand for a press, for nothing, marked as a gift, and is in the hand: %s" % [wrong])
	ok(r.spare == ids[-1] and not r.tool(r.spare).has("key"), "the last one without a key that was held is the one to spare: %s" % r.spare)
	r.hold("rake")
	ok(r.held == "rake" and r.spare == ids[-1], "one of the five in the hand leaves the spare one what it was")
	var round: Array = []
	for i in 19:
		r.hold(r.next_tool(1))
		round.append(r.held)
	ok(round == ids.slice(2) + ids.slice(0, 2), "the wheel goes through all nineteen in the order of the data and comes round again")
	r.hold("hand")
	r.hold(r.next_tool(-1))
	ok(r.held == ids[-1], "and the other way from the hand to the last")
	# a paid game: the price, and nothing for nothing
	var p := let_out(fresh(1, paid))
	p.guide = p.asks.size()
	var dear: String = "solar_lance"
	before(p, floor, dear)
	p.cents = int(p.tool(dear)["cents"]) - 1
	steps(p, 2)
	steps(p, 1, {"harvest": true})
	steps(p, 2)
	ok(not p.owns(dear) and told(p).has("refused") and p.cents == int(p.tool(dear)["cents"]) - 1, "in a paid game a tool is not had for a cent less than its price, and nothing is taken for the asking")
	p.cents += 1
	steps(p, 1, {"harvest": true})
	steps(p, 2)
	ok(p.owns(dear) and p.cents == 0 and not p.gifts.has(dear) and p.held == dear, "with the price it is bought, for exactly that, and is no gift")
	ok(ids.filter(func(id: String) -> bool: return id != "hand" and id != dear).all(func(id: String) -> bool: return not p.owns(id)), "and no other came with it")
	# the page of its upgrades: there once the tool is the player's
	var t := let_out(fresh(1, func(d: Dictionary) -> void:
		with_all(d)
		d["tabs"].append({"id": "water_carver", "icon": "rake", "tool": "water_carver"})))
	var tabs0: Array = t.tabs().map(func(x: Dictionary) -> String: return x["id"])
	t.tools["water_carver"] = true
	var tabs1: Array = t.tabs().map(func(x: Dictionary) -> String: return x["id"])
	ok(tabs0 == ["common", "hand", "rake", "vacuum", "gun", "rocket"] and tabs1 == tabs0 + ["water_carver"] and not t.tab_open("rake") and t.tab_open("water_carver"),
		"FIXTURE: the five first tools keep their tabs, locked or not; the page of a later tool is there from the day the tool is the player's: %s" % [tabs1])
	part("nineteen")

## What a struck plant does is one rule for every tool (rules.gd _blow), whatever finds the plant.
func contract() -> void:
	var r := let_out(fresh(1, func(d: Dictionary) -> void:
		with_all(d)
		regions_world(d)))
	r.data["player"]["carry"] = 10
	r._add_up()
	var ids: Array = r.data["tools"].map(func(t: Dictionary) -> String: return t["id"])
	for id: String in ids:
		r.tools[id] = true
	var by_hand: Array = ids.filter(func(id: String) -> bool: return r.tool(id)["act"] in ["blow", "rows"])
	ok(by_hand.size() == 19 - 2 - MADE.size(), "%d tools find their plants as a hand or a rake does (the gun's and the rocket's own flight is tests/test_range.gd's, the lance's light tests/test_lance.gd's, the reapers' ring tests/test_orbit.gd's)" % by_hand.size())
	var lost: Array = []
	for id: String in by_hand:
		var first: int = front(r)
		stand_before(r, first)
		r.corn = r.carry()                             # a bag that is full
		r.hold(id)
		steps(r, 30)
		var cut0: int = r.harvested
		var lay0: int = r.field.lying + r.falling.size()
		for i in 12:
			steps(r, 1, {"harvest": true})
			steps(r, int(r.value(id + ".cooldown_ticks")) + 2)
			if r.harvested > cut0:
				break
		var cut: int = r.harvested - cut0
		steps(r, int(r.data["plant"]["land_ticks"]) + 2)
		if cut == 0 or r.corn != r.carry() or r.field.lying + r.falling.size() - lay0 != cut:
			lost.append([id, cut, r.corn, r.field.lying - lay0])
	ok(lost.is_empty(), "with a full bag every one of them strikes and cuts as it always does, the bag holds what it held, and each plant cut lies as one corn on the ground: %s" % [lost])
	var lay: int = r.field.lying
	r.pos = Vector3(beside(r, "stall").x, 0.0, beside(r, "stall").z)      # away, and a long time
	steps(r, 600)
	ok(r.field.lying == lay and lay > 0, "what lies there lies there: %d after ten seconds away" % lay)
	var shut := -1
	for id in r.field.hp.size():
		if r.field.hp[id] > 0 and not r.open_land(id):
			shut = id
			break
	var hurt: Array = []
	for id: String in ids:
		var was: int = r.field.hp[shut]
		var cut0: int = r.harvested
		r._blow(shut, {"plant": shut, "first": shut, "of": 1, "by": id if r.data.has(id) and (r.data[id] as Dictionary).has("damage") else "rake", "yaw": 0.0})
		if r.field.hp[shut] != was or r.harvested != cut0:
			hurt.append(id)
	ok(shut >= 0 and hurt.is_empty(), "a plant of a region that is not open loses nothing, whichever of the nineteen found it: %s" % [hurt])
	part("contract")

func saves() -> void:
	var r := let_out(fresh(1, with_all))
	var ids: Array = r.data["tools"].map(func(t: Dictionary) -> String: return t["id"])
	for id: String in ["rake", "water_carver", "whirlwind", "corn_magnet"]:
		r.tools[id] = true
	r.gifts["whirlwind"] = true
	r.hold("corn_magnet")
	r.hold("whirlwind")
	steps(r, 20)
	var text := JSON.stringify(Save.plain(r.to_save()))
	var back := let_out(fresh(1, with_all))
	back.from_save(Save.exact(JSON.parse_string(text)))
	ok(back.tools == r.tools and back.gifts == r.gifts and back.held == "whirlwind" and back.spare == "whirlwind", "what is owned, what was a gift, what is in the hand and what is to spare are saved and read: %s, %s" % [back.tools.keys(), back.spare])
	# the same save in a build that has five tools: nothing of it is the game's, and nothing of it is lost
	var old := let_out(fresh())
	old.from_save(Save.exact(JSON.parse_string(text)))
	ok(old.tools.keys() == ["rake"] and old.held == "hand" and old.spare == "" and old.later.keys().size() == 3 and old.later["whirlwind"] == true and old.later["corn_magnet"] == false,
		"a build that does not have three of them holds the hand, shows none of the three, and keeps them: %s" % [old.later])
	steps(old, 30)
	var again := JSON.stringify(Save.plain(old.to_save()))
	var home := let_out(fresh(1, with_all))
	home.from_save(Save.exact(JSON.parse_string(again)))
	ok(home.tools == r.tools and home.gifts == r.gifts and home.later.is_empty(), "written by that build and read by one that has them, all four are the player's again, and the gift is a gift: %s" % [home.tools.keys()])
	# the three saves share one set of rules (main.gd): a farm that begins after that one owns nothing of it (found by the QA of this Step)
	old.spare = "rake"
	old.begin(rows(), 1)
	ok(old.later.is_empty() and old.later_owned.is_empty() and old.spare == "" and not (old.to_save()["tools"] as Dictionary).has("whirlwind"),
		"the same rules begin another farm: nothing of the farm before is in it, and nothing of it is written into its save")
	# and what was bought for a tool this build does not have
	var rich: Dictionary = JSON.parse_string(text)
	rich["owned"]["lance_focus"] = 2
	rich["owned"]["../../etc"] = 3
	rich["tools"]["a b"] = true
	var thin := let_out(fresh())
	thin.from_save(Save.exact(rich))
	var out: Dictionary = thin.to_save()
	ok(thin.later_owned == {"lance_focus": 2} and not thin.owned.has("lance_focus") and int(out["owned"]["lance_focus"]) == 2 and not (out["owned"] as Dictionary).has("../../etc") and not (out["tools"] as Dictionary).has("a b"),
		"an upgrade this build does not know is kept with its level and written back; a name that is no name is not: %s" % [thin.later_owned])
	var fresh_one := fresh()
	ok(fresh_one.later.is_empty() and fresh_one.spare == "" and not (fresh_one.to_save()["tools"] as Dictionary).has("whirlwind"), "a new farm has nothing of another's")
	ok(ids.size() == 19, "FIXTURE: nineteen tools were there")
	part("saves")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func press(key: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await ticks(4)

## The page of all tools in the real scene, with the keys.
func page() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.data_change = with_all
	root.add_child(main)
	await ticks(6)
	var r: RefCounted = main.rules
	let_out(r)
	var bar: Control = main.hud.bar
	ok(bar.slots.keys() == FIRST.keys() and not bar.has_spare() and not bar.has_more() and bar.extras == 0, "with the hand alone the row has its five places and nothing more")
	var wide0: float = bar.size.x
	await press(KEY_Q)
	var pick: Control = main.picker
	ok(main.page == "tools" and pick.visible and pick.order.size() == 19 and pick.order[0] == "hand" and pick.cells.size() == 19, "Q opens the page of all tools: nineteen of them, the hand first")
	var glass: Vector2 = pick.size
	var rects: Array = pick.cells.values()
	var clear := true
	for i in rects.size():
		clear = clear and Rect2(Vector2.ZERO, glass).encloses(rects[i]) and (rects[i] as Rect2).size.x >= 56.0
		for j in i:
			clear = clear and not (rects[i] as Rect2).intersects(rects[j])
	ok(clear and pick.across() == 7, "all nineteen are on the glass (%s), none on another, none smaller than a thumb: seven in a row" % [glass])
	pick.take("solar_lance")
	await ticks(3)
	ok(main.page == "tools" and r.held == "hand", "a press on one that is not the player's takes nothing and leaves the page open")
	await press(KEY_Q)
	ok(main.page == "" and not pick.visible, "Q shuts it again")
	for id: String in ["rake", "crescent_scythe", "solar_lance"]:
		r.tools[id] = true
	await ticks(3)
	ok(bar.has_more() and not bar.has_spare() and bar.extras == 1 and bar.size.x > wide0, "once a tool without a key is the player's, the grid is at the end of the row")
	await press(KEY_Q)
	ok(pick.order.slice(0, 4) == ["hand", "rake", "solar_lance", "crescent_scythe"], "the player's own come first on the page, in the order of the data: %s" % [pick.order.slice(0, 5)])
	pick.take("solar_lance")
	await ticks(4)
	ok(main.page == "" and r.held == "solar_lance" and r.spare == "solar_lance", "a press on one of the player's takes it into the hand at once and shuts the page")
	await ticks(3)
	ok(bar.has_spare() and bar.extras == 2, "and it has the place to spare in the row")
	ok(main.touch.buttons.get("tool:spare") == bar.spare and main.touch.buttons.get("tools") == bar.more, "a thumb has both places")
	main._press("tool:hand")
	await ticks(3)
	main._press("tool:spare")
	await ticks(3)
	ok(r.held == "solar_lance", "a thumb on the place to spare takes that tool")
	main._press("tools")
	await ticks(3)
	ok(main.page == "tools" and not main.hud.visible, "and one on the grid opens the page, over the farm and without the rest of the glass")
	main._go_on()
	await ticks(3)
	await press(KEY_2)
	ok(r.held == "rake", "2 is the rake, as it was")
	await press(KEY_6)
	ok(r.held == "solar_lance", "6 is the one to spare")
	await press(KEY_Q)
	ok(pick.at == "solar_lance", "opened again, the keys are on the one in the hand")
	await press(KEY_A)
	ok(pick.at == "rake" and main.page == "tools", "the keys of walking go from one to the next")
	await press(KEY_F)
	ok(main.page == "" and r.held == "rake", "and the key that strikes takes the one they are on")
	await press(KEY_Q)
	await press(KEY_D)
	await press(KEY_D)
	await press(KEY_D)
	await press(KEY_F)
	ok(main.page == "tools" and r.held == "rake" and pick.at == pick.order[4], "on one that is not the player's it takes nothing")
	await press(KEY_Q)
	await press(KEY_Q)
	await press(KEY_5)
	ok(main.page == "tools" and r.held == "rake", "a key of the five whose tool is not the player's is refused as a press on it is: the page stays")
	await press(KEY_1)
	ok(main.page == "" and r.held == "hand", "and one whose tool is theirs takes it from the page as from the farm")
	# the key is the data's word in the game's own hands too (main.gd _tool_of), and not a place in the list
	r.data["tools"].insert(1, {"id": "first_of_all", "icon": "rake", "cents": 100, "act": "rows", "role": "sweep", "tier": 1})
	var two := InputEventKey.new()
	two.keycode = KEY_2
	two.physical_keycode = KEY_2
	two.pressed = true
	ok(main._tool_of(two) == "rake", "FIXTURE: with another tool put before the rake in the list, the key 2 is still the rake's in the game: %s" % main._tool_of(two))
	r.data["tools"].remove_at(1)
	ok(main.sheet._keys.has("tools") and main.settings.keys.has("tools") and main.settings.keys.has("tool_spare"), "the settings have the page's key among those that can be changed")
	var all_keys: Array = main.settings.keys.values()
	ok(all_keys.all(func(k: int) -> bool: return all_keys.count(k) == 1), "and no two things share a key")
	# a player who had given Q and 6 away before there was a page of tools
	var Settings: GDScript = load("res://src/settings.gd")
	var theirs: Dictionary = Settings.KEYS.duplicate()
	theirs.erase("tools")
	theirs.erase("tool_spare")
	theirs["jump"] = KEY_Q
	theirs["robot"] = KEY_6
	Save._keep(Settings.PATH, JSON.stringify({"look": 1.0, "keys": theirs}))
	var read: RefCounted = Settings.new()
	read.read()
	var now: Array = read.keys.values()
	ok(read.keys["jump"] == KEY_Q and read.keys["robot"] == KEY_6 and read.keys["tools"] != KEY_Q and read.keys["tool_spare"] != KEY_6 and now.all(func(k: int) -> bool: return now.count(k) == 1),
		"their Q and their 6 stay theirs, and the two new things take keys that were free: %s, %s" % [OS.get_keycode_string(read.keys["tools"]), OS.get_keycode_string(read.keys["tool_spare"])])
	Save._drop(Settings.PATH)
	main.queue_free()
	await create_timer(0.3).timeout
	part("page")
