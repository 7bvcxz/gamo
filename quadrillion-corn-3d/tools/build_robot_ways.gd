extends SceneTree
## Bakes data/robot_ways.json: how the robot (#275) gets from the machine to every field and to its shed. One tree of roads, whose root is the machine's
## intake: whoever is on it finds the way to every other place of it by going towards the root until the two ways part. It follows from the plan,
## the corn's places and what is solid, and from nothing that changes in a game, so it is worked out once, here, and not on a phone.
## Run it after the world was changed:   godot --headless --path . --script res://tools/build_robot_ways.gd      (tests/test_robot.gd fails until then)
const Rules := preload("res://src/rules.gd")
const PATH := "res://data/robot_ways.json"
const HALF := 0.42                         # metres from the robot's middle to what it may just not touch: it is 0.72 wide
const NEAR := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]
const ON_ROAD := 10                        # what a cell costs on a road and beside it, straight on; across the corner half as much again, nearly
const OFF_ROAD := 16
const FAR := 1 << 30

static func rules_of() -> RefCounted:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	var r := Rules.new()
	r.begin(data, 1)
	return r

func _init() -> void:
	var out := bake(rules_of())
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text(out))
	file.close()
	print("robot ways OK: %d pieces, %d places" % [out["pieces"].size(), out["to"].size()])
	quit()

static func text(out: Dictionary) -> String:
	var lines: Array = []
	for p: Dictionary in out["pieces"]:
		lines.append("    " + JSON.stringify(p, "", false))
	return "{\n  \"note\": " + JSON.stringify(out["note"]) + ",\n  \"mark\": " + JSON.stringify(out["mark"]) + ",\n  \"to\": " + JSON.stringify(out["to"], "", false) + ",\n  \"pieces\": [\n" + ",\n".join(lines) + "\n  ]\n}\n"

## By cell of the table: whether the robot's middle may be on the cell's, whatever the corn does.
static func open_cells(r: RefCounted) -> PackedByteArray:
	var f: RefCounted = r.field
	var out := PackedByteArray()
	out.resize(f.grid * f.grid)
	for id in out.size():
		out[id] = int(f.cluster_of[id] == 0 and r.plan.walkable(id))
	var shut := func(box: Rect2) -> void:
		var b := box.grow(HALF)
		for z in range(maxi(0, f.column(b.position.y)), mini(f.grid - 1, f.column(b.end.y)) + 1):
			for x in range(maxi(0, f.column(b.position.x)), mini(f.grid - 1, f.column(b.end.x)) + 1):
				if b.has_point(f.centre(z * f.grid + x)):
					out[z * f.grid + x] = 0
	for s: Rect2 in r.solids:
		shut.call(s)
	for piece: Dictionary in r.fences:
		if not piece["opening"]:
			shut.call(piece["rect"])
	var shed: Vector2 = r.shed_at()                 # its own shed is open to it, from the north
	for i in 4:
		out[f.at(shed + Vector2(0, -0.8 * i))] = 1
	return out

