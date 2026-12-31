extends RefCounted
## The corn. The world is a square grid of cells; a cell belongs to one cluster or to none, and has a standing plant or has not.
## A plant is a number in a table, never a node: a hundred thousand of them cost two bytes each. A plant's id is its cell's place in
## the table (`cz * grid + cx`), and it never changes.

var grid := 0                              # cells along one side of the world
var cell := 1.0                            # metres along one side of a cell
var full := 100                            # what a plant that nobody touched has
var cluster_of := PackedByteArray()        # by plant id: 0 for none, else the cluster's number (its place in `clusters` plus one)
var hp := PackedByteArray()                # by plant id: 0 where nothing stands
var clusters: Array = []                   # {id, size, ring, x, z, box: [first column, first row, last column, last row]}: what was planted. Never changes in a run
var _cells: Array = []                     # by the cluster's place: its cells in their own order (cells_of), listed once
var _runs: Array = []                      # and the same as stretches of rows (plants_of)
var land: RefCounted = null                # the plan of the world of regions, where the ground has a height (#261); null where it is level
var _mark := 0                             # once it was asked for
var cut := PackedInt32Array()              # by the cluster's place: how many of its plants are harvested
var lies := PackedByteArray()              # by plant id: 1 where the corn of a plant that fell lies on the ground (#279), and nobody has picked it up
var lying := 0                             # how many in all,
var lies_in := PackedInt32Array()          # by the cluster's place, and
var _heaps := PackedInt32Array()           # by square of HEAP cells, so that nobody looks for them where there are none
const HEAP := 8

## `plan`: the world of regions (world_plan.gd), or null for the world of two rings round the hub, which is the one that is published (#257: the
## regions are being built, and stay behind a switch until their gates work).
func plant(world: Dictionary, plant_hp: int, plan: RefCounted = null) -> void:
	grid = int(world["grid"]) if plan == null else int(plan.grid)
	cell = float(world["cell_m"]) if plan == null else float(plan.cell)
	full = plant_hp
	_cells = []
	_runs = []
	land = plan if plan != null and not plan.flat else null
	cluster_of = PackedByteArray()
	cluster_of.resize(grid * grid)
	hp = PackedByteArray()
	hp.resize(grid * grid)
	_mark = 0
	if plan == null:
		clusters = _sites(world)
		_spread(world)
		_starter(world)
	else:
		_regions(plan)
	cut = PackedInt32Array()
	cut.resize(clusters.size())
	bare()

# ---- the world of regions (#257) ---------------------------------------------------------------------------------------------------
# Every cluster is grown inside its own region, on ground the plan leaves open, from the place the plan names, block by block until it has exactly
# its plants. The clusters of a region grow together, each at the pace of its size, as the rings did, so that none shuts another in. The fields keep
# their names, their sizes and their order: f01 to f13 and then the first field, as in the world of rings.

