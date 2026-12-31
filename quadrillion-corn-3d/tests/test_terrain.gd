extends "res://tests/kit.gd"
## Step 28 (#261): the ground has a height. The rules and the picture stand on the same triangles (world_plan.gd height()); the feet follow the
## ground, a jump begins and ends on it, rock and water are not walked on, a look and a shot are stopped by a hill, and a fence is as high as it
## is over the ground it stands on. The world of regions is DEVELOPMENT; the published world of two rings is level, and what was true there is.
## Places in metres. The Hills: hill c is 4 m high at (-89.6, -22.4), with the field f04 on it. The Ridge: a wall of rock at z -169.6..-150.4,
## 22 m high, with a pass at x -128..-124.8. The Coast: a creek at x 8..12.8 with a bridge at z -73.6..-70.4, and the sea from x 124.8 on.
const Plan := preload("res://src/world_plan.gd")
const GROUND_MARK := 3958013041             # the heights of the plan regions-1 as they are drawn: it changes when the terrain does, and then on purpose
const WEST := PI * 0.5
const NORTH := 0.0
const EAST := -PI * 0.5
const SOUTH := PI

func plan_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))

func regions(change := Callable()) -> RefCounted:
	return let_out(fresh(1, func(d: Dictionary) -> void:
		d["world"]["layout"] = "regions"
		d["world_plan"] = plan_data()
		if change.is_valid():
			change.call(d)))      # (what is asked here is not about the enclosure a farm begins in: tests/test_pen.gd)

func place_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

## FIXTURE: every gate is open and passed, and a field's corn is gone, so that its ground can be walked on.
func opened(clear: Array = []) -> RefCounted:
	var r := regions()
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}
	r._fence_up()
	for id: String in clear:
		var k := place_of(r, id)
		for c in r.field.cells_of(k):
			r.field.hp[c] = 0
		r.field.cut[k] = int(r.field.clusters[k]["size"])
	return r

## FIXTURE: the player is put somewhere on the ground, standing still, looking one way.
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
	the_ground()
	feet_on_it()
	a_jump()
	rock_and_water()
	looks_and_shots()
	a_fence_on_a_slope()
	saves()
	every_field_is_reached()
	await in_the_scene()
	done("terrain", ["the_ground", "feet_on_it", "a_jump", "rock_and_water", "looks_and_shots", "a_fence_on_a_slope", "saves", "every_field_is_reached", "in_the_scene"])

func the_ground() -> void:
	var r := regions()
	var p: RefCounted = r.plan
	ok(not p.flat and p.rows == 145 and p.high.size() == 145 * 145 and p.ground_mark() == GROUND_MARK, "the ground has a height at 145 by 145 corners, every fourth cell's, and they are the ones that were drawn (mark %d)" % p.ground_mark())
	var again := Plan.new()
	again.read(plan_data(), rows()["world"]["hub"])
	ok(again.high == p.high and Array(p.high).all(func(h: float) -> bool: return is_equal_approx(h * 1024.0, roundf(h * 1024.0))), "worked out again they are the same to the last bit, and each is a whole number of 1/1024 m")
	var at := func(x: float, z: float) -> float: return p.height(Vector2(x, z))
	ok(at.call(0.4, 2.0) == 0.0 and at.call(-46.0, -55.2) == 0.0 and at.call(-14.0, -9.0) == 0.0 and at.call(14.0, 14.0) == 0.0, "the yard is level from corner to corner, and so is the first gate (the hills round them: tests/test_ways.gd)")
	ok(absf(at.call(-89.6, -22.4) - 4.0) < 0.01 and absf(at.call(-92.8, 57.6) - 9.0) < 0.01 and absf(at.call(-164.8, 6.4) - 7.0) < 0.05, "the three hills of the Hills are 4, 9 and 7 m high at their tops")
	var top := 0.0
	var low := INF
	for i in range(-190, -64):
		top = maxf(top, at.call(float(i), -160.0))
		if i < -133 or i > -120:
			low = minf(low, at.call(float(i), -160.0))
	ok(top > 20.0 and top <= 24.5 and at.call(-126.4, -160.0) < 4.5 and at.call(-126.4, -160.0) > 2.0 and low > 12.0, "the ridge is up to %.1f m high along its middle, and its pass %.1f m" % [top, at.call(-126.4, -160.0)])
	ok(absf(at.call(9.6, -120.0) + 1.2) < 0.001 and p.floor_at(Vector2(9.6, -72.0)) == 0.0 and absf(at.call(9.6, -72.0) + 1.2) < 0.001 and at.call(140.0, -120.0) < -1.5, "the creek's bed lies 1.2 m down, the bridge's deck over it at 0, and the sea's floor deeper")
	# one surface: no step where two triangles meet
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var worst := 0.0
	for i in 4000:
		var q := Vector2(dice.randf_range(-205.0, 140.0), dice.randf_range(-220.0, 94.0))
		for d: Vector2 in [Vector2(0.002, 0), Vector2(0, 0.002), Vector2(0.0015, 0.0015)]:
			worst = maxf(worst, absf(p.height(q + d) - p.height(q)))
	ok(worst < 0.02, "it is one surface: 12,000 steps of 2 mm anywhere on it change the height by %.4f m at most" % worst)
	ok(p.problems().is_empty(), "the plan finds nothing wrong with its ground: level where it says so, nowhere too steep that may be walked or planted, every gate on level ground")
	var bad := plan_data()
	(bad["terrain"] as Array).append({"id": "mole", "kind": "hill", "at": [0, 26], "radius": 12, "height_m": 9.0})
	var q := Plan.new()
	q.read(bad, rows()["world"]["hub"])
	var said := "; ".join(q.problems())
	ok(said.contains("yard_flat is not level") and said.contains("may be walked on lie on ground steeper") and said.contains("may be planted lie on ground steeper"), "a plan with a hill of 9 m on 12 cells by the yard is told: not level, too steep to walk, too steep to plant")
	var rings := fresh()
	ok(rings.plan == null and rings.ground(Vector2(30, -40)) == 0.0 and rings.base_of(rings.field.hp.find(100)) == 0.0, "the published world of two rings is level")
	part("the_ground")

