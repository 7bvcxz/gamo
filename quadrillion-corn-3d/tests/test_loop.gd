extends "res://tests/kit.gd"
## The first loop, tick by tick: three blows, ten corn, three seconds, a sale. What stands in the way and what does not.

func _init() -> void:
	_blows()
	_batch()
	_sale()
	_body()
	_aim()
	done("loop", ["blows", "batch", "sale", "body", "aim"])

func _blows() -> void:
	var r := fresh()
	var id := front(r)
	stand_before(r, id)
	ok(r.aimed() == id, "the plant ahead is the one in reach")
	r.step(want({"harvest": true}))
	ok(r.field.hp[id] == 60 and r.corn == 0, "a blow takes 40 of 100")
	steps(r, 59, {"harvest": true})
	ok(r.field.hp[id] == 60, "for 59 ticks more the button does nothing")
	r.step(want({"harvest": true}))
	ok(r.field.hp[id] == 20 and r.tick == 61, "exactly a second after the first comes the second")
	steps(r, 60, {"harvest": true})
	ok(r.field.hp[id] == 0 and r.corn == 1 and r.harvested == 1 and r.field.cut[r.field.cluster_of[id] - 1] == 1, "the third fells it: one corn, counted once")
	ok(not r.field.blocked(id % r.field.grid, id / r.field.grid), "its cell is open")
	ok(told(r).count("hit") == 2 and told(r).count("harvested") == 1, "two hits and one harvest are told")
	ok(not r.field.hit(id, 40) and r.field.cut[r.field.cluster_of[id] - 1] == 1, "a plant that is gone cannot be harvested again")
	# many presses are no faster than one long one
	var a := fresh()
	var b := fresh()
	for x in [a, b]:
		stand_before(x, front(x))
	for i in 300:
		a.step(want({"harvest": true}))
		b.step(want({"harvest": i % 2 == 0}))
	var blows := [a, b].map(func(x: RefCounted) -> int: return told(x).count("hit") + told(x).count("harvested"))
	ok(blows[0] == 5 and blows[1] == 5, "five seconds held are five blows, and pressing thirty times a second is not faster %s" % [blows])
	# one blow, one plant
	r = fresh()
	stand_before(r, front(r))
	var stood: int = Array(r.field.hp).filter(func(h: int) -> bool: return h == 100).size()
	r.step(want({"harvest": true}))
	ok(Array(r.field.hp).filter(func(h: int) -> bool: return h == 100).size() == stood - 1, "a blow touches one plant")
	part("blows")

func _at(r: RefCounted, id: String) -> void:
	r.pos = Vector3(r.data[id]["x"], 0.0, r.data[id]["z"] + r.data[id]["half_z"] + 0.6)

func _batch() -> void:
	var r := fresh()
	_at(r, "machine")
	r.corn = 9
	steps(r, 30)
	ok(r.corn == 9 and r.popping_until == 0, "nine corn are not enough")
	r.corn = 10
	r.step()
	var began: int = r.tick
	ok(r.corn == 0 and r.popping_until == began + 180, "ten are taken once and the batch takes 180 ticks")
	steps(r, 179)
	ok(r.popcorn == 0 and r.tray == 0, "a tick before the end there is nothing")
	r.step()
	ok(r.popcorn == 1 and r.tick == began + 180, "at three seconds there is one popcorn")
	r = fresh()
	_at(r, "machine")
	r.corn = 25
	steps(r, 400)
	ok(r.corn == 5 and r.popcorn == 2, "of 25 corn two batches are made, one after the other, and 5 stay")
	r = fresh()
	_at(r, "machine")
	r.corn = 10
	r.step()
	r.pos = Vector3(9.0, 0, 0.4)
	steps(r, 300)
	ok(r.tray == 1 and r.popcorn == 0, "who leaves finds the popcorn in the machine")
	_at(r, "machine")
	r.step()
	ok(r.tray == 0 and r.popcorn == 1, "and takes it with the first step back")
	part("batch")

