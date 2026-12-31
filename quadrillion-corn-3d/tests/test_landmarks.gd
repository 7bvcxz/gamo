extends "res://tests/kit.gd"
## Step 29 (#262): trees, large rocks, water and bridges. Each tree and rock is one entry of one list: a solid of the rules and a thing in the
## picture, at the same place. Water is where nobody walks, and where one walks there is no water. A bridge is walked over both ways. None of it
## changes what is cut, earned, opened or found. The world of regions is DEVELOPMENT.
const WEST := PI * 0.5
const NORTH := 0.0
const EAST := -PI * 0.5
const SOUTH := PI
const MAP_MARK := 2975393486               # the corn of the plan regions-1: the art of this step has not moved a plant

func plan_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))

func regions(change := Callable()) -> RefCounted:
	return let_out(fresh(1, func(d: Dictionary) -> void:
		d["world"]["layout"] = "regions"
		d["world_plan"] = plan_data()
		if change.is_valid():
			change.call(d)))      # (what is asked here is not about the enclosure a farm begins in: tests/test_pen.gd)

func opened() -> RefCounted:
	var r := regions()
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}      # FIXTURE: every gate open and passed
	r._fence_up()
	return r

func put(r: RefCounted, x: float, z: float, yaw: float) -> void:
	r.pos = Vector3(x, r.ground(Vector2(x, z)), z)
	r.yaw = yaw
	r.pitch = 0.0
	r.going = Vector2.ZERO
	r.rising = 0.0
	r.holding = false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	the_list()
	they_are_solid()
	water()
	bridges()
	nothing_is_shut_off()
	await in_the_scene()
	done("landmarks", ["the_list", "they_are_solid", "water", "bridges", "nothing_is_shut_off", "in_the_scene"])

func the_list() -> void:
	var r := regions()
	var p: RefCounted = r.plan
	var f: RefCounted = r.field
	var count := {}
	for l: Dictionary in r.landmarks:
		count[l["kind"]] = int(count.get(l["kind"], 0)) + 1
	ok(count == {"great_oak": 3, "windmill": 1, "lighthouse": 1, "oak": 66, "boulder": 37, "pine": 22, "palm": 16} and r.landmarks.size() == 146, "146 landmarks: a windmill, a lighthouse, three great oaks, 66 oaks, 22 pines, 16 palms, 37 boulders (%s)" % [count])
	var again := regions()
	var same: bool = again.landmarks.size() == r.landmarks.size()
	for i in mini(again.landmarks.size(), r.landmarks.size()):
		same = same and again.landmarks[i] == r.landmarks[i]
	ok(same and regions().field.mark() == MAP_MARK, "listed again they are the same, each at the same place and as large; and the corn stands where it stood before there were any (map %d)" % MAP_MARK)
	var wrong: Array = []
	var nearest := INF
	for l: Dictionary in r.landmarks:
		var at := Vector2(l["x"], l["z"])
		var c: int = f.at(at)
		var col: int = c % f.grid
		var row: int = c / f.grid
		var why := ""
		if not int(p.ground[c]) in [p.OPEN, p.TREES, p.SAND]:
			why = "on ground kept for something else (%d)" % p.ground[c]
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var n: int = (row + dz) * f.grid + col + dx
				if f.cluster_of[n] != 0:
					why = "within three cells of corn"
				if int(p.ground[n]) in [p.LANE, p.WATER, p.BRIDGE, p.ROCK, p.HUB]:
					why = "within three cells of a lane, water, a bridge, rock or the yard"
		for g: Dictionary in p.gates:
			if (p.gate_place(g)["at"] as Vector2).distance_to(at) < 12.0:
				why = "near a gate"
		if p.slope(at) > 0.4:
			why = "on a slope"
		for o: Dictionary in r.landmarks:
			if o != l:
				nearest = minf(nearest, at.distance_to(Vector2(o["x"], o["z"])))
		if why != "":
			wrong.append("%s at %s: %s" % [l["kind"], at, why])
	ok(wrong.is_empty(), "none stands in corn or within three cells of it, on a lane, by water or a bridge, on rock, in the yard, within 12 m of a gate, or on a slope%s" % ("" if wrong.is_empty() else ": %s" % [wrong.slice(0, 3)]))
	ok(nearest >= 3.2, "and no two are nearer to each other than %.1f m" % nearest)
	var by_region := {}
	for l: Dictionary in r.landmarks:
		var id: String = p.regions[p.region_at(f.at(Vector2(l["x"], l["z"])))]["id"]
		by_region[id] = (by_region.get(id, {}) as Dictionary).merged({l["kind"]: true})
	ok((by_region["homestead"] as Dictionary).has("great_oak") and (by_region["hills"] as Dictionary).has("great_oak") and (by_region["ridge"] as Dictionary).keys() == ["pine", "boulder"] and (by_region["coast"] as Dictionary).has("palm") and not (by_region["coast"] as Dictionary).has("pine"), "each region has its own: oaks and a great oak in Homestead and the Hills, pines and boulders on the Ridge, palms at the Coast")
	ok(fresh().landmarks.is_empty() and fresh().solids.size() == regions().solids.size() - 147, "the published world of two rings has none (nor the robot's shed)")
	part("the_list")

