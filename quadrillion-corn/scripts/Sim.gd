extends RefCounted
## The authoritative state of the game. No drawing, no input devices, no nodes:
## a headless test can play a whole session through it.
##
## Commands go in (`set_move`), `step()` advances one fixed tick, events come out
## (`drain_events`), and the views read plain accessors. Nothing outside this
## file writes to it.

const Defs = preload("res://scripts/Defs.gd")
const World = preload("res://scripts/World.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const Iso = preload("res://scripts/Iso.gd")
const Num = preload("res://scripts/Num.gd")
const Fmt = preload("res://scripts/Fmt.gd")
const Stats = preload("res://scripts/Stats.gd")
const Areas = preload("res://scripts/Areas.gd")
const Robots = preload("res://scripts/Robots.gd")
const Frontier = preload("res://scripts/Frontier.gd")

var tick: int = 0
var world: World = World.new()
var area: String = "tutorial"
var pos: Vector2 = Vector2.ZERO
## Where the player stood one tick ago. Presentation interpolates between this and
## `pos` (Main passes the fraction of a tick that has elapsed), so a 30 Hz simulation
## moves smoothly on a 60+ Hz display. Never part of a save or of the state hash.
var prev_pos: Vector2 = Vector2.ZERO
## Wall contact, for the debug window: the distance the collision took off the last
## move, and how many moves it has shortened (observation only).
var last_correction: float = 0.0
var corrections: int = 0
var facing_right: bool = true
var walked: float = 0.0   # world units travelled, drives the walk cycle
## Ledger fields the HUD reads. Nothing writes them until Step 08; they exist so the
## HUD binds to the simulation now and not to a stub of its own.
var money: int = 0                      # integer cents
var picked: Dictionary = {}             # area name -> corn picked up from it (credited once)
var carried: int = 0
var capacity: int = Defs.START_CAPACITY
var sold: int = 0                       # corn units sold, ever
var drops: Array = []                   # corn lying on the ground: {id, area, uid, pos}
var next_drop_id: int = 1
var banked: int = 0                     # tutorial only: corn that went straight into the bank (no basket, no money)
var key_awarded: bool = false           # the tutorial's key has been given (once, ever)
var has_key: bool = false               # held, not yet used on the gate
var gates_open: Dictionary = {}         # area -> true once its gate was unlocked
var completed: Dictionary = {}          # area -> true once the player has left it through its gate (never replayed)
var sell_cd: int = 0                    # ticks until the sell point may sell again (never saved)
var sales: int = 0                      # sale transactions this session (debug/metrics)
var blocked_ticks: int = 0              # ticks the basket has been full with an ear in reach (drives the sell hint)
var golden: int = 0                     # golden corn held: a SEPARATE inventory (no basket capacity, never sold, only spent on talents)
var golden_earned: int = 0              # golden corn ever granted (held + spent on active talents == earned: an invariant)
var golden_sources: Dictionary = {}     # provenance id -> true: "plant:<uid>", "milestone:<area>:<k>", "area:<name>" -- each pays exactly once
var migration_note: Dictionary = {}    # what the schema-10 golden migration did (empty if none)
var golden_robot_notes: int = 0        # golden units a robot found (bounded: a notice, never sound spam)
var golden_drops: Array = []            # golden ears lying on the ground: {id, area, uid, pos}
var legacy_converted: Array = []        # old talents turned into progression unlocks on load (Step 22 migration; disclosed in Debug)
var talents: Dictionary = {}            # learned talent ids
var sale_count: int = 0                 # sale transactions ever (the Critical Sale talent is counted on it: deterministic, no luck)
var deposited: int = 0                  # corn moved from the basket into processors (part of the corn ledger: picked = carried + sold + banked + deposited)
var proc: Dictionary = {}               # area -> {in, pop, sea, t1, t2}: the processor's buffers and stage progress (integers)
var held_pop: int = 0                   # popcorn / seasoned in the player's product bag (separate from the corn basket)
var held_sea: int = 0
var made_pop: int = 0                   # popcorn ever made / seasoned ever made / collected into the bag / sold (provenance counters)
var made_sea: int = 0
var coll_pop: int = 0
var coll_sea: int = 0
var sold_pop: int = 0
var sold_sea: int = 0
var proc_cd: int = 0
var frontier: Frontier = Frontier.new(self)   # the aggregated late game (Step 17): integer counters, never per-corn objects
var robots: Robots = Robots.new(self)    # the automation (Step 16): harvesters, collectors, haulers, depots (a RefCounted, not a node)
var cleared: Dictionary = {}            # area -> true once ALL its corn was picked up; its reward was granted then, exactly once
var keys: int = 0                       # keys granted by area rewards (the tutorial's own key is has_key)
var unlocks: Dictionary = {}            # golden / robot / ... reward ids granted (later steps read them)
var pad_cd: int = 0                     # ticks before a travel pad may fire again (never saved)
var idle_ticks: int = 0                 # ticks without progress (a hit, a pickup, a gate): drives the 20 s hint (never saved)
var hp_left: Dictionary = {}            # plant uid -> HP left, ONLY for plants that were hit but not yet cut (sparse, saved)
## Transient scheduler state (never saved: a load starts both schedulers fresh).
var auto_work: bool = true             # the two schedulers run; only a labelled test fixture turns this off (never saved)
var harvest_cd: int = 0
var pickup_cd: int = 0
var _swing: Dictionary = {}             # a swing in flight: {i, uid, due, pos}
var harvest_target: int = -1            # plant id the swing/next swing aims at (stable while valid)
var pickup_target: int = -1             # drop id
var basket_blocked: bool = false        # an ear is in reach but the basket is full
var _full_notice: int = 0
## Counters for the debug window and the tests (observation only).
var hits: int = 0
var swings: int = 0
var whiffs: int = 0
var pickups_auto: int = 0
var _drop_cells: Dictionary = {}        # Vector2i cell -> Array of drop ids lying in it: pickup never scans every ear
var levels: Array = [0, 0, 0, 0, 0, 0, 0, 0]   # one per Defs.UPGRADES entry (Stats.gd turns a level into a value)
var mods: Dictionary = {}               # stat id -> additive modifier from equipped tools (and, Step 15, talents): rebuilt by _apply_levels
var owned: Dictionary = {}              # tool id -> true: every tool ever bought (never lost by equipping another)
var equipped: Dictionary = {"harvest": "hand", "pickup": "hand"}   # slot -> tool id or "hand"
var purchases: int = 0                  # upgrades bought this session (debug/metrics)
var wasted_damage: int = 0              # damage beyond a plant's HP: discarded on purpose, never banked (debug/metrics)
var _move: Vector2 = Vector2.ZERO
var _events: Array = []
var _since_step: float = 0.0


func _init() -> void:
	enter_area("tutorial")


## Puts the player at an area's start. (Area transitions arrive in Step 13.)
func enter_area(name: String) -> void:
	area = name
	pos = Defs.AREAS[name]["start"]
	prev_pos = pos                # an explicit transition: no interpolation across it
	_move = Vector2.ZERO
	_swing = {}
	harvest_target = -1
	pickup_target = -1
	pad_cd = 30                   # arriving never bounces straight back through a pad
	_apply_levels()               # a local bonus follows the area the player is in


## `dir` is a screen direction; its length is the analog strength, clamped to 1
## so a diagonal is never faster than a straight line.
func set_move(dir: Vector2) -> void:
	_move = dir.limit_length(1.0)


func step() -> void:
	tick += 1
	prev_pos = pos
	if _move != Vector2.ZERO:
		# The stick is a SCREEN direction (up = away from the camera) and the speed
		# is constant on screen, so a thumb pushed up and a thumb pushed right
		# cover the same number of pixels per second. The step is turned into world
		# units through the camera's inverse (the world is rotated and squashed).
		Iso.load_spec()
		var step: Vector2 = Iso.to_world(_move * (float(stat("move_speed")) * Iso.px_per_unit * Defs.TICK))
		var before: Vector2 = pos
		pos = world.slide(area, pos, step, Defs.PLAYER_RADIUS, bool(gates_open.get(area, false)))
		var moved: float = pos.distance_to(before)
		last_correction = step.length() - moved
		if last_correction > 0.0005:
			corrections += 1
		walked += moved
		_since_step += moved
		if _since_step >= Defs.FOOTFALL_UNITS:
			_since_step -= Defs.FOOTFALL_UNITS      # keep the remainder: no distance is lost
			emit({"t": "step", "pos": pos})
		if absf(_move.x) > 0.05:
			facing_right = _move.x > 0.0
	_run_harvest()
	_run_pickup()
	_run_golden_pickup()
	_run_magnet()
	_run_processors()
	robots.step()
	frontier.step()
	_run_gate()
	_run_pads()
	_run_sell()
	idle_ticks += 1
	blocked_ticks = blocked_ticks + 1 if basket_blocked else 0


# --- the ledger: planted -> dropped -> held -> sold ---------------------------------------------
## Each corn is exactly one of: still planted, lying on the ground, in the basket,
## or sold. These are the only operations that move it, each is integer-checked,
## each happens once, and `check_invariants` states what must always be true.
## (WHEN they happen -- the auto-harvest and auto-pickup schedulers -- is Step 08.)

## Cuts plant `i` of the current area: it becomes a stump and one real ear lands on
## the ground. False if there is no such plant or it was already cut.
func cut_plant(i: int, an: String = "") -> bool:
	var area: String = self.area if an == "" else an      # robots cut plants in any area; the player's call means the current one
	if not world.cut_plant(area, i):
		return false
	var inf: Dictionary = world.info(area)
	var at: Vector2 = AreaGen.plant_pos(inf, i)
	var uid: int = AreaGen.uid(int(inf["id"]), i)
	hp_left.erase(uid)             # a cut plant has no HP record (whoever cut it)
	# The ear lands beside its plant, but never where the player cannot stand: a plant
	# at the edge of a fenced area would otherwise drop its ear in or behind the fence,
	# and the last corn of an area must always be recoverable (#185). The ear is the same
	# real ear, nothing is created or lost by moving it.
	var b: Rect2 = world.bounds(area)
	var lo: Vector2 = b.position + Vector2(Defs.PLAYER_RADIUS + 0.001, Defs.PLAYER_RADIUS + 0.001)
	var hi: Vector2 = b.end - Vector2(Defs.PLAYER_RADIUS + 0.001, Defs.PLAYER_RADIUS + 0.001)
	var landed := Vector2(clampf(at.x + 0.18, lo.x, hi.x), clampf(at.y + 0.22, lo.y, hi.y))
	var ear_id: int = next_drop_id
	_add_drop({"id": ear_id, "area": area, "uid": uid, "pos": landed})
	next_drop_id += 1
	if AreaGen.is_golden(inf, i) and not golden_sources.has("plant:%d" % uid):
		# the golden ear is a BONUS beside the normal one: area accounting (cut/picked/capacity) never sees it
		golden_drops.append({"id": next_drop_id, "area": area, "uid": uid, "pos": landed + Vector2(-0.14, -0.12)})
		if an != "":
			# a robot cut it: the robot collects the same single unit at once (it is never lost off screen); one bounded notice
			golden_drops.pop_back()
			if _grant_golden("plant:%d" % uid, 1):
				golden_robot_notes = mini(golden_robot_notes + 1, 15)
				emit({"t": "golden_found_by_robot", "area": area, "uid": uid})
			emit({"t": "drop", "pos": at, "uid": uid, "id": ear_id, "ear": landed, "area": area})
			return true
		emit({"t": "golden_drop", "pos": at, "uid": uid, "id": next_drop_id, "ear": landed + Vector2(-0.14, -0.12), "area": area})
		next_drop_id += 1
	emit({"t": "drop", "pos": at, "uid": uid, "id": ear_id, "ear": landed, "area": area})
	return true


## Picks the ear `drop_id` up. False (and the ear stays where it is) if there is no
## such ear or the basket is full: nothing is deleted, nothing teleports.
func pick_up(drop_id: int) -> bool:
	if carried >= capacity:
		return false
	var d: Dictionary = _take_drop(drop_id)
	if d.is_empty():
		return false
	carried += 1
	idle_ticks = 0
	picked[d["area"]] = int(picked.get(d["area"], 0)) + 1   # credited to the area it grew in, once
	emit({"t": "pickup", "pos": d["pos"], "n": 1, "id": drop_id, "area": d["area"], "tool": String(equipped["pickup"]), "from": pos})
	_check_key()
	_check_cleared(String(d["area"]))
	return true


## One robot swing's damage to ONE plant of area `an` (the same HP rules as the player's hit, no talents). True if the plant was cut.
func damage_plant(an: String, i: int, dmg: int, who: String) -> bool:
	var inf: Dictionary = world.info(an)
	if world.is_cut(an, AreaGen.cell_of_plant(inf, i)):
		return false
	var uid: int = AreaGen.uid(int(inf["id"]), i)
	var at: Vector2 = AreaGen.plant_pos(inf, i)
	var left: int = hp_of(uid, an) - dmg
	if left < 0:
		wasted_damage += -left
	if an == area:
		emit({"t": "hit", "pos": at, "uid": uid, "variant": AreaGen.stable_hash(int(inf["seed"]), i + 77) % 3, "hp": maxi(left, 0), "max": int(Defs.AREAS[an]["hp"]), "dmg": dmg, "by": who})
	if left > 0:
		hp_left[uid] = left
		return false
	hp_left.erase(uid)
	cut_plant(i, an)
	return true


## A robot collector takes an ear: the same ledger move as the player's pickup (the area's picked count rises once), but the ear goes
## into the ROBOT's storage, which the caller increments. False if the ear is gone.
func robot_take_drop(drop_id: int) -> bool:
	var d: Dictionary = _take_drop(drop_id)
	if d.is_empty():
		return false
	picked[d["area"]] = int(picked.get(d["area"], 0)) + 1
	if d["area"] == area:
		emit({"t": "pickup", "pos": d["pos"], "n": 1, "id": drop_id, "area": d["area"], "tool": "robot", "from": d["pos"]})
	_check_cleared(String(d["area"]))
	return true


## The tutorial's version of picking up (Defs.TUTORIAL "auto_bank", a reversible draft
## answer to the 10-capacity / no-house softlock): the ear is banked at once. It still
## counts as picked up for its area exactly once, it never uses basket room and it never
## becomes money.
func bank(drop_id: int) -> bool:
	var d: Dictionary = _take_drop(drop_id)
	if d.is_empty():
		return false
	banked += 1
	idle_ticks = 0
	picked[d["area"]] = int(picked.get(d["area"], 0)) + 1
	emit({"t": "pickup", "pos": d["pos"], "n": 1, "id": drop_id, "area": d["area"], "banked": true, "tool": String(equipped["pickup"]), "from": pos})
	_check_key()
	_check_cleared(String(d["area"]))
	return true


func _add_drop(d: Dictionary) -> void:
	drops.append(d)
	var c: Vector2i = _cell_of(d["pos"])
	if _drop_cells.has(c):
		_drop_cells[c].append(int(d["id"]))
	else:
		_drop_cells[c] = [int(d["id"])]


## Removes an ear from the ground (and the spatial index) and returns it, or {}.
func _take_drop(drop_id: int) -> Dictionary:
	for k in drops.size():
		if int(drops[k]["id"]) == drop_id:
			var d: Dictionary = drops[k]
			drops.remove_at(k)
			var c: Vector2i = _cell_of(d["pos"])
			if _drop_cells.has(c):
				_drop_cells[c].erase(drop_id)
				if (_drop_cells[c] as Array).is_empty():
					_drop_cells.erase(c)
			return d
	return {}


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x)), int(floor(p.y)))


