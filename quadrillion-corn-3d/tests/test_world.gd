extends "res://tests/kit.gd"
## Step 24 (#257): the world of regions. World -> Region -> Cluster -> cells, from the plan (data/world_regions.json). DEVELOPMENT: the published game
## is the world of two rings, and this one stays behind a switch until its gates work. What is asked here: the plan is whole (ids, geometry, gates);
## the same fourteen fields stand on it with exactly their plants, each inside its own region on ground that is not kept for anything else; nobody
## leaves a region but by its gate, and every field and every gate can be walked to once the gates before it are open; and a farm of the world of
## rings is carried over field by field, plant for plant.
const Plan := preload("res://src/world_plan.gd")
const Field := preload("res://src/field.gd")
const REGIONS_MAP := 2975393486            # the corn of the plan regions-1: which cell is which field's. It changes when the plan or the generator does, and then on purpose
const REGIONS_PLAN := 516716170            # and the plan itself: regions, ground, fields, gates, seed
const RINGS_MARK := 2069411872             # the published world: tests/test_field.gd has the same number

func plan_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))

func regions(luck_seed := 1) -> RefCounted:
	return let_out(fresh(luck_seed, func(d: Dictionary) -> void:
		d["world"]["layout"] = "regions"
		d["world_plan"] = plan_data()))      # (what is asked here is not about the enclosure a farm begins in: tests/test_pen.gd)

## Every cell one comes to from `from`, going from a cell to its four neighbours. `through` says whether a cell can be stood on; `open` which gates are.
func flood(p: RefCounted, from: int, through: Callable, open: Array) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(p.grid * p.grid)
	var todo := PackedInt32Array([from])
	seen[from] = 1
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		for d: int in [1, -1, p.grid, -p.grid]:
			var n := c + d
			if n < 0 or n >= seen.size() or seen[n] != 0 or (absi(d) == 1 and n / p.grid != c / p.grid) or not through.call(n):
				continue
			var how: String = p.crossing(c, n)
			if how == "closed" or (how != "" and not open.has(how.trim_prefix("gate:"))):
				continue
			seen[n] = 1
			todo.append(n)
	return seen

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	the_plan()
	the_corn()
	the_ways()
	the_rules()
	carried_over()
	done("world", ["the_plan", "the_corn", "the_ways", "the_rules", "carried_over"])

func the_plan() -> void:
	var p := Plan.new()
	var d := plan_data()
	p.read(d, rows()["world"]["hub"])
	ok(p.problems().is_empty(), "the plan has nothing wrong with it (%s)" % [p.problems()])
	ok(p.regions.size() == 4 and d["chain"] == ["homestead", "hills", "ridge", "coast"] and p.gates.size() == 3, "four regions in one chain, with a gate from each to the next")
	var rings := Field.new()
	rings.plant(rows()["world"], 100)
	var was := {}
	for c: Dictionary in rings.clusters:
		was[c["id"]] = int(c["size"])
	var now := {}
	var by_region := {}
	for c: Dictionary in d["clusters"]:
		now[c["id"]] = int(c["size"])
		by_region[c["region"]] = int(by_region.get(c["region"], 0)) + 1
	ok(now == was and now.size() == 14 and now.values().reduce(func(a: int, b: int) -> int: return a + b) == 62100, "the same fourteen fields as in the world of rings, each with its size: 62,100 plants")
	ok(by_region == {"homestead": 4, "hills": 3, "ridge": 3, "coast": 4}, "the first field and three more in Homestead, three in the Hills, three on the Ridge, four at the Coast (%s)" % [by_region])
	# a plan with something wrong is told so
	var bad: Dictionary = plan_data()
	bad["regions"][1]["rect"] = [-262, -80, -58, 120]
	bad["gates"][1]["first"] = -62
	bad["gates"][1]["after"] = -58
	bad["clusters"][3]["size"] = 3002
	bad["clusters"][4]["id"] = "f01"
	var q := Plan.new()
	q.read(bad, rows()["world"]["hub"])
	var said := "; ".join(q.problems())
	ok(said.contains("lie on each other") and said.contains("gate g2") and said.contains("whole blocks do not make") and said.contains("used twice") and said.contains("and not 62100"), "a plan with regions on each other, a gate at a corner, a size that is no whole blocks, an id used twice and a wrong sum is told each of them (%d things)" % q.problems().size())
	part("the_plan")

