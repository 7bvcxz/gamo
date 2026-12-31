extends "res://tests/kit.gd"
## Step 47 (#280): how many popcorn are carried, apart from the corn, and how far the hand picks up what lies.
const FILE := "user://test_popcorn.json"

func _init() -> void:
	exact()
	apart()
	over()
	two_takers()
	prices()
	reaches()
	to_and_fro()
	done("popcorn", ["exact", "apart", "over", "two takers", "prices", "reaches", "to and fro"])

## The game as the data has it: a bag for ten, a hand for three.
func plain(luck_seed := 1) -> RefCounted:
	var r := Rules.new()
	var data := rows()
	regions_world(data)
	r.begin(data, luck_seed)
	return let_out(r)

func to(r: RefCounted, id: String) -> void:
	var b: Dictionary = r.data[id]
	r.pos = Vector3(float(b["x"]), 0.0, float(b["z"]) + float(b["half_z"]) + 0.7)
	r.going = Vector2.ZERO

func away(r: RefCounted) -> void:
	r.pos = Vector3(0.0, 0.0, 6.0)

func times(r: RefCounted, kind: String) -> int:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == kind).size()

func exact() -> void:
	var r := plain()
	ok(r.popcorn_carry() == 3 and r.popcorn_room() == 3 and r.carry() == 10, "a new farm carries three popcorn, and ten corn beside them")
	r.hopper = 100
	to(r, "machine")
	steps(r, 10 * 180 + 5)
	ok(r.made == 10 and r.popcorn == 3 and r.tray == 7 and r.hopper == 0, "a hundred corn: the machine makes all ten though the hands are full after three, and the seven wait in it")
	ok(times(r, "collected") == 3 and times(r, "popcorn_full") == 1, "taken one by one as they are done, and said to be full once: %d" % times(r, "popcorn_full"))
	steps(r, 900)
	ok(r.popcorn == 3 and r.tray == 7 and times(r, "collected") == 3 and times(r, "popcorn_full") == 1, "who stands there for fifteen seconds more has three, and is told nothing again")
	var paid: Array = []
	for i in 5:
		away(r)
		steps(r, 2)
		to(r, "stall")
		steps(r, 2)
		away(r)
		steps(r, 2)
		to(r, "machine")
		steps(r, 2)
		paid.append([r.sold, r.cents, r.popcorn, r.tray])
	ok(paid == [[3, 3000, 3, 4], [6, 6000, 3, 1], [9, 9000, 1, 0], [10, 10000, 0, 0], [10, 10000, 0, 0]], "three, three, three and one are carried over the yard, $10 each, and nothing is left: %s" % [paid])
	r = plain()
	r.popcorn = 2
	r.tray = 2
	to(r, "machine")
	steps(r, 1)
	ok(r.popcorn == 3 and r.tray == 1 and int(r.news[-2]["count"]) == 1 and int(r.news[-2]["left"]) == 1, "with two in the hand and two in the machine one is taken and one stays")
	away(r)
	steps(r, 2)
	Save.write(r.to_save(), FILE)
	var again := plain(5)
	again.from_save(Save.read(FILE))
	ok(again.popcorn == 3 and again.tray == 1 and again.popcorn_room() == 0, "a save keeps both")
	part("exact")

func apart() -> void:
	var r := plain()
	r.popcorn = 3
	ok(r.room() == 10, "full hands of popcorn take no place of the corn's")
	r.corn = 10
	r.popcorn = 0
	ok(r.popcorn_room() == 3, "nor a full bag any of the popcorn's")
	r.owned = {"bag": 8}
	r._add_up()
	ok(r.carry() == 5000 and r.popcorn_carry() == 3, "a bag for 5,000 corn is one for three popcorn still")
	r.owned = {"sack": 6}
	r._add_up()
	ok(r.carry() == 10 and r.popcorn_carry() == 500, "and one for 500 popcorn is one for ten corn")
	r = plain()                                          # the machine gives and takes in the same tick
	r.corn = 10
	r.tray = 5
	r.popcorn = 3
	to(r, "machine")
	r.step(want())
	ok(r.corn == 0 and r.popping == 1 and r.popcorn == 3 and r.tray == 5, "with full hands of popcorn the corn goes into the machine all the same")
	r = plain()
	r.popcorn = 3
	r.corn = 7
	to(r, "stall")
	r.step(want())
	ok(r.popcorn_room() == 3 and r.room() == 3 and r.corn == 7 and r.cents == 3000, "a sale makes room for popcorn, and none for corn")
	part("apart")

