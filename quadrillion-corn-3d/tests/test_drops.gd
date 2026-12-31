extends "res://tests/kit.gd"
## Step 46 (#279): corn on the ground. What a rake and a rocket cut falls where its plant stood and lies there until the player comes near with a place in
## the bag; what a hand and a vacuum cut goes into the bag at once. That every corn is somewhere at every tick, and paid for once; which are taken when not
## all fit; that no fence, wall or locked region is reached over; that a farm put away and read has the same corn in the same places; and that a farm full
## of corn costs no more. FIXTURES are named where they are.

const Robot := preload("res://src/robot.gd")
const Drops := preload("res://src/view/drops.gd")
const PARTS := ["falls", "standing_still", "table", "direct", "full", "few", "again", "once", "fences", "walls", "midair", "old", "broken", "long", "together", "reckoned", "many"]

func _init() -> void:
	falls()
	standing_still()
	table()
	direct()
	full()
	few()
	again()
	once()
	fences()
	walls()
	midair()
	old()
	broken()
	long()
	together()
	reckoned()
	many()
	done("drops", PARTS)

func farm(tool := "", bag := 0) -> RefCounted:
	var r := let_out(fresh(1, func(d: Dictionary) -> void:
		regions_world(d)
		d["player"]["carry"] = int(rows()["player"]["carry"])))
	if bag > 0:
		r.owned["bag"] = bag
		r._add_up()
	if tool != "":
		r.tools[tool] = true
		r.hold(tool)
	return r

func k_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

## A plant of a field with corn on all sides of it, so many deep.
func inside(r: RefCounted, id: String, deep := 6, nth := 0) -> int:
	var k := k_of(r, id)
	for c: int in r.field.cells_of(k):
		var whole := true
		for dz in range(-deep, deep + 1):
			for dx in range(-deep, deep + 1):
				whole = whole and r.field.cluster_of[c + dz * r.field.grid + dx] == k + 1 and r.field.standing(c + dz * r.field.grid + dx)
		if whole:
			nth -= 1
			if nth < 0:
				return c
	return -1

func all_corn(r: RefCounted) -> int:                 # every corn that was ever cut, wherever it is now
	return r.corn + r.falling.size() + r.field.lying + r.hopper + r.popping * r.value("machine.corn") + (r.tray + r.popcorn + r.sold) * r.value("machine.corn") + (r.bot.cargo if r.bot != null else 0)

func lying(r: RefCounted) -> Array:
	return range(r.field.lies.size()).filter(func(id: int) -> bool: return r.field.lies[id] != 0)

func put(r: RefCounted, at: Vector2) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO

## FIXTURE: corn that was cut and lies.
func lay(r: RefCounted, ids: Array) -> void:
	for id: int in ids:
		if r.field.hp[id] > 0:
			r.field.hit(id, 100000)
			r._fallen(id)
		r.field.lay(id)
	r._none_at = Vector2.INF

func burst(r: RefCounted, id: int) -> void:            # FIXTURE: a rocket that comes down on a cell out of the sky
	var c: Vector2 = r.field.centre(id)
	r.flying.append({"from": [c.x, r.ground(c) + 9.0, c.y], "way": [0.0, 0.0, 0.0], "drop": 14.0, "fired": r.tick})