func _rebuild_drop_index() -> void:
	_drop_cells.clear()
	for d: Dictionary in drops:
		var c: Vector2i = _cell_of(d["pos"])
		if _drop_cells.has(c):
			_drop_cells[c].append(int(d["id"]))
		else:
			_drop_cells[c] = [int(d["id"])]


## The ear a pickup would take: the nearest in reach (ties: lowest id), in the current
## area. Looks only at the cells the reach circle touches.
func nearest_drop(centre: Vector2, radius: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var lo: Vector2i = _cell_of(centre - Vector2(radius, radius))
	var hi: Vector2i = _cell_of(centre + Vector2(radius, radius))
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			if not _drop_cells.has(Vector2i(cx, cy)):
				continue
			for id: int in _drop_cells[Vector2i(cx, cy)]:
				var d: Dictionary = drop_by_id(id)
				if d.is_empty() or d["area"] != area or robots.is_drop_reserved(id):
					continue
				var dist: float = (d["pos"] as Vector2).distance_to(centre)
				if dist <= radius and (dist < best_d - 0.000001 or (absf(dist - best_d) <= 0.000001 and int(d["id"]) < int(best["id"]))):
					best = d
					best_d = dist
	return best


func drop_by_id(id: int) -> Dictionary:
	# drops are appended in id order, so a binary search is exact
	var lo: int = 0
	var hi: int = drops.size() - 1
	while lo <= hi:
		var mid: int = (lo + hi) / 2
		var v: int = int(drops[mid]["id"])
		if v == id:
			return drops[mid]
		if v < id:
			lo = mid + 1
		else:
			hi = mid - 1
	return {}


# --- the two schedulers ---------------------------------------------------------------------------
## Harvest: every HARVEST_PERIOD_TICKS, if an uncut plant is within reach, start a swing
## at the nearest (a target that stays valid is kept, so it is not changed mid-plant). The
## hit lands HARVEST_HIT_DELAY_TICKS later -- the contact moment the animation and the
## sound are tied to. Damage 1; at 0 the plant is cut and one real ear lands.
func hp_of(uid: int, an: String = "") -> int:
	return int(hp_left.get(uid, int(Defs.AREAS[area if an == "" else an]["hp"])))


## Awards the tutorial key: exactly once, only when EVERY tutorial plant has been PICKED UP.
func _check_key() -> void:
	if key_awarded:
		return
	var inf: Dictionary = Defs.AREAS["tutorial"]
	if int(picked.get("tutorial", 0)) >= int(inf["count"]):
		key_awarded = true
		has_key = true
		idle_ticks = 0
		emit({"t": "key", "pos": pos})
		cleared["tutorial"] = true


## An area is CLEARED when every one of its corn has been PICKED UP (not merely harvested, not merely sold). Clearing records
## it and grants its reward EXACTLY ONCE (`cleared` is saved and is the only record: re-entering, reloading or re-picking can
## never grant it again). The tutorial's own reward is its key (_check_key); here it only counts as cleared so farm_1 unlocks.
## Golden ears are collected the moment they are within pickup reach (they are rare; no cooldown, no capacity).
func _run_golden_pickup() -> void:
	if not auto_work or golden_drops.is_empty():
		return
	var reach: float = float(stat("pickup_range"))
	for k in range(golden_drops.size() - 1, -1, -1):
		var g: Dictionary = golden_drops[k]
		if g["area"] == area and (g["pos"] as Vector2).distance_to(pos) <= reach:
			golden_drops.remove_at(k)
			_grant_golden("plant:%d" % int(g["uid"]), 1)
			emit({"t": "golden_pickup", "pos": g["pos"], "id": g["id"], "uid": int(g["uid"]), "area": area})


## Grants golden corn for a provenance id, EXACTLY ONCE per id (a reload, a revisit or a second collector can never pay it twice).
func _grant_golden(source: String, n: int) -> bool:
	# Step 21: only catalog sources ("plant:<uid>" of a catalog plant, "frontier:<k>") and never more than the lifetime cap
	if golden_sources.has(source) or golden_sources.size() + n > int(Defs.GOLDEN["cap"]) or not (source.begins_with("plant:") or source.begins_with("frontier:")):
		return false
	golden_sources[source] = true
	golden += n
	golden_earned += n
	idle_ticks = 0
	return true


## Every catalog source id, in a fixed order (farm plants by area id, then the Frontier slots).
func catalog_ids() -> Array:
	var out: Array = []
	for aid in [1, 2, 3, 4]:
		for an in Defs.AREAS:
			if int(Defs.AREAS[an]["id"]) == aid:
				var inf: Dictionary = world.info(an)
				for i in AreaGen.golden_ids(inf):
					out.append("plant:%d" % AreaGen.uid(aid, int(i)))
	for k in range(int(Defs.GOLDEN["frontier"])):
		out.append("frontier:%d" % k)
	return out


## Schema 9 -> 10 migration: keep the credits the player had earned, but at most the lifetime cap, mapped DETERMINISTICALLY onto unique
## catalog slots (genuinely found catalog sources first, then the rest in catalog order). Talents are refunded -- never the Factory Key
## while it is learned (existing processors stay unlocked) -- until held >= 0. Surplus golden ears lying on the ground are dropped.
## `migration_note` states what happened (disclosed in Debug; the HUD shows the new count).
func cap_golden() -> void:
	var cat: Array = catalog_ids()
	var old_earned: int = golden_earned
	var old_held: int = golden
	var keep: Dictionary = {}
	for s in golden_sources.keys():
		if cat.has(s):
			keep[s] = true
	var target: int = mini(old_earned, int(Defs.GOLDEN["cap"]))
	for s in cat:
		if keep.size() >= target:
			break
		keep[s] = true
	var refunded: Array = []
	golden_sources = keep
	golden_earned = keep.size()
	var order: Array = ["finale", "parallel", "shockwave", "pop_mastery", "bottomless", "overclock", "chain", "critical", "magnet", "overkill"]
	while talent_spent() > golden_earned and not order.is_empty():
		var tid: String = order.pop_front()
		if talents.has(tid):
			talents.erase(tid)
			refunded.append(tid)
	golden = golden_earned - talent_spent()
	var kept_drops: Array = []
	for g: Dictionary in golden_drops:
		if cat.has("plant:%d" % int(g["uid"])) and not golden_sources.has("plant:%d" % int(g["uid"])):
			kept_drops.append(g)
	golden_drops = kept_drops
	migration_note = {"earned_before": old_earned, "held_before": old_held, "earned_after": golden_earned, "held_after": golden, "talents_refunded": refunded}


## Talents: learn (spends golden, needs every prerequisite) and forget (refunds exactly what was paid; refused while another learned talent
## needs it, or while the basket would hold more than the smaller capacity). `respec()` forgets ALL of them at once for free: the golden
## corn comes back to the held count, never more than was paid (held + spent == earned always).
## "factory" / "seasoning" are the popcorn line, no longer talents: learn() on them is the free legacy/fixture entry (no golden spent).
func can_learn(id: String) -> bool:
	var t: Dictionary = _talent(id)
	if t.is_empty() or talents.has(id) or golden < int(t["cost"]):
		return false
	for r in t["req"]:
		if not talents.has(String(r)):
			return false
	return true


func missing_req(id: String) -> Array:
	var out: Array = []
	for r in _talent(id).get("req", []):
		if not talents.has(String(r)):
			out.append(String(r))
	return out


func learn(id: String) -> bool:
	if id == "factory" or id == "seasoning":
		unlocks[id] = 1
		return true
	if not can_learn(id):
		return false
	golden -= int(_talent(id)["cost"])
	talents[id] = true
	_apply_levels()
	emit({"t": "talent", "id": id, "on": true})
	return true


func dependents_of(id: String) -> Array:
	var out: Array = []
	for t: Dictionary in Defs.TALENTS:
		if talents.has(t["id"]) and (t["req"] as Array).has(id):
			out.append(String(t["id"]))
	return out


func _basket_fits_without(ids: Array) -> bool:
	var keep: Dictionary = talents.duplicate()
	for i in ids:
		keep.erase(i)
	var old: Dictionary = talents
	talents = keep
	var cap: int = int(stat("carry_capacity")) + (Defs.DEEP_BASKET_BONUS if talents.has("bottomless") else 0)
	talents = old
	return carried <= cap


func forget(id: String) -> bool:
	var t: Dictionary = _talent(id)
	if t.is_empty() or not talents.has(id) or not dependents_of(id).is_empty():
		return false
	if not _basket_fits_without([id]):
		emit({"t": "talent_blocked", "id": id})
		return false
	talents.erase(id)
	golden += int(t["cost"])
	_apply_levels()
	emit({"t": "talent", "id": id, "on": false})
	return true


func respec() -> int:
	if talents.is_empty():
		return 0
	if not _basket_fits_without(talents.keys()):
		emit({"t": "talent_blocked", "id": "respec"})
		return -1
	var n: int = talent_spent()
	talents.clear()
	golden = golden_earned
	_apply_levels()
	emit({"t": "respec", "refunded": n})
	return n


func _talent(id: String) -> Dictionary:
	for t: Dictionary in Defs.TALENTS:
		if t["id"] == id:
			return t
	return {}


func talent_spent() -> int:
	var n: int = 0
	for id in talents:
		n += int(_talent(String(id)).get("cost", 0))
	return n


## Magnet (talent): ears and golden ears near the player drift toward them. Bounded per tick; positions stay real (saved).
func _run_magnet() -> void:
	if not auto_work or not talents.has("magnet"):
		return
	var moved: int = 0
	var lo: Vector2i = _cell_of(pos - Vector2(Defs.MAGNET_RANGE, Defs.MAGNET_RANGE))
	var hi: Vector2i = _cell_of(pos + Vector2(Defs.MAGNET_RANGE, Defs.MAGNET_RANGE))
	var todo: Array = []
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			if _drop_cells.has(Vector2i(cx, cy)):
				for id: int in _drop_cells[Vector2i(cx, cy)]:
					todo.append(id)
	todo.sort()
	for id: int in todo:
		if moved >= Defs.MAGNET_MAX_PER_TICK:
			break
		var d: Dictionary = drop_by_id(id)
		if d.is_empty() or d["area"] != area:
			continue
		var dist: float = (d["pos"] as Vector2).distance_to(pos)
		if dist > Defs.MAGNET_RANGE or dist < 0.45:
			continue
		var np: Vector2 = (d["pos"] as Vector2).move_toward(pos, Defs.MAGNET_STEP)
		_relocate_drop(d, np)
		moved += 1
	for g: Dictionary in golden_drops:
		if moved >= Defs.MAGNET_MAX_PER_TICK:
			break
		if g["area"] == area and (g["pos"] as Vector2).distance_to(pos) <= Defs.MAGNET_RANGE and (g["pos"] as Vector2).distance_to(pos) > 0.45:
			g["pos"] = (g["pos"] as Vector2).move_toward(pos, Defs.MAGNET_STEP)
			moved += 1


func _relocate_drop(d: Dictionary, np: Vector2) -> void:
	var c0: Vector2i = _cell_of(d["pos"])
	var c1: Vector2i = _cell_of(np)
	d["pos"] = np
	if c0 != c1:
		if _drop_cells.has(c0):
			_drop_cells[c0].erase(int(d["id"]))
			if (_drop_cells[c0] as Array).is_empty():
				_drop_cells.erase(c0)
		if _drop_cells.has(c1):
			_drop_cells[c1].append(int(d["id"]))
		else:
			_drop_cells[c1] = [int(d["id"])]


## One stage's time in ticks: the data value, x60% with Parallel Pans (never below 2 ticks).
func _stage_ticks(key: String) -> int:
	var n: int = int(Defs.PROCESSOR[key])
	if talents.has("parallel"):
		n = maxi(2, n * Defs.PARALLEL_PCT / 100)
	return n


func processor_of(an: String) -> Dictionary:
	if not proc.has(an):
		proc[an] = {"in": 0, "pop": 0, "sea": 0, "t1": 0, "t2": 0}
	return proc[an]


## The popcorn line opens with progression (Step 22), not golden corn: the factory once the first farm is left, the seasoning stage once the
## second one is. Saves that already owned them (the old Factory Key / Seasoning talents) keep them through `unlocks`.
func processor_active() -> bool:
	return unlocks.has("factory") or bool(completed.get("farm_1", false))


func seasoning_on() -> bool:
	return unlocks.has("seasoning") or bool(completed.get("farm_2", false))


## The processors (Step 15). Stages run in EVERY area at a fixed rate whether or not the player is there (the work is cheap and
## deterministic). Stage 1 turns one corn into one popcorn every `pop_ticks`; stage 2 (the Seasoning talent) turns one popcorn into one
## seasoned every `sea_ticks`. A full output buffer BLOCKS its stage (the progress is kept, nothing is lost) and it resumes the moment
## there is room: backpressure, not waste. The player interacts only by standing in range: corn goes in, products come out, one item
## per `xfer_ticks` so every transfer is seen. Seasoned is always collected; popcorn is collected unless the seasoning stage wants it
## (only the overflow when the popcorn buffer is full), so the seasoner gets first claim.
func _run_processors() -> void:
	if not processor_active():
		return
	var P: Dictionary = Defs.PROCESSOR
	for an in Defs.AREAS:
		if not Defs.AREAS[an].has("sell") or an == "tutorial" or an == "test_plot":
			continue
		var p: Dictionary = processor_of(an)
		if int(p["in"]) >= int(Defs.PROCESSOR["corn_per_popcorn"]) and int(p["pop"]) < int(P["cap_pop"]):
			p["t1"] = mini(int(p["t1"]) + 1, _stage_ticks("pop_ticks"))
			if int(p["t1"]) >= _stage_ticks("pop_ticks"):
				p["t1"] = 0
				p["in"] = int(p["in"]) - int(P["corn_per_popcorn"])
				p["pop"] = int(p["pop"]) + 1
				made_pop += 1
				if an == area:
					emit({"t": "proc_pop", "pos": Defs.processor_site(an), "stage": 1})
		elif int(p["in"]) < int(P["corn_per_popcorn"]):
			p["t1"] = 0
		if seasoning_on():
			if int(p["pop"]) >= int(P["popcorn_per_seasoned"]) and int(p["sea"]) < int(P["cap_sea"]):
				p["t2"] = mini(int(p["t2"]) + 1, _stage_ticks("sea_ticks"))
				if int(p["t2"]) >= _stage_ticks("sea_ticks"):
					p["t2"] = 0
					p["pop"] = int(p["pop"]) - int(P["popcorn_per_seasoned"])
					p["sea"] = int(p["sea"]) + 1
					made_sea += 1
					if an == area:
						emit({"t": "proc_pop", "pos": Defs.processor_site(an), "stage": 2})
			elif int(p["pop"]) < int(P["popcorn_per_seasoned"]):
				p["t2"] = 0
	if proc_cd > 0:
		proc_cd -= 1
		return
	if not auto_work or not Defs.AREAS[area].has("sell") or area == "tutorial" or area == "test_plot":
		return
	var site: Vector2 = Defs.processor_site(area)
	if pos.distance_to(site) > float(P["range"]):
		return
	var q: Dictionary = processor_of(area)
	if carried > 0 and int(q["in"]) < int(P["cap_in"]):
		carried -= 1
		deposited += 1
		q["in"] = int(q["in"]) + 1
		idle_ticks = 0
		blocked_ticks = 0
		proc_cd = int(P["xfer_ticks"])
		emit({"t": "proc_in", "pos": site, "from": pos})
		return
	if held_pop + held_sea >= int(P["hold_cap"]):
		return
	if int(q["sea"]) > 0:
		q["sea"] = int(q["sea"]) - 1
		held_sea += 1
		coll_sea += 1
		proc_cd = int(P["xfer_ticks"])
		emit({"t": "proc_out", "pos": site, "kind": "seasoned"})
		return
	if int(q["pop"]) > 0 and (not seasoning_on() or int(q["pop"]) >= int(P["cap_pop"])):
		q["pop"] = int(q["pop"]) - 1
		held_pop += 1
		coll_pop += 1
		proc_cd = int(P["xfer_ticks"])
		emit({"t": "proc_out", "pos": site, "kind": "popcorn"})


## The unit price of a product, in cents: a percent of the current corn price (integer, floored).
func product_cents(kind: String, unit_cents: int) -> int:
	var pct: int = int(Defs.PROCESSOR["popcorn_pct" if kind == "popcorn" else "seasoned_pct"])
	if talents.has("pop_mastery"):
		pct = pct * Defs.POP_MASTERY_PCT / 100
	return unit_cents * pct / 100


func _check_cleared(name: String) -> void:
	if cleared.has(name):
		return
	if int(picked.get(name, 0)) < int(Defs.AREAS[name]["count"]):
		return
	cleared[name] = true
	idle_ticks = 0
	var rw: Dictionary = Areas.reward_of(name)
	if name != "tutorial":
		var rw2: Dictionary = rw.duplicate()
		rw2["_area"] = name
		_grant(rw2)
		if String(rw2.get("kind", "")) == "tool":
			rw = {"kind": "tool", "id": rw2["id"], "new": bool(rw2.get("new", false))}      # what was given, not what the list says
	_apply_levels()
	emit({"t": "area_cleared", "area": name, "reward": rw, "pos": pos})


func _grant(rw: Dictionary) -> void:
	match String(rw.get("kind", "")):
		"key":
			keys += int(rw.get("n", 1))
		"tool":
			var id: String = String(rw["id"])
			if owned.has(id):
				for t2: Dictionary in Defs.TOOLS:           # a gift is not a thing the player has: then it is the next tool of the ladder (with all ten there is none left to give)
					if not owned.has(t2["id"]):
						id = String(t2["id"])
						break
			if tool_index(id) >= 0 and not owned.has(id):
				owned[id] = true                    # a gift: owned, and equipped if it beats what its slot holds
				rw["id"] = id
				rw["new"] = true
				var t: Dictionary = Defs.TOOLS[tool_index(id)]
				var cur: Dictionary = Stats.tool_of(String(equipped[t["slot"]]))
				if cur.is_empty() or int(t["tier"]) > int(cur["tier"]):
					equipped[t["slot"]] = id
		"golden":
			pass                                    # Step 21: no area reward pays golden corn any more (legacy data kind is inert)
		"robot":
			unlocks[String(rw["kind"])] = int(unlocks.get(String(rw["kind"]), 0)) + int(rw.get("n", 1))
		_:
			pass                                    # "bonus" is applied by _apply_levels from `cleared`


## Standing on an unlocked travel pad takes the player to its destination (the way back is always open). Arrival puts the
## player at the destination's start; there is no teleport anywhere else.
func _run_pads() -> void:
	if pad_cd > 0:
		pad_cd -= 1
		return
	var inf: Dictionary = Defs.AREAS[area]
	if not inf.has("pads"):
		return
	for pd: Dictionary in inf["pads"]:
		if pos.distance_to(pd["pos"]) <= float(pd["range"]) and pad_open(pd):
			var from: String = area
			enter_area(String(pd["to"]))
			idle_ticks = 0
			emit({"t": "area_change", "from": from, "to": area, "pad": true})
			return


func pad_open(pd: Dictionary) -> bool:
	return bool(pd.get("back", false)) or Areas.unlocked(String(pd["to"]), cleared)


## What is left of an area: standing plants, ears on the ground, and the first of them to go and get. Used for the "last
## corn" check and its recovery: if anything is left, this finds it.
func remaining(name: String) -> Dictionary:
	var left_plants: int = int(Defs.AREAS[name]["count"]) - int(world.cut_count.get(name, 0))
	var ears: int = 0
	for d: Dictionary in drops:
		if d["area"] == name:
			ears += 1
	return {"standing": left_plants, "ears": ears, "total": left_plants + ears}


func last_item(name: String) -> Dictionary:
	var best: Dictionary = {}
	var bd: float = INF
	for d: Dictionary in drops:
		if d["area"] == name:
			var dist: float = (d["pos"] as Vector2).distance_to(pos)
			if dist < bd:
				bd = dist
				best = {"kind": "ear", "pos": d["pos"], "id": d["id"]}
	if not best.is_empty():
		return best
	var p: Dictionary = world.first_uncut(name)
	return {} if p.is_empty() else {"kind": "plant", "pos": p["pos"], "uid": p["uid"]}


## FIXTURE ONLY (reached only through the ?qa=fixture bridge): marks all but `leave` plants of an area as harvested, collected and
## sold through the REAL ledger operations, so a test can play the last few corn of a 3,000-plant area for real.
func fixture_clear(name: String, leave: int) -> void:
	var inf: Dictionary = world.info(name)
	var n: int = int(inf["count"]) - leave
	var was: String = area
	area = name
	for i in n:
		if world.cut_plant(name, i):
			var uid: int = (int(inf["id"]) << 40) | i
			hp_left.erase(uid)
			sold += 1
			picked[name] = int(picked.get(name, 0)) + 1
	area = was
	_check_cleared(name)


## FIXTURE ONLY (labelled): the Frontier as if `n` catalog ears had already been harvested, collected and SOLD (through the same counters:
## cut = picked = sold_units = n, and the world's `sold`), so a late-game state can be tested without 10^9 simulated seconds.
func fixture_frontier(n: int) -> void:
	frontier.cut = n
	frontier.picked = n
	sold += n - frontier.sold_units
	frontier.sold_units = n
	frontier._regions()


## The gate answers the key and the player's feet, nothing else: holding the key and standing within reach of a locked
## gate opens it (and spends the key); an open gate with the player beyond its wall is the next area.
func _run_gate() -> void:
	if not Defs.AREAS[area].has("gate"):
		return
	var centre: Vector2 = world.gate_centre(area)
	if has_key and gate_locked(area) and pos.distance_to(centre) <= Defs.GATE_UNLOCK_RANGE:
		has_key = false
		gates_open[area] = true
		idle_ticks = 0
		emit({"t": "gate_open", "pos": centre, "area": area})
	if bool(gates_open.get(area, false)) and world.beyond_gate(area, pos):
		var to: String = String(Defs.AREAS[area].get("next", ""))
		if to != "" and Defs.AREAS.has(to):
			completed[area] = true
			var from: String = area
			enter_area(to)
			idle_ticks = 0
			emit({"t": "area_change", "from": from, "to": to})


## The next thing the player should do, only once they have gone HINT_AFTER_TICKS without progress. A ring in the world,
## no words. {} when no hint is due. Read-only (never changes the game).
func hint() -> Dictionary:
	var inf: Dictionary = Defs.AREAS[area]
	if inf.has("sell") and blocked_ticks >= Defs.HINT_AFTER_TICKS:
		return {"kind": "sell", "pos": inf["sell"]["pos"]}       # a full basket for 20 s: the seller is where the corn goes
	if not bool(inf.get("hints", false)) or idle_ticks < Defs.HINT_AFTER_TICKS:
		return {}
	if has_key and gate_locked(area):
		return {"kind": "gate", "pos": world.gate_centre(area)}
	if has_key or bool(gates_open.get(area, false)):
		return {"kind": "gate", "pos": world.gate_centre(area)}
	var best: Dictionary = {}
	var best_d: float = INF
	for d: Dictionary in drops:                      # ears first: they are the key's last steps
		if d["area"] == area:
			var dist: float = (d["pos"] as Vector2).distance_to(pos)
			if dist < best_d:
				best = {"kind": "ear", "pos": d["pos"]}
				best_d = dist
	if not best.is_empty():
		return best
	for r in [3.0, 8.0, 40.0]:
		for p: Dictionary in world.plants_near(area, pos, r):
			if not p["cut"]:
				return {"kind": "plant", "pos": p["pos"]}
	return {}


## Fixture switch: off cancels a swing in flight too, so a quiet world is really quiet.
func set_auto_work(on: bool) -> void:
	auto_work = on
	if not on:
		_swing = {}
		harvest_target = -1
		pickup_target = -1


func _run_harvest() -> void:
	if not auto_work:
		return
	if harvest_cd > 0:
		harvest_cd -= 1
	if not _swing.is_empty():
		if tick >= int(_swing["due"]):
			_land_hit()
		return
	if harvest_cd > 0:
		return
	var targets: Array = _choose_plants(int(stat("harvest_amount")))
	if targets.is_empty():
		harvest_target = -1
		return
	harvest_target = int(targets[0]["i"])
	harvest_cd = Stats.period_ticks(float(stat("harvest_speed")))
	swings += 1
	var ts: Array = []
	for t: Dictionary in targets:
		ts.append({"i": int(t["i"]), "uid": int(t["uid"]), "pos": t["pos"], "variant": int(t["variant"])})
	var pat: Dictionary = _pattern()
	var extra: float = _pattern_extra(pat)
	_swing = {"targets": ts, "due": tick + Defs.HARVEST_HIT_DELAY_TICKS, "extra": extra}
	emit({"t": "swing", "pos": targets[0]["pos"], "uid": int(targets[0]["uid"]), "from": pos, "n": ts.size(), "tool": String(equipped["harvest"]), "pattern": String(pat.get("kind", "poke")), "radius": float(pat.get("radius", 0.0)), "extra": extra})


## Up to `n` standing plants for one action: the plant already being worked on first (so a target is not changed
## mid-plant), then the nearest others (plants_near is nearest first, then by id: the choice is stable).
## Overkill: the excess damage hits up to OVERKILL_MAX_TARGETS standing plants within OVERKILL_RANGE of the cut one, each for the
## whole excess. A plant it kills spills NOTHING further (one level only), so a chain can never run away; whatever does not find a
## neighbour is discarded and counted like before.
func _overkill(at: Vector2, excess: int, source_uid: int) -> void:
	var hit: int = 0
	for q: Dictionary in world.plants_near(area, at, Defs.OVERKILL_RANGE):
		if hit >= Defs.OVERKILL_MAX_TARGETS:
			break
		if q["cut"] or int(q["uid"]) == source_uid:
			continue
		hit += 1
		var qu: int = int(q["uid"])
		var left: int = hp_of(qu) - excess
		emit({"t": "hit", "pos": q["pos"], "uid": qu, "variant": int(q["variant"]), "hp": maxi(left, 0), "max": int(Defs.AREAS[area]["hp"]), "dmg": excess, "spill": true})
		if left > 0:
			hp_left[qu] = left
		else:
			hp_left.erase(qu)
			cut_plant(int(q["i"]))
	if hit == 0:
		wasted_damage += excess


## Step 22: the manual-power talents, run once per landed swing. Each extra hit is a plain hit on a REAL standing plant (same HP rules,
## real ears), one level only (a plant killed here spills nothing further), at most a fixed number per swing: no chain can run away.
## Finale (every 20th swing) replaces Shockwave (every 8th) on a swing that is both.
func _talent_swing_fx(dmg: int, cut_at: Array) -> void:
	if talents.has("chain") and not cut_at.is_empty():
		var n: int = _extra_hits(cut_at[cut_at.size() - 1], Defs.CHAIN_RANGE, 1, dmg)
		if n > 0:
			emit({"t": "talent_fx", "kind": "chain", "pos": cut_at[cut_at.size() - 1], "n": n})
	if talents.has("finale") and swings % Defs.FINALE_EVERY == 0:
		var nf: int = _extra_hits(pos, float(stat("harvest_range")) * 1.5, Defs.FINALE_MAX_TARGETS, dmg * 2)
		emit({"t": "talent_fx", "kind": "finale", "pos": pos, "n": nf})
	elif talents.has("shockwave") and swings % Defs.SHOCK_EVERY == 0:
		var ns: int = _extra_hits(pos, float(stat("harvest_range")), Defs.SHOCK_MAX_TARGETS, dmg)
		emit({"t": "talent_fx", "kind": "shockwave", "pos": pos, "n": ns})


func _extra_hits(at: Vector2, rng: float, max_n: int, dmg: int) -> int:
	var hit: int = 0
	for q: Dictionary in world.plants_near(area, at, rng):
		if hit >= max_n:
			break
		if q["cut"] or robots.is_plant_reserved(int(q["uid"])):
			continue
		hit += 1
		var qu: int = int(q["uid"])
		var left: int = hp_of(qu) - dmg
		emit({"t": "hit", "pos": q["pos"], "uid": qu, "variant": int(q["variant"]), "hp": maxi(left, 0), "max": int(Defs.AREAS[area]["hp"]), "dmg": dmg, "spill": true})
		if left > 0:
			hp_left[qu] = left
		else:
			if left < 0:
				wasted_damage += -left
			hp_left.erase(qu)
			cut_plant(int(q["i"]))
	return hit


## The equipped harvest tool's footprint ({} for the hand).
func _pattern() -> Dictionary:
	return Stats.tool_of(String(equipped["harvest"])).get("pattern", {})


## How far beyond the player's harvest range a pattern may reach (the target check in _land_hit allows it).
func _pattern_extra(pat: Dictionary) -> float:
	match String(pat.get("kind", "")):
		"burst", "wave":
			return float(pat.get("radius", 0.0))
		"strike":
			return float(pat.get("spread", 0.0)) + float(pat.get("radius", 0.0))
		"line":
			return float(stat("harvest_range"))
	return 0.0


## Step 23: the plants of ONE action for the equipped tool. The first is always the plant being worked on (stable target); the rest are
## chosen by the footprint (burst/wave: a circle around it; line: a strip from the player through it; strike: a plus of five circles),
## real standing, unreserved plants only, each at most once, never more than `n` and PATTERN_MAX_TARGETS, in a stable order.
func _choose_plants(n: int) -> Array:
	var base: Array = _choose_nearest(n)
	var pat: Dictionary = _pattern()
	var kind: String = String(pat.get("kind", ""))
	if base.is_empty() or not ["burst", "wave", "line", "strike"].has(kind):
		return base
	var cap: int = mini(n, Defs.PATTERN_MAX_TARGETS)
	var prim: Dictionary = base[0]
	var out: Array = [prim]
	var seen: Dictionary = {int(prim["uid"]): true}
	var pools: Array = []
	match kind:
		"burst", "wave":
			pools.append(world.plants_near(area, prim["pos"], float(pat["radius"])))
		"strike":
			var sp: float = float(pat["spread"])
			for off in [Vector2.ZERO, Vector2(sp, 0.0), Vector2(-sp, 0.0), Vector2(0.0, sp), Vector2(0.0, -sp)]:
				pools.append(world.plants_near(area, (prim["pos"] as Vector2) + off, float(pat["radius"])))
		"line":
			var dir: Vector2 = ((prim["pos"] as Vector2) - pos)
			dir = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
			var length: float = float(stat("harvest_range")) * 2.0
			var strip: Array = []
			for q: Dictionary in world.plants_near(area, pos, length):
				var rel: Vector2 = (q["pos"] as Vector2) - pos
				var along: float = rel.dot(dir)
				if along >= 0.0 and absf(rel.cross(dir)) <= float(pat["width"]):
					strip.append(q)
			strip.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ((a["pos"] as Vector2) - pos).dot(dir) < ((b["pos"] as Vector2) - pos).dot(dir) or (((a["pos"] as Vector2) - pos).dot(dir) == ((b["pos"] as Vector2) - pos).dot(dir) and int(a["i"]) < int(b["i"])))
			pools.append(strip)
	for pool: Array in pools:
		for q: Dictionary in pool:
			if out.size() >= cap:
				return out
			if q["cut"] or seen.has(int(q["uid"])) or robots.is_plant_reserved(int(q["uid"])):
				continue
			seen[int(q["uid"])] = true
			out.append(q)
	return out


