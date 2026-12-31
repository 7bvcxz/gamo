extends "res://tests/kit.gd"
## Step 32 (#265): the enclosure a new farm begins in. What it holds, that nobody gets out of it but by its key, that the key is had once and is no
## key of the regions', how it falls, and what becomes of a farm that is older than it.

const PARTS := ["holds", "shut", "key", "falls", "twice", "saves", "old", "guide", "rings"]
const HALF := 0.28                    # the body, as the data has it

func _init() -> void:
	holds()
	shut()
	key()
	falls()
	twice()
	saves()
	old()
	guide()
	rings()
	done("pen", PARTS)

func farm(luck_seed := 1) -> RefCounted:
	return fresh(luck_seed, regions_world)

## Cut the whole first field with the bare rule: the last plant with a real blow.
func cut_first(r: RefCounted, leave := 0) -> void:
	var cells: PackedInt32Array = r.field.cells_of(r.pen_field())
	for i in cells.size() - leave - 1:
		while r.field.standing(cells[i]):
			r._blow(cells[i], {"plant": cells[i], "first": cells[i], "of": 1, "by": "hand", "yaw": 0.0})
	if leave == 0:
		var last: int = cells[cells.size() - 1]
		stand_before(r, last)
		for n in 400:
			if not r.field.standing(last):
				break
			r.step(want({"harvest": true}))

func before_gate(r: RefCounted) -> void:
	var at: Vector2 = r.pen["gate"]["at"]
	r.pos = Vector3(at.x, 0.0, at.y + 1.1)
	r.going = Vector2.ZERO
	r.yaw = 0.0
	r.pitch = 0.0
	r.holding = false

## Every place of a lattice of a quarter of a metre that the body reaches on foot from where it stands, as the rules stop it.
func reach(r: RefCounted, most := 60.0) -> Dictionary:
	const STEP := 0.2
	var from := Vector2i((r.place() / STEP).round())
	var seen := {from: true}
	var next: Array[Vector2i] = [from]
	while not next.is_empty():
		var c: Vector2i = next.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var to := c + d
			if seen.has(to) or Vector2(to).length() * STEP > most:
				continue
			if r._deepest(Vector2(to) * STEP) != Vector2.ZERO:
				continue
			seen[to] = true
			next.append(to)
	return seen

func holds() -> void:
	var r := farm()
	var k: int = r.pen_field()
	ok(r.penned() and r.shut_in() and not r.pen_key(), "a new farm begins in the enclosure, without its key")
	ok(k >= 0 and int(r.field.clusters[k]["size"]) == 100 and r.field.cells_of(k).size() == 100, "the first field has exactly 100 plants")
	var box: Rect2 = r.pen["rect"]
	var inside := 0
	for id in r.field.cluster_of.size():
		if r.field.cluster_of[id] != 0 and box.has_point(r.field.centre(id)):
			inside += 1
	ok(inside == 100, "and no other plant stands in the enclosure (%d)" % inside)
	ok(box.has_point(r.place()) and r._deepest(r.place()) == Vector2.ZERO, "one begins in it, and in nothing solid")
	for id in ["machine", "stall"]:
		var b: Dictionary = r.data[id]
		ok(box.grow(-0.9).encloses(Rect2(float(b["x"]) - float(b["half_x"]), float(b["z"]) - float(b["half_z"]), 2.0 * float(b["half_x"]), 2.0 * float(b["half_z"]))), "the %s stands in it, with room behind it" % id)
	var h: Dictionary = r.data["house"]
	ok(not box.intersects(Rect2(float(h["x0"]) - 0.3, float(h["z0"]) - 0.3, float(h["x1"]) - float(h["x0"]) + 0.6, float(h["z1"]) - float(h["z0"]) + 0.6)), "the house with the tools stands outside")
	# every plant can be reached: those that can be struck from where one can walk are cut, until none is left
	var got := {}
	var cells: PackedInt32Array = r.field.cells_of(k)
	for turn in 20:
		var on := reach(r)
		for c: Vector2i in on:
			if not box.has_point(Vector2(c) * 0.2):
				ok(false, "a way leads out at %s" % (Vector2(c) * 0.2))
				part("holds")
				return
		var some := false
		for id in cells:
			if r.field.standing(id):
				for c: Vector2i in on:
					if (Vector2(c) * 0.2).distance_to(r.field.centre(id)) < 1.2:
						got[id] = true
						some = true
						break
		for id: int in got:
			r.field.hp[id] = 0
		if not some:
			break
	ok(got.size() == 100, "every one of the 100 can be reached on foot and struck (%d)" % got.size())
	var on := reach(r)
	for id in ["machine", "stall"]:
		ok(on.keys().any(func(c: Vector2i) -> bool: return (Vector2(c) * 0.2).distance_to(Vector2(float(r.data[id]["x"]), float(r.data[id]["z"]))) < r.zone_of(id) - 0.2), "the %s can be used" % id)
	ok(on.keys().any(func(c: Vector2i) -> bool: return (Vector2(c) * 0.2).distance_to(r.pen["gate"]["at"]) < 1.2), "and the gate can be stood before")
	var round_it: Array = r.pen["pieces"]
	ok(round_it[0]["gate"] and round_it.filter(func(p: Dictionary) -> bool: return p["gate"]).size() == 1, "one gate among %d pieces" % round_it.size())
	ok(round_it.all(func(p: Dictionary) -> bool: return is_equal_approx((p["way"] as Vector2).cross(p["out"]), 1.0) and not box.has_point((p["from"] as Vector2) + (p["way"] as Vector2) * float(p["long"]) * 0.5 + (p["out"] as Vector2) * 0.3)), "every piece looks outwards")
	part("holds")

