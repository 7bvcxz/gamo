extends SceneTree
## Step 18: adversarial automation cases (#185): contention with the player, stale/vanished reservations, active vs offscreen equivalence,
## the last corn (2999/3000), a save in transit while the machine runs, a wallet that cannot take a sale (no double credit).
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

func _farm(an: String = "farm_1") -> Sim:
	var s := Sim.new()
	s.enter_area(an)
	s.auto_work = false
	s.money = 10_000_000
	return s

func _ear(s: Sim, i: int, at: Vector2) -> int:
	s.world.cut_plant(s.area, i)
	s.drops.append({"id": s.next_drop_id, "area": s.area, "uid": AreaGen.uid(int(s.world.info(s.area)["id"]), i), "pos": at})
	s.next_drop_id += 1
	s._rebuild_drop_index()
	return s.next_drop_id - 1

func _run(s: Sim, n: int) -> void:
	for i in n:
		s.step()

func _initialize() -> void:
	var k := Kit.new("test_adversarial")
	# ---- the player and a collector contend for one ear: it is picked exactly once, by whoever reserved it
	var c := _farm()
	var site: Vector2 = c.robots.depot_site("farm_1")
	var id: int = _ear(c, 10, site + Vector2(2.0, -2.0))
	c.robots.hire("collector")
	_run(c, 5)
	k.ok(c.robots.is_drop_reserved(id), "the collector reserved the ear")
	c.auto_work = true
	c.pos = site + Vector2(2.0, -2.0)
	c.prev_pos = c.pos
	c.carried = 0
	_run(c, 4)
	k.eq(c.carried, 0, "the player standing on a reserved ear does not take it")
	_run(c, 30 * 20)
	k.eq(int(c.picked.get("farm_1", 0)), 1, "the ear was picked up exactly once (picked count 1)")
	k.eq(c.drops.size(), 0, "and it is gone from the ground")
	k.eq(c.check_invariants(), [], "invariants after the contention")
	# ---- a stale reservation: the reserved ear vanishes from under the robot (another actor took it)
	var st := _farm()
	var sid: int = _ear(st, 11, st.robots.depot_site("farm_1") + Vector2(3.0, -3.0))
	st.robots.hire("collector")
	_run(st, 5)
	st._take_drop(sid)
	st.picked["farm_1"] = 1                               # whoever took it was credited once
	st.carried = 1
	_run(st, 60)
	k.ok(not st.robots.res_drops.has(sid), "the reservation for a vanished ear was released (no stale entry)")
	k.eq(st.check_invariants(), [], "invariants after a vanished target")
	# ---- save/load where the reserved ear no longer exists: the robot recovers
	var sv := _farm()
	var vid: int = _ear(sv, 12, sv.robots.depot_site("farm_1") + Vector2(4.0, -3.0))
	sv.robots.hire("collector")
	_run(sv, 20)
	var ld: Sim = Store.decode(Store.encode(sv))["sim"]
	ld.auto_work = false
	k.ok(ld.robots.res_drops.has(vid), "after a load the reservation is rebuilt from the saved robot")
	ld._take_drop(vid)
	ld.picked["farm_1"] = 1
	ld.carried = 1
	_run(ld, 60)
	k.ok(not ld.robots.res_drops.has(vid) and ld.check_invariants().is_empty(), "if the ear vanished while saved, the loaded robot lets go of it and the books balance")
	# ---- active and offscreen are the same simulation: a farm's robots do the same whether the player is there or away
	var a := _farm("farm_1")
	var b := _farm("farm_1")
	for x: Sim in [a, b]:
		for role in ["harvester", "harvester", "collector", "hauler"]:
			x.robots.hire(role)
	b.enter_area("farm_2")                                # the player leaves
	b.auto_work = false
	_run(a, 30 * 120)
	_run(b, 30 * 120)
	k.eq(a.robots.signature(), b.robots.signature(), "120 s of robot work is IDENTICAL with the player present or away")
	k.eq([a.money, a.sold, a.picked, a.drops.size()], [b.money, b.sold, b.picked, b.drops.size()], "money, sold, picked and the ground agree")
	# ---- 2,999 / 3,000: the very last corn
	var lc := _farm()
	lc.fixture_clear("farm_1", 1)
	k.ok(int(lc.picked["farm_1"]) == 2999 and not lc.cleared.has("farm_1"), "2,999 / 3,000 picked: not cleared (no false clear)")
	lc.robots.hire("harvester")
	lc.robots.hire("collector")
	_run(lc, 30 * 240)
	k.ok(lc.cleared.has("farm_1") and int(lc.picked["farm_1"]) == 3000, "the last single ear was harvested and collected by the robots: 3,000 / 3,000, cleared once")
	# ---- a save while the hauler is in transit, the machine runs and the seasoner is on: the continuation is identical
	var tr := _farm()
	tr.golden = 10
	tr.golden_earned = 10
	tr.learn("factory")
	tr.learn("seasoning")
	for i in 40:
		tr.world.cut_plant("farm_1", 600 + i)
	tr.picked["farm_1"] = 40
	var dep: Dictionary = tr.robots.depot_of("farm_1")
	dep["crates"] = [8, 8, 8, 8, 8]
	tr.robots.hire("hauler")
	_run(tr, 30 * 25)
	var in_transit: bool = tr.robots.bots[0]["st"] in ["to_machine", "to_sell", "load"]
	var enc: Dictionary = Store.decode(Store.encode(tr))
	k.ok(enc["ok"], "a state with a hauler mid-trip, a running machine and the seasoner saves and loads (%s)" % str(enc["error"]))
	var tl: Sim = enc["sim"]
	tl.auto_work = false
	k.eq(tl.robots.signature(), tr.robots.signature(), "the robots and depot are as saved (hauler state: %s)" % tr.robots.bots[0]["st"])
	_run(tr, 30 * 90)
	_run(tl, 30 * 90)
	k.eq([tl.robots.signature(), tl.processor_of("farm_1"), tl.money, tl.sold, tl.made_pop, tl.made_sea], [tr.robots.signature(), tr.processor_of("farm_1"), tr.money, tr.sold, tr.made_pop, tr.made_sea], "90 s later the reloaded run is identical, machine included")
	k.eq(tl.check_invariants(), [], "raw / popcorn / seasoned conservation holds")
	# ---- a wallet that cannot take the sale: the hauler keeps the goods, nothing is credited twice, and delivery happens once later
	var cc: Sim = _farm()
	for i in 8:
		cc.world.cut_plant("farm_1", 700 + i)
	cc.picked["farm_1"] = 8
	cc.robots.depot_of("farm_1")["crates"] = [8]
	cc.robots.hire("hauler")
	cc.money = Defs.MONEY_MAX - 5
	_run(cc, 30 * 40)
	k.eq(cc.sold, 0, "wallet full: nothing was sold or credited")
	k.eq(cc.robots.corn_total(), 8, "the 8 ears are still in the hauler's hands (no loss)")
	cc.money = 0
	_run(cc, 30 * 60)
	k.eq([cc.sold, cc.money], [8, 8 * int(cc.stat("corn_price"))], "once the wallet can take it, the 8 ears are sold and paid exactly once")
	k.eq(cc.check_invariants(), [], "invariants")
	quit(k.finish())