func _choose_nearest(n: int) -> Array:
	var out: Array = []
	var near: Array = world.plants_near(area, pos, float(stat("harvest_range")))
	for p: Dictionary in near:
		if not p["cut"] and int(p["i"]) == harvest_target:
			out.append(p)
			break
	for p: Dictionary in near:
		if out.size() >= n:
			break
		if p["cut"] or robots.is_plant_reserved(int(p["uid"])) or (not out.is_empty() and int(p["i"]) == int(out[0]["i"])):
			continue
		out.append(p)
	return out


func _land_hit() -> void:
	var sw: Dictionary = _swing
	_swing = {}
	var dmg: int = int(stat("harvest_damage"))
	var landed: int = 0
	var cut_at: Array = []                                   # where this swing cut a plant (Chain Harvest continues from the last one)
	for t: Dictionary in sw["targets"]:
		var uid: int = int(t["uid"])
		var i: int = int(t["i"])
		var at: Vector2 = t["pos"]
		if pos.distance_to(at) > float(stat("harvest_range")) + Defs.HARVEST_REACH_SLACK + float(sw.get("extra", 0.0)) or world.is_cut(area, AreaGen.cell_of_plant(world.info(area), i)):
			continue
		landed += 1
		hits += 1
		idle_ticks = 0
		var hp: int = hp_of(uid)
		var left: int = hp - dmg
		if left < 0:
			if talents.has("overkill"):
				_overkill(at, -left, uid)        # the talent turns the excess into damage on the neighbours (never recurses further)
			else:
				wasted_damage += -left          # damage beyond the plant's HP is discarded: no hidden bonus (design/PROGRESSION.md)
		emit({"t": "hit", "pos": at, "uid": uid, "variant": int(t["variant"]), "hp": maxi(left, 0), "max": int(Defs.AREAS[area]["hp"]), "dmg": dmg})
		if left > 0:
			hp_left[uid] = left
		else:
			hp_left.erase(uid)
			cut_plant(i)
			cut_at.append(at)
	if landed > 0 and not sw.has("ret"):
		_talent_swing_fx(dmg, cut_at)
	var pat: Dictionary = _pattern()
	if landed > 0 and not sw.has("ret") and String(pat.get("kind", "")) == "boomerang":
		# the return pass: the same targets (those still standing) are hit again a moment later on the way back; no new target is chosen
		_swing = {"targets": sw["targets"], "due": tick + int(pat.get("back_ticks", 9)), "extra": float(sw.get("extra", 0.0)), "ret": true}
		emit({"t": "boomerang_back", "pos": (sw["targets"][0]["pos"] as Vector2), "from": pos})
	if landed == 0 and not sw.has("ret"):
		whiffs += 1
		harvest_cd = mini(harvest_cd, 3)     # nothing was hit: look for a new target almost at once
		emit({"t": "whiff", "pos": sw["targets"][0]["pos"], "uid": int(sw["targets"][0]["uid"])})