func all_cut(r: RefCounted) -> int:
	var sum := 0
	for n: int in r.field.cut:
		sum += n
	return sum

func shut() -> void:
	var r := farm()
	# walk and jump against every piece, from inside, along it and across: nobody is ever out
	var out := false
	var high := 0.0
	for piece: Dictionary in r.pen["pieces"]:
		for lean: float in [-1.0, 0.0, 1.0]:
			var mid: Vector2 = (piece["from"] as Vector2) + (piece["way"] as Vector2) * float(piece["long"]) * 0.5 - (piece["out"] as Vector2) * 0.6
			r.pos = Vector3(mid.x, 0.0, mid.y)
			r.going = Vector2.ZERO
			var to: Vector2 = ((piece["out"] as Vector2) + (piece["way"] as Vector2) * lean).normalized()
			r.yaw = atan2(-to.x, -to.y)
			for i in 90:
				r.step(want({"move": Vector2(0, 1), "jump": true}))
				high = maxf(high, r.pos.y)
				out = out or not r.in_pen(r.place())
	ok(not out and high > 0.8, "nobody walks or jumps out, at any piece of the fence and into no corner (a jump was %.2f m)" % high)
	# thrown at it as fast as nobody walks
	var past := false
	for i in 32:
		r.pos = Vector3(0.0, 0.0, 1.4)
		r.going = Vector2.from_angle(TAU * i / 32.0) * 60.0
		for n in 20:
			r._walk(Vector2.ZERO)
			past = past or not r.in_pen(r.place())
	ok(not past, "nor is anybody thrown through it")
	# with every tool in the hand, by QA access: nothing outside is struck, over the fence or through it
	r = farm()
	r.qa = true
	var all := all_cut(r)
	var first: int = r.pen_field()
	for id: int in r.field.cells_of(first):
		r.field.hp[id] = 0
	r.field.cut[first] = 100
	r.pen_at = r.PEN_STANDS
	for tool: String in ["hand", "rake", "vacuum", "gun", "rocket"]:
		r.hold(tool)
		r.corn = 50
		for i in 24:
			r.pos = Vector3(-2.4 + 0.2 * i, 0.0, -8.6)
			r.yaw = 0.35 * sin(i * 1.3)
			r.pitch = -0.3 + 0.03 * i
			for n in 30:
				r.step(want({"jump": true, "harvest": n % 2 == 0, "look": Vector2.ZERO}) if not r.pen_faced() else want({"jump": true}))
				r.pos.z = -8.6
	var now := all_cut(r)
	ok(now - 100 == all, "with every tool of QA access nothing outside is cut (%d)" % (now - 100 - all))
	ok(r.penned(), "and the fence stands")
	var beyond: int = r.field.cells_of(r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f01"))[0]
	ok(not r.open_land(beyond) and not r.strikeable(beyond), "the great field behind it is not for striking yet")
	part("shut")

func key() -> void:
	var r := farm()
	before_gate(r)
	var had: int = r.news_count
	r.step(want({"harvest": true}))
	ok("pen_locked" in told(r, had) and r.penned(), "without the key a press before the gate says no")
	had = r.news_count
	steps(r, 30, {"harvest": true})
	ok(not "pen_locked" in told(r, had), "and once, however long the button is held")
	cut_first(r, 1)
	ok(not r.pen_key(), "with one plant left there is no key")
	r = farm()
	cut_first(r)
	ok(r.pen_key() and r.penned(), "when the last plant falls the key is there, and the gate is still shut")
	ok(told(r).count("pen_key") == 1 and told(r).count("cleared") == 1, "it is told once")
	ok(not "key" in told(r), "the first key of the regions is not shown yet: its gate cannot be got to")
	ok(r.keys_held() == 1 and r.keys_made() == 1 and r.ledger["done"] == ["f00"] and r.ledger["opened"] == [], "but it is there, as it always was: the two know nothing of each other")
	steps(r, 600)
	ok(r.penned(), "nothing opens by itself")
	before_gate(r)
	steps(r, 120)
	ok(r.penned(), "not even for who stands before it with the key")
	r.yaw = PI
	r.step(want({"harvest": true}))
	r.step(want())
	ok(r.penned(), "nor for who looks the other way")
	r.yaw = 0.0
	# the button was already down when the player came there: nothing is turned
	r.pos = Vector3(3.6, 0.0, -8.6)
	steps(r, 5, {"harvest": true})
	before_gate(r)
	r.holding = true
	steps(r, 20, {"harvest": true})
	ok(r.penned(), "and a button that was down before turns nothing")
	r.step(want())
	had = r.news_count
	r.step(want({"harvest": true}))
	ok(not r.penned() and not r.pen_key() and "pen_turned" in told(r, had), "a press turns it, and the key is gone")
	ok(r.keys_held() == 1 and r.ledger["opened"] == [], "no key of the regions was spent")
	# (#272) the press that turned it is not a throw too, however long it is held; the next one is
	for tool: String in ["rocket", "hand"]:
		var q := farm()
		cut_first(q)
		q.tools = {"rocket": true}
		q.held = tool
		before_gate(q)
		q.step(want())
		var before: int = q.struck_at
		q.step(want({"harvest": true}))
		steps(q, 200, {"harvest": true})
		ok(not q.penned() and q.struck_at == before and q.flying.is_empty(), "with the %s in the hand the press that turns the key does nothing else (last strike %d)" % [tool, q.struck_at])
		if tool == "rocket":
			q.step(want())
			q.step(want({"harvest": true}))
			ok(q.struck_at == q.tick, "let go and pressed again, it fires")
	part("key")

func falls() -> void:
	var r := farm()
	cut_first(r)
	before_gate(r)
	r.step(want())
	r.step(want({"harvest": true}))
	var turned: int = r.tick
	var pieces: Array = r.pen["pieces"]
	ok(r.shut_in() and pieces.all(r._pen_stops), "in the tick the key is turned everything still stands")
	var had: int = r.news_count
	var open_at := {}
	var fell_at := {}
	var stood := 0.0
	while r.tick < r.pen_down():
		r.step(want({"move": Vector2(0, 1)}))
		for i in pieces.size():
			if not open_at.has(i) and not r._pen_stops(pieces[i]):
				open_at[i] = r.tick - turned
		if r.tick - turned < int(r.pen["turn"]):
			stood = minf(stood, r.pos.z)
	for n: Dictionary in r.news:
		if int(n["seq"]) > had and n["kind"] == "pen_fell":
			fell_at[int(n["piece"])] = int(n["tick"]) - turned
	ok(open_at[0] == 48 + 16 and fell_at[0] == 48 + 28, "the gate falls first: passed %d ticks after the press, on the ground after %d" % [open_at[0], fell_at[0]])
	ok(fell_at.size() == pieces.size() and open_at.size() == pieces.size(), "all %d pieces fall, each once" % pieces.size())
	ok(range(pieces.size()).all(func(i: int) -> bool: return fell_at[i] - open_at[i] == 12 and open_at[i] == open_at[0] + 6 * int(pieces[i]["order"])), "one after the other both ways round, and each lets the body through while it falls and not before")
	ok(r.pen_down() - turned < 200, "it is over in %.1f s" % ((r.pen_down() - turned) / 60.0))
	ok(told(r, had).count("pen_down") == 1 and told(r, had).count("key") == 1, "at the end the enclosure is gone, and now the regions' first key is shown")
	ok(not r.shut_in() and not r.in_pen(r.place()), "who walked on is outside (z %.1f)" % r.pos.z)
	var on := reach(r, 40.0)
	ok(on.has(Vector2i(0, roundi(8.0 / 0.2))) and on.has(Vector2i(roundi(-20.0 / 0.2), 0)), "the house and the fields can be walked to")
	# somebody stands in the line of every piece in the tick it lets the body through: nobody is held or thrown
	var worst := 0.0
	for i in pieces.size():
		var q := farm()
		cut_first(q)
		q.open_pen()
		var p: Dictionary = pieces[i]
		var mid: Vector2 = (p["from"] as Vector2) + (p["way"] as Vector2) * float(p["long"]) * 0.5
		q.pos = Vector3(mid.x - p["out"].x * 0.45, 0, mid.y - p["out"].y * 0.45)
		q.yaw = atan2(-p["out"].x, -p["out"].y)
		while q._pen_stops(p):
			q.step(want({"move": Vector2(0, 1)}))
		var was: Vector2 = q.place()
		q.step(want({"move": Vector2(0, 1)}))
		worst = maxf(worst, q.place().distance_to(was))
		steps(q, 40, {"move": Vector2(0, 1)})
		if q.in_pen(q.place()) and not q.field.standing(q.field.at(q.place() + p["out"] * 0.4)):      # (behind one piece the great field begins: there it is the corn that stops, and it can be cut now)
			worst = INF
			print("  held at piece %d, %s" % [i, q.place()])
	ok(worst < 0.09, "who leans on a piece walks out where it stood when it falls, at a walk (%.3f m in a tick)" % worst)
	part("falls")

func twice() -> void:
	var r := farm()
	cut_first(r)
	ok(r.open_pen() and not r.open_pen(), "the key is turned once")
	var at: int = r.pen_at
	before_gate(r)
	for i in 400:
		r.step(want({"harvest": i % 2 == 0}))
	ok(r.pen_at == at and told(r).count("pen_turned") == 1 and told(r).count("pen_down") == 1 and told(r).count("pen_key") == 1, "and pressing on where the gate was does nothing more")
	ok(r.keys_made() == 1 and r.open_gate("g1") and r.keys_held() == 0 and not r.penned(), "the regions' key opens the regions' gate, as before")
	var q := farm()
	ok(not q.open_pen() and not q.open_gate("g1"), "neither key is there before the field is done")
	part("twice")

func again(r: RefCounted) -> RefCounted:
	var path := "user://test_pen.json"
	Save.write(r.to_save(), path)
	var out := farm(7)
	out.from_save(Save.read(path))
	Save.clear(path)
	return out

func saves() -> void:
	var r := farm()
	steps(r, 20, {"move": Vector2(1, 0)})
	var a := again(r)
	ok(a.penned() and not a.pen_key() and a.pos == r.pos and not a.before_pen, "a new farm that is read again stands as it stood")
	# who leans on the boards is in them by a rounding: they are not taken for one who was put into a fence
	var moved := []
	for i in 16:
		r = farm()
		steps(r, 400, {"move": Vector2.from_angle(TAU * i / 16.0)})
		a = again(r)
		if a.pos != r.pos:
			moved.append("%s: %.2f m" % [r.place(), a.place().distance_to(r.place())])
	ok(moved.is_empty(), "nor is one who walked against the boards, whichever way, somewhere else after it (%s)" % ", ".join(moved))
	r = farm()
	cut_first(r, 40)
	a = again(r)
	ok(a.penned() and a.field.cut[a.pen_field()] == r.field.cut[r.pen_field()] and not a.pen_key(), "with %d plants cut too" % a.field.cut[a.pen_field()])
	r = farm()
	cut_first(r)
	a = again(r)
	ok(a.pen_key() and a.penned() and a.keys_held() == 1 and not "pen_key" in told(a) , "with the key in the pocket: it is there, and is not given again")
	a = again(again(a))
	ok(a.pen_key() and a.keys_made() == 1 and a.points() == 1, "however often it is read")
	before_gate(a)
	a.step(want())
	a.step(want({"harvest": true}))
	steps(a, 70)
	var b := again(a)
	ok(b.shut_in() and not b.penned() and b.pen_at == a.pen_at and b.pen["pieces"].filter(b._pen_stops).size() == a.pen["pieces"].filter(a._pen_stops).size(), "left in the middle of the fall it goes on with it (%d pieces stand)" % b.pen["pieces"].filter(b._pen_stops).size())
	steps(b, 200)
	ok(not b.shut_in() and told(b).count("pen_down") == 1, "to its end")
	b = again(b)
	ok(not b.shut_in() and not b.penned() and not b.pen_key(), "and it never comes back")
	b.pos = Vector3(-20, 0, 0)
	b = again(b)
	ok(b.pos == Vector3(-20, 0, 0), "who stands outside is left there")
	# what no game writes
	var s: Dictionary = farm().to_save()
	s["pos"] = Vector3(-20, 0, 0)
	a = farm()
	a.from_save(s)
	ok(a.penned() and a.in_pen(a.place()), "a save that has the player outside a fence that stands puts them inside")
	s = farm().to_save()
	s["pen_at"] = 900000
	a = farm()
	a.from_save(s)
	ok(not a.shut_in(), "one that was turned in a time to come has none")
	s = farm().to_save()
	var out: RefCounted = farm()
	var beyond: int = out.field.cells_of(out.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f03"))[0]
	out.field.hp[beyond] = 0
	out.field.cut[out.field.cluster_of[beyond] - 1] = 1
	s = out.to_save()
	a = farm()
	a.from_save(s)
	ok(not a.shut_in(), "nor one in which a plant outside is cut: who has been out is never shut in")
	ok(Save.SCHEMA == 8 and Save.READS == [2, 3, 4, 5, 6, 7, 8], "the saves are of schema 8, and all before it are read")
	part("saves")

func old() -> void:
	# a farm of 0.1.11: it has no word of the enclosure
	var plain := func(change: Callable) -> RefCounted:
		var r := farm(3)
		r.pen_at = r.PEN_GONE
		change.call(r)
		var s: Dictionary = r.to_save()
		s.erase("pen_at")
		var out := farm(5)
		out.from_save(s)
		return out
	var a: RefCounted = plain.call(func(_r: RefCounted) -> void: pass)
	ok(a.penned() and a.before_pen, "an old farm in which nothing was done yet is a new one")
	a = plain.call(func(r: RefCounted) -> void:
		stand_before(r, front(r))
		steps(r, 400, {"harvest": true}))
	ok(not a.shut_in() and a.before_pen and a.harvested >= 1, "one plant was cut: it stands open")
	a = plain.call(func(r: RefCounted) -> void:
		cut_first(r)
		r.corn = 37
		r.popcorn = 2
		r.cents = 4500
		r.owned = {"hand": 1}
		r.tools = {"rake": true}
		r.held = "rake"
		r.guide = 6
		r.pos = Vector3(-30, 0, -6))
	ok(not a.shut_in() and not a.pen_key() and a.guide_now() == "" and a.guide == a.asks.size(), "the first field was done: open, no key of the enclosure, and nothing is asked for")
	ok(a.corn == 37 and a.popcorn == 2 and a.cents == 4500 and a.level("hand") == 1 and a.tools == {"rake": true} and a.held == "rake" and a.keys_held() == 1, "with everything that was in it (%s)" % [[a.corn, a.popcorn, a.cents, a.owned, a.tools, a.held, a.keys_held()]])
	ok(a.pos == Vector3(-30, 0, -6) and not "pen_key" in told(a) and not "key" in told(a), "where the player stood, and nothing is given again")
	steps(a, 60)
	ok(not "guided" in told(a) and not "pen_down" in told(a), "and nothing is said about it")
	a = plain.call(func(r: RefCounted) -> void:
		cut_first(r)
		r.open_gate("g1")
		r.pos = Vector3(-60, 0, -40))
	ok(not a.shut_in() and a.gate_open("g1") and a.keys_held() == 0 and a.region() == "hills", "a farm with a region open stays so, and the player in it")
	a = plain.call(func(r: RefCounted) -> void:
		r.harvested = 3
		r.pos = Vector3(-4, 0, 4.9))
	ok(a.pos == Vector3(0.4, 0, 2.0), "who stood where the house's wall is now stands before the door")
	part("old")

func guide() -> void:
	var r := farm()
	ok(r.asks == ["hit", "one", "ten", "pop", "sell", "hand", "field", "gate"], "the first run asks for the whole field and its gate after the hand")
	r.guide = 6
	r.owned = {"hand": 1}
	ok(r.guide_now() == "field" and not r.guide_done("field"), "the field, as long as it stands")
	ok(not r.tempts(), "the house with the free tools is not pointed at from inside")
	cut_first(r)
	r.step(want())
	ok(r.guide_now() == "gate", "then the gate")
	r.open_pen()
	r.step(want())
	ok(r.guide_now() == "" and r.guide == 8 and r.tempts(), "then nothing more, and the house is next")
	part("guide")

func rings() -> void:
	var r := fresh()
	ok(r.pen.is_empty() and not r.penned() and not r.shut_in() and not r.pen_key() and r.asks == Array(Rules.GUIDE) and r.open_land(front(r)), "in the world of two rings there is none")
	part("rings")
