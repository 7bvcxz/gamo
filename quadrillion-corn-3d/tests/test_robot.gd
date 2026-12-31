extends "res://tests/kit.gd"
## Step 42 (#275): the harvest robot. FIXTURES: a farm whose enclosure was opened long ago, money, fields that are known and corn that is cut are given
## here; a farm that comes to its robot from nothing is tests/play/robot_session.gd.
const Robot := preload("res://src/robot.gd")
const Ways := preload("res://tools/build_robot_ways.gd")
const SOUTH := PI

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	the_ways()
	bought()
	a_round()
	by_itself()
	where_it_may()
	two_at_once()
	the_last_plant()
	the_last_ten()
	the_machine_is_full()
	told_to_wait()
	in_its_way()
	what_it_cannot_reach()
	round_things()
	upgrades()
	kept()
	broken_saves()
	every_field()
	done("robot", ["the_ways", "bought", "a_round", "by_itself", "where_it_may", "two_at_once", "the_last_plant", "the_last_ten", "the_machine_is_full", "told_to_wait", "in_its_way", "what_it_cannot_reach", "round_things", "upgrades", "kept", "broken_saves", "every_field"])

func farm(known: Array, gates := 0) -> RefCounted:
	var r: RefCounted = let_out(fresh(1, regions_world))
	clear(r, "f00")
	r.found = ["f00"] + known
	r.ledger = {"done": ["f00"], "opened": ["g1", "g2", "g3"].slice(0, gates), "crossed": ["g1", "g2", "g3"].slice(0, gates)}
	r._fence_up()
	r.pos = Vector3(0.4, 0.0, 2.0)
	return r

func k_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

func clear(r: RefCounted, id: String, but := 0) -> void:
	var k := k_of(r, id)
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in cells.size():
		if r.field.hp[cells[i]] > 0 and i >= but:
			r.field.hp[cells[i]] = 0
			r.field.cut[k] += 1

func with_robot(known: Array, gates := 0) -> RefCounted:
	var r := farm(known, gates)
	r.robot = true
	r.bot = Robot.new()
	r.bot.begin(r)
	return r

## Corn is made by nobody and lost by nobody: every plant that fell since `from` is in the bag, the crate, the machine, or was popped.
func corn_of(r: RefCounted) -> int:
	return r.corn + r.falling.size() + r.field.lying + (r.bot.cargo if r.bot != null else 0) + r.hopper + r.popping * r.value("machine.corn") + r.made * r.value("machine.corn") / r.value("machine.popcorn")

## What must hold in every tick: it went no farther than its wheels go, it stands in no corn and in nothing solid, and in no region that is locked.
class Watch:
	var was := Vector2.ZERO
	var wrong: Array = []
	var farthest := 0.0
	func look(r: RefCounted) -> void:
		var b: RefCounted = r.bot
		var step: float = b.at.distance_to(was)
		farthest = maxf(farthest, step)
		if step > r.value("robot.speed_cm") / 100.0 / 60.0 + 0.0001:
			wrong.append("%d: %.2f m in a tick" % [r.tick, step])
		was = b.at
		var c: int = r.field.at(b.at)
		if r.field.hp[c] > 0:
			wrong.append("%d: in standing corn at %s" % [r.tick, b.at])
		if not r.plan.walkable(c) or not r.unlocked(r.plan.region_at(c)):
			wrong.append("%d: where nobody may be, at %s" % [r.tick, b.at])
		var shed := Rect2(r.shed_at() - Vector2(0.85, 0.9), Vector2(1.7, 1.8))
		for s: Rect2 in r.solids:
			if s.grow(0.28).has_point(b.at) and not s.is_equal_approx(shed):
				wrong.append("%d: in something solid at %s" % [r.tick, b.at])

func watch(r: RefCounted) -> Watch:
	var w := Watch.new()
	w.was = r.bot.at
	return w

