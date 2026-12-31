extends "res://tests/kit.gd"
## Step 41 (#274): the world has a shape. Roads and trails go from the yard to every gate, bridge and landmark, over ground one can walk, and are walked here
## from end to end; the hills, the windmill and the light are where they are seen; no plant has moved for any of it; and who saved their farm before stands
## on the new ground and in nothing.
const MAP_MARK := 2975393486               # the corn of the plan regions-1, as in tests/test_landmarks.gd
const Build := preload("res://tools/build_ground.gd")

func _initialize() -> void:
	run.call_deferred()

func regions(open := false) -> RefCounted:
	var r := let_out(fresh(1, regions_world))
	if open:
		r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}      # FIXTURE: every gate open and passed
		r._fence_up()
	return r

func way(r: RefCounted, id: String) -> Dictionary:
	return r.plan.ways.filter(func(w: Dictionary) -> bool: return w["id"] == id)[0]

func thing(r: RefCounted, kind: String) -> Vector2:
	var l: Dictionary = r.landmarks.filter(func(x: Dictionary) -> bool: return x["kind"] == kind)[0]
	return Vector2(l["x"], l["z"])

func put(r: RefCounted, at: Vector2) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO
	r.rising = 0.0
	r.pitch = 0.0

func run() -> void:
	laid()
	joined()
	walked()
	drawn()
	seen()
	hills()
	old_farms()
	await on_the_map()
	done("ways", ["laid", "joined", "walked", "drawn", "seen", "hills", "old_farms", "on_the_map"])

## Where they lie: on no plant, in no water or rock, with nothing on them.
func laid() -> void:
	var r := regions(true)
	var p: RefCounted = r.plan
	var f: RefCounted = r.field
	ok(f.mark() == MAP_MARK, "every plant is where it was before there were roads and hills (map %d)" % MAP_MARK)
	var bad := {}
	var steep := 0.0
	var checked := 0
	for w: Dictionary in p.ways:
		var line: PackedVector2Array = w["line"]
		for i in line.size() - 1:
			var long := line[i].distance_to(line[i + 1])
			var side := (line[i + 1] - line[i]).normalized().orthogonal()
			for n in ceili(long / 0.4):
				var mid := line[i].lerp(line[i + 1], n * 0.4 / long)
				steep = maxf(steep, p.slope(mid) if p.ground[f.at(mid)] != p.BRIDGE else 0.0)
				for off: float in [-float(w["half"]) + 0.05, 0.0, float(w["half"]) - 0.05]:
					var at := mid + side * off
					var c: int = f.at(at)
					checked += 1
					if f.cluster_of[c] != 0:
						bad["%s: corn at %s" % [w["id"], at]] = true
					elif off == 0.0 and not p.walkable(c):
						bad["%s: nobody walks at %s" % [w["id"], at]] = true
				for l: Dictionary in r.landmarks:
					if (l["solid"] as Rect2).grow(float(r.data["player"]["radius_m"]) + 0.1).has_point(mid):
						bad["%s: a %s on it" % [w["id"], l["kind"]]] = true
	ok(bad.is_empty() and checked > 8000 and p.ways.size() == 15, "15 roads and trails, looked at in %d places: no corn on them, no water, no rock, no tree%s" % [checked, "" if bad.is_empty() else ": %s" % [bad.keys().slice(0, 4)]])
	ok(steep > 0.1 and steep < 0.5, "the steepest of them rises %.2f m for a metre: over the hills, and nowhere near too steep to walk (%.2f)" % [steep, p.ground_is("walk_slope")])
	part("laid")

