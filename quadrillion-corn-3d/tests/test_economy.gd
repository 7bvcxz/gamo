extends "res://tests/kit.gd"
## Step 04: corn into popcorn into money. Nothing is made, lost or paid twice, whatever the player does with the feet.

func _init() -> void:
	_edges()
	_ten_to_one()
	_queue()
	_feet()
	_walked()
	_tuned()
	_places()
	done("economy", ["edges", "queue", "feet", "walked", "tuned", "places"])

func at(r: RefCounted, id: String) -> void:
	r.pos = Vector3(r.data[id]["x"], 0.0, r.data[id]["z"] + r.data[id]["half_z"] + 0.6)
	r.going = Vector2.ZERO

func away(r: RefCounted) -> void:
	r.pos = Vector3(9.0, 0, 0.4)
	r.going = Vector2.ZERO

## Every corn there ever was: in the bag, in the funnel, in the pot, or made into popcorn, which is in the tray, in the other bag, or sold.
func corn_seen(r: RefCounted) -> int:
	return r.corn + r.hopper + (10 if r.popping_until != 0 else 0) + r.made * 10
func popcorn_seen(r: RefCounted) -> int:
	return r.tray + r.popcorn + r.sold

func _edges() -> void:
	for have: int in [0, 1, 9, 10, 11, 19, 20, 100]:
		var r := fresh()
		at(r, "machine")
		r.corn = have
		r.step()
		var whole := have / 10 * 10
		ok(r.corn == have - whole and r.hopper == maxi(0, whole - 10) and (r.popping_until == r.tick + 180) == (have >= 10), "with %d corn the machine takes %d, and pops ten of them" % [have, whole])
	var r := fresh()
	r.corn = 1000
	steps(r, 600)
	ok(r.corn == 1000 and r.made == 0, "away from the machine nothing happens to the corn")
	part("edges")

## The owner's numbers (#248): ten corn are one popcorn in three seconds, and a popcorn is $10. Nothing the player can buy changes the ten to one.
func _ten_to_one() -> void:
	var r := fresh()
	ok([int(r.data["machine"]["corn"]), int(r.data["machine"]["popcorn"]), int(r.data["machine"]["ticks"]), int(r.data["stall"]["cents"])] == [10, 1, 180, 1000], "the data says ten corn, one popcorn, 180 ticks, $10.00")
	at(r, "machine")
	r.corn = 9
	steps(r, 400)
	ok(r.made == 0 and r.corn == 9 and r.popping_until == 0, "nine corn make nothing, however long")
	r.corn = 109
	steps(r, 1801)
	ok(r.popcorn == 10 and r.corn == 9 and r.hopper == 0, "a hundred corn are ten popcorn after ten batches, and the nine stay")
	at(r, "stall")
	r.step()
	ok(r.cents == 10000 and r.sold == 10, "which are $100.00")
	var most := fresh()
	for u: Dictionary in most.data["upgrades"]:
		most.owned[u["id"]] = u["cents"].size()
		ok(not u["adds"].has("machine.popcorn") and not u["adds"].has("machine.corn"), "the upgrade `%s` changes neither side of the ten to one" % u["id"])
	most._add_up()
	at(most, "machine")
	most.corn = 1000
	steps(most, 2000)
	at(most, "stall")
	steps(most, 2)
	ok(most.made == 100 and most.sold == 100 and most.cents == 100 * most.value("stall.cents"), "with every upgrade bought a thousand corn are still a hundred popcorn, sold at the price the tree shows ($%.2f)" % (most.value("stall.cents") / 100.0))
	part("ten to one")

func _queue() -> void:
	var r := fresh()
	at(r, "machine")
	r.corn = 57
	r.step()
	ok(r.corn == 7 and r.hopper == 40, "57 corn: 50 go in at once, 7 stay in the bag")
	away(r)
	var from: int = r.tick
	var ends: Array = []
	for i in 1200:
		var was: int = r.made
		r.step()
		if r.made != was:
			ends.append(r.tick - from)
	ok(ends == [180, 360, 540, 720, 900], "the machine goes on alone: a batch every 180 ticks to the tick %s" % [ends])
	ok(r.tray == 5 and r.popcorn == 0 and r.hopper == 0 and r.popping_until == 0, "and all five popcorn wait in it")
	at(r, "machine")
	r.step()
	ok(r.popcorn == 5 and r.tray == 0 and r.corn == 7, "one step back takes them all")
	# more corn while it pops
	r = fresh()
	at(r, "machine")
	r.corn = 10
	steps(r, 100)
	r.corn += 10
	r.step()
	ok(r.hopper == 10 and r.popping_until == 181, "a second ten waits and does not touch the batch that pops")
	steps(r, 260)
	ok(r.popcorn == 2 and told(r).count("popping") == 2, "both are done six seconds after the first began")
	part("queue")

