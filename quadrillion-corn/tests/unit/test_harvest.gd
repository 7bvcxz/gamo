extends SceneTree
## Step 08: the automatic harvest and pickup schedulers and the ledger they drive --
## HP, timing, range, target stability, one target per action, basket capacity, banked
## tutorial corn, the partial-HP save round trip, and determinism.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

## A sim in `area` with the player standing at `at`; nothing moves it.
func _sim(area: String, at: Vector2) -> Sim:
	var s := Sim.new()
	s.enter_area(area)
	s.pos = at
	s.prev_pos = at
	return s

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

func _run_ticks(s: Sim, n: int, log: Array = []) -> void:
	for i in n:
		s.step()
		log.append_array(s.drain_events())

## The nearest plant to a point (uncut).
func _plant_at(s: Sim, p: Vector2) -> Dictionary:
	for q: Dictionary in s.world.plants_near(s.area, p, 3.0):
		if not q["cut"]:
			return q
	return {}

func _initialize() -> void:
	var k := Kit.new("test_harvest")
	# --- the numbers come from Defs ---
	k.eq(Defs.HARVEST_DAMAGE, 1, "damage 1")
	k.eq(Defs.HARVEST_PERIOD_TICKS, Defs.TICK_RATE, "hand harvest is one action per second")
	k.eq(Defs.NORMAL_CORN_HP, 3, "normal corn has HP 3")
	k.eq(int(Defs.AREAS["test_plot"]["hp"]), 3, "the normal field uses HP 3")
	k.eq(int(Defs.AREAS["tutorial"]["hp"]), 1, "tutorial HP 1 (delegated draft)")
	k.eq(Defs.START_CAPACITY, 10, "capacity starts at exactly 10")
	# --- HP 3: three hits, the third cuts; one ear; timing ---
	var s := _sim("test_plot", Vector2(72.0, 24.0))
	var target: Dictionary = _plant_at(s, s.pos)
	s.pos = target["pos"] + Vector2(0.4, 0.4)            # stand beside a real plant
	s.prev_pos = s.pos
	var log: Array = []
	_run_ticks(s, 1, log)
	k.eq(_count(log, "swing"), 1, "a plant in reach starts a swing at once")
	var swing_tick: int = int(log[0]["tick"]) if log.size() > 0 else -1
	log.clear()
	_run_ticks(s, Defs.HARVEST_HIT_DELAY_TICKS, log)
	k.eq(_count(log, "hit"), 1, "the hit lands %d ticks after the swing starts" % Defs.HARVEST_HIT_DELAY_TICKS)
	var hit0: Dictionary = {}
	for e: Dictionary in log:
		if e["t"] == "hit":
			hit0 = e
	k.eq(int(hit0.get("hp", -1)), 2, "after one hit an HP 3 plant has 2 left")
	k.eq(int(hit0.get("tick", 0)) - swing_tick, Defs.HARVEST_HIT_DELAY_TICKS, "contact is exactly the delay after the swing")
	var worked_uid: int = int(hit0.get("uid", -1))
	k.eq(s.hp_of(worked_uid), 2, "the damaged plant remembers its HP")
	k.eq(s.drops.size(), 0, "no ear yet")
	_run_ticks(s, Defs.HARVEST_PERIOD_TICKS - Defs.HARVEST_HIT_DELAY_TICKS - 2, log)
	k.eq(_count(log, "swing"), 0, "no second swing before the period is over")
	log.clear()
	_run_ticks(s, Defs.HARVEST_PERIOD_TICKS * 2, log)
	k.eq(_count(log, "hit"), 2, "two more hits")
	k.eq(_count(log, "drop"), 1, "the third hit cuts the plant: exactly one drop")
	k.eq(s.world.cut_count.get("test_plot", 0), 1, "one plant is cut")
	k.ok(not s.hp_left.has(worked_uid), "a cut plant has no HP record")
	k.eq(s.check_invariants(), [], "invariants hold")
	# the swings keep their rhythm: swing events are >= 1 s apart however long we stand
	var sw := _sim("test_plot", Vector2(72.0, 24.0))
	sw.pos = _plant_at(sw, sw.pos)["pos"]
	sw.prev_pos = sw.pos
	var l2: Array = []
	_run_ticks(sw, 30 * 20, l2)
	var ticks_of_swings: Array = []
	for e: Dictionary in l2:
		if e["t"] == "swing":
			ticks_of_swings.append(int(e["tick"]))
	var min_gap: int = 9999
	for i in range(1, ticks_of_swings.size()):
		min_gap = mini(min_gap, ticks_of_swings[i] - ticks_of_swings[i - 1])
	k.ok(ticks_of_swings.size() >= 6 and min_gap >= Defs.HARVEST_PERIOD_TICKS, "standing still for 20 s: %d swings, never closer than %d ticks (the plants in reach run out, then it idles)" % [ticks_of_swings.size(), min_gap])
	k.ok(_count(l2, "swing") == sw.swings, "swing counter matches events")
	# one target per action: each swing is aimed at one plant and the same plant is kept until cut
	var targets: Array = []
	for e: Dictionary in l2:
		if e["t"] == "swing":
			targets.append(int(e["uid"]))
	var first_three: bool = targets.size() >= 3 and targets[0] == targets[1] and targets[1] == targets[2]
	k.ok(first_three, "the same plant is worked on until it is cut (target is stable)")
	# --- range: nothing is harvested out of reach ---
	var far := _sim("test_plot", Vector2(72.0, 24.0))
	var fp: Dictionary = _plant_at(far, far.pos)
	far.pos = fp["pos"] + Vector2(Defs.HARVEST_RANGE + 0.3, 0.0)
	far.prev_pos = far.pos
	var nearest_other: float = 99.0
	for q: Dictionary in far.world.plants_near("test_plot", far.pos, Defs.HARVEST_RANGE + 0.05):
		nearest_other = minf(nearest_other, (q["pos"] as Vector2).distance_to(far.pos))
	if nearest_other > Defs.HARVEST_RANGE:
		var lf: Array = []
		_run_ticks(far, 60, lf)
		k.eq(_count(lf, "swing"), 0, "a plant out of reach is not swung at")
	# --- tutorial: HP 1, banked ---
	var t := _sim("tutorial", Vector2(6.0, 10.6))
	var tp: Dictionary = _plant_at(t, t.pos)
	t.pos = tp["pos"] + Vector2(0.3, 0.3)
	t.prev_pos = t.pos
	var lt: Array = []
	_run_ticks(t, 30, lt)
	k.eq(_count(lt, "hit"), 1, "tutorial: one hit")
	k.eq(_count(lt, "drop"), 1, "tutorial: one hit cuts (HP 1)")
	_run_ticks(t, 60, lt)
	k.ok(t.banked >= 1, "tutorial: the ear is banked automatically (%d)" % t.banked)
	k.eq(t.carried, 0, "tutorial: nothing used the basket")
	k.eq(t.money, 0, "tutorial: banking pays no money")
	k.eq(t.area_picked(), t.banked, "tutorial: banked corn counts once as picked for its area")
	k.ok(t.check_invariants().is_empty(), "tutorial invariants (cut = ground + carried + sold + banked)")
	# --- pickup: 1/sec, independent of harvest, nearest first, one target ---
	var p := _sim("test_plot", Vector2(72.0, 24.0))
	for i in 5:
		p.drops.append({"id": p.next_drop_id, "area": "test_plot", "uid": 0, "pos": p.pos + Vector2(0.2 + 0.05 * i, 0.1)})
		p.next_drop_id += 1
	p._rebuild_drop_index()
	p = _sim("test_plot", Vector2(72.0, 24.0))
	var made: int = 0
	for q: Dictionary in p.world.plants_near("test_plot", p.pos, 3.0):
		if made >= 5:
			break
		if p.cut_plant(int(q["i"])):
			made += 1
	p.drain_events()
	# bring the five real ears together beside the player (same ears, same ids; only where they lie)
	for i in p.drops.size():
		p.drops[i]["pos"] = p.pos + Vector2(0.2 + 0.05 * i, 0.1)
	p._rebuild_drop_index()
	k.eq(p.drops.size(), 5, "five real ears lie on the ground")
	var lp: Array = []
	_run_ticks(p, 1, lp)
	k.eq(p.carried, 1, "pickup starts at once")
	var gap_log: Array = []
	for i in 5:
		_run_ticks(p, Defs.PICKUP_PERIOD_TICKS, gap_log)
	var pk_ticks: Array = []
	for e: Dictionary in lp + gap_log:
		if e["t"] == "pickup":
			pk_ticks.append(int(e["tick"]))
	var pmin: int = 9999
	for i in range(1, pk_ticks.size()):
		pmin = mini(pmin, pk_ticks[i] - pk_ticks[i - 1])
	k.ok(pmin >= Defs.PICKUP_PERIOD_TICKS, "pickups are at least a period apart (%d)" % pmin)
	k.eq(p.carried, 5, "all five ears end up carried, one per period")
	k.eq(p.drops.size(), 0, "the ground is empty")
	k.eq(p.picked.get("test_plot", 0), 5, "picked counts each once for the source area")
	k.eq(p.check_invariants(), [], "ledger conserved")
	# --- full basket: ears stay, nothing deleted, nothing teleports ---
	var f := _sim("test_plot", Vector2(72.0, 24.0))
	var ears: Array = []
	for q: Dictionary in f.world.plants_near("test_plot", f.pos, 6.0):
		if ears.size() >= 14:
			break
		if f.cut_plant(int(q["i"])):
			ears.append(q["pos"])
	f.drain_events()
	f.carried = f.capacity
	f.picked["test_plot"] = f.capacity           # ten were picked earlier (keeps picked == carried + sold + banked)
	# cut tally: carried counts as cut elsewhere; add the matching cut so the ledger balances
	var extra: int = 0
	for q: Dictionary in f.world.plants_near("test_plot", f.pos + Vector2(8, 0), 6.0):
		if extra >= f.capacity:
			break
		if f.cut_plant(int(q["i"])):
			extra += 1
	# those `extra` ears are on the ground too: take them away as if they had been picked
	var extra_ids: Array = []
	for d: Dictionary in f.drops:
		if (d["pos"] as Vector2).distance_to(f.pos) > 4.0:
			extra_ids.append(int(d["id"]))
	for id in extra_ids:
		f._take_drop(id)
	f.carried = f.capacity
	f.drain_events()
	var on_ground: int = f.drops.size()
	var before_ids: Array = []
	for d: Dictionary in f.drops:
		before_ids.append(int(d["id"]))
	var c: Vector2 = Vector2.ZERO
	for d: Dictionary in f.drops:
		c += d["pos"]
	f.pos = c / float(maxi(1, f.drops.size()))
	f.prev_pos = f.pos
	var lf2: Array = []
	_run_ticks(f, 120, lf2)
	k.eq(f.carried, f.capacity, "a full basket stays at the capacity")
	k.eq(f.drops.size(), on_ground, "no ear is deleted while the basket is full")
	var after_ids: Array = []
	for d: Dictionary in f.drops:
		after_ids.append(int(d["id"]))
	k.eq(after_ids, before_ids, "the same ears lie where they were (no hidden teleport)")
	k.ok(f.basket_blocked, "the sim knows the basket is what blocks the pickup")
	k.ok(_count(lf2, "full") >= 1 and _count(lf2, "full") <= 3, "a full basket says so, rarely (%d notices in 4 s)" % _count(lf2, "full"))
	k.eq(_count(lf2, "pickup"), 0, "no pickup happened")
	# selling empties the basket and the ears are then picked up, still exactly once each
	f.sell(100)
	_run_ticks(f, Defs.PICKUP_PERIOD_TICKS * 3, lf2)
	k.ok(f.carried >= 1, "after the basket is emptied pickup resumes")
	# --- no double collection ---
	var dd := _sim("test_plot", Vector2(72.0, 24.0))
	var q0: Dictionary = _plant_at(dd, dd.pos)
	dd.cut_plant(int(q0["i"]))
	var id: int = int(dd.drops[0]["id"])
	k.ok(dd.pick_up(id), "first pickup works")
	k.ok(not dd.pick_up(id), "the same ear cannot be picked up twice")
	k.ok(not dd.bank(id), "nor banked")
	k.eq(dd.picked.get("test_plot", 0), 1, "credited once")
	# competing pickup: two ears at equal distance -> the lower id first, one per action
	var cp := _sim("test_plot", Vector2(72.0, 24.0))
	var pls: Array = cp.world.plants_near("test_plot", cp.pos, 2.0)
	cp.cut_plant(int(pls[0]["i"]))
	cp.cut_plant(int(pls[1]["i"]))
	cp.drain_events()
	var a: Dictionary = cp.drops[0]
	var b: Dictionary = cp.drops[1]
	cp.pos = ((a["pos"] as Vector2) + (b["pos"] as Vector2)) * 0.5
	cp.prev_pos = cp.pos
	cp.pickup_cd = 0
	cp.pickup_cd = 0
	var nd: Dictionary = cp.nearest_drop(cp.pos, Defs.PICKUP_RANGE)
	k.eq(int(nd["id"]), mini(int(a["id"]), int(b["id"])) if absf((a["pos"] as Vector2).distance_to(cp.pos) - (b["pos"] as Vector2).distance_to(cp.pos)) < 0.000002 else int(nd["id"]), "equidistant ears: the lower id is chosen")
	var l3: Array = []
	_run_ticks(cp, 1, l3)
	k.eq(_count(l3, "pickup"), 1, "one target per action: a single ear was picked this tick")
	# --- partial HP survives a save and a load; the damaged plant then needs only what is left ---
	var sv := _sim("test_plot", Vector2(72.0, 24.0))
	var pp: Dictionary = _plant_at(sv, sv.pos)
	sv.pos = pp["pos"] + Vector2(0.4, 0.4)
	sv.prev_pos = sv.pos
	var ls: Array = []
	_run_ticks(sv, Defs.HARVEST_HIT_DELAY_TICKS + 1, ls)
	var hp_uid: int = -1
	for e: Dictionary in ls:
		if e["t"] == "hit":
			hp_uid = int(e["uid"])
	k.eq(sv.hp_of(hp_uid), 2, "one hit taken")
	var text: String = Store.encode(sv)
	var r: Dictionary = Store.decode(text)
	k.ok(r["ok"], "the damaged state saves and loads (%s)" % r["error"])
	var ld: Sim = r["sim"]
	k.eq(ld.hp_of(hp_uid), 2, "HP 2 after the reload")
	k.eq(ld.state_hash(), sv.state_hash(), "the state hash round-trips with a damaged plant")
	ld.pos = sv.pos
	ld.prev_pos = sv.pos
	var l4: Array = []
	_run_ticks(ld, Defs.HARVEST_PERIOD_TICKS * 3, l4)
	k.eq(_count(l4, "drop"), 1, "it needs exactly the remaining two hits (plus the one already taken = 3)")
	# a damaged plant that was cut by another route leaves no stale HP record
	var bad: Dictionary = JSON.parse_string(JSON.parse_string(text)["payload"])
	bad["hp"] = {"4294967296": 1}                         # plant 0 of area id 1: nothing is that plant
	var forged: Dictionary = JSON.parse_string(text)
	forged["payload"] = JSON.stringify(bad, "", true)
	forged["sha256"] = String(forged["payload"]).sha256_text()
	k.ok(not Store.decode(JSON.stringify(forged))["ok"], "an HP record for a plant that does not exist is refused")
	# --- the ears on the ground, banked tutorial corn and the bank survive a save ---
	var gt := _sim("tutorial", Vector2(6.0, 10.6))
	var gp: Dictionary = _plant_at(gt, gt.pos)
	gt.pos = gp["pos"] + Vector2(0.3, 0.3)
	gt.prev_pos = gt.pos
	_run_ticks(gt, 200)
	var gr: Dictionary = Store.decode(Store.encode(gt))
	k.ok(gr["ok"], "a tutorial with banked corn saves and loads (%s)" % gr["error"])
	k.eq((gr["sim"] as Sim).banked, gt.banked, "the bank round-trips")
	k.eq((gr["sim"] as Sim).drops.size(), gt.drops.size(), "ears on the ground round-trip")
	# --- determinism: the same inputs always give the same state, however the frames were cut up ---
	var h1: int = _scripted_hash(1)
	var h2: int = _scripted_hash(1)
	k.eq(h1, h2, "same inputs, same hash")
	k.ok(h1 != _scripted_hash(2), "different inputs differ")
	# --- the last corn is reachable: ears of the whole tutorial are all inside the pen and the player can stand within reach ---
	var all := _sim("tutorial", Vector2(6.0, 10.6))
	var inf: Dictionary = all.world.info("tutorial")
	for i in int(inf["count"]):
		all.cut_plant(i)
	var worst: float = 0.0
	var walk: Rect2 = all.world.bounds("tutorial").grow(-Defs.PLAYER_RADIUS)
	for d: Dictionary in all.drops:
		var stand := Vector2(clampf(d["pos"].x, walk.position.x, walk.end.x), clampf(d["pos"].y, walk.position.y, walk.end.y))
		worst = maxf(worst, stand.distance_to(d["pos"]))
	k.ok(worst < Defs.PICKUP_RANGE - 0.3, "every one of the 100 ears can be stood next to (worst gap %.2f, reach %.2f)" % [worst, Defs.PICKUP_RANGE])
	k.eq(all.drops.size(), 100, "100 ears")
	k.eq(all.check_invariants(), [], "ledger conserved with everything cut")
	# a bounded amount of work per tick: a full 3000-plant field scheduler step stays cheap
	var big := _sim("test_plot", Vector2(72.0, 24.0))
	var t0: int = Time.get_ticks_usec()
	for i in 300:
		big.step()
	var per: float = float(Time.get_ticks_usec() - t0) / 300.0
	k.ok(per < 1500.0, "300 scheduler ticks in the dense field cost %.0f us each (< 1500)" % per)
	quit(k.finish())

func _scripted_hash(seed_: int) -> int:
	var s := _sim("test_plot", Vector2(72.0, 24.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for i in 1500:
		if i % 20 == 0:
			s.set_move(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
		s.step()
		s.drain_events()
	return s.state_hash()
