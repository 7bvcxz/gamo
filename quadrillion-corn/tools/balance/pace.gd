extends SceneTree
## #192: WHEN things happen, for a player who keeps playing. A bot walks, harvests, carries and sells through the simulation's own calls (it
## is given no money and no position) and spends what it earns by a fixed policy; the table is the game minute of each purchase that matters.
## A scripted bot is not a person: it never idles, never misses a full basket, and knows where the corn is. Read the ORDER and the RATIOS.
##   godot --headless --path . --script res://tools/balance/pace.gd -- [policy ...] [--hours 6] [--out file.json]
## Policies: tools    the next tool of the ladder as soon as it can be paid; in between, any card that costs at most a quarter of it
##           cheapest always the cheapest card on offer (Studio's route bot does this after its opening)
##           plain    as `tools`, but no talent is ever learned (is the game finished without them?)
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")
const Iso = preload("res://scripts/Iso.gd")

var sim: Sim
var policy: String
var seen: Dictionary
var order: Array
var last_pos: Vector2
var still: int
var side: int
var side_dir: Vector2
var spent: Dictionary
var income: Array
var manual: Dictionary


func _initialize() -> void:
	var pols: Array = []
	var hours: float = 6.0
	var out: String = ""
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		if args[i] == "--hours":
			i += 1
			hours = args[i].to_float()
		elif args[i] == "--out":
			i += 1
			out = args[i]
		else:
			pols.append(args[i])
		i += 1
	if pols.is_empty():
		pols = ["tools", "cheapest", "plain"]
	var all: Dictionary = {}
	for p: String in pols:
		all[p] = _play(p, int(hours * 3600.0 * 30.0))
	var keys: Array = []
	for p: String in pols:
		for k: String in all[p]["minutes"]:
			if not keys.has(k):
				keys.append(k)
	keys.sort_custom(func(a: String, b: String) -> bool: return float(all[pols[0]]["minutes"].get(a, 1e9)) < float(all[pols[0]]["minutes"].get(b, 1e9)))
	print("| moment (game minutes) | %s |" % " | ".join(PackedStringArray(pols)))
	print("|---%s|" % "|---".repeat(pols.size()))
	for k: String in keys:
		print("| %s | %s |" % [k, " | ".join(PackedStringArray(pols.map(func(p: String) -> String: return "%.1f" % float(all[p]["minutes"][k]) if all[p]["minutes"].has(k) else "never")))])
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(all, " "))
		f.close()
	quit(0)


func _at(k: String) -> void:
	if not seen.has(k):
		seen[k] = snappedf(float(sim.tick) / 1800.0, 0.1)


func _play(p: String, limit: int) -> Dictionary:
	sim = Sim.new()
	policy = p
	seen = {}
	spent = {}
	income = []
	manual = {}
	last_pos = sim.pos
	still = 0
	side = 0
	var t0: int = Time.get_ticks_msec()
	while sim.tick < limit and not bool(sim.frontier.complete):
		if sim.tick % 5 == 0:
			_spend()
		if sim.tick % 4 == 0:                      # a hand does not think thirty times a second, and it makes the run four times as fast
			sim.set_move(_stick(_want()))
		sim.step()
		for e: Dictionary in sim.drain_events():
			match e["t"]:
				"sale": _at("first sale")
				"golden_pickup", "golden_found_by_robot": _at("golden corn: first")
				"key": _at("key")
				"area_cleared": _at("cleared: " + String(e.get("area", sim.area)))
				"whiff": pass
		if sim.golden_earned >= int(Defs.GOLDEN["cap"]):
			_at("golden corn: all 15")
		if sim.tick % 9000 == 0:
			income.append([sim.tick / 1800, sim.money, sim.area, int(sim.area_picked())])
	if bool(sim.frontier.complete):
		_at("world complete")
	print("# %s: %.1f game hours in %.0f s, money %d, area %s, equipped %s" % [p, float(sim.tick) / 108000.0, float(Time.get_ticks_msec() - t0) / 1000.0, sim.money, sim.area, str(sim.equipped)])
	return {"minutes": seen, "spent_cents": spent, "every_5_min": income, "golden": sim.golden_earned, "bad": sim.check_invariants()}