func they_are_solid() -> void:
	var r := opened()
	var matched := 0
	for l: Dictionary in r.landmarks:
		var i: int = r.solids.find(l["solid"])
		if i >= 0 and is_equal_approx(r.heights[i], float(l["high"]) + r.ground((l["solid"] as Rect2).get_center())):
			matched += 1
	ok(matched == 146, "each is a solid of the rules, its own square of ground, as high as it stands over the ground there")
	var dummies: Array = r.data["dummies"]
	ok(r.solids.size() > dummies.size() and r.solids[-1].get_center().distance_to(Vector2(float(dummies[-1]["x"]), float(dummies[-1]["z"]))) < 0.01, "(the practice dummies are still the last of the solids, where a shot looks for them)")
	var through := 0
	var tried := 0
	for kind: String in ["oak", "great_oak", "pine", "palm", "boulder", "windmill", "lighthouse"]:
		var some: Array = r.landmarks.filter(func(l: Dictionary) -> bool: return l["kind"] == kind).slice(0, 4)
		for l: Dictionary in some:
			var box: Rect2 = l["solid"]
			for way: Array in [[Vector2(-1.5, 0), EAST], [Vector2(1.5, 0), WEST], [Vector2(0, 1.5), NORTH], [Vector2(0, -1.5), SOUTH]]:
				var from: Vector2 = box.get_center() + (way[0] as Vector2) + (way[0] as Vector2).normalized() * box.size.x * 0.5
				put(r, from.x, from.y, way[1])
				for i in 90:
					r.step(want({"move": Vector2(0, 1), "jump": i % 20 == 5}))
					through += 1 if box.grow(0.27).has_point(r.place()) else 0
				tried += 1
	ok(through == 0 and tried == 84, "%d walks straight at a tree's trunk, a boulder, the windmill or the lighthouse, from four sides, jumping: the body is never inside one" % tried)
	var rock: Dictionary = r.landmarks.filter(func(l: Dictionary) -> bool: return l["kind"] == "boulder")[0]
	var at: Vector2 = (rock["solid"] as Rect2).get_center()
	r.tools = {"gun": true}
	r.held = "gun"
	r.corn = 20
	put(r, at.x + 4.0, at.y, WEST)
	r.pitch = -0.12
	var seq: int = r.news_count
	steps(r, 100, {"harvest": true})
	var stopped: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seq and n["kind"] == "spent" and n["by"] == "wall")
	ok(stopped.size() >= 5 and stopped.all(func(n: Dictionary) -> bool: return absf(float(n["at"][0]) - (rock["solid"] as Rect2).end.x) < 0.3), "popcorn shot at a boulder from 4 m stops at it (%d of them)" % stopped.size())
	var tree: Dictionary = r.landmarks.filter(func(l: Dictionary) -> bool: return l["kind"] == "great_oak")[0]
	var trunk: Vector2 = (tree["solid"] as Rect2).get_center()
	put(r, trunk.x + 3.0, trunk.y, WEST)
	ok(r._meets(r.eye(), r.eye() + Vector3(-6, 0, 0)).has("i") and not r._meets(r.eye() + Vector3(0, 0, 2.0), r.eye() + Vector3(-6, 0, 2.0)).has("i"), "a look at the great oak's trunk meets it, and one two metres beside it does not: the crown is no wall")
	part("they_are_solid")