func falls() -> void:
	var r := farm("rake")
	var id := inside(r, "f01")
	for dz in range(1, 7):                              # FIXTURE: a lane to stand in
		for dx in range(-3, 4):
			r.field.hit(id + dz * r.field.grid + dx, 100000)
	var cut0: int = r.field.cut[k_of(r, "f01")]
	stand_before(r, id, 2.2)
	put(r, r.place())
	r.pitch = -0.1
	var lands := int(r.data["plant"]["land_ticks"])
	var since: int = r.news_count
	while r.harvested == 0:
		r.step(want({"harvest": true}))
	var n: int = r.harvested
	var cut: Array = r.news.filter(func(e: Dictionary) -> bool: return int(e["seq"]) > since and e["kind"] == "harvested").map(func(e: Dictionary) -> int: return int(e["plant"]))
	ok(n == 9 and r.corn == 0 and r.falling.size() == 9 and r.field.lying == 0, "a rake fells nine: they are cut, their corn is in the air, and the bag has none of it")
	ok(r.field.cut[k_of(r, "f01")] == cut0 + 9, "the field has counted them already")
	steps(r, lands - 1)
	ok(r.falling.size() == 9 and r.field.lying == 0 and r.corn == 0, "for %d ticks they fall" % (lands - 1))
	steps(r, 1)
	cut.sort()
	ok(r.falling.is_empty() and lying(r) == cut and told(r, since).count("lies") == 1 and told(r, since).count("landed") == 0, "then each lies in its plant's own cell")
	steps(r, 600)
	ok(r.field.lying == 9 and r.corn == 0 and told(r, since).count("picked") == 0, "and who stands %.1f m off for ten seconds has none of it" % r.place().distance_to(r.field.centre(id)))
	put(r, r.field.centre(id) + Vector2(0, 0.7))
	r.step(want())
	ok(r.corn == 3 and r.field.lying == 6, "who comes near has it without a press: three in a tick")
	steps(r, 60)
	ok(r.field.lying == 6 and r.corn == 3, "all that is within %.1f m (%d), and no more" % [r.pickup(), r.corn])
	put(r, r.field.centre(id) + Vector2(0, -0.8))
	steps(r, 60)
	ok(r.corn == 9 and r.field.lying == 0 and r.harvested == 9 and told(r, since).count("picked") == 9, "a step further the rest: nine were cut, nine picked up, each once")
	part("falls")

## Who stands still while it comes down about them has it, though the rules had looked before and found nothing in reach; and what stands between is asked
## again where one comes to, not only where one was.
func standing_still() -> void:
	var r := farm()
	var id := inside(r, "f01")
	for dz in range(-3, 4):                             # FIXTURE: a bare place
		for dx in range(-3, 4):
			r.field.hit(id + dz * r.field.grid + dx, 100000)
	put(r, r.field.centre(id))
	lay(r, [id + 3])                                     # 2.4 m off: it is looked at, and nothing is in reach
	steps(r, 30)
	ok(r.corn == 0 and r.field.lying == 1, "corn 2.4 m off lies there")
	r.falling.append([id + 1, r.tick + 5])               # FIXTURE: what a rocket cut 0.8 m from the one who stands there
	steps(r, 6)
	ok(r.corn == 1 and r.field.lying == 1, "what comes down 0.8 m from one who does not move is picked up in that tick (bag %d, on the ground %d)" % [r.corn, r.field.lying])
	# a locked region's is not taken, fence or no fence
	var far: int = r.field.cells_of(range(r.field.clusters.size()).filter(func(k: int) -> bool: return not r.open_land(r.field.cells_of(k)[0]) and not r.unlocked(r.plan.region_at(r.field.cells_of(k)[0])))[0])[0]
	r.fences = []                                        # FIXTURE: no fence stands anywhere
	lay(r, [far])
	put(r, r.field.centre(far))
	r._about_at = Vector2.INF
	steps(r, 30)
	ok(r.field.lies[far] == 1, "corn of a region that is locked stays there, though nothing stands between")
	# from one place to another: the machine is found where one comes to
	r = farm()
	r.data["player"]["pickup_cm"] = 400
	var m := Vector2(float(r.data["machine"]["x"]), float(r.data["machine"]["z"]))
	var behind: int = r.field.at(m - Vector2(0, 1.6))
	r.field.cluster_of[behind] = 1                       # FIXTURE: corn behind the machine, and more in a field, that is picked up first
	put(r, r.field.centre(id))
	lay(r, [id])
	steps(r, 3)
	r.field.lay(behind)
	put(r, m + Vector2(0, 1.4))
	r._none_at = Vector2.INF
	steps(r, 30)
	ok(r.corn == 1 and r.field.lies[behind] == 1, "nothing comes through the machine for one who came from a field (bag %d)" % r.corn)
	part("standing_still")

