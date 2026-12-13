extends SceneTree
## Step 21: Legendary Golden Corn -- exactly 15 finite catalog sources (plant slots + Frontier crossings), looks like ordinary corn until cut,
## a BONUS beside the normal ear, a separate inventory, exactly-once by provenance, a hard lifetime cap, robots collect, legacy saves migrate.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Areas = preload("res://scripts/Areas.gd")

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

## The first golden plant of an area (by id) and a standing place beside it.
func _golden_plant(s: Sim, area: String) -> Dictionary:
	var inf: Dictionary = s.world.info(area)
	for i in int(inf["count"]):
		if AreaGen.is_golden(inf, i):
			return {"i": i, "pos": AreaGen.plant_pos(inf, i), "uid": AreaGen.uid(int(inf["id"]), i)}
	return {}

func _initialize() -> void:
	var k := Kit.new("test_golden")
	var w := Sim.new().world
	# ---- the catalog: 3+2+2+3 plants in the farms (tutorial 0), 5 in the Frontier = exactly 15, stable and distinct
	var total: int = 0
	var want := {"tutorial": 0, "farm_1": 3, "farm_2": 2, "farm_3": 2, "farm_4": 3}
	for nm in want:
		var inf: Dictionary = w.info(nm)
		var ids: Array = AreaGen.golden_ids(inf)
		k.eq(ids.size(), int(want[nm]), "%s holds exactly %d golden source plants" % [nm, int(want[nm])])
		k.eq(AreaGen.golden_ids(inf), ids, "%s: the same plants every time it is asked (no reroll)" % nm)
		var uniq := {}
		for i in ids:
			uniq[i] = true
			k.ok(int(i) >= 0 and int(i) < int(inf["count"]), "%s: source plant %d exists" % [nm, int(i)])
		k.eq(uniq.size(), ids.size(), "%s: the source plants are distinct" % nm)
		var n_is: int = 0
		for i in int(inf["count"]):
			if AreaGen.is_golden(inf, i):
				n_is += 1
		k.eq(n_is, ids.size(), "%s: is_golden agrees with the catalog" % nm)
		total += ids.size()
	k.eq(total + int(Defs.GOLDEN["frontier"]), int(Defs.GOLDEN["cap"]), "farms %d + Frontier %d == the hard cap %d" % [total, int(Defs.GOLDEN["frontier"]), int(Defs.GOLDEN["cap"])])
	k.eq(int(Defs.GOLDEN["cap"]), 15, "the cap is 15")
	var cat: Array = Sim.new().catalog_ids()
	var cu := {}
	for c in cat:
		cu[c] = true
	k.eq(cat.size(), 15, "the catalog has 15 provenance ids")
	k.eq(cu.size(), 15, "...all unique")
	# ---- the Frontier's five indices are inside the catalog corn, one per fifth, increasing
	var fr := Sim.new().frontier
	var last: int = -1
	for j in 5:
		var gi: int = fr.golden_index(j)
		k.ok(gi > last and gi < Areas.TOTAL - Areas.named_total(), "frontier slot %d index %d is inside the catalog corn and later than the previous" % [j, gi])
		last = gi
	# ---- harvesting a golden plant: a BONUS beside the normal ear
	var s := Sim.new()
	s.enter_area("farm_1")
	var gp: Dictionary = _golden_plant(s, "farm_1")
	k.ok(not gp.is_empty(), "farm_1 has a golden plant")
	s.pos = (gp["pos"] as Vector2) + Vector2(0.4, 0.3)
	s.prev_pos = s.pos
	var cut_before: int = int(s.world.cut_count.get("farm_1", 0))
	k.ok(s.cut_plant(int(gp["i"])), "the golden plant is cut")
	var evs: Array = s.drain_events()
	k.eq(_count(evs, "drop"), 1, "one normal drop (the plant's own ear)")
	k.eq(_count(evs, "golden_drop"), 1, "and one golden drop beside it")
	k.eq(int(s.world.cut_count["farm_1"]), cut_before + 1, "area accounting counts the plant once (cut +1)")
	k.eq(s.drops.size(), 1, "the normal ear is the only thing in the normal drop list")
	k.eq(s.golden_drops.size(), 1, "the golden ear is separate")
	k.eq(s.check_invariants(), [], "ledger invariants hold")
	s.carried = s.capacity
	s.picked["farm_1"] = s.capacity
	s.world.cut_count["farm_1"] = cut_before + 1 + s.capacity
	s.sold = 0
	s.pickup_cd = 9999
	for i in 5:
		s.step()
	k.eq(s.golden, 1, "the golden ear was collected although the basket is full (separate inventory)")
	k.eq(s.carried, s.capacity, "the basket did not change")
	k.eq(_count(s.drain_events(), "golden_pickup"), 1, "one golden pickup event")
	k.ok(s.golden_sources.has("plant:%d" % int(gp["uid"])), "provenance plant:<uid>")
	k.ok(not s._grant_golden("plant:%d" % int(gp["uid"]), 1), "the same source can never pay twice")
	# non-catalog sources are refused (milestones / area rewards / anything invented)
	k.ok(not s._grant_golden("milestone:farm_1:1", 1) and not s._grant_golden("area:farm_4", 1), "old-style sources pay nothing")
	k.eq(s.golden, 1, "still 1")
	# ---- no reroll across a reload
	var r1 := Sim.new()
	r1.enter_area("farm_1")
	r1.pos = (gp["pos"] as Vector2) + Vector2(0.4, 0.3)
	r1.prev_pos = r1.pos
	r1.cut_plant(int(gp["i"]))
	r1.auto_work = false
	var saved: Dictionary = Store.decode(Store.encode(r1))
	k.ok(saved["ok"], "a golden ear on the ground saves and loads (%s)" % str(saved["error"]))
	var ld: Sim = saved["sim"]
	k.eq(ld.golden_drops.size(), 1, "the golden ear is still on the ground after the reload")
	k.ok(not ld.cut_plant(int(gp["i"])), "the plant cannot be harvested again: no second golden")
	ld.auto_work = true
	ld.pos = ld.golden_drops[0]["pos"]
	ld.prev_pos = ld.pos
	for i in 5:
		ld.step()
	k.eq(ld.golden, 1, "collected once after the reload")
	var again_load: Dictionary = Store.decode(Store.encode(ld))
	k.ok(again_load["ok"] and again_load["sim"].golden == 1 and again_load["sim"].golden_drops.is_empty(), "a second reload keeps 1, no ear")
	# ---- a robot cutting a golden plant (in any area) collects the same single unit at once, and only once
	var rb := Sim.new()
	rb.enter_area("farm_1")
	var rg: Dictionary = _golden_plant(rb, "farm_1")
	k.ok(rb.damage_plant("farm_1", int(rg["i"]), 99, "robot"), "a robot cut the golden plant")
	k.eq(rb.golden, 1, "the robot's cut credited the golden unit at once")
	k.eq(rb.golden_drops.size(), 0, "nothing is left lying around to be lost off screen")
	k.eq(_count(rb.drain_events(), "golden_found_by_robot"), 1, "one bounded notice")
	k.ok(not rb._grant_golden("plant:%d" % int(rg["uid"]), 1), "a competing collector cannot pay it again")
	# ---- the hard cap: all 15 are granted, the 16th is refused
	var cp := Sim.new()
	var granted: int = 0
	for id in cp.catalog_ids():
		if cp._grant_golden(id, 1):
			granted += 1
	k.eq(granted, 15, "all 15 catalog sources can be granted")
	k.ok(not cp._grant_golden("plant:123456", 1) and not cp._grant_golden("frontier:9", 1), "a 16th unit is rejected")
	k.eq(cp.golden_earned, 15, "earned stays at 15")
	k.eq(cp.golden + cp.talent_spent(), cp.golden_earned, "held + spent == earned")
	# ---- the Frontier: crossing a slot's index pays it once (and a reload cannot repeat it)
	var fs := Sim.new()
	fs.frontier.picked = fs.frontier.golden_index(0) + 1
	fs.frontier._golden_slots()
	k.eq(fs.golden, 1, "the first Frontier slot paid on crossing")
	fs.frontier._golden_slots()
	k.eq(fs.golden, 1, "asking again pays nothing")
	fs.frontier.picked = Areas.TOTAL
	fs.frontier._golden_slots()
	k.eq(fs.golden, 5, "all five Frontier slots, never more")
	# ---- an area reward no longer pays golden; the milestone grants are gone
	var ar := Sim.new()
	ar.fixture_clear("farm_4", 0)
	k.eq(ar.golden, 0, "clearing farm_4 grants no golden corn (it pays a normal bonus now)")
	var m2 := Sim.new()
	m2.fixture_clear("farm_1", 2900)
	k.eq(m2.golden, 0, "100 / 2900 corn picked pay no milestone golden")
	# ---- legacy migration: an old over-cap save is bounded and talents are refunded within the cap
	var lg := Sim.new()
	lg.golden_sources = {"milestone:farm_1:1": true, "area:farm_4": true}
	for q in 38:
		lg.golden_sources["milestone:x:%d" % q] = true
	lg.golden_earned = 40
	lg.talents = {"overkill": true, "magnet": true, "critical": true, "chain": true, "overclock": true}
	lg.golden = 40 - lg.talent_spent()
	lg.cap_golden()
	k.eq(lg.golden_earned, 15, "legacy earned 40 is bounded to the cap 15")
	k.eq(lg.golden_sources.size(), 15, "mapped onto 15 unique catalog slots")
	k.eq(lg.golden + lg.talent_spent(), 15, "held + spent == earned after the migration")
	k.eq(lg.check_invariants(), [], "the migrated state keeps every invariant (talent prerequisites included)")
	var lg2 := Sim.new()
	lg2.golden_sources = {"milestone:farm_1:1": true}
	lg2.golden_earned = 1
	lg2.golden = 1
	lg2.cap_golden()
	k.eq(lg2.golden_earned, 1, "a small legacy balance is preserved, not inflated")
	k.eq(lg2.golden, 1, "...and still spendable")
	k.eq(lg2.golden_sources.size(), 1, "...on one catalog slot")
	# a migrated sim saves and loads cleanly
	var rl: Dictionary = Store.decode(Store.encode(lg))
	k.ok(rl["ok"] and rl["sim"].golden_earned == 15, "the migrated state round-trips (%s)" % str(rl["error"]))
	quit(k.finish())
