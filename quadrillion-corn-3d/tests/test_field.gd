extends "res://tests/kit.gd"
## The fields: every one has exactly the plants its size says, they close the hub in, and what is cut is open and counted once.
const CornView := preload("res://src/view/corn_view.gd")
const SIZES := [3000, 5000, 7000, 10000]
## The map of the game's own seed. When this number changes, plants of old saves are other plants: raise SCHEMA in src/save.gd, then write the new one here.
const MAP := 2975785019                   # of 0.1.2 and before: thirteen fields
const MAP_NOW := 2069411872
const Throw := preload("res://tests/throw.gd")

func _init() -> void:
	_sizes()
	_closed()
	_border()
	_whole_field()
	_route()
	_drawn()
	_first_field()
	_older_land()
	done("field", ["sizes", "closed", "border", "whole field", "route", "drawn", "first field", "older land"])

## Step 16: the starter field. A hundred plants before the door, a field like the others: it stands in the way, is cut plant by plant, counts to a
## hundred once, and gives what it gives while one is in it and for good when it is cut.
func _first_field() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	var k: int = f.starter()
	var mine: Array = range(f.hp.size()).filter(func(i: int) -> bool: return f.cluster_of[i] == k + 1)
	ok(r.where() == "hub" and r.aimed() < 0, "a new game begins before it, a step out of reach")
	steps(r, 12, {"move": Vector2(0, 1)})
	ok(r.aimed() >= 0 and f.cluster_of[r.aimed()] == k + 1 and r.zone == k and r.local("harvest") == 30 and r.lasting.is_empty(), "after a fifth of a second of walking a plant of it is in reach, and its 0.3%% of harvest speed count while one is there")
	steps(r, 240, {"move": Vector2(0, 1), "jump": true})
	ok(r.pos.z > 0.2 and r.harvested == 0, "it stands in the way: walking and jumping on do not lead through it (z %.2f)" % r.pos.z)
	var open := _flood(f.grid, f.at(r.place()), func(id: int) -> bool: return f.hp[id] == 0)
	ok(["machine", "stall"].all(func(b: String) -> bool: return open[f.at(Vector2(r.data[b]["x"], float(r.data[b]["z"]) + float(r.data[b]["half_z"]) + 0.6))] == 1) and open[f.at(Vector2(0.4, 4.6))] == 1 and open[f.at(Vector2(0.4, -8.8))] == 1, "round it the machine, the stall, the house and the first large field are reached without cutting anything")
	r.yaw = 0.0
	r.pos = Vector3(0.4, 0, 1.0)
	var first: int = r.aimed()
	steps(r, 61, {"harvest": true})
	ok(f.hp[first] == 20, "two blows leave a plant of it at 20")
	var saved: Dictionary = Save.exact(Save.plain(r.to_save()))
	var again := fresh()
	again.from_save(saved)
	ok(again.field.hp == f.hp and again.field.hp[first] == 20 and not again.old_land and again.pos == r.pos, "saved and read again, it is hurt as it was and nobody is moved")
	for i in 99:
		f.hit(mine[i] if mine[i] != first else mine[99], 100)
	r._count_up()
	ok(f.cut[k] == 99 and not r.cleared(k) and r.lasting.is_empty(), "ninety-nine cut: nothing is given yet")
	var since: int = r.news_count
	steps(r, 70, {"harvest": true})
	ok(f.cut[k] == 100 and r.cleared(k) and told(r, since).count("cleared") == 1 and r.lasting == {"harvest": 30} and r.local("harvest") == 0 and r.bonus("harvest") == 30, "the last plant: cleared once, 0.3%% for good, and not twice while one stands there")
	steps(r, 90, {"harvest": true, "move": Vector2(0, 1)})
	ok(told(r, since).count("cleared") == 1 and f.cut[k] == 100 and r.bonus("harvest") == 30 and r.local("harvest") == 0 and r.pos.z < -0.5 and r.pos.z > -7.0, "walking through where it stood gives nothing again, and the way is open")
	again = fresh()
	again.from_save(Save.exact(Save.plain(r.to_save())))
	ok(again.cleared(k) and again.lasting == {"harvest": 30} and again.field.cut[k] == 100, "read again, it is cut and its bonus is there")
	# with a large one: both count, each its own
	var big := fresh()
	for id: int in range(big.field.hp.size()):
		if big.field.cluster_of[id] in [1, k + 1]:
			big.field.hit(id, 100)
	big._count_up()
	ok(big.field.cut[0] == 3000 and big.field.cut[k] == 100 and big.lasting == {"harvest": 60} and big.field.hp.count(100) == 62100 - 3100, "the starter and the first large field cut: 3,000 and 100, each counted for itself, 0.6%% together")
	# one blast into both at once
	var both := fresh()
	both.tools = {"rocket": true}
	both.held = "rocket"
	for id: int in range(both.field.hp.size()):          # what is left: the northmost row of the starter and the southmost rows of the large field
		if both.field.cluster_of[id] == k + 1 and id / both.field.grid != f.clusters[k]["box"][1]:
			both.field.hit(id, 100)
	both._count_up()
	both.pos = Vector3(-0.8, 0, -4.0)
	both.yaw = 0.0
	both.pitch = Throw.pitch_for(both, 4.2)
	var had: Array = [both.field.cut[0], both.field.cut[k]]
	since = both.news_count
	steps(both, 200, {"harvest": true})
	ok(both.field.cut[k] > had[1] and both.field.cut[0] > had[0] and both.field.cut[0] + both.field.cut[k] - had[0] - had[1] == both.harvested, "one rocket cuts plants of both fields at once, and each field counts its own (%d and %d)" % [both.field.cut[k] - had[1], both.field.cut[0] - had[0]])
	part("first field")