func the_corn() -> void:
	var r := regions()
	var f: RefCounted = r.field
	var p: RefCounted = r.plan
	var counts := {}
	var wrong := 0
	var strip := 0
	var margin := int(p.data["margin"])
	for i in f.cluster_of.size():
		var k := int(f.cluster_of[i])
		if k == 0:
			continue
		counts[k] = int(counts.get(k, 0)) + 1
		var c: Dictionary = f.clusters[k - 1]
		var ground := int(p.ground[i])
		if p.region_at(i) != p.place(c["region"]) or (ground != p.OPEN and not (c.has("starter") and ground == p.HUB)):
			wrong += 1
		var rect: Array = p.regions[p.region_at(i)]["rect"] if p.region_at(i) >= 0 else [0, 0, 0, 0]
		var col: int = i % f.grid - p.half
		var row: int = i / f.grid - p.half
		if col < int(rect[0]) + margin or col >= int(rect[2]) - margin or row < int(rect[1]) + margin or row >= int(rect[3]) - margin:
			strip += 1
	var exact := true
	for k in f.clusters.size():
		exact = exact and int(counts.get(k + 1, 0)) == int(f.clusters[k]["size"]) and f.cells_of(k).size() == int(f.clusters[k]["size"])
	ok(exact and f.hp.count(100) == 62100 and f.clusters.size() == 14, "every field has exactly its plants on the map: 62,100 standing")
	ok(f.clusters.map(func(c: Dictionary) -> String: return c["id"]) == ["f01", "f02", "f03", "f04", "f05", "f06", "f07", "f08", "f09", "f10", "f11", "f12", "f13", "f00"], "the fields keep their order: f01 to f13, then the first field")
	ok(wrong == 0, "every plant stands in its own field's region, on ground that is kept for nothing else (%d do not)" % wrong)
	ok(strip == 0, "none stands in the strip of %d cells along a boundary (%d do)" % [margin, strip])
	var whole := true
	for k in f.clusters.size():
		var cells: PackedInt32Array = f.cells_of(k)
		var mine := {}
		for c in cells:
			mine[c] = true
		var seen := {cells[0]: true}
		var todo: Array[int] = [cells[0]]
		while not todo.is_empty():
			var c: int = todo.pop_back()
			for d: int in [1, -1, f.grid, -f.grid]:
				if mine.has(c + d) and not seen.has(c + d):
					seen[c + d] = true
					todo.append(c + d)
		whole = whole and seen.size() == cells.size()
	ok(whole, "every field is one piece")
	var solid := 0
	for b: Rect2 in r.solids:
		for i in f.cluster_of.size():
			if f.cluster_of[i] != 0 and b.has_point(f.centre(i)):
				solid += 1
	ok(solid == 0 and p.region_at(f.at(r.place())) == p.place("homestead") and p.walkable(f.at(r.place())) and not f.standing(f.at(r.place())), "no plant stands in a building, and the player begins on open ground in Homestead")
	var again := regions(99)
	ok(again.field.mark() == f.mark() and again.field.cluster_of == f.cluster_of and f.mark() == REGIONS_MAP and p.mark() == REGIONS_PLAN, "the map is the same whatever the luck, and the same as it was drawn: it follows from the plan and its own seed (map %d, plan %d)" % [f.mark(), p.mark()])
	ok(fresh().field.mark() == RINGS_MARK and fresh().plan == null and not fresh().to_save().has("fields"), "and the published world of two rings is what it was, to the cell")
	# the starter field and the hub are where they were
	var rings: RefCounted = fresh().field
	var a: Dictionary = rings.clusters[-1]
	var b: Dictionary = f.clusters[-1]
	ok(a["id"] == "f00" and b["id"] == "f00" and Vector2(float(a["x"]), float(a["z"])) == Vector2(float(b["x"]), float(b["z"])) and int(b["size"]) == 100, "the first field of a hundred is where it was, before the door")
	part("the_corn")

