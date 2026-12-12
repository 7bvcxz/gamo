extends SceneTree
## Step 14: talents change BEHAVIOUR (not just a number), are reversible, bounded, deterministic, and keep every invariant.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Stats = preload("res://scripts/Stats.gd")
const Store = preload("res://scripts/SaveStore.gd")

func _field() -> Sim:
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.0, 24.0)
	s.prev_pos = s.pos
	return s

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

## n corn in the basket through consistent books: n plants cut, n picked up, n carried.
func _stock(s: Sim, n: int, first: int) -> void:
	for i in n:
		s.world.cut_plant(s.area, first + i)
	s.picked[s.area] = int(s.picked.get(s.area, 0)) + n
	s.carried += n


func _give(s: Sim, n: int) -> void:
	s.golden += n
	s.golden_earned += n

func _initialize() -> void:
	var k := Kit.new("test_talents")
	# ---- learning is exact and reversible
	var s := Sim.new()
	k.ok(not s.learn("overkill"), "no golden corn: cannot learn")
	_give(s, 3)
	k.ok(s.learn("overkill"), "learn Overkill for 1")
	k.eq(s.golden, 2, "it cost exactly 1 golden corn")
	k.ok(not s.learn("overkill"), "learning twice is refused")
	k.ok(not s.learn("nonsense"), "an unknown talent is refused")
	k.eq(s.golden + s.talent_spent(), s.golden_earned, "held + spent == earned")
	k.ok(s.forget("overkill"), "unlearning is allowed")
	k.eq(s.golden, 3, "...and refunds the golden exactly")
	k.ok(not s.forget("overkill"), "forgetting twice is refused")
	k.eq(s.check_invariants(), [], "invariants")
	_give(s, 10)
	for t: Dictionary in Defs.TALENTS:
		s.learn(t["id"])
	k.eq(s.talents.size(), Defs.TALENTS.size(), "every talent can be learned with enough golden corn")
	k.eq(s.golden + s.talent_spent(), s.golden_earned, "still balanced")
	k.ok(s.unlocks.has("factory"), "Factory Key unlocks the factory flag")
	s.forget("factory")
	k.ok(not s.unlocks.has("factory"), "...and unlearning takes it away again")
	# ---- Overkill: excess damage spills onto neighbours, bounded
	var base := _field()
	base.levels[Stats.index_of("harvest_damage")] = 4        # damage 5 against HP 3: 2 excess per kill
	base.pos = base.world.plants_near("test_plot", base.pos, 3.0)[0]["pos"]
	base.prev_pos = base.pos
	var no_talent: Array = []
	for i in 12:
		base.step()
		no_talent.append_array(base.drain_events())
	k.ok(base.wasted_damage >= 2, "without the talent the excess is discarded and counted (%d)" % base.wasted_damage)
	k.eq(_count(no_talent, "hit"), _count(no_talent, "drop"), "...and each hit is one kill")
	var ok := _field()
	ok.levels[Stats.index_of("harvest_damage")] = 4
	_give(ok, 1)
	ok.learn("overkill")
	ok.pos = ok.world.plants_near("test_plot", ok.pos, 3.0)[0]["pos"]
	ok.prev_pos = ok.pos
	var with: Array = []
	for i in 12:
		ok.step()
		with.append_array(ok.drain_events())
	var spills: int = 0
	for e: Dictionary in with:
		if e["t"] == "hit" and e.get("spill", false):
			spills += 1
	k.ok(spills >= 1 and spills <= Defs.OVERKILL_MAX_TARGETS, "with Overkill the excess spilled onto %d neighbour(s) (at most %d)" % [spills, Defs.OVERKILL_MAX_TARGETS])
	k.ok(ok.hp_left.size() >= 1 and base.hp_left.size() == 0, "with Overkill the neighbours are left damaged (%d plants with partial HP); without it nothing is: a rule changed, not a number" % ok.hp_left.size())
	k.eq(ok.check_invariants(), [], "invariants hold after spills")
	# bounded: a Combine + max damage + Overkill over 20 s in the dense field never explodes (no runaway chain)
	var big := _field()
	big.money = 100000000
	big.buy_tool("combine")
	for i in Defs.UPGRADES.size():
		big.levels[i] = int(Defs.UPGRADES[i]["max_level"]) / 2
	big._apply_levels()
	_give(big, 1)
	big.learn("overkill")
	var worst_per_tick: int = 0
	for i in 30 * 20:
		big.step()
		var ev: Array = big.drain_events()
		worst_per_tick = maxi(worst_per_tick, _count(ev, "hit"))
	k.ok(worst_per_tick <= int(big.stat("harvest_amount")) * (1 + Defs.OVERKILL_MAX_TARGETS), "no tick ever produced more hits than amount x (1 + spill limit) (%d)" % worst_per_tick)
	k.eq(big.check_invariants(), [], "a maxed Combine with Overkill keeps every invariant")
	# ---- Magnet: ears drift to the player and are collected without moving
	var mg := _field()
	var made: int = 0
	for q: Dictionary in mg.world.plants_near("test_plot", mg.pos, 5.0):
		if made >= 4:
			break
		if mg.cut_plant(int(q["i"])):
			made += 1
	mg.drain_events()
	for j in mg.drops.size():
		mg.drops[j]["pos"] = mg.pos + Vector2(2.4 + 0.1 * j, 0.0)
	mg._rebuild_drop_index()
	var plain := mg
	var far_ok: bool = plain.nearest_drop(plain.pos, float(plain.stat("pickup_range"))).is_empty()
	k.ok(far_ok, "the ears start out of pickup reach")
	for i in 30 * 6:
		plain.step()
	k.eq(plain.carried, 0, "without Magnet they stay where they are and nothing is picked up")
	_give(mg, 2)
	mg.learn("magnet")
	var start: Vector2 = (mg.drops[0]["pos"] as Vector2)
	var max_moved: int = 0
	for i in 30 * 8:
		var before: Array = []
		for d: Dictionary in mg.drops:
			before.append(d["pos"])
		mg.step()
		var moved: int = 0
		for j in mini(before.size(), mg.drops.size()):
			if before[j] != mg.drops[j]["pos"]:
				moved += 1
		max_moved = maxi(max_moved, moved)
	k.ok(mg.carried >= 3, "with Magnet the ears drifted in and were collected while the player stood still (%d)" % mg.carried)
	k.ok(max_moved <= Defs.MAGNET_MAX_PER_TICK, "at most %d ears move per tick" % Defs.MAGNET_MAX_PER_TICK)
	k.eq(mg.check_invariants(), [], "invariants")
	# the moved positions are real: they save and load
	var mg2 := _field()
	mg2.auto_work = false
	for q: Dictionary in mg2.world.plants_near("test_plot", mg2.pos, 5.0):
		mg2.cut_plant(int(q["i"]))
		break
	mg2.drops[0]["pos"] = mg2.pos + Vector2(2.0, 0.0)
	mg2._rebuild_drop_index()
	_give(mg2, 2)
	mg2.learn("magnet")
	mg2.auto_work = true
	mg2.pickup_cd = 9999
	for i in 20:
		mg2.step()
	var moved_pos: Vector2 = mg2.drops[0]["pos"]
	var rr: Dictionary = Store.decode(Store.encode(mg2))
	k.ok(rr["ok"] and (rr["sim"].drops[0]["pos"] as Vector2).distance_to(moved_pos) < 0.002, "a drifted ear's position round-trips through the save (%s)" % str(rr["error"]))
	# ---- Critical Sale: every 5th sale pays double -- a counter, not luck
	var cs := Sim.new()
	cs.enter_area("farm_1")
	_give(cs, 2)
	cs.learn("critical")
	var pays: Array = []
	for n in 10:
		cs.carried = 2
		cs.picked["farm_1"] = int(cs.picked.get("farm_1", 0)) + 2
		cs.sold += 0
		var before_money: int = cs.money
		cs.pos = cs.sell_point() + Vector2(0.0, 1.2)
		cs.sell()
		pays.append(cs.money - before_money)
		cs.carried = 0
	k.eq(pays, [200, 200, 200, 200, 400, 200, 200, 200, 200, 400], "sales 5 and 10 pay double, the others normal: deterministic")
	var plain_s := Sim.new()
	plain_s.enter_area("farm_1")
	var total_plain: int = 0
	for n in 10:
		plain_s.carried = 2
		var m0: int = plain_s.money
		plain_s.sell()
		total_plain += plain_s.money - m0
		plain_s.carried = 0
	k.eq(total_plain, 2000, "without the talent ten sales pay normally")
	# the counter survives a save: no reroll, no restart of the cycle
	var c2 := Sim.new()
	c2.enter_area("farm_1")
	_give(c2, 2)
	c2.learn("critical")
	var next_plant: int = 0
	for n in 3:
		_stock(c2, 1, next_plant)
		next_plant += 1
		c2.sell()
	var rc: Dictionary = Store.decode(Store.encode(c2))
	k.ok(rc["ok"], "a mid-cycle state saves and loads (%s)" % str(rc["error"]))
	var cl: Sim = rc["sim"]
	k.eq(cl.sale_count, 3, "the sale counter is saved")
	var out: Array = []
	for n in 4:
		_stock(cl, 1, next_plant)
		next_plant += 1
		var m1: int = cl.money
		cl.sell()
		out.append(cl.money - m1)
	k.eq(out, [100, 200, 100, 100], "after the reload the 5th sale overall is still the double one (not the 5th after loading)")
	# ---- talents + equipment + areas coexist; the golden books stay balanced
	var all := Sim.new()
	all.money = 100000000
	all.buy_tool("sickle")
	all.buy_tool("rake")
	all.fixture_clear("farm_1", 0)
	_give(all, 6)
	all.learn("overkill")
	all.learn("magnet")
	all.learn("critical")
	k.eq(all.check_invariants(), [], "equipment, a cleared area's bonus and three talents together: invariants hold")
	var sv: Dictionary = Store.decode(Store.encode(all))
	k.ok(sv["ok"] and sv["sim"].talents.size() == 3 and sv["sim"].golden == all.golden, "and they all survive a save")
	quit(k.finish())