# --- where to walk --------------------------------------------------------------------------------------------------------------

func _want() -> Vector2:
	var me: Vector2 = sim.pos
	var a: Dictionary = Defs.AREAS[sim.area]
	if sim.area == "tutorial":
		if bool(sim.key_awarded) or sim.area_picked() >= 100:
			if me.y > 1.2:
				return Vector2(6.0, -1.0) - me
			if absf(me.x - 6.0) > 0.5 and me.y > -2.4:
				return Vector2(6.0, me.y - 0.8) - me
			return Vector2(6.0, -6.5) - me
		return _field()
	for g: Dictionary in sim.golden_drops:
		if g["area"] == sim.area:
			return _round(g["pos"])
	if a.has("sell"):
		var near: bool = me.distance_to(sim.sell_point()) <= float(a["sell"]["range"]) - 0.2
		if sim.carried >= sim.capacity or (sim.carried > 0 and (near or sim.cleared.has(sim.area))):
			if near:
				return Vector2.ZERO
			return _round(sim.sell_point() + Vector2(0.3, 1.6))
	if sim.cleared.has(sim.area):
		return _onward()
	return _field()


## Stand while something is in reach, else the nearest ear, else the nearest plant.
func _field() -> Vector2:
	var me: Vector2 = sim.pos
	var room: bool = sim.area == "tutorial" or sim.carried < sim.capacity
	var pr: float = float(sim.stat("pickup_range"))
	var hr: float = float(sim.stat("harvest_range"))
	var ear: Dictionary = sim.nearest_drop(me, 9.0) if room else {}
	if not ear.is_empty() and me.distance_to(ear["pos"]) <= pr - 0.1:
		return Vector2.ZERO
	for r: float in [3.5, 8.0, 16.0, 40.0, 100.0]:
		for p: Dictionary in sim.world.plants_near(sim.area, me, r):
			if p["cut"] or sim.robots.is_plant_reserved(int(p["uid"])):
				continue
			var d: float = me.distance_to(p["pos"])
			if d <= hr - 0.1:
				return Vector2.ZERO
			if not ear.is_empty() and me.distance_to(ear["pos"]) <= d + 2.0:
				return _round(ear["pos"])
			return _round(p["pos"])
	if ear.is_empty() and room:
		ear = sim.nearest_drop(me, 200.0)
	return _round(ear["pos"]) if not ear.is_empty() else Vector2.ZERO


## The way to an open area that is not cleared yet, through the pads.
func _onward() -> Vector2:
	var from: Dictionary = {sim.area: ""}
	var queue: Array = [sim.area]
	while not queue.is_empty():
		var an: String = queue.pop_front()
		if an != sim.area and not sim.cleared.has(an):
			while from[an] != sim.area:
				an = from[an]
			for pd: Dictionary in Defs.AREAS[sim.area]["pads"]:
				if pd["to"] == an:
					return _round(pd["pos"])
		for pd: Dictionary in Defs.AREAS[an].get("pads", []):
			if not from.has(pd["to"]) and Defs.AREAS.has(pd["to"]) and sim.pad_open(pd):
				from[pd["to"]] = an
				queue.append(pd["to"])
	return Vector2.ZERO


## Round the props (house, crate) by the nearest corner.
func _round(target: Vector2) -> Vector2:
	var me: Vector2 = sim.pos
	if me.distance_to(target) < 0.15:
		return Vector2.ZERO
	for p: Dictionary in Defs.PROPS:
		if p.get("area", "") != sim.area:
			continue
		var r := Rect2(Vector2(p["pos"]) - Vector2(p["foot"]) * 0.5, p["foot"]).grow(0.65)
		if not _crosses(me, target, r):
			continue
		var g: Rect2 = r.grow(0.35)
		var best := Vector2.INF
		var cost: float = INF
		for c: Vector2 in [g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)]:
			if me.distance_to(c) < 0.3 or _crosses(me, c, r):
				continue
			var q: float = me.distance_to(c) + c.distance_to(target) + (100.0 if _crosses(c, target, r) else 0.0)
			if q < cost:
				cost = q
				best = c
		if best != Vector2.INF:
			return best - me
	return target - me


