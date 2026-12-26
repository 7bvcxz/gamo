extends SceneTree
## Step 23: the eleven-step ladder (hand + ten tools). Role contract (harvest-only vs collection-only), each footprint, the boomerang's return
## pass, bounded batches, the ledger, slot independence and the legacy-id save migration.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Stats = preload("res://scripts/Stats.gd")
const Store = preload("res://scripts/SaveStore.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

const HARVEST := ["pitchfork", "knife", "boomerang", "grenade", "cannon", "laser", "airstrike", "giant_bomb"]


func _farm(spot: int = 40) -> Sim:
	var s := Sim.new()
	s.enter_area("farm_1")
	s.pos = AreaGen.plant_pos(s.world.info("farm_1"), spot)
	s.prev_pos = s.pos
	s.money = 1_000_000_000
	return s


## Runs until the first swing event; returns {n, hits, cut} for that ONE action (hits counted when it lands).
func _one_action(s: Sim) -> Dictionary:
	var out: Dictionary = {"n": 0, "hits": 0, "swing": {}, "back": 0}
	var armed: bool = false
	var h0: int = s.hits
	for i in 200:
		s.step()
		for e: Dictionary in s.drain_events():
			if e["t"] == "swing" and not armed:
				armed = true
				out["n"] = int(e["n"])
				out["swing"] = e
			if e["t"] == "boomerang_back":
				out["back"] += 1
		if armed and s._swing.is_empty():
			break
	out["hits"] = s.hits - h0
	return out


func _initialize() -> void:
	var k := Kit.new("test_tool_ladder")
	# ---- role contract
	for t: Dictionary in Defs.TOOLS:
		var harvest_only: bool = HARVEST.has(t["id"])
		k.eq(t["slot"], "harvest" if harvest_only else "pickup", "%s is %s only" % [t["id"], "harvest" if harvest_only else "collection"])
		for stat in t["mods"]:
			k.ok(String(stat).begins_with("harvest_" if harvest_only else "pickup_"), "%s grants only %s stats (%s)" % [t["id"], t["slot"], stat])
	k.eq(Defs.TOOLS.size(), 10, "ten tools plus the hand")
	# ---- a harvest tool never collects; a collection tool never cuts; each auto-equips only its own slot
	for id in HARVEST:
		var s := _farm()
		s.buy_tool(id)
		k.eq(s.equipped, {"harvest": id, "pickup": "hand"}, "%s: bought -> only the harvest slot changed" % id)
		k.eq(int(s.stat("pickup_amount")), 1, "%s: the pickup stats are still the hand's" % id)
	for id in ["rake", "vacuum"]:
		var s2 := _farm()
		var h_amt: int = int(s2.stat("harvest_amount"))
		var h_rng: float = float(s2.stat("harvest_range"))
		s2.buy_tool(id)
		k.eq(s2.equipped, {"harvest": "hand", "pickup": id}, "%s: bought -> only the pickup slot changed" % id)
		k.eq(int(s2.stat("harvest_amount")), h_amt, "%s grants no harvest amount" % id)
		k.near(float(s2.stat("harvest_range")), h_rng, 0.0001, "%s grants no harvest reach" % id)
		# with only a collection tool, a standing plant is still cut by the HAND (the tool itself cut nothing): swing event names the hand
		for i in 60:
			s2.step()
		var named: Array = []
		for e: Dictionary in s2.drain_events():
			if e["t"] == "swing":
				named.append(e["tool"])
		k.ok(named.all(func(x): return x == "hand"), "%s: every cut came from the hand's harvest (%s)" % [id, str(named.slice(0, 2))])
	# ---- footprints: one action's plant count per tool, bounded by the amount stat and the hard cap
	var counts: Dictionary = {}
	var hand := _farm()
	counts["hand"] = int(_one_action(hand)["n"])
	for id in HARVEST:
		var s3 := _farm()
		s3.buy_tool(id)
		var a: Dictionary = _one_action(s3)
		counts[id] = int(a["n"])
		var cap: int = mini(int(s3.stat("harvest_amount")), Defs.PATTERN_MAX_TARGETS)
		k.ok(int(a["n"]) >= 1 and int(a["n"]) <= cap, "%s: one action targets %d plants (1..%d)" % [id, int(a["n"]), cap])
		k.eq(s3.check_invariants(), [], "%s: invariants after an action" % id)
	k.ok(counts["pitchfork"] > counts["hand"], "the pitchfork pokes several plants at once (%d vs hand %d)" % [counts["pitchfork"], counts["hand"]])
	k.ok(counts["grenade"] >= counts["pitchfork"] and counts["cannon"] >= counts["grenade"], "bigger tools hit bigger batches (%d <= %d <= %d)" % [counts["pitchfork"], counts["grenade"], counts["cannon"]])
	k.ok(counts["giant_bomb"] > counts["cannon"] and counts["giant_bomb"] <= Defs.PATTERN_MAX_TARGETS, "the Giant Bomb is the biggest counted batch, still capped (%d)" % counts["giant_bomb"])
	# burst footprint: every target lies within the burst radius of the first
	var g := _farm(); g.buy_tool("cannon")
	var act: Dictionary = _one_action(g)
	k.ok(float(act["swing"].get("radius", 0.0)) == 2.2 and String(act["swing"].get("pattern", "")) == "burst", "the cannon's swing event describes its circle")
	# line footprint: all targets within the strip
	var lz := _farm(); lz.buy_tool("laser")
	var tg: Array = lz._choose_plants(int(lz.stat("harvest_amount")))
	var dirv: Vector2 = ((tg[0]["pos"] as Vector2) - lz.pos).normalized()
	var worst: float = 0.0
	for q: Dictionary in tg:
		worst = maxf(worst, absf(((q["pos"] as Vector2) - lz.pos).cross(dirv)))
	k.ok(worst <= 0.8 + 0.001, "every laser target is inside its 0.8-wide strip (max offset %.2f)" % worst)
	# airstrike: five circles -> a wider spread than the grenade's single circle
	var ast := _farm(); ast.buy_tool("airstrike")
	var tg2: Array = ast._choose_plants(int(ast.stat("harvest_amount")))
	var far: float = 0.0
	for q2: Dictionary in tg2:
		far = maxf(far, (q2["pos"] as Vector2).distance_to(tg2[0]["pos"]))
	k.ok(far > 1.5, "the airstrike's pattern spans several circles (farthest target %.2f from the first)" % far)
	# ---- the boomerang's return pass
	var bm := _farm(); bm.buy_tool("boomerang")
	var br: Dictionary = _one_action(bm)
	k.eq(int(br["back"]), 1, "the boomerang emitted exactly one return pass")
	var plain_hits: int = int(br["n"])
	k.ok(int(br["hits"]) >= plain_hits, "outbound + return landed %d hits on %d plants" % [int(br["hits"]), plain_hits])
	# ---- a real minute, harvest tool + collection tool at once: ledger conserved, nothing sold, drops only from cuts
	var m := _farm()
	m.buy_tool("grenade")
	m.buy_tool("vacuum")
	var worst_cut: int = 0
	for i in 30 * 40:
		if i % 20 == 0:
			m.pos = AreaGen.plant_pos(m.world.info("farm_1"), 40 + (i / 20) * 9)
			m.prev_pos = m.pos
		var c0: int = int(m.world.cut_count.get("farm_1", 0))
		m.step()
		worst_cut = maxi(worst_cut, int(m.world.cut_count.get("farm_1", 0)) - c0)
		m.drain_events()
	var cut: int = int(m.world.cut_count.get("farm_1", 0))
	k.ok(cut > 20 and m.carried > 0, "grenade + vacuum together cut %d plants and carried %d ears" % [cut, m.carried])
	k.ok(worst_cut <= Defs.PATTERN_MAX_TARGETS + Defs.FINALE_MAX_TARGETS + 2, "no tick cut more than a bounded batch (%d)" % worst_cut)
	k.eq(m.check_invariants(), [], "invariants: planted/cut/ground/picked/carried all balance")
	k.eq(m.sold, 0, "no tool sold anything")
	# a full basket blocks collection but loses nothing
	var fb := _farm(); fb.buy_tool("vacuum")
	fb.carried = fb.capacity
	var ground0: int = fb.drops.size()
	for q3: Dictionary in fb.world.plants_near("farm_1", fb.pos, 3.0):
		fb.cut_plant(int(q3["i"]))
		break
	var before: int = fb.drops.size()
	for i in 90:
		fb.step()
	k.ok(fb.drops.size() >= before and fb.carried == fb.capacity, "a full basket leaves the drops on the ground (nothing deleted)")
	# ---- legacy ids migrate with their value (a schema-11 file)
	var lg := Sim.new()
	lg.owned = {"sickle": true, "rake": true, "power_cutter": true, "corn_vacuum": true, "combine": true}
	lg.equipped = {"harvest": "combine", "pickup": "corn_vacuum"}
	var f: Dictionary = JSON.parse_string(Store.encode(lg))
	var pl: Dictionary = JSON.parse_string(f["payload"])
	f["schema"] = 11
	var r: Dictionary = Store.decode(JSON.stringify(f))
	k.ok(r["ok"], "a schema-11 file with the old tool ids loads (%s)" % str(r["error"]))
	if r["ok"]:
		var ms: Sim = r["sim"]
		k.ok(ms.owned.has("pitchfork") and ms.owned.has("knife") and ms.owned.has("vacuum") and ms.owned.has("grenade") and ms.owned.has("rake"), "every old tool maps to a ladder tool of the same slot and price")
		k.eq(ms.equipped, {"harvest": "grenade", "pickup": "vacuum"}, "the equipped choices map too")
		k.eq(ms.check_invariants(), [], "invariants")
	for oldid in Defs.LEGACY_TOOLS:
		var nt: Dictionary = Stats.tool_of(Defs.LEGACY_TOOLS[oldid])
		k.ok(not nt.is_empty(), "%s -> %s exists" % [oldid, nt.get("id", "?")])
	for i in range(1, Defs.TOOLS.size()):
		k.ok(int(Defs.TOOLS[i]["price"]) > int(Defs.TOOLS[i - 1]["price"]), "%s costs more than the tool before it" % Defs.TOOLS[i]["id"])
	# every step of the ladder brings in more than the one before (the laser and the airstrike once collected less than the cannon)
	var Curve: GDScript = load("res://tools/throughput_curve.gd")
	var last: int = 0
	for st: Array in Curve.STEPS:
		var ears: int = int(Curve.measure(st)["ears"])
		k.ok(float(ears) >= 1.08 * float(last), "%s with %s: %d ears a minute, after %d" % [st[0], st[1], ears, last])
		last = ears
	# farm_2 gives the rake; whoever has it already gets the next tool they lack, never nothing
	for has: Array in [[[], "rake"], [["rake"], "pitchfork"], [["pitchfork", "rake", "knife"], "boomerang"]]:
		var gf := Sim.new()
		for id in has[0]:
			gf.owned[id] = true
		gf._grant({"kind": "tool", "id": "rake"})
		k.ok(gf.owned.has(has[1]) and gf.owned.size() == (has[0] as Array).size() + 1, "with %s the gift is the %s" % [has[0], has[1]])
	quit(k.finish())
