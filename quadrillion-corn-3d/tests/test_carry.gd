extends "res://tests/kit.gd"
## Step 33 (#266), and as the owner put it on 2026-12-31 (#279): the bag says how much is carried, and never what may be cut.
## That no more goes in than it holds, whatever strikes and however many at once; that with a full bag every tool strikes, wears down and cuts as with an
## empty one, blow for blow; which corn of a wide strike goes into it when not all fits, and that the rest lies where it was cut; that every corn that was
## cut is somewhere; what the upgrades make of it; and that a farm from before there was a limit loses nothing.

const PARTS := ["one", "near", "wounded", "alike", "last", "books", "over", "ladder", "machine"]

func _init() -> void:
	one()
	near()
	wounded()
	alike()
	last()
	books()
	over()
	ladder()
	machine()
	done("carry", PARTS)

## The published numbers: kit.gd's fresh() has a bag without a bound, for the tests that are about something else.
func farm(luck_seed := 1) -> RefCounted:
	return fresh(luck_seed, func(d: Dictionary) -> void:
		regions_world(d)
		d["player"]["carry"] = int(rows()["player"]["carry"]))

func out(luck_seed := 1) -> RefCounted:
	return let_out(farm(luck_seed))

func field_of(r: RefCounted, size: int) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return int(c["size"]) == size and r.open_land(r.field.cells_of(r.field.clusters.find(c))[0]))

func inside(r: RefCounted, k: int) -> int:          # a plant with corn on all sides of it, six deep
	for id: int in r.field.cells_of(k):
		var deep := true
		for dz in range(-6, 7):
			for dx in range(-6, 7):
				deep = deep and r.field.standing(id + dz * r.field.grid + dx) and r.field.cluster_of[id + dz * r.field.grid + dx] == k + 1
		if deep:
			return id
	return -1

func all_corn(r: RefCounted) -> int:                 # every corn that was ever cut, wherever it is now
	return r.corn + r.falling.size() + r.field.lying + r.hopper + r.popping * r.value("machine.corn") + (r.tray + r.popcorn + r.sold) * r.value("machine.corn")

func one() -> void:
	var r := farm()
	ok(int(rows()["player"]["carry"]) == 10 and r.carry() == 10 and r.room() == 10, "a new farm's bag holds ten")
	var cells: PackedInt32Array = r.field.cells_of(r.pen_field())
	for i in 10:
		stand_before(r, cells[cells.size() - 1 - i])
		_cut(r, cells[cells.size() - 1 - i])
	ok(r.corn == 10 and r.harvested == 10 and told(r).count("full") == 1, "ten go in one by one, and the tenth says once that it is full")
	var next: int = cells[cells.size() - 11]
	stand_before(r, next)
	r.step(want())
	var since: int = r.news_count
	for i in 400:
		if not r.field.standing(next):
			break
		r.step(want({"harvest": true}))
	ok(r.field.hp[next] == 0 and r.harvested == 11 and r.corn == 10 and r.falling.size() == 1 and int(r.falling[0][0]) == next, "with a full bag the eleventh is cut like any other, and its corn falls where it stood")
	var last_cut: Dictionary = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "harvested")[-1]
	ok(last_cut.has("falls") and last_cut.has("spills") and told(r, since).count("full") == 0 and not told(r, since).has("no_room") and not told(r, since).has("refused"), "it is told that it fell because there was no place, and nothing is refused")
	steps(r, 600)
	ok(r.field.lying == 1 and r.field.lies[next] == 1 and r.corn == 10 and r.place().distance_to(r.field.centre(next)) < r.pickup(), "it lies there for ten seconds, in reach of who has no place for it")
	r.corn = 9
	r.step(want())
	ok(r.field.lying == 0 and r.corn == 10 and told(r, since).count("picked") == 1 and told(r, since).count("full") == 1, "with a place for one it is picked up without a press, and the bag says again that it is full, once")
	part("one")

func _cut(r: RefCounted, id: int) -> void:
	for i in 400:
		if not r.field.standing(id):
			return
		r.step(want({"harvest": true}))