## A farm from before there was a number.
func over() -> void:
	for schema: String in ["old_2000", "old_14000", "old_45000", "public_12"]:
		var text := FileAccess.get_file_as_string("res://tests/saves/%s.json" % schema)
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		var s: Dictionary = Save.read(FILE)
		s["popcorn"] = 57                                 # FIXTURE: what it had in the hand
		s["tray"] = 9
		var made0 := int(s["made"])
		var r := plain()
		r.from_save(s)
		r.bot = null                                      # FIXTURE: nobody but the player at the machine
		r.robot = false
		r.hopper = 0
		r.popping = 0
		r.popping_until = 0
		r.corn = 0
		var had: int = r.cents
		var was := [r.popcorn, r.tray, r.level("sack"), r.popcorn_carry(), r.popcorn_room()]
		to(r, "machine")
		steps(r, 30)
		var there := [r.popcorn, r.tray]
		away(r)
		steps(r, 2)
		to(r, "stall")
		steps(r, 2)
		var paid: int = r.cents - had
		var plain_price: int = r.value("stall.cents") * 57
		away(r)
		steps(r, 2)
		to(r, "machine")
		steps(r, 2)
		ok(was == [57, 9, 0, 3, 0] and there == [57, 9] and paid >= plain_price and paid < plain_price * 1.2 and r.popcorn == 3 and r.tray == 6 and r.made == made0, "%s: 57 in the hand stay 57, no more go in, all are sold ($%.2f), and then it is three" % [schema, paid / 100.0])
	part("over")

## What the robot of a later step stands on: whoever comes for popcorn takes it out of the one tray, and sells it over the one counter.
func two_takers() -> void:
	var r := plain()
	r.tray = 5
	ok([r.from_the_tray(3), r.from_the_tray(10), r.from_the_tray(10), r.tray] == [3, 2, 0, 0], "of five the first takes three, the second the two that are left, the third none")
	r.tray = 4
	ok([r.from_the_tray(0), r.from_the_tray(-2), r.tray] == [0, 0, 4], "who has no place takes none")
	var a := plain()
	var b := plain()
	a.lasting = {"price": 90}
	b.lasting = {"price": 90}
	for i in 50:
		a.over_the_counter(1)
	b.over_the_counter(50)
	ok(a.cents == b.cents and a.small == b.small and a.sold == 50 and b.sold == 50 and a.cents == 50450, "fifty one by one or all at once: the same %d hundredths" % a.cents)
	part("two takers")

func prices() -> void:
	var r := plain()
	r.owned = {"hand": 1, "bag": 1, "quick": 1}
	r._add_up()
	var holds: Array = [r.popcorn_carry()]
	r.cents = 100000000
	while r.price("sack") >= 0:
		r.step(want({"buy": "sack"}))
		holds.append(r.popcorn_carry())
	ok(holds == [3, 10, 25, 50, 100, 250, 500], "the popcorn bag: %s" % [holds])
	r.owned.erase("quick")
	r._add_up()
	ok(not r.shown("magnet"), "before the hands are quicker the longer reach is not offered")
	r.owned["quick"] = 1
	r._add_up()
	ok(r.shown("magnet"), "then it is, whatever tools there are: a full bag leaves the corn of every one of them on the ground, the hand's too")
	var far: Array = [r.pickup()]
	while r.price("magnet") >= 0:
		r.step(want({"buy": "magnet"}))
		far.append(r.pickup())
	ok(far == [1.2, 2.0, 3.0, 5.0, 8.0], "it reaches %s metres" % [far])
	r.tools = {}
	ok(r.shown("magnet"), "and what was bought stays there")
	var dear := 0
	for id: String in ["sack", "magnet"]:
		var c: Array = r.upgrade(id)["cents"]
		for i in range(1, c.size()):
			dear += int(int(c[i]) <= int(c[i - 1]))
	ok(dear == 0, "each step costs more than the one before it")
	part("prices")

