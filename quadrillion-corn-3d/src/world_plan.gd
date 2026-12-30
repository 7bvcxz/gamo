extends RefCounted
## The world's plan (#257): World -> Region -> Cluster -> cells. The plan is data (data/world_regions.json) and this reads it: which region a cell is in,
## where a region ends and what lies beyond, where the gates are, what ground is kept free of corn (lanes, the strip along every boundary, trees, rock,
## water, bridges), and whether one may step from a cell to the next. It knows no rules and no picture.
##
## Cells are whole numbers from the hub's corner (0, 0), x to the east and z to the south, as in the data; the field's own table begins at the
## world's north-west corner, so a place in it is (row + half) * grid + column + half.
##
## Regions are rectangles that lie side by side. They form a chain: each is entered from the one before it through one gate, and there is no other way
## in. Where two regions touch without a gate between them, and all round the world, the boundary is closed for good.

const OPEN := 0                            # ground on which corn may stand
const LANE := 1                            # kept free for walking: a lane, or the strip along a boundary
const TREES := 2                           # kept free for trees: one walks among them
const ROCK := 3                            # nobody walks there
const WATER := 4                           # nor there
const BRIDGE := 5                          # over water: one walks there
const SAND := 6                            # the shore: one walks there, nothing grows
const HUB := 7                             # the yard
const WALKS := [true, true, true, false, false, true, true, true]
const NAMES := ["open", "lane", "trees", "rock", "water", "bridge", "sand", "hub"]

var data: Dictionary = {}
var grid := 0
var half := 0
var cell := 0.8
var regions: Array = []                    # as in the data, in the data's order
var gates: Array = []
var region_of := PackedByteArray()         # by cell of the field's table: 0 outside the world, else the region's place plus one
var ground := PackedByteArray()            # by cell: one of the kinds above
var _place: Dictionary = {}                # a region's id -> its place in `regions`
var _gate_at: Dictionary = {}              # a crossing "a>b" of two cells of the table -> the gate's place in `gates`

func read(plan: Dictionary, hub: Dictionary = {}) -> void:
	data = plan
	grid = int(plan["grid"])
	half = grid / 2
	cell = float(plan["cell_m"])
	regions = plan["regions"]
	gates = plan["gates"]
	_place = {}
	for i in regions.size():
		_place[regions[i]["id"]] = i
	region_of = PackedByteArray()
	region_of.resize(grid * grid)
	ground = PackedByteArray()
	ground.resize(grid * grid)
	for i in regions.size():
		_fill(region_of, regions[i]["rect"], i + 1)
	var margin := int(plan["margin"])
	for i in regions.size():                              # the strip along every boundary of a region, inside it
		var r: Array = regions[i]["rect"]
		for strip: Array in [[r[0], r[1], r[2], int(r[1]) + margin], [r[0], int(r[3]) - margin, r[2], r[3]], [r[0], r[1], int(r[0]) + margin, r[3]], [int(r[2]) - margin, r[1], r[2], r[3]]]:
			_fill(ground, strip, LANE)
	for l: Dictionary in plan["lanes"]:
		_fill(ground, l["rect"], LANE)
	if not hub.is_empty():                                # the yard, in metres as the rules have it
		_fill(ground, [floori(float(hub["x0"]) / cell), floori(float(hub["z0"]) / cell), ceili(float(hub["x1"]) / cell), ceili(float(hub["z1"]) / cell)], HUB)
	for kind: String in ["trees", "sand", "rock", "water", "bridge"]:      # in this order: water lies over a lane, and a bridge over water
		for r: Dictionary in plan["reserved"]:
			if r["kind"] == kind:
				_fill(ground, r["rect"], NAMES.find(kind))
	_gate_at = {}
	for g in gates.size():
		var gate: Dictionary = gates[g]
		for n in range(int(gate["first"]), int(gate["after"])):
			var a := id(int(gate["at"]) - 1, n) if gate["along"] == "z" else id(n, int(gate["at"]) - 1)
			var b := id(int(gate["at"]), n) if gate["along"] == "z" else id(n, int(gate["at"]))
			_gate_at["%d>%d" % [a, b]] = g
			_gate_at["%d>%d" % [b, a]] = g

func _fill(table: PackedByteArray, rect: Array, with: int) -> void:
	for row in range(maxi(int(rect[1]), -half), mini(int(rect[3]), half)):
		for col in range(maxi(int(rect[0]), -half), mini(int(rect[2]), half)):
			table[(row + half) * grid + col + half] = with