## From the yard one comes to everything by them.
func joined() -> void:
	var r := regions(true)
	var p: RefCounted = r.plan
	var by := func(a: PackedVector2Array, at: Vector2) -> float:
		var least := INF
		for i in a.size() - 1:
			least = minf(least, at.distance_to(Geometry2D.get_closest_point_to_segment(at, a[i], a[i + 1])))
		return least
	var hub: Dictionary = r.data["world"]["hub"]
	var yard := Rect2(float(hub["x0"]), float(hub["z0"]), float(hub["x1"]) - float(hub["x0"]), float(hub["z1"]) - float(hub["z0"])).grow(1.0)
	var got := {}
	for w: Dictionary in p.ways:
		for at: Vector2 in w["line"]:
			if yard.has_point(at):
				got[w["id"]] = true
	var more := true
	while more:
		more = false
		for w: Dictionary in p.ways:
			if got.has(w["id"]):
				continue
			for o: Dictionary in p.ways:
				if got.has(o["id"]) and (by.call(o["line"], w["line"][0]) < 1.7 or by.call(o["line"], w["line"][-1]) < 1.7 or by.call(w["line"], o["line"][0]) < 1.7 or by.call(w["line"], o["line"][-1]) < 1.7):
					got[w["id"]] = true
					more = true
					break
	ok(got.size() == p.ways.size(), "all of them hang together and with the yard: %d of %d" % [got.size(), p.ways.size()])
	var ends := {"the windmill": thing(r, "windmill"), "the light": thing(r, "lighthouse"), "the machine": Vector2(r.data["machine"]["x"], r.data["machine"]["z"]), "the stall": Vector2(r.data["stall"]["x"], r.data["stall"]["z"]),
		"the house's door": Vector2(0, float(r.data["house"]["z0"])), "the hilltop's tree": thing(r, "great_oak")}
	for g: Dictionary in p.gates:
		ends["gate " + g["id"]] = p.gate_place(g)["at"]
	for b: Dictionary in p.data["reserved"]:
		if b["kind"] == "bridge":
			ends[b["id"]] = Vector2(int(b["rect"][0]) + int(b["rect"][2]), int(b["rect"][1]) + int(b["rect"][3])) * 0.5 * p.cell
	var far := {}
	for name: String in ends:
		var least := INF
		for w: Dictionary in p.ways:
			least = minf(least, by.call(w["line"], ends[name]) - float(w["half"]))
		if least > (0.5 if name.begins_with("gate") or name.begins_with("bridge") else 8.0):
			far[name] = snappedf(least, 0.1)
	ok(far.is_empty(), "they go through every gate and over both bridges, and to the windmill, the light, the hill's great oak, the machine, the stall and the door%s" % ("" if far.is_empty() else ": far from %s" % [far]))
	part("joined")

## Each of them walked from end to end and back, at a run, by who only ever looks at the next piece of it.
func walked() -> void:
	var r := regions(true)
	var stuck: Array = []
	var ran := 0.0
	var ticks := 0
	for w: Dictionary in r.plan.ways:
		for back: bool in [false, true]:
			var line: PackedVector2Array = (w["line"] as PackedVector2Array).duplicate()
			if back:
				line.reverse()
			put(r, line[0])
			var i := 1
			var since := 0
			while i < line.size() and since < 150:
				if r.place().distance_to(line[i]) < 0.6:
					i += 1
					since = 0
					continue
				var to: Vector2 = line[i] - r.place()
				r.yaw = atan2(-to.x, -to.y)
				var was: Vector2 = r.place()
				r.step(want({"move": Vector2(0, 1), "sprint": true}))
				ran += r.place().distance_to(was)
				since += 1
				ticks += 1
			if i < line.size():
				stuck.append("%s%s at %s" % [w["id"], " back" if back else "", r.place()])
	ok(stuck.is_empty() and ran > 2000.0, "each walked from end to end and back at a run: %.0f m in %.0f s, %.1f m a second, and stopped by nothing%s" % [ran, ticks / 60.0, ran * 60.0 / maxi(1, ticks), "" if stuck.is_empty() else ": %s" % [stuck.slice(0, 4)]])
	part("walked")

