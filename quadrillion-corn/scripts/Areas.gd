extends RefCounted
## The area catalog: every finite region of the world, from the tutorial to the last one, WITHOUT materializing them.
##
## The world holds exactly TOTAL = 10^12 corn, tutorial included. Regions 0..4 are the hand-made ones (Defs.AREAS: the
## tutorial 100, then 3,000 / 5,000 / 5,500 / 7,000). Every region after them is described by a compact capacity
## SCHEDULE: groups of `n` regions with the same capacity, and a last group plus a final remainder region that make the sum
## come out to exactly TOTAL (prefix sums over the groups, never over regions). Nothing here allocates per region.
##
## Capacities are INITIAL totals, never "what is left": a cleared region stays cleared and finite, nothing respawns, so the
## total can only ever be reached, not inflated. A region's progress and rewards are the Sim's (picked per area).
##
## A region is `cleared` when ALL its corn has been picked up (not merely harvested or sold). Clearing grants its reward
## exactly once. Which regions a cleared region unlocks is data (`requires` / `requires_any`), a DAG (tested: no circular lock,
## everything reachable from the tutorial gate), so progression can branch instead of being one line.

const Defs = preload("res://scripts/Defs.gd")

const TOTAL := 1_000_000_000_000

## Capacity schedule after the named regions. [draft] Each region is at most 1,000 x 1,000 cells so every coordinate stays
## exactly representable (float32) however far the player ever goes.
const GROUPS := [
	{"n": 10, "cap": 10_000},
	{"n": 100, "cap": 50_000},
	{"n": 1_000, "cap": 250_000},
	{"n": 100_000, "cap": 1_000_000},
]
const MAX_CAP := 1_000_000                   # the capacity of the last (bulk) group

## The named, hand-made regions in order (index 0..4) and what they give / need. [draft] topology and rewards.
## reward kinds: bonus{scope: local|global, stat, amount} | tool{id} | key{n} | golden{n} | robot{id} -- typed data, granted exactly once.
const NAMED := [
	{"name": "tutorial", "requires": [], "requires_any": [], "reward": {"kind": "key", "n": 1}},        # the key is the tutorial's own flow (Step 09)
	{"name": "farm_1", "requires": [], "requires_any": ["tutorial"], "reward": {"kind": "bonus", "scope": "global", "stat": "corn_price", "amount": 10}},
	{"name": "farm_2", "requires": [], "requires_any": ["farm_1"], "reward": {"kind": "tool", "id": "rake"}},
	{"name": "farm_3", "requires": [], "requires_any": ["farm_1"], "reward": {"kind": "bonus", "scope": "local", "stat": "harvest_speed", "amount": 0.5}},
	{"name": "farm_4", "requires": [], "requires_any": ["farm_2", "farm_3"], "reward": {"kind": "bonus", "scope": "global", "stat": "corn_price", "amount": 5}},
]


## ---- the schedule's arithmetic (all integer, no per-region loop) --------------------------------------------------------
static func named_total() -> int:
	var t: int = 0
	for n: String in ["tutorial", "farm_1", "farm_2", "farm_3", "farm_4"]:
		t += int(Defs.AREAS[n]["count"])
	return t


## The bulk group's size and the final remainder region, derived so the grand total is exactly TOTAL.
static func bulk() -> Dictionary:
	var used: int = named_total()
	for g: Dictionary in GROUPS:
		used += int(g["n"]) * int(g["cap"])
	var rem: int = TOTAL - used
	assert(rem > 0)
	return {"n": rem / MAX_CAP, "cap": MAX_CAP, "remainder": rem % MAX_CAP}


static func groups() -> Array:
	var out: Array = []
	for g: Dictionary in GROUPS:
		out.append(g)
	var b: Dictionary = bulk()
	out.append({"n": int(b["n"]), "cap": int(b["cap"])})
	if int(b["remainder"]) > 0:
		out.append({"n": 1, "cap": int(b["remainder"])})       # the last region takes whatever is left
	return out


static func named_count() -> int:
	return NAMED.size()


## How many regions exist.
static func region_count() -> int:
	var n: int = named_count()
	for g: Dictionary in groups():
		n += int(g["n"])
	return n