## A save of 0.1.2 or before: the same thirteen fields, no starter. Everything it has is where it was; the starter field is new and whole.
func _older_land() -> void:
	var was := fresh(1, func(d: Dictionary) -> void: d["world"].erase("starter"))
	ok(was.field.clusters.size() == 13 and was.field.mark() == MAP, "without the starter the data makes the map of the first saves")
	was.pos = Vector3(0.4, 0, -8.9)
	was.yaw = 0.0
	steps(was, 400, {"harvest": true, "move": Vector2(0, 1)})
	for id: int in range(was.field.hp.size()):
		if was.field.cluster_of[id] == 2:
			was.field.hit(id, 100)
	was._count_up()
	was.cleared_at = {"f02": was.tick}
	was.cents = 4242
	was.pos = Vector3(-0.8, 0, -3.0)                   # in the yard, where the starter field is now
	var old: Dictionary = Save.exact(Save.plain(was.to_save()))
	old.erase("econ")
	var now := fresh()
	now.from_save(old)
	var k: int = now.field.starter()
	ok(now.old_land and now.field.cut[k] == 0 and range(now.field.hp.size()).all(func(i: int) -> bool: return now.field.hp[i] == (100 if now.field.cluster_of[i] == k + 1 else was.field.hp[i])), "every plant of the thirteen fields is as it was, to the blow, and the starter stands whole")
	ok(Array(now.field.cut).slice(0, 13) == Array(was.field.cut) and now.lasting == was.lasting and now.cleared_at == was.cleared_at and [now.cents, now.harvested, now.corn] == [was.cents, was.harvested, was.corn], "counts, what was cleared and when, the bonus, the money and the bags are as they were")
	ok(now.pos == Vector3(0.4, 0, 2.0) and not now.field.standing(now.field.at(now.place())), "who stood where the corn is now stands before the door")
	var far := fresh()
	old["pos"] = Vector3(40.0, 0, -30.0)
	old["corn_now"] = was.field.hp.compress(FileAccess.COMPRESSION_ZSTD)
	far.from_save(old)
	ok(far.old_land and far.pos == Vector3(40.0, 0, -30.0), "who stood elsewhere is not moved")
	var twice := fresh()
	twice.from_save(Save.exact(Save.plain(now.to_save())))
	ok(not twice.old_land and twice.field.hp == now.field.hp, "saved by this build it is a save of today's map")
	var other := fresh()
	old["map"] = 12345
	other.from_save(old)
	ok(not other.old_land and other.field.hp.count(100) == 62100 and other.cents == 4242, "the corn of any other map is still not laid over this one")
	part("older land")

func _seeded(n: int) -> RefCounted:
	return fresh(1, func(d: Dictionary) -> void: d["world"]["seed"] = n)

