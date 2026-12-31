extends "res://tests/kit.gd"
## Step 09: a field gives its bonus while one is in it, and for good, once, when its last plant falls. 0.3% is 30 ten-thousandths and none of it is lost.
## FIXTURE: strip() takes corn away without a tool, to come near the end of a field. Only whole() cuts a field from its first plant to its last as a
## player does: with intents, step by step.
const Throw := preload("res://tests/throw.gd")

func _init() -> void:
	table()
	entering()
	pace()
	walking()
	price()
	in_their_order()
	sizes()
	together()
	saved()
	whole()
	done("buffs", ["table", "entering", "pace", "walking", "price", "in their order", "sizes", "together", "saved", "whole"])

func field_of(r: RefCounted, id: String) -> int:
	for k in r.field.clusters.size():
		if r.field.clusters[k]["id"] == id:
			return k
	return -1

func plants(r: RefCounted, k: int) -> Array:
	return range(r.field.hp.size()).filter(func(id: int) -> bool: return r.field.cluster_of[id] == k + 1 and r.field.hp[id] > 0)

## FIXTURE: every plant of a field is gone but those of `keep`.
func strip(r: RefCounted, k: int, keep: Array = []) -> void:
	var hp: PackedByteArray = r.field.hp.duplicate()
	for id: int in plants(r, k):
		if not keep.has(id):
			hp[id] = 0
	r._regrow(hp)
	r._count_up()

## What is for good is told in the order in which the fields were done, also after a save: the page of upgrades has its rows so (#285).
func in_their_order() -> void:
	for turned: bool in [false, true]:
		var r := fresh()
		var two: Array = [0, range(r.field.clusters.size()).filter(func(k: int) -> bool: return r.buff(k)["stat"] not in ["", r.buff(0)["stat"]])[0]]
		if turned:
			two.reverse()
		for k: int in two:
			for id: int in plants(r, k):
				r.field.hit(id, 1000)
				r._fallen(id)
			steps(r, 3)
		var want: Array = two.map(func(k: int) -> String: return r.buff(k)["stat"])
		Save.write(r.to_save(), "user://buffs.json")
		var again := fresh()
		again.from_save(Save.read("user://buffs.json"))
		ok(r.lasting.keys() == want and again.lasting.keys() == want, "field %d and then field %d: %s, and read again %s" % [two[0], two[1], r.lasting.keys(), again.lasting.keys()])
	part("in their order")

## The player before a plant, near enough for a hand, looking at it from the south.
func before(r: RefCounted, id: int) -> void:
	var at: Vector2 = r.field.centre(id)
	r.pos = Vector3(at.x, 0, at.y + 1.1)
	r.going = Vector2.ZERO
	r.yaw = 0.0
	r.pitch = -0.1

func table() -> void:
	var r := fresh()
	var seen: Dictionary = {}
	for b in r.data["buffs"]:
		seen[b["field"]] = int(seen.get(b["field"], 0)) + 1
		if not ["harvest", "price", "walk"].has(b["stat"]) or int(b["bp"]) != 30:
			seen["wrong"] = b
	ok(seen.size() == 14 and r.field.clusters.size() == 14 and range(14).all(func(k: int) -> bool: return seen.get(r.field.clusters[k]["id"]) == 1), "each of the 14 fields, the starter among them, gives one thing, 0.3%% of it: %s" % [seen])
	part("table")

func entering() -> void:
	var r := fresh()
	for row: Array in [["f01", "harvest"], ["f02", "price"], ["f03", "walk"]]:
		var k := field_of(r, row[0])
		var middle := Vector2(r.field.clusters[k]["x"], r.field.clusters[k]["z"])
		r.pos = Vector3(9.0, 0, 0.4)
		steps(r, 1)
		ok(r.zone == -1 and ["harvest", "price", "walk"].all(func(s: String) -> bool: return r.bonus(s) == 0), "in the hub nothing is added")
		var wrong := 0
		for i in 60:
			r.pos = Vector3(middle.x, 0, middle.y) if i % 2 == 0 else Vector3(9.0, 0, 0.4)
			steps(r, 1)
			for s: String in ["harvest", "price", "walk"]:
				wrong += 0 if r.bonus(s) == (30 if i % 2 == 0 and s == row[1] else 0) else 1
		ok(wrong == 0 and r.lasting.is_empty(), "%s: 60 times in and out, 30 of %s within and none without" % row)
	part("entering")