## The capacity of region `i` (0-based over named + scheduled regions).
static func capacity(i: int) -> int:
	if i < 0 or i >= region_count():
		return -1
	if i < named_count():
		return int(Defs.AREAS[NAMED[i]["name"]]["count"])
	var k: int = i - named_count()
	for g: Dictionary in groups():
		if k < int(g["n"]):
			return int(g["cap"])
		k -= int(g["n"])
	return -1


## Corn in regions 0..i-1 (the first corn id of region i). Walks the handful of GROUPS, never the regions.
static func offset(i: int) -> int:
	var total: int = 0
	var k: int = i
	for r in mini(i, named_count()):
		total += int(Defs.AREAS[NAMED[r]["name"]]["count"])
	k -= mini(i, named_count())
	for g: Dictionary in groups():
		var take: int = mini(k, int(g["n"]))
		total += take * int(g["cap"])
		k -= take
		if k <= 0:
			break
	return total


## The region that holds corn number `c` (0-based over all 10^12), by the same prefix sums in reverse.
static func region_of_corn(c: int) -> int:
	if c < 0 or c >= TOTAL:
		return -1
	var base: int = 0
	var idx: int = 0
	for r in named_count():
		var cap: int = int(Defs.AREAS[NAMED[r]["name"]]["count"])
		if c < base + cap:
			return r
		base += cap
		idx += 1
	for g: Dictionary in groups():
		var span: int = int(g["n"]) * int(g["cap"])
		if c < base + span:
			return idx + (c - base) / int(g["cap"])
		base += span
		idx += int(g["n"])
	return -1


## Everything summed from the schedule: the proof that the world holds exactly TOTAL.
static func total() -> int:
	var t: int = named_total()
	for g: Dictionary in groups():
		t += int(g["n"]) * int(g["cap"])
	return t


## A region's name: the named ones keep theirs, the rest are "r<index>".
static func name_of(i: int) -> String:
	return String(NAMED[i]["name"]) if i < named_count() else "r%d" % i


## The playable description of ANY region, computed from its index (nothing is stored per region): where it sits in the
## world (a 1,100-unit lattice so no two regions overlap), its size (a near-square grid with room to spare), a seed that
## depends only on the index, and its rules. Named regions return their hand-made Defs.AREAS entry unchanged.
static func build(i: int) -> Dictionary:
	if i < named_count():
		return Defs.AREAS[NAMED[i]["name"]]
	var cap: int = capacity(i)
	var w: int = mini(1000, maxi(8, int(ceil(sqrt(float(cap) / 0.97)))))
	var h: int = int(ceil(float(cap) / 0.97 / float(w)))
	var col: int = i % 1000
	var row: int = i / 1000
	var origin := Vector2i(2000 + col * 1100, 2000 + row * 1100)
	return {"id": 1000 + i, "origin": origin, "size": Vector2i(w, h), "count": cap, "seed": 9000 + i * 7,
		"enclosed": true, "start": Vector2(float(origin.x) + float(w) * 0.5, float(origin.y + h) + 3.0), "yard_south": 8,
		"hp": 3 + mini(i / 50, 20), "auto_bank": false}


## ---- progression rules -------------------------------------------------------------------------------------------------
static func index_of(name: String) -> int:
	for i in named_count():
		if NAMED[i]["name"] == name:
			return i
	return -1


## Is `name` open to enter, given the set of cleared areas? (requires = all of; requires_any = at least one of, if listed)
static func unlocked(name: String, cleared: Dictionary) -> bool:
	var i: int = index_of(name)
	if i < 0:
		return false
	var d: Dictionary = NAMED[i]
	for r in d["requires"]:
		if not cleared.has(r):
			return false
	var any: Array = d["requires_any"]
	if any.is_empty():
		return true
	for r in any:
		if cleared.has(r):
			return true
	return false


static func reward_of(name: String) -> Dictionary:
	var i: int = index_of(name)
	return NAMED[i]["reward"] if i >= 0 else {}


## Every area reachable from the tutorial by clearing in some order: proves there is a non-random path and no circular lock.
static func reachable_from_start() -> Dictionary:
	var cleared := {}
	var open := {"tutorial": true}
	var changed: bool = true
	while changed:
		changed = false
		for i in named_count():
			var n: String = NAMED[i]["name"]
			if not cleared.has(n) and unlocked(n, cleared) and (n == "tutorial" or open.has(n) or true):
				cleared[n] = true            # clearing is possible once unlocked
				changed = true
	return cleared