static func bake(r: RefCounted) -> Dictionary:
	var f: RefCounted = r.field
	var g: int = f.grid
	var open := open_cells(r)
	var root: int = f.at(Vector2(r.data["robot"]["intake"][0], r.data["robot"]["intake"][1]))
	assert(open[root] == 1)
	# how far every cell is from the root, by Dial's buckets: whole numbers, so it is the same everywhere
	var far := PackedInt32Array()
	far.resize(g * g)
	far.fill(FAR)
	var from := PackedInt32Array()
	from.resize(g * g)
	from.fill(-1)
	far[root] = 0
	var heap: Array = []                            # buckets by distance
	heap.resize(24)
	for i in 24:
		heap[i] = []
	heap[0].append(root)
	var now := 0
	var idle := 0
	while idle < 24:
		var bucket: Array = heap[now % 24]
		if bucket.is_empty():
			now += 1
			idle += 1
			continue
		idle = 0
		heap[now % 24] = []
		for c: int in bucket:
			if far[c] != now:
				continue
			for i in 8:
				var n: Vector2i = NEAR[i]
				var to: int = c + n.y * g + n.x
				if to < 0 or to >= g * g or open[to] == 0 or (i > 3 and (open[c + n.x] == 0 or open[c + n.y * g] == 0)):
					continue
				if r.plan.region_at(c) != r.plan.region_at(to) and r.plan.gate_between(c, to) < 0:
					continue
				var cost := OFF_ROAD if r.plan.trod[to] == 0 else ON_ROAD
				if i > 3:
					cost = cost * 14 / 10
				if far[c] + cost < far[to]:
					far[to] = far[c] + cost
					from[to] = c
					heap[far[to] % 24].append(to)
		if heap[now % 24].is_empty():
			now += 1
	# where each field is entered: beside its corn, as near to the machine as can be
	var ends := {"shed": f.at(r.shed_at())}
	for k in f.clusters.size():
		var best := -1
		for c: int in f.cells_of(k):
			for i in 4:
				var to: int = c + NEAR[i].y * g + NEAR[i].x
				if open[to] == 1 and far[to] < FAR and (best < 0 or far[to] < far[best]):
					best = to
		if best >= 0:
			ends[f.clusters[k]["id"]] = best
	# the tree: where two ways part or one ends, there is a joint
	var used := {}
	for id: String in ends:
		var c: int = ends[id]
		while c != root and not used.has(c):
			used[c] = 0
			c = from[c]
	for c: int in used:
		if from[c] != root:
			used[from[c]] += 1
	var joint := {root: -1}
	for id: String in ends:
		joint[ends[id]] = -1
	for c: int in used:
		if used[c] > 1:
			joint[c] = -1
	var pieces: Array = []
	var order: Array = joint.keys().filter(func(c: int) -> bool: return c != root)
	order.sort_custom(func(a: int, b: int) -> bool: return far[a] < far[b] or (far[a] == far[b] and a < b))
	for c: int in order:
		var cells: Array = [c]
		while cells.back() != root and (cells.size() == 1 or not joint.has(cells.back())):
			cells.append(from[cells.back()])
		cells.reverse()
		joint[c] = pieces.size()
		pieces.append({"after": -1 if cells[0] == root else joint[cells[0]], "at": pulled(r, open, cells)})
	var to := {}
	for id: String in ends:
		to[id] = joint[ends[id]]
	return {"note": "Made by tools/build_robot_ways.gd (#275); not written by hand. A tree of ways from the machine's intake. `pieces`: each goes on where the piece `after` ends (-1: at the intake) through the places `at`, in half cells from the hub's own corner. `to`: the piece at whose end a field is entered, and the shed.", "mark": mark(r), "to": to, "pieces": pieces}

## What the ways were made from: the ground, the corn's places, what is solid, and where the intake and the shed are.
static func mark(r: RefCounted) -> String:
	return "%d-%d" % [r.field.mark(), hash([r.solids, r.fences.map(func(p: Dictionary) -> Array: return [p["rect"], p["opening"]]), r.data["robot"]["intake"], r.shed_at(), r.plan.trod, r.plan.ground])]

## The way with only the places at which it turns: a straight line wherever the robot can go straight, and never off a road to save a corner.
static func pulled(r: RefCounted, open: PackedByteArray, cells: Array) -> Array:
	var g: int = r.field.grid
	var out: Array = []
	var i := 0
	var put := func(c: int) -> void: out.append([(c % g - g / 2) * 2 + 1, (c / g - g / 2) * 2 + 1])
	put.call(cells[0])
	while i < cells.size() - 1:
		var best := i + 1
		var road := true
		for j in range(i + 1, mini(cells.size(), i + 60)):
			road = road and r.plan.trod[cells[j]] == 1
			if j > i + 1 and line_is_open(r, open, r.field.centre(cells[i]), r.field.centre(cells[j]), road):
				best = j
		put.call(cells[best])
		i = best
	return out

static var _boxes: Array = []

## What is solid, as much wider as the robot is.
static func _hard(r: RefCounted) -> Array:
	if _boxes.is_empty():
		for s: Rect2 in r.solids:
			if not s.has_point(r.shed_at()):
				_boxes.append(s.grow(0.38))
		for piece: Dictionary in r.fences:
			if not piece["opening"]:
				_boxes.append((piece["rect"] as Rect2).grow(0.38))
	return _boxes

static func line_is_open(r: RefCounted, open: PackedByteArray, a: Vector2, b: Vector2, road: bool) -> bool:
	var side := (b - a).normalized().orthogonal() * 0.36
	var n := ceili(a.distance_to(b) / 0.2)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		for q: Vector2 in [p, p + side, p - side]:
			var c: int = r.field.at(q)
			if open[c] == 0 and (q == p or r.field.cluster_of[c] > 0 or not r.plan.walkable(c)):
				return false
			if road and q == p and r.plan.trod[c] == 0:
				return false
		for box: Rect2 in _hard(r):
			if box.has_point(p):
				return false
	return true