## The place in the field's table of a cell of the plan.
func id(col: int, row: int) -> int:
	return (row + half) * grid + col + half

func place(region: String) -> int:
	return int(_place.get(region, -1))

## The region a cell of the table is in: its place in `regions`, or -1 outside the world.
func region_at(at: int) -> int:
	return int(region_of[at]) - 1 if at >= 0 and at < region_of.size() else -1

## Whether corn may be planted in a cell: in a region, on open ground.
func plantable(at: int) -> bool:
	return region_of[at] != 0 and ground[at] == OPEN

## Whether the ground itself lets one stand there (corn and buildings are another matter).
func walkable(at: int) -> bool:
	return at >= 0 and at < ground.size() and region_of[at] != 0 and WALKS[ground[at]]

## The gate between two neighbouring cells of different regions: its place in `gates`, or -1 where the boundary is closed.
func gate_between(a: int, b: int) -> int:
	return int(_gate_at.get("%d>%d" % [a, b], -1))

## What stepping from a cell to a neighbour meets: "" (the same region), "gate:<id>", or "closed" (another region with no gate there, or the world's end).
func crossing(a: int, b: int) -> String:
	if region_of[a] == region_of[b] and region_of[a] != 0:
		return ""
	var g := gate_between(a, b)
	return "gate:%s" % gates[g]["id"] if g >= 0 else "closed"

## The regions one comes to from a region, with the gate between: [{to, gate}].
func neighbours(region: String) -> Array:
	var out: Array = []
	for g: Dictionary in gates:
		if g["from"] == region:
			out.append({"to": g["to"], "gate": g["id"]})
		elif g["to"] == region:
			out.append({"to": g["from"], "gate": g["id"]})
	return out

## The middle of a gate, in metres, and the way through it from its `from` side: a unit step.
func gate_place(g: Dictionary) -> Dictionary:
	var mid := (float(g["first"]) + float(g["after"])) * 0.5 * cell
	var at := float(g["at"]) * cell
	var here := Vector2(at, mid) if g["along"] == "z" else Vector2(mid, at)
	var from: Array = regions[place(g["from"])]["rect"]
	var inward := Vector2.ZERO                               # from the `from` region into the `to` region
	if g["along"] == "z":
		inward = Vector2(-1, 0) if int(from[0]) == int(g["at"]) else Vector2(1, 0)
	else:
		inward = Vector2(0, -1) if int(from[1]) == int(g["at"]) else Vector2(0, 1)
	return {"at": here, "through": inward, "wide_m": (float(g["after"]) - float(g["first"])) * cell}

# ---- fences (#259): what stands on every boundary ------------------------------------------------------------------------------------

const FENCE := {"tall_m": 1.9, "low_m": 0.62, "thick_m": 0.24, "reach_m": 2.6}

## A number of the fences, in metres.
func fence(key: String) -> float:
	return float((data.get("fences", {}) as Dictionary).get(key, FENCE[key]))

## The gate that joins two regions (their places in `regions`), or -1: the world's end, or two regions that only lie side by side.
func gate_of(a: int, b: int) -> int:
	for g in gates.size():
		var ends := [place(gates[g]["from"]), place(gates[g]["to"])]
		if (a >= 0 and b >= 0) and ((ends[0] == a and ends[1] == b) or (ends[0] == b and ends[1] == a)):
			return g
	return -1

## Where a region is in the chain: 0 for the first, which nobody has to open. -1 for none.
func chain_place(region: int) -> int:
	return (data["chain"] as Array).find(regions[region]["id"]) if region >= 0 and region < regions.size() else -1

## Every straight piece of boundary, each once: [{along, at, first, after, a, b, gate, opening, rect}]. `along` "z": it runs north-south at the
## column `at`, from the row `first` to before `after`; "x": east-west at the row `at`. `a`, `b`: the regions on its two sides (west or north
## first), -1 for the outside. `gate`: the gate that joins a and b, or -1. `opening`: this piece is that gate's own opening and not fence.
## `rect`: where it stands, in metres, as thick as a fence is; a piece of fence is half that longer at each end, so corners and gate posts are shut.
func fences() -> Array:
	var out: Array = []
	var cols := {}
	var rows := {}
	for r: Dictionary in regions:
		cols[int(r["rect"][0])] = true
		cols[int(r["rect"][2])] = true
		rows[int(r["rect"][1])] = true
		rows[int(r["rect"][3])] = true
	var lines: Array = []
	for c: int in cols:
		lines.append(["z", c])
	for r: int in rows:
		lines.append(["x", r])
	lines.sort()
	for l: Array in lines:
		var from := -half + 1
		var was := [-2, -2]
		for n in range(-half + 1, half):
			var pair := [-2, -2]
			if n < half - 1:
				var a := region_at(id(int(l[1]) - 1, n) if l[0] == "z" else id(n, int(l[1]) - 1))
				var b := region_at(id(int(l[1]), n) if l[0] == "z" else id(n, int(l[1])))
				if a != b:
					pair = [a, b]
			if pair != was:
				if was[0] != -2:
					_pieces(out, l[0], int(l[1]), from, n, was[0], was[1])
				from = n
				was = pair
	return out

