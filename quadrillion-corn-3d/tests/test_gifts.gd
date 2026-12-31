extends "res://tests/kit.gd"
## Step 27 (#260): what a field gives is not known before one has been there. Known: by standing in the field or within a bare hand's reach of
## its corn; or, for a field that is cut from afar, when its last plant falls. Never by looking, aiming, flying a rocket at it, or standing at a
## fence. What is not known is in nothing that stands or lies in the world, and on no part of the glass. In the world of regions (DEVELOPMENT) the gifts are also dealt anew
## for every farm, so that a field's name says nothing.
const WEST := PI * 0.5

func plan_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))

func regions(luck_seed := 1) -> RefCounted:
	return let_out(fresh(luck_seed, func(d: Dictionary) -> void:
		d["world"]["layout"] = "regions"
		d["world_plan"] = plan_data()))      # (what is asked here is not about the enclosure a farm begins in: tests/test_pen.gd)

func place_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

func finds(r: RefCounted, since := 0) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "found").map(func(n: Dictionary) -> String: return "%s %s %s" % [n["field"], n["stat"], n["how"]])

## A plant at the edge of a field with nothing in the way for 13 m out from it: [the plant, the way out as a step of the grid's].
func open_side(r: RefCounted, id: String) -> Array:
	var f: RefCounted = r.field
	for c in f.cells_of(place_of(r, id)):
		for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var free := true
			for n in range(1, 17):
				var at: int = c + (d.y * f.grid + d.x) * n
				if f.standing(at) or r.solids.any(func(b: Rect2) -> bool: return b.grow(0.5).has_point(f.centre(at))):
					free = false
					break
			if free:
				return [c, Vector2(d)]
	return [-1, Vector2.ZERO]

## FIXTURE: the player is put so far out from such a plant, looking at it.
func stand(r: RefCounted, side: Array, far: float) -> void:
	var at: Vector2 = r.field.centre(side[0]) + (side[1] as Vector2) * far
	r.pos = Vector3(at.x, 0, at.y)
	r.yaw = atan2((side[1] as Vector2).x, (side[1] as Vector2).y)
	r.pitch = 0.0
	r.going = Vector2.ZERO