func the_ways() -> void:
	var r := farm([])
	var made: Dictionary = Ways.bake(Ways.rules_of())
	ok(Ways.text(made) == FileAccess.get_file_as_string("res://data/robot_ways.json"), "the robot's ways were made from the world there is now (else: tools/build_robot_ways.gd)")
	var b := Robot.new()
	ok(r.data["robot_ways"]["to"].size() == r.field.clusters.size() + 1, "there is a way to each of the %d fields, and to the shed" % r.field.clusters.size())
	var shut := 0
	var looked := 0
	var steps_up := 0
	var wide := float(r.data["robot"]["half_m"]) - 0.02
	var shed := Rect2(r.shed_at() - Vector2(0.85, 0.9), Vector2(1.7, 1.8))
	for id: String in r.data["robot_ways"]["to"]:
		var last := -1
		for i in ceili(b.length(r, id) / 0.1) + 1:
			var p: Vector2 = b.place(r, id, i * 0.1)
			var c: int = r.field.at(p)
			looked += 1
			var bad: bool = r.field.cluster_of[c] > 0 or not r.plan.walkable(c)
			for s: Rect2 in r.solids:
				bad = bad or (s.grow(wide).has_point(p) and not s.is_equal_approx(shed))
			for f: Dictionary in r.fences:
				bad = bad or (not f["opening"] and (f["rect"] as Rect2).grow(wide).has_point(p))
			shut += int(bad)
			if last >= 0 and r.plan.region_at(last) != r.plan.region_at(c):
				shut += int(r.plan.gate_of(r.plan.region_at(last), r.plan.region_at(c)) < 0)
			steps_up += int(r.plan.slope(p) > 0.62)
			last = c
	ok(shut == 0 and steps_up == 0, "looked at every 10 cm of them, %d places: as wide as it is there is no corn, no wall, no tree, no water, no fence, and nothing too steep" % looked)
	var near := true
	for k in r.field.clusters.size():
		var end: Vector2 = b.way(r, r.field.clusters[k]["id"])["at"].back()
		near = near and [Vector2(0.8, 0), Vector2(-0.8, 0), Vector2(0, 0.8), Vector2(0, -0.8)].any(func(d: Vector2) -> bool: return r.field.cluster_of[r.field.at(end + d)] == k + 1)
	ok(near, "each ends beside a plant of its field")
	ok(r.at_building("machine") == false and Vector2(r.data["machine"]["x"], r.data["machine"]["z"]).distance_to(b.place(r, "f01", 0.0)) <= float(r.data["machine"]["zone_m"]), "and they begin where the machine can be filled from")
	part("the_ways")

func bought() -> void:
	var r: RefCounted = fresh(1, regions_world)
	r.cents = 1000000
	r.pos = Vector3(-8.4, 0.0, 4.8)
	r.yaw = SOUTH
	ok(r.penned() and not r.robot_offered(), "while the enclosure stands nobody is offered a robot")
	r = farm(["f01"])
	var shed: Vector2 = r.shed_at()
	r.pos = Vector3(shed.x, 0.0, shed.y - 2.0)
	r.yaw = SOUTH
	var cost := int(r.data["robot"]["cents"])
	r.cents = cost - 1
	ok(r.robot_offered() and not r.tabs().any(func(t: Dictionary) -> bool: return t["id"] == "robot"), "before its shed it is offered; the upgrades say nothing of a robot yet")
	r.step(want({"harvest": true}))
	ok(not r.robot and r.cents == cost - 1 and told(r).has("refused"), "a cent short: it is not sold")
	r.step(want())
	r.cents = cost + 5
	ok(r.free_tools(), "the demo gives the tools away")
	r.step(want({"harvest": true}))
	ok(r.robot and r.cents == 5 and r.bot != null and r.bot.at.distance_to(shed) < 0.05, "but not the robot: $%d, once, and it is in its shed" % (cost / 100))
	ok(r.tabs().any(func(t: Dictionary) -> bool: return t["id"] == "robot") and r.shown("crate") and not r.shown("wheels"), "now its page of the upgrades is there")
	r.step(want())
	r.cents = cost * 3
	r.step(want({"harvest": true}))
	ok(r.cents == cost * 3 and not r.robot_offered(), "there is one, and no second is sold")
	r = farm([])
	r.pos = Vector3(shed.x, 0.0, shed.y - 2.0)
	r.yaw = 0.0
	ok(not r.robot_offered(), "with the back to the shed a press is no purchase")
	part("bought")

