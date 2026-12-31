extends "res://tests/kit.gd"
## Step 53 (#286): corn that is far away is still corn (src/view/corn_view.gd, data/corn.json). That each coarser shape has the outline of a plant and not
## of a fir, that nobody who stands at a line sees a shape go back and forth, that a slow device gets the coarser shapes sooner and once, and that none
## of it moves, adds or hides a plant. No picture is drawn here: how it looks is tests/play.sh far_corn.
const CornView := preload("res://src/view/corn_view.gd")
const ORDER: Array[String] = ["whole", "plain", "thin", "clump", "bare", "hedge"]
const ROWS := 26                           # of a tenth of a metre
var v: Node3D = null
var r: RefCounted = null
var _pieces := 0.0                         # of the last outline: into how many pieces it falls between 0.8 and 2.2 m, all heights together

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	r = let_out(fresh(1, regions_world))
	v = CornView.new()
	v.grow(r.field)
	outlines()
	lines()
	slow_device()
	few_are_fine()
	all_there()
	v.free()
	done("far", ["outlines", "lines", "slow_device", "few_are_fine", "all_there"])

## How much of each tenth of a metre of height a shape covers for an eye beside it, seen from eight sides. Of four plants in one shape only the first is
## looked at (the first part of its triangles): side by side four firs are as broad above as below.
func outline(mesh: ArrayMesh, part_of: int) -> PackedFloat32Array:
	var at: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var by: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var corners := PackedVector3Array()
	if by == null or (by as PackedInt32Array).is_empty():
		corners = at
	else:
		for i: int in by:
			corners.append(at[i])
	corners.resize(corners.size() / part_of)
	_pieces = 0.0
	var out := PackedFloat32Array()
	out.resize(ROWS)
	for side in 8:
		var look := Vector3(cos(side * PI / 8.0), 0.0, sin(side * PI / 8.0))
		for row in ROWS:
			var high := row * 0.1 + 0.05
			var parts: Array = []
			for t in range(0, corners.size(), 3):
				var cut: Array[float] = []
				for e in 3:
					var a := corners[t + e]
					var b := corners[t + (e + 1) % 3]
					if (a.y > high) != (b.y > high):
						cut.append(a.lerp(b, (high - a.y) / (b.y - a.y)).dot(look))
				if cut.size() == 2:
					parts.append([minf(cut[0], cut[1]), maxf(cut[0], cut[1])])
			parts.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
			var end := -INF
			for p: Array in parts:
				out[row] += maxf(0.0, p[1] - maxf(end, p[0])) / 8.0
				_pieces += 1.0 / 8.0 if p[0] > end + 0.01 and row >= 8 and row < 22 else 0.0
				end = maxf(end, p[1])
	return out

func outlines() -> void:
	var middles := {}                                     # how high the middle of all that is seen of it lies, and
	var pieces := {}                                      # into how many pieces it falls at one height: leaves and stems, and air between them
	var tops := {}
	for id in ORDER:
		var o := outline(v.looks[id], 4 if id in ["clump", "bare"] else 1)
		var all := 0.0
		var sum := 0.0
		for row in ROWS:
			all += o[row]
			sum += o[row] * (row * 0.1 + 0.05)
		middles[id] = snappedf(sum / all, 0.01)
		pieces[id] = snappedf(_pieces / 14.0, 0.01)
		var top := 0
		for row in ROWS:
			top = row if o[row] > 0.0 else top
		tops[id] = top
	print("PLAY ", middles, pieces, tops)
	ok(ORDER.all(func(id: String) -> bool: return absf(middles[id] - middles["whole"]) < 0.30), "the weight of every shape is as high as a plant's, whose leaves are over its stem %s" % middles)
	ok(["clump", "bare", "hedge"].all(func(id: String) -> bool: return pieces[id] > 1.45), "and none is one piece from the foot to the tip as a fir is, but stems and leaves with air between them %s" % pieces)
	ok(ORDER.all(func(id: String) -> bool: return tops[id] >= 21 and tops[id] <= 25), "all end at the same height: a field keeps its line against the sky (%s tenths of a metre)" % [tops])
	var many: Array = ORDER.map(func(id: String) -> int: return triangles(v.looks[id]) / (4 if id in v.FAR_LOOKS else 1))
	ok(range(1, 6).all(func(i: int) -> bool: return many[i] <= many[i - 1]) and many[5] <= 2, "each costs no more than the one before it: %s triangles a plant" % [many])
	part("outlines")