func pace() -> void:
	for bp: int in [0, 30, 60, 150]:
		var r := fresh()
		r.lasting = {"harvest": bp}
		r.zone = -1
		var began: int = 0
		var wrong := 0
		for n in range(1, 2001):
			r._wait(60)
			r.tick = r.ready_at
			var exact := n * 60.0 * 10000.0 / (10000.0 + bp)
			wrong += 0 if absf(r.tick - began - ceilf(exact - 0.00001)) < 0.5 else 1
		ok(wrong == 0, "+%d: 2,000 blows one after another, each at the first tick that is not too early; the last at %d" % [bp, r.tick])
	var r := fresh()
	r.lasting = {"harvest": 30}
	for i in 400:
		r._wait(60)
		r.tick = r.ready_at + 5
	r.tick = r.ready_at
	ok(r.early < r.PARTS and r.tick == 400 * 60 + 399 * 5, "who rests between the blows saves nothing up")
	r = fresh()                                    # and through a real hand, in a real field
	r.data["plant"]["hp"] = 100
	var id: int = plants(r, 0)[1500]
	before(r, id)
	r.field.hp[id] = 255
	r.data["hand"]["damage"] = 0
	var hits: Array = []
	for i in 6001:
		var seen: int = r.news_count
		steps(r, 1, {"harvest": true})
		if told(r, seen).has("hit"):
			hits.append(r.tick)
	ok(hits.size() == 101 and hits[-1] - hits[0] == 5983, "a hand in a harvest field: 100 blows in %d ticks and not 6,000" % (hits[-1] - hits[0]))
	part("pace")

func walking() -> void:
	var far: Dictionary = {}
	for bp: int in [0, 30, 60]:
		var r := fresh()
		r.pos = Vector3(-7.0, 0, 0.4)
		r.yaw = -PI * 0.5
		r.lasting = {"walk": bp}
		steps(r, 180, {"move": Vector2(0, 1)})
		far[bp] = r.pos.x + 7.0
	ok(absf(far[30] / far[0] - 1.003) < 0.0002 and absf(far[60] / far[0] - 1.006) < 0.0003, "three seconds of walking: %.4f m, %.4f, %.4f" % [far[0], far[30], far[60]])
	part("walking")

func price() -> void:
	var r := fresh()
	r.pos = beside(r, "stall")
	for row: Array in [[0, 1000], [30, 1003], [60, 1006]]:
		r.lasting = {"price": row[0]}
		r.cents = 0
		r.popcorn = 1
		r._sell()
		ok(r.cents == row[1], "one popcorn at +%d brings %d hundredths" % row)
	r.data["stall"]["cents"] = 1111                       # 1.1% of a cent and the like: what is less than one is not lost
	for bp: int in [30, 60, 90, 120]:
		var one := fresh()
		one.data["stall"]["cents"] = 1111
		one.pos = r.pos
		one.lasting = {"price": bp}
		for i in 700:
			one.popcorn = 1 + i % 3
			one._sell()
		var all := fresh()
		all.data["stall"]["cents"] = 1111
		all.pos = r.pos
		all.lasting = {"price": bp}
		all.popcorn = one.sold
		all._sell()
		var exact: int = one.sold * 1111 * (10000 + bp)
		ok(one.cents == all.cents and one.cents * 10000 + one.small == exact and one.small < 10000, "+%d: %d popcorn in 700 sales or in one bring the same %d, and nothing is lost" % [bp, one.sold, one.cents])
	r = fresh()
	r.pos = beside(r, "stall")
	r.lasting = {"price": 120}
	r.popcorn = 1000000000000000
	r._sell()
	ok(r.cents == 1012000000000000000, "a quadrillion popcorn at +1.2%% are counted to the last cent: %d" % r.cents)
	part("price")

