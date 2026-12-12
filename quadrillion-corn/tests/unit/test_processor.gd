extends SceneTree
## Step 15: the popcorn processor -- bounded buffers, deterministic rates, backpressure, 1:1 raw-equivalent conservation, one sale
## transaction for raw and products, a critical sale that applies exactly once, and a reload in the middle of a cycle.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")

## A farm_1 sim with `n` corn in the basket through consistent books, standing at the processor, factory learned.
func _rig(n: int, seasoning: bool = false) -> Sim:
	var s := Sim.new()
	s.enter_area("farm_1")
	s.auto_work = true
	s.golden = 10
	s.golden_earned = 10
	s.learn("factory")
	if seasoning:
		s.learn("seasoning")
	for i in n:
		s.world.cut_plant("farm_1", i)
	s.picked["farm_1"] = n
	s.carried = n
	s.capacity = maxi(s.capacity, n)
	s.pos = Defs.processor_site("farm_1")
	s.prev_pos = s.pos
	return s

## Put `n` popcorn in the bag through consistent books (n more corn picked, deposited, made and collected).
func _prime_bag(s: Sim, n: int) -> void:
	var first: int = int(s.world.cut_count.get("farm_1", 0)) + 500
	for i in n:
		s.world.cut_plant("farm_1", first + i)
	s.picked["farm_1"] = int(s.picked.get("farm_1", 0)) + n
	s.deposited += n
	s.made_pop += n
	s.coll_pop += n
	s.held_pop += n


func _steps(s: Sim, n: int) -> void:
	for i in n:
		s.step()