## Eight metres are a wide circle: what is in it, what is not, and what lies behind water, rock and a locked fence.
func reaches() -> void:
	for n in 5:
		var r := plain()
		r.tools = {"rocket": true}
		r.owned = {"bag": 6, "magnet": n}
		r._add_up()
		var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f03")
		var ids: PackedInt32Array = r.field.cells_of(k)
		for id in ids:
			r.field.hit(id, 100000)
			r.field.lay(id)
		var c: Vector2 = r.field.centre(ids[ids.size() / 2])
		r.pos = Vector3(c.x, r.ground(c), c.y)
		var inside := ids.duplicate()
		var want_in := 0
		for id in inside:
			want_in += int(r.field.centre(id).distance_to(c) <= r.pickup())
		var began := Time.get_ticks_usec()
		var most := 0
		var last := -1.0
		var in_order := true
		for i in 400:
			var from: int = r.news_count
			r.step(want())
			var got: Array = r.news.filter(func(e: Dictionary) -> bool: return int(e["seq"]) > from and e["kind"] == "picked")
			most = maxi(most, got.size())
			for e: Dictionary in got:
				var d: float = r.field.centre(int(e["plant"])).distance_to(c)
				in_order = in_order and d >= last - 0.0001
				last = d
		ok(r.corn == want_in and most <= 3 and in_order and want_in > [3, 15, 35, 100, 250][n], "%.1f m: all %d that lie in it, and no other, the nearest first, three a tick (%.0f µs a tick)" % [r.pickup(), r.corn, (Time.get_ticks_usec() - began) / 400.0])
	# over the river
	var r := plain()
	r.owned = {"bag": 6, "magnet": 4}
	r._add_up()
	var p: RefCounted = r.plan
	var pair: Array = []
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}      # FIXTURE: every gate was walked through
	r._fence_up()
	for id in p.ground.size():
		for step: int in [1, r.field.grid]:
			if pair.is_empty() and p.walkable(id) and p.ground[id] != p.BRIDGE and id + step < p.ground.size() and p.ground[id + step] == 4:
				var bank: int = id + step
				while p.ground[bank] == 4 and bank - id < 9 * step:
					bank += step
				if bank - id > step * 2 and p.walkable(bank) and p.ground[bank] != p.BRIDGE:
					pair = [id, bank]
	ok(not pair.is_empty(), "there is a place where the river is narrower than eight metres")
	if not pair.is_empty():
		for from: int in [0, 1]:
			var a: Vector2 = r.field.centre(pair[from])
			var b: int = pair[1 - from]
			r.field.cluster_of[b] = 1                          # FIXTURE: a plant that stood at the water's edge
			r.field.lay(b)
			r.pos = Vector3(a.x, r.ground(a), a.y)
			steps(r, 40)
			var over_water: bool = r.field.lying == 1 and r.place().distance_to(r.field.centre(b)) < r.pickup()
			var near: Vector2 = r.field.centre(b)
			r.pos = Vector3(near.x, r.ground(near), near.y)
			steps(r, 40)
			ok(over_water and r.field.lying == 0, "corn on the other bank, %.1f m away, stays there; from its own bank it is had" % a.distance_to(near))
	part("reaches")

## 20,000 ticks between the machine, the stall and nowhere, with what is in the hand, the tray and the money counted in every one.
func to_and_fro() -> void:
	var r := plain(3)
	r.owned = {"purse": 2}
	r._add_up()
	var dice := RandomNumberGenerator.new()
	dice.seed = 47
	var wrong := 0
	var given := 0
	var over_it := 0
	for i in 20000:
		if i % 40 == 0:
			[to.bind(r, "machine"), to.bind(r, "stall"), away.bind(r)][dice.randi() % 3].call()
			if r.corn == 0 and given < 3000:
				r.corn = 10
				given += 10
			if i == 9000 or i == 15000:
				r.owned["sack"] = r.level("sack") + 1
				r._add_up()
		r.step(want())
		wrong += int(given != r.corn + r.hopper + r.popping * 10 + (r.tray + r.popcorn + r.sold) * 10 or r.cents != r.sold * 1200)
		over_it += int(r.popcorn > r.popcorn_carry())
	ok(wrong == 0 and over_it == 0 and r.sold > 50 and r.popcorn_carry() == 25, "in every tick each of %d corn is in one place, and never more in the hand than it holds: %d sold" % [given, r.sold])
	part("to and fro")
