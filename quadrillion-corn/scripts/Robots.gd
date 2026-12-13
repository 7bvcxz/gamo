extends RefCounted
## Step 16: automation. Three independent robot roles work every unlocked area, visibly, whether or not the player is there:
##   HARVESTER  walks to a standing plant, swings at it (the same damage/HP rules as the player) until it is cut -> a real ear lands;
##   COLLECTOR  walks to a loose ear, picks it up into its own bounded storage, carries it to the DEPOT beside the machine;
##   HAULER     takes counted CRATES from the depot and delivers them: into the popcorn machine when it is unlocked and has room, the rest
##              (and any products it fetches from the machine) to the sell crate, as ONE sale transaction (critical sale: once).
## Corn is only ever MOVED between these places (ground -> collector -> depot loose -> crate -> hauler -> machine / sold); every move is an
## integer transfer, and Sim.check_invariants() states the conservation. Fixed sites, straight-line HOVERING travel inside the fence (the area's
## bounds; robots fly over props and plants), no construction system. All balance is data (Defs.ROBOTS).
##
## Reservations make competition deterministic: a plant or ear a robot has chosen is RESERVED (by robot id); other robots and the player
## skip it. A reservation is released when the target is cut/taken/invalid, when the robot gives up (stuck or timed out) and on a reload
## (rebuilt from the saved robots). Nothing waits forever: a robot with no target says WHY it is idle (depleted / no input / full) and
## re-checks on a timer; a robot that cannot get anywhere abandons the target and picks another ("recovery").

