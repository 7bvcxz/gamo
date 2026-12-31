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
var lattice := 4                           # cells between two corners at which the ground has a height of its own (#261)
var rows := 0                              # corners along one side of the world
var high := PackedFloat32Array()           # the height at each of them, in metres; empty where the plan has no terrain: flat ground
var flat := true                           # no corner is anywhere but at 0
var ways: Array = []                       # the roads and trails (#274): {id, kind: "gravel" or "dirt", half: metres from its middle to its edge, line: PackedVector2Array in metres}
var trod := PackedByteArray()              # by cell: 1 where a way goes, or within WAY_CLEAR metres of one. Nothing is put there
const WAY_CLEAR := 1.2
const WAY_BENDS := 6                       # pieces of the curve from one point of a way to the next
static var _made: Dictionary = {}          # a plan's terrain -> its heights: worked out once in a run of the game, whoever asks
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
	_raise()
	_lay_ways()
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

# ---- roads and trails (#274) ---------------------------------------------------------------------------------------------------------
# Where people walk: a curve through the points of the plan. It changes nothing of the ground's kinds, so no plant stands elsewhere for it: it is drawn
# on the ground and on the map, it keeps trees and rocks away, and it is where one gets along.

func _lay_ways() -> void:
	ways = []
	trod = PackedByteArray()
	trod.resize(grid * grid)
	for w: Dictionary in (data.get("paths", {}) as Dictionary).get("list", []):
		var points: Array = w["at"]
		var line := PackedVector2Array()
		for i in points.size() - 1:
			var p: Array = []
			for k: int in [i - 1, i, i + 1, i + 2]:
				var of: Array = points[clampi(k, 0, points.size() - 1)]
				p.append(Vector2(float(of[0]), float(of[1])))
			for n in WAY_BENDS:
				var t := float(n) / WAY_BENDS
				line.append((p[1] * 2.0 + (p[2] - p[0]) * t + (p[0] * 2.0 - p[1] * 5.0 + p[2] * 4.0 - p[3]) * t * t + (p[1] * 3.0 - p[0] - p[2] * 3.0 + p[3]) * t * t * t) * 0.5 * cell)
		line.append(Vector2(float(points[-1][0]), float(points[-1][1])) * cell)
		var half_wide := float(w["wide_m"]) * 0.5
		ways.append({"id": w["id"], "kind": w["kind"], "half": half_wide, "line": line})
		var out := half_wide + WAY_CLEAR
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			for row in range(floori((minf(a.y, b.y) - out) / cell), ceili((maxf(a.y, b.y) + out) / cell)):
				for col in range(floori((minf(a.x, b.x) - out) / cell), ceili((maxf(a.x, b.x) + out) / cell)):
					var at := Vector2((col + 0.5) * cell, (row + 0.5) * cell)
					if absi(col) < half and absi(row) < half and at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) < out:
						trod[id(col, row)] = 1

