extends SceneTree
## Step 28 part 2: generates Quadrillion Corn's time-equivalence route — a natural fresh run, played with legal input only
## (the game's own InputMap movement actions, move_*), from the tutorial through its gate into the first farm, a first sale
## there and the first golden ear (the rare reveal) picked up. It is the route `scenarios/natural-route.json` that
## `timescale/corn-matrix.json` records once and replays at every speed (architecture/PILOT_CORN.md §9).
##
## A bot plays the committed game under Studio's clock seam: the adapter attached in step mode, the physics rate the quantum's
## (30, as Studio's runner sets it under --fixed-fps 30), so Main._physics_process runs exactly one tick per frame — the same
## clock a Studio step session runs. Each frame, after the tick, the bot looks at the state (where the player, the corn, the
## ears, the seller and the golden plant are: read only) and holds the keys a player would for the next tick, as the browser
## bots of the game do with the stick (tests/e2e/play_tutorial.mjs, play_farm.mjs): stand while something is in reach, walk
## to the nearest ear or standing plant, to the gate once the key is held, to the seller when the basket is full, then to the
## farm's nearest golden plant and its ear. It writes no game state: what it records is the keys, as tick-indexed holds.
##
## Run it on a COPY of the game (Godot writes .godot/ into what it opens), with scratch XDG folders:
##   QC_NO_SAVE=1 XDG_DATA_HOME=<s> XDG_CONFIG_HOME=<s> XDG_CACHE_HOME=<s> \
##     godot --headless --audio-driver Dummy --fixed-fps 30 --path <copy> --script /abs/route_gen.gd -- <out.json> <abs adapter.gd>
## Output: the scenario file, and `ROUTE ...` lines (the milestones' ticks).
## ROUTE_GOAL=pad instead starts from the save the game loads from its (scratch) user folder — the later-stage fixture of
## tools/make_save.gd, written there first — and walks from the first farm onto its travel pad to farm_2 (run without
## QC_NO_SAVE, so the game loads it). It writes {start_tick, inputs: [{tick (counted from the load), action, kind, hold_ticks}],
## end} for corn-speed-28's later segment.
## ROUTE_GOAL=earned (Step 28 part 3, the review's P1) plays a fresh game on and on with legal input only and EARNED money only:
## the tutorial and its key as the natural route does, then the first farm: harvest what is in reach, sell a full basket, and
## spend what the sales (the player's and the robots') brought on the game's own cards, at the tick the bot decides — robots
## hired, tools bought, upgrades and robot upgrades bought, a talent learned with the golden corn the farm gave — until the farm
## is cleared; then the travel pad to farm_2 and a Frontier crew (the Frontier opens with the first farm cleared). The cards
## are called through Main's own handlers (Main._on_buy, _on_tool, _on_robot, _on_frontier, _on_talent: what a tap on a card
## calls; the sim decides and refuses what the wallet cannot pay), and each one is recorded with its tick as a command, for
## Studio's sessions to call the same handler (game.quadrillion-corn.<command>) paused at that tick. No state is set: no money,
## no position, nothing the game did not do. The bot does read what a player could not (the exact positions of plants and ears,
## the robots' reservations) to choose where to walk, as the natural route does (PILOT_CORN §9.1, review P10). It stops at the
## first of: farm_2 reached with a Frontier crew hired, plus TAIL ticks, or ROUTE_MAX_TICKS (default 108,000 = 60 game minutes).
## The policy (fixed, documented; BUILD below): a talent whenever the golden corn held pays for it (overkill, then magnet,
## then critical); once the Frontier is open and no crew is hired, save for the first crew; else the next card of a short
## opening build order (BUILD: basket, damage, the three robot roles, damage to one swing a plant, pickup, the second robots,
## the pitchfork, ...), saving for it; once the build order is done, always the CHEAPEST card on offer — an upgrade's next level,
## a robot upgrade, a robot this area has room for, the next tool of a slot — saving for it when the wallet is short. Paths
## go around the area's props (the cottage, the sell crate) by the nearest corner. Output: {goal, start_tick, end, area,
## inputs (holds), commands, milestones, summary, hashes}.
## ROUTE_ENDGAME=1 plays on from the earned route's end (the same process, the same rules) toward the end of the game, for the
## aggregate endgame run: robots hired in farm_2, the walk back through farm_1 to farm_3 and robots there, a wait beside the
## pad to farm_4 until it opens (farm_2 or farm_3 cleared), robots in farm_4; all the while the Frontier bought by the greedy
## rule of the game's own projection (tools/balance/frontier_projection.gd: whichever crew, fleet level or robot upgrade raises
## the pipeline's throughput most per cent, among those the wallet pays for), and a talent whenever golden corn pays for it.
## It stops at the world's completion (world_complete) plus TAIL ticks, or ROUTE_ENDGAME_MAX ticks after the earned end
## (default 1,296,000 = 12 game hours). The output then also carries `earned_end` (the tick the endgame part starts) and the
## adapter's state hash every 30,000 ticks and at the milestones (`hashes`: the generator's own stepped run, to match).
## ROUTE_TRACE=N (diagnostic) prints the bot's state every N ticks (every 10 N in the endgame part); it changes nothing.