## What the picture has in its squares, and what each field counts, is what lies: as it falls and is picked up in any order.
func table() -> void:
	var r := farm()
	var paint := StandardMaterial3D.new()
	var d := Drops.new()
	d.build(r.field, paint)
	var dice := RandomNumberGenerator.new()
	dice.seed = 9
	var cells: PackedInt32Array = r.field.cells_of(k_of(r, "f01"))
	var there: Array = []
	var wrong := ""
	for i in 1500:
		if there.size() < 5 or dice.randf() < 0.6:
			var id: int = cells[dice.randi_range(0, 700)]
			r.field.hit(id, 100000)
			if r.field.lay(id):
				there.append(id)
				d.told({"kind": "lies", "plants": [id]})
		else:
			var id: int = there.pop_at(dice.randi_range(0, there.size() - 1))
			r.field.pick(id)
			d.told({"kind": "picked", "plant": id})
		if i % 50 == 0:
			d.show_tick(r.field.centre(cells[dice.randi_range(0, 700)]))
		var n := 0
		for q: Dictionary in d._squares.values():
			n += q["ids"].size()
			for j in q["ids"].size():
				if r.field.lies[q["ids"][j]] == 0 or q["at"].get(q["ids"][j], -1) != j:
					wrong = "step %d: plant %d" % [i, q["ids"][j]]
			if q["node"] != null and q["node"].multimesh.visible_instance_count != q["ids"].size():
				wrong = "step %d: %d are drawn of %d" % [i, q["node"].multimesh.visible_instance_count, q["ids"].size()]
		if n != r.field.lying or n != d._shown:
			wrong = "step %d: %d in the squares, %d lie" % [i, n, r.field.lying]
		if wrong != "":
			break
	ok(wrong == "" and there.size() > 100, "1,500 times one comes down or is picked up: the picture's squares hold what lies, each in its place (%d) %s" % [there.size(), wrong])
	var by_field := range(r.field.clusters.size()).map(func(k: int) -> int: return Array(r.field.cells_of(k)).filter(func(id: int) -> bool: return r.field.lies[id] != 0).size())
	ok(Array(r.field.lies_in) == by_field, "and each field has counted its own")
	d.free()
	part("table")

func direct() -> void:
	for tool: String in ["hand", "vacuum"]:
		var r := farm(tool)
		var id := inside(r, "f01")
		for dz in range(1, 4):
			for dx in range(-2, 3):
				r.field.hit(id + dz * r.field.grid + dx, 100000)
		stand_before(r, id, 1.2)
		put(r, r.place())
		r.pitch = -0.1
		var bad := ""
		for i in 900:
			var had: int = r.harvested
			r.step(want({"harvest": true}))
			if r.corn != mini(10, r.harvested) or r.corn + r.falling.size() + r.field.lying != r.harvested:
				bad = "%d cut and %d in the bag at tick %d (%d before)" % [r.harvested, r.corn, i, had]
			if tool == "hand" and not r.field.standing(r.aimed()):
				break
		ok(bad == "" and r.corn > 0, "%s: what it cuts is in the bag in the same tick, as long as there is a place (%d) %s" % [tool, r.corn, bad])
		if tool == "vacuum":
			ok(r.corn == 10 and r.harvested > 10 and r.field.lying + r.falling.size() == r.harvested - 10, "then it cuts on and the rest falls: %d cut, %d lie" % [r.harvested, r.field.lying])
			steps(r, 60)
			var lay: int = r.field.lying
			steps(r, 300)
			ok(r.field.lying == lay and r.corn == 10, "none of it is picked up while the bag is full")
			var cut_now: int = r.harvested
			r.corn = 0
			r.harvested -= 10
			put(r, r.field.centre(lying(r)[0]))
			steps(r, 60)
			ok(r.corn > 0 and r.corn <= 10 and r.corn + r.field.lying == cut_now - 10, "with a place again what is in reach comes by itself: %d" % r.corn)
	part("direct")