## How far a place is inside the nearest way, in metres: below 0 beside it. All of them are asked: for a test, a picture that is made once, and a robot's plan, not for every tick.
func in_way(p: Vector2) -> float:
	var most := -INF
	for w: Dictionary in ways:
		var line: PackedVector2Array = w["line"]
		for i in line.size() - 1:
			most = maxf(most, float(w["half"]) - p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return most

# ---- the ground's height (#261) -----------------------------------------------------------------------------------------------------
# The ground is a surface of flat triangles over a lattice of corners, every `lattice`-th corner of a cell. The rules ask this file how high the
# ground is, and the picture is made of the same triangles: nobody's feet are above or below what is drawn. The heights are worked out from the
# plan's `terrain` with sums, products and square roots only, and rounded to 1/1024 m, so they are the same in a browser and on a desk.

const GROUND := {"lattice": 4, "step_m": 0.45, "snap_m": 0.3, "walk_slope": 0.62, "plant_slope": 0.5, "bridge_m": 0.0, "water_m": -0.6}

## A number of the ground.
func ground_is(key: String) -> float:
	return float((data.get("ground", {}) as Dictionary).get(key, GROUND[key]))

## 0 at 0 and below, 1 at 1 and above, and smooth between: 3t² - 2t³.
static func smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _raise() -> void:
	lattice = maxi(1, int(ground_is("lattice")))
	rows = grid / lattice + 1
	var terrain: Array = data.get("terrain", [])
	var key := "%d %d %s" % [grid, lattice, JSON.stringify(terrain)]
	if not _made.has(key):
		var out := PackedFloat32Array()
		out.resize(rows * rows)
		var any := false
		for j in rows:
			for i in rows:
				var h := _height_of(terrain, -half + i * lattice, -half + j * lattice)
				out[j * rows + i] = roundf(h * 1024.0) / 1024.0
				any = any or out[j * rows + i] != 0.0
		_made[key] = [out, not any]
	high = _made[key][0]
	flat = _made[key][1]

## The height of a corner of the lattice, at a column and a row of cells, from every piece of the terrain.
func _height_of(terrain: Array, col: int, row: int) -> float:
	var h := 0.0
	for t: Dictionary in terrain:
		match String(t["kind"]):
			"hill":
				var dx := float(col - int(t["at"][0]))
				var dz := float(row - int(t["at"][1]))
				h += float(t["height_m"]) * smooth(1.0 - sqrt(dx * dx + dz * dz) / float(t["radius"]))
			"ridge":                                   # a wall along x: up from both long sides, down to nothing at both ends, and cut down to a floor at the pass
				var r: Array = t["rect"]
				if col < int(r[0]) or col > int(r[2]) or row < int(r[1]) or row > int(r[3]):
					continue
				var deep := float(int(r[3]) - int(r[1])) * 0.5
				var across := smooth(1.0 - absf(float(row) - (float(r[1]) + deep)) / deep)
				var ends := smooth(float(mini(col - int(r[0]), int(r[2]) - col)) / float(t["ends"]))
				var jag := 0.8 + 0.2 * smooth(absf(fmod(float(col - int(r[0])), 48.0) / 24.0 - 1.0))      # its top goes up and down a little
				var top := float(t["height_m"]) * jag * ends
				if col >= int(t["pass"][0]) and col <= int(t["pass"][1]):
					top = float(t["pass_m"])
				h += top * across
			"outcrop":                                 # rock that stands up out of the ground: its edge is the ground's own height
				var r: Array = t["rect"]
				if col > int(r[0]) and col < int(r[2]) and row > int(r[1]) and row < int(r[3]):
					h += float(t["height_m"])
			"shore":                                   # down towards +x: first to the water's edge, then on under it
				var r: Array = t["rect"]
				if col >= int(r[0]) and row >= int(r[1]) and row <= int(r[3]):
					h += float(t["height_m"]) * smooth(float(col - int(r[0])) / float(t["run"])) + float(t["deep_m"]) * smooth(float(col - int(r[0]) - int(t["run"])) / float(t["deep_run"]))
			"bed":                                     # the floor of water: every corner in it lies that deep, and its banks are the lattice's own next step
				var r: Array = t["rect"]
				if col >= int(r[0]) and col <= int(r[2]) and row >= int(r[1]) and row <= int(r[3]):
					h = minf(h, float(t["east_m"] if t.has("east_m") and col == int(r[2]) and int(r[2]) > int(r[0]) else t["height_m"]))      # at least that deep: where two beds or a bed and the shore meet, the deeper one. (Its east edge may lie at another depth: a bank at the water's own level)
	return maxf(h, -3.0)

## How high the ground itself is at a place, in metres: on the triangle that is drawn there.
func height(p: Vector2) -> float:
	if flat:
		return 0.0
	var step := cell * lattice
	var gx := clampf(p.x / step + float(rows - 1) * 0.5, 0.0, float(rows - 1) - 0.0001)
	var gz := clampf(p.y / step + float(rows - 1) * 0.5, 0.0, float(rows - 1) - 0.0001)
	var at := int(gz) * rows + int(gx)
	var fx := gx - floorf(gx)
	var fz := gz - floorf(gz)
	if fx + fz <= 1.0:
		return high[at] + (high[at + 1] - high[at]) * fx + (high[at + rows] - high[at]) * fz
	return high[at + rows + 1] + (high[at + rows] - high[at + rows + 1]) * (1.0 - fx) + (high[at + 1] - high[at + rows + 1]) * (1.0 - fz)

## What one stands on at a place: the ground, or a bridge's deck over it.
func floor_at(p: Vector2) -> float:
	if flat:
		return 0.0
	var c := id(floori(p.x / cell), floori(p.y / cell))
	return ground_is("bridge_m") if c >= 0 and c < ground.size() and ground[c] == BRIDGE else height(p)

## How the ground rises at a place: metres up for a metre along x, and for a metre along z, on the triangle there.
func rise(p: Vector2) -> Vector2:
	if flat:
		return Vector2.ZERO
	var step := cell * lattice
	var gx := clampf(p.x / step + float(rows - 1) * 0.5, 0.0, float(rows - 1) - 0.0001)
	var gz := clampf(p.y / step + float(rows - 1) * 0.5, 0.0, float(rows - 1) - 0.0001)
	var at := int(gz) * rows + int(gx)
	if gx - floorf(gx) + gz - floorf(gz) <= 1.0:
		return Vector2(high[at + 1] - high[at], high[at + rows] - high[at]) / step
	return Vector2(high[at + rows + 1] - high[at + rows], high[at + rows + 1] - high[at + 1]) / step

## How steep the ground is at a place: its rise over its run.
func slope(p: Vector2) -> float:
	return rise(p).length()

## The way that is up from the ground at a place: a unit.
func normal(p: Vector2) -> Vector3:
	var r := rise(p)
	return Vector3(-r.x, 1.0, -r.y).normalized()

## What is wrong with the ground: where it should be level and is not, where one may walk or plant and it is too steep, a gate on a slope.
func _ground_problems() -> Array[String]:
	var out: Array[String] = []
	if flat:
		return out
	for t: Dictionary in data.get("terrain", []):
		if t["kind"] == "flat":
			var r: Array = t["rect"]
			for j in rows:
				for i in rows:
					var col := -half + i * lattice
					var row := -half + j * lattice
					if col >= int(r[0]) and col <= int(r[2]) and row >= int(r[1]) and row <= int(r[3]) and high[j * rows + i] != 0.0:
						out.append("the ground of %s is not level at the corner %d, %d: %.3f m" % [t["id"], col, row, high[j * rows + i]])
						break
	var walk := ground_is("walk_slope")
	var plant := ground_is("plant_slope")
	var step := cell * lattice
	var steep_walk := 0
	var steep_plant := 0
	for j in rows - 1:
		for i in rows - 1:
			var at := j * rows + i
			var first := Vector2(high[at + 1] - high[at], high[at + rows] - high[at]).length() / step
			var second := Vector2(high[at + rows + 1] - high[at + rows], high[at + rows + 1] - high[at + 1]).length() / step
			if maxf(first, second) <= plant:
				continue
			for dz in lattice:                                 # a square that is steep: no cell of its steep half may be walked on, or planted
				for dx in lattice:
					var c := id(-half + i * lattice + dx, -half + j * lattice + dz)
					var here := first if dx + dz + 1 <= lattice else second
					if region_of[c] == 0 or ground[c] == BRIDGE:
						continue
					if here > walk and WALKS[ground[c]]:
						steep_walk += 1
					if here > plant and ground[c] == OPEN:
						steep_plant += 1
	if steep_walk > 0:
		out.append("%d cells that may be walked on lie on ground steeper than %.2f" % [steep_walk, walk])
	if steep_plant > 0:
		out.append("%d cells that may be planted lie on ground steeper than %.2f" % [steep_plant, plant])
	for g: Dictionary in gates:
		var where := gate_place(g)
		for far: float in [-4.0, 0.0, 4.0]:
			for side: float in [-2.0, 0.0, 2.0]:
				var p: Vector2 = (where["at"] as Vector2) + (where["through"] as Vector2) * far + Vector2(-(where["through"] as Vector2).y, (where["through"] as Vector2).x) * side
				if height(p) != 0.0:
					out.append("gate %s does not stand on level ground" % g["id"])
	return out

# ---- trees and large rocks (#262) -----------------------------------------------------------------------------------------------------
# One list of what stands in the world besides corn, buildings and fences: each tree and each large rock, with the square of ground it takes
# and how high it is. The rules make a solid of each and the picture draws each where it is: none is seen that is not there, and none is
# there that is not seen. The list follows from the plan and from where the corn was planted, by whole numbers only.

## A number from three, the same everywhere and always: 0 to 2^31 - 1.
static func dice(a: int, b: int, c: int) -> int:
	var x := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	x = (x ^ (x >> 13)) * 1274126177
	return (x ^ (x >> 16)) & 0x7fffffff

## Every landmark: [{kind, x, z, size, turn, solid: Rect2, high}], in an order that is always the same. `field`: the corn as it was planted here;
## nothing stands on a field's cell or within `clear` cells of one.
func landmarks(field: RefCounted) -> Array:
	var out: Array = []
	var spec: Dictionary = data.get("landmarks", {})
	if spec.is_empty():
		return out
	var clear := int(spec.get("clear", 3))
	var taken := {}                                    # cells that a landmark keeps others away from
	var put := func(kind: String, col: int, row: int, n: int, turn := -1.0) -> void:
		var k: Dictionary = spec["kinds"][kind]
		var size := float(k.get("size", 0.85 + 0.3 * float(dice(col, row, n) % 1000) / 1000.0))      # (what people built is as large as it was built)
		var at := Vector2((col + 0.5) * cell, (row + 0.5) * cell)
		var side := float(k["solid_m"]) * size
		out.append({"kind": kind, "x": at.x, "z": at.y, "size": size, "turn": turn if turn >= 0.0 else float(dice(row, col, n + 7) % 628) / 100.0, "solid": Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), "high": float(k["high_m"]) * size})
		for dz in range(-clear - 1, clear + 2):
			for dx in range(-clear - 1, clear + 2):
				taken[id(col + dx, row + dz)] = true
	var free := func(col: int, row: int, on: int) -> bool:
		var c := id(col, row)
		if c < 0 or c >= ground.size() or region_of[c] == 0 or ground[c] != on or taken.has(c) or trod[c] != 0:
			return false
		for dz in range(-clear, clear + 1):               # nothing near it that it would be in the way of: corn, a lane, water, a bridge, the yard
			for dx in range(-clear, clear + 1):
				var n := id(col + dx, row + dz)
				if field.cluster_of[n] != 0 or (ground[n] != on and ground[n] != OPEN and ground[n] != SAND and ground[n] != TREES) or region_of[n] != region_of[c]:
					return false
		for g: Dictionary in gates:
			if (gate_place(g)["at"] as Vector2).distance_to(Vector2((col + 0.5) * cell, (row + 0.5) * cell)) < 12.0:
				return false
		return slope(Vector2((col + 0.5) * cell, (row + 0.5) * cell)) <= 0.4
	for one: Dictionary in spec.get("one", []):
		if one.has("at"):                                 # where the plan says, and turned as it says
			put.call(one["kind"], int(one["at"][0]), int(one["at"][1]), 0, deg_to_rad(float(one["turn_deg"])) if one.has("turn_deg") else -1.0)
			continue
		for r: Dictionary in data["reserved"]:
			if r["id"] == one["in"]:
				put.call(one["kind"], (int(r["rect"][0]) + int(r["rect"][2])) / 2, (int(r["rect"][1]) + int(r["rect"][3])) / 2, 0)
	for g: Dictionary in spec.get("groves", []):
		for r: Dictionary in data["reserved"]:
			if r["id"] != g["in"]:
				continue
			var every := int(g["every"])
			var n := 0
			for row in range(int(r["rect"][1]) + 2, int(r["rect"][3]) - 1, every):
				for col in range(int(r["rect"][0]) + 2, int(r["rect"][2]) - 1, every):
					n += 1
					var c := col + dice(col, row, int(g["seed"])) % 3 - 1
					var w := row + dice(row, col, int(g["seed"]) + 1) % 3 - 1
					if free.call(c, w, TREES):
						put.call(g["kind"], c, w, n)
	for s: Dictionary in spec.get("scatter", []):
		var rect: Array = regions[place(s["region"])]["rect"]
		var on := SAND if s.get("on", "open") == "sand" else OPEN
		var found := 0
		for attempt in int(s["count"]) * 60:
			if found >= int(s["count"]):
				break
			var col := int(rect[0]) + dice(attempt, int(s["seed"]), 1) % (int(rect[2]) - int(rect[0]))
			var row := int(rect[1]) + dice(attempt, int(s["seed"]), 2) % (int(rect[3]) - int(rect[1]))
			if free.call(col, row, on):
				put.call(s["kind"], col, row, attempt)
				found += 1
	return out

