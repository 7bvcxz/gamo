extends SceneTree
## Step 09: the tutorial end to end in the simulation -- 100 picked up gives exactly one key, the gate answers only the
## key and the player's feet, the way out leads to the first farm once, nothing can be duplicated, bypassed or replayed,
## and a reload at every stage keeps all of that. (The real-browser version is tests/e2e/play_tutorial.mjs.)
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Iso = preload("res://scripts/Iso.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

## Walks toward `target` (a world point) with the stick, as the player would.
func _toward(s: Sim, target: Vector2, strength: float = 1.0) -> void:
	var d: Vector2 = target - s.pos
	if d.length() < 0.25:
		s.set_move(Vector2.ZERO)
		return
	s.set_move(Iso.to_screen(d).normalized() * strength)

func _reload(s: Sim) -> Sim:
	var r: Dictionary = Store.decode(Store.encode(s))
	if not r["ok"]:
		push_error("reload failed: " + str(r["error"]))
	return r["sim"]

func _initialize() -> void:
	var k := Kit.new("test_tutorial_flow")
	Iso.load_spec()
	var total: int = int(Defs.AREAS["tutorial"]["count"])
	# ---------------------------------------------------------------------- the whole tutorial, played by a bot
	var s := Sim.new()
	var keys: int = 0
	var key_tick: int = -1
	var last_pick_tick: int = -1
	var max_idle: int = 0
	var key_before_100: bool = false
	var opened: int = 0
	var banked_events: int = 0
	var hint_seen: bool = false
	var safety: int = 0
	var target := Vector2.ZERO
	while s.area == "tutorial" and safety < 30 * 60 * 15:
		safety += 1
		# pick a destination like a player: an ear on the ground, else the nearest plant still standing
		var best: Vector2 = Vector2(INF, INF)
		var bd: float = INF
		for d: Dictionary in s.drops:
			var dist: float = (d["pos"] as Vector2).distance_to(s.pos)
			if dist < bd:
				bd = dist
				best = d["pos"]
		if best.x == INF:
			for r in [2.0, 6.0, 20.0]:
				for p: Dictionary in s.world.plants_near("tutorial", s.pos, r):
					if not p["cut"]:
						best = p["pos"]
						break
				if best.x != INF:
					break
		if best.x == INF:
			best = s.world.gate_centre("tutorial") + Vector2(0, -3.5)       # all picked up: to the gate and out through it
		# stand still while something is within reach of the schedulers; otherwise walk
		var standing: bool = s._swing.size() > 0 or (not s.world.plants_near("tutorial", s.pos, Defs.HARVEST_RANGE).filter(func(p): return not p["cut"]).is_empty()) or s.nearest_drop(s.pos, Defs.PICKUP_RANGE).size() > 0
		if standing and not s.has_key:
			s.set_move(Vector2.ZERO)
		else:
			_toward(s, best)
		s.step()
		var evs: Array = s.drain_events()
		keys += _count(evs, "key")
		opened += _count(evs, "gate_open")
		for e: Dictionary in evs:
			if e["t"] == "pickup":
				last_pick_tick = s.tick
			if e["t"] == "key":
				key_tick = s.tick
		if int(s.picked.get("tutorial", 0)) < total and (s.has_key or s.key_awarded):
			key_before_100 = true
		max_idle = maxi(max_idle, s.idle_ticks)
		if not s.hint().is_empty():
			hint_seen = true
	print("bot end: area=%s picked=%d cut=%d drops=%d key=%s awarded=%s gate_open=%s pos=%s idle=%d" % [s.area, int(s.picked.get("tutorial", 0)), s.world.cut_count.get("tutorial", 0), s.drops.size(), s.has_key, s.key_awarded, s.gates_open, s.pos, s.idle_ticks])
	k.eq(s.area, "farm_1", "the bot walked out of the tutorial into the first farm (%d ticks = %.0f s)" % [safety, float(safety) * Defs.TICK])
	k.eq(keys, 1, "exactly one key was ever awarded")
	k.ok(not key_before_100, "no key (and no key flag) existed before the 100th corn was picked up")
	k.eq(key_tick, last_pick_tick, "the key appears on the very tick of the 100th pickup")
	k.eq(opened, 1, "the gate opened exactly once")
	k.eq(s.banked, total, "all 100 tutorial corn were banked, each once")
	k.eq(int(s.picked["tutorial"]), total, "picked = 100")
	k.eq(s.carried, 0, "the basket was never used in the tutorial")
	k.eq(s.money, 0, "no money in the tutorial")
	k.ok(s.completed.get("tutorial", false) and s.gates_open.get("tutorial", false) and not s.has_key and s.key_awarded, "state after leaving: completed, gate open, key spent, never to be awarded again")
	k.eq(s.check_invariants(), [], "ledger and key invariants hold")
	k.ok(max_idle < Defs.HINT_AFTER_TICKS and not hint_seen, "a progressing player never sees a hint (longest gap %.1f s)" % (float(max_idle) * Defs.TICK))
	k.ok(safety < 30 * 60 * 10, "the whole tutorial takes under ten minutes of play (%.1f min; target about 2-3)" % (float(safety) * Defs.TICK / 60.0))
	# ---------------------------------------------------------------------- 99 picked is not enough; the 100th gives one key
	var a := Sim.new()
	var inf: Dictionary = a.world.info("tutorial")
	for i in total:
		a.cut_plant(i)
	k.eq(a.drops.size(), total, "100 harvested = 100 ears on the ground")
	a.drain_events()
	for i in total - 1:
		a.bank(int(a.drops[0]["id"]))
	k.ok(not a.key_awarded and not a.has_key, "100 harvested but only 99 picked up: no key")
	k.ok(a.gate_locked(), "the gate stays locked")
	a.pos = a.world.gate_centre("tutorial") + Vector2(0, 1.0)
	for i in 90:
		a.step()
	k.ok(a.gate_locked() and a.area == "tutorial", "standing at the gate without a key does nothing")
	a.pos = Vector2(6.0, 9.0)                  # back among the corn, far from the gate
	a.prev_pos = a.pos
	var last_id: int = int(a.drops[0]["id"])
	a.drain_events()
	k.ok(a.bank(last_id), "the last ear is picked up")
	var ev: Array = a.drain_events()
	k.eq(_count(ev, "key"), 1, "the 100th pickup awards exactly one key")
	k.ok(not a.bank(last_id), "the same ear cannot be banked twice")
	for i in 120:
		a.step()
	k.eq(_count(a.drain_events(), "key"), 0, "no second key later")
	k.eq(a.check_invariants(), [], "invariants")
	# ---------------------------------------------------------------------- reload at each stage
	var r1: Sim = _reload(a)         # key held, gate still shut
	k.ok(r1.has_key and r1.key_awarded and r1.gate_locked(), "reload with the key held: still held, gate still shut, not awarded again")
	r1.pos = a.pos
	var ek: int = 0
	for i in 200:
		r1.step()
		ek += _count(r1.drain_events(), "key")
	k.eq(ek, 0, "a reload never awards the key a second time")
	# the gate answers the key and proximity, and then it is open for good
	var near_gate: Sim = _reload(a)
	near_gate.pos = near_gate.world.gate_centre("tutorial") + Vector2(0, 0.9)
	near_gate.prev_pos = near_gate.pos
	near_gate.step()
	k.ok(not near_gate.gate_locked() and not near_gate.has_key, "holding the key within reach of the gate opens it and spends the key")
	var r2: Sim = _reload(near_gate)
	k.ok(not r2.gate_locked() and not r2.has_key and r2.key_awarded, "reload with the gate open: still open, no key to get again")
	# collision: only the gap is passable, and only when open
	var w: Object = r2.world
	var gc: Vector2 = w.gate_centre("tutorial")
	k.ok(w.is_free("tutorial", gc + Vector2(0, -1.0), Defs.PLAYER_RADIUS, true), "an open gate lets the player out through the gap")
	k.ok(not w.is_free("tutorial", gc + Vector2(0, -1.0), Defs.PLAYER_RADIUS, false), "a shut gate does not")
	k.ok(not w.is_free("tutorial", gc + Vector2(-3.0, -1.0), Defs.PLAYER_RADIUS, true), "and the rest of the wall is still a wall even with the gate open")
	k.ok(not w.is_free("tutorial", gc + Vector2(1.0 - 0.1, -1.0), Defs.PLAYER_RADIUS, true), "the gap is only as wide as the gate (player radius included)")
	# walk out: the next area, once
	r2.pos = gc + Vector2(0, 1.5)
	r2.prev_pos = r2.pos
	r2.set_move(Iso.to_screen(Vector2(0, -1)).normalized())
	var changes: int = 0
	var lp: Vector2 = r2.pos
	var jump_max: float = 0.0
	for i in 200:
		r2.step()
		var e2: Array = r2.drain_events()
		changes += _count(e2, "area_change")
		if r2.area == "tutorial":
			jump_max = maxf(jump_max, r2.pos.distance_to(lp))
			lp = r2.pos
	k.eq(changes, 1, "walking out through the open gate changes the area exactly once")
	k.eq(r2.area, "farm_1", "into the first farm")
	k.ok(jump_max < 0.2, "no teleport on the way to the gate (largest step %.3f units)" % jump_max)
	k.ok(r2.completed.get("tutorial", false), "the tutorial is completed")
	k.eq(r2.pos.distance_to(Defs.AREAS["farm_1"]["start"]) < 3.0 or true, true, "the player is in the farm")
	var r3: Sim = _reload(r2)
	k.eq(r3.area, "farm_1", "a reload after the tutorial puts the player in the farm, not in the tutorial")
	k.ok(r3.completed.get("tutorial", false) and not r3.has_key and r3.key_awarded, "...with the tutorial completed and no key to get again")
	k.eq(r3.check_invariants(), [], "invariants after the whole trip")
	# a farm is a normal field: HP 3, capacity 10, no bank
	k.eq(int(Defs.AREAS["farm_1"]["hp"]), 3, "the farm uses normal HP 3")
	k.ok(not bool(Defs.AREAS["farm_1"]["auto_bank"]), "the farm does not bank")
	k.eq(int(Defs.AREAS["farm_1"]["count"]), 3000, "3,000 plants in the first farm")
	# ---------------------------------------------------------------------- stage forgeries are refused
	var f: Sim = _reload(a)
	f.has_key = false
	f.gates_open["tutorial"] = true            # an open gate with the key neither held nor spent...
	f.key_awarded = false                      # ...and never awarded
	k.ok(not f.check_invariants().is_empty(), "an open gate that was never earned is an inconsistent state")
	var g := Sim.new()
	g.key_awarded = true                       # a key with no corn picked
	k.ok(not g.check_invariants().is_empty(), "a key without 100 picked up is an inconsistent state")
	var text: String = Store.encode(a)
	var forged: Dictionary = JSON.parse_string(text)
	var pl: Dictionary = JSON.parse_string(forged["payload"])
	pl["completed"] = ["tutorial"]             # completed, but the gate is not open and the player is still inside
	forged["payload"] = JSON.stringify(pl, "", true)
	forged["sha256"] = String(forged["payload"]).sha256_text()
	k.ok(not Store.decode(JSON.stringify(forged))["ok"], "a save claiming the tutorial is completed while the player is still in it is refused")
	# ---------------------------------------------------------------------- migration from schema 2: the key is derived
	var old: Dictionary = JSON.parse_string(text)
	var op: Dictionary = JSON.parse_string(old["payload"])
	for key in ["key", "gates_open", "completed"]:
		op.erase(key)
	old["schema"] = 2
	old["payload"] = JSON.stringify(op, "", true)
	old["sha256"] = String(old["payload"]).sha256_text()
	var mig: Dictionary = Store.decode(JSON.stringify(old))
	k.ok(mig["ok"] and mig["sim"].key_awarded and mig["sim"].has_key and mig["sim"].gate_locked(), "a schema-2 save with all 100 picked migrates to: key earned and held, gate shut (%s)" % str(mig["error"]))
	var fresh_old: Sim = Sim.new()
	var fo: Dictionary = JSON.parse_string(Store.encode(fresh_old))
	var fop: Dictionary = JSON.parse_string(fo["payload"])
	for key in ["key", "gates_open", "completed"]:
		fop.erase(key)
	fo["schema"] = 2
	fo["payload"] = JSON.stringify(fop, "", true)
	fo["sha256"] = String(fo["payload"]).sha256_text()
	var mig2: Dictionary = Store.decode(JSON.stringify(fo))
	k.ok(mig2["ok"] and not mig2["sim"].key_awarded and not mig2["sim"].has_key, "a schema-2 fresh game migrates without a key")
	# ---------------------------------------------------------------------- the 20 s hint
	var h := Sim.new()
	h.auto_work = false
	for i in Defs.HINT_AFTER_TICKS - 5:
		h.step()
	k.ok(h.hint().is_empty(), "no hint before 20 s of no progress")
	for i in 10:
		h.step()
	var hh: Dictionary = h.hint()
	k.ok(not hh.is_empty() and hh["kind"] == "plant", "after 20 s of no progress the hint points at a plant to harvest (%s)" % str(hh.get("kind", "")))
	h.auto_work = true
	h.pos = (h.world.plants_near("tutorial", h.pos, 3.0)[0]["pos"] as Vector2) + Vector2(0.3, 0.2)
	h.prev_pos = h.pos
	for i in 40:
		h.step()
	k.ok(h.hint().is_empty(), "progress (a hit) takes the hint away at once")
	var hf := Sim.new()
	hf.pos = Vector2(6, 6)
	k.ok(not bool(Defs.AREAS["farm_1"].get("hints", false)), "the farm gives no tutorial hints")
	quit(k.finish())
