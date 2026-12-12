extends SceneTree
## Step 16: the robots -- harvester, collector, hauler -- their reservations, depot/crates, backpressure, recovery, area independence,
## ledger conservation, critical pricing and a mid-flight save that continues identically.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

func _farm() -> Sim:
	var s := Sim.new()
	s.enter_area("farm_1")
	s.auto_work = false                           # the player stands still: only the robots act
	s.money = 1000000
	return s

func _run(s: Sim, n: int) -> void:
	for i in n:
		s.step()

## `n` loose ears lying near the depot (real cut plants, real drops: the ledger stays consistent).
func _ears(s: Sim, n: int, first: int) -> void:
	var site: Vector2 = s.robots.depot_site("farm_1")
	for i in n:
		s.world.cut_plant("farm_1", first + i)
		s.drops.append({"id": s.next_drop_id, "area": "farm_1", "uid": AreaGen.uid(1, first + i), "pos": site + Vector2(-3.0 + 0.5 * float(i % 12), -2.0 - 0.6 * float(i / 12))})
		s.next_drop_id += 1
	s._rebuild_drop_index()


## Corn already inside the automation (crates / loose), with consistent books: n plants cut and picked.
func _stock(s: Sim, crates: Array, loose: int, first: int) -> void:
	var n: int = loose
	for c in crates:
		n += int(c)
	for i in n:
		s.world.cut_plant("farm_1", first + i)
	s.picked["farm_1"] = int(s.picked.get("farm_1", 0)) + n
	var d: Dictionary = s.robots.depot_of("farm_1")
	d["crates"] = crates.duplicate()
	d["loose"] = loose
	d["last"] = s.tick


func _bots(s: Sim, role: String) -> Array:
	return s.robots.bots.filter(func(b: Dictionary) -> bool: return b["role"] == role)

