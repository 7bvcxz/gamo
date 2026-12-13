extends RefCounted
## Step 17: the Frontier -- the aggregated late game. The catalog regions after the hand-made farms hold 10^12 - 20,500 ears in up to a
## million regions; nothing here (and nothing anywhere) touches a plant, a Node or a robot per corn. The Frontier is a conserved
## PIPELINE of integer counters worked by `teams` crews, each the robots' own three roles (harvester / collector / hauler, using the SAME
## upgrade levels as the robots in the farms) multiplied by a FLEET level (4^fleet robots per crew, in aggregate):
##
##       standing catalog corn --(harvest, rate H)--> ground --(collect, rate C)--> carried --(haul, rate T, in BATCHES)--> sold
##
## `cut`, `picked`, `sold_units` are the three monotonic counters (ground = cut - picked, carried = picked - sold_units), so the
## conservation is exact by construction: cut = ground + picked, picked = carried + sold. Each stage moves a whole number of units per
## tick from a milli-unit accumulator (rate x 1000 / 30), is limited by what the previous stage has made (no corn from nowhere) and by
## the next stage's buffer (backpressure: the crews slow down, nothing is lost). A sale is a whole number of BATCHES (a pallet); a batch
## is one sale transaction, and a stretch of q batches is paid in O(1) with exactly the money q single `pay()` calls would give (the
## critical sale lands on every 5th transaction, counted, not rolled). The last, partial batch is sold when the last corn is collected, so
## the end never waits for a pallet that cannot fill. Regions are prefix sums over the catalog (Areas.gd): "regions cleared" is computed
## from `picked`, never looped over, so a region id of 900,000 costs the same as 5. Rewards of the first regions are paid once by
## provenance id. Completion = every ear of the world (hand-made farms and catalog) picked up: it fires exactly once; whatever is still
## being carried is sold after it and reported separately. There is no offline accrual and no prestige.