## Pickup: every PICKUP_PERIOD_TICKS, take the nearest ear in reach. Independent of harvest.
## A full basket leaves the ear exactly where it is.
func _run_pickup() -> void:
	if not auto_work:
		return
	if pickup_cd > 0:
		pickup_cd -= 1
		return
	var reach: float = float(stat("pickup_range"))
	var d0: Dictionary = nearest_drop(pos, reach)
	if d0.is_empty():
		pickup_target = -1
		basket_blocked = false
		return
	pickup_target = int(d0["id"])
	var bank_here: bool = bool(Defs.AREAS[area]["auto_bank"])
	# one ACTION takes up to `pickup_amount` ears (each its own atomic transfer, nearest first), stopping at a full basket
	var took: int = 0
	var want: int = int(stat("pickup_amount"))
	while took < want:
		var d: Dictionary = nearest_drop(pos, reach)
		if d.is_empty():
			break
		if not bank_here and carried >= capacity:
			basket_blocked = true
			if took == 0 and tick >= _full_notice:
				_full_notice = tick + Defs.FULL_NOTICE_TICKS
				emit({"t": "full", "pos": pos})
			break
		basket_blocked = false
		if not (bank(int(d["id"])) if bank_here else pick_up(int(d["id"]))):
			break
		took += 1
		pickups_auto += 1
	if took > 0:
		pickup_cd = Stats.period_ticks(float(stat("pickup_speed")))