func full() -> void:
	var r := farm("rake")
	r.tools["rocket"] = true
	r.owned["blast"] = 1
	r._add_up()
	r.corn = 10
	var id := inside(r, "f03", 8)
	stand_before(r, id, 0.4)
	for dz in range(0, 3):
		for dx in range(-2, 3):
			r.field.hit(id + dz * r.field.grid + dx, 100000)
	put(r, r.field.centre(id))
	r.pitch = -0.1
	var since: int = r.news_count
	for i in 400:
		r.step(want({"harvest": true}))
	ok(r.corn == 10 and r.harvested >= 9 and r.field.lying + r.falling.size() == r.harvested and not told(r, since).has("spills"), "with a full bag a rake goes on (%d), and it all lies" % r.harvested)
	r.hold("rocket")
	r.pitch = 1.1
	r.ready_at = 0
	r.step(want())
	r.step(want({"harvest": true}))
	ok(told(r, since).has("fired"), "and a rocket leaves with a full bag")
	steps(r, 400)
	var mid := inside(r, "f03", 6, 300)
	var before: int = r.harvested
	burst(r, mid)
	steps(r, 120)
	ok(r.harvested - before == 97 and r.corn == 10 and r.field.lying == r.harvested, "97 at once out of a large one, and every one of them lies (%d in all)" % r.field.lying)
	ok(r.field.lies[mid] == 1 and r.patch(r.cell_of(mid), r.rows("rocket")).all(func(c: int) -> bool: return r.field.lies[c] == 1), "in the 97 cells they were cut in")
	part("full")

func few() -> void:
	var r := farm()
	var id := inside(r, "f01")
	var all: Array = r.patch(r.cell_of(id), [5, 5, 5, 5, 5])
	lay(r, all)
	r.corn = 7
	r.harvested += 7
	put(r, r.field.centre(id) + Vector2(0.13, 0.06))
	var order: Array = all.map(func(c: int) -> Array: return [r.place().distance_to(r.field.centre(c)), c])
	order.sort()
	var since: int = r.news_count
	steps(r, 30)
	var got: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "picked").map(func(n: Dictionary) -> int: return int(n["plant"]))
	ok(got == order.slice(0, 3).map(func(o: Array) -> int: return o[1]) and r.corn == 10 and r.field.lying == 22, "with three places left the three nearest are taken, in that order, and 22 stay")
	ok(told(r, since).count("full") == 1, "and it says once that the bag is full")
	steps(r, 600)
	ok(r.field.lying == 22 and r.corn == 10 and all_corn(r) == r.harvested, "nothing is lost while one stands among them")
	r.corn = 0
	r.harvested -= 10
	steps(r, 30)
	ok(r.corn == all.filter(func(c: int) -> bool: return r.place().distance_to(r.field.centre(c)) <= r.pickup()).size() - 3, "with room again, without a step, the rest of what is in reach: %d" % r.corn)
	part("few")

## To and fro over the same corn, to the machine and the stall and back.
func again() -> void:
	var r := farm()
	var id := inside(r, "f01")
	lay(r, r.patch(r.cell_of(id), r.rows("rocket")))
	var all: int = r.field.lying
	var trips := 0
	while r.field.lying > 0 and trips < 20:
		for z in range(-5, 6):
			for x in range(-5, 6):
				put(r, r.field.centre(id) + Vector2(x if z % 2 == 0 else -x, z) * 0.8)
				r.step(want())
				if all_corn(r) != r.harvested:
					ok(false, "a corn is missing or too much: %d of %d" % [all_corn(r), r.harvested])
					return
		for b: String in ["machine", "stall"]:
			r.pos = beside(r, b)
			steps(r, 200)
			if b == "machine":
				steps(r, 1)
		trips += 1
	ok(all == 69 and trips == 7 and r.sold == 6 and r.corn == 9 and r.cents == 6000, "69 in seven walks with a bag of ten: 60 sold as six popcorn, nine in the bag")
	part("again")

## A field that falls to rockets is done when its last plant falls, not when its corn is picked up; and once.
func once() -> void:
	var r := let_out(farm())
	var k: int = r.pen_field()
	var cells: PackedInt32Array = r.field.cells_of(k)
	for c in cells.slice(0, 60):
		lay(r, [c])
	put(r, Vector2(-11.0, 12.0))
	r.tools["rocket"] = true
	var since: int = r.news_count
	for c: int in [cells[95], cells[65], cells[70], cells[99], cells[60]]:
		burst(r, c)
		steps(r, 120)
	ok(r.cleared(k) and told(r, since).count("cleared") == 1 and r.keys_made() == 1 and r.corn == 0 and r.field.lying == 100, "the field is done with a hundred corn on the ground: its gift and its key are there")
	var lasting: Dictionary = r.lasting.duplicate()
	r.owned["bag"] = 8
	r._add_up()
	for c in cells:
		put(r, r.field.centre(c))
		r.step(want())
	ok(r.corn == 100 and r.field.lying == 0 and r.lasting == lasting and r.keys_made() == 1 and r.harvested == 100 and told(r, since).count("cleared") == 1, "and picking it all up gives a hundred corn, and no second gift, key or count")
	part("once")