func the_ways() -> void:
	var r := regions()
	var f: RefCounted = r.field
	var p: RefCounted = r.plan
	var from: int = f.at(r.place())
	var ground := func(c: int) -> bool: return p.walkable(c)
	var solid := func(c: int) -> bool: return r.solids.any(func(b: Rect2) -> bool: return b.has_point(f.centre(c)))
	var by_foot := func(c: int) -> bool: return p.walkable(c) and not f.standing(c) and not solid.call(c)
	var names: Array = p.regions.map(func(x: Dictionary) -> String: return x["id"])
	# with corn cut wherever one likes: the ground and the boundaries alone
	var reach := {}
	for open: Array in [[], ["g1"], ["g1", "g2"], ["g1", "g2", "g3"]]:
		var seen := flood(p, from, ground, open)
		var got := {}
		for i in seen.size():
			if seen[i] != 0:
				got[names[p.region_at(i)]] = true
		reach[open.size()] = names.filter(func(n: String) -> bool: return got.has(n))
	ok(reach[0] == ["homestead"] and reach[1] == ["homestead", "hills"] and reach[2] == ["homestead", "hills", "ridge"] and reach[3] == ["homestead", "hills", "ridge", "coast"], "however much corn is cut, nobody leaves a region but by its gate: with no gate open Homestead, then one region more for each gate in its order (%s)" % [reach])
	ok(flood(p, from, ground, ["g2", "g3"]).count(1) == flood(p, from, ground, []).count(1) and flood(p, from, ground, ["g1", "g3"]).count(1) == flood(p, from, ground, ["g1"]).count(1), "a later gate that is open is of no use before the earlier ones")
	var all := flood(p, from, ground, ["g1", "g2", "g3"])
	var lost := 0
	for i in all.size():
		if p.walkable(i) and all[i] == 0:
			lost += 1
	ok(lost == 0, "with every gate open, every piece of ground that can be stood on can be walked to: beyond the pass, beyond both bridges (%d cells can not)" % lost)
	# without cutting anything: the lanes
	var walked := flood(p, from, by_foot, ["g1", "g2", "g3"])
	var missed: Array = []
	for k in f.clusters.size():
		var touched := false
		for c in f.cells_of(k):
			if [1, -1, f.grid, -f.grid].any(func(d: int) -> bool: return walked[c + d] != 0):
				touched = true
				break
		if not touched:
			missed.append(f.clusters[k]["id"])
	ok(missed.is_empty(), "without cutting one plant, every field can be walked up to by the lanes (not: %s)" % [missed])
	var gates_ok := true
	for g: Dictionary in p.gates:
		var where: Dictionary = p.gate_place(g)
		for side: float in [-1.0, 1.0]:
			for far: float in [0.4, 2.0, 4.0]:
				var c: int = f.at((where["at"] as Vector2) + (where["through"] as Vector2) * side * far)
				gates_ok = gates_ok and walked[c] != 0 and int(p.ground[c]) == p.LANE
		gates_ok = gates_ok and float(where["wide_m"]) >= 3.2
	ok(gates_ok, "every gate is at least 3.2 m wide and has a lane on both sides, four metres deep, that can be walked without cutting")
	var home := flood(p, from, by_foot, [])
	var g1: Dictionary = p.gate_place(p.gates[0])
	ok(home[f.at((g1["at"] as Vector2) - (g1["through"] as Vector2) * 0.4)] != 0 and ["f00", "f01", "f02", "f03"].all(func(id: String) -> bool:
		var k: int = f.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)
		for c in f.cells_of(k):
			if [1, -1, f.grid, -f.grid].any(func(d: int) -> bool: return home[c + d] != 0):
				return true
		return false), "in Homestead, with no gate open, the first gate and all four fields can be walked up to")
	var machine := Vector2(float(r.data["machine"]["x"]), float(r.data["machine"]["z"]) + 1.6)
	var stall := Vector2(float(r.data["stall"]["x"]), float(r.data["stall"]["z"]) + 1.2)
	ok(home[f.at(machine)] != 0 and home[f.at(stall)] != 0 and home[f.at(Vector2(0, 4.6))] != 0, "and the machine, the stall and the house, as before")
	ok(p.crossing(p.id(-61, -70), p.id(-60, -70)) == "gate:g1" and p.crossing(p.id(-61, -40), p.id(-60, -40)) == "closed" and p.crossing(p.id(0, -81), p.id(0, -80)) == "closed" and p.crossing(p.id(139, 0), p.id(140, 0)) == "closed" and p.crossing(p.id(0, 0), p.id(1, 0)) == "", "a step is asked: through the first gate, against the fence beside it, against the Coast (no gate from Homestead), out of the world, and within a region")
	part("the_ways")

func the_rules() -> void:
	var r := regions()
	ok(r.region() == "homestead" and r.plan != null and r.field.grid == 576, "the rules know the region the player stands in")
	var every := true
	for k in r.field.clusters.size():
		every = every and not r.buff(k).is_empty()
	ok(every and r.buff(r.field.starter())["stat"] == "harvest", "every field gives what it gave, by its name")
	var south: int = r.field.cells_of(0)[-1]             # a plant of the first big field's last row: nothing stands south of it
	stand_before(r, south)
	var before: int = r.harvested
	steps(r, 200, {"harvest": true})
	ok(r.harvested > before, "corn is cut in it as ever (%d plants in 200 ticks)" % (r.harvested - before))
	var s: Dictionary = Save.exact(Save.plain(r.to_save()))
	ok(s.has("fields") and not s.has("corn_now") and s["world"] == "regions-1" and (s["fields"] as Dictionary).size() == 14, "its save has the corn field by field, and says which world it is")
	var back := regions()
	back.from_save(s)
	ok(back.field.hp == r.field.hp and back.harvested == r.harvested and back.pos == r.pos and back.carried == "" and Array(back.field.cut) == Array(r.field.cut), "read again it is the same farm to the plant, and the player stands where they stood")
	part("the_rules")