## Sells everything carried at `unit_cents` each. Returns the cents earned, or -1
## and changes nothing if the wallet could not hold it.
func sell(unit_cents: int = -1) -> int:
	if carried <= 0 and held_pop <= 0 and held_sea <= 0:
		return 0
	var cents: int = pay(carried, held_pop, held_sea, pos, area, unit_cents)
	if cents < 0:
		return -1
	sold_pop += held_pop
	sold_sea += held_sea
	carried = 0
	held_pop = 0
	held_sea = 0
	idle_ticks = 0
	blocked_ticks = 0
	return cents


## `q` whole sale transactions of `batch` raw ears each, paid in O(1) with EXACTLY the money q single `pay()` calls would give: the same
## unit price, and the critical sale (talent) on every 5th transaction counted by arithmetic. All-or-nothing (false and nothing changes if
## the wallet or the counters cannot hold it). The Frontier uses this; its equivalence to q real sales is a unit test.
func pay_batches(q: int, batch: int) -> bool:
	if q <= 0 or batch <= 0:
		return false
	var unit: int = int(stat("corn_price"))
	var crit_n: int = ((sale_count + q) / Defs.CRIT_EVERY - sale_count / Defs.CRIT_EVERY) if talents.has("critical") else 0
	var units: Dictionary = Num.mul(q, batch, Defs.TOTAL_CORN)
	if not units["ok"]:
		return false
	var base: Dictionary = Num.mul(int(units["v"]), unit, Defs.MONEY_MAX)
	var bonus: Dictionary = Num.mul(Num.mul(crit_n, batch, Defs.TOTAL_CORN)["v"], unit * (Defs.CRIT_MULT - 1), Defs.MONEY_MAX)
	if not base["ok"] or not bonus["ok"]:
		return false
	var gain: Dictionary = Num.add(int(base["v"]), int(bonus["v"]), Defs.MONEY_MAX)
	if not gain["ok"]:
		return false
	var wallet: Dictionary = Num.add(money, int(gain["v"]), Defs.MONEY_MAX)
	var total: Dictionary = Num.add(sold, int(units["v"]), Defs.TOTAL_CORN)
	if not wallet["ok"] or not total["ok"]:
		return false
	money = int(wallet["v"])
	sold = int(total["v"])
	sale_count += q
	return true