func a_round() -> void:
	var r := with_robot(["f01"])
	var b: RefCounted = r.bot
	var w := watch(r)
	var plants: int = 0
	var lost := 0
	var over := 0
	var doing: Array = []
	var before: int = r.field.cut[k_of(r, "f01")]
	var base: int = r.harvested
	for i in 9000:
		r.step(want())
		w.look(r)
		lost += int(corn_of(r) != r.harvested - base)
		over += int(b.cargo > r.value("robot.carry") or b.cargo < 0)
		if doing.is_empty() or doing.back() != b.doing(r):
			doing.append(b.doing(r))
	plants = r.field.cut[k_of(r, "f01")] - before
	ok(w.wrong.is_empty(), "150 seconds alone: it drives and is never anywhere else, not in corn, not in a wall (%s)" % [w.wrong.slice(0, 3)])
	ok(doing.slice(0, 5) == ["goes", "cuts", "carries", "goes", "cuts"], "it goes, cuts, carries and goes again: %s" % [doing.slice(0, 7)])
	ok(b.trips >= 3 and plants == b.cut and plants > 60 and b.brought == b.trips * r.value("robot.carry"), "%d plants, %d trips of %d corn" % [plants, b.trips, r.value("robot.carry")])
	ok(lost == 0 and over == 0, "in every tick each corn is in one place: the crate, the machine or a popcorn; and the crate never holds more than it can")
	ok(r.corn == 0 and r.popcorn == 0 and r.cents == 0 and r.tray == r.made and r.made == b.brought / 10, "the player's bag has none of it, and the popcorn waits in the machine for the player to take and sell")
	part("a_round")

func by_itself() -> void:
	var r := with_robot(["f01", "f03"])
	clear(r, "f01", 25)
	var b: RefCounted = r.bot
	var at_work: Array = []
	for i in 9000:
		r.step(want())
		if at_work.is_empty() or at_work.back() != b.work:
			at_work.append(b.work)
	ok(at_work == ["f01", "f03"], "it takes the nearest field that is known, and the next one when that is done: %s" % [at_work])
	r = with_robot(["f01"])
	clear(r, "f01", 25)
	b = r.bot
	steps(r, 9000)
	ok(b.state == "shed" and b.doing(r) == "idle" and b.cut == 25 and b.brought == 25 and b.cargo == 0 and r.hopper == 5, "nothing more to do: it brings all it has, also the five that make no batch, and goes home (%s, cut %d, brought %d)" % [b.doing(r), b.cut, b.brought])
	r.found.append("f03")
	steps(r, 60)
	ok(b.work == "f03" and b.doing(r) == "goes", "the player finds another field: within a second it is on its way")
	r = with_robot([])
	steps(r, 600)
	ok(r.bot.state == "shed" and r.bot.driven == 0.0, "with no field that is known it waits in its shed")
	part("by_itself")