## The cells one can reach from a cell by sides, where `may` says so.
func _flood(g: int, from: int, may: Callable) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(g * g)
	var todo := PackedInt32Array([from])
	seen[from] = 1
	var i := 0
	while i < todo.size():
		var id := todo[i]
		i += 1
		for to: int in [id + 1, id - 1, id + g, id - g]:
			if to >= 0 and to < g * g and seen[to] == 0 and may.call(to):
				seen[to] = 1
				todo.append(to)
	return seen

func _planted(f: RefCounted) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(f.clusters.size() + 1)
	for id in f.cluster_of.size():
		if f.hp[id] > 0:
			out[f.cluster_of[id]] += 1
	return out

func _sizes() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	ok(f.mark_before_starter() == MAP, "without the starter field the map is the one the first saves were made on (%d)" % f.mark_before_starter())
	ok(f.mark() == MAP_NOW, "and with it the one of today's (%d)" % f.mark())
	var sk: int = f.starter()
	ok(sk == 13 and f.clusters[sk]["id"] == "f00" and int(f.clusters[sk]["size"]) == 100 and range(13).all(func(k: int) -> bool: return f.clusters[k]["id"] == "f%02d" % (k + 1)), "the starter field is the fourteenth and is called f00; the thirteen before it keep their places and names")
	var cells: Array = range(f.hp.size()).filter(func(i: int) -> bool: return f.cluster_of[i] == sk + 1)
	ok(cells.size() == 100 and cells.all(func(i: int) -> bool: return f.hp[i] == 100 and f.in_hub(r.data["world"]["hub"], f.centre(i))) and f.clusters[sk]["box"] == [cells[0] % f.grid, cells[0] / f.grid, cells[-1] % f.grid, cells[-1] / f.grid], "it is exactly a hundred standing plants, ten by ten, in the yard")

	ok(fresh(99).field.mark() == f.mark(), "the player's luck does not change the map")
	ok(_seeded(8).field.mark() != f.mark(), "another world's seed does")
	ok(f.shares(r.data["world"]["fields"]["sizes"], 13) == PackedInt32Array([6, 4, 2, 1]), "of 13 fields 6, 4, 2 and 1 are of 3,000, 5,000, 7,000 and 10,000: the larger the rarer")
	var wrong: Array = []
	var broken: Array = []
	for n in [int(r.data["world"]["seed"]), 1, 2, 3, 4, 5, 6, 8, 9, 10]:
		f = _seeded(n).field
		var got := _planted(f)
		for k in f.clusters.size():
			if got[k + 1] != int(f.clusters[k]["size"]) or not int(f.clusters[k]["size"]) in (SIZES if k != f.starter() else [100]):
				wrong.append([n, k, got[k + 1]])
		var ids: Array = f.clusters.map(func(c: Dictionary) -> String: return c["id"])
		if ids.size() != 14 or ids.any(func(i: String) -> bool: return ids.count(i) != 1):
			broken.append(n)
	ok(wrong.is_empty(), "in ten worlds every field has exactly as many plants as its size says %s" % [wrong])
	ok(broken.is_empty(), "and fourteen names, each once %s" % [broken])
	f = r.field
	var g: int = f.grid
	var pieces := true
	var boxes := true
	for k in f.clusters.size():
		var first: int = f.cluster_of.find(k + 1)
		var piece := _flood(g, first, func(id: int) -> bool: return f.cluster_of[id] == k + 1)
		pieces = pieces and piece.count(1) == int(f.clusters[k]["size"])
		var box := [g, g, -1, -1]
		for id in f.cluster_of.size():
			if f.cluster_of[id] == k + 1:
				box = [mini(box[0], id % g), mini(box[1], id / g), maxi(box[2], id % g), maxi(box[3], id / g)]
		boxes = boxes and box == f.clusters[k]["box"]
	ok(pieces, "every field is one piece")
	ok(boxes, "and lies in the box it says, to the cell")
	part("sizes")

func _closed() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	var g: int = f.grid
	var open := _flood(g, f.at(r.place()), func(id: int) -> bool: return f.hp[id] == 0)
	var out := 0
	for id in open.size():
		if open[id] == 1 and not f.in_hub(r.data["world"]["hub"], f.centre(id)):
			out += 1
	ok(out == 0, "a new game begins shut in by corn on every side")
	ok(f.cluster_of[front(r)] - 1 == f.starter() and f.centre(front(r)).distance_to(r.place()) < 2.6 and f.centre(front(r)).distance_to(r.place()) > float(r.data["hand"]["reach_m"]), "the field one looks at first is the starter, a step beyond the hand's reach")
	ok(r._deepest(r.place()) == Vector2.ZERO, "and one stands in nothing")
	var home := _flood(g, f.at(r.place()), func(id: int) -> bool: return f.in_hub(r.data["world"]["hub"], f.centre(id)))
	ok(home[f.at(Vector2(0, 5))] == 1, "the hub is one piece with the house in it")
	part("closed")