func near() -> void:
	var r := out()
	r.data["vacuum"]["damage"] = 100                          # FIXTURE: a vacuum that takes at one gulp all that it reaches
	r.tools["vacuum"] = true
	r.hold("vacuum")
	var mid := inside(r, field_of(r, 5000))
	for dz in range(1, 4):                                    # FIXTURE: and the ground before it is cut, to stand on
		for dx in range(-2, 3):
			r.field.hit(mid + dz * r.field.grid + dx, 100000)
	stand_before(r, mid, 1.2)
	r.pitch = -0.1
	var all: Array = r.targets()
	r.corn = 3
	var hp: PackedByteArray = r.field.hp.duplicate()
	var take: Array = r.in_order(all, r.cell_of(mid)).slice(0, 7)
	var order: Array = all.duplicate()
	var g: int = r.field.grid
	var far := func(id: int) -> int: return (id % g - mid % g) * (id % g - mid % g) + (id / g - mid / g) * (id / g - mid / g)
	order.sort_custom(func(a: int, b: int) -> bool: return far.call(a) < far.call(b) or (far.call(a) == far.call(b) and a < b))
	ok(all.size() > 14 and take == order.slice(0, 7) and take[0] == mid, "of %d plants before a vacuum the seven nearest to the one it is held at come first: of two as near the smaller number" % all.size())
	all.reverse()
	ok(r.in_order(all, r.cell_of(mid)).slice(0, 7) == take, "whatever the order in which they were found")
	r.ready_at = 0
	var since: int = r.news_count
	r.step(want({"harvest": true}))
	var gone: Array = range(hp.size()).filter(func(id: int) -> bool: return hp[id] > 0 and r.field.hp[id] == 0)
	var cut: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "harvested")
	all.sort()
	ok(gone == all and r.harvested == all.size(), "one gulp with seven places left cuts all %d of them" % all.size())
	ok(r.corn == 10 and cut.filter(func(n: Dictionary) -> bool: return not n.has("falls")).map(func(n: Dictionary) -> int: return n["plant"]) == take, "the seven nearest are in the bag, in that order")
	ok(cut.filter(func(n: Dictionary) -> bool: return n.has("spills")).map(func(n: Dictionary) -> int: return n["plant"]) == r.falling.map(func(f: Array) -> int: return f[0]) and r.falling.size() == all.size() - 7 and told(r, since).count("full") == 1, "the other %d fall, and that it is full is said once" % r.falling.size())
	steps(r, 120)
	ok(r.field.lying == all.size() - 7 and all.all(func(id: int) -> bool: return (r.field.lies[id] == 1) == not take.has(id)) and r.corn == 10, "and lie each in its own cell")
	part("near")

func wounded() -> void:
	var r := out()
	r.tools["vacuum"] = true
	r.hold("vacuum")
	var mid := inside(r, field_of(r, 5000))
	var dmg: int = r.value("vacuum.damage")
	var all: Array = r.footprint(mid, r.data["vacuum"]["rows"], Vector2(0, -1)).filter(r.strikeable)
	for i in all.size():
		r.field.hp[all[i]] = dmg if i % 2 == 0 else 100      # FIXTURE: every other one would fall at the next blow
	for dz in range(1, 4):                                    # FIXTURE: and the ground before it is cut, to stand on
		for dx in range(-2, 3):
			r.field.hp[mid + dz * r.field.grid + dx] = 0
	r.corn = 8
	var hp: PackedByteArray = r.field.hp.duplicate()
	stand_before(r, mid)
	r.ready_at = 0
	r.step(want({"harvest": true}))
	var fell: int = all.filter(func(id: int) -> bool: return r.field.hp[id] == 0).size()
	var less: int = all.filter(func(id: int) -> bool: return hp[id] == 100 and r.field.hp[id] == 100 - dmg).size()
	ok(all.size() >= 6 and fell == (all.size() + 1) / 2 and r.corn == 10 and r.falling.size() == fell - 2, "two places left: all %d that would fall do, two of them into the bag" % fell)
	ok(less == all.size() / 2, "and those that do not fall yet are worn down as always (%d of %d)" % [less, all.size() / 2])
	part("wounded")