const Throw := preload("res://tests/throw.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	by_contact()
	not_from_afar()
	from_afar_when_done()
	behind_a_fence()
	saves()
	the_deal()
	await on_the_glass()
	done("gifts", ["by_contact", "not_from_afar", "from_afar_when_done", "behind_a_fence", "saves", "the_deal", "on_the_glass"])

func by_contact() -> void:
	var r := fresh()
	steps(r, 3)
	ok(r.found.is_empty() and range(r.field.clusters.size()).all(func(k: int) -> bool: return r.shown_gift(k)["stat"] == "" and r.shown_gift(k)["bp"] == 0 and not r.known(k)), "a new game: no field's gift is known, and nothing of any is shown: fourteen times nothing")
	ok(range(r.field.clusters.size()).all(func(k: int) -> bool: return r.buff(k)["stat"] in ["harvest", "price", "walk"] and r.buff(k)["bp"] == 30), "(the rules know what each gives: that has not changed)")
	var first := front(r)
	var id: String = r.field.clusters[r.field.cluster_of[first] - 1]["id"]
	stand_before(r, first, 4.0)
	steps(r, 3)
	ok(r.zone == -1 and r.found.is_empty() and r.bonus("harvest") == 0, "four metres before the first field, looking at it: not at it, nothing known, nothing given")
	stand_before(r, first, 2.4)
	steps(r, 3)
	ok(r.zone == -1 and r.found.is_empty(), "2.4 m before it: still out of a hand's reach")
	stand_before(r, first, 1.6)
	var seq: int = r.news_count
	steps(r, 3)
	ok(r.zone == r.field.starter() and finds(r, seq) == ["%s harvest contact" % id] and r.found == [id] and r.shown_gift(r.zone) == {"field": id, "stat": "harvest", "bp": 30}, "1.6 m before it, where the hand could strike: its gift is found, once: Harvest Speed +0.3%")
	ok(r.bonus("harvest") == 30 and r.local("harvest") == 30 and r.lasting.is_empty(), "and counts from that tick, while one is there: +0.3%, as before")
	steps(r, 120)
	stand_before(r, first, 6.0)
	steps(r, 3)
	stand_before(r, first, 1.2)
	steps(r, 3)
	ok(finds(r, seq).size() == 1 and r.found == [id], "away and back: it is not found a second time")
	stand_before(r, first, 6.0)
	steps(r, 2)
	ok(r.bonus("harvest") == 0 and r.shown_gift(r.field.starter())["stat"] == "harvest", "away from it nothing is given; what it gives stays known")
	# touching it without looking at it: contact is contact
	var t := fresh()
	stand_before(t, front(t), 0.75)
	t.yaw = 0.6
	t.pitch = 0.9                                      # looking at the sky, half turned away
	steps(t, 3)
	ok(t.found.size() == 1, "against its corn, looking at the sky: found all the same, for the body is there")
	part("by_contact")

func not_from_afar() -> void:
	var r := fresh()
	var f01 := place_of(r, "f01")
	var edge := open_side(r, "f01")
	r.tools = {"rocket": true, "vacuum": true, "rake": true}
	for held: String in ["rocket", "vacuum", "rake", "hand"]:
		r.held = held
		for far: float in [11.0, 8.0, 5.0, 3.2]:
			stand(r, edge, far)
			steps(r, 2)
	ok(not r.known(f01) and r.shown_gift(f01)["stat"] == "", "looking at a field from 11, 8, 5 and 3.2 m with every tool in the hand: its gift stays unknown")
	r.held = "rocket"
	stand(r, edge, 9.0)
	r.pitch = Throw.pitch_for(r, 11.0)
	ok(r.field.cluster_of[r.field.at(Vector2(Throw.lands(r)["at"].x, Throw.lands(r)["at"].z))] - 1 == f01, "(from 9 m a rocket comes down in it)")
	var seq: int = r.news_count
	steps(r, 400, {"harvest": true})
	ok(r.field.cut[f01] > 20 and not r.known(f01) and finds(r, seq).is_empty() and r.zone == -1, "rockets fired at it from 9 m for 400 ticks cut %d of its plants: its gift is still unknown, and none is given meanwhile" % r.field.cut[f01])
	ok(r.bonus(r.buff(f01)["stat"]) == 0, "(nothing of it counts)")
	r.pos.y = 8.0                                      # FIXTURE: on a height that is to come, looking down at it
	r.pitch = -0.7
	steps(r, 1)
	ok(not r.known(f01), "from 8 m above the ground, looking down at it: unknown")
	r.qa = true                                        # QA access holds every tool; it sees no more than a player
	steps(r, 2)
	ok(not r.known(f01) and r.shown_gift(f01)["stat"] == "", "nor does QA access show it")
	# running past: three metres from its corn at six times the speed, and then through its edge
	var fast := fresh(1, func(d: Dictionary) -> void: d["player"]["walk_mps"] = 27.6)
	var e := open_side(fast, "f01")
	stand(fast, e, 3.0)
	fast.yaw += PI * 0.5                               # along its edge
	steps(fast, 40, {"move": Vector2(0, 1)})
	ok(not fast.known(place_of(fast, "f01")), "run past it at six times the speed, three metres off: unknown")
	part("not_from_afar")

func from_afar_when_done() -> void:
	var r := fresh()
	var k := place_of(r, "f01")
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in cells.size() - 1:                         # FIXTURE: all but its last plant are cut, by nobody
		r.field.hp[cells[i]] = 0
		r.field.cut[k] += 1
	ok(not r.known(k), "(a field with one plant left that nobody ever stood in: unknown)")
	r.pos = Vector3(60.0, 0, 60.0)                     # the player is far from it
	var seq: int = r.news_count
	r._blow(cells[-1], {"plant": cells[-1], "first": cells[-1], "of": 1, "by": "rocket", "yaw": 0.0})
	var kinds: Array = told(r, seq).filter(func(x: String) -> bool: return x in ["found", "cleared", "harvested"])
	ok(kinds == ["harvested", "found", "cleared"] and finds(r, seq) == ["f01 %s done" % r.buff(k)["stat"]] and r.known(k), "its last plant falls to a rocket from afar: what it gave is known in that tick, by its being done, and not a tick before")
	ok(r.lasting == {r.buff(k)["stat"]: 30} and r.bonus(r.buff(k)["stat"]) == 30, "and it is given for good, once: +0.3%")
	r._find(k, "contact")
	r._blow(cells[-1], {"plant": cells[-1], "first": cells[-1], "of": 1, "by": "rocket", "yaw": 0.0})
	ok(finds(r, seq).size() == 1 and r.found.count("f01") == 1 and r.lasting == {r.buff(k)["stat"]: 30}, "told again, struck again: nothing more")
	# found by contact, then done: known once, given once
	var b := fresh()
	var first := front(b)
	stand_before(b, first, 1.2)
	steps(b, 2)
	var s: int = b.field.starter()
	for c in b.field.cells_of(s):
		while b.field.standing(c):
			b._blow(c, {"plant": c, "first": c, "of": 1, "by": "hand", "yaw": 0.0})
	b.step(want())
	ok(b.found == ["f00"] and b.lasting == {"harvest": 30} and b.local("harvest") == 0 and b.bonus("harvest") == 30 and b.found.count("f00") == 1, "a field found by coming to it and then cut: found once, and its +0.3% counts once: for good now, and no longer as the field's own")
	part("from_afar_when_done")

func behind_a_fence() -> void:
	var r := regions()
	# the Hills' corn nearest to Homestead's fence, with the gate locked
	var best := -1
	var least := INF
	for id: String in ["f04", "f08", "f12"]:
		for c in r.field.cells_of(place_of(r, id)):
			if absf(r.field.centre(c).x + 48.0) < least and absf(r.field.centre(c).y) < 60.0:
				least = absf(r.field.centre(c).x + 48.0)
				best = c
	var k: int = r.field.cluster_of[best] - 1
	var at: Vector2 = r.field.centre(best)
	r.tools = {"rocket": true}
	r.held = "rocket"
	r.pos = Vector3(-47.4, 0, at.y)
	r.yaw = WEST
	r.pitch = 0.1
	steps(r, 5, {"harvest": true})
	ok(not r.known(k) and r.zone == -1, "at Homestead's fence, looking over it at the Hills' corn %.1f m behind, with the rocket: unknown" % least)
	r.pos = Vector3(at.x + 1.2, 0, at.y)               # FIXTURE: set down in the Hills, at that corn, with the gate locked
	steps(r, 3)
	ok(not r.known(k) and r.zone == -1 and r.bonus(r.buff(k)["stat"]) == 0, "and even set down beside it in the region that is locked: unknown, and nothing is given")
	r.field.hp[best] = 0                                # FIXTURE: one of its plants is gone, and the player is set down on that very ground, inside the field
	r.field.cut[k] += 1
	r.pos = Vector3(at.x, 0, at.y)
	steps(r, 3)
	ok(not r.known(k) and r.zone == -1 and r.here() == -1, "nor set down on the field's own ground: a field of a region that is locked is nowhere one can be")
	for id: String in ["f00", "f01"]:                  # FIXTURE: a key
		var d := place_of(r, id)
		for c in r.field.cells_of(d):
			r.field.hp[c] = 0
		r.field.cut[d] = int(r.field.clusters[d]["size"])
		r._done(d)
	r.open_gate("g1")
	r.pos = Vector3(at.x + 1.2, 0, at.y)
	var seq: int = r.news_count
	steps(r, 3)
	ok(r.known(k) and finds(r, seq).size() == 1 and r.zone == k, "with the gate open the same place finds it")
	part("behind_a_fence")

func saves() -> void:
	var r := fresh()
	stand_before(r, front(r), 1.2)
	steps(r, 2)
	stand(r, open_side(r, "f03"), 1.0)
	steps(r, 2)
	ok(r.found == ["f00", "f03"], "(two fields found, in this order)")
	var s: Dictionary = Save.exact(Save.plain(r.to_save()))
	var b := fresh(9)
	b.from_save(s)
	ok(b.found == ["f00", "f03"] and finds(b).is_empty() and b.gives == r.gives and b.shown_gift(place_of(b, "f01"))["stat"] == "", "saved and read: the same two are known, in their order, nothing is told as if it had just happened, and the others are as unknown as before")
	# three farms in three places: each keeps its own
	var paths: Array = [1, 2, 3].map(func(n: int) -> String: return Save.slot_path(n).replace(".json", "-gifts-test.json"))
	var farms: Array = []
	for n in 3:
		var farm := fresh(n + 1)
		for id: String in ["f01", "f02", "f03"].slice(0, n + 1):
			stand(farm, open_side(farm, id), 1.0)
			steps(farm, 2)
		Save.write(farm.to_save(), paths[n], 1)
		farms.append(farm.found.duplicate())
	var each := true
	for n in 3:
		var back := fresh()
		back.from_save(Save.read(paths[n]))
		each = each and back.found == farms[n] and back.found.size() == n + 1
		DirAccess.remove_absolute(ProjectSettings.globalize_path(paths[n]))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(paths[n] + ".before"))
	ok(each, "three farms written to three saves, with one, two and three fields found: each is read with its own")
	# a farm from before gifts were hidden: no list in the save
	var old := fresh()
	var half := place_of(old, "f02")
	var cells: PackedInt32Array = old.field.cells_of(half)
	for i in 200:
		old.field.hp[cells[i]] = 0
	for c in old.field.cells_of(place_of(old, "f05")):
		old.field.hp[c] = 0
	old._regrow(old.field.hp)
	old._count_up()
	var legacy: Dictionary = Save.exact(Save.plain(old.to_save()))
	legacy.erase("found")
	legacy.erase("gives")
	var c := fresh()
	c.from_save(legacy)
	ok(c.found == ["f02", "f05"] and c.gives == old.gives and c.lasting == {"price": 30}, "a farm from before this step (no list in it): the fields one has cut in are known, the others are for finding; what was given is given (%s)" % [c.found])
	var lie: Dictionary = s.duplicate(true)
	lie["found"] = ["f00", "f00", "f99", 3, "f07"]
	var d := fresh()
	d.from_save(lie)
	ok(d.found == ["f00", "f07"], "a list with a field twice, a field that is not there and a number: each field once")
	part("saves")