func where_it_may() -> void:
	var r := with_robot(["f01", "f04", "f03"])
	var b: RefCounted = r.bot
	ok(not b.can_work(r, k_of(r, "f04")) and b.can_work(r, k_of(r, "f01")) and not b.can_work(r, k_of(r, "f02")) and not b.can_work(r, k_of(r, "f00")), "not behind a locked gate, not in a field that nobody has found out, not where nothing stands")
	var stand := func(id: String) -> void:
		var at: Vector2 = b.way(r, id)["at"].back()
		r.pos = Vector3(at.x, r.ground(at), at.y)
		r.going = Vector2.ZERO
		for way: float in [0.0, PI * 0.5, PI, PI * 1.5]:      # looking at its corn
			r.yaw = way
			if r.here() == k_of(r, id):
				break
	stand.call("f03")
	steps(r, 2)
	ok(r.robot_wanted() == k_of(r, "f03"), "standing at a field's edge the player can call it there")
	r.step(want({"call": true}))
	ok(b.work == "f03" and told(r).has("called") and r.robot_wanted() < 0, "called, it takes that field, and there is nothing more to call it for")
	steps(r, 1500)
	ok(b.state == "field" and b.route == "f03", "and there it is")
	r.found.append("f02")
	stand.call("f01")
	steps(r, 2)
	var had: int = b.cargo
	r.step(want({"call": true}))
	var w := watch(r)
	var got := false
	for i in 2400:
		r.step(want())
		w.look(r)
		got = got or (b.state == "field" and b.route == "f01")
	ok(got and w.wrong.is_empty() and b.cargo + b.brought >= had, "called away in the middle of its work, it leaves the field and drives to the other with what it has (%s)" % [w.wrong.slice(0, 2)])
	r = with_robot(["f01", "f03", "f02"])
	b = r.bot
	b.send(r, "f02")
	steps(r, 900)
	var on: float = b.along
	b.send(r, "f03")
	w = watch(r)
	var most := 0.0
	got = false
	for i in 1400:
		r.step(want())
		w.look(r)
		most = maxf(most, b.along)
		got = got or (b.state == "field" and b.route == "f03")
	ok(got and w.wrong.is_empty() and most < maxf(on, b.length(r, "f03")) + 0.1, "sent elsewhere on the road, it turns round to where the two ways part (%s of %s, %.1f m, %s)" % [b.state, b.route, most, w.wrong.slice(0, 2)])
	r = with_robot(["f04"], 1)
	b = r.bot
	w = watch(r)
	for i in 4500:
		r.step(want())
		w.look(r)
	ok(b.cut > 0 and b.route == "f04" and w.wrong.is_empty() and r.ledger["opened"] == ["g1"], "through a gate that the player has opened it goes, over the hill and back (%s)" % [w.wrong.slice(0, 2)])
	part("where_it_may")

func two_at_once() -> void:
	var r := with_robot(["f01"])
	var b: RefCounted = r.bot
	steps(r, 700)
	var base: int = corn_of(r) - r.harvested
	var same := 0
	var wrong := 0
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 2400:
		if b.aim >= 0 and b.state == "field" and dice.randf() < 0.05:      # the player strikes the very plant that the robot is about to
			var fell: int = r.harvested
			r._blow(b.aim, {"plant": b.aim, "by": "rocket", "first": b.aim, "yaw": 0.0, "from": [0.0, 0.0]})
			same += r.harvested - fell
		r.step(want())
		wrong += int(corn_of(r) - r.harvested != base)
	var sum := 0
	for k in r.field.clusters.size():
		sum += r.field.cut[k] if r.field.clusters[k]["id"] != "f00" else 0
	ok(same > 20 and wrong == 0 and sum == r.harvested and r.corn + r.falling.size() + r.field.lying == same and b.cut == r.harvested - same, "%d times the player was quicker at the plant it was going for: each plant is counted once, for whoever felled it, and the robot takes another" % same)
	part("two_at_once")

func the_last_plant() -> void:
	var r := with_robot(["f03"])
	clear(r, "f03", 3)
	var b: RefCounted = r.bot
	var had: int = r.points()
	var walk: int = r.bonus(r.buff(k_of(r, "f03"))["stat"])
	steps(r, 2400)
	var news: Array = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] in ["cleared", "point"])
	ok(b.cut == 3 and r.cleared(k_of(r, "f03")) and r.ledger["done"].count("f03") == 1 and r.points() == had + r.plan.key_points("f03"), "the last plant of a field falls to the robot: the field is done and counts for a key, once")
	ok(news.filter(func(n: Dictionary) -> bool: return n["kind"] == "cleared").size() == 1 and r.bonus(r.buff(k_of(r, "f03"))["stat"]) == walk + int(r.buff(k_of(r, "f03"))["bp"]), "and gives for good what it gives, once")
	part("the_last_plant")