## Settles ONE sale transaction of `n_corn` raw ears, `n_pop` popcorn and `n_sea` seasoned at the sell crate of `an`: the player's sale
## and a hauler's delivery both come through here, so raw and processed goods, manual and automatic sales are priced identically and the
## critical sale (talent, every 5th transaction) multiplies the whole transaction exactly once. All-or-nothing: -1 and nothing changes if
## the wallet cannot hold it. The CALLER removes the goods it passed (and counts sold_pop / sold_sea); this moves only money and `sold`.
func pay(n_corn: int, n_pop: int, n_sea: int, at: Vector2, an: String, unit_cents: int = -1) -> int:
	if unit_cents < 0:
		unit_cents = int(stat("corn_price"))
	var crit: bool = talents.has("critical") and (sale_count + 1) % Defs.CRIT_EVERY == 0
	var mult: int = Defs.CRIT_MULT if crit else 1
	var value: Dictionary = {"ok": true, "v": 0}
	for part: Array in [[n_corn, unit_cents], [n_pop, product_cents("popcorn", unit_cents)], [n_sea, product_cents("seasoned", unit_cents)]]:
		var m: Dictionary = Num.mul(int(part[0]), int(part[1]) * mult, Defs.MONEY_MAX)
		if not m["ok"]:
			return -1
		value = Num.add(int(value["v"]), int(m["v"]), Defs.MONEY_MAX)
		if not value["ok"]:
			return -1
	var wallet: Dictionary = Num.add(money, int(value["v"]), Defs.MONEY_MAX)
	if not wallet["ok"]:
		return -1
	var total: Dictionary = Num.add(sold, n_corn, Defs.TOTAL_CORN)
	if not total["ok"]:
		return -1
	sale_count += 1
	money = int(wallet["v"])
	sold = int(total["v"])
	emit({"t": "sale", "pos": at, "text": Fmt.money(int(value["v"]), "en"), "n": n_corn, "pop": n_pop, "sea": n_sea, "cents": int(value["v"]), "unit": unit_cents, "crit": crit, "to": sell_point(an), "area": an})
	return int(value["v"])