func sizes() -> void:
	var r := fresh()
	r.tools = {"vacuum": true}
	var sum: Dictionary = {}
	for id: String in ["f01", "f02", "f12", "f11", "f04"]:             # 3,000, 5,000, 7,000, 10,000, and a second one of harvest
		var k := field_of(r, id)
		var all := plants(r, k)
		var size: int = r.field.clusters[k]["size"]
		var last: int = all[all.size() / 2]
		strip(r, k, [last])
		var stat: String = r.buff(k)["stat"]
		before(r, last)
		r.held = "hand"
		steps(r, 1)
		var had: int = sum.get(stat, 0)
		ok(all.size() == size and r.field.cut[k] == size - 1 and not r.cleared(k) and int(r.lasting.get(stat, 0)) == had and r.bonus(stat) == had + 30, "FIXTURE %s: %d of %d, still only while one is there" % [id, size - 1, size])
		var since: int = r.news_count
		steps(r, 200, {"harvest": true})
		sum[stat] = had + 30
		ok(told(r, since).count("cleared") == 1 and r.field.cut[k] == size and r.lasting == sum and r.bonus(stat) == sum[stat], "the last plant, by hand: once, for good, and not twice for who stands in it: %s" % r.lasting)
		var wrong := 0
		for i in 40:
			r.pos = Vector3(9.0, 0, 0.4) if i % 2 == 0 else Vector3(r.field.centre(last).x, 0, r.field.centre(last).y)
			steps(r, 1, {"harvest": true})
			wrong += 0 if r.bonus(stat) == sum[stat] else 1
		ok(wrong == 0 and told(r, since).count("cleared") == 1 and r.lasting == sum, "20 times to the hub and back: the same")
	ok(r.lasting == {"harvest": 60, "price": 60, "walk": 30} and r.bonus("harvest") == 60, "two of a kind are +0.6%%: %s" % r.lasting)
	for k in 13:
		strip(r, k)
	ok(r.lasting == {"harvest": 150, "price": 120, "walk": 120}, "FIXTURE all thirteen: %s" % r.lasting)
	part("sizes")

## One rocket, two fields, the last plants of both.
func together() -> void:
	var r := fresh()
	r.tools = {"rocket": true}
	r.held = "rocket"
	var f: RefCounted = r.field
	var a := -1
	for id in f.hp.size() - 8:                            # where two fields meet, side by side
		if f.hp[id] > 0 and f.hp[id + 1] > 0 and f.cluster_of[id] != f.cluster_of[id + 1] and f.cluster_of[id - 3] == f.cluster_of[id] and f.cluster_of[id + 4] == f.cluster_of[id + 1]:
			a = id
			break
	var k: int = f.cluster_of[a] - 1
	var m: int = f.cluster_of[a + 1] - 1
	strip(r, k, [a, a - 1, a - 2])
	strip(r, m, [a + 1, a + 2, a + 3])
	var at: Vector2 = f.centre(a)
	r.pos = Vector3(at.x, 0, at.y + 5.0)
	r.yaw = 0.0
	r.pitch = Throw.pitch_for(r, 5.0)
	r.going = Vector2.ZERO
	ok(f.at(Vector2(Throw.lands(r)["at"].x, Throw.lands(r)["at"].z)) == a, "FIXTURE a rocket that comes down between three plants of %s and three of %s, side by side" % [f.clusters[k]["id"], f.clusters[m]["id"]])
	var since: int = r.news_count
	steps(r, 1, {"harvest": true})
	steps(r, 60)
	var both: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "cleared")
	ok(both.size() == 2 and both[0]["tick"] == both[1]["tick"] and both[0]["field"] != both[1]["field"], "one blast finishes both, each once")
	var sum := 0
	for s in r.lasting:
		sum += int(r.lasting[s])
	ok(sum == 60 and r.cleared_at.size() == 2, "and gives both: %s" % r.lasting)
	part("together")