func feet_on_it() -> void:
	var r := opened(["f04"])
	# up hill c from its west foot to its top and down the other side
	put(r, -116.0, -22.4, EAST)
	var off := 0.0
	var highest := 0.0
	var per_tick: Array = []
	for i in 720:
		var was: Vector2 = r.place()
		r.step(want({"move": Vector2(0, 1)}))
		off = maxf(off, absf(r.pos.y - r.ground(r.place())))
		highest = maxf(highest, r.pos.y)
		if i > 20:
			per_tick.append(was.distance_to(r.place()))
	ok(r.pos.x > -66.0 and absf(highest - 4.0) < 0.05 and off < 0.00001, "walked over the hill, 4 m up and down again: in every one of 720 ticks the feet are on the ground, to a hundredth of a millimetre (%.7f)" % off)
	ok(absf(per_tick.min() - 4.6 / 60.0) < 0.00001 and absf(per_tick.max() - 4.6 / 60.0) < 0.00001, "and each tick is the same 7.67 cm over the ground, uphill and downhill: a slope makes nobody faster or slower")
	# standing still on a slope
	put(r, -104.0, -22.4, EAST)
	var before: Vector3 = r.pos
	steps(r, 120)
	ok(r.pos == before and r.pos.y > 1.0, "standing on the slope one stands: no sliding (%.2f m up)" % r.pos.y)
	part("feet_on_it")

func a_jump() -> void:
	var r := opened(["f04"])
	var air := {}
	for way: Array in [["level", -13.0, 12.0, EAST], ["uphill", -112.0, -22.4, EAST], ["downhill", -86.0, -22.4, EAST]]:
		put(r, way[1], way[2], way[3])
		steps(r, 20, {"move": Vector2(0, 1)})
		var under := 0.0
		var ticks := 0
		r.step(want({"move": Vector2(0, 1), "jump": true}))
		while r.rising != 0.0 or r.pos.y > r.ground(r.place()) + 0.001:
			under = maxf(under, r.ground(r.place()) - r.pos.y)
			r.step(want({"move": Vector2(0, 1)}))
			ticks += 1
			if ticks > 200:
				break
		air[way[0]] = [ticks, under, absf(r.pos.y - r.ground(r.place()))]
	ok(air["level"][0] == 36 and air["uphill"][0] < air["level"][0] and air["uphill"][0] > 20 and air["downhill"][0] > air["level"][0] and air["downhill"][0] < 60, "a jump while walking is %d ticks on level ground, %d uphill and %d downhill: it ends where the ground is" % [air["level"][0], air["uphill"][0], air["downhill"][0]])
	ok(air.values().all(func(a: Array) -> bool: return a[1] <= 0.001 and a[2] < 0.001), "nobody is under the ground in any tick of it, and everybody lands exactly on it")
	put(r, -104.0, -22.4, EAST)
	var from: Vector3 = r.pos
	r.step(want({"jump": true}))
	steps(r, 60)
	ok(r.pos.distance_to(from) < 0.001 and told(r).count("landed") >= 1, "a jump on the spot on a slope comes down where it began")
	part("a_jump")