# --- the upgrades ---------------------------------------------------------------------------------
## The value of a stat right now: its level's value plus any modifiers, clamped (Stats.gd).
func stat(id: String) -> Variant:
	return Stats.value(id, int(levels[Stats.index_of(id)]), mods)


func level_of(id: String) -> int:
	return int(levels[Stats.index_of(id)])


func upgrade_cost(i: int) -> int:
	return Stats.cost(Defs.UPGRADES[i]["id"], int(levels[i]))


func can_buy(i: int) -> bool:
	if i < 0 or i >= levels.size():
		return false
	var c: int = upgrade_cost(i)
	return c >= 0 and money >= c


## Buys one level of upgrade `i`. All or nothing: the wallet pays exactly the price and the level rises by one, or
## nothing changes. No confirmation (an ordinary purchase is never destructive). Maxed or unaffordable -> false.
func buy(i: int) -> bool:
	if not can_buy(i):
		return false
	var c: int = upgrade_cost(i)
	money -= c
	levels[i] = int(levels[i]) + 1
	purchases += 1
	_apply_levels()
	idle_ticks = 0
	emit({"t": "upgrade", "i": i, "id": Defs.UPGRADES[i]["id"], "level": int(levels[i]), "cost": c})
	return true


## Derived state that lives on the sim: the basket's size follows Carry Capacity.
func _apply_levels() -> void:
	mods = Stats.mods_of([equipped["harvest"], equipped["pickup"]])
	for a in cleared:                                   # permanent bonuses of cleared areas: global ones always, local ones only there
		var rw: Dictionary = Areas.reward_of(a)
		if rw.get("kind", "") == "bonus" and (rw["scope"] == "global" or a == area):
			mods[rw["stat"]] = mods.get(rw["stat"], 0) + rw["amount"]
	capacity = int(stat("carry_capacity")) + (Defs.DEEP_BASKET_BONUS if talents.has("bottomless") else 0)


# --- player equipment (two independent slots) ---------------------------------------------------------------
func tool_index(id: String) -> int:
	for i in Defs.TOOLS.size():
		if Defs.TOOLS[i]["id"] == id:
			return i
	return -1


func can_buy_tool(id: String) -> bool:
	var i: int = tool_index(id)
	return i >= 0 and not owned.has(id) and money >= int(Defs.TOOLS[i]["price"])


## Buys a tool: all or nothing (the wallet pays exactly its price, the tool is owned for good). It is equipped at once if
## it is a higher tier than what its slot holds (the old tool stays owned). It never touches the OTHER slot.
func buy_tool(id: String) -> bool:
	if not can_buy_tool(id):
		return false
	var t: Dictionary = Defs.TOOLS[tool_index(id)]
	money -= int(t["price"])
	owned[id] = true
	var cur: Dictionary = Stats.tool_of(String(equipped[t["slot"]]))
	var equip_now: bool = cur.is_empty() or int(t["tier"]) > int(cur["tier"])
	if equip_now:
		equipped[t["slot"]] = id
	_apply_levels()
	idle_ticks = 0
	emit({"t": "tool", "id": id, "slot": t["slot"], "price": int(t["price"]), "equipped": equip_now})
	return true


## Equips an OWNED tool into its own slot ("hand" unequips). Nothing else changes.
func equip(id: String) -> bool:
	if id == "hand":
		return false
	var i: int = tool_index(id)
	if i < 0 or not owned.has(id):
		return false
	var slot: String = Defs.TOOLS[i]["slot"]
	if equipped[slot] == id:
		return false
	equipped[slot] = id
	_apply_levels()
	emit({"t": "equip", "id": id, "slot": slot})
	return true


## Puts the hand back in a slot (the tool stays owned).
func unequip(slot: String) -> bool:
	if not equipped.has(slot) or equipped[slot] == "hand":
		return false
	equipped[slot] = "hand"
	_apply_levels()
	emit({"t": "equip", "id": "hand", "slot": slot})
	return true


## The one place an area sells (world position), or the player's feet if the area has none.
func sell_point(name: String = "") -> Vector2:
	var inf: Dictionary = Defs.AREAS[area if name == "" else name]
	return inf["sell"]["pos"] if inf.has("sell") else pos


## The seller: standing within range of the sell point with corn in the basket sells ALL of it, as one transaction
## (`sell`), at $1 a unit. Nothing else sells: not the tutorial's bank (it never enters the basket), not an empty basket.
## A sale that the wallet cannot hold is refused (the corn stays) and not retried every tick.
func _run_sell() -> void:
	if sell_cd > 0:
		sell_cd -= 1
		return
	var inf: Dictionary = Defs.AREAS[area]
	if not inf.has("sell") or (carried <= 0 and held_pop <= 0 and held_sea <= 0) or not auto_work:
		return
	if pos.distance_to(inf["sell"]["pos"]) > float(inf["sell"]["range"]):
		return
	var cents: int = sell()
	if cents > 0:
		sales += 1
		sell_cd = Defs.SELL_COOLDOWN_TICKS
	else:
		sell_cd = 60


## What must always be true. Empty means consistent. Tests run this after every
## operation and after every load.
var _inv_cache: Array = []
var _inv_tick: int = -1000

## The telemetry's view of the invariants: the full check (which recounts every cut plant: ~3.5 ms on a cleared farm, several times that in
## the browser) at most once a second, so observing the game does not slow it down. Tests and the sim's own checks call check_invariants().
func invariants_cached() -> Array:
	if tick - _inv_tick >= Defs.TICK_RATE or tick < _inv_tick:
		_inv_cache = check_invariants()
		_inv_tick = tick
	return _inv_cache


