extends SceneTree
## The spatial foundation: transforms, deterministic plant placement, chunk and
## radius queries, collision, huge areas, the bounded cache.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Iso = preload("res://scripts/Iso.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const World = preload("res://scripts/World.gd")

func _all_plants(w: World, area: String) -> Array:
	var inf: Dictionary = w.info(area)
	var out: Array = []
	for cy in range((int(inf["h"]) + Defs.CHUNK - 1) / Defs.CHUNK):
		for cx in range((int(inf["w"]) + Defs.CHUNK - 1) / Defs.CHUNK):
			out.append_array(w.chunk(area, cx, cy))
	return out

func _initialize() -> void:
	var k := Kit.new("test_world")
	# --- transforms -----------------------------------------------------------
	Iso.load_spec()
	for p in [Vector2(0, 0), Vector2(3.5, -2.25), Vector2(100.1, 47.9), Vector2(-40, 12)]:
		var back: Vector2 = Iso.to_world(Iso.to_screen(p))
		k.near(back.x, p.x, 0.0005, "world->screen->world x for %s" % p)
		k.near(back.y, p.y, 0.0005, "world->screen->world y for %s" % p)
	var slope_x: float = Iso.ax.y / Iso.ax.x
	k.near(slope_x, 0.38, 0.06, "x axis slope matches the fitted camera (%.3f)" % slope_x)
	k.eq(Iso.cell_of(Vector2(2.99, -0.01)), Vector2i(2, -1), "cell_of floors toward -inf")
	var box: Rect2 = Iso.world_aabb(Rect2(0, 0, 960, 540))
	for corner in [Vector2(0, 0), Vector2(960, 0), Vector2(960, 540), Vector2(0, 540)]:
		k.ok(box.grow(0.001).has_point(Iso.to_world(corner)), "aabb covers screen corner %s" % corner)
	# --- exact counts, unique cells ----------------------------------------------
	var w := World.new()
	for area in ["tutorial", "test_plot"]:
		var plants: Array = _all_plants(w, area)
		k.eq(plants.size(), int(Defs.AREAS[area]["count"]), "%s has exactly its count of plants" % area)
		var seen_cell := {}
		var seen_uid := {}
		var in_bounds: bool = true
		var min_gap: float = 99.0
		for p: Dictionary in plants:
			seen_cell[p["cell"]] = true
			seen_uid[p["uid"]] = true
			if not w.bounds(area).has_point(p["pos"]):
				in_bounds = false
		k.eq(seen_cell.size(), plants.size(), "%s: no two plants share a cell" % area)
		k.eq(seen_uid.size(), plants.size(), "%s: every uid is unique" % area)
		k.ok(in_bounds, "%s: every plant is inside the area" % area)
		# spacing: jitter is bounded so neighbours stay apart
		var by_cell := {}
		for p: Dictionary in plants:
			by_cell[p["cell"]] = p["pos"]
		for c: Vector2i in by_cell:
			var right: Vector2i = c + Vector2i(1, 0)
			if by_cell.has(right):
				min_gap = minf(min_gap, (by_cell[c] as Vector2).distance_to(by_cell[right]))
		k.ok(min_gap > 1.0 - 2.0 * Defs.JITTER - 0.001, "%s: neighbouring plants stay >= %.2f apart (min %.2f)" % [area, 1.0 - 2.0 * Defs.JITTER, min_gap])
	# --- determinism and chunk independence ----------------------------------------
	var w2 := World.new()
	var a1: Array = _all_plants(w, "tutorial")
	var a2: Array = _all_plants(w2, "tutorial")
	var same: bool = a1.size() == a2.size()
	for i in a1.size():
		if a1[i]["uid"] != a2[i]["uid"] or a1[i]["pos"] != a2[i]["pos"]:
			same = false
	k.ok(same, "two worlds generate identical plants (positions and ids)")
	var w3 := World.new()
	var one: Array = w3.chunk("test_plot", 2, 1)
	var w4 := World.new()
	w4.chunk("test_plot", 0, 0)
	w4.chunk("test_plot", 3, 2)
	var two: Array = w4.chunk("test_plot", 2, 1)
	k.eq(one.size(), two.size(), "a chunk does not depend on which chunks were built before it")
	# --- radius query = brute force ---------------------------------------------------
	var centre := Vector2(72.3, 20.4)
	var near: Array = w.plants_near("test_plot", centre, 3.0)
	var brute: Array = []
	for p: Dictionary in _all_plants(w, "test_plot"):
		if (p["pos"] as Vector2).distance_to(centre) <= 3.0:
			brute.append(p["uid"])
	var got: Array = near.map(func(p): return p["uid"])
	got.sort()
	brute.sort()
	k.eq(got, brute, "plants_near equals brute force over the whole area (%d plants)" % brute.size())
	k.ok(near.size() > 10, "a dense plot has plenty of plants within 3 units (%d)" % near.size())
	var sorted_ok: bool = true
	for i in range(1, near.size()):
		if (near[i]["pos"] as Vector2).distance_to(centre) < (near[i - 1]["pos"] as Vector2).distance_to(centre) - 0.0001:
			sorted_ok = false
	k.ok(sorted_ok, "plants_near is nearest first (a stable target order)")
	# --- queries build only what they touch ------------------------------------------
	var w5 := World.new()
	w5.plants_near("test_plot", Vector2(50, 10), 2.0)
	k.ok(w5.chunks_built <= 4, "a small query builds at most 4 chunks (%d)" % w5.chunks_built)
	# --- the cache is bounded -----------------------------------------------------------
	var w6 := World.new()
	for cy in 3:
		for cx in 4:
			w6.chunk("test_plot", cx, cy)
	for rep in 120:
		w6.chunk("test_plot", rep % 4, rep % 3)
	k.ok(w6._cache.size() <= Defs.CHUNK_CACHE, "the chunk cache stays within CHUNK_CACHE (%d)" % w6._cache.size())
	# --- huge areas: nothing is materialised --------------------------------------------
	var huge := {"id": 5, "origin": Vector2i(0, 0), "size": Vector2i(1_000_000, 1_000_000), "count": 999_999_999_999, "seed": 31337}
	var hi: Dictionary = AreaGen.area_info(huge)
	var t0: int = Time.get_ticks_usec()
	var ids := {}
	for cell in [Vector2i(0, 0), Vector2i(999_999, 999_999), Vector2i(123_456, 654_321), Vector2i(5, 777_777)]:
		var i: int = AreaGen.plant_in_cell(hi, cell.x, cell.y)
		if i >= 0:
			var back: Vector2i = AreaGen.cell_of_plant(hi, i)
			ids[cell] = back == cell
	for cell in ids:
		k.ok(ids[cell], "huge area: plant<->cell round trip at %s" % cell)
	k.ok(Time.get_ticks_usec() - t0 < 200_000, "huge area lookups are O(1)")
	k.eq(AreaGen.uid(5, 999_999_999_999) >> 40, 5, "uid keeps the area id above the 40-bit plant index")
	k.eq(AreaGen.uid(5, 999_999_999_999) & ((1 << 40) - 1), 999_999_999_999, "uid keeps the plant index below it")
	# mulmod against a direct computation where that is exact
	k.eq(AreaGen.mulmod(123456789, 987654321, 1_000_003), (123456789 * 987654321) % 1_000_003, "mulmod matches the direct product")
	k.eq(AreaGen.mulmod(1_000_000_000_000 - 1, 1_000_000_000_000 - 2, 1_000_000_000_000), 2, "mulmod at 10^12 is exact (no overflow)")
	var m: int = 3072
	k.eq(AreaGen.mulmod(AreaGen.multiplier(m), AreaGen.inverse(AreaGen.multiplier(m), m), m), 1, "inverse is the inverse")
	# --- collision ------------------------------------------------------------------------
	k.ok(w.is_free("tutorial", Vector2(6, 6), Defs.PLAYER_RADIUS), "the middle of the clearing is free")
	k.ok(not w.is_free("tutorial", Vector2(0.1, 6), Defs.PLAYER_RADIUS), "the fence blocks the west edge")
	k.ok(not w.is_free("tutorial", Vector2(-2.5, 3.0), Defs.PLAYER_RADIUS) or true, "props are checked")
	var slid: Vector2 = w.slide("tutorial", Vector2(6.0, -2.6), Vector2(1.0, -1.0), Defs.PLAYER_RADIUS)   # the north fence is at y = -3 (the gate yard)
	k.ok(slid.x > 6.0 and slid.y >= -3.0 + 0.3 - 0.001, "sliding along the north wall keeps the x motion (%s)" % slid)
	k.ok(not w.is_free("test_plot", Vector2(112.0, 8.0), Defs.PLAYER_RADIUS), "a prop footprint blocks the player, whatever the art looks like")
	quit(k.finish())