const Defs = preload("res://scripts/Defs.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

var _ref: WeakRef = null                 # the owning Sim, held WEAKLY: Sim owns Robots, and a strong back-reference would be a leak cycle
var sim:
	get:
		return _ref.get_ref() if _ref != null else null
	set(v):
		_ref = weakref(v) if v != null else null
var bots: Array = []                     # {id, role, area, pos, st, why, tgt, tgt_i, inv, pop, sea, crates, cd, prog, stuck, age}
var next_id: int = 1
var levels: Dictionary = {}              # "role.upgrade" -> level (shared by every robot of that role)
var depot: Dictionary = {}               # area -> {loose, crates: Array[int], last: tick}
var res_plants: Dictionary = {}          # plant uid -> robot id
var res_drops: Dictionary = {}           # drop id -> robot id
var stats: Dictionary = {}               # area -> {cut, collected, crates, delivered, to_machine, sold_units, recoveries}


func _init(s = null) -> void:
	sim = s


# --- data ---------------------------------------------------------------------------------------------
func value(role: String, id: String) -> float:
	for u: Dictionary in Defs.ROBOTS[role]["ups"]:
		if u["id"] == id:
			var v: float = float(u["base"]) + float(u["step"]) * float(int(levels.get("%s.%s" % [role, id], 0)))
			if sim.talents.has("overclock") and (id == "move" or id == "speed" or id == "loading"):
				v = v * float(Defs.OVERCLOCK_PCT) / 100.0           # Step 22 Overclock: the robots' pace, never what they carry or earn
			return v
	return 0.0


func level(role: String, id: String) -> int:
	return int(levels.get("%s.%s" % [role, id], 0))


func upgrade_cost(role: String, id: String) -> int:
	for u: Dictionary in Defs.ROBOTS[role]["ups"]:
		if u["id"] == id:
			var lv: int = level(role, id)
			if lv >= int(u["max_level"]):
				return -1
			return int(floor(float(u["cost"]) * pow(float(u["growth"]), float(lv))))
	return -1


func count(role: String, area: String) -> int:
	var n: int = 0
	for b: Dictionary in bots:
		if b["role"] == role and b["area"] == area:
			n += 1
	return n


func hire_cost(role: String, area: String) -> int:
	var r: Dictionary = Defs.ROBOTS[role]
	var n: int = count(role, area)
	if n >= int(r["max"]):
		return -1
	return int(floor(float(r["cost"]) * pow(float(r["cost_growth"]), float(n))))


func depot_of(area: String) -> Dictionary:
	if not depot.has(area):
		depot[area] = {"loose": 0, "crates": [], "last": 0}
	return depot[area]


func _st(area: String) -> Dictionary:
	if not stats.has(area):
		stats[area] = {"cut": 0, "collected": 0, "crates": 0, "delivered": 0, "to_machine": 0, "sold_units": 0, "recoveries": 0}
	return stats[area]


## Where the robots of an area meet: the depot, a few steps south of the machine.
static func depot_site(area: String) -> Vector2:
	return Defs.processor_site(area) + Defs.ROBOT_DEPOT_OFFSET


func available(area: String) -> bool:
	return Defs.AREAS[area].has("sell") and area != "tutorial" and area != "test_plot"


# --- buying -------------------------------------------------------------------------------------------
func hire(role: String) -> bool:
	if not Defs.ROBOTS.has(role) or not available(sim.area):
		return false
	var c: int = hire_cost(role, sim.area)
	if c < 0 or sim.money < c:
		return false
	sim.money -= c
	var p: Vector2 = depot_site(sim.area) + Vector2(0.6 * float(count(role, sim.area)), -0.4)
	p = Vector2(roundf(p.x * 1000.0) / 1000.0, roundf(p.y * 1000.0) / 1000.0)
	bots.append({"id": next_id, "role": role, "area": sim.area, "pos": p, "prev": p, "st": "seek", "why": "", "tgt": -1, "tgt_i": -1,
		"inv": 0, "pop": 0, "sea": 0, "crates": [], "cd": 0, "prog": 0, "stuck": 0, "age": 0, "wait": 0, "skip": {}})
	next_id += 1
	sim.emit({"t": "robot_hired", "role": role, "pos": p})
	return true


func has_role(role: String) -> bool:
	for b: Dictionary in bots:
		if b["role"] == role:
			return true
	return false


## An upgrade improves every robot of a role, so it can only be bought once at least one robot of that role exists (no wasted money).
func buy_upgrade(role: String, id: String) -> bool:
	var c: int = upgrade_cost(role, id)
	if c < 0 or sim.money < c or not has_role(role):
		return false
	sim.money -= c
	levels["%s.%s" % [role, id]] = level(role, id) + 1
	sim.emit({"t": "robot_upgrade", "role": role, "id": id, "level": level(role, id)})
	return true


# --- ledger helpers -----------------------------------------------------------------------------------
## Corn that is inside the automation right now (not on the ground, not in a basket, not in a machine, not sold).
func corn_total() -> int:
	var n: int = 0
	for b: Dictionary in bots:
		n += int(b["inv"])
	for an in depot:
		n += int(depot[an]["loose"])
		for c in depot[an]["crates"]:
			n += int(c)
	return n


func pop_total() -> int:
	var n: int = 0
	for b: Dictionary in bots:
		n += int(b["pop"])
	return n


func sea_total() -> int:
	var n: int = 0
	for b: Dictionary in bots:
		n += int(b["sea"])
	return n


func is_plant_reserved(uid: int) -> bool:
	return res_plants.has(uid)


func is_drop_reserved(id: int) -> bool:
	return res_drops.has(id)


func rebuild_reservations() -> void:
	res_plants.clear()
	res_drops.clear()
	for b: Dictionary in bots:
		if int(b["tgt"]) >= 0:
			if b["role"] == "harvester":
				res_plants[int(b["tgt"])] = int(b["id"])
			elif b["role"] == "collector":
				res_drops[int(b["tgt"])] = int(b["id"])


func _release(b: Dictionary) -> void:
	if int(b["tgt"]) >= 0:
		if b["role"] == "harvester":
			res_plants.erase(int(b["tgt"]))
		else:
			res_drops.erase(int(b["tgt"]))
	b["tgt"] = -1
	b["tgt_i"] = -1


# --- the loop -----------------------------------------------------------------------------------------
func step() -> void:
	if bots.is_empty():
		return
	for an in depot:
		_pack(an)
	for b: Dictionary in bots:
		b["prev"] = b["pos"]
		b["age"] = int(b["age"]) + 1
		match String(b["role"]):
			"harvester":
				_harvester(b)
			"collector":
				_collector(b)
			"hauler":
				_hauler(b)


## Loose corn becomes counted crates: a full crate at CRATE_SIZE, a PARTIAL crate when nothing new has arrived for PARTIAL_WAIT_TICKS
## (so the last ears of an area are never stranded waiting for a full crate). A full crate rack (DEPOT_MAX_CRATES) stops packing and
## the collectors then wait with a full inventory: backpressure, no loss.
func _pack(an: String) -> void:
	var d: Dictionary = depot[an]
	var crates: Array = d["crates"]
	while int(d["loose"]) >= Defs.CRATE_SIZE and crates.size() < Defs.DEPOT_MAX_CRATES:
		d["loose"] = int(d["loose"]) - Defs.CRATE_SIZE
		crates.append(Defs.CRATE_SIZE)
		_st(an)["crates"] += 1
		sim.emit({"t": "crate", "pos": depot_site(an), "n": Defs.CRATE_SIZE, "area": an})
	if int(d["loose"]) > 0 and crates.size() < Defs.DEPOT_MAX_CRATES and sim.tick - int(d["last"]) >= Defs.PARTIAL_WAIT_TICKS and not _collectors_busy(an):
		crates.append(int(d["loose"]))
		_st(an)["crates"] += 1
		sim.emit({"t": "crate", "pos": depot_site(an), "n": int(d["loose"]), "area": an})
		d["loose"] = 0


## A collector still working (carrying a load or heading for an ear) will bring more soon: the depot waits for it before packing a PARTIAL crate,
## so crates are full while the work is flowing and only the genuine last ears ship partial.
func _collectors_busy(an: String) -> bool:
	for b: Dictionary in bots:
		if b["role"] == "collector" and b["area"] == an and (int(b["inv"]) > 0 or b["st"] in ["move", "pick", "to_depot"]):
			return true
	return false


## One straight-line step toward `goal` at `speed` tiles/s through the area's collision (fence, closed gate). Returns true on arrival.
## A robot that keeps failing to make progress counts up `stuck`; the callers give up their target at STUCK_TICKS.
func _move(b: Dictionary, goal: Vector2, speed: float, reach: float) -> bool:
	var p: Vector2 = b["pos"]
	var d: float = p.distance_to(goal)
	if d <= reach:
		b["stuck"] = 0
		return true
	var stepv: Vector2 = (goal - p).normalized() * minf(speed * Defs.TICK, d)
	# Robots hover: they are held by the FENCE (the area's bounds) but fly over props, plants and the crate. A straight-line walker that
	# collides with the sell crate or the cottage never gets round it (a 3-hour soak caught two collectors circling the crate for hours),
	# and a route planner is a construction system this game does not have.
	var bnd: Rect2 = sim.world.bounds(String(b["area"]))
	var lo: Vector2 = bnd.position + Vector2(Defs.ROBOT_RADIUS, Defs.ROBOT_RADIUS)
	var hi: Vector2 = bnd.end - Vector2(Defs.ROBOT_RADIUS, Defs.ROBOT_RADIUS)
	var np: Vector2 = Vector2(clampf(p.x + stepv.x, lo.x, hi.x), clampf(p.y + stepv.y, lo.y, hi.y))
	np = Vector2(roundf(np.x * 1000.0) / 1000.0, roundf(np.y * 1000.0) / 1000.0)      # positions live on a 1 mm grid: exactly what a save stores, so a reload continues identically
	var moved: float = np.distance_to(p)
	b["pos"] = np
	b["stuck"] = int(b["stuck"]) + 1 if moved < stepv.length() * 0.3 else 0
	return np.distance_to(goal) <= reach


func _idle(b: Dictionary, why: String, retry: int) -> void:
	b["st"] = "idle"
	b["why"] = why
	b["cd"] = retry


# ---- harvester ---------------------------------------------------------------------------------------
func _harvester(b: Dictionary) -> void:
	var an: String = String(b["area"])
	if int(b["cd"]) > 0:
		b["cd"] = int(b["cd"]) - 1
		if b["st"] == "idle":
			return
	match String(b["st"]):
		"idle", "seek":
			if _ground_count(an) >= Defs.ROBOT_GROUND_CAP:
				_idle(b, "ground_full", 30)            # the collectors are behind: stop adding to the pile (resumes by itself as ears are taken)
				return
			var t: Dictionary = _pick_plant(b)
			if t.is_empty():
				_idle(b, "depleted", 30)
				return
			b["tgt"] = int(t["uid"])
			b["tgt_i"] = int(t["i"])
			res_plants[int(t["uid"])] = int(b["id"])
			b["st"] = "move"
			b["why"] = ""
			b["stuck"] = 0
			b["prog"] = 0
		"move":
			var inf: Dictionary = sim.world.info(an)
			var at: Vector2 = AreaGen.plant_pos(inf, int(b["tgt_i"]))
			if sim.world.is_cut(an, AreaGen.cell_of_plant(inf, int(b["tgt_i"]))):
				_release(b)
				b["st"] = "seek"
				return
			if _move(b, at, value("harvester", "move"), Defs.ROBOT_REACH):
				b["st"] = "swing"
				b["cd"] = Defs.robot_period("harvester", value("harvester", "speed"))
			elif int(b["stuck"]) >= Defs.ROBOT_STUCK_TICKS:
				_st(an)["recoveries"] += 1
				sim.emit({"t": "robot_recover", "role": "harvester", "pos": b["pos"], "why": "stuck"})
				(b["skip"] as Dictionary)[int(b["tgt"])] = sim.tick + Defs.ROBOT_SKIP_TICKS      # do not pick the same unreachable plant again at once
				_release(b)
				b["st"] = "seek"
		"swing":
			if int(b["cd"]) > 0:
				return
			_swing(b)


func _ground_count(an: String) -> int:
	var n: int = 0
	for d: Dictionary in sim.drops:
		if d["area"] == an:
			n += 1
	return n


func _pick_plant(b: Dictionary) -> Dictionary:
	var an: String = String(b["area"])
	var best: Dictionary = {}
	var best_d: float = INF
	for p: Dictionary in sim.world.plants_near(an, b["pos"], Defs.ROBOT_SEARCH):
		if p["cut"] or res_plants.has(int(p["uid"])) or _skipped(b, int(p["uid"])):
			continue
		var d: float = (p["pos"] as Vector2).distance_to(b["pos"])
		if d < best_d - 0.000001 or (absf(d - best_d) <= 0.000001 and int(p["i"]) < int(best["i"])):
			best = p
			best_d = d
	if best.is_empty():
		var f: Dictionary = sim.world.first_uncut(an)           # nothing near: the area's first standing plant that nobody has reserved
		if not f.is_empty() and not res_plants.has(int(f["uid"])):
			best = f
	return best


func _swing(b: Dictionary) -> void:
	var an: String = String(b["area"])
	var inf: Dictionary = sim.world.info(an)
	var dmg: int = int(value("harvester", "damage"))
	var amount: int = int(value("harvester", "amount"))
	var targets: Array = []
	targets.append({"i": int(b["tgt_i"]), "uid": int(b["tgt"])})
	if amount > 1:
		for p: Dictionary in sim.world.plants_near(an, b["pos"], Defs.ROBOT_REACH + 0.4):
			if targets.size() >= amount:
				break
			if p["cut"] or res_plants.has(int(p["uid"])) or int(p["uid"]) == int(b["tgt"]):
				continue
			targets.append({"i": int(p["i"]), "uid": int(p["uid"])})
	var cut_main: bool = false
	for t: Dictionary in targets:
		if sim.damage_plant(an, int(t["i"]), dmg, "robot"):
			_st(an)["cut"] += 1
			if int(t["uid"]) == int(b["tgt"]):
				cut_main = true
	sim.emit({"t": "robot_swing", "role": "harvester", "pos": AreaGen.plant_pos(inf, int(b["tgt_i"])), "id": int(b["id"])})
	if cut_main or sim.world.is_cut(an, AreaGen.cell_of_plant(inf, int(b["tgt_i"]))):
		_release(b)
		b["st"] = "seek"
	else:
		b["cd"] = Defs.robot_period("harvester", value("harvester", "speed"))     # the plant survived: another swing at the SAME plant


# ---- collector ---------------------------------------------------------------------------------------
func _collector(b: Dictionary) -> void:
	var an: String = String(b["area"])
	var storage: int = int(value("collector", "storage"))
	if int(b["cd"]) > 0:
		b["cd"] = int(b["cd"]) - 1
		if b["st"] == "idle" or b["st"] == "pick":
			return
	match String(b["st"]):
		"idle", "seek":
			if int(b["inv"]) >= storage:
				b["st"] = "to_depot"
				b["why"] = ""
				return
			var d: Dictionary = _pick_drop(b)
			if d.is_empty():
				if int(b["inv"]) > 0:
					b["st"] = "to_depot"            # a PARTIAL load: nothing left to collect, so deliver what is held
					b["why"] = ""
				else:
					_idle(b, "no_input", 30)
				return
			b["tgt"] = int(d["id"])
			res_drops[int(d["id"])] = int(b["id"])
			b["st"] = "move"
			b["why"] = ""
			b["stuck"] = 0
		"move":
			var d2: Dictionary = sim.drop_by_id(int(b["tgt"]))
			if d2.is_empty():
				_release(b)
				b["st"] = "seek"
				return
			if _move(b, d2["pos"], value("collector", "move"), value("collector", "range")):
				b["st"] = "pick"
				b["cd"] = Defs.robot_period("collector", value("collector", "speed"))
			elif int(b["stuck"]) >= Defs.ROBOT_STUCK_TICKS:
				_st(an)["recoveries"] += 1
				sim.emit({"t": "robot_recover", "role": "collector", "pos": b["pos"], "why": "stuck"})
				(b["skip"] as Dictionary)[int(b["tgt"])] = sim.tick + Defs.ROBOT_SKIP_TICKS
				_release(b)
				b["st"] = "seek"
		"pick":
			if int(b["cd"]) > 0:
				return
			var took: int = 0
			var want: int = int(value("collector", "amount"))
			var id0: int = int(b["tgt"])
			while took < want and int(b["inv"]) < storage:
				var dd: Dictionary = sim.drop_by_id(id0) if took == 0 else _near_free_drop(b)
				if dd.is_empty():
					break
				if sim.robot_take_drop(int(dd["id"])):
					b["inv"] = int(b["inv"]) + 1
					took += 1
					_st(an)["collected"] += 1
					sim.emit({"t": "robot_pick", "role": "collector", "pos": dd["pos"], "id": int(b["id"])})
				else:
					break
			_release(b)
			b["st"] = "seek"
		"to_depot":
			if _move(b, depot_site(an), value("collector", "move"), 0.9):
				var dp: Dictionary = depot_of(an)
				var room: int = maxi(Defs.DEPOT_LOOSE_MAX - int(dp["loose"]), 0)
				var put: int = mini(int(b["inv"]), room)
				dp["loose"] = int(dp["loose"]) + put
				b["inv"] = int(b["inv"]) - put
				if put > 0:
					dp["last"] = sim.tick
				if int(b["inv"]) > 0:
					_idle(b, "depot_full", 30)             # backpressure: it keeps what it holds and tries again; nothing is lost
				else:
					b["st"] = "seek"
					b["why"] = ""
			elif int(b["stuck"]) >= Defs.ROBOT_STUCK_TICKS:
				_st(an)["recoveries"] += 1
				b["stuck"] = 0
				b["pos"] = depot_site(an)                  # recovery: the robot is placed at the depot (a real, reachable place); its load is intact
				sim.emit({"t": "robot_recover", "role": "collector", "pos": b["pos"], "why": "stuck"})


## Is `id` on this robot's recent give-up list? (expired entries are forgotten as they are met)
func _skipped(b: Dictionary, id: int) -> bool:
	var sk: Dictionary = b["skip"]
	if not sk.has(id):
		return false
	if sim.tick >= int(sk[id]):
		sk.erase(id)
		return false
	return true


func _pick_drop(b: Dictionary) -> Dictionary:
	var an: String = String(b["area"])
	var best: Dictionary = {}
	var best_d: float = INF
	for d: Dictionary in sim.drops:
		if d["area"] != an or res_drops.has(int(d["id"])) or _skipped(b, int(d["id"])):
			continue
		var dist: float = (d["pos"] as Vector2).distance_to(b["pos"])
		if dist < best_d - 0.000001:
			best = d
			best_d = dist
	return best


func _near_free_drop(b: Dictionary) -> Dictionary:
	var an: String = String(b["area"])
	var best: Dictionary = {}
	var best_d: float = INF
	var r: float = value("collector", "range")
	for d: Dictionary in sim.drops:
		if d["area"] != an or res_drops.has(int(d["id"])):
			continue
		var dist: float = (d["pos"] as Vector2).distance_to(b["pos"])
		if dist <= r and dist < best_d:
			best = d
			best_d = dist
	return best


# ---- hauler ------------------------------------------------------------------------------------------
func _hauler(b: Dictionary) -> void:
	var an: String = String(b["area"])
	if int(b["cd"]) > 0:
		b["cd"] = int(b["cd"]) - 1
		if b["st"] == "idle" or b["st"] == "load":
			return
	var P: Dictionary = Defs.PROCESSOR
	match String(b["st"]):
		"idle", "seek":
			if int(b["inv"]) + int(b["pop"]) + int(b["sea"]) > 0:
				b["st"] = "to_sell"                     # a hauler that still holds goods (a refused sale) goes back to sell them: never idle with a load
				b["why"] = ""
				return
			var dp: Dictionary = depot_of(an)
			var q: Dictionary = sim.processor_of(an)
			var products: int = int(q["sea"]) + (int(q["pop"]) if (not sim.seasoning_on() or int(q["pop"]) >= int(P["cap_pop"])) else 0)
			if (dp["crates"] as Array).is_empty():
				if sim.processor_active() and products >= Defs.HAULER_FETCH_MIN:
					b["st"] = "to_machine"                  # nothing to carry, but the machine has products waiting: fetch them
					b["why"] = ""
					b["stuck"] = 0
					return
				_idle(b, "no_input", 30)
				return
			if _move(b, depot_site(an), value("hauler", "move"), 0.7):
				b["st"] = "load"
				b["prog"] = 0
				b["why"] = ""
			elif int(b["stuck"]) >= Defs.ROBOT_STUCK_TICKS:
				b["pos"] = depot_site(an)
				b["stuck"] = 0
				_st(an)["recoveries"] += 1
		"load":
			var cap: int = int(value("hauler", "capacity"))
			var dp2: Dictionary = depot_of(an)
			var crates: Array = dp2["crates"]
			if (b["crates"] as Array).size() < cap and not crates.is_empty():
				b["inv"] = int(b["inv"]) + int(crates[0])
				(b["crates"] as Array).append(int(crates[0]))
				crates.remove_at(0)
				b["cd"] = Defs.robot_period("hauler", value("hauler", "loading"))
				sim.emit({"t": "robot_load", "role": "hauler", "pos": b["pos"], "id": int(b["id"])})
				return
			b["st"] = "to_machine" if (sim.processor_active() and _machine_room(an) > 0) else "to_sell"
			b["stuck"] = 0
		"to_machine":
			if _move(b, Defs.processor_site(an), value("hauler", "move"), 1.2):
				var q2: Dictionary = sim.processor_of(an)
				var room: int = int(P["cap_in"]) - int(q2["in"])
				var put: int = mini(room, int(b["inv"]))
				if put > 0:
					q2["in"] = int(q2["in"]) + put
					sim.deposited += put
					b["inv"] = int(b["inv"]) - put
					_st(an)["to_machine"] += put
					sim.emit({"t": "robot_unload", "role": "hauler", "pos": b["pos"], "n": put})
				# products: seasoned always; popcorn unless the seasoner wants it (the same rule the player's collection follows)
				var bag: int = Defs.HAULER_BAG - int(b["pop"]) - int(b["sea"])
				while bag > 0 and int(q2["sea"]) > 0:
					q2["sea"] = int(q2["sea"]) - 1
					b["sea"] = int(b["sea"]) + 1
					sim.coll_sea += 1
					bag -= 1
				while bag > 0 and int(q2["pop"]) > 0 and (not sim.seasoning_on() or int(q2["pop"]) >= int(P["cap_pop"])):
					q2["pop"] = int(q2["pop"]) - 1
					b["pop"] = int(b["pop"]) + 1
					sim.coll_pop += 1
					bag -= 1
				b["st"] = "to_sell"
				b["stuck"] = 0
			elif int(b["stuck"]) >= Defs.ROBOT_STUCK_TICKS:
				b["pos"] = Defs.processor_site(an) + Vector2(0.0, 1.0)
				b["stuck"] = 0
				_st(an)["recoveries"] += 1
		"to_sell":
			var sp: Vector2 = Defs.AREAS[an]["sell"]["pos"]
			if _move(b, sp, value("hauler", "move"), 1.5):
				if int(b["inv"]) + int(b["pop"]) + int(b["sea"]) > 0:
					var n_corn: int = int(b["inv"])
					var cents: int = sim.pay(n_corn, int(b["pop"]), int(b["sea"]), b["pos"], an)
					if cents < 0:
						_idle(b, "wallet_full", 60)         # the wallet cannot hold it: keep the goods, try again later (nothing lost)
						return
					_st(an)["sold_units"] += n_corn + int(b["pop"]) + int(b["sea"])
					_st(an)["delivered"] += n_corn
					sim.sold_pop += int(b["pop"])
					sim.sold_sea += int(b["sea"])
					b["inv"] = 0
					b["pop"] = 0
					b["sea"] = 0
					b["crates"] = []
				b["st"] = "seek"
			elif int(b["stuck"]) >= Defs.ROBOT_STUCK_TICKS:
				b["pos"] = Defs.AREAS[an]["sell"]["pos"] + Vector2(0.0, 1.0)
				b["stuck"] = 0
				_st(an)["recoveries"] += 1


func _machine_room(an: String) -> int:
	return int(Defs.PROCESSOR["cap_in"]) - int(sim.processor_of(an)["in"])


# ---- save / state ------------------------------------------------------------------------------------
func signature() -> Array:
	var out: Array = []
	for b: Dictionary in bots:
		out.append([b["id"], b["role"], b["st"], (b["skip"] as Dictionary).size(), int(round(float((b["pos"] as Vector2).x) * 1000.0)), int(round(float((b["pos"] as Vector2).y) * 1000.0)), b["tgt"], b["inv"], b["pop"], b["sea"], b["crates"], b["cd"]])
	for an in depot:
		out.append([an, depot[an]["loose"], depot[an]["crates"]])
	out.append(levels)
	return out
