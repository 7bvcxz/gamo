extends SceneTree
## Step 17: the late-game duration PROJECTION (a deterministic bot, not a human). Starting the moment the first farm is cleared (the
## Frontier unlocks) with the three robot roles hired once and no upgrades, a greedy policy spends every cent on whichever purchase
## (a crew, a fleet level, a robot upgrade) raises the pipeline's steady-state throughput most per cent, and the REAL Sim is stepped
## (sim.step(), 30 per second) until the world is complete. It prints the timeline. Nothing here is hard-coded progress: it is the same
## counters, prices and rates the game uses. The result is a DRAFT estimate of game-running time, not a promise about players.
##   godot --headless --path . --script res://tools/balance/frontier_projection.gd -- [out.json]
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")
const Frontier = preload("res://scripts/Frontier.gd")
const Fmt = preload("res://scripts/Fmt.gd")

func _rate(s: Sim) -> float:
	return float(s.frontier.rates()["min"])

## The best purchase now: [kind, a, b, cost, gain-per-cent] or [] if nothing helps.
func _best(s: Sim) -> Array:
	var f = s.frontier
	var base: float = _rate(s)
	var best: Array = []
	var best_v: float = 0.0
	var cands: Array = []
	if f.team_cost() >= 0:
		cands.append(["team", "", "", f.team_cost()])
	if f.fleet_cost() >= 0:
		cands.append(["fleet", "", "", f.fleet_cost()])
	for role in Defs.ROBOTS:
		for u: Dictionary in Defs.ROBOTS[role]["ups"]:
			var c: int = s.robots.upgrade_cost(role, u["id"])
			if c >= 0:
				cands.append(["robot", role, u["id"], c])
	for cd: Array in cands:
		if int(cd[3]) > s.money:
			continue
		var after: float = 0.0
		match String(cd[0]):
			"team":
				f.teams += 1
				after = _rate(s)
				f.teams -= 1
			"fleet":
				f.fleet += 1
				after = _rate(s)
				f.fleet -= 1
			"robot":
				var key: String = "%s.%s" % [cd[1], cd[2]]
				s.robots.levels[key] = s.robots.level(cd[1], cd[2]) + 1
				after = _rate(s)
				s.robots.levels[key] = s.robots.level(cd[1], cd[2]) - 1
		var v: float = (after - base) / float(cd[3])
		if v > best_v:
			best_v = v
			best = cd
	return best

func _initialize() -> void:
	var s := Sim.new()
	s.auto_work = false
	s.fixture_clear("farm_1", 0)
	s.money = 0
	s.robots.levels = {}
	for role in Defs.ROBOTS:
		s.robots.bots.append({"id": s.robots.next_id, "role": role, "area": "farm_1", "pos": Vector2.ZERO, "prev": Vector2.ZERO, "st": "idle", "why": "", "tgt": -1, "tgt_i": -1, "inv": 0, "pop": 0, "sea": 0, "crates": [], "cd": 0, "prog": 0, "stuck": 0, "age": 0, "wait": 0, "skip": {}})
		s.robots.next_id += 1
	# The rest of the hand-made world (the tutorial's 100 ears and farms 2-4) is cleared by robots working in parallel with the Frontier:
	# one full team in each farm, bought once (their price is paid from a starting purse), at base levels. They run in the real Sim.
	s.fixture_clear("tutorial", 0)
	s.key_awarded = true
	for an in ["farm_2", "farm_3", "farm_4"]:
		s.enter_area(an)
		for role in ["harvester", "harvester", "collector", "collector", "hauler"]:
			s.money += maxi(s.robots.hire_cost(role, an), 0)
			s.robots.hire(role)
	s.enter_area("farm_1")
	# the first crew is bought with the proceeds of the first farm: the projection starts with the price of one crew in hand
	s.money = s.frontier.team_cost()
	var total: int = Frontier.catalog_total()
	var marks: Array = [0.0001, 0.001, 0.01, 0.1, 0.5, 0.9, 1.0]
	var next_mark: int = 0
	var timeline: Array = []
	var buys: Array = []
	var tick: int = 0
	var limit: int = 30 * 3600 * 24 * 40
	var last_print: int = 0
	while not s.frontier.complete and tick < limit:
		s.step()
		tick += 1
		if tick % 30 == 0:
			var guard: int = 0
			while guard < 50:
				var b: Array = _best(s)
				if b.is_empty():
					break
				match String(b[0]):
					"team":
						s.frontier.buy_team()
					"fleet":
						s.frontier.buy_fleet()
					"robot":
						s.money -= int(b[3])
						s.robots.levels["%s.%s" % [b[1], b[2]]] = s.robots.level(b[1], b[2]) + 1
				buys.append([float(tick) / 30.0 / 3600.0, String(b[0]) if b[0] != "robot" else "%s.%s" % [b[1], b[2]], s.frontier.teams, s.frontier.fleet])
				guard += 1
		if tick - last_print >= 30 * 3600 * 2:
			last_print = tick
			print("  t=%.1f h  teams %d fleet %d  picked %s  rate %s/s  money %s" % [float(tick) / 108000.0, s.frontier.teams, s.frontier.fleet, Fmt.compact(s.frontier.picked), Fmt.compact(int(_rate(s))), Fmt.money(s.money)])
		while next_mark < marks.size() and float(s.frontier.picked) >= float(total) * float(marks[next_mark]):
			timeline.append({"fraction": marks[next_mark], "hours": snappedf(float(tick) / 30.0 / 3600.0, 0.01), "teams": s.frontier.teams, "fleet": s.frontier.fleet, "rate_per_s": Fmt.compact(int(_rate(s))), "money": Fmt.money(s.money)})
			next_mark += 1
	var res: Dictionary = {"complete": s.frontier.complete, "game_hours": snappedf(float(tick) / 30.0 / 3600.0, 0.01), "ticks": tick, "teams": s.frontier.teams, "fleet": s.frontier.fleet,
		"final_rate_per_s": Fmt.compact(int(_rate(s))), "timeline": timeline, "purchases": buys.size(), "first_purchases": buys.slice(0, 12), "robot_levels": s.robots.levels, "invariants": s.check_invariants(),
		"note": "DRAFT projection: a greedy bot spends all money on the best throughput per cent with the real Sim; game-running hours, not a human estimate; excludes the time to clear the first farm"}
	print(JSON.stringify(res, "  "))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		var f := FileAccess.open(args[0], FileAccess.WRITE)
		f.store_string(JSON.stringify(res, "  "))
		f.close()
	quit()