## A player who walks in and out of both places on every tick, with corn coming in: the counts always agree.
func _feet() -> void:
	var r := fresh()
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var given := 0
	var wrong := 0
	for i in 20000:
		if dice.randi() % 7 == 0:
			var n := dice.randi_range(1, 13)
			given += n
			r.corn += n
		match dice.randi() % 3:
			0: at(r, "machine")
			1: at(r, "stall")
			2: away(r)
		r.step(want({"harvest": dice.randi() % 2 == 0, "jump": dice.randi() % 5 == 0}))
		wrong += 1 if corn_seen(r) != given or popcorn_seen(r) != r.made or r.cents != r.sold * 1000 or r.corn < 0 or r.hopper < 0 or r.hopper % 10 != 0 else 0
	ok(wrong == 0 and r.sold > 100 and r.harvested == 0, "twenty thousand ticks of running to and fro: every one of %d corn is accounted for, %d popcorn sold for %d cents" % [given, r.sold, r.cents])
	part("feet")

## The whole of it by feet and hand, with intents a player can send: ten plants, the machine, the stall.
func _walked() -> void:
	var r := fresh()
	while r.corn < 10 and r.tick < 5400:
		r.step(want({"move": Vector2(0, 1), "harvest": true}))
	ok(r.corn == 10, "ten corn by walking on with the button held, at %.1f s" % (r.tick / 60.0))
	for id: String in ["machine", "stall"]:
		var to := Vector2(r.data[id]["x"], r.data[id]["z"])
		var lane: float = -5.5 if to.x < 0.0 else 4.2      # between the starter field and the building
		var route: Array = [Vector2(r.pos.x, 0.9), Vector2(lane, 0.9), Vector2(lane, to.y + 1.6)] if id == "machine" else [Vector2(-5.5, 0.9), Vector2(lane, 0.9), Vector2(lane, to.y + 1.6)]
		while r.tick < 12000 and not r.at_building(id):      # out of the corn by the way that was cut, round the field, and up to it
			if r.place().distance_to(route[0]) < 0.3 and route.size() > 1:
				route.pop_front()
			var way: Vector2 = (route[0] - r.place()).normalized()
			r.step(want({"move": Vector2(way.x * cos(r.yaw) - way.y * sin(r.yaw), -way.x * sin(r.yaw) - way.y * cos(r.yaw)).limit_length(1.0)}))
		if id == "machine":
			while r.popcorn == 0 and r.tick < 12000:
				r.step()
		steps(r, 2)
	ok(r.cents == 1000 and r.sold == 1 and r.corn == 0 and r.popcorn == 0, "the first sale is exactly $10.00, at %.1f s" % (r.tick / 60.0))
	ok(told(r).filter(func(k: String) -> bool: return k in ["loaded", "popping", "popped", "collected", "sold"]) == ["loaded", "popping", "popped", "collected", "sold"], "each part of it once, in order")
	part("walked")

## What upgrades will change is asked in one place.
func _tuned() -> void:
	var r := fresh()
	r.extra = {"machine.ticks": -60, "stall.cents": 3, "hand.damage": 10}
	at(r, "machine")
	r.corn = 10
	r.step()
	steps(r, 120)
	ok(r.popcorn == 1 and r.tick == 121, "a faster machine makes the same one popcorn sooner")
	at(r, "stall")
	r.step()
	ok(r.cents == 1003, "and a price three hundredths higher, exactly")
	var id := front(fresh())
	r = fresh()
	r.extra = {"hand.damage": 10}
	stand_before(r, id)
	steps(r, 61, {"harvest": true})
	ok(r.corn == 1, "with ten more a plant falls at the second blow")
	part("tuned")

## What the count at the top may say.
func _places() -> void:
	var r := fresh()
	ok(r.where() == "hub" and r.here() == -1, "a new game begins in the hub, and no field is named though one is near")
	stand_before(r, front(r))
	ok(r.where() == "field", "with a plant of a field in reach it is that field")
	var f: RefCounted = r.field
	r.pos = Vector3(-f.grid * f.cell * 0.5 + 1.0, 0, -f.grid * f.cell * 0.5 + 1.0)
	r.yaw = PI * 0.25
	ok(r.where() == "outside" and r.here() == -1, "in the corner of the world it is outside, not the nearest field")
	part("places")