func carried_over() -> void:
	# a farm in the world of rings, played a while: some fields cleared, some plants struck, some cut
	var a := fresh(3)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for k in a.field.clusters.size():
		var cells: PackedInt32Array = a.field.cells_of(k)
		var id: String = a.field.clusters[k]["id"]
		for i in cells.size():
			var hp := 100
			if id in ["f00", "f01", "f07"]:
				hp = 0                                    # cleared
			elif id == "f11":
				hp = 100                                  # untouched
			else:
				var d := dice.randf()
				hp = 0 if d < 0.25 else (60 if d < 0.35 else (20 if d < 0.40 else 100))
			a.field.hp[cells[i]] = hp
	a._regrow(a.field.hp)
	a._count_up()
	a.cents = 123456
	a.corn = 17
	a.tools = {"rake": true, "vacuum": true}
	a.held = "vacuum"
	a.owned = {"hand": 1, "quick": 2}
	a.guide = 6
	a.tick = 54321
	a.harvested = 9999
	a.pos = Vector3(40.0, 0, -60.0)
	var hist := func(r: RefCounted) -> Dictionary:
		var out := {}
		for k in r.field.clusters.size():
			var h := {0: 0, 20: 0, 60: 0, 100: 0}
			for c in r.field.cells_of(k):
				h[int(r.field.hp[c])] = int(h.get(int(r.field.hp[c]), 0)) + 1
			out[r.field.clusters[k]["id"]] = h
		return out
	var was: Dictionary = hist.call(a)
	var saved: Dictionary = Save.exact(Save.plain(a.to_save()))
	var b := regions()
	b.from_save(saved)
	var now: Dictionary = hist.call(b)
	ok(now == was, "a farm of the world of rings, read in the world of regions: every field has as many standing, struck and cut plants as before (f02 %s, f09 %s)" % [was["f02"], was["f09"]])
	var cleared_a: Array = range(a.field.clusters.size()).filter(a.cleared).map(func(k: int) -> String: return a.field.clusters[k]["id"])
	var cleared_b: Array = range(b.field.clusters.size()).filter(b.cleared).map(func(k: int) -> String: return b.field.clusters[k]["id"])
	ok(cleared_b == cleared_a and cleared_a == ["f01", "f07", "f00"] and b.lasting == a.lasting and not b.lasting.is_empty(), "the fields that were cleared are cleared, and what they gave for good is given once: %s" % [b.lasting])
	ok(b.carried == "rings" and b.pos == Vector3(float(b.data["spawn"]["x"]), 0, float(b.data["spawn"]["z"])) and b.region() == "homestead" and b.going == Vector2.ZERO, "the player, who stood where another field is now, stands before the door")
	ok(b.cents == 123456 and b.corn == 17 and b.tools == {"rake": true, "vacuum": true} and b.held == "vacuum" and b.owned.get("quick") == 2 and b.guide == 6 and b.tick == 54321 and b.harvested == 9999, "money, the bag, the tools, the upgrades, the first run, the clock and the count are as they were")
	var twice := regions()
	twice.from_save(Save.exact(Save.plain(b.to_save())))
	ok(hist.call(twice) == was and twice.field.hp == b.field.hp and twice.carried == "" and twice.lasting == a.lasting, "saved there and read again: the same farm to the plant, carried once and not twice")
	var plants_a := 0
	var plants_b := 0
	for id: String in was:
		plants_a += int(was[id][100]) + int(was[id][60]) + int(was[id][20])
		plants_b += int(now[id][100]) + int(now[id][60]) + int(now[id][20])
	ok(plants_a == plants_b and b.field.hp.count(0) == b.field.hp.size() - plants_b, "%d plants stand on both, and no cell of the new map has a plant that no field has" % plants_b)
	# the map of 0.1.2, before there was a first field
	var old: Dictionary = saved.duplicate(true)
	old["map"] = a.field.mark_before_starter()
	var c := regions()
	c.from_save(old)
	ok(c.carried == "rings" and hist.call(c)["f00"] == {0: 0, 20: 0, 60: 0, 100: 100} and hist.call(c)["f02"] == was["f02"], "a save of the map before the first field: the first field is whole, and the rest is carried")
	var unknown: Dictionary = saved.duplicate(true)
	unknown["map"] = 12345
	var e := regions()
	e.from_save(unknown)
	ok(e.field.hp.count(100) == 62100 and e.carried == "" and e.cents == 123456, "a save of a map nobody knows: its corn is not put on this one, which stands whole; the rest is read")
	part("carried_over")