## The same hands before the same corn with an empty bag, one for ten that is full, and one that holds more than it is for: every tool strikes in the same
## ticks, wears down the same plants as much and cuts the same ones. Only where the corn is, is another matter.
func alike() -> void:
	for tool: String in ["hand", "rake", "vacuum", "rocket"]:
		var runs: Array = []
		for has: int in [0, 10, 937]:
			var r := out(3)
			if has == 0:
				r.data["player"]["carry"] = 1000000              # FIXTURE: a bag that never fills
				r._add_up()
			if tool != "hand":
				r.tools[tool] = true
				r.hold(tool)
			r.corn = has
			var mid := inside(r, field_of(r, 5000))
			for dz in range(1, 4):
				for dx in range(-2, 3):
					r.field.hit(mid + dz * r.field.grid + dx, 100000)
			stand_before(r, mid, 1.2)
			r.pitch = -0.9 if tool == "rocket" else -0.1
			r.ready_at = 0
			var since: int = r.news_count
			var blows: Array = []
			for i in 420:
				r.step(want({"harvest": true}))
				for n: Dictionary in r.news.slice(-mini(r.news.size(), r.news_count - since)) if r.news_count > since else []:
					if String(n["kind"]) in ["hit", "harvested", "fired", "blast"]:
						blows.append([n["tick"], n["kind"], n.get("plant", -1)])
				since = r.news_count
			runs.append([blows, hash(r.field.hp), r.harvested, r.ready_at])
			if r.corn != (has if has > 0 else (0 if r.to_ground(tool) else r.harvested)) or r.corn + r.falling.size() + r.field.lying != r.harvested + has:
				ok(false, "%s with %d in the bag: %d in it, %d cut, %d lie" % [tool, has, r.corn, r.harvested, r.field.lying])
		ok(runs[0] == runs[1] and runs[0] == runs[2] and runs[0][2] > 0 and runs[0][0].size() > 3, "%s: with a full bag, and with more in it than it is for, blow for blow as with an empty one: %d blows, %d cut" % [tool, runs[0][0].size(), runs[0][2]])
	part("alike")

## The last plants of a field, with a full bag: the field is done with the last that is cut, wherever its corn is.
func last() -> void:
	var r := farm()
	var k: int = r.pen_field()
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in cells.size() - 3:
		r.field.hit(cells[i], 100)
	r.corn = 8
	for i in range(cells.size() - 3, cells.size()):
		stand_before(r, cells[i])
		_cut(r, cells[i])
		steps(r, 2)
	steps(r, 60)
	ok(r.corn == 10 and r.field.lying == 1 and r.cleared(k) and r.pen_key() and r.keys_made() == 1 and told(r).count("cleared") == 1, "the last had no place in the bag: the field is done and its key is there, once, and its corn lies in it")
	r.corn = 0
	put_on(r, cells[cells.size() - 1])
	steps(r, 60)
	ok(r.corn == 1 and r.field.lying == 0 and told(r).count("cleared") == 1 and r.keys_made() == 1, "picked up later it is a corn, and no second key")
	part("last")

func put_on(r: RefCounted, id: int) -> void:
	var c: Vector2 = r.field.centre(id)
	r.pos = Vector3(c.x, r.ground(c), c.y)
	r.going = Vector2.ZERO

## Fifteen thousand ticks of cutting, walking to the machine and the stall, saving in the middle: at every tick each corn that was cut is somewhere, and the bag never holds too much.
func books() -> void:
	for tool: String in ["hand", "vacuum", "rocket"]:
		var r := out(5)
		if tool != "hand":
			r.tools[tool] = true
			r.hold(tool)
		r.owned = {"hand": 1, "bag": 1}
		r._add_up()
		var ids: PackedInt32Array = r.field.cells_of(field_of(r, 3000))
		var bad := ""
		var next := 0
		for round_ in 12:
			for i in 400:
				while next < ids.size() - 1 and not r.field.standing(ids[next]):
					next += 1
				if i % 40 == 0:
					stand_before(r, ids[next])
					r.pitch = -0.9 if tool == "rocket" else 0.0
				r.step(want({"harvest": i % 90 != 0}))
				if r.corn > r.carry() or all_corn(r) != r.harvested:
					bad = "%d in a bag for %d, %d of %d cut" % [r.corn, r.carry(), all_corn(r), r.harvested]
			if round_ % 3 == 1:
				var again := farm(5)
				again.from_save(r.to_save())
				r = again
			for b: String in ["machine", "stall"]:
				r.pos = beside(r, b)
				r.going = Vector2.ZERO
				steps(r, 60 if round_ % 2 == 0 else 420)
				if r.corn > r.carry() or all_corn(r) != r.harvested:
					bad = "at the %s: %d of %d" % [b, all_corn(r), r.harvested]
		ok(bad == "" and r.harvested >= 40 and r.sold > 0, "%s: twelve rounds, %d cut and %d sold, and at every tick the bag is within its bound and every corn is somewhere%s" % [tool, r.harvested, r.sold, bad])
	part("books")