func rock_and_water() -> void:
	var r := opened(["f05", "f09", "f13", "f06", "f10"])
	var p: RefCounted = r.plan
	var into := 0
	var furthest := INF
	for fast: float in [1.0, 6.0]:
		var q := regions(func(d: Dictionary) -> void: d["player"]["walk_mps"] = 4.6 * fast)
		q.ledger = r.ledger.duplicate(true)
		q._fence_up()
		for id: String in ["f05", "f09"]:
			for c in q.field.cells_of(place_of(q, id)):
				q.field.hp[c] = 0
		for x: float in [-190.0, -150.0, -120.0, -100.0, -70.0, -52.0]:
			for jumps: bool in [false, true]:
				put(q, x, -146.0, NORTH)
				for i in 200:
					q.step(want({"move": Vector2(0, 1), "jump": jumps}))
					into += 0 if p.walkable(q.field.at(q.place())) else 1
				furthest = minf(furthest, q.pos.z)
	ok(into == 0 and furthest > -148.9, "24 runs north into the ridge, with the jump held and without, at one and at six times the speed: nobody is ever on rock, and nobody gets further than its foot (z %.2f; the rock begins at -148.8)" % furthest)
	put(r, -126.4, -140.0, NORTH)
	var highest := 0.0
	var off := 0.0
	for i in 600:
		r.step(want({"move": Vector2(0, 1)}))
		highest = maxf(highest, r.pos.y)
		off = maxf(off, absf(r.pos.y - r.ground(r.place())))
	ok(r.pos.z < -172.0 and highest > 2.0 and highest < 4.5 and off < 0.00001, "by the pass one walks through it: up to %.2f m and down the other side, the feet on the ground all the way" % highest)
	var hit := 0
	for s: Array in [[-75.2, -120.0, NORTH], [-75.2, -138.0, SOUTH], [-66.0, -129.6, WEST], [-84.0, -129.6, EAST]]:
		put(r, s[0], s[1], s[2])
		for i in 200:
			r.step(want({"move": Vector2(0, 1), "jump": true}))
		hit += 0 if p.walkable(r.field.at(r.place())) and r.pos.y < 1.0 else 1
	ok(hit == 0, "the boulders are walked round and not over: four runs at them with jumps, none on them")
	# the creek, and its bridge
	put(r, 2.0, -120.0, EAST)
	for i in 300:
		r.step(want({"move": Vector2(0, 1), "jump": i % 40 == 0}))
	ok(r.pos.x < 8.0 and r.pos.x > 6.0 and r.ground(r.place()) < -0.3 and r.ground(r.place()) > -0.7 and r.plan.walkable(r.field.at(r.place())), "walking and jumping east into the creek: down its bank to the water's edge and no further (x %.2f, where the bank is %.2f m down)" % [r.pos.x, -r.ground(r.place())])
	put(r, 2.0, -72.0, EAST)
	var deck := 0.0
	for i in 300:
		r.step(want({"move": Vector2(0, 1)}))
		if r.pos.x > 6.4 and r.pos.x < 16.0:
			deck = maxf(deck, absf(r.pos.y))
	ok(r.pos.x > 20.0 and deck == 0.0, "over the bridge one walks across, on its deck at 0 all the way, with the creek's bed 1.2 m below")
	# from the bank up onto the bridge's side: a low step is taken, a high one is a wall
	var low_bank := Vector2(7.2, -69.9)                 # beside the deck where the bank is 0.3 m down
	var high_bank := Vector2(7.7, -69.9)                # and where it is 0.49 m down (a body's width from the water: set down nearer, the water's edge pushes it away)
	for dz in range(0, 5):                             # FIXTURE: no corn on that bank
		for dx in range(-3, 3):
			r.field.hp[r.field.at(Vector2(7.2 + dx * 0.8, -69.9 + dz * 0.8))] = 0
	put(r, low_bank.x, low_bank.y, NORTH)
	var from_low: float = r.pos.y
	steps(r, 30, {"move": Vector2(0, 1)})
	var up_low: bool = r.pos.z < -70.5 and absf(r.pos.y) < 0.001
	put(r, high_bank.x, high_bank.y, NORTH)
	var from_high: float = r.pos.y
	steps(r, 30, {"move": Vector2(0, 1)})
	ok(up_low and from_low < -0.25 and from_low > -0.45 and r.pos.z > -70.41 and from_high < -0.45, "onto the bridge from its side: a step of %.2f m is taken, one of %.2f m is a wall (a stride is 0.45 m)" % [-from_low, -from_high])
	put(r, 7.7, -72.0, SOUTH)
	steps(r, 40, {"move": Vector2(0, 1)})
	ok(r.pos.z > -70.2 and r.pos.y < -0.2 and absf(r.pos.y - r.ground(r.place())) < 0.001 and told(r).has("landed"), "off the side of the bridge one drops to the bank, half a metre, and lands on it")
	part("rock_and_water")