func _regions(plan: RefCounted) -> void:
	var block := int(plan.data["block"])
	var side := grid / block
	var land := PackedByteArray()                    # by block: the region's place plus one where all four cells are open ground of one region
	land.resize(side * side)
	for bz in side:
		for bx in side:
			var at := bz * block * grid + bx * block
			var r := int(plan.region_of[at])
			if r != 0 and [at, at + 1, at + grid, at + grid + 1].all(func(c: int) -> bool: return int(plan.region_of[c]) == r and plan.plantable(c)):
				land[bz * side + bx] = r
	clusters = []
	var first: Dictionary = {}
	for c: Dictionary in plan.data["clusters"]:
		if c.has("rect"):
			first = c
			continue
		clusters.append({"id": c["id"], "size": int(c["size"]), "ring": plan.place(c["region"]), "region": c["region"],
			"x": (float(c["site"][0]) + 0.5) * cell, "z": (float(c["site"][1]) + 0.5) * cell, "box": [grid, grid, -1, -1]})
	var owner := PackedByteArray()
	owner.resize(side * side)
	var wild := FastNoiseLite.new()
	wild.seed = int(plan.data["seed"])
	wild.frequency = 0.045
	var left := PackedInt32Array()
	var pace := PackedFloat32Array()
	var middles := PackedVector2Array()
	for k in clusters.size():
		left.append(int(clusters[k]["size"]) / (block * block))
		pace.append(FINE / sqrt(left[k]))
		middles.append(Vector2(float(clusters[k]["x"]), float(clusters[k]["z"])) / (cell * block) + Vector2.ONE * (side / 2))
	var steps := PackedInt32Array([1, -1, side, -side])
	for region in plan.regions.size():
		var waiting: Array[PackedInt32Array] = [PackedInt32Array()]      # by order of growth: block * 256 + field
		for k in clusters.size():
			if int(clusters[k]["ring"]) == region:
				waiting[0].append((int(middles[k].y) * side + int(middles[k].x)) * 256 + k)
		var turn := 0
		while turn < waiting.size():
			var i := 0
			while i < waiting[turn].size():
				var b := waiting[turn][i] >> 8
				var k := waiting[turn][i] & 255
				i += 1
				if owner[b] != 0 or left[k] == 0 or land[b] != region + 1:
					continue
				owner[b] = k + 1
				left[k] -= 1
				for s in steps:
					var to := b + s
					if to < 0 or to >= owner.size() or owner[to] != 0 or land[to] != region + 1:
						continue
					var here := Vector2(to % side + 0.5, to / side + 0.5)
					var order := maxi(turn, int(middles[k].distance_to(here) * pace[k] * (1.0 + 0.25 * wild.get_noise_2d(to % side, to / side))))
					while waiting.size() <= order:
						waiting.append(PackedInt32Array())
					waiting[order].append(to * 256 + k)
			turn += 1
	for k in left.size():
		if left[k] != 0:
			push_error("field %s found no room in %s for %d of its %d plants" % [clusters[k]["id"], clusters[k]["region"], left[k] * block * block, clusters[k]["size"]])
	for b in owner.size():
		var k := owner[b]
		if k != 0:
			var at := (b / side * block) * grid + b % side * block
			var box: Array = clusters[k - 1]["box"]
			box[0] = mini(box[0], at % grid)
			box[1] = mini(box[1], at / grid)
			box[2] = maxi(box[2], at % grid + block - 1)
			box[3] = maxi(box[3], at / grid + block - 1)
			for c in [at, at + 1, at + grid, at + grid + 1]:
				cluster_of[c] = k
				hp[c] = full
	if not first.is_empty():
		var r: Array = first["rect"]
		_starter({"starter": {"id": first["id"], "col0": int(r[0]), "row0": int(r[1]), "cols": int(r[2]) - int(r[0]), "rows": int(r[3]) - int(r[1])}})
		clusters[-1]["region"] = first["region"]
		clusters[-1]["ring"] = plan.place(first["region"])

## A cluster's cells in the order that names them whatever the map: row by row from the north, in a row from the west. The n-th plant of a field is
## the n-th in this order on every map that has the field, which is how what was cut is carried from one map to another (rules.gd).
func cells_of(k: int) -> PackedInt32Array:
	if _cells.size() != clusters.size():
		_cells = []
		_runs = []
		for c in clusters.size():
			var out := PackedInt32Array()
			var runs := PackedInt32Array()                 # the same cells as stretches of a row: [first cell, how many, …]
			var box: Array = clusters[c]["box"]
			for row in range(int(box[1]), int(box[3]) + 1):
				var from := -1
				for col in range(int(box[0]), int(box[2]) + 2):
					var mine: bool = col <= int(box[2]) and cluster_of[row * grid + col] == c + 1
					if mine:
						out.append(row * grid + col)
						if from < 0:
							from = row * grid + col
					elif from >= 0:
						runs.append_array([from, row * grid + col - from])
						from = -1
			_cells.append(out)
			_runs.append(runs)
	return _cells[k]

## The plants of a cluster as they are now, in that same order: a byte each. Taken a stretch of a row at a time, which is how a save can be
## written many times a minute on a phone: going through 62,100 cells one by one took it 24 ms (#264).
func plants_of(k: int) -> PackedByteArray:
	return _in_order(k, hp)

func _in_order(k: int, table: PackedByteArray) -> PackedByteArray:
	cells_of(k)
	var out := PackedByteArray()
	var runs: PackedInt32Array = _runs[k]
	for i in range(0, runs.size(), 2):
		out.append_array(table.slice(runs[i], runs[i] + runs[i + 1]))
	return out

# ---- the map -----------------------------------------------------------------------------------------------------------------
# Fields lie in two rings around the hub and touch each other: from the hub there is no way out but through corn. A field is grown block by
# block (two cells by two) from its middle, the fields of a ring at once and each at the pace of its size, until each has exactly the plants its
# size says. The inner ring is grown whole before the outer one begins, or the outer fields would shut it in. The sizes are all divided by four,
# so whole blocks make them exact.

const BLOCK := 2
const FINE := 400                          # how finely the order of growth is told apart
const PULL := 0.9                          # how much a field would rather be near the hub than round: it closes the gaps between fields