func fences() -> void:
	# the enclosure a farm begins in: nothing outside it
	var r := fresh(1, regions_world)
	var wall: Rect2 = r.pen["rect"]
	var out := -1
	var near := INF
	for id in r.field.hp.size():
		if r.field.hp[id] > 0 and not r.in_pen(r.field.centre(id)):
			var c: Vector2 = r.field.centre(id)
			var d := c.distance_to(c.clamp(wall.position, wall.end))
			if d < near:
				near = d
				out = id
	var c: Vector2 = r.field.centre(out)
	r.data["player"]["pickup_cm"] = int(near * 100.0) + 200      # FIXTURE: an arm that is long enough
	lay(r, [out])
	put(r, c.clamp(wall.position + Vector2.ONE * 0.5, wall.end - Vector2.ONE * 0.5))
	steps(r, 60)
	ok(r.field.lying == 1 and r.place().distance_to(c) < r.pickup() and r.in_pen(r.place()), "corn %.1f m away behind the enclosure's boards stays there" % r.place().distance_to(c))
	let_out(r)
	r.step(want())
	ok(r.field.lying == 0, "and comes when they are gone")
	# a fence between two regions, and its locked region
	for state in 4:                                       # locked; its gate opened; walked through, so that it is low; and from its own side
		r = farm()
		var g: Dictionary = r.plan.gates[0]
		var pieces: Array = r.fences.filter(func(f: Dictionary) -> bool: return int(f["gate"]) == 0 and not f["opening"] and f["along"] == "z")
		var box: Rect2 = pieces[pieces.size() / 2]["rect"]
		var here: Vector2 = box.get_center() + Vector2(0.7, 0.0)
		var there: int = r.field.at(box.get_center() - Vector2(0.9, 0.0))
		r.field.cluster_of[there] = 1                         # FIXTURE: a plant that stood right behind the fence
		r.field.lay(there)
		r.ledger = {"done": [], "opened": ["g1"] if state > 0 else [], "crossed": ["g1"] if state > 1 else []}
		r._fence_up()
		put(r, here if state < 3 else r.field.centre(there) + Vector2(-0.5, 0.0))
		r.data["player"]["pickup_cm"] = 300
		steps(r, 30)
		var fence: float = r.fence_high[r.fences.find(pieces[pieces.size() / 2])]
		ok(String(g["id"]) == "g1" and r.open_land(there) == (state > 0) and r.field.lying == (0 if state >= 2 else 1), ["behind the fence of a region that is locked it lies", "with the gate opened it lies still: the fence is between", "over what is left of the fence (%.1f m), which one can jump over, one can reach" % fence, "and from its own side"][state])
	part("fences")

func walls() -> void:
	var r := farm()
	r.data["player"]["pickup_cm"] = 400
	var id: int = r.field.at(Vector2(float(r.data["machine"]["x"]), float(r.data["machine"]["z"]) - 1.6))
	r.field.cluster_of[id] = 1                                 # FIXTURE: corn behind the machine
	r.field.lay(id)
	put(r, Vector2(float(r.data["machine"]["x"]), float(r.data["machine"]["z"]) + 1.4))
	steps(r, 30)
	ok(r.field.lying == 1 and r.place().distance_to(r.field.centre(id)) < 4.0, "nothing comes through the machine")
	put(r, Vector2(float(r.data["machine"]["x"]) - 1.6, float(r.data["machine"]["z"]) - 1.6))
	steps(r, 5)
	ok(r.field.lying == 0, "and it does round its corner")
	part("walls")

