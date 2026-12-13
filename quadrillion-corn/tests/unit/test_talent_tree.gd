extends SceneTree
## Step 22: the talent tree. Structure (costs, prerequisites, reachability, nobody buys everything), every new rule-changing effect
## (bounded, real plants only, no golden created), reversible respec with exact refunds, the basket guard, progression-opened popcorn
## line and the real legacy-save (schema 10) conversion.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Stats = preload("res://scripts/Stats.gd")
const Store = preload("res://scripts/SaveStore.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")


func _field() -> Sim:
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.0, 24.0)
	s.prev_pos = s.pos
	return s


## A large field (farm_1) with the player on a plant: enough standing corn for a minute of play.
func _farm() -> Sim:
	var s := Sim.new()
	s.enter_area("farm_1")
	s.pos = AreaGen.plant_pos(s.world.info("farm_1"), 40)
	s.prev_pos = s.pos
	return s


func _give(s: Sim, n: int) -> void:
	for q in n:
		s.golden_sources["plant:t%d" % s.golden_sources.size()] = true
	s.golden += n
	s.golden_earned += n


func _learn_all(s: Sim, ids: Array) -> void:
	for i in ids:
		s.learn(String(i))


func _count(evs: Array, t: String, key: String = "", val: Variant = null) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t and (key == "" or e.get(key) == val):
			n += 1
	return n