## How many fields of each size there are among `count`: as near to the weights as whole fields come, the largest remainder first.
static func shares(sizes: Array, count: int) -> PackedInt32Array:
	var all := 0.0
	for s in sizes:
		all += float(s["weight"])
	var out := PackedInt32Array()
	var left := count
	for s in sizes:
		out.append(int(count * float(s["weight"]) / all))
		left -= out[-1]
	while left > 0:
		var best := 0
		for i in sizes.size():
			if count * float(sizes[i]["weight"]) / all - out[i] > count * float(sizes[best]["weight"]) / all - out[best]:
				best = i
		out[best] += 1
		left -= 1
	return out

## Every field's size and middle. The one before the house comes first and has the size the data says; the rest are dealt by the world's seed,
## the big ones only to the outer ring.
func _sites(world: Dictionary) -> Array:
	var map: Dictionary = world["fields"]
	var deck: Array[int] = []
	var many := shares(map["sizes"], int(map["count"]))
	for i in many.size():
		for n in many[i]:
			deck.append(int(map["sizes"][i]["plants"]))
	var deal := RandomNumberGenerator.new()
	deal.seed = int(world["seed"])
	for i in range(deck.size() - 1, 0, -1):
		var j := deal.randi_range(0, i)
		var was := deck[i]
		deck[i] = deck[j]
		deck[j] = was
	var inner: Array[int] = []
	var front := deck.find(int(map["front"]))
	if front >= 0:
		inner.append(deck[front])
		deck.remove_at(front)
	for i in range(deck.size() - 1, -1, -1):
		if inner.size() < int(map["inner"]) and deck[i] <= int(map["inner_most"]):
			inner.append(deck[i])
			deck.remove_at(i)
	var hub: Dictionary = world["hub"]
	var middle := Vector2(float(hub["x0"]) + float(hub["x1"]), float(hub["z0"]) + float(hub["z1"])) * 0.5
	var rim := (float(hub["x1"]) - float(hub["x0"]) + float(hub["z1"]) - float(hub["z0"])) * 0.25
	var out: Array = []
	_ring(out, 0, inner, middle, rim, -PI / 2.0)
	var next := rim
	for n in inner:
		next = maxf(next, rim + 1.35 * _radius(n))
	_ring(out, 1, deck, middle, next, deal.randf_range(-PI, PI))
	return out

## How far a round field of so many plants reaches from its middle, in metres.
func _radius(plants: int) -> float:
	return sqrt(plants / PI) * cell

func _ring(out: Array, ring: int, sizes: Array[int], middle: Vector2, rim: float, turn: float) -> void:
	var all := 0.0
	for n in sizes:
		all += _radius(n)
	var at := turn - (PI * _radius(sizes[0]) / all if not sizes.is_empty() else 0.0)
	for n in sizes:
		var wide := TAU * _radius(n) / all          # a field has the share of the circle that its width asks for
		var place := middle + Vector2.from_angle(at + wide * 0.5) * (rim + _radius(n))
		out.append({"id": "f%02d" % (out.size() + 1), "size": n, "ring": ring, "x": place.x, "z": place.y})
		at += wide