## What is left at the very end: seven in its crate and three in the bag are one popcorn, and not ten corn that nobody can ever pop.
func the_last_ten() -> void:
	var r := with_robot(["f03"])
	var b: RefCounted = r.bot
	clear(r, "f03", 7)
	r.corn = 3
	r.hopper = 0
	steps(r, 3600)
	ok(b.cut == 7 and b.cargo == 0 and b.brought == 7 and r.hopper == 7 and b.state == "shed" and b.doing(r) == "idle", "nothing is left to cut: it brings the seven it has, and goes home (%d in the machine)" % r.hopper)
	ok(r.popping_until == 0 and r.made == 0, "seven are no batch: the machine waits")
	r.pos = Vector3(r.data["machine"]["x"], 0.0, r.data["machine"]["z"] + r.data["machine"]["half_z"] + 0.6)
	r.corn = 2
	steps(r, 2)
	ok(r.corn == 2 and r.hopper == 7, "two more do not make one either: they stay in the bag")
	r.corn = 16
	steps(r, 1)
	ok(r.corn == 3 and r.hopper == 10 and r.popping == 1, "of sixteen it takes three and ten: twenty, and three stay")
	steps(r, 2 * r.value("machine.ticks") + 2)
	ok(r.made == 2 and r.popcorn == 2 and r.hopper == 0 and r.corn == 3, "two popcorn of them")
	r.hopper = 7
	r.corn = 3
	steps(r, 1)
	ok(r.corn == 0 and r.hopper == 0 and r.popping == 1, "and the last three make the last seven whole")
	part("the_last_ten")

func the_machine_is_full() -> void:
	var r := with_robot(["f01"])
	var b: RefCounted = r.bot
	r.hopper = 5000
	steps(r, 3000)
	ok(b.waits and b.doing(r) == "waits" and b.cargo == r.value("robot.carry") and b.brought == 0 and b.along == 0.0, "so much waits in the machine that it could not start on more: it stands before it with its crate full")
	var at: Vector2 = b.at
	steps(r, 300)
	ok(b.at == at and b.cargo == r.value("robot.carry"), "and goes on standing there")
	r.hopper = 0
	steps(r, 90)
	ok(not b.waits and b.brought == r.value("robot.carry") and b.doing(r) == "goes", "there is room again: it pours, and goes")
	part("the_machine_is_full")

func told_to_wait() -> void:
	var r := with_robot(["f01"])
	var b: RefCounted = r.bot
	steps(r, 1000)
	r.step(want({"rest": true}))
	var as_is: Dictionary = b.to_save(r)
	steps(r, 500)
	ok(b.rests and b.doing(r) == "rests" and b.to_save(r) == as_is, "told to wait it stands where it is, with all it has")
	r.step(want({"rest": true}))
	steps(r, 600)
	ok(not b.rests and b.cut > as_is["cut"], "told to go on it goes on")
	r.step(want({"rest": true}))
	var at: Vector2 = r.field.centre(r.field.cells_of(k_of(r, "f01"))[900])      # FIXTURE: the player stands in the field, where a plant was cut
	r.field.hit(r.field.at(at), 100)
	r.pos = Vector3(at.x, r.ground(at), at.y)
	steps(r, 1)
	ok(r.robot_wanted() == k_of(r, "f01"), "one that waits can be called to the field it is in as well")
	r.step(want({"call": true}))
	ok(not b.rests, "and is awake then")
	part("told_to_wait")

func in_its_way() -> void:
	var r := with_robot(["f02"])
	var b: RefCounted = r.bot
	steps(r, 900)
	var before: Vector2 = b.at + Vector2(-sin(b.yaw), -cos(b.yaw)) * 0.8
	r.pos = Vector3(before.x, r.ground(before), before.y)
	r.going = Vector2.ZERO
	var at: Vector2 = b.at
	steps(r, 60)
	ok(b.at == at, "the player stands before it: it stops")
	var mine: Vector3 = r.pos
	steps(r, 120)
	ok(b.at.distance_to(at) > 1.0 and r.pos == mine, "after a moment it goes on, and pushes nobody: it is small enough to step over")
	part("in_its_way")