func _initialize() -> void:
	var k := Kit.new("test_talent_tree")
	# ---- structure
	var total: int = 0
	var ids: Array = []
	for t: Dictionary in Defs.TALENTS:
		total += int(t["cost"])
		ids.append(t["id"])
		k.ok(int(t["cost"]) >= 1 and int(t["cost"]) <= 4, "%s costs 1-4" % t["id"])
	k.ok(Defs.TALENTS.size() >= 10 and Defs.TALENTS.size() <= 12, "10-12 nodes (%d)" % Defs.TALENTS.size())
	k.ok(total >= 25 and total <= 32, "total cost %d is in the 25-32 draft target and exceeds the 15 lifetime points" % total)
	# every node is reachable (prerequisites listed earlier, no cycle) and cheaply affordable alone within 15 points via its chain
	var seen: Dictionary = {}
	for t: Dictionary in Defs.TALENTS:
		for r in t["req"]:
			k.ok(seen.has(r), "%s: prerequisite %s is listed before it (acyclic)" % [t["id"], r])
		seen[t["id"]] = true
	for t: Dictionary in Defs.TALENTS:
		var chain_cost: int = 0
		var todo: Array = [t["id"]]
		var done: Dictionary = {}
		while not todo.is_empty():
			var cur: String = todo.pop_back()
			if done.has(cur):
				continue
			done[cur] = true
			for x: Dictionary in Defs.TALENTS:
				if x["id"] == cur:
					chain_cost += int(x["cost"])
					todo.append_array(x["req"])
		k.ok(chain_cost <= 15, "%s (with its whole prerequisite chain, %d) is reachable inside 15 points" % [t["id"], chain_cost])
	var rich := Sim.new()
	_give(rich, 15)
	for t: Dictionary in Defs.TALENTS:
		rich.learn(t["id"])
	k.ok(rich.talents.size() < Defs.TALENTS.size(), "with all 15 points the whole tree cannot be bought (%d of %d nodes)" % [rich.talents.size(), Defs.TALENTS.size()])
	k.eq(rich.golden + rich.talent_spent(), rich.golden_earned, "held + spent == earned")
	# ---- prerequisites, locked/unaffordable, dependents, respec
	var s := Sim.new()
	_give(s, 15)
	k.ok(not s.learn("chain"), "Chain Harvest is locked without Overkill")
	k.eq(s.missing_req("chain"), ["overkill"], "the missing prerequisite is named")
	k.ok(s.learn("overkill") and s.learn("chain") and s.learn("shockwave"), "the manual branch learns in order")
	k.ok(not s.forget("overkill"), "Overkill cannot be forgotten while Chain Harvest needs it")
	k.ok(s.learn("overclock"), "Overclock (no prerequisite)")
	k.ok(s.learn("finale"), "with both prerequisites and 4 points left Grand Finale opens")
	k.ok(not s.forget("shockwave"), "Shockwave cannot be forgotten while Grand Finale needs it")
	k.eq(s.check_invariants(), [], "invariants")
	var spent: int = s.talent_spent()
	k.eq(s.respec(), spent, "respec refunds exactly what was paid")
	k.eq(s.golden, s.golden_earned, "...all of it back in the held count")
	k.eq(s.golden_earned, 15, "...and the lifetime count is untouched")
	k.eq(s.talents.size(), 0, "no talent remains")
	k.eq(s.respec(), 0, "a second respec does nothing")
	var s2 := Sim.new()
	_give(s2, 15)
	_learn_all(s2, ["overkill", "chain", "shockwave", "overclock"])
	k.ok(s2.learn("finale") and s2.talents.has("finale"), "all prerequisites + 4 points: Grand Finale opens")
	k.eq(s2.golden, 15 - 1 - 2 - 3 - 3 - 4, "cost deducted exactly")
	# ---- Deep Basket: bounded capacity, and the basket guard
	var b := _field()
	_give(b, 5)
	var cap0: int = b.capacity
	_learn_all(b, ["magnet", "bottomless"])
	k.eq(b.capacity, cap0 + Defs.DEEP_BASKET_BONUS, "Deep Basket adds a fixed %d ears of capacity" % Defs.DEEP_BASKET_BONUS)
	b.carried = cap0 + 10
	var ev0: int = b.drain_events().size()
	k.ok(not b.forget("bottomless"), "forgetting Deep Basket is refused while the basket holds more than the smaller capacity (nothing is lost)")
	k.eq(b.respec(), -1, "so is a respec")
	k.ok(b.talents.has("bottomless") and b.carried == cap0 + 10, "...and nothing changed")
	b.carried = cap0
	k.ok(b.forget("bottomless"), "once it fits, forgetting works")
	k.eq(b.capacity, cap0, "capacity is back")
	# ---- Pop Mastery / Parallel Pans: price and speed, no new corn
	var p := Sim.new()
	var raw: int = p.product_cents("popcorn", 100)
	_give(p, 10)
	_learn_all(p, ["critical", "pop_mastery"])
	k.eq(p.product_cents("popcorn", 100), raw * Defs.POP_MASTERY_PCT / 100, "popcorn pays +30% per ear")
	var t_before: int = p._stage_ticks("pop_ticks")
	_learn_all(p, ["parallel"])
	k.ok(p._stage_ticks("pop_ticks") < t_before and p._stage_ticks("sea_ticks") < int(Defs.PROCESSOR["sea_ticks"]), "Parallel Pans shortens both stages (%d -> %d ticks)" % [t_before, p._stage_ticks("pop_ticks")])
	# ---- Overclock: robots only, rates only
	var o := Sim.new()
	var mv0: float = o.robots.value("harvester", "move")
	var am0: float = o.robots.value("harvester", "amount")
	_give(o, 3)
	o.learn("overclock")
	k.near(o.robots.value("harvester", "move"), mv0 * 1.25, 0.0001, "Overclock: robots walk 25% faster")
	k.eq(o.robots.value("harvester", "amount"), am0, "...but carry/cut exactly as much as before")
	# ---- Chain / Shockwave / Finale: bounded extra hits on real plants
	var base := _farm()
	base.money = 1_000_000_000
	var tool_ok: bool = base.buy_tool("combine")
	k.ok(tool_ok, "fixture: a Combine so one swing reaches several plants")
	_give(base, 15)
	_learn_all(base, ["overkill", "chain", "shockwave", "overclock", "finale"])
	var worst: int = 0
	var fx: Dictionary = {"chain": 0, "shockwave": 0, "finale": 0}
	var swings0: int = base.swings
	var talent_gold: int = base.golden_earned
	for i in 30 * 60:
		if i % 20 == 0:                       # unit-test fixture: walk on to fresh corn (the field near one plant holds only ~15)
			base.pos = AreaGen.plant_pos(base.world.info("farm_1"), 40 + (i / 20) * 9)
			base.prev_pos = base.pos
		base.step()
		var evs: Array = base.drain_events()
		worst = maxi(worst, _count(evs, "hit"))
		for e: Dictionary in evs:
			if e["t"] == "talent_fx":
				fx[e["kind"]] = int(fx[e["kind"]]) + 1
				k.ok(int(e["n"]) <= Defs.FINALE_MAX_TARGETS, "an effect never touches more than %d plants (%d)" % [Defs.FINALE_MAX_TARGETS, int(e["n"])])
	var amount: int = int(base.stat("harvest_amount"))
	k.ok(worst <= amount * (1 + Defs.OVERKILL_MAX_TARGETS) + 1 + Defs.FINALE_MAX_TARGETS, "no tick produced a runaway number of hits (%d)" % worst)
	k.ok(fx["chain"] > 0, "Chain Harvest fired (%d)" % fx["chain"])
	k.ok(fx["shockwave"] > 0, "Shockwave fired (%d, in %d swings)" % [fx["shockwave"], base.swings - swings0])
	k.ok(fx["finale"] > 0, "Grand Finale fired (%d)" % fx["finale"])
	k.ok(fx["finale"] <= (base.swings - swings0) / Defs.FINALE_EVERY + 1, "Finale fires at most once per %d swings" % Defs.FINALE_EVERY)
	k.eq(base.golden_earned, talent_gold, "no talent created golden corn")
	k.eq(base.check_invariants(), [], "invariants hold after a minute of every manual talent")
	# the same field without the talents clears fewer plants in the same time (the rule changed the result)
	var plain := _farm()
	plain.money = 1_000_000_000
	plain.buy_tool("combine")
	for i in 30 * 60:
		if i % 20 == 0:
			plain.pos = AreaGen.plant_pos(plain.world.info("farm_1"), 40 + (i / 20) * 9)
			plain.prev_pos = plain.pos
		plain.step()
		plain.drain_events()
	var cb: int = int(base.world.cut_count.get("farm_1", 0))
	var cp: int = int(plain.world.cut_count.get("farm_1", 0))
	k.ok(cb >= cp, "the talents never make the manual harvest slower (%d vs %d plants)" % [cb, cp])
	# ---- the popcorn line opens with progression, not golden
	var pr := Sim.new()
	k.ok(not pr.processor_active() and not pr.seasoning_on(), "a new game has neither")
	pr.completed["farm_1"] = true
	k.ok(pr.processor_active() and not pr.seasoning_on(), "leaving farm_1 opens the popcorn machine (no golden spent)")
	pr.completed["farm_2"] = true
	k.ok(pr.seasoning_on(), "leaving farm_2 opens the seasoning stage")
	k.eq(pr.golden, 0, "...without any golden corn")
	# ---- real schema-10 save: Factory Key + Seasoning talents become unlocks, points refunded, state valid
	var lg := Sim.new()
	_give(lg, 8)
	lg.talents = {"factory": true, "seasoning": true, "overkill": true}
	lg.golden = 8 - 3 - 2 - 1
	var txt: String = Store.encode(lg)
	var j: Dictionary = JSON.parse_string(txt)
	j["schema"] = 10
	var r: Dictionary = Store.decode(JSON.stringify(j))
	k.ok(r["ok"], "a schema-10 file with the old talents loads (%s)" % str(r["error"]))
	if r["ok"]:
		var m: Sim = r["sim"]
		k.ok(m.processor_active() and m.seasoning_on(), "the popcorn machine and seasoning stay open")
		k.eq(m.legacy_converted, ["factory", "seasoning"], "the conversion is recorded")
		k.ok(m.talents.has("overkill") and not m.talents.has("factory"), "Overkill stays, the old talents are gone")
		k.eq(m.golden + m.talent_spent(), m.golden_earned, "held + spent == earned after the conversion")
		k.eq(m.golden, 8 - 1, "the 5 points paid for them are back")
		k.eq(m.check_invariants(), [], "invariants")
	quit(k.finish())