const KEYS := ["move_left", "move_right", "move_up", "move_down"]
## goal "earned": the opening build order (each entry one card, bought when the wallet pays for it; an entry that is no longer
## on offer is skipped). Upgrade indices are Defs.UPGRADES': 0 harvest_speed, 2 harvest_damage, 4 pickup_speed, 5 pickup_amount,
## 6 carry_capacity.
const BUILD := [
	["buy_upgrade", {"index": 6}], ["buy_upgrade", {"index": 2}], ["robot", {"role": "collector"}], ["robot", {"role": "hauler"}],
	["robot", {"role": "harvester"}], ["buy_upgrade", {"index": 2}], ["buy_upgrade", {"index": 4}], ["buy_upgrade", {"index": 6}],
	["robot", {"role": "harvester"}], ["robot", {"role": "collector"}], ["tool", {"id": "pitchfork"}], ["buy_upgrade", {"index": 5}],
	["robot", {"role": "harvester", "upgrade": "damage"}], ["robot", {"role": "harvester", "upgrade": "damage"}], ["tool", {"id": "rake"}],
]
const MAX_TICKS := 30000
const TAIL := 45                     # ticks after the golden ear is picked up: the route ends standing still


class Bot extends Node:
	var main: Node = null
	var adapter: Variant = null
	var adapter_path: String = ""
	var out_path: String = ""
	var iso: Script = null
	var area_gen: Script = null
	var held: Dictionary = {}          # action -> tick its current hold began
	var inputs: Array = []             # {tick, action, kind: hold, hold_ticks}
	var milestones: Dictionary = {}
	var last_pos: Vector2 = Vector2.ZERO
	var still: int = 0
	var side: int = 0                  # ticks left of a sidestep (stuck: walk across for a moment)
	var side_dir: Vector2 = Vector2.ZERO
	var done_at: int = -1
	var finished: bool = false
	var golden_target: Vector2 = Vector2.INF
	var goal: String = ""              # "" (the natural route), "pad" (from a loaded save: onto farm_1's pad to farm_2), "earned"
	var commands: Array = []           # goal "earned": the cards the bot tapped, {tick, name, args, cost}, at the tick it chose them
	var max_ticks: int = MAX_TICKS
	var last_sale_count: int = 0
	var build_i: int = 0               # the next entry of BUILD
	var endgame: bool = false          # ROUTE_ENDGAME=1: play on after the earned goal toward the end of the game
	var phase: String = "earned"       # goal "earned": "earned", then "endgame"
	var earned_end: int = -1
	var end_done_at: int = -1
	var endgame_max: int = 1296000
	var hashes: Dictionary = {}        # tick -> the adapter's state hash, before that tick's cards
	var t0: int = -1                   # the game's tick at the first frame (a loaded save's)

	func _process(_d: float) -> void:
		if finished or main == null or main.get("sim") == null:
			return
		if adapter == null:
			adapter = (load(adapter_path) as GDScript).new()
			adapter.attach(main, {"mode": "step"})       # Studio's step clock: the seam on, one tick per physics step
			iso = load("res://scripts/Iso.gd") as Script
			area_gen = load("res://scripts/AreaGen.gd") as Script
			print("ROUTE attached: studio_clock %s, physics rate %d" % [str(main.studio_clock), Engine.physics_ticks_per_second])
		var sim: Object = main.sim
		var t: int = int(sim.tick)
		if t0 < 0:
			t0 = t
			print("ROUTE start tick %d area %s load %s" % [t, String(sim.area), String(main.load_status)])
		_note(sim, t)
		if goal == "pad":
			if done_at < 0 and String(sim.area) == "farm_2":
				done_at = t
		elif goal == "earned":
			if done_at < 0 and String(sim.area) == "farm_2" and int(sim.frontier.teams) >= 1:
				done_at = t
		elif done_at < 0 and int(sim.golden) >= 1:
			done_at = t
		if goal == "earned" and (t % 30000 == 0 or (done_at >= 0 and t == done_at + TAIL)):
			hashes[str(t)] = adapter.state_hash()
		if goal == "earned" and endgame and phase == "earned" and done_at >= 0 and t >= done_at + TAIL:
			phase = "endgame"
			earned_end = t
			print("ROUTE earned part ends at %d: the endgame part starts" % t)
		if phase == "endgame":
			if end_done_at < 0 and bool(sim.frontier.complete):
				end_done_at = t
				milestones["world_complete"] = t
			if (end_done_at >= 0 and t >= end_done_at + TAIL) or t - earned_end >= endgame_max:
				hashes[str(t)] = adapter.state_hash()
				_finish(t)
				return
			_spend(sim, t)
			if OS.get_environment("ROUTE_TRACE") != "" and t % (int(OS.get_environment("ROUTE_TRACE")) * 10) == 0:
				print("TRACE t=%d area=%s robots=%d teams=%d fleet=%d frontier_picked=%s money=%s cleared=%s complete=%s" % [t, String(sim.area), sim.robots.bots.size(), int(sim.frontier.teams), int(sim.frontier.fleet), str(sim.frontier.picked), str(sim.money), str(sim.cleared.keys()), str(sim.frontier.complete)])
			_hold(_keys_for(_want_endgame(sim)), t + 1)
			return
		if (done_at >= 0 and t >= done_at + TAIL) or t - t0 >= max_ticks:
			_finish(t)
			return
		if goal == "earned" and done_at < 0:
			_spend(sim, t)
			if OS.get_environment("ROUTE_TRACE") != "" and t % int(OS.get_environment("ROUTE_TRACE")) == 0:
				print("TRACE t=%d area=%s pos=(%.3f,%.3f) carried=%d/%d money=%s sold=%s picked=%d drops=%d gdrops=%d want=%s held=%s" % [t, String(sim.area), sim.pos.x, sim.pos.y, int(sim.carried), int(sim.capacity), str(sim.money), str(sim.sold), int(sim.area_picked()), (sim.drops as Array).size(), (sim.golden_drops as Array).size(), str(_want_earned(sim)), str(held.keys())])
		_hold(_keys_for(_want(sim) if goal != "earned" else _want_earned(sim)), t + 1)

	## What happened, by tick (the route's assertions are checked on the recorded baseline; these name the ticks).
	func _note(sim: Object, t: int) -> void:
		if not milestones.has("key") and bool(sim.key_awarded):
			milestones["key"] = t
		if not milestones.has("farm_1") and String(sim.area) == "farm_1":
			milestones["farm_1"] = t
		if not milestones.has("first_sale") and int(sim.sale_count) > 0:
			milestones["first_sale"] = t
		if not milestones.has("golden_drop") and not (sim.golden_drops as Array).is_empty():
			milestones["golden_drop"] = t
		if not milestones.has("golden_pickup") and int(sim.golden) >= 1:
			milestones["golden_pickup"] = t
		if goal == "earned":
			if not milestones.has("farm_1_cleared") and sim.cleared.has("farm_1"):
				milestones["farm_1_cleared"] = t
			if not milestones.has("farm_2") and String(sim.area) == "farm_2":
				milestones["farm_2"] = t
			if not milestones.has("frontier_team") and int(sim.frontier.teams) >= 1:
				milestones["frontier_team"] = t
			for an in ["farm_2", "farm_3", "farm_4"]:
				if not milestones.has(an + "_cleared") and sim.cleared.has(an):
					milestones[an + "_cleared"] = t
			for an in ["farm_3", "farm_4"]:
				if not milestones.has(an) and String(sim.area) == an:
					milestones[an] = t

	## The world direction to walk in, or ZERO to stand.
	func _want(sim: Object) -> Vector2:
		var me: Vector2 = sim.pos
		var target: Vector2 = Vector2.INF
		var stand := false
		var area: String = sim.area
		if goal == "pad":
			if area != "farm_1":
				return Vector2.ZERO
			var areas: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()["AREAS"]
			for pad: Dictionary in areas["farm_1"]["pads"]:
				if String(pad["to"]) == "farm_2":
					return Vector2(pad["pos"]) - me
			return Vector2.ZERO
		if area == "tutorial":
			if bool(sim.key_awarded) or int(sim.area_picked()) >= 100:
				# all of it picked up: line up on the gate's gap and walk out through it (the browser bot's way)
				target = Vector2(6.0, -6.5)
				if me.y > 1.2:
					target = Vector2(6.0, -1.0)
				elif absf(me.x - 6.0) > 0.5 and me.y > -2.4:
					target = Vector2(6.0, me.y - 0.8)
			else:
				var r := _harvest(sim, 1.3, 1.0)
				stand = r[0]
				target = r[1]
		elif area == "farm_1":
			if int(sim.golden) >= 1:
				stand = true
			elif not (sim.golden_drops as Array).is_empty():
				target = (sim.golden_drops[0] as Dictionary)["pos"]          # the golden ear: walk onto it until it is picked up
			elif int(sim.sale_count) == 0:
				var sp: Vector2 = sim.sell_point()
				var areas: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()["AREAS"]
				var in_range: bool = me.distance_to(sp) <= float(areas["farm_1"]["sell"]["range"]) - 0.2
				if int(sim.carried) >= int(sim.capacity) or (int(sim.carried) > 0 and in_range):
					if in_range and int(sim.carried) > 0:
						stand = true
					else:
						target = sp + Vector2(0.3, 1.6)                       # in front of the seller (the browser bot's spot)
				else:
					var r := _harvest(sim, 1.4, 1.05)
					stand = r[0]
					target = r[1]
			else:
				if golden_target == Vector2.INF:
					golden_target = _nearest_golden(sim)
				if me.distance_to(golden_target) <= 0.75:
					stand = true                                             # beside it: the auto-harvest cuts it
				else:
					target = golden_target
		else:
			stand = true
		if stand or target == Vector2.INF:
			return Vector2.ZERO
		var d: Vector2 = target - me
		if d.length() < 0.15:
			return Vector2.ZERO
		return d

	## ---- goal "earned" -----------------------------------------------------------------------------------------------
	## Where to walk in the farms: the pad to farm_2 once farm_1 is cleared; a golden ear lying in the area; the seller with a
	## full basket (or with corn and nothing left standing near); else harvest with the reach the player's stats now give.
	func _want_earned(sim: Object) -> Vector2:
		var me: Vector2 = sim.pos
		var area: String = sim.area
		if area == "tutorial":
			return _want(sim)
		var defs: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
		if area == "farm_1" and sim.cleared.has("farm_1"):
			if int(sim.carried) > 0:
				return _to_seller(sim, defs)
			for pad: Dictionary in defs["AREAS"]["farm_1"]["pads"]:
				if String(pad["to"]) == "farm_2":
					return _steer(sim, Vector2(pad["pos"]))
		for g: Dictionary in sim.golden_drops:
			if String(g["area"]) == area:
				return _steer(sim, Vector2(g["pos"]))      # a golden ear is drawn gold: walk onto it
		var cap_full: bool = int(sim.carried) >= int(sim.capacity)
		var sp: Vector2 = sim.sell_point()
		var in_range: bool = me.distance_to(sp) <= float(defs["AREAS"][area]["sell"]["range"]) - 0.2
		if cap_full or (int(sim.carried) > 0 and in_range):
			return _to_seller(sim, defs)
		var r := _harvest_live(sim)
		if r[0]:
			return Vector2.ZERO
		if r[1] == Vector2.INF:
			return _to_seller(sim, defs) if int(sim.carried) > 0 else Vector2.ZERO
		var d: Vector2 = Vector2(r[1]) - me
		return Vector2.ZERO if d.length() < 0.15 else _steer(sim, Vector2(r[1]))

	## To the seller: the nearest of sixteen points 2.1 from its sell point (inside its range) that are clear of the props by
	## the player's radius and a margin.
	func _to_seller(sim: Object, defs: Dictionary) -> Vector2:
		var sp: Vector2 = sim.sell_point()
		if sim.pos.distance_to(sp) <= float(defs["AREAS"][String(sim.area)]["sell"]["range"]) - 0.2:
			return Vector2.ZERO
		var spot: Vector2 = Vector2.INF
		for k in 16:
			var c: Vector2 = sp + Vector2.RIGHT.rotated(TAU * float(k) / 16.0) * 2.1
			if sim.world.is_free(String(sim.area), c, 0.3 + 0.35) and (spot == Vector2.INF or sim.pos.distance_to(c) < sim.pos.distance_to(spot)):
				spot = c
		if spot == Vector2.INF:
			spot = sp + Vector2(0.3, 1.6)
		var d: Vector2 = spot - sim.pos
		return Vector2.ZERO if d.length() < 0.15 else _steer(sim, spot)

	## As _harvest, with the reach the stats give now, skipping what a robot has reserved (the game skips it too).
	func _harvest_live(sim: Object) -> Array:
		var me: Vector2 = sim.pos
		var hr: float = float(sim.stat("harvest_range"))
		var pr: float = float(sim.stat("pickup_range"))
		var best_ear: Vector2 = Vector2.INF
		var can_take: bool = int(sim.carried) < int(sim.capacity)
		for d: Dictionary in sim.drops:
			if String(d["area"]) != String(sim.area) or sim.robots.is_drop_reserved(int(d["id"])):
				continue
			var p: Vector2 = d["pos"]
			if can_take and me.distance_to(p) <= pr - 0.15:
				return [true, Vector2.INF]
			if best_ear == Vector2.INF or me.distance_to(p) < me.distance_to(best_ear):
				best_ear = p
		var best_plant: Vector2 = Vector2.INF
		for r in [3.5, 8.0, 16.0, 40.0, 100.0]:
			for p: Dictionary in sim.world.plants_near(String(sim.area), me, r):
				if bool(p["cut"]) or sim.robots.is_plant_reserved(int(p["uid"])):
					continue
				var pp: Vector2 = p["pos"]
				if me.distance_to(pp) <= hr - 0.1:
					return [true, Vector2.INF]
				if best_plant == Vector2.INF or me.distance_to(pp) < me.distance_to(best_plant):
					best_plant = pp
			if best_plant != Vector2.INF:
				break
		if best_ear != Vector2.INF and can_take and (best_plant == Vector2.INF or me.distance_to(best_ear) <= me.distance_to(best_plant) + 2.0):
			return [false, best_ear]
		return [false, best_plant]

	## Spend what the wallet holds on the policy's next card, as long as one is affordable (see the header). Each card is a
	## call of Main's own handler, recorded with the tick; a card the sim refuses is not recorded and ends this tick's spending.
	func _spend(sim: Object, t: int) -> void:
		if String(sim.area) == "tutorial":
			return
		for _guard in 64:
			var c: Array = _next_card(sim) if phase == "earned" else _next_card_endgame(sim)
			if c.is_empty():
				return
			var sig0: String = _wallet_sig(sim)
			match String(c[0]):
				"robot":
					main._on_robot(String(c[1].get("role", "")), String(c[1].get("upgrade", "")))
				"tool":
					main._on_tool(String(c[1]["id"]))
				"buy_upgrade":
					main._on_buy(int(c[1]["index"]))
				"frontier":
					main._on_frontier(String(c[1]["kind"]))
				"talent":
					main._on_talent(String(c[1]["id"]))
			if _wallet_sig(sim) == sig0:
				return
			commands.append({"tick": t, "name": c[0], "args": c[1], "cost": int(c[2])})
			if not milestones.has("first_" + String(c[0])):
				milestones["first_" + String(c[0])] = t

	func _wallet_sig(sim: Object) -> String:
		return "%s|%s|%s|%d|%d|%d|%s|%s" % [str(sim.money), str(sim.levels), str(sim.owned.keys()), sim.robots.bots.size(), int(sim.frontier.teams), int(sim.golden), str(sim.robots.levels), str(sim.talents.keys())]

	## ---- the endgame part (ROUTE_ENDGAME) ---------------------------------------------------------------------------
	const ROBOT_TEAM := {"harvester": 2, "collector": 2, "hauler": 1}

	func _robots_in(sim: Object, an: String) -> int:
		var n: int = 0
		for b: Dictionary in sim.robots.bots:
			if String(b["area"]) == an:
				n += 1
		return n

	func _pad(an: String, to: String) -> Dictionary:
		var defs: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
		for pd: Dictionary in defs["AREAS"][an].get("pads", []):
			if String(pd["to"]) == to:
				return pd
		return {}

	## farm_2: stand until its robots are hired, then back to farm_1 and on to farm_3; farm_3: stand until its robots are
	## hired, then beside the pad to farm_4 until it opens, and onto it; farm_4: stand.
	func _want_endgame(sim: Object) -> Vector2:
		var area: String = sim.area
		var full := func(an: String) -> bool: return _robots_in(sim, an) >= 5 or sim.cleared.has(an)
		match area:
			"farm_2":
				if not full.call("farm_2"):
					return Vector2.ZERO
				if not full.call("farm_3") or not full.call("farm_4"):
					return _steer(sim, Vector2(_pad("farm_2", "farm_1")["pos"]))
			"farm_1":
				if not full.call("farm_3") or not full.call("farm_4"):
					return _steer(sim, Vector2(_pad("farm_1", "farm_3")["pos"]))
			"farm_3":
				if not full.call("farm_3"):
					return Vector2.ZERO
				if not full.call("farm_4"):
					var pd: Dictionary = _pad("farm_3", "farm_4")
					if sim.pad_open(pd):
						return _steer(sim, Vector2(pd["pos"]))
					var wait: Vector2 = Vector2(pd["pos"]) + Vector2(-3.0, 0.0)
					return Vector2.ZERO if sim.pos.distance_to(wait) < 0.5 else _steer(sim, wait)
		return Vector2.ZERO

	## The endgame's next card: a talent the golden pays for; a robot of the team this area still lacks; else the Frontier
	## purchase (crew, fleet level, robot upgrade) that raises the pipeline's throughput most per cent among the affordable
	## ones (frontier_projection.gd's rule). Robot upgrades count for the farms' robots and the crews alike.
	func _next_card_endgame(sim: Object) -> Array:
		var defs: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
		var money: int = int(sim.money)
		for id in ["overkill", "magnet", "critical", "overclock"]:
			if sim.can_learn(id):
				return ["talent", {"id": id}, 0]
		var area: String = sim.area
		if sim.robots.available(area) and not sim.cleared.has(area):
			for role in ["harvester", "collector", "hauler"]:
				if int(sim.robots.count(role, area)) < int(ROBOT_TEAM[role]):
					var hc: int = int(sim.robots.hire_cost(role, area))
					if hc >= 0 and hc <= money:
						return ["robot", {"role": role}, hc]
					if hc >= 0:
						return []                        # saving for this area's team
		var f: Object = sim.frontier
		if not f.unlocked():
			return []
		var base: float = float(f.rates()["min"])
		var best: Array = []
		var best_v: float = 0.0
		var cands: Array = []
		if int(f.team_cost()) >= 0:
			cands.append(["frontier", {"kind": "team"}, int(f.team_cost())])
		if int(f.fleet_cost()) >= 0:
			cands.append(["frontier", {"kind": "fleet"}, int(f.fleet_cost())])
		for role in defs["ROBOTS"]:
			for u: Dictionary in defs["ROBOTS"][role]["ups"]:
				var c: int = int(sim.robots.upgrade_cost(role, String(u["id"])))
				if c >= 0 and sim.robots.has_role(role):
					cands.append(["robot", {"role": role, "upgrade": String(u["id"])}, c])
		for cd: Array in cands:
			if int(cd[2]) > money:
				continue
			var after: float = _rate_if(sim, cd)
			var v: float = (after - base) / float(cd[2])
			if v > best_v:
				best_v = v
				best = cd
		return best

	## The pipeline's throughput if `card` were bought: the game's own rates(), with the purchase applied and taken back at
	## once, exactly (a level the robots did not have is erased again), between two ticks.
	func _rate_if(sim: Object, card: Array) -> float:
		var f: Object = sim.frontier
		var out: float = 0.0
		if String(card[0]) == "frontier":
			if String(card[1]["kind"]) == "team":
				f.teams += 1
				out = float(f.rates()["min"])
				f.teams -= 1
			else:
				f.fleet += 1
				out = float(f.rates()["min"])
				f.fleet -= 1
			return out
		var key: String = "%s.%s" % [String(card[1]["role"]), String(card[1]["upgrade"])]
		var had: bool = (sim.robots.levels as Dictionary).has(key)
		var old: Variant = sim.robots.levels.get(key, 0)
		sim.robots.levels[key] = int(old) + 1
		out = float(f.rates()["min"])
		if had:
			sim.robots.levels[key] = old
		else:
			(sim.robots.levels as Dictionary).erase(key)
		return out

	## The price of a card now, or -1 if it is not on offer (maxed, no room, no robot of the role, already owned).
	func _card_cost(sim: Object, name: String, args: Dictionary) -> int:
		match name:
			"buy_upgrade":
				return int(sim.upgrade_cost(int(args["index"])))
			"tool":
				var defs: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
				for tl: Dictionary in defs["TOOLS"]:
					if String(tl["id"]) == String(args["id"]):
						return -1 if sim.owned.has(String(args["id"])) else int(tl["price"])
			"robot":
				if String(args.get("upgrade", "")) == "":
					return int(sim.robots.hire_cost(String(args["role"]), String(sim.area))) if sim.robots.available(String(sim.area)) else -1
				return int(sim.robots.upgrade_cost(String(args["role"]), String(args["upgrade"]))) if sim.robots.has_role(String(args["role"])) else -1
			"frontier":
				return int(sim.frontier.team_cost()) if String(args["kind"]) == "team" else int(sim.frontier.fleet_cost())
		return -1

	## The policy's next card if the wallet pays for it now: [command, args, cost], or [] (nothing, or saving for it).
	func _next_card(sim: Object) -> Array:
		var defs: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
		var money: int = int(sim.money)
		for id in ["overkill", "magnet", "critical"]:
			if sim.can_learn(id):
				return ["talent", {"id": id}, 0]
		if sim.frontier.unlocked() and int(sim.frontier.teams) == 0:
			var tc: int = int(sim.frontier.team_cost())
			return ["frontier", {"kind": "team"}, tc] if tc >= 0 and tc <= money else []
		while build_i < BUILD.size():
			var e: Array = BUILD[build_i]
			var c: int = _card_cost(sim, String(e[0]), e[1])
			if c < 0:
				build_i += 1                             # no longer on offer: skipped
				continue
			if c > money:
				return []                                # saving for it
			build_i += 1
			return [e[0], e[1], c]
		# the cheapest card on offer
		var cands: Array = []
		for i in (defs["UPGRADES"] as Array).size():
			cands.append(["buy_upgrade", {"index": i}])
		for role in ["harvester", "collector", "hauler"]:
			cands.append(["robot", {"role": role}])
			for u: Dictionary in defs["ROBOTS"][role]["ups"]:
				cands.append(["robot", {"role": role, "upgrade": String(u["id"])}])
		for slot in ["harvest", "pickup"]:
			var cur_tier: int = 0
			for tl: Dictionary in defs["TOOLS"]:
				if String(tl["id"]) == String(sim.equipped[slot]):
					cur_tier = int(tl["tier"])
			var nxt: Dictionary = {}
			for tl: Dictionary in defs["TOOLS"]:
				if String(tl["slot"]) == slot and int(tl["tier"]) > cur_tier and not sim.owned.has(String(tl["id"])) and (nxt.is_empty() or int(tl["tier"]) < int(nxt["tier"])):
					nxt = tl
			if not nxt.is_empty():
				cands.append(["tool", {"id": String(nxt["id"])}])
		var best: Array = []
		for cd: Array in cands:
			var c: int = _card_cost(sim, String(cd[0]), cd[1])
			if c >= 0 and (best.is_empty() or c < int(best[2])):
				best = [cd[0], cd[1], c]
		return best if not best.is_empty() and int(best[2]) <= money else []

	## Walk toward `target`, around the area's props (the cottage, the sell crate): when the straight way crosses one, to the
	## corner of its footprint (grown by the player's radius and a margin) that makes the way shortest.
	func _steer(sim: Object, target: Vector2) -> Vector2:
		var me: Vector2 = sim.pos
		var defs: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
		for p: Dictionary in defs["PROPS"]:
			if String(p.get("area", "")) != String(sim.area):
				continue
			var r := Rect2(Vector2(p["pos"]) - Vector2(p["foot"]) * 0.5, Vector2(p["foot"])).grow(0.3 + 0.35)
			if not _crosses(me, target, r):
				continue
			var g := r.grow(0.35)
			# a corner the player can walk to straight (not the one it stands on); one that also sees the target wins
			var best: Vector2 = Vector2.INF
			var best_cost: float = INF
			for c in [g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)]:
				if me.distance_to(c) < 0.3 or _crosses(me, c, r):
					continue
				var cost: float = me.distance_to(c) + c.distance_to(target) + (100.0 if _crosses(c, target, r) else 0.0)
				if cost < best_cost:
					best = c
					best_cost = cost
			if best != Vector2.INF:
				return best - me
		return target - me

	func _crosses(a: Vector2, b: Vector2, r: Rect2) -> bool:
		var n: int = maxi(2, int(a.distance_to(b) / 0.2))
		for k in range(1, n):
			if r.has_point(a.lerp(b, float(k) / float(n))):
				return true
		return false

	## Stand while an ear or a standing plant is in reach; else walk to the nearest ear, else the nearest standing plant.
	func _harvest(sim: Object, ear_r: float, plant_r: float) -> Array:
		var me: Vector2 = sim.pos
		var best_ear: Vector2 = Vector2.INF
		var can_take: bool = String(sim.area) == "tutorial" or int(sim.carried) < int(sim.capacity)   # the tutorial banks every ear
		for d: Dictionary in sim.drops:
			if String(d["area"]) != String(sim.area):
				continue
			var p: Vector2 = d["pos"]
			if can_take and me.distance_to(p) <= ear_r:
				return [true, Vector2.INF]
			if best_ear == Vector2.INF or me.distance_to(p) < me.distance_to(best_ear):
				best_ear = p
		var best_plant: Vector2 = Vector2.INF
		for r in [3.5, 8.0, 16.0, 40.0]:
			for p: Dictionary in sim.world.plants_near(String(sim.area), me, r):
				if bool(p["cut"]):
					continue
				var pp: Vector2 = p["pos"]
				if me.distance_to(pp) <= plant_r:
					return [true, Vector2.INF]
				if best_plant == Vector2.INF or me.distance_to(pp) < me.distance_to(best_plant):
					best_plant = pp
			if best_plant != Vector2.INF:
				break
		if best_ear != Vector2.INF and can_take:
			return [false, best_ear]
		return [false, best_plant]

	## The farm's golden plant nearest the seller (AreaGen.golden_ids: fixed places, at most 3 an area).
	func _nearest_golden(sim: Object) -> Vector2:
		var info: Dictionary = sim.world.info("farm_1")
		var sp: Vector2 = sim.sell_point()
		var best: Vector2 = Vector2.INF
		for i in area_gen.call("golden_ids", info):
			var p: Vector2 = area_gen.call("plant_pos", info, int(i))
			if best == Vector2.INF or sp.distance_to(p) < sp.distance_to(best):
				best = p
		print("ROUTE golden plant at (%.2f, %.2f)" % [best.x, best.y])
		return best

	## The keys a player holds to walk in world direction `d`: its screen direction in eight ways (the InputMap gives the
	## game a key's full strength; two keys a diagonal). Stuck against something: walk across it for a moment.
	func _keys_for(d: Vector2) -> Array:
		var me: Vector2 = main.sim.pos
		if d == Vector2.ZERO:
			still = 0
			side = 0
			last_pos = me
			return []
		if side > 0:
			side -= 1
			d = side_dir
		elif me.distance_to(last_pos) < 0.004:
			still += 1
			if still >= 8:
				still = 0
				side = 18
				side_dir = Vector2(-d.y, d.x) if (int(main.sim.tick) / 64) % 2 == 0 else Vector2(d.y, -d.x)
				d = side_dir
		else:
			still = 0
		last_pos = me
		var s: Vector2 = (iso.call("to_screen", d) as Vector2).normalized()
		var keys: Array = []
		if s.x > 0.38:
			keys.append("move_right")
		elif s.x < -0.38:
			keys.append("move_left")
		if s.y > 0.38:
			keys.append("move_down")
		elif s.y < -0.38:
			keys.append("move_up")
		return keys

	## Hold exactly `keys` from tick `t`: a key let go ends its hold (recorded with its length), a new key starts one.
	func _hold(keys: Array, t: int) -> void:
		for a in KEYS:
			var want: bool = keys.has(a)
			if want and not held.has(a):
				held[a] = t
				Input.action_press(a)
			elif not want and held.has(a):
				inputs.append({"tick": int(held[a]), "action": a, "kind": "hold", "hold_ticks": t - int(held[a])})
				held.erase(a)
				Input.action_release(a)

	func _finish(t: int) -> void:
		finished = true
		_hold([], t + 1)
		inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tick"]) < int(b["tick"]) or (int(a["tick"]) == int(b["tick"]) and String(a["action"]) < String(b["action"])))
		var sim: Object = main.sim
		if goal == "earned":
			var pf2 := FileAccess.open(out_path, FileAccess.WRITE)
			var kinds: Dictionary = {}
			for c: Dictionary in commands:
				kinds[String(c["name"])] = int(kinds.get(String(c["name"]), 0)) + 1
			var summary := {"money_cents": str(sim.money), "sold": str(sim.sold), "sale_count": int(sim.sale_count), "area": String(sim.area), "cleared": sim.cleared.keys(),
				"robots": sim.robots.bots.size(), "owned_tools": sim.owned.keys(), "levels": sim.levels.duplicate(), "robot_levels": sim.robots.levels.duplicate(),
				"talents": sim.talents.keys(), "golden": int(sim.golden), "golden_earned": int(sim.golden_earned), "frontier_teams": int(sim.frontier.teams),
				"farm_1_picked": int(sim.area_picked("farm_1")), "commands": commands.size(), "command_kinds": kinds, "reached_goal": done_at >= 0,
				"frontier": {"teams": int(sim.frontier.teams), "fleet": int(sim.frontier.fleet), "picked": str(sim.frontier.picked), "sold_units": str(sim.frontier.sold_units), "complete": bool(sim.frontier.complete), "cleared_regions": int(sim.frontier.cleared_regions)},
				"world_complete": bool(sim.frontier.complete), "end_hash": adapter.state_hash()}
			pf2.store_string(JSON.stringify({"format": "gamo-route", "goal": "earned", "start_tick": t0, "end": t - t0, "area": String(sim.area),
				"policy": "route_gen.gd goal earned (header): legal keys and the game's own card handlers, earned money only", "earned_end": earned_end,
				"milestones": milestones, "summary": summary, "hashes": hashes, "inputs": inputs, "commands": commands}, "", false) + "\n")
			pf2.close()
			print("ROUTE earned end %d inputs %d commands %d milestones %s summary %s" % [t - t0, inputs.size(), commands.size(), JSON.stringify(milestones), JSON.stringify(summary)])
			get_tree().quit(0)
			return
		if goal == "pad":
			var rel: Array = []
			for i: Dictionary in inputs:
				rel.append({"tick": int(i["tick"]) - t0, "action": i["action"], "kind": "hold", "hold_ticks": int(i["hold_ticks"])})
			var pf := FileAccess.open(out_path, FileAccess.WRITE)
			pf.store_string(JSON.stringify({"goal": "pad", "start_tick": t0, "end": t - t0, "area": String(sim.area), "inputs": rel}, "  ", false) + "\n")
			pf.close()
			print("ROUTE pad end %d (from %d) inputs %d area %s" % [t - t0, t0, rel.size(), String(sim.area)])
			get_tree().quit(0)
			return
		var end_tick: int = t
		var doc := {
			"format": "gamo-scenario", "format_version": 1, "id": "natural-route",
			"title": "Corn's time-equivalence route (Step 28 part 2): a fresh game, movement keys only - the tutorial and its key, the gate, the first farm, a basket sold, the farm's nearest golden ear picked up (tools/route_gen.gd)",
			"tags": ["timescale", "equivalence", "natural", "corn"], "kind": "play", "start": {"fresh": true},
			"session": {"mode": "step", "runtime": "native-headless"},
			"preconditions": [{"path": "area.name", "op": "==", "value": "tutorial"}, {"path": "tick", "op": "==", "value": 0}],
			"fixtures": [], "artifacts": {"replay": "on_failure", "checkpoint_on_failure": true, "screenshot_on_failure": false},
			"inputs": inputs,
			"end": {"until": {"path": "tick", "op": ">=", "value": end_tick}, "max_ticks": end_tick, "wall_deadline_ms": 1800000, "stall_ms": 60000},
			"assertions": [
				{"at": "end", "path": "area.name", "op": "==", "value": "farm_1"},
				{"at": "end", "path": "keys.tutorial_key_awarded", "op": "==", "value": true},
				{"at": "end", "path": "golden.held", "op": ">=", "value": 1},
				{"at": "end", "path": "economy.sale_count", "op": ">=", "value": 1},
				{"event": "key", "count": 1}, {"event": "gate_open", "count": 1}, {"event": "area_change", "count": 1},
				{"event": "sale", "min": 1}, {"event": "golden_drop", "min": 1}, {"event": "golden_pickup", "min": 1},
				{"event": "hit", "min": 100}, {"event": "pickup", "min": 100}],
		}
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(doc, "  ", false) + "\n")
		f.close()
		print("ROUTE end %d inputs %d milestones %s money %s sold %s golden %d area %s" % [end_tick, inputs.size(), JSON.stringify(milestones), str(sim.money), str(sim.sold), int(sim.golden), String(sim.area)])
		print("ROUTE wrote %s" % out_path)
		get_tree().quit(0)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <out scenario.json> <abs adapter.gd>")
		quit(2)
		return
	Engine.physics_ticks_per_second = 30          # as Studio's runner does under --fixed-fps 30 (the quantum 1/30)
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	var bot := Bot.new()
	bot.process_priority = -1000                  # before Main: its decisions are for the next physics step's tick
	bot.out_path = args[0]
	bot.adapter_path = args[1]
	bot.goal = OS.get_environment("ROUTE_GOAL")
	if bot.goal == "earned":
		bot.max_ticks = 108000                    # 60 game minutes
		bot.endgame = OS.get_environment("ROUTE_ENDGAME") == "1"
		if OS.get_environment("ROUTE_ENDGAME_MAX") != "":
			bot.endgame_max = int(OS.get_environment("ROUTE_ENDGAME_MAX"))
	if OS.get_environment("ROUTE_MAX_TICKS") != "":
		bot.max_ticks = int(OS.get_environment("ROUTE_MAX_TICKS"))
	root.add_child(bot)
	root.add_child(main)
	bot.main = main