func what_it_cannot_reach() -> void:
	var r := with_robot(["f01", "f03"])
	var k := k_of(r, "f01")
	clear(r, "f01")
	var g: int = r.field.grid
	var mid := -1
	for id: int in r.field.cells_of(k):             # FIXTURE: one plant of f01 is left, in the middle of a ring of rock
		var whole := true
		for z in range(-2, 3):
			for x in range(-2, 3):
				whole = whole and r.field.cluster_of[id + z * g + x] == k + 1
		if whole:
			mid = id
			break
	for z in range(-1, 2):
		for x in range(-1, 2):
			if x == 0 and z == 0:
				r.field.hp[mid] = 100
			else:
				r.plan.ground[mid + z * g + x] = r.plan.ROCK
	r.field.cut[k] -= 1
	var b: RefCounted = r.bot
	var worst := 0
	for i in 3000:
		var t := Time.get_ticks_usec()
		r.step(want())
		worst = maxi(worst, Time.get_ticks_usec() - t)
	ok(b.route == "f03" and b.cut > 5 and r.field.hp[mid] == 100 and int(b.shut.get("f01", 0)) > r.tick, "the last plant of a field stands where it cannot get to: it leaves that field for a minute and works in another (%s, %d cut, left alone %s)" % [b.route, b.cut, b.shut])
	part("what_it_cannot_reach")

## In a field it goes round what is solid, and through where corn fell a moment ago, whoever cut it.
func round_things() -> void:
	var r := with_robot(["f01"])
	var b: RefCounted = r.bot
	var end: Vector2 = b.way(r, "f01")["at"].back()
	var far: Vector2 = r.field.centre(r.field.cells_of(k_of(r, "f01"))[r.field.cells_of(k_of(r, "f01")).size() / 2])
	for id: int in r.field.cells_of(k_of(r, "f01")):        # FIXTURE: the field is cut but for what stands in and behind its middle, and a rock lies on the straight way there
		if r.field.centre(id).distance_to(far) > 3.0:
			r.field.hp[id] = 0
			r.field.cut[k_of(r, "f01")] += 1
	var rock := Rect2(end.lerp(far, 0.45) - Vector2(1.6, 1.6), Vector2(3.2, 3.2))
	r._solid(rock, 1.0)
	var w := watch(r)
	var near := INF
	for i in 5400:
		r.step(want())
		w.look(r)
		near = minf(near, b.at.distance_to(rock.get_center()))
	ok(w.wrong.is_empty() and b.cut >= 20 and near < 3.6, "a rock on the straight way through its field: it goes round it (%.1f m from its middle) and works behind it, %d cut %s" % [near, b.cut, w.wrong.slice(0, 2)])
	r = with_robot(["f01"])
	b = r.bot
	for i in 3000:
		r.step(want())
		if b.state == "field" and b.aim >= 0 and b.cargo >= 12:
			break
	var shut := 0
	for id: int in r.field.cells_of(k_of(r, "f01")):
		if r.field.hp[id] > 0 and r.field.centre(id).distance_to(b.at) > 2.0 and id != b.aim:
			r.field.hit(id, 100000)                         # the player's, as the rules do it
			r._fallen(id)
			shut += int(not b._open(b._point(r, id)))
			break
	for id: int in r.field.cells_of(k_of(r, "f01")):
		shut += int(r.field.hp[id] == 0 and not b._open(b._point(r, id)))
	ok(b.cargo >= 12 and shut == 0, "where corn fell it can go from then on, by its own reel or another's hand (%d are shut)" % shut)
	part("round_things")