## A farm that carries more than the bag is for: from before there was a limit.
func over() -> void:
	var old := out()
	old.corn = 937
	old.field.hit(old.field.cells_of(field_of(old, 3000))[0], 100)
	var r := farm()
	r.from_save(old.to_save())
	ok(r.corn == 937 and r.room() == 0, "a farm that is read with 937 in the bag has 937")
	var id: int = r.field.cells_of(field_of(r, 3000))[40]
	stand_before(r, id)
	_cut(r, id)
	steps(r, 120)
	ok(r.corn == 937 and r.field.hp[id] == 0 and r.field.lies[id] == 1, "it cuts as any other does; nothing is added to the bag, and what it cut lies there")
	var twice := farm()
	twice.from_save(r.to_save())
	ok(twice.corn == 937 and twice.field.lies[id] == 1, "nor lost by a second save")
	r.pos = beside(r, "machine")
	r.going = Vector2.ZERO
	r.step(want())
	ok(r.corn == 7 and r.hopper + r.popping * 10 == 930 and r.room() == 3, "the machine takes every whole ten at once, and seven stay: now there is room for three")
	# a farm of 0.1.11: its save knows of no bag
	for row: Array in [[{}, 0], [{"hand": 1}, 1], [{"hand": 1, "wide": 2}, 1], [{"hand": 1, "quick": 2}, 2], [{"hand": 1, "quick": 4, "kettle": 3}, 5], [{"hand": 1, "quick": 6}, 8]]:
		var was := farm()
		was.owned = row[0]
		was.corn = 4321
		var text: Dictionary = was.to_save()
		text.erase("pen_at")
		var now := farm()
		now.from_save(text)
		ok(now.level("bag") == row[1] and now.corn == 4321 and now.cents == was.cents, "one that bought %s has the bag of level %d (%d), pays nothing, and all of its 4,321 corn" % [row[0], row[1], now.carry()])
		var later := farm()
		later.from_save(now.to_save())
		ok(later.level("bag") == row[1], "and no more of it the next time")
	part("over")

func ladder() -> void:
	var r := farm()
	ok(r.shown("hand") and r.shown("bag") and r.price("hand") + r.price("bag") == 1000, "a new farm is offered the hand and the bag: the first $10 is for both")
	r.cents = 1000
	r.step(want({"buy": "hand"}))
	r.step(want({"buy": "bag"}))
	ok(r.cents == 0 and r.value("hand.damage") == 50 and r.carry() == 25, "and buys both")
	var holds: Array = [25]
	var paid: Array = [500]
	r.cents = 100000000
	while r.price("bag") >= 0:
		paid.append(r.price("bag"))
		r.step(want({"buy": "bag"}))
		holds.append(r.carry())
	ok(holds == [25, 50, 100, 250, 500, 1000, 2500, 5000], "eight sizes: %s" % [holds])
	ok(paid == [500, 2000, 5000, 15000, 40000, 100000, 300000, 800000], "for %s cents" % [paid])
	var again := farm()
	again.from_save(r.to_save())
	ok(again.carry() == 5000 and again.level("bag") == 8, "and a save keeps it")
	part("ladder")

func machine() -> void:
	var r := out()
	r.owned = {"bag": 1}
	r._add_up()
	for n: int in [0, 1, 9, 10, 19, 25]:
		r.corn = n
		r.hopper = 0
		r.popping = 0
		r.popping_until = 0
		r.pos = beside(r, "machine")
		r.going = Vector2.ZERO
		r.step(want())
		ok(r.corn == n % 10 and r.hopper + r.popping * 10 == n - n % 10, "%d in the bag: %d go in and %d stay" % [n, n - n % 10, n % 10])
	part("machine")