func _pieces(out: Array, along: String, at: int, first: int, after: int, a: int, b: int) -> void:
	var g := gate_of(a, b)
	var cuts: Array = [[first, after, false]]
	if g >= 0 and gates[g]["along"] == along and int(gates[g]["at"]) == at and int(gates[g]["first"]) >= first and int(gates[g]["after"]) <= after:
		cuts = [[first, int(gates[g]["first"]), false], [int(gates[g]["first"]), int(gates[g]["after"]), true], [int(gates[g]["after"]), after, false]]
	var thick := fence("thick_m")
	for c: Array in cuts:
		if int(c[0]) >= int(c[1]):
			continue
		var more := 0.0 if c[2] else thick * 0.5
		var from := float(c[0]) * cell - more
		var long := float(int(c[1]) - int(c[0])) * cell + 2.0 * more
		if c[2]:                                           # the opening is what the posts leave of it
			from += thick * 0.5
			long -= thick
		var rect := Rect2(at * cell - thick * 0.5, from, thick, long) if along == "z" else Rect2(from, at * cell - thick * 0.5, long, thick)
		out.append({"along": along, "at": at, "first": int(c[0]), "after": int(c[1]), "a": a, "b": b, "gate": g, "opening": c[2], "rect": rect})

# ---- keys (#258): what a cleared field counts for, and how much a key costs -----------------------------------------------------------

## The points for one more key, key by key: the n-th opens the n-th gate. No more keys than gates.
func key_needs() -> Array[int]:
	var out: Array[int] = []
	var keys: Dictionary = data.get("keys", {})
	for n: Variant in keys.get("need", []):
		if out.size() < gates.size():
			out.append(maxi(1, int(n)))
	return out

## What a field counts for once it is wholly cut.
func key_points(field: String) -> int:
	var keys: Dictionary = data.get("keys", {})
	if field in keys.get("none", []):
		return 0
	return maxi(0, int((keys.get("points", {}) as Dictionary).get(field, keys.get("each", 1))))

## The points that can be had with so many gates open: those of every field in the regions up to there.
func points_within(gates_open: int) -> int:
	var sum := 0
	var chain: Array = data["chain"]
	for c: Dictionary in data["clusters"]:
		if chain.find(c["region"]) >= 0 and chain.find(c["region"]) <= gates_open:
			sum += key_points(c["id"])
	return sum

## One number for the whole plan: two plans with the same number lay the same world.
func mark() -> int:
	return hash([region_of, ground, JSON.stringify(data["clusters"]), JSON.stringify(gates), int(data["seed"])])