## The picture on the ground says what the plan says.
func drawn() -> void:
	var r := regions()
	var p: RefCounted = r.plan
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ground/ways.json"))
	ok(made["drawn_from"] == Build.ways_from(p.data), "the picture of the roads was drawn from the roads there are now (else: tools/build_ground.gd)")
	var image: Image = (load("res://assets/ground/ways.png") as Texture2D).get_image()
	var n: int = p.grid * 2
	ok(image.get_width() == n and image.get_height() == n and image.has_mipmaps(), "it has a dot for every half cell, and smaller ones of it for far away")
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var worst := 0.0
	var on := 0
	for k in 500:
		var w: Dictionary = p.ways[dice.randi() % p.ways.size()]
		var line: PackedVector2Array = w["line"]
		var i := dice.randi() % (line.size() - 1)
		var at := line[i].lerp(line[i + 1], dice.randf()) + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.0, 2.4)
		var x := floori(at.x / (p.cell * 0.5)) + n / 2
		var y := floori(at.y / (p.cell * 0.5)) + n / 2
		var is_inside: float = p.in_way((Vector2(x - n / 2, y - n / 2) + Vector2.ONE * 0.5) * p.cell * 0.5)
		worst = maxf(worst, absf(image.get_pixel(x, y).r * 2.8 - 1.2 - clampf(is_inside, -1.2, 1.6)))
		on += 1 if is_inside > 0.0 else 0
	ok(worst < 0.02 and on > 150 and on < 450, "asked in 500 places on and beside them, %d on one, it is never more than %.3f m wrong" % [on, worst])
	part("drawn")

## What is there to be seen from the first moment: the mill stands over the fence.
func seen() -> void:
	var r: RefCounted = fresh(1, regions_world)
	var eye: Vector3 = r.eye()
	var mill := thing(r, "windmill")
	var base: float = r.ground(mill)
	var to := mill - Vector2(eye.x, eye.z)
	var turned := absf(angle_difference(atan2(-to.x, -to.y), r.yaw))
	var cap := atan((base + 9.0 - eye.y) / to.length())
	var fence := 0.0
	for piece: Dictionary in r.pen["pieces"]:
		var rect: Rect2 = piece["rect"]
		for n in 20:
			var at := Vector2(eye.x, eye.z) + to.normalized() * (n + 1) * 0.8
			if rect.grow(0.4).has_point(at):
				fence = maxf(fence, atan((float(r.pen["tall"]) - eye.y) / at.distance_to(Vector2(eye.x, eye.z))))
	ok(base > 7.0 and turned < deg_to_rad(32.0) and fence > 0.0 and cap - fence > deg_to_rad(6.0), "a new farm, looking ahead: the windmill is %.0f m away on a hill of %.1f m, %.0f° to the side, and its cap stands %.0f° higher than the fence before it" % [to.length(), base, rad_to_deg(turned), rad_to_deg(cap - fence)])
	var light := thing(r, "lighthouse")
	ok(light.length() < 200.0 and r.plan.region_at(r.field.at(light)) == r.plan.place("coast"), "the light of the Coast is %.0f m from the yard: near enough to be seen from the first hill" % light.length())
	part("seen")

## Homestead has hills, and the yard is as level as it was.
func hills() -> void:
	var r := regions()
	var p: RefCounted = r.plan
	var hub: Dictionary = r.data["world"]["hub"]
	var level := true
	for z in range(int(hub["z0"]) - 1, int(hub["z1"]) + 2):
		for x in range(int(hub["x0"]) - 1, int(hub["x1"]) + 2):
			level = level and p.height(Vector2(x, z)) == 0.0
	var tops := {}
	for t: Dictionary in p.data["terrain"]:
		if t["kind"] == "hill" and t["region"] == "homestead":
			tops[t["id"]] = snappedf(p.height(Vector2(t["at"][0], t["at"][1]) * p.cell), 0.1)
	ok(level and tops.size() == 5 and tops.values().max() > 7.0 and tops.values().min() > 2.0, "the yard is level, and round it rise five hills: %s" % [tops])
	ok(p._ground_problems().is_empty(), "no ground is too steep to walk or to plant, and the gates stand level %s" % [p._ground_problems()])
	part("hills")

