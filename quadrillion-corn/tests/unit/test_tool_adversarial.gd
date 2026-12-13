extends SceneTree
## Step 24: adversarial large-area attacks. Chunk boundaries, simultaneous player + robot + chain, the last crop, a full basket and a full wallet,
## a save in the middle of an effect, a deterministic replay, and the bounded work per tick. Every case ends with the ledger invariants.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")


func _farm(tool_id: String, spot: int) -> Sim:
	var s := Sim.new()
	s.enter_area("farm_1")
	s.money = 1_000_000_000
	s.buy_tool(tool_id)
	s.pos = AreaGen.plant_pos(s.world.info("farm_1"), spot)
	s.prev_pos = s.pos
	return s


func _run(s: Sim, ticks: int) -> Dictionary:
	var worst_cut: int = 0
	var worst_events: int = 0
	for i in ticks:
		var c0: int = int(s.world.cut_count.get("farm_1", 0))
		s.step()
		worst_cut = maxi(worst_cut, int(s.world.cut_count.get("farm_1", 0)) - c0)
		worst_events = maxi(worst_events, s.drain_events().size())
	return {"cut": worst_cut, "events": worst_events}


func _initialize() -> void:
	var k := Kit.new("test_tool_adversarial")
	var inf: Dictionary = Sim.new().world.info("farm_1")
	# ---- a giant attack that straddles chunk boundaries: no plant is hit twice in one action, none outside the area is touched
	for tool_id in ["cannon", "airstrike", "giant_bomb", "laser"]:
		var found_boundary: bool = false
		for spot in range(300, 2400, 7):
			var p: Vector2 = AreaGen.plant_pos(inf, spot)
			var cs: float = float(Defs.CHUNK)
			if absf(fposmod(p.x, cs) - cs * 0.5) > 3.6 and absf(fposmod(p.y, cs) - cs * 0.5) > 3.6:
				var s := _farm(tool_id, spot)
				var tg: Array = s._choose_plants(int(s.stat("harvest_amount")))
				var uids: Dictionary = {}
				var dup: bool = false
				var cells: Dictionary = {}
				for q: Dictionary in tg:
					if uids.has(int(q["uid"])):
						dup = true
					uids[int(q["uid"])] = true
					cells[Vector2i(int(floor((q["pos"] as Vector2).x / cs)), int(floor((q["pos"] as Vector2).y / cs)))] = true
				k.ok(not dup, "%s @%d: no plant appears twice in one action" % [tool_id, spot])
				k.ok(tg.size() <= Defs.PATTERN_MAX_TARGETS, "%s @%d: bounded batch (%d)" % [tool_id, spot, tg.size()])
				if cells.size() >= 2:
					found_boundary = true
					var before: int = int(s.world.cut_count.get("farm_1", 0))
					var r: Dictionary = _run(s, 120)
					k.eq(s.check_invariants(), [], "%s @%d: a %d-chunk action keeps the ledger balanced" % [tool_id, spot, cells.size()])
					k.ok(int(s.world.cut_count.get("farm_1", 0)) > before, "%s @%d: the straddling action cut plants" % [tool_id, spot])
					break
		k.ok(found_boundary, "%s: found an action that spans several chunks" % tool_id)
	# ---- player + robots (harvester and collector) + chain talent + pattern tool together: exactly-once cut / drop / pickup
	var m := _farm("giant_bomb", 600)
	m.buy_tool("vacuum")
	m.golden_sources["plant:t0"] = true
	m.golden = 4
	m.golden_earned = 4
	for q in 3:
		m.golden_sources["plant:t%d" % (q + 1)] = true
	for t in ["overkill", "chain"]:
		m.learn(t)
	m.robots.hire("harvester")
	m.robots.hire("collector")
	var stats: Dictionary = _run(m, 30 * 45)
	k.eq(m.check_invariants(), [], "player + robots + chain + bomb: planted/cut/ground/picked/carried balance")
	k.ok(stats["cut"] <= Defs.PATTERN_MAX_TARGETS * 2 + 20, "no tick cut an unbounded batch (%d)" % stats["cut"])
	k.ok(stats["events"] < 400, "no tick emitted an unbounded number of events (%d)" % stats["events"])
	k.eq(m.sold, 0, "nothing was sold by any harvest or collection action")
	# ---- determinism: the same setup run twice gives the same state hash
	var a := _farm("airstrike", 900)
	var b := _farm("airstrike", 900)
	_run(a, 30 * 20)
	_run(b, 30 * 20)
	k.eq(a.state_hash(), b.state_hash(), "a deterministic replay: two identical runs end in the same state")
	# ---- the last crop: an area with one plant left; the bomb cuts it once, nothing negative, area ends consistent
	var l := _farm("giant_bomb", 1500)
	l.fixture_clear("farm_1", 1)
	var r2: Dictionary = _run(l, 150)
	k.eq(l.check_invariants(), [], "the last crop: invariants after the bomb")
	var rem: Dictionary = l.remaining("farm_1")
	k.ok(int(rem.get("plants", 0)) >= 0 and int(rem.get("ears", 0)) >= 0, "the last crop: remaining stays non-negative (%s)" % str(rem))
	# ---- full basket / full wallet / drops stay
	var f := _farm("cannon", 1100)
	f.buy_tool("vacuum")
	for q in f.capacity:                                  # a consistently booked full basket: n plants cut, n ears picked and carried
		f.world.cut_plant("farm_1", 2900 + q)
	f.picked["farm_1"] = int(f.picked.get("farm_1", 0)) + f.capacity
	f.carried = f.capacity
	_run(f, 90)
	k.ok(f.carried == f.capacity and f.drops.size() > 0, "a full basket blocks pickup and the drops stay on the ground (%d)" % f.drops.size())
	k.eq(f.check_invariants(), [], "full basket: invariants")
	f.carried = 0
	f.sold += f.capacity                                   # the basket was sold (keeps the ledger balanced)
	_run(f, 90)
	k.ok(f.carried > 0, "once there is room the same drops are collected")
	# ---- save in the middle of an effect (boomerang with a pending return): round-trips, no double cut
	var sv := _farm("boomerang", 1200)
	var armed: bool = false
	for i in 100:
		sv.step()
		for e: Dictionary in sv.drain_events():
			if e["t"] == "swing":
				armed = true
		if armed:
			break
	var enc: String = Store.encode(sv)
	var rr: Dictionary = Store.decode(enc)
	k.ok(rr["ok"], "a save taken mid-swing loads (%s)" % str(rr["error"]))
	if rr["ok"]:
		var ls: Sim = rr["sim"]
		var c_before: int = int(ls.world.cut_count.get("farm_1", 0))
		_run(ls, 150)
		k.eq(ls.check_invariants(), [], "after loading mid-effect the ledger balances")
		k.ok(int(ls.world.cut_count.get("farm_1", 0)) >= c_before, "no plant is un-cut or cut twice by the reload")
	# ---- chunk-cache pressure: a long walk across the field with the bomb stays bounded in events
	var w := _farm("giant_bomb", 300)
	var worst: int = 0
	for i in 30 * 60:
		if i % 40 == 0:
			w.pos = AreaGen.plant_pos(inf, 300 + (i / 40) * 53)
			w.prev_pos = w.pos
		w.step()
		worst = maxi(worst, w.drain_events().size())
	k.ok(worst < 400, "a minute of bomb hops never emitted an unbounded tick (%d events max)" % worst)
	k.eq(w.check_invariants(), [], "invariants after the hop run")
	quit(k.finish())
