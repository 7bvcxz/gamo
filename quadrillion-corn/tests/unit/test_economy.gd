extends SceneTree
## Step 10: the first farm, the sell point and the manual economy -- one authoritative sale, $1 a unit, proximity and
## stationary, nothing but normal corn, no duplicate sale, a full basket resumes pickup after a sale, and everything
## survives a save.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Iso = preload("res://scripts/Iso.gd")

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

func _farm() -> Sim:
	var s := Sim.new()
	s.enter_area("farm_1")
	return s

func _initialize() -> void:
	var k := Kit.new("test_economy")
	Iso.load_spec()
	var inf: Dictionary = Defs.AREAS["farm_1"]
	var sp: Dictionary = inf["sell"]
	var spos: Vector2 = sp["pos"]
	k.eq(Defs.CORN_UNIT_CENTS, 100, "normal corn sells for $1 a unit")
	k.ok(not Defs.AREAS["tutorial"].has("sell"), "the tutorial has no sell point (and no house)")
	k.ok(not Defs.AREAS["test_plot"].has("sell"), "the benchmark plot has none either")
	# ---- the farm is laid out so the first sale is close and everything is reachable
	var f := _farm()
	var b: Rect2 = f.world.bounds("farm_1")
	k.ok(b.has_point(spos) and f.pos.distance_to(spos) < 12.0, "the sell point is inside the farm and close to where the player arrives (%.1f units)" % f.pos.distance_to(spos))
	k.ok(f.world.is_free("farm_1", f.pos, Defs.PLAYER_RADIUS), "the arrival spot is free")
	k.ok(f.world.is_free("farm_1", spos + Vector2(0.0, 1.6), Defs.PLAYER_RADIUS), "the sell point can be stood next to")
	# no plant is under a prop or the yard (every plant of the farm can be reached)
	var info: Dictionary = f.world.info("farm_1")
	var blocked: int = 0
	var step: int = 17
	for i in range(0, int(info["count"]), step):
		var p: Vector2 = preload("res://scripts/AreaGen.gd").plant_pos(info, i)
		var stand := Vector2(clampf(p.x, b.position.x + Defs.PLAYER_RADIUS, b.end.x - Defs.PLAYER_RADIUS), clampf(p.y, b.position.y + Defs.PLAYER_RADIUS, b.end.y - Defs.PLAYER_RADIUS))
		if not f.world.is_free("farm_1", stand, Defs.PLAYER_RADIUS):
			blocked += 1
	k.eq(blocked, 0, "sampled plants of the farm all have a free place to stand within reach (props do not cover plants)")
	# the seller reaches a player standing against ANY side or corner of the crate (the crate is solid: the nearest the
	# player's centre can get is the crate's footprint grown by the player's radius). A headless 30-minute run found
	# corner positions 2.4 from the crate's middle that a range of 2.1 did not cover: the bot stood there forever.
	var crate: Dictionary = {}
	for pr: Dictionary in Defs.PROPS:
		if pr.get("area", "") == "farm_1" and pr["sprite"] == "prop/crate":
			crate = pr
	var half: Vector2 = (crate["foot"] as Vector2) * 0.5 + Vector2(Defs.PLAYER_RADIUS, Defs.PLAYER_RADIUS)
	var worst_reach: float = 0.0
	for q in 64:
		var ang: float = float(q) / 64.0 * TAU
		var dir := Vector2(cos(ang), sin(ang))
		var scl: float = 1.0 / maxf(absf(dir.x) / half.x, absf(dir.y) / half.y)
		var stand: Vector2 = (crate["pos"] as Vector2) + dir * scl + dir * 0.02
		if f.world.is_free("farm_1", stand, Defs.PLAYER_RADIUS):
			worst_reach = maxf(worst_reach, stand.distance_to(spos))
	k.ok(worst_reach <= float(sp["range"]), "every standing place against the crate (corners too) is within the sell range (farthest %.2f <= %.2f)" % [worst_reach, float(sp["range"])])
	# ---- the sale: only at the sell point, only normal corn, $1 each, atomic
	var s := _farm()
	s.carried = 10
	s.picked["farm_1"] = 10
	for i in 10:
		s.world.cut_plant("farm_1", i)
	s.world.cut_count["farm_1"] = 10
	k.eq(s.check_invariants(), [], "a hand-made basket of 10 balances the ledger")
	s.pos = s.pos            # far from the sell point
	for i in 90:
		s.step()
	k.eq(s.carried, 10, "far from the sell point nothing is sold")
	k.eq(s.money, 0, "and nothing is paid")
	s.pos = spos + Vector2(0.0, 1.2)
	s.prev_pos = s.pos
	var evs: Array = []
	s.step()
	evs.append_array(s.drain_events())
	k.eq(s.carried, 0, "within reach the whole basket is sold at once, standing still")
	k.eq(s.money, 1000, "10 corn = $10.00 (1,000 cents)")
	k.eq(s.sold, 10, "sold counter 10")
	k.eq(_count(evs, "sale"), 1, "exactly one sale event")
	var sale: Dictionary = {}
	for e: Dictionary in evs:
		if e["t"] == "sale":
			sale = e
	k.eq(int(sale.get("n", 0)), 10, "the event says how many ears (for the flights: presentation only)")
	k.eq(int(sale.get("cents", 0)), 1000, "and how much")
	k.eq(s.check_invariants(), [], "ledger conserved after the sale")
	# standing there again with an empty basket sells nothing and pays nothing
	for i in 60:
		s.step()
	k.eq(s.money, 1000, "an empty basket sells nothing")
	k.eq(_count(s.drain_events(), "sale"), 0, "no empty sales")
	# ---- simultaneous overlap: two things that could sell in one tick sell once
	var o := _farm()
	o.carried = 7
	o.picked["farm_1"] = 7
	for i in 7:
		o.world.cut_plant("farm_1", i)
	o.pos = spos + Vector2(0.5, 0.8)
	o.prev_pos = o.pos
	o.drain_events()
	var r1: int = o.sell(Defs.CORN_UNIT_CENTS)       # a direct call on the same tick as the scheduler...
	o.step()                                          # ...finds an empty basket
	k.eq(r1, 700, "the first sale pays $7")
	k.eq(o.money, 700, "and the scheduler adds nothing on top (no double pay)")
	k.eq(o.sold, 7, "sold exactly 7")
	# ---- a full basket: pickup blocks, a sale unblocks it, and the ears on the ground are then collected
	var fb := _farm()
	var ears: Array = []
	var made: int = 0
	var at := Vector2(232.0, 30.0)
	for q: Dictionary in fb.world.plants_near("farm_1", at, 6.0):
		if made >= 14:
			break
		if fb.cut_plant(int(q["i"])):
			made += 1
	fb.drain_events()
	for i in fb.drops.size():
		fb.drops[i]["pos"] = spos + Vector2(0.4 + 0.05 * i, 1.3)
	fb._rebuild_drop_index()
	fb.pos = spos + Vector2(0.0, 1.0)
	fb.prev_pos = fb.pos
	var log: Array = []
	for i in 30 * 40:
		fb.step()
		log.append_array(fb.drain_events())
	k.eq(fb.sold, 14, "standing at the sell point the player picks up and sells all 14, none lost (%d sold)" % fb.sold)
	k.eq(fb.money, 1400, "$14.00")
	k.eq(fb.drops.size(), 0, "the ground is clear")
	k.ok(_count(log, "sale") >= 2, "the basket of 10 was sold and the rest followed (%d sales)" % _count(log, "sale"))
	k.eq(fb.check_invariants(), [], "ledger conserved through the whole pickup-and-sell run")
	var max_carried: int = 0
	# ---- the tutorial bank is never sold, wherever the player stands
	var tb := Sim.new()
	tb.banked = 5
	tb.pos = spos
	k.eq(tb.sell(), 0, "an empty basket in the tutorial sells nothing even if the sell call is made")
	k.eq(tb.money, 0, "banked corn never becomes money")
	# ---- the wallet cap refuses instead of wrapping
	var cap := _farm()
	cap.carried = 10
	cap.money = Defs.MONEY_MAX - 500
	k.eq(cap.sell(), -1, "a sale the wallet cannot hold is refused")
	k.eq(cap.carried, 10, "...and the basket is untouched")
	# ---- save and reload: money, sold, the basket; the sale is not repeated
	var sv: Sim = s
	var rr: Dictionary = Store.decode(Store.encode(sv))
	k.ok(rr["ok"], "the post-sale state saves and loads (%s)" % str(rr["error"]))
	var ld: Sim = rr["sim"]
	k.eq(ld.money, 1000, "money round-trips")
	k.eq(ld.sold, 10, "sold round-trips")
	ld.pos = spos + Vector2(0.0, 1.2)
	ld.prev_pos = ld.pos
	for i in 120:
		ld.step()
	k.eq(ld.money, 1000, "a reload standing at the sell point does not pay again")
	# ---- sale events are facts the presentation may answer, and they carry a position at the sell point
	k.ok((sale.get("pos", Vector2.ZERO) as Vector2).distance_to(spos) < 3.0, "the sale event is located at the sell point")
	# ---- the hint: a full basket far from the sell point eventually points to it, after the 20 s rule
	var h := _farm()
	h.carried = 10
	h.picked["farm_1"] = 10
	for i in 10:
		h.world.cut_plant("farm_1", i)
	var ear_plant: Dictionary = h.world.plants_near("farm_1", Vector2(232.0, 20.0), 3.0)[0]
	h.cut_plant(int(ear_plant["i"]))
	h.drain_events()
	h.pos = (ear_plant["pos"] as Vector2) + Vector2(0.3, 0.3)
	h.prev_pos = h.pos
	for i in 40:
		h.step()
	k.ok(h.basket_blocked, "a full basket with an ear in reach is blocked")
	k.ok(h.hint().is_empty(), "no hint straight away")
	for i in Defs.HINT_AFTER_TICKS + 5:
		h.step()
	var hint: Dictionary = h.hint()
	k.ok(not hint.is_empty() and hint["kind"] == "sell", "after 20 s of a blocked basket the hint points to the sell point (%s)" % str(hint.get("kind", "")))
	quit(k.finish())