func looks_and_shots() -> void:
	var r := opened()
	# a plant of f04 on the hill's west slope, struck from below it
	var k := place_of(r, "f04")
	var west := -1
	for c in r.field.cells_of(k):                      # one on the hill's west slope, a metre and a half to two and a half up
		if absf(r.field.centre(c).y + 22.4) < 0.5 and r.field.centre(c).x < -89.6 and r.base_of(c) > 1.5 and r.base_of(c) < 2.5:
			west = c
			break
	for row: int in [-1, 0, 1]:                        # FIXTURE: a way is cut up to it from the west
		for n in range(1, 30):
			var c: int = west + row * r.field.grid - n
			if r.field.standing(c):
				r.field.hp[c] = 0
				r.field.cut[r.field.cluster_of[c] - 1] += 1
	var at: Vector2 = r.field.centre(west)
	put(r, at.x - 1.4, at.y, EAST)
	ok(r.base_of(west) - r.pos.y > 0.15 and r.aimed() == west, "a plant %.2f m up the slope from where one stands, looked at level: it is the one aimed at (it stands %.2f m high on the hill)" % [r.base_of(west) - r.pos.y, r.base_of(west)])
	steps(r, 200, {"harvest": true})
	ok(r.harvested >= 1 and not r.field.standing(west), "and it is cut from there, with the hand")
	# the same look on level ground misses a plant that stands on higher ground than the look reaches
	var flat := regions(func(d: Dictionary) -> void: d["world_plan"]["terrain"] = [])
	ok(flat.plan.flat and flat.field.cluster_of == r.field.cluster_of, "(with no terrain in the plan the same corn stands on level ground)")
	# a hill in the line of sight: FIXTURE: a plant set behind the boulders, 10 m from the player on their other side
	var seen := opened(["f05", "f09"])
	var behind: int = seen.field.at(Vector2(-75.2, -136.4))
	seen.field.hp[behind] = 100
	seen.tools = {"rocket": true}
	seen.held = "rocket"
	put(seen, -75.2, -124.0, NORTH)
	var level_world := opened(["f05", "f09"])
	level_world.plan.flat = true                        # FIXTURE: the same world with the ground taken away
	level_world.field.hp[behind] = 100
	level_world.tools = {"rocket": true}
	level_world.held = "rocket"
	put(level_world, -75.2, -124.0, NORTH)
	var over_flat: int = level_world.sighted(14.0)
	level_world.plan.flat = false
	ok(over_flat == behind and seen.sighted(14.0) == -1, "a plant 12.4 m off behind the boulders: on level ground the rocket would see it, with the boulders there it does not")
	seen.pitch = 0.6
	ok(seen.sighted(14.0) == -1, "nor by looking up over them")
	# popcorn meets a hillside where the hillside is
	var g := opened(["f04"])
	g.tools = {"gun": true}
	g.held = "gun"
	g.corn = 20
	put(g, -116.0, -22.4, EAST)
	g.pitch = -0.02
	steps(g, 150, {"harvest": true})
	var on_ground: Array = g.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "spent" and n["by"] == "ground")
	var right := on_ground.all(func(n: Dictionary) -> bool: return absf(float(n["at"][1]) - g.ground(Vector2(float(n["at"][0]), float(n["at"][2])))) < 0.12 and float(n["at"][1]) > 0.5)
	ok(on_ground.size() >= 5 and right, "popcorn shot at the hill from its foot ends on the hillside, %d of them, each where the ground is (the first %.2f m up)" % [on_ground.size(), on_ground[0]["at"][1] if not on_ground.is_empty() else 0.0])
	part("looks_and_shots")