func _sale() -> void:
	var r := fresh()
	r.popcorn = 10
	steps(r, 10)
	ok(r.cents == 0, "nothing is sold away from the stall")
	_at(r, "stall")
	r.step()
	ok(r.cents == 10000 and r.popcorn == 0 and r.sold == 10, "ten popcorn are $100.00, once")
	steps(r, 100)
	ok(r.cents == 10000, "standing there longer sells nothing more")
	# every side of both buildings can be used
	for id in ["machine", "stall"]:
		var b: Dictionary = r.data[id]
		var body: float = r.data["player"]["radius_m"]
		for x in [-1.0, 0.0, 1.0]:
			for z in [-1.0, 0.0, 1.0]:
				if x != 0.0 or z != 0.0:
					r.pos = Vector3(b["x"] + x * (b["half_x"] + body), 0, b["z"] + z * (b["half_z"] + body))
					if not r.at_building(id):
						ok(false, "%s cannot be used from %s" % [id, Vector2(x, z)])
	part("sale")

func _body() -> void:
	var r := fresh()
	var id := front(r)
	stand_before(r, id, 2.0)
	steps(r, 240, {"move": Vector2(0, 1), "jump": true})
	ok(r.pos.z > r.field.centre(id).y + 0.4, "corn that stands cannot be walked or jumped through")
	r.field.hit(id, 100)
	steps(r, 60, {"move": Vector2(0, 1)})
	ok(absf(r.pos.z - (r.field.centre(id).y - 0.4 + 0.28)) < 0.02, "where it is cut one walks in, up to the next plant")
	# a body never is inside anything, whatever it does
	r = fresh(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 400:
		r.field.hit(rng.randi_range(0, r.field.hp.size() - 1), 100)
	var deepest := 0.0
	var w := want()
	for i in 6000:
		if i % 40 == 0:
			w = want({"move": Vector2(rng.randf_range(-1, 1), 1.0).limit_length(1.0), "look": Vector2.ZERO, "jump": rng.randf() < 0.3})
			r.yaw = rng.randf_range(-PI, PI)
		r.step(w)
		deepest = maxf(deepest, r._deepest(r.place()).length())
	ok(deepest < 0.002, "in 100 s of random running the body was never inside a plant or a wall (deepest %.4f m)" % deepest)
	ok(r.walked > 50.0, "and it did move: %.0f m" % r.walked)
	# a row of plants is a flat wall: along it one goes at the full pace of the way that is left
	r = fresh()
	stand_before(r, front(r), 0.9)
	r.yaw = PI / 4.0
	steps(r, 40, {"move": Vector2(0, 1)})
	var x0: float = r.pos.x
	steps(r, 60, {"move": Vector2(0, 1)})
	ok(absf(x0 - r.pos.x - 4.6 * cos(PI / 4.0)) < 0.05, "sliding along the corn loses nothing at its joints (%.2f m in a second)" % (x0 - r.pos.x))
	# the jump
	r = fresh()
	r.step(want({"jump": true}))
	var top := 0.0
	var air := 1
	while r.pos.y > 0.0:
		top = maxf(top, r.pos.y)
		r.step()
		air += 1
	ok(top > 0.75 and top < 0.95 and air > 30 and air < 45, "a jump is %.2f m high and %d ticks long" % [top, air])
	part("body")

func _aim() -> void:
	var r := fresh()
	var id := front(r)
	stand_before(r, id, 2.4)
	ok(r.aimed() < 0, "what is out of reach is not aimed at")
	r.step(want({"harvest": true}))
	ok(r.ready_at == 0, "a blow at nothing leaves the hand ready")
	stand_before(r, id, 1.0)
	r.yaw = PI
	ok(r.aimed() < 0, "behind one's back nothing is aimed at")
	r.yaw = 0.0
	r.pitch = deg_to_rad(80.0)
	ok(r.aimed() < 0, "nor above the corn")
	r.pitch = deg_to_rad(-80.0)
	ok(r.aimed() < 0, "nor at one's feet")
	r.pitch = 0.0
	for turn in [-0.9, -0.45, 0.45, 0.9]:
		r.yaw = turn
		var got: int = r.aimed()
		var f: Vector2 = r.ahead()
		var to: Vector2 = r.field.centre(got) - r.place() if got >= 0 else Vector2.ZERO
		ok(got < 0 or absf(f.x * to.y - f.y * to.x) < 0.57, "turned %.2f the plant in the line of sight is the one aimed at" % turn)
	part("aim")