## A farm that was saved on the level ground of before: everything of it is there, and nobody is in a hill or a tree.
func old_farms() -> void:
	var a := regions(true)
	a.cents = 12300
	a.corn = 7
	a.harvested = 4321
	var spots := {"on a field's hill": Vector2(0.4, -38.0), "where the mill is": thing(a, "windmill") + Vector2(0.3, 0.2), "where the light is": thing(a, "lighthouse"), "where a new oak is": Vector2.ZERO, "in the yard": Vector2(0.4, 2.0)}
	for l: Dictionary in a.landmarks:
		if l["kind"] == "oak" and a.plan.region_at(a.field.at(Vector2(l["x"], l["z"]))) == 0:
			spots["where a new oak is"] = Vector2(l["x"], l["z"])
	var wrong: Array = []
	var moved := 0.0
	for c: int in a.field.cells_of(a.field.clusters.find(a.field.clusters.filter(func(x: Dictionary) -> bool: return x["id"] == "f01")[0])):
		if a.field.centre(c).distance_to(spots["on a field's hill"]) < 2.5:
			a.field.hit(c, 100)                          # (they stood where they had cut)
	for name: String in spots:
		put(a, spots[name])
		a.pos.y = 0.0                                    # FIXTURE: as it was saved when all of Homestead was level
		var s: Dictionary = a.to_save()
		var b := fresh(2, regions_world)
		b.from_save(s)
		if b.cents != 12300 or b.corn != 7 or b.harvested != 4321 or b.field.hp != a.field.hp or b.ledger != a.ledger:
			wrong.append("%s: the farm is another" % name)
		if absf(b.pos.y - b.ground(b.place())) > 0.001 or b._deepest(b.place()).length() > 0.001:
			wrong.append("%s: at %s, ground %.2f" % [name, b.pos, b.ground(b.place())])
		moved = maxf(moved, b.place().distance_to(spots[name]))
		var from: Vector2 = b.place()
		var free := false
		for k in 8:                                      # and they can walk away
			b.yaw = TAU * k / 8.0
			steps(b, 20, {"move": Vector2(0, 1)})
			free = free or b.place().distance_to(from) > 1.0
		if not free:
			wrong.append("%s: shut in" % name)
	ok(wrong.is_empty() and moved > 1.0 and moved < 4.5, "saved before there were hills, in five places: the farm is whole, one stands on the ground as it is now, beside the thing that stands there now and never in it (moved %.1f m at most), and walks on%s" % [moved, "" if wrong.is_empty() else ": %s" % [wrong]])
	part("old_farms")

## The map has the same roads, the windmill and the light, and still tells nothing of what a field gives.
func on_the_map() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	await create_timer(0.1).timeout
	var r: RefCounted = main.rules
	var m: Control = main.map if "map" in main else main.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c.has_method("to_map"))[0]
	m.open()
	var img: Image = m.image
	var lane: int = r.plan.id(-100, -67)
	var x: int = lane % r.field.grid - r.plan.half - m._first.x
	var y: int = lane / r.field.grid - r.plan.half - m._first.y
	ok(r.plan.ground[lane] == r.plan.LANE and img.get_pixel(x, y).g > img.get_pixel(x, y).r, "what is only kept free for walking is grass on the map; the roads are drawn over it")
	ok(m.fields().all(func(f: Dictionary) -> bool: return f["badge"] == "unknown"), "and every field still has its question mark")
	var mills: Array = main.view.landmarks.turning
	var was: Transform3D = mills[0][0].transform
	main.view.landmarks.turn(r.tick + 165)
	ok(mills.size() == 1 and not (mills[0][0] as Node3D).transform.is_equal_approx(was) and (mills[0][0] as Node3D).transform.origin.is_equal_approx(was.origin), "the windmill's sails go round their axle")
	main.queue_free()
	await create_timer(0.4).timeout
	part("on_the_map")