func _spread(world: Dictionary) -> void:
	var side := grid / BLOCK
	var block := cell * BLOCK
	var owner := PackedByteArray()
	owner.resize(side * side)
	const HUB := 255
	for bz in side:
		for bx in side:
			if bx == 0 or bz == 0 or bx == side - 1 or bz == side - 1 or in_hub(world["hub"], Vector2(bx - side / 2 + 0.5, bz - side / 2 + 0.5) * block):
				owner[bz * side + bx] = HUB          # the hub, and the rim of the world, stay open
	var wild := FastNoiseLite.new()
	wild.seed = int(world["seed"])
	wild.frequency = 0.045
	var left := PackedInt32Array()
	var pace := PackedFloat32Array()
	var middles := PackedVector2Array()
	for k in clusters.size():
		var c: Dictionary = clusters[k]
		left.append(int(c["size"]) / (BLOCK * BLOCK))
		pace.append(FINE / sqrt(left[k]))
		middles.append(Vector2(float(c["x"]), float(c["z"])) / block + Vector2.ONE * (side / 2))
	var hub: Dictionary = world["hub"]
	var home := Vector2(float(hub["x0"]) + float(hub["x1"]), float(hub["z0"]) + float(hub["z1"])) * 0.5 / block + Vector2.ONE * (side / 2)
	var steps := PackedInt32Array([1, -1, side, -side])
	for ring in 2:
		var waiting: Array[PackedInt32Array] = [PackedInt32Array()]      # by order of growth: block * 256 + field
		for k in clusters.size():
			if int(clusters[k]["ring"]) == ring:
				waiting[0].append((clampi(int(middles[k].y), 1, side - 2) * side + clampi(int(middles[k].x), 1, side - 2)) * 256 + k)
		var turn := 0
		while turn < waiting.size():
			var i := 0
			while i < waiting[turn].size():
				var b := waiting[turn][i] >> 8
				var k := waiting[turn][i] & 255
				i += 1
				if owner[b] != 0 or left[k] == 0:
					continue
				owner[b] = k + 1
				left[k] -= 1
				for s in steps:
					var to := b + s
					if owner[to] != 0:
						continue
					var bx := to % side
					var bz := to / side
					var here := Vector2(bx + 0.5, bz + 0.5)
					var far := (middles[k].distance_to(here) + PULL * maxf(0.0, home.distance_to(here) - home.distance_to(middles[k]))) * pace[k]
					var order := maxi(turn, int(far * (1.0 + 0.25 * wild.get_noise_2d(bx, bz))))
					while waiting.size() <= order:
						waiting.append(PackedInt32Array())
					waiting[order].append(to * 256 + k)
			turn += 1
	for k in left.size():
		if left[k] != 0:                          # the counts on the screen would never be reached: the map's numbers must change, not the field's
			push_error("field %s found no room for %d of its %d plants" % [clusters[k]["id"], left[k] * BLOCK * BLOCK, clusters[k]["size"]])
		clusters[k]["box"] = [grid, grid, -1, -1]
	for b in owner.size():
		var k := owner[b]
		if k != 0 and k != HUB:
			var id := (b / side * BLOCK) * grid + b % side * BLOCK
			var box: Array = clusters[k - 1]["box"]
			box[0] = mini(box[0], id % grid)
			box[1] = mini(box[1], id / grid)
			box[2] = maxi(box[2], id % grid + BLOCK - 1)
			box[3] = maxi(box[3], id / grid + BLOCK - 1)
			for at in [id, id + 1, id + grid, id + grid + 1]:
				cluster_of[at] = k
				hp[at] = full

## The first field: a hundred plants in the yard, before the door. A field like the others, with a number and a count of its own. It is planted
## last and comes last in `clusters`, so every other field and every cell keeps the number it had before there was one (0.1.3).
func _starter(world: Dictionary) -> void:
	if not world.has("starter"):
		return
	var s: Dictionary = world["starter"]
	var c0 := int(s["col0"]) + grid / 2
	var r0 := int(s["row0"]) + grid / 2
	var k := clusters.size()
	if [c0, r0, int(s["cols"]), int(s["rows"])].any(func(n: int) -> bool: return n % BLOCK != 0):
		push_error("the starter field does not lie on whole blocks: far away its corn is drawn block by block")
	for dz in int(s["rows"]):
		for dx in int(s["cols"]):
			var id := (r0 + dz) * grid + c0 + dx
			if cluster_of[id] != 0:
				push_error("the starter field lies on %s" % clusters[cluster_of[id] - 1]["id"])
			cluster_of[id] = k + 1
			hp[id] = full
	clusters.append({"id": s["id"], "size": int(s["cols"]) * int(s["rows"]), "ring": -1, "x": (int(s["col0"]) + int(s["cols"]) * 0.5) * cell, "z": (int(s["row0"]) + int(s["rows"]) * 0.5) * cell,
		"box": [c0, r0, c0 + int(s["cols"]) - 1, r0 + int(s["rows"]) - 1], "starter": true})

## The place in `clusters` of the starter field, or -1.
func starter() -> int:
	return clusters.size() - 1 if not clusters.is_empty() and clusters[-1].has("starter") else -1

## The map's number as it was before there was a starter field: what a save of 0.1.2 or older has.
func mark_before_starter() -> int:
	var k := starter()
	if k < 0:
		return mark()
	var was := cluster_of.duplicate()
	for i in was.size():
		if was[i] == k + 1:
			was[i] = 0
	return hash(was)

## One number for the whole map: which cell belongs to which field. Two maps with the same number are the same map.
func mark() -> int:
	if _mark == 0:
		_mark = hash(cluster_of)
	return _mark

static func in_hub(hub: Dictionary, at: Vector2) -> bool:
	return at.x > float(hub["x0"]) and at.x < float(hub["x1"]) and at.y > float(hub["z0"]) and at.y < float(hub["z1"])

