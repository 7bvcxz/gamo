extends "res://tests/kit.gd"
## Step 33 (#266): what the bag holds. (Since #279 it binds the hand and the vacuum only: a rake and a rocket let the corn fall, tests/test_drops.gd.)
## That no more goes in than it holds, whatever strikes and however many at once; which plants of a wide strike
## are taken when not all fit; that those that are not taken lose nothing; that a full bag says so once and wastes nothing; that every corn that was
## cut is somewhere; what the upgrades make of it; and that a farm from before there was a limit loses nothing.

const PARTS := ["one", "near", "wounded", "last", "books", "over", "ladder", "machine"]

func _init() -> void:
	one()
	near()
	wounded()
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
	var ready: int = r.ready_at
	steps(r, 300, {"harvest": true})
	ok(r.aimed() == next and r.field.hp[next] == 100 and r.corn == 10 and r.harvested == 10, "with a full bag a plant that is struck for five seconds loses nothing, and nothing is counted")
	ok(told(r, since).count("no_room") == 1 and told(r, since).count("hit") == 0 and r.ready_at == ready, "it says so once while the button is held, no blow is told, and the hand stays ready")
	steps(r, 5)
	steps(r, 60, {"harvest": true})
	ok(told(r, since).count("no_room") == 2, "and once more for a new press")
	r.corn = 9
	steps(r, 200, {"harvest": true})
	ok(r.field.hp[next] == 0 and r.corn == 10, "with room for one the same held button takes one")
	ok(told(r, since).count("full") == 1, "and says again that it is full, once")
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
	var take: Array = r.fitting(all, r.cell_of(mid), r.value("vacuum.damage"))
	var order: Array = all.duplicate()
	var g: int = r.field.grid
	var far := func(id: int) -> int: return (id % g - mid % g) * (id % g - mid % g) + (id / g - mid / g) * (id / g - mid / g)
	order.sort_custom(func(a: int, b: int) -> bool: return far.call(a) < far.call(b) or (far.call(a) == far.call(b) and a < b))
	ok(all.size() > 14 and take == order.slice(0, 7) and take[0] == mid, "of %d plants before a vacuum the seven nearest to the one it is held at are taken with seven places left: of two as near the smaller number" % all.size())
	all.reverse()
	ok(r.fitting(all, r.cell_of(mid), r.value("vacuum.damage")) == take, "whatever the order in which they were found")
	r.ready_at = 0
	var since: int = r.news_count
	steps(r, 90, {"harvest": true})
	var gone: Array = range(hp.size()).filter(func(id: int) -> bool: return hp[id] > 0 and r.field.hp[id] == 0)
	take.sort()
	ok(gone == take and r.corn == 10 and r.harvested == 7, "held there for a second and a half it takes exactly those, and the bag holds ten")
	ok(range(hp.size()).all(func(id: int) -> bool: return r.field.hp[id] == hp[id] or r.field.hp[id] == 0), "and no other plant has lost anything")
	var cut: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "harvested")
	ok(cut.size() == 7 and cut.all(func(n: Dictionary) -> bool: return int(n["of"]) == 7) and told(r, since).count("full") == 1, "what is told of it is what happened: seven, and that it is full, once")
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
	var kept: int = all.filter(func(id: int) -> bool: return r.field.hp[id] == hp[id] and hp[id] == dmg).size()
	var less: int = all.filter(func(id: int) -> bool: return hp[id] == 100 and r.field.hp[id] == 100 - dmg).size()
	ok(all.size() >= 6 and fell == 2 and r.corn == 10, "two places left: two of those that would fall do")
	ok(kept == (all.size() + 1) / 2 - 2, "the others of them stand with the health they had (%d)" % kept)
	ok(less == all.size() / 2, "and those that do not fall yet are worn down as always (%d of %d)" % [less, all.size() / 2])
	part("wounded")

## The last plants of a field, with too little room: it is not done until the last is really cut, and then once.
func last() -> void:
	var r := farm()
	var k: int = r.pen_field()
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in cells.size() - 3:
		r.field.hit(cells[i], 100)
	r.corn = 8
	for i in range(cells.size() - 3, cells.size()):
		stand_before(r, cells[i])
		steps(r, 260, {"harvest": true})
		steps(r, 2)
	ok(r.corn == 10 and not r.cleared(k) and not r.pen_key() and r.keys_made() == 0 and r.lasting.is_empty(), "with one plant for which there was no place the field is not done: no key, no point, no lasting gift")
	r.corn = 0
	steps(r, 260, {"harvest": true})
	ok(r.cleared(k) and r.pen_key() and r.keys_made() == 1 and told(r).count("cleared") == 1, "and with a place it is, once")
	part("last")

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
	steps(r, 120, {"harvest": true})
	ok(r.corn == 937 and r.field.hp[id] == 100, "nothing is added to it")
	var twice := farm()
	twice.from_save(r.to_save())
	ok(twice.corn == 937, "nor lost by a second save")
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