func again(r: RefCounted) -> RefCounted:
	Save.write(r.to_save(), "user://buffs.json")
	var n := fresh()
	n.from_save(Save.read("user://buffs.json"))
	return n

func saved() -> void:
	var r := fresh()
	var k := field_of(r, "f01")
	var last: int = plants(r, k)[1500]
	strip(r, k, [last])
	before(r, last)
	steps(r, 100, {"harvest": true})
	ok(r.field.hp[last] == 20 and r.lasting.is_empty(), "FIXTURE the last plant has one blow left")
	r = again(r)
	ok(r.lasting.is_empty() and r.local("harvest") == 30, "read again: nothing is given yet, and the field still gives its own")
	var since: int = r.news_count
	steps(r, 130, {"harvest": true})
	ok(told(r, since).count("cleared") == 1 and r.lasting == {"harvest": 30}, "the blow after that finishes it")
	var when: Dictionary = r.cleared_at.duplicate()
	for i in 3:
		r = again(r)
		since = r.news_count
		steps(r, 60, {"harvest": true})
		ok(told(r, since).count("cleared") == 0 and r.lasting == {"harvest": 30} and r.bonus("harvest") == 30 and r.cleared_at == when, "read again, %d: 30 and not more" % (i + 1))
	r.lasting = {"price": 90}
	r.pos = beside(r, "stall")
	r.data["stall"]["cents"] = 1111
	r.popcorn = 7
	r._sell()
	ok(r.small > 0 and again(r).small == r.small and again(r).early == r.early, "what is owed to the hand and to the purse is kept: %d, %d" % [r.early, r.small])
	var odd: Dictionary = fresh().to_save()
	odd["cleared_at"] = {"f01": 5, "f99": 5, "f02": "x"}
	odd["lasting"] = {"harvest": 9000}
	odd["early"] = -4
	odd["small"] = 99999999
	r = fresh()
	r.from_save(odd)
	ok(r.lasting.is_empty() and r.cleared_at.is_empty() and r.early == 0 and r.small == 9999, "a save that says a standing field is cut gives nothing")
	part("saved")

## No fixture in the corn: the vacuum (held by QA access, not bought) and the intents of a player, from the first plant of a field of 3,000 to the last.
func whole() -> void:
	var r := fresh()
	r.qa = true
	steps(r, 1, {"tool": "vacuum"})
	var k := field_of(r, "f01")
	var left: Dictionary = {}
	for id: int in plants(r, k):
		left[id] = true
	var to := -1
	var out := 0
	var most := 60 * 60 * 20
	while not r.cleared(k) and r.tick < most:
		if to < 0 or r.field.hp[to] == 0 or r.tick % 120 == 0:
			var near := INF
			for id: int in left.keys():
				if r.field.hp[id] == 0:
					left.erase(id)
				elif r.place().distance_squared_to(r.field.centre(id)) < near:
					near = r.place().distance_squared_to(r.field.centre(id))
					to = id
		var d: Vector2 = r.field.centre(to) - r.place()
		var turn := wrapf(atan2(-d.x, -d.y) - r.yaw, -PI, PI)
		var w := want()
		w["look"] = Vector2(clampf(turn, -0.12, 0.12), clampf(-0.35 - r.pitch, -0.05, 0.05))
		w["move"] = Vector2(0, 1) if absf(turn) < 0.6 else Vector2.ZERO
		w["harvest"] = true
		r.step(w)
		out += 1 if r.zone != k else 0
	ok(r.cleared(k) and r.field.cut[k] == 3000 and r.cleared_at.size() == 1, "3,000 plants by a player's own inputs in %.1f minutes of the game" % (r.tick / 3600.0))
	ok(r.lasting == {"harvest": 30} and r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "cleared").size() == 1, "and the bonus of it, once")
	ok(r.harvested == r.corn + r.hopper + r.popping * 10 + r.made and r.harvested >= 3000, "every corn is somewhere: %d" % r.harvested)
	part("whole")