# ---- places ------------------------------------------------------------------------------------------------------------------
# On the ground a place is a Vector2: x is the world's x, y is the world's z.

func column(metres: float) -> int:
	return floori(metres / cell) + grid / 2

## The cell a place is in, or -1 outside the world.
func at(place: Vector2) -> int:
	var cx := column(place.x)
	var cz := column(place.y)
	return cz * grid + cx if cx >= 0 and cz >= 0 and cx < grid and cz < grid else -1

func centre(id: int) -> Vector2:
	return Vector2((id % grid - grid / 2 + 0.5) * cell, (id / grid - grid / 2 + 0.5) * cell)

func standing(id: int) -> bool:
	return id >= 0 and id < hp.size() and hp[id] > 0

## How high the ground is under a plant, and at any place: 0 where the world is level.
func base(id: int) -> float:
	return land.height(centre(id)) if land != null else 0.0

func high(p: Vector2) -> float:
	return land.height(p) if land != null else 0.0

## Whether nobody can walk there: a plant stands there, or the world ends. An empty cell is open whatever stood in it before.
func blocked(cx: int, cz: int) -> bool:
	return cx < 0 or cz < 0 or cx >= grid or cz >= grid or hp[cz * grid + cx] > 0

# ---- harvest -----------------------------------------------------------------------------------------------------------------

## One blow on one plant. The only place where a plant loses anything. True when it fell: then it counts for its cluster, once.
func hit(id: int, damage: int) -> bool:
	if not standing(id):
		return false
	hp[id] = maxi(0, hp[id] - damage)
	if hp[id] > 0:
		return false
	cut[cluster_of[id] - 1] += 1
	return true

# ---- corn on the ground (#279) -------------------------------------------------------------------------------------------------
# A plant bears one corn and falls once, so a cell has one corn lying on it or none: a byte each, as the plants have. It lies where its plant stood,
# for as long as nobody takes it.

## Nothing lies anywhere.
func bare() -> void:
	lies = PackedByteArray()
	lies.resize(grid * grid)
	lying = 0
	lies_in = PackedInt32Array()
	lies_in.resize(clusters.size())
	_heaps = PackedInt32Array()
	_heaps.resize(ceili(float(grid) / HEAP) * ceili(float(grid) / HEAP))

func _heap(id: int) -> int:
	return id / grid / HEAP * ceili(float(grid) / HEAP) + id % grid / HEAP

## Whether the corn of this cell can lie there: a plant of a field stood there, it was cut, and nothing lies there yet.
func can_lie(id: int) -> bool:
	return id >= 0 and id < hp.size() and cluster_of[id] != 0 and hp[id] == 0 and lies[id] == 0

## The only way in which corn comes to lie, and the only one in which it is taken up. True when it did.
func lay(id: int) -> bool:
	if not can_lie(id):
		return false
	lies[id] = 1
	lying += 1
	lies_in[cluster_of[id] - 1] += 1
	_heaps[_heap(id)] += 1
	return true

func pick(id: int) -> bool:
	if id < 0 or id >= lies.size() or lies[id] == 0:
		return false
	lies[id] = 0
	lying -= 1
	lies_in[cluster_of[id] - 1] -= 1
	_heaps[_heap(id)] -= 1
	return true

## What lies within so many metres of a place, the nearest first and of two as near the one with the smaller number: [[metres, plant], …].
func lying_near(p: Vector2, far: float) -> Array:
	var out: Array = []
	if lying == 0:
		return out
	var wide := ceili(float(grid) / HEAP)
	for hz in range(maxi(0, column(p.y - far) / HEAP), mini(wide - 1, column(p.y + far) / HEAP) + 1):
		for hx in range(maxi(0, column(p.x - far) / HEAP), mini(wide - 1, column(p.x + far) / HEAP) + 1):
			if _heaps[hz * wide + hx] == 0:
				continue
			for cz in range(maxi(hz * HEAP, column(p.y - far)), mini(mini(hz * HEAP + HEAP - 1, grid - 1), column(p.y + far)) + 1):
				for cx in range(maxi(hx * HEAP, column(p.x - far)), mini(mini(hx * HEAP + HEAP - 1, grid - 1), column(p.x + far)) + 1):
					var id := cz * grid + cx
					if lies[id] != 0:
						var d := p.distance_to(centre(id))
						if d <= far:
							out.append([d, id])
	out.sort()
	return out

## What lies in a field, in the field's own order (cells_of): a byte each, or nothing where nothing lies.
func lying_of(k: int) -> PackedByteArray:
	return _in_order(k, lies) if lies_in[k] > 0 else PackedByteArray()