## A farm that is put away while corn falls, lies and is picked up goes on as if it had not been.
func midair() -> void:
	const FILE := "user://test_drops_save.json"
	var wrong := ""
	var seen := {"falls": 0, "lies": 0}
	var dice := RandomNumberGenerator.new()
	dice.seed = 46
	for run in 10:
		var r := farm("rake", 1 + run % 3)
		r.tools["rocket"] = true
		r.data["rake"]["damage"] = 100                          # FIXTURE: a rake that fells at a stroke, so that much falls in a short time
		if run % 2 == 1:
			r.hold("rocket")
		var id := inside(r, "f01", 3, run * 40)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				r.field.hit(id + dz * r.field.grid + dx, 100000)
				r.harvested += 1
				r.corn += 1 if r.room() > 0 else 0
		r.harvested = r.corn
		put(r, r.field.centre(id))
		r.pitch = -0.2 if run % 2 == 0 else 1.25
		burst(r, id - 6 * r.field.grid)
		var plan: Array = []
		var w := want()
		for i in 500:
			if i % 25 == 0:
				w = want({"move": Vector2(dice.randf_range(-1, 1), dice.randf_range(-1, 1)).limit_length(1.0), "look": Vector2(dice.randf_range(-0.05, 0.05), 0.0), "harvest": dice.randi() % 5 != 0})
			plan.append(w)
		var at := 150 + dice.randi() % 200 if run % 3 != 0 else 0
		while run % 3 == 0 and at < 480 and (at < 150 or r.falling.is_empty()):      # some of them while corn falls
			at += 1
			r.step(plan[at - 1])
		for i in (at if run % 3 != 0 else 0):
			r.step(plan[i])
		seen["falls"] += int(not r.falling.is_empty())
		seen["lies"] += int(r.field.lying > 0)
		var there := lying(r)
		var up: Array = r.falling.duplicate(true)
		Save.write(r.to_save(), FILE)
		var again := farm()
		again.data["rake"]["damage"] = 100
		again.from_save(Save.read(FILE))
		if lying(again) != there or again.falling != up or again.corn != r.corn or all_corn(again) != all_corn(r) or all_corn(r) != r.harvested:
			wrong += "run %d: %d lie and %d fall, and it was %d and %d; " % [run, again.field.lying, again.falling.size(), there.size(), up.size()]
		for i in range(at, 500):
			r.step(plan[i])
			again.step(plan[i])
		if lying(again) != lying(r) or again.falling != r.falling or again.corn != r.corn or again.pos != r.pos or all_corn(again) != again.harvested:
			wrong += "run %d goes on otherwise; " % run
	ok(wrong == "" and seen["falls"] >= 2 and seen["lies"] >= 6, "ten farms put away in the middle of it (%s) have the same corn in the same cells, and go on alike %s" % [seen, wrong])
	part("midair")

## A farm of 0.1.12 has cut thousands with a rake and a rocket: their corn went into the bag then, and none of it lies about now.
func old() -> void:
	var r := farm("rake")
	var id := inside(r, "f01")
	for c: int in r.patch(r.cell_of(id), r.rows("rocket")):
		r.field.hit(c, 100000)
		r.harvested += 1
	r.corn = 9
	var text: Dictionary = r.to_save()
	ok(not text.has("lying") and text.has("falling"), "a farm on whose ground nothing lies says nothing of it")
	text.erase("falling")
	var now := farm()
	now.from_save(text)
	put(now, now.field.centre(id))
	steps(now, 120)
	ok(now.field.lying == 0 and now.falling.is_empty() and now.corn == 9 and now.harvested == 69 and not told(now).has("picked"), "an older farm with 69 plants cut has no corn on the ground, and its bag is as it was")
	for path: String in ["res://tests/saves/old_2000.json", "res://tests/saves/old_14000.json", "res://tests/saves/old_45000.json"]:
		var got: Dictionary = Save.read(path)
		var was := farm()
		was.from_save(got)
		ok(not got.is_empty() and was.field.lying == 0 and was.corn == int(got["corn"]) and was.harvested == int(got["harvested"]), "%s: %d cut, %d in the bag, none on the ground" % [path.get_file(), was.harvested, was.corn])
	part("old")