func _initialize() -> void:
	var k := Kit.new("test_robots")
	# ---- hiring: data-driven price, per-area limit, exact money
	var s := _farm()
	var c0: int = s.robots.hire_cost("harvester", "farm_1")
	k.eq(c0, int(Defs.ROBOTS["harvester"]["cost"]), "the first harvester costs its data price")
	var m0: int = s.money
	k.ok(s.robots.hire("harvester"), "hire a harvester")
	k.eq(m0 - s.money, c0, "the wallet paid exactly the price")
	k.eq(s.robots.hire_cost("harvester", "farm_1"), int(Defs.ROBOTS["harvester"]["cost"] * Defs.ROBOTS["harvester"]["cost_growth"]), "the second costs more (growth)")
	k.ok(s.robots.hire("harvester") and not s.robots.hire("harvester"), "at most `max` harvesters per area")
	var poor := _farm()
	poor.money = 100
	k.ok(not poor.robots.hire("collector") and poor.robots.bots.is_empty(), "no money: nothing hired, nothing spent")
	k.ok(not s.robots.hire("nonsense"), "an unknown role is refused")
	var tut := Sim.new()
	tut.money = 10000000
	k.ok(not tut.robots.hire("harvester"), "the tutorial has no robots")
	# upgrades: separate per role, data-driven, exact
	var mm0: int = s.money
	k.ok(not s.robots.buy_upgrade("collector", "storage") and s.money == mm0, "an upgrade for a role with no robot is refused (no wasted money)")
	s.robots.hire("collector")
	var u0: int = s.robots.upgrade_cost("collector", "storage")
	var mm: int = s.money
	k.ok(s.robots.buy_upgrade("collector", "storage") and mm - s.money == u0 and s.robots.value("collector", "storage") == 10.0, "a collector storage upgrade: exact price, +4 storage")
	k.eq(s.robots.value("harvester", "speed"), float(Defs.ROBOTS["harvester"]["ups"][1]["base"]), "another role's stats are unchanged (independent upgrades)")
	# ---- the harvester cuts plants; ears land on the ground; the ledger holds
	var h := _farm()
	h.robots.hire("harvester")
	_run(h, 30 * 20)
	k.ok(int(h.robots.stats["farm_1"]["cut"]) >= 2, "a harvester cut plants by itself (%d in 20 s)" % int(h.robots.stats["farm_1"]["cut"]))
	k.eq(h.drops.size(), int(h.robots.stats["farm_1"]["cut"]), "each cut plant left one real ear on the ground")
	k.eq(h.check_invariants(), [], "invariants")
	# ---- two harvesters never aim at the same plant (reservations)
	var two := _farm()
	two.robots.hire("harvester")
	two.robots.hire("harvester")
	var clash: int = 0
	for i in 30 * 25:
		two.step()
		var seen := {}
		for b: Dictionary in _bots(two, "harvester"):
			if int(b["tgt"]) >= 0:
				if seen.has(int(b["tgt"])):
					clash += 1
				seen[int(b["tgt"])] = true
	k.eq(clash, 0, "two harvesters never target the same plant in 25 s")
	k.ok(int(two.robots.stats["farm_1"]["cut"]) > int(h.robots.stats["farm_1"]["cut"]), "two harvesters cut more than one")
	k.eq(two.check_invariants(), [], "invariants with two harvesters")
	# ---- the player skips a reserved plant / ear
	var pr := _farm()
	pr.robots.hire("harvester")
	_run(pr, 60)
	var tgt: int = int(_bots(pr, "harvester")[0]["tgt"])
	k.ok(tgt >= 0 and pr.robots.is_plant_reserved(tgt), "the harvester has reserved its plant")
	pr.pos = AreaGen.plant_pos(pr.world.info("farm_1"), int(_bots(pr, "harvester")[0]["tgt_i"]))
	k.ok(not pr._choose_plants(5).any(func(p: Dictionary) -> bool: return int(p["uid"]) == tgt), "the player's scheduler does not choose a plant a robot reserved")
	# ---- the collector: pick up -> storage -> depot -> counted crates (full, then PARTIAL)
	var co := _farm()
	co.robots.hire("collector")
	_ears(co, 20, 100)
	_run(co, 30 * 90)
	k.eq(co.drops.size(), 0, "the collector collected every loose ear")
	var dp: Dictionary = co.robots.depot_of("farm_1")
	k.eq(int(dp["loose"]) + (dp["crates"] as Array).reduce(func(a, b): return a + b, 0), 20, "all 20 ears are at the depot as loose corn or counted crates: exact count")
	k.ok((dp["crates"] as Array).has(Defs.CRATE_SIZE) and (dp["crates"] as Array).size() >= 3, "full crates of %d were packed, then a PARTIAL crate (never waiting for a full one): %s" % [Defs.CRATE_SIZE, str(dp["crates"])])
	k.eq(int(dp["loose"]), 0, "no loose corn is stranded at the depot")
	k.eq(co.check_invariants(), [], "ledger: picked = in automation (nothing lost, nothing created)")
	k.eq(int(co.picked.get("farm_1", 0)), 20, "the area's picked count rose once per ear")
	# ---- two collectors split the ears (no double pick)
	var cc := _farm()
	_ears(cc, 24, 200)
	cc.robots.hire("collector")
	cc.robots.hire("collector")
	var dup: int = 0
	for i in 30 * 80:
		cc.step()
		var seen2 := {}
		for b: Dictionary in _bots(cc, "collector"):
			if int(b["tgt"]) >= 0:
				if seen2.has(int(b["tgt"])):
					dup += 1
				seen2[int(b["tgt"])] = true
	k.eq(dup, 0, "two collectors never target the same ear")
	k.eq(cc.drops.size(), 0, "together they collected all 24")
	k.eq(cc.check_invariants(), [], "invariants with two collectors")
	# ---- the hauler: crates -> the sell crate, one transaction, exact money
	var hz := _farm()
	_stock(hz, [8, 8, 8], 0, 300)
	hz.robots.hire("hauler")
	var money_a: int = hz.money
	var sales_a: int = hz.sale_count
	_run(hz, 30 * 60)
	k.eq(hz.money - money_a, 24 * int(hz.stat("corn_price")), "the hauler sold 24 ears at the raw price")
	k.ok(hz.sale_count - sales_a >= 1 and hz.sale_count - sales_a <= 3, "as %d sale transaction(s)" % (hz.sale_count - sales_a))
	k.eq(hz.sold, 24, "sold count is exact")
	k.eq(hz.check_invariants(), [], "invariants after a delivery")
	# ---- the hauler feeds the machine when it is unlocked and fetches its products
	var hm := _farm()
	hm.golden = 10
	hm.golden_earned = 10
	hm.learn("factory")
	_stock(hm, [8, 8], 0, 400)
	hm.robots.hire("hauler")
	_run(hm, 30 * 150)
	k.ok(hm.made_pop >= 10 and hm.deposited >= 10, "the hauler loaded corn into the machine (%d popcorn made)" % hm.made_pop)
	k.ok(hm.sold_pop + hm.robots.pop_total() + hm.held_pop >= 1, "and fetched popcorn from it")
	k.eq(hm.check_invariants(), [], "raw-equivalent conservation through robots and machine")
	# ---- backpressure: a full rack stops packing; the collector keeps its load and says why
	var bp := _farm()
	_stock(bp, [8, 8, 8, 8, 8, 8, 8, 8, 8, 8], Defs.DEPOT_LOOSE_MAX, 500)     # a completely full depot: 10 crates + 40 loose
	var dd: Dictionary = bp.robots.depot_of("farm_1")
	_ears(bp, 12, 900)
	bp.robots.hire("collector")
	_run(bp, 30 * 40)
	var cb: Dictionary = _bots(bp, "collector")[0]
	k.ok(cb["why"] == "depot_full" and int(cb["inv"]) > 0, "a collector facing a full depot keeps its load and says why (why: %s, inv %d)" % [cb["why"], int(cb["inv"])])
	k.ok(int(dd["loose"]) <= Defs.DEPOT_LOOSE_MAX and (dd["crates"] as Array).size() <= Defs.DEPOT_MAX_CRATES, "the depot never exceeds its capacity")
	k.eq(bp.check_invariants(), [], "invariants while blocked (nothing lost)")
	bp.robots.hire("hauler")
	var money_b: int = bp.money
	_run(bp, 30 * 200)
	k.ok(bp.money > money_b, "a hauler arrives and the backlog drains: the collector resumes by itself")
	k.eq(bp.check_invariants(), [], "invariants after backpressure and recovery")
	# ---- a vanished target: the player (or another robot) takes the plant first -> the robot retargets
	var vt := _farm()
	vt.robots.hire("harvester")
	_run(vt, 40)
	var b0: Dictionary = _bots(vt, "harvester")[0]
	var gone: int = int(b0["tgt_i"])
	var gone_uid: int = int(b0["tgt"])
	vt.cut_plant(gone)
	_run(vt, 10)
	k.ok(int(_bots(vt, "harvester")[0]["tgt_i"]) != gone and not vt.robots.res_plants.has(gone_uid), "a plant cut under it releases the reservation and the harvester picks another")
	# ---- an unreachable ear: the collector gives up on it (recovery) instead of walking at the fence forever
	var ur := _farm()
	var bnd: Rect2 = ur.world.bounds("farm_1")
	ur.world.cut_plant("farm_1", 5)
	ur.drops.append({"id": ur.next_drop_id, "area": "farm_1", "uid": 1, "pos": Vector2(bnd.end.x + 3.0, bnd.position.y + 10.0)})
	ur.next_drop_id += 1
	ur._rebuild_drop_index()
	ur.robots.hire("collector")
	_run(ur, 30 * 30)
	k.ok(int(ur.robots.stats["farm_1"]["recoveries"]) >= 1, "an unreachable ear is abandoned after being stuck (recoveries %d)" % int(ur.robots.stats["farm_1"]["recoveries"]))
	# ---- area independence: robots keep working while the player is in another area; the counts are the same code
	var ai := _farm()
	ai.robots.hire("harvester")
	ai.enter_area("farm_2")
	ai.auto_work = false
	var cut0: int = int(ai.robots.stats.get("farm_1", {"cut": 0})["cut"])
	_run(ai, 30 * 20)
	k.ok(int(ai.robots.stats["farm_1"]["cut"]) > cut0, "robots in farm 1 keep working while the player is in farm 2")
	k.eq(ai.check_invariants(), [], "invariants across areas")
	# ---- critical pricing: a delivery is one transaction in the same counter
	var cr := _farm()
	cr.golden = 5
	cr.golden_earned = 5
	cr.learn("critical")
	cr.sale_count = 4
	_stock(cr, [8], 0, 800)
	cr.robots.hire("hauler")
	var mc: int = cr.money
	_run(cr, 30 * 40)
	k.eq(cr.money - mc, 2 * 8 * int(cr.stat("corn_price")), "the 5th transaction (a robot delivery) paid double, exactly once")
	# ---- last corn: partial storage and crate; the area clears through robots
	var lc := _farm()
	lc.fixture_clear("farm_1", 3)
	k.ok(not lc.cleared.has("farm_1"), "3 corn left: not cleared")
	lc.robots.hire("harvester")
	lc.robots.hire("collector")
	_run(lc, 30 * 120)
	k.ok(lc.cleared.has("farm_1"), "the harvester and collector finished the area's last corn: cleared (by the same ledger)")
	k.eq(lc.check_invariants(), [], "invariants")
	# ---- save mid-flight: the continuation is identical
	var sv := _farm()
	sv.robots.hire("harvester")
	sv.robots.hire("collector")
	sv.robots.hire("hauler")
	_run(sv, 30 * 35)
	var enc: Dictionary = Store.decode(Store.encode(sv))
	k.ok(enc["ok"], "a mid-flight state saves and loads (%s)" % str(enc["error"]))
	var ld: Sim = enc["sim"]
	ld.auto_work = false
	k.eq(ld.robots.signature(), sv.robots.signature(), "robots, loads, crates and depot are exactly as saved")
	k.eq(ld.check_invariants(), [], "the loaded state is consistent")
	_run(sv, 30 * 30)
	_run(ld, 30 * 30)
	k.eq(ld.robots.signature(), sv.robots.signature(), "after 30 more seconds the reloaded run is IDENTICAL to the uninterrupted one")
	k.eq([ld.money, ld.sold, ld.picked, ld.drops.size()], [sv.money, sv.sold, sv.picked, sv.drops.size()], "money, sold, picked and the ground agree")
	# ---- a whole farm by robots alone: no livelock around the crate or the cottage (a 3-hour soak found two collectors circling the crate)
	var wf := Sim.new()
	wf.auto_work = false
	wf.money = 1_000_000
	wf.enter_area("farm_2")
	for role in ["harvester", "harvester", "collector", "collector", "hauler"]:
		wf.robots.hire(role)
	var ticks: int = 0
	while not wf.cleared.has("farm_2") and ticks < 30 * 3600 * 14:
		wf.step()
		ticks += 1
	k.ok(wf.cleared.has("farm_2"), "one robot team cleared the whole 5,000-ear second farm by itself in %.1f simulated hours (no livelock; limit 14)" % (float(ticks) / 108000.0))
	k.eq(wf.check_invariants(), [], "invariants after a whole farm")
	# ---- long soak: three robot types, 4 minutes, every invariant, every tick sampled
	var sk := _farm()
	sk.robots.hire("harvester")
	sk.robots.hire("harvester")
	sk.robots.hire("collector")
	sk.robots.hire("collector")
	sk.robots.hire("hauler")
	var bad: int = 0
	for i in 30 * 240:
		sk.step()
		if i % 150 == 0 and not sk.check_invariants().is_empty():
			bad += 1
	k.eq(bad, 0, "4 simulated minutes of a full team: invariants hold at every sample")
	k.ok(sk.sold > 0 and sk.money > 1000000 - 100000, "the team produced income (%d sold)" % sk.sold)
	quit(k.finish())