## What is wrong with the plan itself, before anything is planted: nothing, in a plan that may be used.
func problems() -> Array[String]:
	var out: Array[String] = []
	var block := int(data["block"])
	var seen := {}
	for kind: String in ["regions", "gates", "clusters", "lanes", "reserved"]:
		for e: Dictionary in data[kind]:
			var key := "%s %s" % [kind, e["id"]]
			if seen.has(key) or seen.has("any " + String(e["id"])) and kind in ["regions", "gates", "clusters"]:
				out.append("the id %s is used twice" % e["id"])
			seen[key] = true
			if kind in ["regions", "gates", "clusters"]:
				seen["any " + String(e["id"])] = true
	for i in regions.size():
		var r: Array = regions[i]["rect"]
		if r.any(func(n: Variant) -> bool: return int(n) % block != 0) or int(r[0]) >= int(r[2]) or int(r[1]) >= int(r[3]):
			out.append("region %s does not lie on whole blocks" % regions[i]["id"])
		if int(r[0]) < -half + block or int(r[1]) < -half + block or int(r[2]) > half - block or int(r[3]) > half - block:
			out.append("region %s leaves the world's table" % regions[i]["id"])
		for j in i:
			var o: Array = regions[j]["rect"]
			if int(r[0]) < int(o[2]) and int(o[0]) < int(r[2]) and int(r[1]) < int(o[3]) and int(o[1]) < int(r[3]):
				out.append("regions %s and %s lie on each other" % [regions[i]["id"], regions[j]["id"]])
	var chain: Array = data["chain"]
	if chain.size() != regions.size() or regions.any(func(r: Dictionary) -> bool: return not chain.has(r["id"])):
		out.append("the chain does not name every region once")
	if gates.size() != chain.size() - 1:
		out.append("a chain of %d regions has %d gates, and not %d" % [chain.size(), gates.size(), chain.size() - 1])
	for i in gates.size():
		var g: Dictionary = gates[i]
		if i + 1 >= chain.size() or g["from"] != chain[i] or g["to"] != chain[i + 1]:
			out.append("gate %s does not lead from the chain's region %d to the next" % [g["id"], i + 1])
			continue
		if int(g["after"]) - int(g["first"]) < 4:
			out.append("gate %s is narrower than four cells" % g["id"])
		for n in range(int(g["first"]) - 2, int(g["after"]) + 2):      # two cells of boundary on either side of the opening: no gate at a corner
			var a := id(int(g["at"]) - 1, n) if g["along"] == "z" else id(n, int(g["at"]) - 1)
			var b := id(int(g["at"]), n) if g["along"] == "z" else id(n, int(g["at"]))
			var pair := [region_at(a), region_at(b)]
			pair.sort()
			var want := [place(g["from"]), place(g["to"])]
			want.sort()
			if pair != want:
				out.append("gate %s does not lie on the boundary of %s and %s" % [g["id"], g["from"], g["to"]])
				break
	for kind: String in ["lanes", "reserved"]:
		for e: Dictionary in data[kind]:
			var r: Array = e["rect"]
			var home: Array = regions[place(e["region"])]["rect"] if place(e["region"]) >= 0 else [0, 0, 0, 0]
			if int(r[0]) < int(home[0]) or int(r[1]) < int(home[1]) or int(r[2]) > int(home[2]) or int(r[3]) > int(home[3]) or int(r[0]) >= int(r[2]) or int(r[1]) >= int(r[3]):
				out.append("%s %s is not inside its region %s" % [kind, e["id"], e["region"]])
	var total := 0
	for c: Dictionary in data["clusters"]:
		total += int(c["size"])
		if place(c["region"]) < 0:
			out.append("cluster %s names no region" % c["id"])
			continue
		if c.has("rect"):
			var r: Array = c["rect"]
			if (int(r[2]) - int(r[0])) * (int(r[3]) - int(r[1])) != int(c["size"]) or r.any(func(n: Variant) -> bool: return int(n) % block != 0):
				out.append("cluster %s has a rect that is not its size, or not on whole blocks" % c["id"])
			for row in range(int(r[1]), int(r[3])):
				for col in range(int(r[0]), int(r[2])):
					if region_at(id(col, row)) != place(c["region"]) or not ground[id(col, row)] in [OPEN, HUB]:
						out.append("cluster %s has a rect outside its region or on kept ground" % c["id"])
						break
		else:
			if int(c["size"]) % (block * block) != 0:
				out.append("cluster %s has a size that whole blocks do not make" % c["id"])
			var s: Array = c["site"]
			if region_at(id(int(s[0]), int(s[1]))) != place(c["region"]) or not plantable(id(int(s[0]), int(s[1]))):
				out.append("cluster %s begins outside its region or on kept ground" % c["id"])
	if data.has("keys"):                           # every key can be had before the gate it opens: never a gate that waits for a field behind it
		var keys: Dictionary = data["keys"]
		if (keys.get("need", []) as Array).size() != gates.size():
			out.append("the keys: %d are priced, and there are %d gates" % [(keys.get("need", []) as Array).size(), gates.size()])
		for id: String in (keys.get("none", []) as Array) + (keys.get("points", {}) as Dictionary).keys():
			if not data["clusters"].any(func(c: Dictionary) -> bool: return c["id"] == id):
				out.append("the keys name a field that is not there: %s" % id)
		var needed := 0
		var needs := key_needs()
		for i in needs.size():
			needed += needs[i]
			if points_within(i) < needed:
				out.append("the keys: gate %s wants %d points in all, and only %d can be had before it" % [gates[i]["id"], needed, points_within(i)])
	if data.has("plants") and total != int(data["plants"]):
		out.append("the clusters have %d plants, and not %d" % [total, int(data["plants"])])
	return out
