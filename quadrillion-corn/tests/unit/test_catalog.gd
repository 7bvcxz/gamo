extends SceneTree
## Step 13: the trillion-corn world is a SCHEDULE, not a list. Exact total, no overlap, huge indices, nothing materialized,
## a progression graph with no circular lock and a reachable path, typed rewards.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Areas = preload("res://scripts/Areas.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const World = preload("res://scripts/World.gd")

func _initialize() -> void:
	var k := Kit.new("test_catalog")
	# ---- the total
	k.eq(Areas.TOTAL, 1_000_000_000_000, "the world holds one trillion corn")
	k.eq(Areas.total(), Areas.TOTAL, "the schedule's groups sum to EXACTLY 10^12 (tutorial and every region included)")
	k.eq(Areas.named_total(), 100 + 3000 + 5000 + 5500 + 7000, "the named regions: 100, 3,000, 5,000, 5,500, 7,000")
	var b: Dictionary = Areas.bulk()
	k.ok(int(b["n"]) > 0 and int(b["cap"]) == Areas.MAX_CAP and int(b["remainder"]) >= 0 and int(b["remainder"]) < Areas.MAX_CAP, "the bulk group and a last remainder region absorb whatever is left (%d x %d + %d)" % [int(b["n"]), int(b["cap"]), int(b["remainder"])])
	var counted: int = 0
	var n_regions: int = Areas.region_count()
	k.ok(n_regions > 1_000_000 and n_regions < 2_000_000, "about a million regions exist (%d) and none of them was built to say so" % n_regions)
	# the prefix sum is consistent with capacity() at sampled indices, and offset(region_count) is the total
	k.eq(Areas.offset(n_regions), Areas.TOTAL, "the offset after the last region is the total")
	var prev_off: int = 0
	var monotone: bool = true
	var gapless: bool = true
	for i in range(0, n_regions, 4999):
		var off: int = Areas.offset(i)
		if off < prev_off:
			monotone = false
		prev_off = off
		if Areas.offset(i + 1) != off + Areas.capacity(i) and i + 1 <= n_regions:
			gapless = false
	k.ok(monotone and gapless, "offsets rise and every region starts exactly where the previous one ends (no overlap, no gap) at sampled indices")
	for i in [0, 1, 4, 5, 14, 15, 114, 115, 1114, 1115, n_regions / 2, n_regions - 2, n_regions - 1]:
		k.eq(Areas.offset(i + 1) - Areas.offset(i), Areas.capacity(i), "region %d: its capacity is the difference of its prefix sums" % i)
		# every corn id of the region belongs to it, and to nothing else
		var first: int = Areas.offset(i)
		var last: int = Areas.offset(i + 1) - 1
		k.eq(Areas.region_of_corn(first), i, "region %d: its first corn id maps back to it" % i)
		k.eq(Areas.region_of_corn(last), i, "region %d: its last corn id maps back to it" % i)
		if i + 1 < n_regions:
			k.eq(Areas.region_of_corn(last + 1), i + 1, "region %d: the next corn id belongs to region %d" % [i, i + 1])
	k.eq(Areas.region_of_corn(0), 0, "corn 0 is the tutorial's")
	k.eq(Areas.region_of_corn(Areas.TOTAL - 1), n_regions - 1, "the very last corn is the last region's")
	k.eq(Areas.region_of_corn(Areas.TOTAL), -1, "there is no corn past the total")
	k.eq(Areas.capacity(n_regions), -1, "there is no region past the last")
	# ---- a huge index builds in O(1) and generates a real area
	var big: int = n_regions - 3
	var a: Dictionary = Areas.build(big)
	k.eq(int(a["count"]), Areas.capacity(big), "a huge-index region's description carries its own capacity")
	k.ok(int(a["size"].x) * int(a["size"].y) >= int(a["count"]), "...in a grid with room for every plant")
	k.ok(Vector2(a["origin"]).x < 4_000_000.0 and Vector2(a["origin"]).y < 4_000_000.0, "...at a world coordinate float32 still resolves (%s)" % str(a["origin"]))
	var w := World.new()
	w.register_area("late", a)
	var t0: int = Time.get_ticks_usec()
	var near: Array = w.plants_near("late", Vector2(a["origin"]) + Vector2(10.0, 10.0), 3.0)
	var took: float = float(Time.get_ticks_usec() - t0) / 1000.0
	k.ok(near.size() > 0 and took < 50.0, "plants of a late region are generated lazily on demand (%d plants, %.1f ms)" % [near.size(), took])
	var info: Dictionary = w.info("late")
	var ids := {}
	var dup: bool = false
	for p: Dictionary in near:
		if ids.has(p["uid"]):
			dup = true
		ids[p["uid"]] = true
	k.ok(not dup, "no plant appears twice")
	# distinct layouts, distinct places: two neighbouring regions share nothing
	var r1: Dictionary = Areas.build(2000)
	var r2: Dictionary = Areas.build(2001)
	k.ok(Vector2(r1["origin"]) != Vector2(r2["origin"]) and int(r1["seed"]) != int(r2["seed"]), "two catalog regions differ in place and seed")
	var rect1 := Rect2(Vector2(r1["origin"]), Vector2(r1["size"]))
	var rect2 := Rect2(Vector2(r2["origin"]), Vector2(r2["size"]))
	k.ok(not rect1.grow(8.0).intersects(rect2.grow(8.0)), "...and their fenced areas do not touch")
	var overlap: int = 0
	for i in range(1990, 2200):
		var ri: Rect2 = Rect2(Vector2(Areas.build(i)["origin"]), Vector2(Areas.build(i)["size"]))
		for j in range(i + 1, mini(i + 4, 2200)):
			if ri.intersects(Rect2(Vector2(Areas.build(j)["origin"]), Vector2(Areas.build(j)["size"]))):
				overlap += 1
	k.eq(overlap, 0, "no two of 210 neighbouring regions overlap in the world")
	# ---- the named regions are the real, playable ones, and their sizes hold their plants
	for i in Areas.named_count():
		var nm: String = Areas.name_of(i)
		var ar: Dictionary = Areas.build(i)
		k.ok(int(ar["size"].x) * int(ar["size"].y) >= int(ar["count"]), "%s: the grid holds its %d plants" % [nm, int(ar["count"])])
	# named regions are distinct layouts (not one grid cloned): sizes and seeds all differ
	var sig := {}
	for nm in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		sig["%s|%d" % [str(Defs.AREAS[nm]["size"]), int(Defs.AREAS[nm]["seed"])]] = true
	k.eq(sig.size(), 4, "the four farms differ in size and seed")
	# ---- progression: a DAG with a reachable path and branching
	var all_clear: Dictionary = Areas.reachable_from_start()
	k.eq(all_clear.size(), Areas.named_count(), "every named area is reachable from the tutorial by clearing in some order (no circular lock)")
	k.ok(Areas.unlocked("tutorial", {}), "the tutorial needs nothing")
	k.ok(not Areas.unlocked("farm_1", {}), "the first farm needs the tutorial cleared")
	k.ok(Areas.unlocked("farm_1", {"tutorial": true}), "...and opens when it is")
	k.ok(Areas.unlocked("farm_2", {"farm_1": true}) and Areas.unlocked("farm_3", {"farm_1": true}), "clearing the first farm opens TWO regions: the player chooses")
	k.ok(Areas.unlocked("farm_4", {"farm_2": true}) and Areas.unlocked("farm_4", {"farm_3": true}), "farm_4 opens from EITHER of them (not one forced line)")
	k.ok(not Areas.unlocked("farm_4", {"farm_1": true}), "...but not from the first farm alone")
	var order: Array = []
	var cl := {}
	var guard: int = 0
	while cl.size() < Areas.named_count() and guard < 20:
		guard += 1
		for i in Areas.named_count():
			var nm2: String = Areas.name_of(i)
			if not cl.has(nm2) and Areas.unlocked(nm2, cl):
				cl[nm2] = true
				order.append(nm2)
	k.ok(order.size() == Areas.named_count() and order[0] == "tutorial", "a valid clearing order exists and starts at the tutorial (%s)" % ", ".join(order))
	# ---- rewards are typed data with explicit scope
	var kinds := {}
	for i in Areas.named_count():
		var rw: Dictionary = Areas.NAMED[i]["reward"]
		kinds[rw["kind"]] = true
		if rw["kind"] == "bonus":
			k.ok(["local", "global"].has(rw["scope"]) and Stats_has(rw["stat"]) and rw["amount"] > 0, "%s: a bonus names its scope, a real stat and a positive amount" % Areas.name_of(i))
		if rw["kind"] == "tool":
			k.ok(Stats_tool(rw["id"]), "%s: a tool reward names a real tool" % Areas.name_of(i))
	k.ok(kinds.has("bonus") and kinds.has("tool") and kinds.has("key"), "rewards of several kinds (bonus, tool, key; golden corn is a finite catalog, not an area reward) are described as data")
	var scopes := {}
	for i in Areas.named_count():
		if Areas.NAMED[i]["reward"]["kind"] == "bonus":
			scopes[Areas.NAMED[i]["reward"]["scope"]] = true
	k.eq(scopes.size(), 2, "both a local and a global bonus exist")
	# the HUD shows the ACTIVE area only: the catalog never offers a global counter to the gameplay HUD
	k.ok(not Defs.HUD_BY_AREA["farm_1"].has("world_total"), "the gameplay HUD has no global counter")
	quit(k.finish())

func Stats_has(id: String) -> bool:
	return Defs.EXTRA_STATS.has(id) or preload("res://scripts/Stats.gd").index_of(id) >= 0

func Stats_tool(id: String) -> bool:
	return not preload("res://scripts/Stats.gd").tool_of(id).is_empty()
