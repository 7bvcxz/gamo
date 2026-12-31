extends "res://tests/kit.gd"
## Step 40 (#273): where a field ends is on the ground, and lies exactly where its corn ends; nothing hangs in the air over the world. What the edge is
## made of is read from which plant is whose and from nothing else, so that it cannot tell what a field gives. How it looks is for tests/play.sh edge_frames.
const Edges := preload("res://src/view/edges.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	seams()
	drawing()
	stones()
	await nothing_hangs()
	await leads()
	done("edges", ["seams", "drawing", "stones", "nothing_hangs", "leads"])

## The edges against a reckoning of their own: every pair of neighbours that are not of one field, once.
func seams() -> void:
	var f: RefCounted = fresh(1, regions_world).field
	var want := {}
	var touching := 0
	for id in f.grid * f.grid:
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var at := Vector2i(id % f.grid, id / f.grid) + step
			if at.x >= f.grid or at.y >= f.grid:
				continue
			var other: int = at.y * f.grid + at.x
			if f.cluster_of[id] != f.cluster_of[other]:
				want[[mini(id, other), maxi(id, other)]] = true
				touching += 1 if f.cluster_of[id] != 0 and f.cluster_of[other] != 0 else 0
	var got := {}
	var twice := 0
	for e: Array in Edges.of(f):
		var other: int = int(e[0]) + e[1].x + e[1].y * int(f.grid)
		var pair := [mini(e[0], other), maxi(e[0], other)]
		twice += 1 if got.has(pair) else 0
		got[pair] = true
	ok(got.size() == want.size() and twice == 0 and want.keys().all(func(p: Array) -> bool: return got.has(p)) and touching > 20, "%d places where corn of one field stands beside grass or beside another field's (%d of those): all of them, each once" % [got.size(), touching])
	part("seams")

func drawing() -> void:
	var f: RefCounted = fresh(1, regions_world).field
	var edges := Edges.of(f)
	var image := Edges.picture(f, edges)
	var n: int = f.grid * 2
	ok(image.get_width() == n and image.has_mipmaps(), "two dots a cell: %d by %d" % [n, n])
	var dots := image.get_data()
	var inside := 0
	for id in f.grid * f.grid:
		for q in 4:
			var v: int = dots[(id / f.grid * 2 + q / 2) * n + id % f.grid * 2 + q % 2]
			inside += 1 if (v > 127) != (f.cluster_of[id] != 0) else 0
	ok(inside == 0, "every dot in a field is on the inner side of its edge, every other one on the outer side")
	var dice := RandomNumberGenerator.new()
	dice.seed = 40
	var worst := 0.0
	var close := 0
	for i in 500:                                            # against the distance to every edge of the world, one by one
		var e: Array = edges[dice.randi() % edges.size()]
		var x: int = int(e[0]) % f.grid * 2 + dice.randi_range(-3, 4)
		var y: int = int(e[0]) / f.grid * 2 + dice.randi_range(-3, 4)
		var p: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * 0.4 - Vector2.ONE * f.grid * 0.4
		var least := INF
		for o: Array in edges:
			var m: Vector2 = f.centre(o[0]) + Vector2(o[1]) * 0.4
			if absf(m.x - p.x) > 2.0 or absf(m.y - p.y) > 2.0:
				continue
			var a: Vector2 = m + Vector2(o[1]).orthogonal() * 0.4
			var b: Vector2 = m - Vector2(o[1]).orthogonal() * 0.4
			least = minf(least, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
		var told: float = absf(dots[y * n + x] - 127.5) / 127.5 * Edges.FAR
		worst = maxf(worst, absf(told - minf(least, Edges.FAR)))
		close += 1 if least < 0.3 else 0
	ok(worst < 0.02 and close > 100, "500 dots near an edge know how far it is, to %.3f m" % worst)
	var rings := fresh()
	ok(not Edges.of(rings.field).is_empty() and Edges.picture(rings.field, Edges.of(rings.field)).get_width() == rings.field.grid * 2, "and the older world of two rings has its edges too")
	part("drawing")

func stones() -> void:
	var r := fresh(1, regions_world)
	var f: RefCounted = r.field
	var node := Edges.new()
	node.build(r, Edges.of(f), null)
	var wrong := 0
	var high := 0.0
	for t in node.stones:
		var at := Vector2(t.origin.x, t.origin.z)
		var lies: int = f.cluster_of[f.at(at)]
		var by := false                                       # corn within a cell of it
		for step: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			by = by or f.cluster_of[f.at(at + step * 0.8)] != lies
		if not (by and (lies == 0 or f.centre(f.at(at)).distance_to(at) > 0.35)):
			wrong += 1
		high = maxf(high, absf(t.origin.y - r.ground(at)))
	ok(node.stones.size() > 900 and wrong == 0 and high < 0.03 and node.stones.all(func(t: Transform3D) -> bool: return r.plan.ground[f.at(Vector2(t.origin.x, t.origin.z))] != r.plan.WATER), "%d stones, each beside where a field ends and on none of its plants, on the ground (%.3f m) and none in the water" % [node.stones.size(), high])
	var under := 0                                          # the delivery robot slept with its wheels in one (#287)
	for p: Array in [r.data["porter"]["home"], r.data["robot"]["intake"], r.data["robot"]["shed"]] + r.data["porter"]["at_tray"] + r.data["porter"]["at_stall"]:
		under += int(node.stones.any(func(t: Transform3D) -> bool: return Vector2(t.origin.x, t.origin.z).distance_to(Vector2(p[0], p[1])) < 0.6))
	ok(under == 0, "%d places where a robot stands have a stone under it" % under)
	var most := 0
	for i in 400:
		var t: Transform3D = node.stones[i * node.stones.size() / 400]
		node.near(Vector2(t.origin.x, t.origin.z))
		most = maxi(most, node.multimesh.visible_instance_count)
	ok(most < Edges.MOST and most > 40, "at most %d of them are drawn at once, and none is left out" % most)
	node.free()
	part("stones")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func nothing_hangs() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	await ticks(3)
	main.set_qa(true)
	var r: RefCounted = main.rules
	var v: Node3D = main.view
	r.pen_at = r.PEN_GONE
	await ticks(3)
	var signs: Array = v.find_children("*", "Sprite3D", true, false) + v.find_children("*", "Label3D", true, false)
	var house: Dictionary = r.data["house"]
	var stands: Array[Vector2] = [r.shed_at(), r.porter_at()]      # and what a robot costs, where it sleeps (#275, #284)
	ok(signs.all(func(s: Node3D) -> bool: return stands.any(func(p: Vector2) -> bool: return Vector2(s.global_position.x, s.global_position.z).distance_to(p) < 2.0) or s.global_position.z > float(house["z0"]) - 1.0 and s.global_position.z < float(house["z1"]) + 1.0 and absf(s.global_position.x) < float(house["roof"]["half_x"])), "the only words and pictures in the world are the prices on the stands in the house and where the robots sleep (%d)" % signs.size())
	var faces := 0                                           # what turns to the eye by itself
	for node: Node in v.find_children("*", "GeometryInstance3D", true, false):
		var m: Material = node.material_override if node.material_override != null else (node.mesh.surface_get_material(0) if node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() > 0 else null)
		faces += 1 if m is BaseMaterial3D and (m as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED else 0
	ok(faces == 0, "nothing in it turns to face the eye")
	r.corn = 12
	r.moved_at = r.tick
	await ticks(3)
	ok(v.wanted() == "machine" and not v._arrow.visible and v._rings["machine"].visible, "corn for the machine: its ring on the ground, and no arrow over it")
	r.guide = 3                                              # FIXTURE: the farm is at "make popcorn"
	await ticks(2)
	r.moved_at = r.tick - r.HELP_AFTER - 2
	await ticks(1)
	ok(r.stuck() and v._arrow.visible, "only who has not got on for twenty seconds has the arrow too")
	main.queue_free()
	await create_timer(0.4).timeout
	part("nothing_hangs")

## After a field's feast the arrow at the rim leads to the next: to one that can be walked to, never to one behind a gate that is locked.
func leads() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.world_open = true
	root.add_child(main)
	await ticks(3)
	main.new_game(true)
	await ticks(3)
	var r: RefCounted = main.rules
	r.data["player"]["carry"] = 1000000
	var v: Node3D = main.view
	var home: Array = r.field.clusters.filter(func(c: Dictionary) -> bool: return r.open_land(r.field.at(Vector2(float(c["x"]), float(c["z"])))))
	var led: Array = []
	r.pos = Vector3(-60.0, 0, -52.0)                        # by the first gate: the Hills' first field is nearer than any that is left at home
	for c: Dictionary in home:
		var k: int = r.field.clusters.find(c)
		for id: int in r.field.cells_of(k):                  # FIXTURE: cut by the rules' own blow
			r.field.hp[id] = 1
			r._blow(id, {"plant": id, "first": id, "of": 1, "by": "hand", "yaw": 0.0})
		r.corn = 0
		r.hopper = 0
		r.cleared_at = {c["id"]: r.tick - v.Bonuses.FEAST - 10}
		var to: Variant = v.next_field()
		led.append("" if to == null else r.field.clusters.filter(func(x: Dictionary) -> bool: return absf(float(x["x"]) - to.x) < 0.01 and absf(float(x["z"]) - to.z) < 0.01)[0]["id"])
	var names: Array = home.map(func(c: Dictionary) -> String: return c["id"])
	ok(home.size() >= 3 and led.back() == "" and led.slice(0, -1).all(func(id: String) -> bool: return id in names), "in Homestead with the gate locked: from %s it leads to %s, and from the last to none" % [names, led])
	main.queue_free()
	await create_timer(0.4).timeout
	part("leads")
