extends "res://tests/kit.gd"
## Step 44 (#277): there is no plant that a hand cannot get to. A body goes from the spawn to every place it can walk to, a cell at a time, and strikes every
## plant it can aim at from there, by the rules' own answers (_deepest, _passes, aimed). What falls makes room. Where no more can be reached the next key
## must be there, and its gate among the places it has been to: it is turned, and on it goes. At the end nothing stands.
## The body is put on the middle of a cell and never jumps: a player who can stand anywhere, and jump, gets to more and not to less.
var r: RefCounted = null
var been := PackedByteArray()
var todo: Array[int] = []
var fell := 0
var unfit := 0

func _initialize() -> void:
	run.call_deferred()

func may(id: int) -> bool:
	var p: Vector2 = r.field.centre(id)
	r.pos.y = r.ground(p)
	return r._deepest(p) == Vector2.ZERO

func come(id: int, from: int) -> void:
	if been[id] == 1 or r.field.hp[id] > 0 or not may(id):
		return
	var a: Vector2 = r.field.centre(from)
	var b: Vector2 = r.field.centre(id)
	if not r._passes(a, b) or r._deepest((a + b) * 0.5) != Vector2.ZERO:
		return
	been[id] = 1
	todo.append(id)

func around(id: int, far: int) -> Array[int]:
	var g: int = r.field.grid
	var out: Array[int] = []
	for dz in range(-far, far + 1):
		for dx in range(-far, far + 1):
			var x := id % g + dx
			var z := id / g + dz
			if x >= 0 and z >= 0 and x < g and z < g and (dx != 0 or dz != 0):
				out.append(z * g + x)
	return out

func sides(id: int) -> Array[int]:
	var g: int = r.field.grid
	var out: Array[int] = []
	for to: int in [id + 1, id - 1, id + g, id - g]:
		if to >= 0 and to < g * g and absi(to % g - id % g) <= 1:
			out.append(to)
	return out

## All that can be got to from where one has been.
func walk() -> void:
	while not todo.is_empty():
		var id: int = todo.pop_back()
		var p: Vector2 = r.field.centre(id)
		for q in around(id, 2):
			if r.field.hp[q] == 0:
				continue
			var c: Vector2 = r.field.centre(q)
			r.pos = Vector3(p.x, r.ground(p), p.y)
			r.yaw = atan2(p.x - c.x, p.y - c.y)
			r.pitch = -0.1
			if r.aimed() != q:
				unfit += 1
				continue
			r.field.hit(q, 100000)
			r._fallen(q)
			fell += 1
			for n in around(q, 1):                  # what stood in the way of a body there does no more
				if been[n] == 0:
					for m in sides(n):
						if been[m] == 1:
							come(n, m)
							break
			for m in sides(q):
				if been[m] == 1:
					come(q, m)
					break
		for to in sides(id):
			come(to, id)

func run() -> void:
	r = fresh(1, regions_world)
	var all: int = r.field.clusters.reduce(func(a: int, c: Dictionary) -> int: return a + int(c["size"]), 0)
	been.resize(r.field.grid * r.field.grid)
	var start: int = r.field.at(r.place())
	ok(may(start), "one begins where one can stand")
	been[start] = 1
	todo.append(start)
	walk()
	ok(fell == 100 and r.pen_key(), "in the enclosure: its field, %d plants, and its key" % fell)
	r.pen_at = r.PEN_GONE
	var counts: Array[int] = [fell]
	for n in range(-1, r.plan.gates.size()):
		if n >= 0:
			var where: Dictionary = r.plan.gate_place(r.plan.gates[n])
			var before: Vector2 = where["at"] - (where["through"] as Vector2) * 1.6
			ok(r.next_gate() == n and r.keys_held() > 0 and been[r.field.at(before)] == 1, "key %d is made of what could be reached, and one stands before gate %s with it" % [n + 1, r.plan.gates[n]["id"]])
			r.open_gate(r.plan.gates[n]["id"])
		for id in been.size():                      # the fence that is gone opens a way from everywhere one has been
			if been[id] == 1:
				todo.append(id)
		walk()
		counts.append(fell)
	var left := {}
	for k in r.field.clusters.size():
		if not r.cleared(k):
			left[r.field.clusters[k]["id"]] = int(r.field.clusters[k]["size"]) - r.field.cut[k]
	ok(fell == all and all == 62100 and left.is_empty(), "every one of the %d plants could be got at by hand (%d; after the enclosure and each gate %s) %s" % [all, fell, counts, left])
	ok(range(r.plan.gates.size()).all(func(g: int) -> bool: return r.gate_state(g) == r.CROSSED), "through three gates %s" % [r.ledger["crossed"]])
	var far := 0                                        # and the corn that a rake or a rocket lets fall there (#279): somewhere one can stand it is in reach, with no wall between
	for k in r.field.clusters.size():
		for id: int in r.field.cells_of(k):
			var to: Vector2 = r.field.centre(id)
			far += int(not (around(id, 1) + ([id] as Array[int])).any(func(q: int) -> bool: return been[q] == 1 and to.distance_to(r.field.centre(q)) <= r.pickup() and not r._shut_off(r.field.centre(q), to)))
	ok(far == 0, "and wherever corn can lie, one can come near enough to pick it up (%d where not)" % far)
	var ground := 0
	var dry := 0
	for id in been.size():
		if r.plan.region_at(id) >= 0 and r.plan.walkable(id):
			ground += 1
			dry += been[id]
	ok(dry > ground * 0.9, "and of the ground that can be walked on %d of %d cells" % [dry, ground])
	part("reach")
	done("reach", ["reach"])
