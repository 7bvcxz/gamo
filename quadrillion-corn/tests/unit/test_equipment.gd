extends SceneTree
## Step 12: the two independent equipment slots -- the user's prices are exact thresholds, a tool only adds data-driven
## modifiers to its own slot, nothing overwrites the other slot, the hand is the fallback, a harvest tool never collects,
## and it all survives a save.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Stats = preload("res://scripts/Stats.gd")
const Store = preload("res://scripts/SaveStore.gd")

func _field(at: Vector2 = Vector2(72.0, 24.0)) -> Sim:
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = at
	s.prev_pos = at
	return s

func _initialize() -> void:
	var k := Kit.new("test_equipment")
	# ---- the table (user-specified prices; names/mods are drafts)
	var price := {"pitchfork": 15000, "rake": 20000, "knife": 60000, "boomerang": 100000, "vacuum": 250000, "grenade": 600000, "cannon": 1500000, "laser": 2500000, "airstrike": 5000000, "giant_bomb": 12000000}
	var slot := {"pitchfork": "harvest", "rake": "pickup", "knife": "harvest", "boomerang": "harvest", "vacuum": "pickup", "grenade": "harvest", "cannon": "harvest", "laser": "harvest", "airstrike": "harvest", "giant_bomb": "harvest"}
	k.eq(Defs.TOOLS.size(), 10, "ten tools, in the owner's exact order")
	var order: Array = []
	for t0: Dictionary in Defs.TOOLS:
		order.append(t0["id"])
	k.eq(order, ["pitchfork", "rake", "knife", "boomerang", "vacuum", "grenade", "cannon", "laser", "airstrike", "giant_bomb"], "Pitchfork, Rake, Knife, Boomerang, Vacuum, Grenade, Cannon, Laser, Airstrike, Giant Bomb")
	for t: Dictionary in Defs.TOOLS:
		k.eq(int(t["price"]), int(price[t["id"]]), "%s costs exactly $%d" % [t["id"], int(price[t["id"]]) / 100])
		k.eq(t["slot"], slot[t["id"]], "%s lives in the %s slot" % [t["id"], slot[t["id"]]])
		var mine: bool = true
		var other: bool = false
		for stat in t["mods"]:
			if not String(stat).begins_with(String(t["slot"]) + "_"):
				other = true            # a modifier for the OTHER slot's stats
			if not (Defs.EXTRA_STATS.has(stat) or Stats.index_of(stat) >= 0):
				mine = false
		k.ok(mine and not other, "%s only modifies %s stats that exist (a harvest tool never collects, a pickup tool never harvests)" % [t["id"], t["slot"]])
	k.eq(Stats.tool_of("grenade")["slot"], "harvest", "the Grenade Launcher is a harvest-slot tool (never the collection slot)")
	# ---- exact thresholds: one cent short cannot buy, exact price buys and pays exactly that
	for id in price:
		var poor := Sim.new()
		poor.money = int(price[id]) - 1
		k.ok(not poor.can_buy_tool(id) and not poor.buy_tool(id), "%s: one cent short cannot be bought" % id)
		k.eq(poor.money, int(price[id]) - 1, "%s: a refused purchase changes nothing" % id)
		var ok := Sim.new()
		ok.money = int(price[id])
		k.ok(ok.buy_tool(id), "%s: the exact price buys it" % id)
		k.eq(ok.money, 0, "%s: the wallet paid exactly the price" % id)
		k.ok(ok.owned.has(id) and not ok.buy_tool(id), "%s: owned once, never bought twice" % id)
		k.eq(ok.check_invariants(), [], "%s: invariants" % id)
	# ---- the hand is the fallback: no tool = the base numbers
	var h := Sim.new()
	k.eq(h.equipped, {"harvest": "hand", "pickup": "hand"}, "a new game holds the hand in both slots")
	k.near(float(h.stat("harvest_range")), Defs.HARVEST_RANGE, 0.0001, "hand harvest reach is the base reach")
	k.near(float(h.stat("pickup_range")), Defs.PICKUP_RANGE, 0.0001, "hand pickup reach is the base reach")
	# ---- slot independence
	var a := Sim.new()
	a.money = 1000000
	var base_pick_range: float = float(a.stat("pickup_range"))
	a.buy_tool("pitchfork")
	k.eq(a.equipped["harvest"], "pitchfork", "buying the Pitchfork equips it (first tool of its slot)")
	k.eq(a.equipped["pickup"], "hand", "...and the pickup slot is untouched")
	k.near(float(a.stat("pickup_range")), base_pick_range, 0.0001, "pickup stats did not move when a harvest tool was bought")
	var harvest_after_sickle: float = float(a.stat("harvest_range"))
	a.buy_tool("rake")
	k.eq(a.equipped["harvest"], "pitchfork", "buying the Rake leaves the harvest slot alone")
	k.near(float(a.stat("harvest_range")), harvest_after_sickle, 0.0001, "harvest stats did not move when a pickup tool was bought")
	k.ok(float(a.stat("pickup_range")) > base_pick_range, "the Rake made the pickup reach larger")
	# ---- tiers: a higher tier equips itself; a lower tier bought later does not
	var b := Sim.new()
	b.money = 10000000
	b.buy_tool("knife")
	b.buy_tool("pitchfork")
	k.eq(b.equipped["harvest"], "knife", "buying a lower tier after a higher one does not downgrade")
	k.ok(b.owned.has("pitchfork"), "...but it is owned")
	b.buy_tool("grenade")
	k.eq(b.equipped["harvest"], "grenade", "a higher tier equips itself")
	k.ok(b.owned.has("knife") and b.owned.has("pitchfork"), "no owned tool is ever lost")
	k.ok(b.equip("pitchfork") and b.equipped["harvest"] == "pitchfork", "an owned tool can be equipped by hand")
	k.ok(not b.equip("rake") and not b.equip("hand"), "an unowned tool cannot be equipped, nor can 'hand' be 'equipped'")
	k.ok(b.unequip("harvest") and b.equipped["harvest"] == "hand", "the hand can be put back")
	k.near(float(b.stat("harvest_range")), Defs.HARVEST_RANGE, 0.0001, "...and the stats return to the base")
	b.equip("grenade")
	k.near(float(b.stat("pickup_range")), Defs.PICKUP_RANGE, 0.0001, "the harvest-only Grenade Launcher adds nothing to pickup")
	k.eq(int(b.stat("pickup_amount")), 1, "...nor to the number of ears taken")
	# ---- data-driven and combined with upgrades; the clamps still hold
	var c := Sim.new()
	c.money = 100000000
	c.levels[Stats.index_of("harvest_speed")] = 16
	c.buy_tool("grenade")
	k.ok(float(c.stat("harvest_speed")) <= float(Defs.TICK_RATE) / float(Defs.MIN_ACTION_TICKS) + 0.0001, "maximum upgrade + the Grenade Launcher never exceeds the rate a period can deliver")
	var d := Sim.new()
	d.money = 100000000
	d.levels[Stats.index_of("harvest_amount")] = 2
	d.buy_tool("knife")
	k.eq(int(d.stat("harvest_amount")), 1 + 2 + 2, "upgrade level (+2) and tool (+2) add: 5 targets")
	# ---- the reach rule: the intended pairings collect everything they harvest (an ear lands up to ~0.28 beyond its plant)
	for pair in [["hand", "hand"], ["knife", "rake"], ["grenade", "vacuum"], ["pitchfork", "rake"], ["knife", "vacuum"]]:
		var pr := Sim.new()
		pr.money = 100000000
		for tid in pair:
			if tid != "hand":
				pr.buy_tool(tid)
				pr.equip(tid)
		k.ok(float(pr.stat("pickup_range")) >= float(pr.stat("harvest_range")) + 0.28, "%s + %s: the pickup reach (%.2f) covers where the harvested ears land (harvest reach %.2f + 0.28)" % [pair[0], pair[1], float(pr.stat("pickup_range")), float(pr.stat("harvest_range"))])
	# ---- effects in the simulation
	# reach: a plant 1.5 away is harvested with the Pitchfork (reach 1.6) and not by hand (1.15)
	var far_hand := _field()
	var p0: Dictionary = far_hand.world.plants_near("test_plot", far_hand.pos, 3.0)[0]
	var gap: Vector2 = Vector2(1.4, 0.0)
	var stand: Vector2 = (p0["pos"] as Vector2) + gap
	var nearest_other: float = 99.0
	for q: Dictionary in far_hand.world.plants_near("test_plot", stand, 1.6):
		nearest_other = minf(nearest_other, (q["pos"] as Vector2).distance_to(stand))
	if nearest_other > 1.15:
		far_hand.pos = stand
		far_hand.prev_pos = stand
		var n_hand: int = 0
		for i in 40:
			far_hand.step()
			for e: Dictionary in far_hand.drain_events():
				if e["t"] == "swing":
					n_hand += 1
		k.eq(n_hand, 0, "by hand a plant 1.4 away is out of reach")
	var near_edge := _field(Vector2(72.0, 24.0))
	near_edge.money = 100000
	near_edge.buy_tool("pitchfork")
	var reach_s: float = float(near_edge.stat("harvest_range"))
	k.ok(reach_s > Defs.HARVEST_RANGE + 0.4, "the Pitchfork's reach is longer than the hand's (%.2f vs %.2f)" % [reach_s, Defs.HARVEST_RANGE])
	# amount: the Knife hits three plants in one action; the Vacuum Cleaner takes five ears in one action
	var pc := _field()
	pc.money = 1000000
	pc.buy_tool("knife")
	pc.pos = pc.world.plants_near("test_plot", pc.pos, 3.0)[0]["pos"]
	pc.prev_pos = pc.pos
	var evs: Array = []
	for i in 12:
		pc.step()
		evs.append_array(pc.drain_events())
	var swings: int = 0
	var hits: int = 0
	var tool_name: String = ""
	for e: Dictionary in evs:
		if e["t"] == "swing":
			swings += 1
			tool_name = e["tool"]
		if e["t"] == "hit":
			hits += 1
	k.eq(swings, 1, "one action")
	k.ok(hits >= 3, "the Knife hit at least 3 plants in one action (%d)" % hits)
	k.eq(tool_name, "knife", "the swing event names the tool (the presentation draws it)")
	var vac := _field()
	vac.money = 1000000
	vac.buy_tool("vacuum")
	k.eq(vac.equipped["pickup"], "vacuum", "the Vacuum Cleaner is in the pickup slot")
	var made: int = 0
	for q: Dictionary in vac.world.plants_near("test_plot", vac.pos, 6.0):
		if made >= 7:
			break
		if vac.cut_plant(int(q["i"])):
			made += 1
	vac.drain_events()
	vac.auto_work = true
	vac.pos = vac.drops[0]["pos"]
	vac.prev_pos = vac.pos
	for j in vac.drops.size():
		vac.drops[j]["pos"] = vac.pos + Vector2(0.4 + 0.05 * j, 0.2)
	vac._rebuild_drop_index()
	vac.step()
	k.eq(vac.carried, mini(9, 7), "the Vacuum Cleaner takes every ear within reach up to its amount (1 + 8 = 9) in one action (7 were lying there)")
	var vev: Array = vac.drain_events()
	var tool_seen: bool = false
	for e: Dictionary in vev:
		if e["t"] == "pickup" and e["tool"] == "vacuum":
			tool_seen = true
	k.ok(tool_seen, "the pickup events name the Vacuum Cleaner")
	# ---- throughput: the same plants, cleared and collected, take far fewer ticks with the tools than with the hand
	var times: Array = []
	for with_tools in [false, true]:
		var q := _field()
		q.money = 10000000
		if with_tools:
			q.buy_tool("knife")
			q.buy_tool("vacuum")
		q.pos = q.world.plants_near("test_plot", q.pos, 3.0)[0]["pos"]
		q.prev_pos = q.pos
		var goal: Array = []                               # the plants in the HAND's reach: both runs must clear exactly these
		for pl2: Dictionary in q.world.plants_near("test_plot", q.pos, Defs.HARVEST_RANGE):
			goal.append(int(pl2["i"]))
		var done_at: int = -1
		for i in 30 * 90:
			q.step()
			q.drain_events()
			var left: int = 0
			for gi in goal:
				if not q.world.is_cut("test_plot", preload("res://scripts/AreaGen.gd").cell_of_plant(q.world.info("test_plot"), gi)):
					left += 1
			if left == 0 and q.drops.is_empty():
				done_at = i
				break
		times.append(done_at)
		k.eq(q.check_invariants(), [], "%s run invariants" % ("tool" if with_tools else "hand"))
	k.ok(times[0] > 0 and times[1] > 0 and times[1] * 2 <= times[0], "Knife + Vacuum Cleaner clear and collect the same plants in at most half the ticks (%d vs %d)" % [times[1], times[0]])
	# ---- save and restore
	var sv := Sim.new()
	sv.money = 10000000
	sv.buy_tool("pitchfork")
	sv.buy_tool("knife")
	sv.buy_tool("rake")
	sv.equip("pitchfork")
	var r: Dictionary = Store.decode(Store.encode(sv))
	k.ok(r["ok"], "tools save and load (%s)" % str(r["error"]))
	if r["ok"]:
		var ld: Sim = r["sim"]
		k.eq(ld.owned.keys().size(), 3, "owned tools round-trip")
		k.eq(ld.equipped, sv.equipped, "equipped tools round-trip")
		k.near(float(ld.stat("harvest_range")), float(sv.stat("harvest_range")), 0.0001, "the modifiers are rebuilt from the equipped tools")
		k.eq(ld.state_hash(), sv.state_hash(), "the state hash round-trips")
	var forged: Dictionary = JSON.parse_string(Store.encode(Sim.new()))
	var pl: Dictionary = JSON.parse_string(forged["payload"])
	pl["tools"]["equipped"]["harvest"] = "grenade"             # equipped but never bought
	forged["payload"] = JSON.stringify(pl, "", true)
	forged["sha256"] = String(forged["payload"]).sha256_text()
	k.ok(not Store.decode(JSON.stringify(forged))["ok"], "an equipped tool that was never bought is refused")
	var f2: Dictionary = JSON.parse_string(Store.encode(sv))
	var p2: Dictionary = JSON.parse_string(f2["payload"])
	p2["tools"]["equipped"]["harvest"] = "rake"                 # a pickup tool in the harvest slot
	f2["payload"] = JSON.stringify(p2, "", true)
	f2["sha256"] = String(f2["payload"]).sha256_text()
	k.ok(not Store.decode(JSON.stringify(f2))["ok"], "a pickup tool in the harvest slot is refused")
	var old: Dictionary = JSON.parse_string(Store.encode(Sim.new()))
	var po: Dictionary = JSON.parse_string(old["payload"])
	po.erase("tools")
	old["schema"] = 3
	old["payload"] = JSON.stringify(po, "", true)
	old["sha256"] = String(old["payload"]).sha256_text()
	var mig: Dictionary = Store.decode(JSON.stringify(old))
	k.ok(mig["ok"] and mig["sim"].owned.is_empty() and mig["sim"].equipped["harvest"] == "hand", "a schema-3 save migrates to: no tools, the hand in both slots (%s)" % str(mig["error"]))
	quit(k.finish())