const Defs = preload("res://scripts/Defs.gd")
const Areas = preload("res://scripts/Areas.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

var _ref: WeakRef = null
var sim:
	get:
		return _ref.get_ref() if _ref != null else null
	set(v):
		_ref = weakref(v) if v != null else null

var teams: int = 0
var fleet: int = 0
var cut: int = 0
var picked: int = 0
var sold_units: int = 0
var acc_h: int = 0                      # milli-units not yet turned into whole units, per stage
var acc_c: int = 0
var acc_t: int = 0
var cleared_regions: int = 0
var complete: bool = false
var batches: int = 0                    # sale transactions made by the Frontier
var completed_at_tick: int = -1


func _init(s = null) -> void:
	sim = s


# --- data ---------------------------------------------------------------------------------------------
static func catalog_total() -> int:
	return Areas.TOTAL - Areas.named_total()


func unlocked() -> bool:
	return sim.cleared.has(Defs.FRONTIER["unlock_area"])


func fleet_mult(f: int = -1) -> int:
	return int(pow(float(Defs.FRONTIER["fleet_base"]), float(fleet if f < 0 else f)))


func team_cost() -> int:
	if teams >= int(Defs.FRONTIER["teams_max"]):
		return -1
	return int(floor(float(Defs.FRONTIER["team_cost"]) * pow(float(Defs.FRONTIER["team_growth"]), float(teams))))


func fleet_cost() -> int:
	if fleet >= int(Defs.FRONTIER["fleet_max"]):
		return -1
	return int(floor(float(Defs.FRONTIER["fleet_cost"]) * pow(float(Defs.FRONTIER["fleet_growth"]), float(fleet))))


func buy_team() -> bool:
	var c: int = team_cost()
	if not unlocked() or c < 0 or sim.money < c:
		return false
	sim.money -= c
	teams += 1
	sim.emit({"t": "frontier_team", "n": teams})
	return true


func buy_fleet() -> bool:
	var c: int = fleet_cost()
	if not unlocked() or c < 0 or sim.money < c:
		return false
	sim.money -= c
	fleet += 1
	sim.emit({"t": "frontier_fleet", "n": fleet})
	return true


## The region the crews are working on and its plant HP (the catalog's HP rises with the region index).
func front_region() -> int:
	var i: int = Areas.region_of_corn(Areas.named_total() + cut)
	return i if i >= 0 else Areas.region_count() - 1


## Steady-state ears/s of ONE crew at the current robot levels, per stage. The formulas are the individual robots' own cycle times
## (swings per plant / swing rate + walking between plants; a pick run + the trip to the depot; a crate load + the trip), so the aggregate
## and the individual mode agree (tested against the real robots, not asserted).
func crew_rates() -> Dictionary:
	var R = sim.robots
	var hp: int = int(Areas.build(front_region())["hp"])
	var dmg: float = R.value("harvester", "damage")
	var swings: float = ceilf(float(hp) / maxf(dmg, 1.0))
	var h: float = R.value("harvester", "amount") / (swings / R.value("harvester", "speed") + float(Defs.FRONTIER["travel_per_plant"]) / R.value("harvester", "move"))
	var storage: float = R.value("collector", "storage")
	var trip: float = float(Defs.FRONTIER["trip_tiles"])
	var c: float = storage / (storage / (R.value("collector", "speed") * R.value("collector", "amount")) + 2.0 * trip / R.value("collector", "move"))
	var cap: float = R.value("hauler", "capacity")
	var t: float = cap * float(Defs.CRATE_SIZE) / (cap / R.value("hauler", "loading") + 2.0 * trip / R.value("hauler", "move"))
	return {"h": h, "c": c, "t": t}


## The crews' aggregate ears/s per stage: crews x fleet multiplier x the per-crew rate. The pipeline's throughput is the smallest.
func rates() -> Dictionary:
	var cr: Dictionary = crew_rates()
	var m: float = float(teams) * float(fleet_mult())
	return {"h": cr["h"] * m, "c": cr["c"] * m, "t": cr["t"] * m, "min": minf(cr["h"], minf(cr["c"], cr["t"])) * m}


var _rates_cache: Dictionary = {}
var _rates_tick: int = -100

## The rates, recomputed twice a second (they only change when a purchase or the front region's HP does): the per-tick loop stays O(1) cheap.
func _cached_rates() -> Dictionary:
	if _rates_cache.is_empty() or sim.tick - _rates_tick >= 15:
		_rates_cache = rates()
		_rates_tick = sim.tick
	return _rates_cache


func buffer() -> int:
	return maxi(int(Defs.FRONTIER["buf_per_team"]) * teams * fleet_mult(), int(Defs.FRONTIER["batch"]) * 2)


func ground() -> int:
	return cut - picked


func carried() -> int:
	return picked - sold_units


func global_picked() -> int:
	var n: int = picked
	for a in sim.picked:
		n += int(sim.picked[a])
	return n


## Estimated seconds to the end at the current throughput (-1 = no throughput); a straight division, labelled a draft estimate in the UI.
func eta_seconds() -> int:
	var r: float = float(rates()["min"])
	if r <= 0.0:
		return -1
	return int(float(catalog_total() - picked) / r)


# --- the loop -----------------------------------------------------------------------------------------
func step() -> void:
	if not unlocked() or teams <= 0:
		_finish_check()
		return
	var P: Dictionary = Defs.FRONTIER
	var batch: int = int(P["batch"])
	var r: Dictionary = _cached_rates()
	var per: float = 1000.0 / float(Defs.TICK_RATE)                 # milli-units added per tick = rate x 1000 / 30
	var m_h: int = int(r["h"] * per)
	var m_c: int = int(r["c"] * per)
	var m_t: int = int(r["t"] * per)
	var buf: int = buffer()
	var total: int = catalog_total()
	# 1) haul + sell: whole batches only (the partial last batch is sold when the end is reached)
	acc_t = mini(acc_t + m_t, m_t * 2 + batch * 1000)
	var q: int = mini(acc_t / (batch * 1000), carried() / batch)
	if q > 0:
		if sim.pay_batches(q, batch):
			acc_t -= q * batch * 1000
			sold_units += q * batch
			batches += q
		else:
			acc_t = 0                                               # the wallet cannot hold it: wait, keep the goods
	elif carried() > 0 and picked >= total and carried() < batch:
		if sim.pay_batches(1, carried()):
			sold_units += carried()
			batches += 1
	# 2) collect, limited by what is on the ground and by the carried buffer
	acc_c = mini(acc_c + m_c, m_c * 2 + 1000)
	var room_c: int = maxi(buf - carried(), 0)
	var n_c: int = mini(mini(acc_c / 1000, ground()), room_c)
	if n_c > 0:
		picked += n_c
		acc_c -= n_c * 1000
	# 3) harvest, limited by the corn that still stands and by the ground buffer
	acc_h = mini(acc_h + m_h, m_h * 2 + 1000)
	var room_h: int = maxi(buf - ground(), 0)
	var n_h: int = mini(mini(acc_h / 1000, total - cut), room_h)
	if n_h > 0:
		cut += n_h
		acc_h -= n_h * 1000
	_regions()
	_golden_slots()
	_finish_check()


## Regions cleared so far (a prefix count) and the golden reward of the first few, each paid once by provenance.
func _regions() -> void:
	var i: int = Areas.region_of_corn(Areas.named_total() + picked)
	var now: int = (i - Areas.named_count()) if i >= 0 else (Areas.region_count() - Areas.named_count())
	if now <= cleared_regions:
		return
	sim.emit({"t": "frontier_regions", "from": cleared_regions, "to": now})
	cleared_regions = now


## Step 21: the Frontier's golden units are fixed corn indices (slot k in the k-th equal part of the catalog corn). The ear with that
## index being picked up (the aggregate pickup count crossing it) pays frontier:<k> EXACTLY ONCE (idempotent by id, so a reload or a
## second crossing never repeats it; the grant is capped by the lifetime cap).
func golden_index(k: int) -> int:
	var n: int = int(Defs.GOLDEN["frontier"])
	var span: int = Areas.TOTAL - Areas.named_total()
	var lo: int = span / n * k
	return lo + AreaGen.stable_hash(int(Defs.GOLDEN["salt"]) + 99, k) % (span / n)


func _golden_slots() -> void:
	for k in range(int(Defs.GOLDEN["frontier"])):
		if picked > golden_index(k) and sim._grant_golden("frontier:%d" % k, 1):
			sim.emit({"t": "golden_pickup", "pos": sim.pos, "id": -1 - k, "uid": -1 - k, "area": "frontier", "frontier": k})


## The world is complete when EVERY ear -- the hand-made farms and the catalog -- has been picked up. Exactly once; the carried
## remainder is sold after it (and counted separately in the report).
func _finish_check() -> void:
	if complete:
		return
	if global_picked() >= Areas.TOTAL:
		complete = true
		completed_at_tick = sim.tick
		sim.emit({"t": "world_complete", "carried": carried()})


func signature() -> Array:
	return [teams, fleet, cut, picked, sold_units, acc_h, acc_c, acc_t, cleared_regions, complete, batches]