func water() -> void:
	var r := opened()
	var p: RefCounted = r.plan
	var f: RefCounted = r.field
	var level: float = p.ground_is("water_m")
	var under := 0
	var ankle := 0
	var wet_walk := 0
	var dry_shut := 0
	var edges := 0
	for c in p.ground.size():
		if p.region_of[c] == 0:
			continue
		var at: Vector2 = f.centre(c)
		if p.walkable(c) and p.ground[c] != p.BRIDGE and p.floor_at(at) < level - 0.02:
			ankle += 1                                 # ground one may walk on that lies under the water
			under += 1 if p.floor_at(at) < level - 0.2 else 0
		if p.ground[c] == p.WATER:
			wet_walk += 1 if p.walkable(c) else 0
			for d: int in [1, -1, f.grid, -f.grid]:
				if p.walkable(c + d) and p.ground[c + d] != p.BRIDGE and p.region_of[c + d] == p.region_of[c]:      # (in the same region: across a region's edge there is a fence)
					edges += 1
					var between: Vector2 = (at + f.centre(c + d)) * 0.5
					dry_shut += 1 if p.height(between) > level + 0.05 else 0      # an edge where one is stopped and sees no water
	ok(under == 0 and ankle <= 1 and wet_walk == 0, "no water may be walked on, and no ground that may be walked on lies under it (%d cell lies 15 cm under, where the creek meets the sea)" % ankle)
	ok(dry_shut <= 16 and edges > 400, "of the %d places where walkable ground meets water, the water is there to be seen at all but %d: two corners by fences, the creek's southern end and the sea's western end" % [edges, dry_shut])
	var wet := 0
	for s: Array in [[118.0, -150.0, EAST], [118.0, -100.0, EAST], [60.0, -204.0, NORTH], [-20.0, -204.0, NORTH], [4.0, -130.0, EAST], [16.0, -150.0, WEST], [4.0, -230.0, EAST]]:
		put(r, s[0], s[1], s[2])
		for i in 200:
			r.step(want({"move": Vector2(0, 1), "jump": i % 30 == 3}))
			wet += 1 if p.ground[f.at(r.place())] == p.WATER or r.ground(r.place()) < level - 0.02 else 0
	ok(wet == 0, "seven walks into the sea and the creek, jumping: nobody is ever in the water, or on ground under it")
	part("water")

func bridges() -> void:
	var r := opened()
	var crossed := 0
	for z: float in [-72.0, -161.6]:
		for way: Array in [[2.0, EAST, 20.0], [21.0, WEST, 3.0]]:
			put(r, way[0], z, way[1])
			var deck := 0.0
			for i in 320:
				r.step(want({"move": Vector2(0, 1)}))
				if r.pos.x > 6.5 and r.pos.x < 15.9:
					deck = maxf(deck, absf(r.pos.y))
			crossed += 1 if (r.pos.x > float(way[2]) if way[1] == EAST else r.pos.x < float(way[2])) and deck < 0.001 else 0
	ok(crossed == 4, "both bridges are walked over, each from the west and from the east, on the deck all the way")
	put(r, 11.2, -72.0, NORTH)
	steps(r, 60, {"move": Vector2(0, 1), "jump": true})
	var north: float = r.pos.z
	put(r, 11.2, -72.0, SOUTH)
	steps(r, 60, {"move": Vector2(0, 1), "jump": true})
	ok(north > -73.61 and r.pos.z < -70.39 and r.ground(r.place()) == 0.0, "from the middle of a bridge nobody steps or jumps off its side into the creek: its rails are where the water is")
	part("bridges")