## Two plants that stand side by side and belong to two fields.
func _pair(f: RefCounted) -> Array:
	for id in range(f.grid, f.hp.size() - f.grid):
		for to: int in [id + 1, id + f.grid]:
			if f.hp[id] > 0 and f.hp[to] > 0 and f.cluster_of[id] != f.cluster_of[to]:
				return [id, to]
	return []

func _border() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	var two := _pair(f)
	var a: int = f.cluster_of[two[0]] - 1
	var b: int = f.cluster_of[two[1]] - 1
	ok(f.hit(two[0], 100) and f.cut[a] == 1 and f.cut[b] == 0, "a plant at a border counts for its own field")
	ok(f.hit(two[1], 100) and f.cut[a] == 1 and f.cut[b] == 1, "and its neighbour for the other")
	ok(not f.hit(two[0], 100) and not f.hit(two[1], 100) and f.cut[a] == 1 and f.cut[b] == 1, "none of them twice")
	var at: Vector2 = f.centre(two[0])
	r.pos = Vector3(at.x, 0, at.y)
	ok(r.here() == a, "standing on the one side it is the one field")
	at = f.centre(two[1])
	r.pos = Vector3(at.x, 0, at.y)
	ok(r.here() == b, "one step on it is the other")
	var c := fresh()
	stand_before(c, front(c), 1.2)
	ok(c.here() == c.field.cluster_of[front(c)] - 1, "from the hub, a field with a plant in reach is already the field one is at")
	stand_before(c, front(c), 6.0)
	ok(c.here() == -1, "and away from it one is at none")
	part("border")

func _whole_field() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	var k: int = f.clusters.find(f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0])
	var plants := PackedInt32Array()
	for id in f.cluster_of.size():
		if f.cluster_of[id] == k + 1:
			plants.append(id)
	ok(plants.size() == 10000, "a field of ten thousand")
	ok(f.hit(plants[0], 100) and f.cut[k] == 1, "its first plant is one of 10,000")
	var fell := 1
	for i in range(1, 9999):
		fell += 1 if f.hit(plants[i], 100) else 0
	ok(fell == 9999 and f.cut[k] == 9999, "one before the end it is 9,999")
	ok(f.hit(plants[9999], 100) and f.cut[k] == 10000 and f.cut[k] == int(f.clusters[k]["size"]), "the last plant makes it whole")
	var again := 0
	for id in plants:
		again += 1 if f.hit(id, 100) else 0
	ok(again == 0 and f.cut[k] == 10000, "nothing in it can be cut again")
	var others := 0
	for i in f.cut.size():
		others += f.cut[i] if i != k else 0
	ok(others == 0 and f.hp.count(100) == 52100, "and no other field lost a plant")
	# across the empty field: no wall that is not seen
	var box: Array = f.clusters[k]["box"]
	var row: int = (int(box[1]) + int(box[3])) / 2
	var cells := range(int(box[0]), int(box[2]) + 1).filter(func(cx: int) -> bool: return f.cluster_of[row * f.grid + cx] == k + 1)
	var from: Vector2 = f.centre(row * f.grid + cells[0])
	var to: Vector2 = f.centre(row * f.grid + cells[-1])
	r.pos = Vector3(from.x, 0, from.y)
	r.yaw = -PI / 2.0
	var most := int((to.x - from.x) / 4.6 * 60.0) + 30
	var n := 0
	while r.pos.x < to.x and n < most:
		r.step(want({"move": Vector2(0, 1)}))
		n += 1
	ok(r.pos.x >= to.x and absf(r.pos.z - from.y) < 0.001, "one walks %.0f m straight across it at the full pace" % (to.x - from.x))
	part("whole field")