## One number for the heights: two plans with the same number have the same ground.
func ground_mark() -> int:
	return hash(high) if not flat else 0

# ---- fences (#259): what stands on every boundary ------------------------------------------------------------------------------------

const FENCE := {"tall_m": 1.9, "low_m": 0.62, "thick_m": 0.24, "reach_m": 2.6, "slip_mps": 2.4, "lean_s": 0.05}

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

# ---- the enclosure a new farm begins in (#265) ----------------------------------------------------------------------------------------

## The enclosure's fence, piece by piece, or {} in a plan without one: {field, rect, tall, reach, turn, step, fall, safe, gate: {at, out}, pieces}. A piece:
## {rect: where it stands, from: the corner its shape begins at, way: along it, out: away from the inside, long, order: how many fall before it on its
## side, gate: the piece with the keyhole, the first of the list}. The pieces go round the way that `way` turned up from the ground gives `out`.
func enclosure() -> Dictionary:
	var e: Dictionary = data.get("enclosure", {})
	if e.is_empty():
		return {}
	var b: Array = e["rect_m"]
	var rect := Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	var thick := float(e["thick_m"])
	var out := {"field": e["field"], "rect": rect, "tall": float(e["tall_m"]), "reach": float(e["reach_m"]), "turn": int(e["turn_ticks"]), "step": int(e["step_ticks"]),
		"fall": int(e["fall_ticks"]), "safe": int(e["safe_ticks"]), "pieces": []}
	var nw := rect.position
	var ne := Vector2(rect.end.x, rect.position.y)
	var sw := Vector2(rect.position.x, rect.end.y)
	var east := Vector2(float(e["gate"]["to_m"]), nw.y)      # the gate is in the north side
	var west := Vector2(float(e["gate"]["from_m"]), nw.y)
	var lines: Array = [[east, west], [west, nw], [nw, sw], [sw, rect.end], [rect.end, ne], [ne, east]]
	for l: Array in lines:
		var way: Vector2 = (l[1] - l[0]).normalized()
		var whole: float = (l[1] as Vector2).distance_to(l[0])
		var n := 1 if l == lines[0] else maxi(1, roundi(whole / float(e["panel_m"])))
		for i in n:
			var a: Vector2 = l[0] + way * whole * i / n
			var z: Vector2 = l[0] + way * whole * (i + 1) / n
			var box := Rect2(a, Vector2.ZERO).expand(z).grow(thick * 0.5)
			out["pieces"].append({"rect": box, "from": a, "way": way, "out": Vector2(-way.y, way.x), "long": whole / n, "gate": l == lines[0], "order": 0})
	var all: Array = out["pieces"]
	for i in range(1, all.size()):
		all[i]["order"] = mini(i, all.size() - i)
	out["gate"] = {"at": (east + west) * 0.5, "out": Vector2(0, -1), "wide": east.x - west.x}
	return out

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
	out.append_array(_ground_problems())
	if data.has("plants") and total != int(data["plants"]):
		out.append("the clusters have %d plants, and not %d" % [total, int(data["plants"])])
	return out