## With every gate open: no tree or rock stands in a way. Every field and every gate is walked up to without cutting a plant.
func nothing_is_shut_off() -> void:
	var r := opened()
	var p: RefCounted = r.plan
	var f: RefCounted = r.field
	var shut := PackedByteArray()
	shut.resize(f.grid * f.grid)
	for s: Rect2 in r.solids:
		var big := s.grow(0.28)
		for cz in range(f.column(big.position.y), f.column(big.end.y) + 1):
			for cx in range(f.column(big.position.x), f.column(big.end.x) + 1):
				shut[cz * f.grid + cx] = 1                # a cell that a solid reaches into, by a body's width: counted as closed, which is more than true
	var seen := PackedByteArray()
	seen.resize(f.grid * f.grid)
	var from: int = f.at(r.place())
	var todo := PackedInt32Array([from])
	seen[from] = 1
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		for d: int in [1, -1, f.grid, -f.grid]:
			var n := c + d
			if seen[n] != 0 or shut[n] != 0 or not p.walkable(n) or f.standing(n) or absf(p.floor_at(f.centre(n)) - p.floor_at(f.centre(c))) > p.ground_is("step_m"):
				continue
			if p.region_at(n) != p.region_at(c) and p.gate_between(c, n) < 0:
				continue
			seen[n] = 1
			todo.append(n)
	var missed: Array = []
	for k in f.clusters.size():
		var touched := false
		for c in f.cells_of(k):
			if [1, -1, f.grid, -f.grid].any(func(d: int) -> bool: return seen[c + d] != 0):
				touched = true
				break
		if not touched:
			missed.append(f.clusters[k]["id"])
	var gates_ok := true
	for g: Dictionary in p.gates:
		var where: Dictionary = p.gate_place(g)
		for side: float in [-2.0, 2.0]:
			gates_ok = gates_ok and seen[f.at((where["at"] as Vector2) + (where["through"] as Vector2) * side)] != 0
	ok(missed.is_empty() and gates_ok, "with the trees and rocks standing, every field and both sides of every gate are walked up to without cutting a plant (not: %s)" % [missed])
	var hidden := 0
	for k in f.clusters.size():
		for c in f.cells_of(k):
			hidden += 1 if shut[c] != 0 else 0
	ok(hidden == 0 and f.hp.count(100) == 62100, "and no plant of the 62,100 has a tree or a rock on it or against it")
	part("nothing_is_shut_off")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func in_the_scene() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                       # FIXTURE: straight into the game
	main.world_layout = "regions"
	main.world_open = true
	main.luck_seed = 3
	root.add_child(main)
	await ticks(2)
	main.new_game(true)
	await ticks(4)
	var r: RefCounted = main.rules
	var v: Node3D = main.view
	var same: bool = v.landmarks != null and v.landmarks.places.size() == r.landmarks.size()
	for i in mini(r.landmarks.size(), v.landmarks.places.size() if v.landmarks != null else 0):
		same = same and v.landmarks.places[i] == [r.landmarks[i]["kind"], r.landmarks[i]["x"], r.landmarks[i]["z"]]
	ok(same and v.landmarks.shown == {"great_oak": 3, "windmill": 1, "lighthouse": 1, "oak": 66, "boulder": 37, "pine": 22, "palm": 16}, "what is drawn is the rules' own list: 146 things, each of its kind at its place. None is seen that is not solid, and none is solid that is not seen")
	var Marks: GDScript = load("res://src/view/landmarks.gd")
	var faces := func(shape: RefCounted) -> int: return (shape.mesh() as ArrayMesh).get_faces().size() / 3
	var near: Array = ["oak", "great_oak", "pine", "palm", "boulder", "windmill", "lighthouse"].map(func(k: String) -> int: return faces.call(Marks.call(k, false)))
	var far: Array = ["oak", "great_oak", "pine", "palm", "boulder", "windmill", "lighthouse"].map(func(k: String) -> int: return faces.call(Marks.call(k, true)))
	var close := 0
	v.landmarks._eye = Vector2.INF
	v.landmarks.near(r.place())
	for l: Dictionary in r.landmarks:
		close += int(Vector2(l["x"], l["z"]).distance_to(r.place()) < Marks.NEAR)
	ok(near.slice(0, 5).max() <= 700 and far.slice(0, 5).max() <= 140 and near.max() <= 1300 and far.max() <= 300 and v.landmarks.get_child_count() == 15 and v.landmarks.turning.size() == 1 and v.landmarks.drawn_near == close and close > 0 and close < 60, "a tree or a rock is at most %d triangles as it is and %d as a trunk and a crown, and the two buildings, of which there is one each, at most 1300 and 300 (oak, great oak, pine, palm, boulder, windmill, lighthouse: %s, %s); all of them are fourteen meshes drawn many times and the mill's sails, and the %d within %d m of the eye are the ones drawn as they are (%d are)" % [near.slice(0, 5).max(), far.slice(0, 5).max(), near, far, close, Marks.NEAR, v.landmarks.drawn_near])
	var stood: Vector3 = r.pos
	r.pos = Vector3(-120.0, 0.0, 40.0)
	v.landmarks.near(r.place())
	var there := 0
	for l: Dictionary in r.landmarks:
		there += int(Vector2(l["x"], l["z"]).distance_to(r.place()) < Marks.NEAR)
	ok(v.landmarks.drawn_near == there and there > 0, "and after a walk to the hills it is the %d near there (%d are)" % [there, v.landmarks.drawn_near])
	r.pos = stood
	v.landmarks.near(r.place())
	ok(v.water != null and v.water.triangles > 800 and v.water.triangles < 3000 and v.decks > 300, "the water is one mesh of %d triangles, and the bridges have their decks and rails" % (v.water.triangles if v.water != null else 0))
	main.world_layout = "rings"
	main.new_game(true)
	await ticks(3)
	ok(main.view.landmarks == null and main.view.water == null, "in the published world of two rings none of it is in the scene")
	main.queue_free()
	await create_timer(0.3).timeout
	part("in_the_scene")