## A way cut by hand from the hub through a field, over a border and through the next to the meadow outside.
func _route() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	var start := front(r)
	stand_before(r, start, 1.0)
	var fields: Array = []
	var stuck := 0
	var was: float = r.pos.z
	while r.tick < 60 * 60 * 20:
		r.step(want({"move": Vector2(0, 1), "harvest": true}))
		if r.here() >= 0 and not r.here() in fields:
			fields.append(r.here())
		if f.at(r.place()) >= 0 and f.cluster_of[f.at(r.place())] == 0 and r.pos.z < f.centre(start).y - 20.0:
			break
		stuck = stuck + 1 if r.pos.z > was - 0.0001 else 0
		was = r.pos.z
		if stuck > 260:                            # three blows are 120 ticks, and the next plant a few more
			break
	ok(fields.size() >= 2 and stuck <= 260, "straight on through %d fields to the open ground outside, %d plants" % [fields.size(), r.harvested])
	ok(r.harvested == r.corn and r.harvested == Array(f.cut).reduce(func(a: int, b: int) -> int: return a + b), "each cut plant is one corn and one count")
	ok(r.harvested == f.hp.count(0) - f.cluster_of.count(0), "and one empty cell")
	r.yaw = PI
	var from: float = r.pos.z
	for i in 60 * 60:
		r.step(want({"move": Vector2(0, 1)}))
		if r.pos.z > f.centre(start).y + 1.0:
			break
	ok(r.pos.z > f.centre(start).y + 1.0, "and the way back to the hub is open: %.0f m" % (r.pos.z - from))
	# from every place at the edge of the hub, also from between two rows and turned a little: who holds both buttons goes on
	var least := 1000
	for x: float in [0.0, 0.1, 0.2, 0.4, 0.6, 0.79]:
		for turn: float in [0.0, 0.05, -0.2]:
			r = fresh()
			r.pos = Vector3(x, 0.0, -8.0)
			r.yaw = turn
			for i in 60 * 60:
				r.step(want({"move": Vector2(0, 1), "harvest": true}))
			least = mini(least, r.harvested)
	ok(least >= 15, "in a minute of walking and striking nobody gets stuck between two rows (the least was %d plants)" % least)
	# the rim of the world
	r = fresh()
	var half: float = f.grid * f.cell * 0.5
	r.pos = Vector3(0.0, 0.0, -half + 1.0)
	steps(r, 120, {"move": Vector2(0, 1), "jump": true})
	ok(absf(r.pos.z - (-half + 0.28)) < 0.01, "the world ends at its fence")
	part("route")

func _drawn() -> void:
	var r := fresh()
	var f: RefCounted = r.field
	var v := CornView.new()
	v.grow(f)
	v.near(r.place(), true)
	v.refresh(true)
	ok(v.drawn() == 62100, "every plant that stands is in the picture")
	ok(v.get_child_count() < 800, "with %d nodes for 62,100 plants" % v.get_child_count())
	# plants at the joints of the squares
	var g: int = f.grid
	var cut := 0
	for id in f.hp.size():
		if f.hp[id] > 0 and (id % g % 12 in [0, 11] or id / g % 12 in [0, 11]) and f.centre(id).distance_to(r.place()) < 40.0:
			f.hit(id, 100)
			v.fell(id)
			cut += 1
	var turns := 0
	while v.drawn() != 62100 - cut and turns < 200:
		v.near(r.place())
		v.refresh()
		turns += 1
	ok(v.drawn() == 62100 - cut and turns < 60, "%d plants cut at the joints of the squares are gone from it after %d ticks" % [cut, turns])
	# a walk across the world, with corn near and far falling
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var at: Vector2 = r.place()
	for i in 1200:
		at += Vector2(0.077, -0.05) if i < 700 else Vector2(-0.077, 0.03)
		for n in 6:
			var id := rng.randi_range(0, g * g - 1)
			if f.hit(id, 100):
				v.fell(id)
				cut += 1
		v.near(at)
		v.refresh()
	for i in 200:
		v.near(at)
		v.refresh()
	ok(v.drawn() == 62100 - cut, "after a walk through them with %d cut the picture is the field still (%d)" % [cut, v.drawn()])
	var most := 0
	for i in 2600:                                 # from one end of the world to the other: what is behind is given up
		v.near(Vector2(-130.0 + i * 0.1, 22.0))
		v.refresh()
		if i % 20 == 0:
			most = maxi(most, v._small.values().filter(func(s: Dictionary) -> bool: return s["node"] != null).size())
	ok(most <= 100 and v.drawn() == 62100 - cut, "across the whole world there are never more than %d small squares, and nothing is missing" % most)
	v.free()
	part("drawn")
