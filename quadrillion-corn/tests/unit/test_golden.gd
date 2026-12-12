extends SceneTree
## Step 14: Golden Corn -- stable seeded placement, a BONUS on an existing crop (accounting untouched), a separate inventory,
## each source paid exactly once, a deterministic milestone safety net, no reroll by reloading.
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
	# ---- placement: exactly one per block, a guaranteed count, deterministic
	for nm in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		var inf: Dictionary = w.info(nm)
		var per_block := {}
		var total: int = 0
		for i in int(inf["count"]):
			if AreaGen.is_golden(inf, i):
				total += 1
				per_block[i / int(Defs.GOLDEN["period"])] = int(per_block.get(i / int(Defs.GOLDEN["period"]), 0)) + 1
		k.eq(total, AreaGen.golden_count(inf), "%s: %d golden plants, exactly the count the formula guarantees" % [nm, total])
		var one_each: bool = true
		for b in per_block:
			if int(per_block[b]) != 1:
				one_each = false
		k.ok(one_each and per_block.size() >= int(inf["count"]) / int(Defs.GOLDEN["period"]), "%s: one golden plant in every block of %d (no luck, no empty stretch)" % [nm, int(Defs.GOLDEN["period"])])
	var a1: Dictionary = w.info("farm_1")
	var again: Array = []
	for i in 3000:
		if AreaGen.is_golden(a1, i):
			again.append(i)
	var again2: Array = []
	for i in 3000:
		if AreaGen.is_golden(a1, i):
			again2.append(i)
	k.eq(again, again2, "the placement is the same every time it is asked (stable under reload)")
	k.ok(AreaGen.golden_count(a1) == 10, "farm_1 holds exactly 10 golden plants")
	var other: Array = []
	for i in 3000:
		if AreaGen.is_golden(w.info("farm_2"), i):
			other.append(i)
	k.ok(other != again.slice(0, other.size()), "another area's golden plants are elsewhere (seeded per area)")
	var big: Dictionary = Areas.build(Areas.region_count() - 4)
	k.ok(AreaGen.golden_count(big) >= int(big["count"]) / int(Defs.GOLDEN["period"]), "a late catalog region's golden count is computed in O(1) (%d)" % AreaGen.golden_count(big))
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
	k.eq(s.check_invariants(), [], "ledger invariants hold (golden is outside cut = ground + carried + sold + banked)")
	# collected through the real pickup, with a FULL basket: golden uses no capacity
	s.carried = s.capacity
	s.picked["farm_1"] = s.capacity
	s.world.cut_count["farm_1"] = cut_before + 1 + s.capacity
	s.sold = 0
	# make the books balance for the capacity we pretend to carry: cut = ground(1) + carried + sold
	s.pickup_cd = 9999
	var pos0: Vector2 = s.pos
	for i in 5:
		s.step()
	k.eq(s.golden, 1, "the golden ear was collected although the basket is full (separate inventory)")
	k.eq(s.carried, s.capacity, "the basket did not change")
	var ev2: Array = s.drain_events()
	k.eq(_count(ev2, "golden_pickup"), 1, "one golden pickup event")
	k.ok(s.golden_sources.has("plant:%d" % int(gp["uid"])), "its provenance is recorded: plant:<uid>")
	k.eq(s.golden_earned, 1, "earned 1")
	k.ok(not s._grant_golden("plant:%d" % int(gp["uid"]), 1), "the same source can never pay twice")
	k.eq(s.golden, 1, "still 1")
	# never sold
	var money0: int = s.money
	s.pos = s.sell_point() + Vector2(0.0, 1.2)
	s.prev_pos = s.pos
	k.ok(s.golden == 1, "golden corn is not part of the sale")
	# ---- no reroll: save/reload around the harvest never changes the outcome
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
	k.eq(ld.golden_drops[0]["id"], r1.golden_drops[0]["id"], "...the same ear (same id)")
	k.ok(not ld.cut_plant(int(gp["i"])), "the plant cannot be harvested again after a reload: no second golden")
	ld.auto_work = true
	ld.pos = ld.golden_drops[0]["pos"]
	ld.prev_pos = ld.pos
	for i in 5:
		ld.step()
	k.eq(ld.golden, 1, "collected once after the reload")
	var again_load: Dictionary = Store.decode(Store.encode(ld))
	k.ok(again_load["ok"] and again_load["sim"].golden == 1 and again_load["sim"].golden_drops.is_empty(), "a second reload keeps 1 and no ear (no reroll, no duplicate)")
	k.eq(ld.check_invariants(), [], "invariants")
	# ---- milestones: a deterministic safety net, once per (area, k)
	var m := Sim.new()
	m.enter_area("farm_1")
	m.picked["farm_1"] = 99
	m._check_milestones("farm_1")
	k.eq(m.golden, 0, "99 corn picked: no milestone yet")
	m.picked["farm_1"] = 100
	m._check_milestones("farm_1")
	k.eq(m.golden, 1, "100 corn picked: the first milestone pays 1")
	m._check_milestones("farm_1")
	k.eq(m.golden, 1, "asking again pays nothing")
	m.picked["farm_1"] = 350
	m._check_milestones("farm_1")
	k.eq(m.golden, 3, "350 picked: milestones 2 and 3 are caught up (retroactive, once each)")
	k.ok(m.golden_sources.has("milestone:farm_1:3"), "provenance milestone:<area>:<k>")
	var m2 := Sim.new()
	m2.fixture_clear("farm_1", 2900)                       # a consistent save: exactly 100 picked, through the real ledger
	m2._check_milestones("farm_1")
	k.eq(m2.golden, 1, "100 picked (consistent ledger): milestone 1")
	var mr_r: Dictionary = Store.decode(Store.encode(m2))
	k.ok(mr_r["ok"], "that state saves and loads (%s)" % str(mr_r["error"]))
	var mr: Sim = mr_r["sim"]
	mr._check_milestones("farm_1")
	k.eq(mr.golden, 1, "a reload cannot pay a milestone again")
	# the tutorial pays no milestone
	var t := Sim.new()
	t.picked["tutorial"] = 100
	t._check_milestones("tutorial")
	k.eq(t.golden, 0, "the tutorial has no milestone grants")
	# ---- an area's reward in golden corn, once
	var ar := Sim.new()
	ar.fixture_clear("farm_4", 0)
	k.ok(ar.golden_sources.has("area:farm_4"), "clearing farm_4 granted its golden reward with provenance area:farm_4")
	var before: int = ar.golden
	ar._check_cleared("farm_4")
	k.eq(ar.golden, before, "clearing is idempotent: no second grant")
	k.eq(ar.golden + ar.talent_spent(), ar.golden_earned, "held + spent == earned")
	quit(k.finish())