## What a broken or a false save says lies where it cannot, does not.
func broken() -> void:
	var r := farm()
	var id := inside(r, "f01")
	lay(r, [id, id + 1])
	r.falling = [[id + 5, r.tick + 10]]                       # its plant stands
	var text: Dictionary = r.to_save()
	r.field.hp[id + 1] = 100                                  # FIXTURE: a plant that stands where the save says corn lies
	r.field.cut[k_of(r, "f01")] -= 1
	var other: Dictionary = r.to_save()
	other["lying"]["f02"] = PackedByteArray([1, 2, 3])
	other["lying"]["f99"] = other["lying"]["f01"]
	other["falling"] = [[id, r.tick + 5], [id - 1, "x"], 7, [-4, 3], [99999999, 3], [id + 5, r.tick], null]
	var now := farm()
	now.from_save(other)
	ok(lying(now) == [id] and now.falling.is_empty(), "corn lies only where a plant was cut, one to a cell, whatever is written: %s" % [lying(now)])
	now = farm()
	now.from_save(text)
	ok(now.field.lying == 2 and now.falling.is_empty(), "and what is right in it is read")
	var twice: Dictionary = r.to_save()
	r.field.hit(id + 5, 100000)
	twice = r.to_save()
	twice["falling"] = [[id + 5, r.tick + 7], [id + 5, r.tick + 9]]
	now = farm()
	now.from_save(twice)
	ok(now.falling == [[id + 5, r.tick + 7]], "one corn does not fall twice")
	part("broken")

func long() -> void:
	var r := farm()
	var id := inside(r, "f01")
	lay(r, [id])
	r.tick += 60 * 60 * 60 * 24 * 365                            # FIXTURE: a year of play goes by
	steps(r, 10)
	ok(r.field.lying == 1, "it lies there after a year")
	put(r, r.field.centre(id) + Vector2(0.3, 0.0))
	r.step(want())
	ok(r.corn == 1 and r.field.lying == 0, "and is as good as on the first day")
	part("long")

## The robot, which has a crate of its own, and the player with a rake in the same rows.
func together() -> void:
	var r := farm("rake", 2)
	var k := k_of(r, "f00")
	for c in r.field.cells_of(k):
		r.field.hit(c, 100000)
	r._count_up()
	r.found = ["f00", "f01"]
	r.robot = true
	r.bot = Robot.new()
	r.bot.begin(r)
	r.bot.send(r, "f01")
	var seen: int = 0
	var bad := ""
	var near := 0
	var dice := RandomNumberGenerator.new()
	dice.seed = 9
	var w := want()
	for i in 9000:
		if i % 40 == 0:
			w = want({"harvest": dice.randi() % 6 != 0, "move": Vector2(dice.randf_range(-0.4, 0.4), dice.randf_range(-0.2, 1.0))})
			if r.bot.state == "field":
				seen += 1
				if i % 400 == 0:
					put(r, r.bot.at + Vector2(1.0, 0.6))
				var to: Vector2 = r.bot.at - r.place()
				r.yaw = atan2(-to.x, -to.y)
		r.step(w)
		near += int(r.bot.at.distance_to(r.place()) < 2.5)
		if all_corn(r) != r.harvested or r.corn > r.carry():
			bad = "%d of %d at %d" % [all_corn(r), r.harvested, i]
			break
	ok(bad == "" and r.bot.cut > 50 and r.harvested - r.bot.cut > 50 and near > 3000, "the robot cut %d and the player %d in the same rows, at every tick each corn is in one place %s" % [r.bot.cut, r.harvested - r.bot.cut, bad])
	ok(r.field.lying > 0 and r.bot.cut == r.bot.cargo + r.bot.brought, "the robot has what it cut in its crate or in the machine, and leaves what lies (%d)" % r.field.lying)
	part("together")