func the_deal() -> void:
	var data_says := {}
	for b: Dictionary in rows()["buffs"]:
		data_says[b["field"]] = b["stat"]
	ok(fresh(1).gives == data_says and fresh(77).gives == data_says, "in the published world of two rings every field gives what it always gave, whatever the seed")
	var deals := {}
	var balanced := true
	var first_kept := true
	var sums := true
	for luck_seed in range(1, 41):
		var r := regions(luck_seed)
		deals[JSON.stringify(r.gives)] = true
		var count := {}
		for id: String in r.gives:
			count[r.gives[id]] = int(count.get(r.gives[id], 0)) + 1
		balanced = balanced and count == {"harvest": 6, "price": 4, "walk": 4}
		first_kept = first_kept and r.gives["f00"] == "harvest"
		if luck_seed <= 4:
			for k in r.field.clusters.size():             # FIXTURE: everything cut
				for c in r.field.cells_of(k):
					r.field.hp[c] = 0
			r._regrow(r.field.hp)
			r._count_up()
			sums = sums and r.lasting == {"harvest": 180, "price": 120, "walk": 120}
	ok(balanced and first_kept, "in the world of regions every farm is dealt six Harvest Speed, four Price and four Walk Speed, as the data has them, and the first field keeps its own")
	ok(deals.size() >= 30 and not deals.has(JSON.stringify(data_says)), "forty farms have %d different deals, and none is the old one that went round by the fields' numbers" % deals.size())
	ok(sums, "with everything cut the sums are what they always were: +1.8%, +1.2%, +1.2%")
	ok(regions(5).gives == regions(5).gives and regions(5).luck.state == fresh(5).luck.state, "the same seed deals the same, and the dealing takes nothing from the rules' own luck")
	var a := regions(5)
	var s: Dictionary = Save.exact(Save.plain(a.to_save()))
	var b := regions(6)
	ok(b.gives != a.gives, "(another seed, another deal)")
	b.from_save(s)
	ok(b.gives == a.gives and Array(b.gifts_now) == Array(a.gifts_now), "a farm that is read keeps its deal, whatever the dice of the game that reads it")
	var bad: Dictionary = s.duplicate(true)
	for id: String in bad["gives"]:
		bad["gives"][id] = "harvest"
	var c := regions(6)
	c.from_save(bad)
	ok(c.gives == data_says, "a save whose deal is fourteen times Harvest Speed is not believed: the data's deal")
	bad = s.duplicate(true)
	bad["gives"]["f03"] = "luck"
	c = regions(6)
	c.from_save(bad)
	ok(c.gives == data_says, "nor one with a gift that is none")
	part("the_deal")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

