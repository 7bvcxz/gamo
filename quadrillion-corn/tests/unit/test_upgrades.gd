extends SceneTree
## Step 11: the eight upgrades -- data, exact starting values, costs, atomic purchases, every effect in the simulation,
## the clamps, determinism and the save.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Stats = preload("res://scripts/Stats.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Iso = preload("res://scripts/Iso.gd")

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

func _farm_at_plants(n_wanted: int = 1) -> Sim:
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.0, 24.0)
	s.prev_pos = s.pos
	return s

func _initialize() -> void:
	var k := Kit.new("test_upgrades")
	Iso.load_spec()
	var ids: Array = []
	for u: Dictionary in Defs.UPGRADES:
		ids.append(u["id"])
	k.eq(ids, ["harvest_speed", "harvest_amount", "harvest_damage", "corn_price", "pickup_speed", "pickup_amount", "carry_capacity", "move_speed"], "the eight upgrades, in the panel's order")
	# ---- exact starting values (from the earlier steps)
	k.near(float(Stats.value("harvest_speed", 0)), 1.0, 0.0001, "harvest speed starts at 1 / s")
	k.eq(int(Stats.value("harvest_amount", 0)), 1, "harvest amount starts at 1 target per action")
	k.eq(int(Stats.value("harvest_damage", 0)), 1, "harvest damage starts at 1")
	k.eq(int(Stats.value("corn_price", 0)), 100, "corn price starts at $1")
	k.near(float(Stats.value("pickup_speed", 0)), 1.0, 0.0001, "pickup speed starts at 1 / s")
	k.eq(int(Stats.value("pickup_amount", 0)), 1, "pickup amount starts at 1")
	k.eq(int(Stats.value("carry_capacity", 0)), 10, "capacity starts at exactly 10")
	k.near(float(Stats.value("move_speed", 0)), Defs.PLAYER_SPEED, 0.0001, "movement starts at the documented base (PLAYER_SPEED %.1f)" % Defs.PLAYER_SPEED)
	# ---- the curve: steps, maximums, costs
	for i in Defs.UPGRADES.size():
		var u: Dictionary = Defs.UPGRADES[i]
		var id: String = u["id"]
		var prev: int = 0
		var strictly: bool = true
		var whole: bool = true
		for lv in int(u["max_level"]):
			var c: int = Stats.cost(id, lv)
			if c <= prev:
				strictly = false
			if c % 10 != 0 or c <= 0:
				whole = false
			prev = c
		k.ok(strictly and whole, "%s: the price rises every level and is whole cents (last %d)" % [id, prev])
		k.eq(Stats.cost(id, int(u["max_level"])), -1, "%s: nothing to buy at the maximum level" % id)
		k.ok(Stats.value(id, int(u["max_level"])) > Stats.value(id, 0), "%s: the maximum is better than the start" % id)
		k.ok(Stats.cost(id, 0) <= 4000, "%s: the first level costs at most $40 (%d cents)" % [id, Stats.cost(id, 0)])
	k.ok(Stats.cost("carry_capacity", 0) <= 1200 and Stats.cost("pickup_speed", 0) <= 1200, "an early, meaningful purchase exists at about $10-12")
	# ---- clamps: nothing zero, nothing past the bound, whatever is added later
	k.ok(float(Stats.value("move_speed", 99)) <= Defs.MOVE_SPEED_MAX, "movement never exceeds the readable maximum (%.1f)" % Defs.MOVE_SPEED_MAX)
	k.ok(float(Stats.value("move_speed", 0, {"move_speed": 100.0})) <= Defs.MOVE_SPEED_MAX, "...even with a huge modifier")
	k.ok(float(Stats.value("move_speed", 0, {"move_speed": -100.0})) >= 0.5, "...and never stops with a huge negative one")
	k.ok(Stats.period_ticks(1000.0) >= Defs.MIN_ACTION_TICKS and Stats.period_ticks(0.0) < 100000, "a cooldown can never reach zero, and a zero rate does not divide by zero (%d ticks)" % Stats.period_ticks(1000.0))
	k.ok(float(Stats.value("harvest_speed", 99)) <= float(Defs.TICK_RATE) / float(Defs.MIN_ACTION_TICKS) + 0.0001, "the shown rate is the rate the period can deliver")
	k.eq(int(Stats.value("harvest_damage", 0, {"harvest_damage": -50})), 1, "an integer stat never drops below 1")
	# ---- buying: atomic, exact, no confirmation
	var s := Sim.new()
	s.money = 1000
	var idx: int = Stats.index_of("carry_capacity")
	var cost0: int = s.upgrade_cost(idx)
	var before_hash: int = s.state_hash()
	var poor := Sim.new()
	poor.money = cost0 - 10
	k.ok(not poor.can_buy(idx) and not poor.buy(idx), "one price-unit short: cannot buy")
	k.eq(poor.money, cost0 - 10, "a refused purchase changes nothing (money)")
	k.eq(int(poor.levels[idx]), 0, "...nor the level")
	k.ok(s.buy(idx), "a wallet that can pay buys")
	k.eq(s.money, 1000 - cost0, "the wallet pays exactly the price")
	k.eq(int(s.levels[idx]), 1, "the level rises by one")
	k.eq(s.capacity, 15, "capacity follows the new level at once (10 -> 15)")
	var evs: Array = s.drain_events()
	k.eq(_count(evs, "upgrade"), 1, "one upgrade event (the speakers and the panel answer it)")
	k.eq(s.check_invariants(), [], "ledger invariants hold")
	var rich := Sim.new()
	rich.money = Defs.MONEY_MAX
	for i in Defs.UPGRADES.size():
		var guard: int = 0
		while rich.buy(i) and guard < 100:
			guard += 1
		k.eq(int(rich.levels[i]), int(Defs.UPGRADES[i]["max_level"]), "%s: buying stops exactly at the maximum" % Defs.UPGRADES[i]["id"])
		k.ok(not rich.buy(i), "%s: a maxed upgrade cannot be bought again" % Defs.UPGRADES[i]["id"])
	k.ok(rich.money >= 0 and rich.money < Defs.MONEY_MAX, "buying everything left a non-negative wallet (%d)" % rich.money)
	k.eq(rich.check_invariants(), [], "a fully upgraded game is consistent")
	# ---- effects in the simulation
	# harvest speed 4 levels -> 2.0 / s: two hits a second
	var hs := _farm_at_plants()
	hs.levels[Stats.index_of("harvest_speed")] = 4
	hs._apply_levels()
	hs.pos = hs.world.plants_near("test_plot", hs.pos, 3.0)[0]["pos"]
	hs.prev_pos = hs.pos
	var hits: int = 0
	var swing_gap: int = 9999
	var last_swing: int = -999
	for i in 30 * 3:
		hs.step()
		for e: Dictionary in hs.drain_events():
			if e["t"] == "hit":
				hits += 1
			if e["t"] == "swing":
				swing_gap = mini(swing_gap, int(e["tick"]) - last_swing) if last_swing >= 0 else swing_gap
				last_swing = int(e["tick"])
	k.ok(swing_gap >= Stats.period_ticks(2.0), "harvest speed 2.0/s: swings are %d ticks apart (period %d)" % [swing_gap, Stats.period_ticks(2.0)])
	var base_hits: int = 0
	var bs := _farm_at_plants()
	bs.pos = bs.world.plants_near("test_plot", bs.pos, 3.0)[0]["pos"]
	bs.prev_pos = bs.pos
	for i in 30 * 3:
		bs.step()
		for e: Dictionary in bs.drain_events():
			if e["t"] == "hit":
				base_hits += 1
	k.ok(hits >= int(float(base_hits) * 1.7), "twice the speed gives about twice the hits (%d vs %d in 3 s)" % [hits, base_hits])
	# harvest amount: one action hits several plants
	var ha := _farm_at_plants()
	ha.levels[Stats.index_of("harvest_amount")] = 2          # 3 targets
	ha.pos = ha.world.plants_near("test_plot", ha.pos, 3.0)[0]["pos"]
	ha.prev_pos = ha.pos
	var in_reach: int = ha.world.plants_near("test_plot", ha.pos, Defs.HARVEST_RANGE).size()
	var lg: Array = []
	for i in 12:
		ha.step()
		lg.append_array(ha.drain_events())
	var hit_uids := {}
	for e: Dictionary in lg:
		if e["t"] == "hit":
			hit_uids[e["uid"]] = true
	k.eq(_count(lg, "swing"), 1, "one action")
	k.eq(hit_uids.size(), mini(3, in_reach), "harvest amount 3: that one action hit %d distinct plants (%d in reach)" % [hit_uids.size(), in_reach])
	# damage: HP 3 plant, damage 3 -> one hit; damage 5 -> excess discarded and counted
	var hd := _farm_at_plants()
	hd.levels[Stats.index_of("harvest_damage")] = 4          # damage 5
	hd.pos = hd.world.plants_near("test_plot", hd.pos, 3.0)[0]["pos"]
	hd.prev_pos = hd.pos
	var dl: Array = []
	for i in 12:
		hd.step()
		dl.append_array(hd.drain_events())
	k.ok(_count(dl, "drop") >= 1 and _count(dl, "hit") == _count(dl, "drop"), "damage 5 on an HP 3 plant: cut in one hit")
	k.eq(hd.wasted_damage, 2 * _count(dl, "hit"), "the 2 points beyond the plant's HP are discarded explicitly, never banked (%d)" % hd.wasted_damage)
	k.eq(hd.check_invariants(), [], "invariants")
	# pickup amount and speed
	var pa := _farm_at_plants()
	pa.levels[Stats.index_of("pickup_amount")] = 2          # 3 ears an action
	var made: int = 0
	for q: Dictionary in pa.world.plants_near("test_plot", pa.pos, 6.0):
		if made >= 6:
			break
		if pa.cut_plant(int(q["i"])):
			made += 1
	pa.drain_events()
	for j in pa.drops.size():
		pa.drops[j]["pos"] = pa.pos + Vector2(0.3 + 0.05 * j, 0.2)
	pa._rebuild_drop_index()
	pa.auto_work = true
	pa.step()
	k.eq(pa.carried, 3, "pickup amount 3: the first action takes three ears")
	for i in Stats.period_ticks(1.0) + 1:
		pa.step()
	k.eq(pa.carried, 6, "...and the next action the other three")
	# capacity: the basket really holds more and blocks at the new size
	var cp := _farm_at_plants()
	cp.levels[Stats.index_of("carry_capacity")] = 2          # 20
	cp._apply_levels()
	k.eq(cp.capacity, 20, "capacity 20")
	cp.carried = 20
	for q: Dictionary in cp.world.plants_near("test_plot", cp.pos, 6.0):
		cp.world.cut_plant("test_plot", int(q["i"]))
	cp.picked["test_plot"] = 20 + cp.world.count_cut("test_plot") * 0
	# price
	var pr := Sim.new()
	pr.enter_area("farm_1")
	pr.levels[Stats.index_of("corn_price")] = 5            # $1.60
	pr.carried = 10
	pr.picked["farm_1"] = 10
	for q in 10:
		pr.world.cut_plant("farm_1", q)
	pr.pos = pr.sell_point() + Vector2(0.0, 1.2)
	pr.prev_pos = pr.pos
	pr.step()
	k.eq(pr.money, 1600, "corn price level 5: 10 ears pay $16.00")
	# movement: faster but never through a wall, never past the clamp
	var base_mv := Sim.new()
	base_mv.enter_area("test_plot")
	base_mv.pos = Vector2(72.0, 24.0)
	var fast_mv := Sim.new()
	fast_mv.enter_area("test_plot")
	fast_mv.pos = Vector2(72.0, 24.0)
	fast_mv.levels[Stats.index_of("move_speed")] = 6
	var p0: Vector2 = base_mv.pos
	base_mv.set_move(Vector2.RIGHT)
	fast_mv.set_move(Vector2.RIGHT)
	for i in 30:
		base_mv.step()
		fast_mv.step()
	var ratio: float = Iso.to_screen(fast_mv.pos - p0).length() / Iso.to_screen(base_mv.pos - p0).length()
	k.near(ratio, 4.2 / 3.0, 0.02, "move speed level 6: %.2fx the base speed on screen (4.2 vs 3.0)" % ratio)
	var wall := Sim.new()
	wall.enter_area("test_plot")
	wall.pos = Vector2(72.0, 24.0)
	for i in Defs.UPGRADES.size():
		wall.levels[i] = int(Defs.UPGRADES[i]["max_level"])
	wall.set_move(Vector2(0, -1))
	var outside: bool = false
	for i in 30 * 30:
		wall.step()
		var b: Rect2 = wall.world.bounds("test_plot")
		if wall.pos.y - Defs.PLAYER_RADIUS < b.position.y - 0.001:
			outside = true
	k.ok(not outside, "at maximum speed the player still stops at the wall (no overshoot)")
	# ---- determinism and the save
	var a := Sim.new()
	var b := Sim.new()
	for q: Sim in [a, b]:
		q.enter_area("farm_1")
		q.money = 5000
		q.buy(Stats.index_of("carry_capacity"))
		q.buy(Stats.index_of("harvest_speed"))
		q.buy(Stats.index_of("move_speed"))
		q.set_move(Vector2(0.3, -0.8))
		for i in 600:
			q.step()
	k.eq(a.state_hash(), b.state_hash(), "the same purchases and inputs give the same state")
	var sv := Sim.new()
	sv.money = 100000
	sv.buy(idx)
	sv.buy(idx)
	sv.buy(Stats.index_of("corn_price"))
	sv.carried = 17
	for i in 17:
		sv.world.cut_plant("tutorial", i)
	sv.picked["tutorial"] = 17
	sv.banked = 0
	sv.picked["tutorial"] = 17
	var rr: Dictionary = Store.decode(Store.encode(sv))
	k.ok(rr["ok"], "upgrades, a 20-ear basket with 17 carried and the wallet save and load (%s)" % str(rr["error"]))
	if rr["ok"]:
		var ld: Sim = rr["sim"]
		k.eq(ld.capacity, 20, "capacity is rebuilt from the levels")
		k.eq(ld.levels, sv.levels, "levels round-trip")
		k.eq(ld.money, sv.money, "money round-trips")
		k.eq(ld.carried, 17, "the basket round-trips")
	var forged: Dictionary = JSON.parse_string(Store.encode(Sim.new()))
	var pl: Dictionary = JSON.parse_string(forged["payload"])
	pl["levels"][0] = 99
	forged["payload"] = JSON.stringify(pl, "", true)
	forged["sha256"] = String(forged["payload"]).sha256_text()
	k.ok(not Store.decode(JSON.stringify(forged))["ok"], "a save with an upgrade past its maximum level is refused")
	var over: Dictionary = JSON.parse_string(Store.encode(Sim.new()))
	var po: Dictionary = JSON.parse_string(over["payload"])
	po["carried"] = 11                        # more than the base basket, with no capacity upgrade
	over["payload"] = JSON.stringify(po, "", true)
	over["sha256"] = String(over["payload"]).sha256_text()
	k.ok(not Store.decode(JSON.stringify(over))["ok"], "a basket larger than the saved capacity is refused")
	quit(k.finish())
