extends SceneTree
## Step 18: a bounded, deterministic multi-area unattended stress run of the REAL Sim (no browser). A full robot team works each of the
## four farms and the Frontier runs at 8 crews / fleet 6; the player is absent except for scripted interruptions: a wallet that cannot take
## sales for 2 simulated minutes, the player standing in farm 1 picking ears for 3 minutes, a save/load round trip every simulated hour.
## Every 10 simulated seconds the invariants are checked and the queues are measured; every simulated 10 minutes each area/stage must have
## made progress unless it is intentionally waiting (depleted / full). Elapsed WALL time and SIMULATED time are reported separately.
##   godot --headless --path . --script res://tools/qa/stress18.gd -- [simulated_hours=2] [out.json]
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Fmt = preload("res://scripts/Fmt.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var hours: float = float(args[0]) if args.size() > 0 else 2.0
	var s := Sim.new()
	s.auto_work = false
	s.fixture_clear("farm_1", 0)
	s.fixture_clear("tutorial", 0)
	s.key_awarded = true
	s.money = 200_000_000
	for an in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		s.enter_area(an)
		s.auto_work = false
		for role in ["harvester", "harvester", "collector", "collector", "hauler"]:
			s.robots.hire(role)
	for i in 6:
		s.robots.buy_upgrade("collector", "storage")
		s.robots.buy_upgrade("hauler", "capacity")
	s.enter_area("farm_1")
	s.auto_work = false
	s.frontier.teams = 8
	s.frontier.fleet = 6
	var total_ticks: int = int(hours * 3600.0 * 30.0)
	var w0: int = Time.get_ticks_msec()
	var bad: int = 0
	var worst: Dictionary = {"drops": 0, "depot_loose": 0, "depot_crates": 0, "frontier_ground_pct": 0.0, "frontier_carried_pct": 0.0}
	var windows: Array = []
	var prev: Dictionary = _marks(s)
	var stalls: Array = []
	var roundtrips: int = 0
	for t in total_ticks:
		# scripted interruptions (deterministic)
		if t == 30 * 1800:
			s.money = Defs.MONEY_MAX - 3                    # sales cannot be paid
		if t == 30 * 1800 + 30 * 120:
			s.money = 1000
		if t == 30 * 2400:
			s.enter_area("farm_1")
			s.auto_work = true
			s.pos = Defs.AREAS["farm_1"]["start"] + Vector2(0.0, -12.0)
			s.prev_pos = s.pos
		if t == 30 * 2400 + 30 * 180:
			s.auto_work = false
		s.step()
		if t % 300 == 0:
			var inv: Array = s.check_invariants()
			if not inv.is_empty():
				bad += 1
				if bad <= 3:
					print("INVARIANT ", t / 30, " s: ", inv)
			var per_area: Dictionary = {}
			for d: Dictionary in s.drops:
				per_area[d["area"]] = int(per_area.get(d["area"], 0)) + 1
			for an in per_area:
				worst["drops"] = maxi(int(worst["drops"]), int(per_area[an]))
			for an in s.robots.depot:
				worst["depot_loose"] = maxi(int(worst["depot_loose"]), int(s.robots.depot[an]["loose"]))
				worst["depot_crates"] = maxi(int(worst["depot_crates"]), (s.robots.depot[an]["crates"] as Array).size())
			worst["frontier_ground_pct"] = maxf(float(worst["frontier_ground_pct"]), 100.0 * float(s.frontier.ground()) / float(maxi(s.frontier.buffer(), 1)))
			worst["frontier_carried_pct"] = maxf(float(worst["frontier_carried_pct"]), 100.0 * float(s.frontier.carried()) / float(maxi(s.frontier.buffer(), 1)))
		if t > 0 and t % (30 * 600) == 0:
			var now: Dictionary = _marks(s)
			var row: Dictionary = {"sim_min": t / 1800}
			for key in now:
				row[key] = now[key] - prev[key]
				if row[key] <= 0 and not _intentional(s, key):
					stalls.append("%s made no progress in the window ending at %d min" % [key, t / 1800])
			windows.append(row)
			prev = now
		if t > 0 and t % (30 * 3600) == 0:
			var r: Dictionary = Store.decode(Store.encode(s))
			if r["ok"]:
				var keep_auto: bool = s.auto_work
				s.adopt(r["sim"])
				s.auto_work = keep_auto
				roundtrips += 1
			else:
				bad += 1
				print("SAVE ROUNDTRIP FAILED ", r["error"])
	var wall: float = float(Time.get_ticks_msec() - w0) / 1000.0
	var res: Dictionary = {"simulated_hours": hours, "simulated_ticks": total_ticks, "wall_seconds": snappedf(wall, 0.1), "speedup": snappedf(hours * 3600.0 / maxf(wall, 0.001), 1.0),
		"invariant_failures": bad, "save_roundtrips": roundtrips, "stalls": stalls, "worst_queues": worst, "final_invariants": s.check_invariants(), "windows": windows,
		"frontier": {"picked": Fmt.compact(s.frontier.picked), "sold": Fmt.compact(s.frontier.sold_units), "regions": s.frontier.cleared_regions}, "money": Fmt.money(s.money),
		"robot_stats": s.robots.stats}
	print(JSON.stringify(res, "  "))
	if args.size() > 1:
		var f := FileAccess.open(args[1], FileAccess.WRITE)
		f.store_string(JSON.stringify(res, "  "))
		f.close()
	quit(1 if (bad > 0 or not stalls.is_empty()) else 0)

## The progress counters that must advance in every window.
func _marks(s: Sim) -> Dictionary:
	var m: Dictionary = {"frontier_sold": s.frontier.sold_units, "frontier_cut": s.frontier.cut}
	for an in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		var st: Dictionary = s.robots.stats.get(an, {"cut": 0, "collected": 0, "delivered": 0})
		m[an + "_cut"] = int(st["cut"])
		m[an + "_collected"] = int(st["collected"])
		m[an + "_delivered"] = int(st["delivered"])
	return m

## A counter may stand still for a good reason: the area has nothing left to cut (cleared) or the whole world's corn is done.
func _intentional(s: Sim, key: String) -> bool:
	for an in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		if key.begins_with(an) and s.cleared.has(an):
			return true
	return key.begins_with("frontier") and s.frontier.complete