## The real scene: nothing of a gift that is not known is in what is drawn.
## All that is drawn of the world, as numbers: how many meshes, the stones along the fields, the picture of the ground's edges, and every mesh's corners and colours.
func all_drawn(v: Node3D) -> Array:
	var meshes: Array = []
	for node: Node in v.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = node.mesh if node is MeshInstance3D else (node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else null)
		if mesh != null and node != v._hand and not v._hand.is_ancestor_of(node):
			for i in mesh.get_surface_count():
				meshes.append(hash(mesh.surface_get_arrays(i)))
	return [meshes.size(), v.edges.stones.hash(), hash(v.Edges.picture(v._rules.field, v.Edges.of(v._rules.field)).get_data()), meshes]

func on_the_glass() -> void:
	var pictures: Array = []
	for luck_seed: int in [3, 4]:
		var main: Node = load("res://scenes/main.tscn").instantiate()
		main.title_first = false                       # FIXTURE: straight into the game
		main.world_layout = "regions"
		main.world_open = true
		main.luck_seed = luck_seed
		root.add_child(main)
		await ticks(2)
		main.new_game(true)                            # a new farm, whatever the game before it left in the save
		await ticks(4)
		var r: RefCounted = main.rules
		var v: Node3D = main.view
		pictures.append({"gives": r.gives.duplicate(), "world": all_drawn(v), "chip": main.hud.bonuses.here_box})
		if luck_seed == 3:
			var first := front(r)
			stand_before(r, first, 1.2)
			await ticks(3)
			var k: int = r.field.starter()
			ok(r.found == ["f00"] and main.hud.bonuses.here_box.size.x > 100.0 and main.hud.bonuses._found_since() < main.hud.bonuses.REVEAL, "at the first field: the chip under the count says what it gives, with its ring")
			ok(v.edges.stones.hash() == pictures[0]["world"][1], "and where the field ends looks as it did")
			await ticks(main.hud.bonuses.REVEAL + 3)
			ok(main.hud.bonuses._found_since() >= main.hud.bonuses.REVEAL and main.hud.bonuses.here_box.size.x > 100.0, "%d ticks on the ring is gone and the chip stays" % main.hud.bonuses.REVEAL)
			main.save()
			main.new_game(false)
			await ticks(3)
			ok(main.rules.found == ["f00"] and main.hud.bonuses._found_since() > 1000, "saved and read: the first field is known, and no ring comes as if it had just been found")
		main.queue_free()
		await create_timer(0.3).timeout
	ok(pictures[0]["gives"] != pictures[1]["gives"] and pictures[0]["world"] == pictures[1]["world"] and pictures[0]["world"][0] > 40 and pictures[0]["chip"] == Rect2() and pictures[1]["chip"] == Rect2(), "two new farms with two different deals: %d meshes stand in the world and every one is the same to the last corner and colour, the fields' edges are the same picture and the same stones, and the glass says nothing: no player can tell them apart" % pictures[0]["world"][0])
	part("on_the_glass")
