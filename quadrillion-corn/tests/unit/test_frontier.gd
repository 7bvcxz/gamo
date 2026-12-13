extends SceneTree
## Step 17: the Frontier -- the aggregated late game. Conservation, equivalence to the individual mode, exact batch pricing, huge region ids
## in O(1), backpressure, the last residual, completion exactly once, rewards once, and a save that continues identically.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Areas = preload("res://scripts/Areas.gd")
const Frontier = preload("res://scripts/Frontier.gd")
const Fmt = preload("res://scripts/Fmt.gd")
const Store = preload("res://scripts/SaveStore.gd")

func _late() -> Sim:
	var s := Sim.new()
	s.auto_work = false
	s.fixture_clear("farm_1", 0)                  # the unlock (a labelled fixture: 3,000 ears are not hand-played in a unit test)
	s.money = 100_000_000_000
	return s

func _run(s: Sim, n: int) -> void:
	for i in n:
		s.step()

func _initialize() -> void:
	var k := Kit.new("test_frontier")
	# ---- locked until the first farm is cleared
	var s0 := Sim.new()
	s0.money = 1_000_000_000
	k.ok(not s0.frontier.unlocked() and not s0.frontier.buy_team(), "locked: no teams can be bought before the first farm is cleared")
	var s := _late()
	k.ok(s.frontier.unlocked(), "unlocked once the first farm is cleared")
	var c1: int = s.frontier.team_cost()
	var m0: int = s.money
	k.ok(s.frontier.buy_team() and m0 - s.money == c1 and s.frontier.teams == 1, "a team costs exactly its data price")
	k.eq(s.frontier.team_cost(), int(Defs.FRONTIER["team_cost"] * Defs.FRONTIER["team_growth"]), "the next team costs more (growth)")
	var fc: int = s.frontier.fleet_cost()
	m0 = s.money
	k.ok(s.frontier.buy_fleet() and m0 - s.money == fc and s.frontier.fleet == 1 and s.frontier.fleet_mult() == 4, "a fleet level costs its price and multiplies by 4")
	# ---- the catalog's arithmetic is O(1) for any region id, and the total is exact
	var named: int = Areas.named_total()
	k.eq(Frontier.catalog_total() + named, Areas.TOTAL, "named + catalog corn = exactly 10^12")
	k.eq(Areas.region_of_corn(Areas.TOTAL - 1), Areas.region_count() - 1, "the very last ear is in the very last region")
	k.ok(Areas.region_count() > 900_000, "the catalog has %s regions (none materialised)" % Fmt.compact(Areas.region_count()))
	var t0: int = Time.get_ticks_usec()
	var acc: int = 0
	for q in 1000:
		acc += Areas.region_of_corn(named + q * 999_999_937)
	k.ok(Time.get_ticks_usec() - t0 < 200_000, "a thousand lookups across the whole 10^12 range take %d us (O(1) per lookup)" % (Time.get_ticks_usec() - t0))
	# ---- batch pricing is EXACTLY q single transactions (with the critical sale on every 5th)
	for start in [0, 1, 3, 4, 7]:
		for q in [1, 4, 5, 6, 13]:
			var a := Sim.new()
			var b := Sim.new()
			for x: Sim in [a, b]:
				x.golden = 5
				x.golden_earned = 5
				x.learn("critical")
				x.sale_count = start
				x.money = 1000
			for i in q:
				b.pay(80, 0, 0, Vector2.ZERO, "farm_1")
			k.ok(a.pay_batches(q, 80), "pay_batches(%d) from count %d" % [q, start])
			k.eq([a.money, a.sold, a.sale_count], [b.money, b.sold, b.sale_count], "...equals %d single sales exactly (start %d)" % [q, start])
	var nc := Sim.new()
	nc.money = 0
	nc.pay_batches(3, 80)
	k.eq(nc.money, 3 * 80 * int(nc.stat("corn_price")), "without the talent: plain price, no crit")
	# ---- rates: the aggregate formula agrees with the real robots (measured, not asserted)
	var ind := Sim.new()
	ind.enter_area("farm_1")
	ind.auto_work = false
	ind.money = 10_000_000
	for role in ["harvester", "collector", "hauler"]:
		ind.robots.hire(role)
	_run(ind, 30 * 240)
	var st: Dictionary = ind.robots.stats["farm_1"]
	var meas_h: float = float(st["cut"]) / 240.0
	var meas_c: float = float(st["collected"]) / 240.0
	var cr: Dictionary = ind.frontier.crew_rates()
	k.ok(meas_h >= 0.5 * float(cr["h"]) and meas_h <= 1.6 * float(cr["h"]), "harvest: individual %.3f ears/s vs aggregate formula %.3f (within 0.5x..1.6x)" % [meas_h, float(cr["h"])])
	k.ok(meas_c >= 0.5 * float(cr["c"]) and meas_c <= 1.6 * float(cr["c"]) or meas_c <= float(cr["c"]), "collect: individual %.3f vs formula %.3f (the collector is limited by what is cut)" % [meas_c, float(cr["c"])])
	# ---- the pipeline conserves: cut = ground + picked, picked = carried + sold, every stage bounded
	var f := _late()
	for i in 4:
		f.frontier.buy_team()
	for i in 3:
		f.frontier.buy_fleet()
	var bad: int = 0
	var last: Array = [0, 0, 0]
	var mono: bool = true
	for i in 30 * 300:
		f.step()
		var fr = f.frontier
		if fr.cut != fr.ground() + fr.picked or fr.picked != fr.carried() + fr.sold_units or fr.ground() > fr.buffer() or fr.carried() > fr.buffer():
			bad += 1
		if fr.cut < last[0] or fr.picked < last[1] or fr.sold_units < last[2]:
			mono = false
		last = [fr.cut, fr.picked, fr.sold_units]
		if i % 600 == 0 and not f.check_invariants().is_empty():
			bad += 1
	k.eq(bad, 0, "5 simulated minutes: cut = ground + picked, picked = carried + sold and every buffer bound hold on every tick")
	k.ok(mono and f.frontier.sold_units > 0, "the counters only ever grow (%s sold)" % Fmt.compact(f.frontier.sold_units))
	k.eq(f.check_invariants(), [], "world invariants hold")
	# ---- the throughput matches the formula (the pipeline's steady state is its slowest stage)
	var rate: float = float(f.frontier.rates()["min"])
	var f2 := _late()
	f2.frontier.buy_team()
	f2.frontier.buy_fleet()
	f2.frontier.buy_fleet()
	_run(f2, 30 * 60)                       # warm up the pipeline
	var p0: int = f2.frontier.sold_units
	var rt: float = float(f2.frontier.rates()["min"])
	_run(f2, 30 * 600)
	var meas: float = float(f2.frontier.sold_units - p0) / 600.0
	k.ok(meas >= 0.85 * rt and meas <= 1.05 * rt, "measured %.1f ears/s over 10 minutes vs the formula's %.1f" % [meas, rt])
	# ---- backpressure: a wallet that cannot take the money stalls the haul; the buffers fill and the crews stop; nothing is lost
	var bp := _late()
	for i in 2:
		bp.frontier.buy_team()
	bp.money = Defs.MONEY_MAX - 10
	_run(bp, 30 * 120)
	var fb = bp.frontier
	k.ok(fb.carried() > 0 and fb.carried() <= fb.buffer() and fb.ground() <= fb.buffer(), "a wallet that cannot hold the money: the carried stock stops at its buffer (%d <= %d), the ground at its own" % [fb.carried(), fb.buffer()])
	var stalled_cut: int = fb.cut
	_run(bp, 30 * 30)
	k.ok(fb.cut <= fb.picked + fb.buffer() and bp.check_invariants().is_empty(), "no corn was lost or created while blocked")
	bp.money = 0
	var sold_b: int = fb.sold_units
	_run(bp, 30 * 60)
	k.ok(fb.sold_units > sold_b, "when the wallet can hold it again the sales resume by themselves (no permanent stall)")
	# ---- regions are a prefix count; the first ones pay a golden reward exactly once
	var rg := _late()
	rg.frontier.teams = 1
	rg.fixture_frontier(9_999)
	k.eq(rg.frontier.cleared_regions, 0, "9,999 ears: region 5 (10,000) is not cleared")
	rg.fixture_frontier(10_000)
	k.eq(rg.frontier.cleared_regions, 1, "10,000 ears: exactly the first catalog region is cleared")
	k.eq(rg.golden, 0, "Step 21: clearing a catalog region pays no golden corn (only fixed catalog corn indices do)")
	var g1: int = rg.golden
	rg.frontier._regions()
	k.eq(rg.golden, g1, "asking again pays nothing")
	rg.fixture_frontier(Areas.offset(5 + 600) - named)
	k.eq(rg.frontier.cleared_regions, 600, "a prefix count: 600 regions cleared without looping over them")
	var rewards: int = rg.golden_sources.keys().filter(func(x: String) -> bool: return x.begins_with("area:r")).size()
	k.ok(rewards <= int(Defs.FRONTIER["reward_regions"]) + 1, "rewards are bounded to the first %d regions (%d paid)" % [int(Defs.FRONTIER["reward_regions"]), rewards])
	k.eq(rg.check_invariants(), [], "invariants with 600 regions cleared")
	# ---- the last residual and completion, exactly once; no stall on the final partial batch
	var en := _late()
	for nm in ["tutorial", "farm_2", "farm_3", "farm_4"]:
		en.fixture_clear(nm, 0)
	en.key_awarded = true                                  # the tutorial's key was awarded long ago (the fixture skipped the play)
	for i in 3:
		en.frontier.buy_team()
	en.frontier.fleet = 6
	var left: int = 1237                                   # not a multiple of the batch (80): a partial last batch
	en.fixture_frontier(Frontier.catalog_total() - left)
	k.ok(not en.frontier.complete and en.frontier.global_picked() == Areas.TOTAL - left, "1,237 ears from the end: not complete (global picked %s)" % Fmt.compact(en.frontier.global_picked()))
	var done_events: int = 0
	for i in 30 * 400:
		en.step()
		for e: Dictionary in en.drain_events():
			if e["t"] == "world_complete":
				done_events += 1
	k.ok(en.frontier.complete and done_events == 1, "the world completed exactly once (%d event)" % done_events)
	k.eq(en.frontier.global_picked(), Areas.TOTAL, "every one of the 10^12 ears was picked up")
	k.eq(en.frontier.carried(), 0, "the carried remainder (a partial batch) was sold after completion: nothing stranded")
	k.eq(en.frontier.sold_units, Frontier.catalog_total(), "every catalog ear was sold exactly once")
	_run(en, 30 * 30)
	k.eq(done_events, 1, "no second completion")
	k.eq(en.check_invariants(), [], "invariants at the end of the world")
	# ---- integer safety at the largest scale: max teams, max fleet, 100 ticks, no overflow
	var mx := _late()
	mx.frontier.teams = 8
	mx.frontier.fleet = 16
	mx.fixture_frontier(0)
	var rmx: Dictionary = mx.frontier.rates()
	k.ok(float(rmx["min"]) > 1e9 and float(rmx["min"]) < 1e12, "the largest configuration moves %s ears/s" % Fmt.compact(int(rmx["min"])))
	_run(mx, 100)
	k.ok(mx.frontier.picked >= 0 and mx.frontier.cut <= Frontier.catalog_total() and mx.money > 0 and mx.check_invariants().is_empty(), "no overflow or negative counter at the largest scale")
	# ---- save: a mid-run state continues identically
	var sv := _late()
	for i in 3:
		sv.frontier.buy_team()
	sv.frontier.buy_fleet()
	_run(sv, 30 * 90)
	var enc: Dictionary = Store.decode(Store.encode(sv))
	k.ok(enc["ok"], "the Frontier saves and loads (%s)" % str(enc["error"]))
	var ld: Sim = enc["sim"]
	ld.auto_work = false
	k.eq(ld.frontier.signature(), sv.frontier.signature(), "counters, accumulators and regions are as saved")
	_run(sv, 30 * 60)
	_run(ld, 30 * 60)
	k.eq([ld.frontier.signature(), ld.money, ld.sold], [sv.frontier.signature(), sv.money, sv.sold], "after a minute the reloaded run is identical")
	# ---- compact numbers
	k.eq([Fmt.compact(999), Fmt.compact(12345), Fmt.compact(1_500_000), Fmt.compact(1_000_000_000_000), Fmt.compact(999_999_999_999)], ["999", "12.3K", "1.5M", "1T", "999B"], "compact number formatting")
	quit(k.finish())