func _crosses(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var n: int = maxi(2, int(a.distance_to(b) / 0.2))
	for k in range(1, n):
		if r.has_point(a.lerp(b, float(k) / float(n))):
			return true
	return false


func _stick(d: Vector2) -> Vector2:
	var me: Vector2 = sim.pos
	if d.length() < 0.05:
		still = 0
		side = 0
		last_pos = me
		return Vector2.ZERO
	if side > 0:
		side -= 1
		d = side_dir
	elif me.distance_to(last_pos) < 0.016:
		still += 1
		if still >= 3:
			still = 0
			side = 5
			side_dir = Vector2(-d.y, d.x) if (sim.tick / 64) % 2 == 0 else Vector2(d.y, -d.x)
	else:
		still = 0
	last_pos = me
	return Iso.to_screen(d).normalized()


# --- what to buy ----------------------------------------------------------------------------------------------------------------

func _spend() -> void:
	if sim.area == "tutorial":
		return
	for _i in 40:
		if not _buy_one():
			return


func _buy_one() -> bool:
	if policy != "plain":
		for t: Dictionary in Defs.TALENTS:
			if sim.can_learn(t["id"]) and sim.learn(t["id"]):
				_at("first talent")
				return true
	var next: Dictionary = {}
	for t: Dictionary in Defs.TOOLS:
		if not sim.owned.has(t["id"]):
			next = t
			break
	var f: Object = sim.frontier
	if f.unlocked() and f.teams == 0:
		return _pay("frontier crew", int(f.team_cost()), func() -> bool: return f.buy_team())
	if policy != "cheapest" and not next.is_empty() and sim.can_buy_tool(next["id"]):
		return _pay("tool: " + String(next["id"]), int(next["price"]), func() -> bool: return sim.buy_tool(next["id"]))
	var cards: Array = []
	for i in Defs.UPGRADES.size():
		if sim.upgrade_cost(i) >= 0:
			cards.append(["upgrade", sim.upgrade_cost(i), func() -> bool: return sim.buy(i)])
	if sim.robots.available(sim.area) and not sim.cleared.has(sim.area):
		for role: String in Defs.ROBOTS:
			var hc: int = int(sim.robots.hire_cost(role, sim.area))
			if hc >= 0:
				cards.append(["robot", hc, func() -> bool: return sim.robots.hire(role)])
	for role: String in Defs.ROBOTS:
		if sim.robots.has_role(role):
			for u: Dictionary in Defs.ROBOTS[role]["ups"]:
				var uc: int = int(sim.robots.upgrade_cost(role, u["id"]))
				if uc >= 0:
					cards.append(["robot upgrade", uc, func() -> bool: return sim.robots.buy_upgrade(role, u["id"])])
	if f.unlocked():
		if int(f.team_cost()) >= 0:
			cards.append(["frontier crew", int(f.team_cost()), func() -> bool: return f.buy_team()])
		if int(f.fleet_cost()) >= 0:
			cards.append(["frontier fleet", int(f.fleet_cost()), func() -> bool: return f.buy_fleet()])
	if policy == "cheapest" and not next.is_empty():
		cards.append(["tool: " + String(next["id"]), int(next["price"]), func() -> bool: return sim.buy_tool(next["id"])])
	if cards.is_empty():
		return false
	cards.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	var c: Array = cards[0]
	if policy != "cheapest" and not next.is_empty() and int(c[1]) * 4 > int(next["price"]):
		return false                               # saving for the tool
	return _pay(c[0], c[1], c[2])


func _pay(what: String, cost: int, buy: Callable) -> bool:
	if cost < 0 or cost > sim.money:
		return false
	if not buy.call():
		return false
	spent[what] = int(spent.get(what, 0)) + cost
	_at("first " + what if not what.begins_with("tool") else what)
	return true