func check_invariants() -> Array:
	var bad: Array = []
	if money < 0 or money > Defs.MONEY_MAX:
		bad.append("money %d outside 0..MONEY_MAX" % money)
	if carried < 0 or carried > capacity:
		bad.append("carried %d outside 0..capacity %d" % [carried, capacity])
	if sold < 0 or sold > Defs.TOTAL_CORN:
		bad.append("sold %d outside 0..TOTAL_CORN" % sold)
	var cut_total: int = 0
	var picked_total: int = 0
	for name in Defs.AREAS:
		var n_cut: int = world.count_cut(name)
		cut_total += n_cut
		if n_cut != int(world.cut_count.get(name, 0)):
			bad.append("%s: cut tally %d != structure %d" % [name, int(world.cut_count.get(name, 0)), n_cut])
		if n_cut > int(Defs.AREAS[name]["count"]):
			bad.append("%s: more plants cut (%d) than were planted" % [name, n_cut])
		var p: int = int(picked.get(name, 0))
		picked_total += p
		if p > n_cut:
			bad.append("%s: picked %d > cut %d" % [name, p, n_cut])
	if banked < 0:
		bad.append("banked %d is negative" % banked)
	var rc: int = robots.corn_total()
	var sold_named: int = sold - frontier.sold_units
	if cut_total != drops.size() + carried + sold_named + banked + deposited + rc:
		bad.append("conservation: cut %d != on ground %d + carried %d + sold %d + banked %d + deposited %d + in automation %d" % [cut_total, drops.size(), carried, sold_named, banked, deposited, rc])
	if picked_total != carried + sold_named + banked + deposited + rc:
		bad.append("conservation: picked %d != carried %d + sold %d + banked %d + deposited %d + in automation %d" % [picked_total, carried, sold_named, banked, deposited, rc])
	# raw-equivalent conservation through the processors (1:1 ratios): nothing is created or destroyed, only moved between stages
	var b_in: int = 0
	var b_pop: int = 0
	var b_sea: int = 0
	for an in proc:
		var pr: Dictionary = proc[an]
		b_in += int(pr["in"])
		b_pop += int(pr["pop"])
		b_sea += int(pr["sea"])
		if int(pr["in"]) < 0 or int(pr["in"]) > int(Defs.PROCESSOR["cap_in"]) or int(pr["pop"]) < 0 or int(pr["pop"]) > int(Defs.PROCESSOR["cap_pop"]) or int(pr["sea"]) < 0 or int(pr["sea"]) > int(Defs.PROCESSOR["cap_sea"]):
			bad.append("%s: processor buffer outside its capacity" % an)
	if deposited != b_in + made_pop * int(Defs.PROCESSOR["corn_per_popcorn"]):
		bad.append("processors: deposited %d != in-buffers %d + popcorn made %d x ratio" % [deposited, b_in, made_pop])
	if made_pop != b_pop + coll_pop + made_sea * int(Defs.PROCESSOR["popcorn_per_seasoned"]):
		bad.append("processors: popcorn made %d != buffered %d + collected %d + seasoned %d" % [made_pop, b_pop, coll_pop, made_sea])
	if made_sea != b_sea + coll_sea:
		bad.append("processors: seasoned made %d != buffered %d + collected %d" % [made_sea, b_sea, coll_sea])
	if coll_pop != held_pop + sold_pop + robots.pop_total() or coll_sea != held_sea + sold_sea + robots.sea_total():
		bad.append("processors: collected products != held + sold")
	var fr: Frontier = frontier
	if fr.picked < 0 or fr.cut < fr.picked or fr.cut > Frontier.catalog_total() or fr.sold_units < 0 or fr.sold_units > fr.picked:
		bad.append("frontier: counters out of order (cut %d, picked %d, sold %d)" % [fr.cut, fr.picked, fr.sold_units])
	if fr.teams < 0 or fr.teams > int(Defs.FRONTIER["teams_max"]) or fr.fleet < 0 or fr.fleet > int(Defs.FRONTIER["fleet_max"]):
		bad.append("frontier: teams/fleet out of range")
	if fr.sold_units > sold:
		bad.append("frontier: sold more than the world sold")
	if fr.cleared_regions < 0 or fr.cleared_regions > Areas.region_count() - Areas.named_count():
		bad.append("frontier: impossible cleared region count")
	if fr.complete and fr.global_picked() < Areas.TOTAL:
		bad.append("frontier: marked complete before every ear was picked")
	if fr.global_picked() > Areas.TOTAL:
		bad.append("more corn picked than the world holds")
	for rb: Dictionary in robots.bots:
		if int(rb["inv"]) < 0 or int(rb["pop"]) < 0 or int(rb["sea"]) < 0 or not Defs.AREAS.has(rb["area"]):
			bad.append("robot %d has an impossible load" % int(rb["id"]))
		if rb["role"] == "collector" and int(rb["inv"]) > int(robots.value("collector", "storage")):
			bad.append("collector %d carries more than its storage" % int(rb["id"]))
		if int(rb["tgt"]) >= 0 and not (robots.res_plants.has(int(rb["tgt"])) or robots.res_drops.has(int(rb["tgt"]))):
			bad.append("robot %d targets %d without a reservation" % [int(rb["id"]), int(rb["tgt"])])
	for an2 in robots.depot:
		var dd: Dictionary = robots.depot[an2]
		if int(dd["loose"]) < 0 or int(dd["loose"]) > Defs.DEPOT_LOOSE_MAX or (dd["crates"] as Array).size() > Defs.DEPOT_MAX_CRATES:
			bad.append("%s: depot outside its capacity" % an2)
	if held_pop < 0 or held_sea < 0 or held_pop + held_sea > int(Defs.PROCESSOR["hold_cap"]):
		bad.append("product bag outside 0..hold_cap")
	for uid in hp_left:
		var idx: int = int(uid) & ((1 << 40) - 1)
		var an: String = Defs.area_name_of_uid(int(uid))
		if an == "" or idx >= int(Defs.AREAS[an]["count"]) or world.is_cut(an, AreaGen.cell_of_plant(world.info(an), idx)):
			bad.append("hp record for plant %d which is cut or does not exist" % int(uid))
		elif int(hp_left[uid]) < 1 or int(hp_left[uid]) >= int(Defs.AREAS[an]["hp"]):
			bad.append("hp record %d for plant %d is not a damaged plant" % [int(hp_left[uid]), int(uid)])
	for i in Defs.UPGRADES.size():
		if int(levels[i]) < 0 or int(levels[i]) > int(Defs.UPGRADES[i]["max_level"]):
			bad.append("upgrade %s at level %d outside 0..%d" % [Defs.UPGRADES[i]["id"], int(levels[i]), int(Defs.UPGRADES[i]["max_level"])])
	for slot in Defs.TOOL_SLOTS:
		var eq: String = String(equipped.get(slot, "hand"))
		if eq != "hand":
			var t: Dictionary = Stats.tool_of(eq)
			if t.is_empty() or t["slot"] != slot or not owned.has(eq):
				bad.append("slot %s holds %s which is not an owned %s tool" % [slot, eq, slot])
	for id in owned:
		if Stats.tool_of(String(id)).is_empty():
			bad.append("owned tool %s does not exist" % id)
	if golden < 0 or golden_earned < 0 or golden + talent_spent() != golden_earned:
		bad.append("golden corn: held %d + spent on talents %d != earned %d" % [golden, talent_spent(), golden_earned])
	for tid in talents:
		if _talent(String(tid)).is_empty():
			bad.append("talent %s does not exist" % tid)
		else:
			for r in _talent(String(tid))["req"]:
				if not talents.has(String(r)):
					bad.append("talent %s is learned without its prerequisite %s" % [tid, r])
	for g: Dictionary in golden_drops:
		if golden_sources.has("plant:%d" % int(g["uid"])):
			bad.append("a golden ear on the ground (plant %d) has already been paid" % int(g["uid"]))
	for a in cleared:
		if not Defs.AREAS.has(a) or int(picked.get(a, 0)) < int(Defs.AREAS[a]["count"]):
			bad.append("area %s is marked cleared but not all its corn was picked up" % a)
	for a in Defs.AREAS:
		if a != "test_plot" and int(picked.get(a, 0)) >= int(Defs.AREAS[a]["count"]) and not cleared.has(a):
			bad.append("area %s has all its corn picked up but is not cleared" % a)
	var tut_total: int = int(Defs.AREAS["tutorial"]["count"])
	if key_awarded != (int(picked.get("tutorial", 0)) >= tut_total):
		bad.append("key: awarded=%s but %d of %d tutorial corn picked" % [key_awarded, int(picked.get("tutorial", 0)), tut_total])
	if has_key and (not key_awarded or bool(gates_open.get("tutorial", false))):
		bad.append("key held although it was never awarded or was already used")
	if bool(gates_open.get("tutorial", false)) and (not key_awarded or has_key):
		bad.append("the tutorial gate is open without a spent key")
	if bool(completed.get("tutorial", false)) and (not bool(gates_open.get("tutorial", false)) or area == "tutorial"):
		bad.append("the tutorial is completed but its gate is shut or the player is back in it")
	var ids := {}
	for d: Dictionary in drops:
		if ids.has(d["id"]):
			bad.append("duplicate drop id %d" % d["id"])
		ids[d["id"]] = true
		if not Defs.AREAS.has(d["area"]):
			bad.append("drop %d in unknown area" % d["id"])
	return bad


## Takes over every piece of state from `other` (a loaded save or a fresh game) while
## this object stays the one everybody already holds.
func adopt(other: Object) -> void:
	tick = other.tick
	world = other.world
	area = other.area
	pos = other.pos
	prev_pos = pos                # load/reset is a discontinuity, never smoothed
	_move = Vector2.ZERO
	facing_right = other.facing_right
	walked = other.walked
	money = other.money
	picked = other.picked
	carried = other.carried
	capacity = other.capacity
	sold = other.sold
	drops = other.drops
	next_drop_id = other.next_drop_id
	banked = other.banked
	key_awarded = other.key_awarded
	has_key = other.has_key
	gates_open = other.gates_open
	completed = other.completed
	idle_ticks = 0
	hp_left = other.hp_left
	harvest_cd = 0
	pickup_cd = 0
	sell_cd = 0
	blocked_ticks = 0
	_swing = {}
	harvest_target = -1
	pickup_target = -1
	basket_blocked = false
	_rebuild_drop_index()
	levels = other.levels
	owned = other.owned
	equipped = other.equipped
	cleared = other.cleared
	keys = other.keys
	golden = other.golden
	frontier = other.frontier
	frontier.sim = self
	robots = other.robots
	robots.sim = self
	deposited = other.deposited
	proc = other.proc
	held_pop = other.held_pop
	held_sea = other.held_sea
	made_pop = other.made_pop
	made_sea = other.made_sea
	coll_pop = other.coll_pop
	coll_sea = other.coll_sea
	sold_pop = other.sold_pop
	sold_sea = other.sold_sea
	golden_earned = other.golden_earned
	golden_sources = other.golden_sources
	golden_drops = other.golden_drops
	talents = other.talents
	sale_count = other.sale_count
	unlocks = other.unlocks
	pad_cd = 30
	_apply_levels()
	_since_step = 0.0
	_events.clear()


## A brand new game.
func reset() -> void:
	adopt(load("res://scripts/Sim.gd").new())


## Plants an area started with (the HUD's total).
func area_total(name: String = "") -> int:
	return int(Defs.AREAS[area if name == "" else name]["count"])


func area_picked(name: String = "") -> int:
	return int(picked.get(area if name == "" else name, 0))


## The player's position `alpha` (0..1) of the way from the previous tick to this one.
func render_pos(alpha: float) -> Vector2:
	return prev_pos.lerp(pos, clampf(alpha, 0.0, 1.0))


## A gate is locked until its key has been used. Only the player's proximity with the key opens it.
func gate_locked(name: String = "") -> bool:
	var n: String = area if name == "" else name
	return Defs.AREAS[n].has("gate") and not bool(gates_open.get(n, false))


func seconds() -> float:
	return float(tick) * Defs.TICK


## The one way anything happens that the views and the speakers should answer:
## an event with a type `t` and, where it has a place, `pos` (world units). Events
## are facts about what the simulation already did; presentation reads them once
## and never writes back (Step 06: it never delays or duplicates state).
func emit(ev: Dictionary) -> void:
	ev["tick"] = tick
	_events.append(ev)


func drain_events() -> Array:
	var out: Array = _events
	_events = []
	return out


## A fingerprint of everything that matters, for determinism tests. Floats are
## quantised first so the number means "same state", not "same bit pattern".
func state_hash() -> int:
	return hash([tick, area, int(round(pos.x * 1000.0)), int(round(pos.y * 1000.0)), money, carried, sold, banked, picked, drops.size(), world.cut_count, levels, hp_left, key_awarded, has_key, gates_open, completed, owned, equipped, cleared, keys, unlocks, golden, golden_earned, talents, sale_count, golden_drops.size(), deposited, proc, held_pop, held_sea, made_pop, made_sea, coll_pop, coll_sea, sold_pop, sold_sea, robots.signature(), frontier.signature()])