## FIXTURE: a hill is put on the fence between Homestead and the Hills (the plan has none there), 5 m high where the fence runs.
func a_fence_on_a_slope() -> void:
	var hilly := func(d: Dictionary) -> void:
		(d["world_plan"]["terrain"] as Array).append({"id": "on_the_fence", "kind": "hill", "at": [-60, 24], "radius": 44, "height_m": 5.0})
	var r := regions(hilly)
	var foot: float = r.ground(Vector2(-48.0, 19.2))
	ok(foot > 4.9 and r.ground(Vector2(-44.0, 19.2)) > 4.5, "(a hill on the fence: the fence stands %.2f m up there)" % foot)
	var over := 0
	for jumps: int in [-1, -2, 4, 9]:
		for from: float in [-45.0, -40.0, -30.0]:
			put(r, from, 19.2, WEST)
			for i in 200:
				r.step(want({"move": Vector2(0, 1), "jump": jumps == -2 or i == jumps}))
			over += 0 if r.region() == "homestead" else 1
	ok(over == 0, "locked, on the hill: twelve runs at it up the slope and from the hill's own top, none over. A hill is no way into a region that is locked")
	r.ledger = {"done": [], "opened": ["g1"], "crossed": ["g1"]}
	r._fence_up()
	put(r, -46.4, 19.2, WEST)
	steps(r, 100, {"move": Vector2(0, 1)})
	ok(r.region() == "homestead" and r.pos.y > 4.8 and r.pos.x > -48.0 + 0.39, "with its gate passed the low fence still stops who walks at it up there, a body's width before its line (x %.2f)" % r.pos.x)
	put(r, -46.4, 19.2, WEST)
	for i in 100:
		r.step(want({"move": Vector2(0, 1), "jump": true}))
	var west: bool = r.region() == "hills"
	put(r, -49.6, 19.2, EAST)
	for i in 100:
		r.step(want({"move": Vector2(0, 1), "jump": true}))
	ok(west and r.region() == "homestead", "and a jump clears it both ways, 5 m up: it is as high as it stands over its own ground")
	# a look over it: the fence is where its ground is
	put(r, -45.0, 19.2, WEST)
	ok(not r._meets(r.eye(), r.eye() + Vector3(-6, 0.0, 0)).has("fence") and r._meets(r.eye() + Vector3(0, -1.3, 0), r.eye() + Vector3(-6, -1.3, 0)).has("fence"), "a look at eye height passes over the low fence up there, and one at the height of a knee meets it")
	part("a_fence_on_a_slope")

func saves() -> void:
	var r := opened(["f04"])
	put(r, -100.0, -22.4, EAST)
	steps(r, 30, {"move": Vector2(0, 1)})
	var s: Dictionary = Save.exact(Save.plain(r.to_save()))
	var b := regions()
	b.from_save(s)
	ok(b.pos == r.pos and b.pos.y > 2.0 and absf(b.pos.y - b.ground(b.place())) < 0.001, "saved on the hill and read: the same place, %.2f m up, on the ground" % b.pos.y)
	var runs: Array = []
	for n in 2:
		var c := regions()
		c.from_save(s)
		for i in 300:
			c.step(want({"move": Vector2(0.3, 1), "jump": i % 50 == 7, "look": Vector2(0.004, 0)}))
		runs.append([c.pos, c.yaw, c.walked, c.news_count])
	ok(runs[0] == runs[1] and runs[0][0] != r.pos, "the same 300 ticks of walking, turning and jumping from that save, twice: the same to the last bit")
	var old: Dictionary = s.duplicate(true)
	old["pos"] = Save.exact(Save.plain({"p": Vector3(r.pos.x, 0.0, r.pos.z)}))["p"]      # a farm that was saved when the ground was level there
	var d := regions()
	d.from_save(old)
	ok(absf(d.pos.y - d.ground(d.place())) < 0.001 and d.pos.y > 2.0 and d.pos.x == r.pos.x, "a save from when the ground was level has the player at height 0 there: they stand on the hill, and not in it")
	for bad: Vector3 in [Vector3(-80.0, 0.0, -160.0), Vector3(11.2, 0.0, -120.0), Vector3(140.0, 0.0, -120.0)]:
		var w: Dictionary = s.duplicate(true)
		w["pos"] = Save.exact(Save.plain({"p": bad}))["p"]
		var e := regions()
		e.from_save(w)
		ok(e.region() == "homestead" and e.pos.y == 0.0 and Vector2(e.pos.x, e.pos.z).distance_to(Vector2(float(e.data["spawn"]["x"]), float(e.data["spawn"]["z"]))) < 0.01, "a save that has the player at %s (rock, or water): they stand before the door" % [bad])
	part("saves")

