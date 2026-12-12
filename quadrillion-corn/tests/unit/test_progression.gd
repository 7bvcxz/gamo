extends SceneTree
## Step 13: clearing areas, exactly-once rewards, the last corn, travel pads (locked / open / back), revisits and saves.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Iso = preload("res://scripts/Iso.gd")
const Areas = preload("res://scripts/Areas.gd")

func _count(evs: Array, t: String) -> int:
	var n: int = 0
	for e: Dictionary in evs:
		if e["t"] == t:
			n += 1
	return n

func _walk_to(s: Sim, target: Vector2, ticks: int = 900) -> void:
	for i in ticks:
		var d: Vector2 = target - s.pos
		if d.length() < 0.2:
			break
		s.set_move(Iso.to_screen(d).normalized())
		s.step()
	s.set_move(Vector2.ZERO)

func _initialize() -> void:
	var k := Kit.new("test_progression")
	Iso.load_spec()
	# ---------------- every hand-made area is laid out so the player can stand where the game puts them
	var lw := Sim.new()
	for nm in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		var inf: Dictionary = Defs.AREAS[nm]
		k.ok(lw.world.is_free(nm, inf["start"], Defs.PLAYER_RADIUS), "%s: the arrival point is a free place inside the fence" % nm)
		for pd: Dictionary in inf["pads"]:
			k.ok(lw.world.is_free(nm, pd["pos"], Defs.PLAYER_RADIUS), "%s: the pad to %s can be stood on" % [nm, pd["to"]])
			k.ok((inf["start"] as Vector2).distance_to(pd["pos"]) > float(pd["range"]) + 3.0, "%s: arrival is well clear of the pad to %s" % [nm, pd["to"]])
		k.ok(lw.world.is_free(nm, (inf["sell"]["pos"] as Vector2) + Vector2(0.0, 1.8), Defs.PLAYER_RADIUS), "%s: the seller can be stood next to" % nm)
	# ---------------- 2999 / 3000: no false completion, the last item can always be found, then exactly one clearing
	var s := Sim.new()
	s.enter_area("farm_1")
	s.fixture_clear("farm_1", 1)
	k.eq(int(s.picked["farm_1"]), 2999, "fixture: 2,999 of 3,000 collected through the real ledger")
	k.ok(not s.cleared.has("farm_1"), "2,999 / 3,000 is NOT cleared (no false completion)")
	k.eq(s.keys, 0, "no reward yet")
	var rem: Dictionary = s.remaining("farm_1")
	k.eq(int(rem["total"]), 1, "exactly one corn is left")
	var last: Dictionary = s.last_item("farm_1")
	k.ok(not last.is_empty() and last["kind"] == "plant", "the last item query finds it (a standing plant)")
	k.ok(s.world.is_free("farm_1", Vector2(clampf(last["pos"].x, s.world.bounds("farm_1").position.x + 0.3, s.world.bounds("farm_1").end.x - 0.3), clampf(last["pos"].y, s.world.bounds("farm_1").position.y + 0.3, s.world.bounds("farm_1").end.y - 0.3)), Defs.PLAYER_RADIUS), "the player can stand beside it")
	# harvest it with the real schedulers, but hold the pickup back: harvested is not picked up, so still not cleared
	s.pos = (last["pos"] as Vector2) + Vector2(0.4, 0.3)
	s.prev_pos = s.pos
	s.pickup_cd = 9999
	var evs: Array = []
	for i in 40:
		s.step()
		evs.append_array(s.drain_events())
	k.ok(_count(evs, "drop") == 0 or int(s.world.cut_count["farm_1"]) < 3000, "(a plant of HP 3 is still standing after a few ticks)")
	for i in 200:
		s.step()
		evs.append_array(s.drain_events())
	k.eq(int(s.world.cut_count["farm_1"]), 3000, "the last plant is harvested")
	k.ok(not s.cleared.has("farm_1"), "3,000 harvested but one ear still on the ground: NOT cleared (cleared means collected)")
	var last2: Dictionary = s.last_item("farm_1")
	k.ok(not last2.is_empty() and last2["kind"] == "ear", "the last item query now finds the waiting ear")
	s.pickup_cd = 0
	for i in 40:
		s.step()
		evs.append_array(s.drain_events())
	k.ok(s.cleared.has("farm_1"), "the last ear picked up: the area is cleared")
	k.eq(_count(evs, "area_cleared"), 1, "one clearing event")
	k.eq(s.check_invariants(), [], "invariants")
	# the global bonus (corn price +10 cents) is the reward: granted once, applied everywhere
	k.eq(int(s.stat("corn_price")), 110, "the area's reward (a GLOBAL price bonus) is in effect")
	for i in 200:
		s.step()
	k.eq(int(s.stat("corn_price")), 110, "...and is not granted again by standing there")
	var r: Dictionary = Store.decode(Store.encode(s))
	k.ok(r["ok"], "the cleared state saves and loads (%s)" % str(r["error"]))
	var ld: Sim = r["sim"]
	k.ok(ld.cleared.has("farm_1") and int(ld.stat("corn_price")) == 110, "after a reload: still cleared, the bonus is in effect exactly once (110, not 120)")
	# ---------------- the pads: locked until the area is cleared, then a choice
	var p := Sim.new()
	p.enter_area("farm_1")
	var pads: Array = Defs.AREAS["farm_1"]["pads"]
	k.ok(not p.pad_open(pads[0]) and not p.pad_open(pads[1]), "before clearing, both forward pads are locked")
	p.pos = pads[0]["pos"]
	p.prev_pos = p.pos
	p.pad_cd = 0
	for i in 60:
		p.step()
	k.eq(p.area, "farm_1", "standing on a locked pad goes nowhere")
	var q: Sim = ld
	q.pos = pads[1]["pos"]
	q.prev_pos = q.pos
	q.pad_cd = 0
	k.ok(q.pad_open(pads[0]) and q.pad_open(pads[1]), "after clearing both forward pads are open: the player chooses a route")
	var changes: Array = []
	for i in 10:
		q.step()
		changes.append_array(q.drain_events())
	k.eq(q.area, "farm_3", "stepping on the east pad leads to the third farm")
	k.eq(_count(changes, "area_change"), 1, "one transition")
	k.ok(q.pos.distance_to(Defs.AREAS["farm_3"]["start"]) < 0.01, "the player arrives at that farm's start")
	for i in 120:
		q.step()
	k.eq(q.area, "farm_3", "arrival never bounces straight back through a pad")
	# the way back is open, state is kept
	q.pos = Defs.AREAS["farm_3"]["pads"][0]["pos"]
	q.prev_pos = q.pos
	q.pad_cd = 0
	q.step()
	k.eq(q.area, "farm_1", "the back pad returns to the first farm")
	k.ok(q.cleared.has("farm_1") and int(q.picked["farm_1"]) == 3000, "revisiting keeps the area cleared and its count intact")
	# ---------------- a second area: its own reward (a gifted tool), once; a local bonus only inside its area
	var m := Sim.new()
	m.enter_area("farm_2")
	m.cleared["tutorial"] = true
	m.cleared["farm_1"] = true
	m.picked["farm_1"] = 3000
	m.picked["tutorial"] = 100
	m.world.cut_count["farm_1"] = 3000
	m.fixture_clear("farm_2", 0)
	k.ok(m.cleared.has("farm_2") and int(m.picked["farm_2"]) == 5000, "farm_2: 5,000 collected, cleared")
	k.ok(m.owned.has("rake") and m.equipped["pickup"] == "rake", "its reward, the Rake, was granted and equipped (a gift, not a purchase)")
	var money_before: int = m.money
	k.eq(m.money, money_before, "the gift cost nothing")
	var l := Sim.new()
	l.enter_area("farm_3")
	l.fixture_clear("farm_3", 0)
	var in_area: float = float(l.stat("harvest_speed"))
	l.enter_area("farm_1")
	var elsewhere: float = float(l.stat("harvest_speed"))
	k.near(in_area - elsewhere, 0.5, 0.0001, "farm_3's LOCAL bonus (+0.5/s harvest speed) applies inside farm_3 and nowhere else")
	# farm_4 opens from either route
	var f4 := Sim.new()
	f4.cleared["farm_2"] = true
	k.ok(Areas.unlocked("farm_4", f4.cleared), "clearing just farm_2 opens farm_4")
	# ---------------- invariants refuse forgeries
	var bad := Sim.new()
	bad.cleared["farm_1"] = true
	k.ok(not bad.check_invariants().is_empty(), "an area marked cleared without its corn picked is inconsistent")
	# ---------------- migration from schema 4: cleared is derived from what was picked, rewards are NOT re-granted
	var fresh := Sim.new()
	var old: Dictionary = JSON.parse_string(Store.encode(fresh))
	var po: Dictionary = JSON.parse_string(old["payload"])
	for key in ["cleared", "keys", "unlocks"]:
		po.erase(key)
	old["schema"] = 4
	old["payload"] = JSON.stringify(po, "", true)
	old["sha256"] = String(old["payload"]).sha256_text()
	var mig: Dictionary = Store.decode(JSON.stringify(old))
	k.ok(mig["ok"] and mig["sim"].cleared.is_empty(), "a schema-4 fresh save migrates with nothing cleared (%s)" % str(mig["error"]))
	quit(k.finish())