func upgrades() -> void:
	var r := with_robot(["f01"])
	r.cents = 100000000
	for id: String in ["crate", "crate", "crate", "wheels", "wheels", "wheels", "blades", "blades", "blades"]:
		r.buy(id)
	ok(r.value("robot.carry") == 240 and r.value("robot.speed_cm") == 560 and r.value("robot.ticks") == 8, "its upgrades: a crate for 240, nearly twice as fast, and nearly four times as quick at cutting")
	ok(r.carry() == int(r.data["player"]["carry"]), "the player's own bag is as it was")
	var slow := with_robot(["f01"])
	steps(r, 7200)
	steps(slow, 7200)
	ok(r.bot.cut > 2 * slow.bot.cut, "in two minutes it cuts %d with them and %d without" % [r.bot.cut, slow.bot.cut])
	part("upgrades")

func again(r: RefCounted) -> RefCounted:
	var back: RefCounted = fresh(9, regions_world)
	var text := JSON.stringify(Save.plain(r.to_save()), "", true, true)
	back.from_save(Save.exact(JSON.parse_string(text)))
	return back

## Which of its variables are not the same in two robots: all it has but what follows from the data and the corn (_…), and the metres of this tick.
func differs(a: RefCounted, b: RefCounted) -> Array:
	return a.get_property_list().filter(func(v: Dictionary) -> bool: return v["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(v["name"]).begins_with("_") and v["name"] != "moved" and a.get(v["name"]) != b.get(v["name"])).map(func(v: Dictionary) -> String: return v["name"])

func kept() -> void:
	var r := with_robot(["f01", "f03", "f04"], 1)
	r.cents = 100000
	var seen := {}
	var wrong: Array = []
	for i in 24:
		steps(r, 397)
		if i == 9:
			r.bot.send(r, "f04")
		if i == 17:
			r.bot.send(r, "f03")
		var back := again(r)
		seen[r.bot.state + " " + r.bot.doing(r)] = true
		if back.bot == null or back.bot.to_save(back) != r.bot.to_save(r) or not differs(r.bot, back.bot).is_empty():
			wrong.append("%d: read" % r.tick)
			continue
		var two := again(r)
		steps(back, 500)
		steps(two, 500)
		var one: RefCounted = fresh(9, regions_world)
		one.from_save(r.to_save())
		steps(one, 500)
		if back.to_save() != one.to_save():
			wrong.append("%d: went on otherwise" % r.tick)
		if i == 12:                                       # and the farm that was never saved does the same
			steps(r, 500)
			if r.bot.to_save(r) != back.bot.to_save(back) or r.field.hp != back.field.hp or r.hopper != back.hopper:
				wrong.append("%d: the farm that was not read again is elsewhere" % r.tick)
	ok(wrong.is_empty() and seen.size() >= 4, "saved and read again at 24 moments (%s): it is where it was with what it had, and goes on as if nothing had been (%s)" % [", ".join(seen.keys()), wrong.slice(0, 4)])
	# a wide field that is all but cut: from its way in to the last plants on the far side it goes in one straight line, longer than any limit that was thought of (#277: read
	# again after 60 cells of it, the robot was back at the way in)
	var far := 0.0
	wrong = []
	var wide := with_robot(["f10"], 3)
	clear(wide, "f10")
	var cells: PackedInt32Array = wide.field.cells_of(k_of(wide, "f10"))
	var into: Vector2 = wide.bot.place(wide, "f10", wide.bot.length(wide, "f10"))
	var most := 0
	for i in cells.size():
		if into.distance_to(wide.field.centre(cells[i])) > into.distance_to(wide.field.centre(cells[most])):
			most = i
	wide.field.hp[cells[most]] = 3
	wide.field.cut[k_of(wide, "f10")] -= 1
	wide.bot.send(wide, "f10")
	for i in 400:
		steps(wide, 40)
		if wide.bot.state == "field" and wide.bot.cell >= 0:
			far = maxf(far, wide.bot.at.distance_to(wide.field.centre(wide.bot.cell)) / wide.field.cell)
			var back := again(wide)
			if back.bot.to_save(back) != wide.bot.to_save(wide):
				wrong.append("%d: %s and %s" % [wide.tick, wide.bot.at, back.bot.at])
		if wide.bot.cut > 0:
			break
	ok(wrong.is_empty() and far > 70.0 and wide.bot.cut > 0, "read again anywhere on a straight line of %d cells it is where it was (%s)" % [far, wrong.slice(0, 2)])
	var none: RefCounted = again(farm(["f01"]))
	ok(not none.robot and none.bot == null, "a farm without a robot has none after it was read")
	part("kept")

func broken_saves() -> void:
	var r := with_robot(["f01"])
	steps(r, 1100)
	var good: Dictionary = r.to_save()
	ok(good["bot"]["state"] == "field" and good["bot"]["cargo"] > 0, "(it is in a field, with corn)")
	var wrong: Array = []
	for bad: Dictionary in [{"at": Vector2(NAN, 0)}, {"at": "here"}, {"state": "flying"}, {"cell": -5}, {"cell": 99999999}, {"cell": r.field.cells_of(k_of(r, "f02"))[500]}, {"path": ["a", 3]}, {"path": [99999999]}, {"path": [r.field.cells_of(k_of(r, "f02"))[500]]},
			{"route": "f99"}, {"route": "shed"}, {"along": INF}, {"along": -4.0}, {"along": 100000.0, "state": "road"}, {"at": Vector2(100, 100), "state": "road"}, {"cargo": -7}, {"cargo": 1000000}, {"work": "f99"}, {"work": "f05"}, {"aim": 99999999}, {"ready": 99999999999}, {"ways": "another world"},
			{"shut": {"f01": "x", "f99": 4}}, {"yaw": INF}, {"driven": -INF}, {"yields": -1}, {"cut": -3}]:
		var s: Dictionary = good.duplicate(true)
		s["bot"].merge(bad, true)
		var back: RefCounted = fresh(9, regions_world)
		back.from_save(s)
		if back.bot == null or not back.bot.at.is_finite() or back.bot.cargo < 0 or back.bot.cargo > back.value("robot.carry"):
			wrong.append([bad, "read"])
			continue
		if not bad.has("cargo") and back.bot.cargo != good["bot"]["cargo"]:
			wrong.append([bad, "its corn"])
		var w := watch(back)
		var had: int = back.bot.cut
		for i in 2600:
			back.step(want())
			w.look(back)
		if not w.wrong.is_empty() or back.bot.cut <= had:
			wrong.append([bad, w.wrong.slice(0, 1), back.bot.doing(back)])
	ok(wrong.is_empty(), "27 saves that somebody spoiled: it is where it can be, has the corn it had and works within 45 seconds (%s)" % [wrong.slice(0, 3)])
	for nothing: Variant in [null, 5, "x", {}]:
		var s: Dictionary = good.duplicate(true)
		s["bot"] = nothing
		var back: RefCounted = fresh(9, regions_world)
		back.from_save(s)
		if not back.robot or back.bot == null or back.bot.state != "shed":
			wrong.append(nothing)
	ok(wrong.is_empty(), "a robot of which nothing was written is new, in its shed")
	part("broken_saves")

func every_field() -> void:
	var r: RefCounted = with_robot(["f01", "f02", "f03", "f04", "f05", "f06", "f07", "f08", "f09", "f10", "f11", "f12", "f13"], 3)
	var wrong: Array = []
	var b: RefCounted = r.bot
	r.extra["robot.speed_cm"] = 540                     # (at 8 m a second: this is about the ways)
	for k in r.field.clusters.size():
		var id: String = r.field.clusters[k]["id"]
		if id == "f00":
			continue
		b.begin(r)
		b.send(r, id)
		var w := watch(r)
		var i := 0
		while b.trips == 0 and i < 9000:
			r.step(want())
			w.look(r)
			i += 1
		if b.trips != 1 or not w.wrong.is_empty() or b.cut < 20:
			wrong.append([id, b.trips, b.doing(r), w.wrong.slice(0, 1)])
	ok(wrong.is_empty(), "to each of the thirteen fields and back with a full crate, over hills, bridges and the pass, never anywhere it could not be (%s)" % [wrong.slice(0, 3)])
	part("every_field")