## With every gate open: every field's edge is walked to by ground that may be walked, by strides no higher than a stride, and the last field only by the pass.
func every_field_is_reached() -> void:
	var r := opened()
	var p: RefCounted = r.plan
	var f: RefCounted = r.field
	var step: float = p.ground_is("step_m")
	var reach := func(closed: Callable) -> PackedByteArray:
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
				if seen[n] != 0 or not p.walkable(n) or f.standing(n) or closed.call(n) or absf(p.floor_at(f.centre(n)) - p.floor_at(f.centre(c))) > step:
					continue
				if p.region_at(n) != p.region_at(c) and p.gate_between(c, n) < 0:
					continue
				seen[n] = 1
				todo.append(n)
		return seen
	var all: PackedByteArray = reach.call(func(_n: int) -> bool: return false)
	var missed: Array = []
	for k in f.clusters.size():
		var touched := false
		for c in f.cells_of(k):
			if [1, -1, f.grid, -f.grid].any(func(d: int) -> bool: return all[c + d] != 0):
				touched = true
				break
		if not touched:
			missed.append(f.clusters[k]["id"])
	ok(missed.is_empty(), "without cutting a plant, by walkable ground and strides of at most %.2f m, every one of the fourteen fields is walked up to (not: %s)" % [step, missed])
	var no_pass: PackedByteArray = reach.call(func(n: int) -> bool: return absf(f.centre(n).x + 126.4) < 1.7 and absf(f.centre(n).y + 160.0) < 9.0)
	var last := place_of(r, "f13")
	var still := false
	for c in f.cells_of(last):
		if [1, -1, f.grid, -f.grid].any(func(d: int) -> bool: return no_pass[c + d] != 0):
			still = true
			break
	ok(not still, "and with the pass shut the field beyond the ridge is not: the pass is the way, and there is no other")
	var steep := 0
	var planted_steep := 0
	for k in f.clusters.size():
		for c in f.cells_of(k):
			planted_steep += 1 if p.slope(f.centre(c)) > p.ground_is("plant_slope") else 0
	ok(planted_steep == 0 and steep == 0 and f.hp.count(100) == 62100, "all 62,100 plants stand, each on ground that is not too steep for a plant")
	part("every_field_is_reached")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

## The real scene: what is drawn stands where the rules have it.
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
	ok(v.ground_pieces >= 8 and v.ground_pieces < 40 and v.ground_triangles > 4000 and v.ground_triangles < 30000 and v.decks > 100, "the ground is drawn in %d pieces of %d triangles together (all that is level is one of them, two triangles for each 144 m square), and the two bridges have their decks" % [v.ground_pieces, v.ground_triangles])
	var CornView: GDScript = load("res://src/view/corn_view.gd")
	var off := 0.0
	var highest := 0.0
	var n := 0
	for id: String in ["f04", "f08", "f12", "f13", "f01"]:
		var cells: PackedInt32Array = r.field.cells_of(place_of(r, id))
		for i in range(0, cells.size(), 37):
			var t: Transform3D = CornView.stand(r.field, cells[i])
			off = maxf(off, absf(t.origin.y - r.plan.height(Vector2(t.origin.x, t.origin.z))))
			highest = maxf(highest, t.origin.y)
			n += 1
	ok(off < 0.0001 and highest > 8.0 and n > 500, "%d plants of five fields: each one's foot is on the ground where it stands, the highest %.1f m up" % [n, highest])
	# the eye follows: by the game's own input, up the lane that goes over the foot of a hill
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}
	r._fence_up()
	put(r, -126.4, 30.0, SOUTH)
	await ticks(3)
	Input.action_press("move_forward")
	var least := INF
	var most := 0.0
	var top := 0.0
	for i in 500:
		await physics_frame
		var over: float = v.camera.global_position.y - r.ground(r.place())
		least = minf(least, over)
		most = maxf(most, over)
		top = maxf(top, r.pos.y)
	Input.action_release("move_forward")
	await ticks(2)
	ok(top > 0.8 and least > 1.55 and most < 1.70 and r.pos.z > 60.0, "the forward key held for 500 ticks along the lane over the hill's foot (%.2f m up): the eye is 1.62 m over the ground all the way (%.3f to %.3f), never in it" % [top, least, most])
	main.queue_free()
	await create_timer(0.3).timeout
	part("in_the_scene")