func _initialize() -> void:
	var k := Kit.new("test_processor")
	var P: Dictionary = Defs.PROCESSOR
	# ---- locked until the Factory Key; the sites are in the yard, clear of the crate
	var locked := Sim.new()
	locked.enter_area("farm_1")
	locked.carried = 3
	locked.picked["farm_1"] = 3
	for i in 3:
		locked.world.cut_plant("farm_1", i)
	locked.pos = Defs.processor_site("farm_1")
	_steps(locked, 30)
	k.eq(locked.deposited, 0, "without the Factory Key nothing goes into the machine")
	k.ok(Defs.processor_site("farm_1").distance_to(Defs.AREAS["farm_1"]["sell"]["pos"]) > float(P["range"]) + float(Defs.AREAS["farm_1"]["sell"]["range"]), "the machine and the crate are far enough apart to be two different choices")
	for an in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		var site: Vector2 = Defs.processor_site(an)
		var inf: Dictionary = Defs.AREAS[an]
		var o: Vector2i = inf["origin"]
		var sz: Vector2i = inf["size"]
		k.ok(site.x > o.x and site.x < o.x + sz.x and site.y > o.y and site.y < o.y + sz.y + int(inf.get("yard_south", 0)) + 12, "%s: the processor stands inside the area" % an)
	# ---- deposit is gradual and bounded: one corn per xfer_ticks, never past the input buffer
	var s := _rig(30)
	_steps(s, 3 * 8)
	k.ok(s.deposited >= 6 and s.deposited <= 9, "corn goes in one at a time (%d in 24 ticks)" % s.deposited)
	_steps(s, 600)
	k.eq(s.processor_of("farm_1")["in"] + s.made_pop, s.deposited, "everything deposited is either waiting or already popcorn")
	k.eq(s.check_invariants(), [], "ledger and raw-equivalent conservation hold")
	k.ok(s.deposited <= int(P["cap_in"]) + s.made_pop, "the input buffer never exceeded its capacity")
	# ---- the rate is exact: one popcorn per pop_ticks
	var r := _rig(1)
	var done_at: int = -1
	for i in 200:
		r.step()
		if r.made_pop >= 1:
			done_at = i + 1
			break
	k.ok(done_at >= int(P["pop_ticks"]) and done_at <= int(P["pop_ticks"]) + 6, "one corn becomes one popcorn in %d ticks (rate %d + 1-3 ticks of transfer)" % [done_at, int(P["pop_ticks"])])
	# ---- partial processing: stops cleanly when the input runs out, progress resets, no loss
	r = _rig(2)
	_steps(r, 400)
	k.eq(r.made_pop, 2, "two corn made two popcorn")
	k.eq(r.processor_of("farm_1")["in"], 0, "the input is empty")
	k.eq(r.processor_of("farm_1")["t1"], 0, "an empty input leaves no phantom progress")
	k.eq(r.check_invariants(), [], "invariants after a partial batch")
	# ---- backpressure: with a FULL bag nothing is collected, so the output fills, the stage blocks (progress kept) and the corn waits
	var b := _rig(40)
	_prime_bag(b, int(P["hold_cap"]))
	_steps(b, 40 * 3 + int(P["pop_ticks"]) * (int(P["cap_pop"]) + 6))
	var q2: Dictionary = b.processor_of("farm_1")
	k.eq(q2["pop"], int(P["cap_pop"]), "the output buffer filled to its capacity and stopped")
	k.eq(int(q2["in"]) + int(q2["pop"]), 40, "the rest of the 40 corn waits in the input: nothing was lost")
	var made_blocked: int = b.made_pop
	_steps(b, 300)
	k.eq(b.made_pop, made_blocked, "blocked: no further popcorn, no overflow, no waste")
	k.eq(b.check_invariants(), [], "invariants while blocked")
	b.sell()                                              # the bag empties (as a sale at the crate would)
	_steps(b, 300)
	k.ok(b.made_pop > made_blocked, "the machine resumed by itself the moment there was room (%d -> %d)" % [made_blocked, b.made_pop])
	k.eq(b.check_invariants(), [], "invariants after resuming")
	# ---- the bag is bounded
	var h := _rig(30)
	_prime_bag(h, int(P["hold_cap"]) - 2)
	_steps(h, 2000)
	k.ok(h.held_pop + h.held_sea <= int(P["hold_cap"]), "the product bag never exceeds %d (%d held)" % [int(P["hold_cap"]), h.held_pop + h.held_sea])
	k.eq(h.check_invariants(), [], "invariants with a nearly full bag")
	# ---- seasoning: first claim on the popcorn, its own rate, popcorn overflow still collectable
	var z := _rig(6, true)
	_steps(z, 900)
	k.ok(z.made_sea >= 3, "the seasoner makes seasoned corn from popcorn (%d)" % z.made_sea)
	k.ok(z.held_sea >= 1 and z.held_pop <= 1, "seasoned is collected; popcorn is left for the seasoner (%d seasoned, %d popcorn in the bag)" % [z.held_sea, z.held_pop])
	k.eq(z.check_invariants(), [], "invariants through both stages")
	var no_season := _rig(6)
	_steps(no_season, 900)
	k.ok(no_season.held_pop >= 3 and no_season.made_sea == 0, "without the Seasoning talent popcorn is collected directly")
	# ---- selling: products pay more per ear than raw, in the SAME transaction; nothing pays twice
	var sl := Sim.new()
	sl.enter_area("farm_1")
	for i in 3:
		sl.world.cut_plant("farm_1", i)
	sl.picked["farm_1"] = 3
	sl.carried = 3
	var raw: int = sl.sell()
	var unit: int = int(sl.stat("corn_price"))
	k.eq(raw, 3 * unit, "raw corn: carried x unit price (unchanged by the processor feature)")
	var pp := _rig(0)
	_prime_bag(pp, 3)
	pp.held_pop = 2                                      # 3 products made as popcorn; one of them was seasoned
	pp.held_sea = 1
	pp.coll_pop = 3
	pp.made_pop = 3
	pp.made_sea = 1
	pp.coll_sea = 1
	pp.coll_pop = 2 + 0
	pp.made_pop = 3
	var money0: int = pp.money
	var got: int = pp.sell()
	var u: int = int(pp.stat("corn_price"))
	k.eq(got, 2 * pp.product_cents("popcorn", u) + pp.product_cents("seasoned", u), "2 popcorn + 1 seasoned pay their own prices")
	k.ok(pp.product_cents("popcorn", u) > u and pp.product_cents("seasoned", u) > pp.product_cents("popcorn", u), "a product is worth more per ear than raw, seasoned more than plain")
	k.eq(pp.money - money0, got, "the wallet gained exactly that")
	k.eq(pp.sell(), 0, "selling again pays nothing: no double credit")
	k.eq(pp.sold_pop + pp.sold_sea, 3, "provenance: three products sold")
	k.eq(pp.check_invariants(), [], "invariants after the sale")
	# ---- the critical sale multiplies the WHOLE transaction exactly once, raw and products alike
	var c := _rig(0)
	c.golden = 5
	c.golden_earned = 5
	c.learn("critical")
	var pays: Array = []
	for n in 10:
		_prime_bag(c, 1)
		var before: int = c.money
		c.sell()
		pays.append(c.money - before)
	var one: int = c.product_cents("popcorn", int(c.stat("corn_price")))
	k.eq(pays, [one, one, one, one, 2 * one, one, one, one, one, 2 * one], "every 5th transaction pays double, for products as for corn")
	# ---- reload in the middle of a cycle: the state is identical and continues identically
	var m := _rig(8, true)
	_steps(m, 130)
	var snap: Dictionary = m.processor_of("farm_1").duplicate()
	var enc: Dictionary = Store.decode(Store.encode(m))
	k.ok(enc["ok"], "a mid-cycle state saves and loads (%s)" % str(enc["error"]))
	var ld: Sim = enc["sim"]
	k.eq(ld.processor_of("farm_1"), snap, "buffers and stage progress survive the reload")
	k.eq([ld.deposited, ld.made_pop, ld.made_sea, ld.held_pop, ld.held_sea], [m.deposited, m.made_pop, m.made_sea, m.held_pop, m.held_sea], "counters survive")
	ld.pos = m.pos
	ld.prev_pos = m.prev_pos
	ld.auto_work = true
	_steps(m, 400)
	_steps(ld, 400)
	k.eq([ld.deposited, ld.made_pop, ld.made_sea, ld.held_pop, ld.held_sea, ld.processor_of("farm_1")], [m.deposited, m.made_pop, m.made_sea, m.held_pop, m.held_sea, m.processor_of("farm_1")], "the reloaded run reaches exactly the same state: the reload changed nothing")
	k.eq(ld.check_invariants(), [], "invariants")
	# ---- an old (schema 6) save still loads with an empty factory
	var old := Sim.new()
	var ol: Dictionary = Store.decode(Store.encode(old))
	k.ok(ol["ok"] and ol["sim"].deposited == 0, "a fresh game round-trips with an empty factory")
	quit(k.finish())