## At every tick of a long walk over corn that lies: what is taken is what a plain reckoning over all of it says. The rules look about only when one has
## come far enough for something to be in reach, and this is what would find a corn that was passed over.
func reckoned() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 279
	var wrong := ""
	var took := 0
	var quiet := 0
	for run in 3:
		var r := farm("", 8)
		var id := inside(r, "f02", 6, 500 * run)
		var ids: Array = []
		for dz in range(-12, 13):
			for dx in range(-12, 13):
				var c: int = id + dz * r.field.grid + dx
				if r.field.hp[c] > 0:
					r.field.hit(c, 100000)
					if dice.randi() % 100 < [8, 30, 90][run]:
						ids.append(c)
		lay(r, ids)
		r.data["player"]["pickup_cm"] = [120, 200, 90][run]
		put(r, r.field.centre(id))
		var left := {}
		for c: int in ids:
			left[c] = true
		var w := want()
		for i in 2400:
			if i % 30 == 0:
				var home: Vector2 = (r.field.centre(id) - r.place()) * 0.12
				w = want({"move": (Vector2(dice.randf_range(-1, 1), dice.randf_range(-1, 1)) + Vector2(home.x, -home.y)).limit_length(1.0), "sprint": dice.randi() % 3 == 0, "jump": dice.randi() % 6 == 0})
				r.yaw = 0.0
			var since: int = r.news_count
			if i % 700 == 699:                                       # and read back in the middle of it: what is remembered of the last look is gone
				var again := farm()
				again.from_save(r.to_save())
				again.data["player"]["pickup_cm"] = r.data["player"]["pickup_cm"]
				again._add_up()
				r = again
				since = 0
			r.step(w)
			var must: Array = []
			for c: int in left:
				var d: float = r.place().distance_to(r.field.centre(c))
				if d <= r.pickup():
					must.append([d, c])
			must.sort()
			var got: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "picked").map(func(n: Dictionary) -> int: return int(n["plant"]))
			if got != must.slice(0, 3).map(func(m: Array) -> int: return m[1]):
				wrong = "run %d, tick %d: %s and not %s" % [run, i, got, must]
			for c: int in got:
				left.erase(c)
			took += got.size()
			quiet += int(must.is_empty())
	ok(wrong == "" and took > 150 and quiet > 2000, "7,200 ticks of walking, %d corn taken, and in %d ticks there was none in reach: at each the nearest three of what is in reach, and nothing else %s" % [took, quiet, wrong])
	part("reckoned")

## Every plant of the world cut, and all its corn on the ground: what a tick, a save and a reading cost then.
func many() -> void:
	var r := farm("", 8)
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}
	r._fence_up()
	var empty: Dictionary = r.to_save()
	for k in r.field.clusters.size():
		for id: int in r.field.cells_of(k):
			r.field.hit(id, 100000)
			r.field.lay(id)
	r._count_up()
	r.harvested = r.field.lying
	ok(r.field.lying == 62100, "62,100 corn lie")
	var walk := func(farm_: RefCounted) -> float:
		put(farm_, farm_.field.centre(inside_cut(farm_)))
		farm_.yaw = 1.0
		var from := Time.get_ticks_usec()
		for i in 1200:
			farm_.step(want({"move": Vector2(0.2, 1.0) if i % 240 < 120 else Vector2(-0.2, -1.0)}))
		return (Time.get_ticks_usec() - from) / 1200.0
	var cost: float = walk.call(r)
	ok(r.corn > 20 and all_corn(r) == r.harvested, "a walk of twenty seconds through it takes up %d" % r.corn)
	r.corn = 5000
	r.harvested = all_corn(r)
	var idle: float = walk.call(r)
	var bare := farm("", 8)
	bare.from_save(empty)
	for k in bare.field.clusters.size():
		for id: int in bare.field.cells_of(k):
			bare.field.hit(id, 100000)
	var none: float = walk.call(bare)
	ok(cost < none + 400.0 and idle < none + 60.0, "a tick costs %.0f µs among them, %.0f with a full bag, and %.0f where nothing lies" % [cost, idle, none])
	var from := Time.get_ticks_usec()
	var text: Dictionary = r.to_save()
	var saves := (Time.get_ticks_usec() - from) / 1000.0
	const FILE := "user://test_drops_many.json"
	Save.write(text, FILE)
	var size := FileAccess.get_file_as_bytes(FILE).size()
	from = Time.get_ticks_usec()
	var again := farm()
	again.from_save(Save.read(FILE))
	var reads := (Time.get_ticks_usec() - from) / 1000.0
	ok(again.field.lies == r.field.lies and again.field.lying == r.field.lying and again.field._heaps == r.field._heaps, "all of it is read back (written in %.1f ms, %d bytes; read with the farm in %.0f ms)" % [saves, size, reads])
	ok(size < 40000, "the save stays small")
	part("many")

func inside_cut(r: RefCounted) -> int:
	return r.field.cells_of(k_of(r, "f02"))[r.field.cells_of(k_of(r, "f02")).size() / 2]