func triangles(mesh: ArrayMesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3 if mesh.surface_get_array_index_len(0) > 0 else mesh.surface_get_array_len(0) / 3

func lines() -> void:
	var by: Array = ORDER.map(func(id: String) -> float: return v.from(id))
	ok(range(1, 6).all(func(i: int) -> bool: return by[i] > by[i - 1]) and v.from("none") > by[5], "the shapes follow each other: from %s m" % [by])
	# somebody who sways by a metre at every line: what is drawn is chosen once and stays
	var changes := 0
	for look in ["plain", "thin", "bare", "hedge"]:
		var near_one: bool = look in ["plain", "thin"]
		var of: Array[String] = v.NEAR_LOOKS if near_one else v.FAR_LOOKS
		var now: int = v._look_for(v.from(look) - 1.0, 0, of)
		for i in 40:
			var next: int = v._look_for(v.from(look) + (1.0 if i % 2 == 0 else -0.9), now, of)
			changes += 1 if next != now else 0
			now = next
	ok(changes == 0, "who sways at a line by a metre changes no shape (%d changes)" % changes)
	ok(v._look_for(3.0, 2, v.NEAR_LOOKS) == 0 and v._look_for(100.0, 0, v.FAR_LOOKS) == 2 and v._look_for(20.0, 2, v.FAR_LOOKS) == 0, "who runs over two of them at once has the right one at once")
	part("lines")

func slow_device() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	var w: Node3D = main.view
	var before: float = w.corn.from("bare")
	for i in 1000:
		w.pace(1.0 / 60.0 if i % 3 > 0 else 1.0 / 30.0)          # a third of them late
	ok(w.corn.reach == 1.0, "a frame now and then that takes long changes nothing")
	w.paced = false
	for i in 400:
		w.pace(1.0 / 30.0)
	ok(w.corn.reach == 1.0, "and neither does a slow machine that takes pictures to compare")
	w.paced = true
	w._frames = 0
	w._slow = 0
	w.set("_took", 0.0)
	var after := 0
	while w.corn.reach == 1.0 and after < 1000:
		w.pace(1.0 / 30.0)
		after += 1
	ok(after >= 150 and after <= 360 and w.corn.from("bare") < before * 0.8 and w.corn.from("none") < v.from("none"), "where most frames take long the finer shapes reach less far after %d of them" % after)
	for i in 2000:
		w.pace(1.0 / 120.0)
	ok(w.corn.reach < 1.0, "and it stays so: a picture that keeps changing is worse than either")
	ok(w.paced and root.scaling_3d_scale == 1.0 and w.few == 1.0, "quick enough with that, it is asked for no more")
	for i in 200:                                    # then it gets hot
		w.pace(1.0 / 30.0)
	ok(is_equal_approx(root.scaling_3d_scale, 0.8) and w.few == 0.5 and w.corn.reach < 1.0, "slow again, as a phone that is hot: the world has fewer dots, and less flies")
	for i in 400:
		w.pace(1.0 / 60.0)
	ok(is_equal_approx(root.scaling_3d_scale, 0.8) and not w.paced, "that helps and stays, and there is no more to try")
	w.paced = true                                   # FIXTURE: another device, that shows thirty a second whatever is drawn
	w.set("_before", 0.0)
	w.set("_less", 0)
	w._draw_less("reach", false)
	w._draw_less("sharp", false)
	var said: Array = [[1.0, 1.0, 1.0]]
	for i in 4000:
		w.pace(1.0 / 30.0 + (0.0004 if i % 2 == 0 else -0.0004))
		var now: Array = [snappedf(w.corn.reach, 0.01), snappedf(root.scaling_3d_scale, 0.01), w.few]
		if now != said.back():
			said.append(now)
	ok(said == [[1.0, 1.0, 1.0], [0.72, 1.0, 1.0], [1.0, 1.0, 1.0], [1.0, 0.8, 0.5], [1.0, 1.0, 1.0]] and not w.paced, "a device that shows thirty a second to save its battery keeps all of it: each was tried once and gained nothing %s" % [said])
	main.free()
	part("slow_device")

## In the middle of the largest field: only what is within a few steps is drawn with all its leaves, plant by plant. By squares of ten metres it was eight
## hundred plants and half of what a picture may cost (#287). And who goes there and back has the same picture, wherever the line went.
func few_are_fine() -> void:
	var f: RefCounted = r.field
	var big: Dictionary = f.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0]
	var at := Vector2(float(big["x"]), float(big["z"]))
	var most := 0
	var far_one := 0.0
	for i in 40:
		v.near(at + Vector2(0.45 * i, 0.2 * i), i == 0)
		v.refresh(i == 0, i)
		var fine := 0
		for b in v._big:
			if not v._big[b]["near"]:
				continue
			for n in v._big[b]["small"]:
				for id: String in ["node", "fine"]:
					var node: MultiMeshInstance3D = v._small[n].get(id)
					if node == null or node.multimesh.mesh != v.looks["whole"]:
						continue
					fine += node.multimesh.visible_instance_count
					var all: PackedFloat32Array = node.multimesh.buffer
					for k in node.multimesh.visible_instance_count:
						far_one = maxf(far_one, Vector2(all[k * v.ROW + 3], all[k * v.ROW + 11]).distance_to(at + Vector2(0.45 * i, 0.2 * i)))
		most = maxi(most, fine)
	ok(most > 100 and most <= 340 and far_one < v.from("plain") + 2.0, "in the middle of 10,000 at most %d plants are drawn with every leaf, none of them more than %.1f m away" % [most, far_one])
	part("few_are_fine")

func all_there() -> void:
	var f: RefCounted = r.field
	var stands: int = Array(f.hp).reduce(func(n: int, h: int) -> int: return n + (1 if h > 0 else 0), 0)
	var wrong := 0
	var at: Vector2 = r.place()
	v.near(at, true)
	v.refresh(true)
	for go in [0.0, 1.0]:
		v.reach = 1.0 - 0.28 * go
		for i in 60:
			at += Vector2(1.9, -0.7) if go == 0.0 else Vector2(-1.7, 0.9)
			v.near(at)
			v.refresh()
			wrong += 1 if v.drawn() != stands else 0
	ok(stands == 62100 and wrong == 0, "every plant is in the picture once at each of 120 places of a run, with either reach (%d)" % stands)
	var hole := 0
	for id: int in f.cells_of(4):
		if hole < 300:
			f.hit(id, 100000)
			v.fell(id)
			hole += 1
	for i in 60:
		v.refresh(false, i)
	ok(v.drawn() == stands - hole, "and what is cut far away is gone from it (%d)" % hole)
	v.reach = 1.0
	part("all_there")
