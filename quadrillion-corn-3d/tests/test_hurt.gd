extends "res://tests/kit.gd"
## Step 38 (#271): how much of its health a plant has left is seen on it, and stays seen. What the picture is given for every health there is, by the
## blows of every tool one after another and many at once; that a bag with no place changes neither the plant nor its picture; that near and far, after
## walking off and coming back, and after a save was read again, it says the same; and that all of it is a number for each plant and no node. The
## looks themselves are pictures: tests/play/hurt_frames.gd.
var main: Node = null
var r: RefCounted = null
var corn: Node3D = null

func _initialize() -> void:
	run.call_deferred()

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	root.add_child(main)
	await ticks(4)
	main.choose(1, true)
	await ticks(4)
	take()
	await every()
	await blows()
	await tools()
	await full()
	await distance()
	await again()
	await dense()
	main.queue_free()
	await create_timer(0.3).timeout
	done("hurt", ["every", "blows", "tools", "full", "distance", "again", "dense"])

func take() -> void:
	r = main.rules
	corn = main.view.corn

## FIXTURE: so much health for a plant, as if blows had left it.
func leave(id: int, hp: int) -> void:
	r.field.hp[id] = hp

func every() -> void:
	var row: Array = r.field.cells_of(r.field.starter())
	var said: Array = []
	for hp in range(100, 0, -1):
		leave(row[hp - 1], hp)
	main.view.resync()
	await ticks(2)
	for hp in range(100, 0, -1):
		said.append(corn.says(row[hp - 1]))
	var right := true
	var less := true
	for i in 100:
		right = right and said[i][0] == snappedf(i / 100.0, 0.001) and said[i][1] == said[i][0]
		less = less and (i == 0 or said[i][0] > said[i - 1][0])
	ok(right, "the picture says of every health from 100 to 1 what part of it is gone, and nothing swings")
	ok(less, "and of less health always more, with no two alike")
	ok(corn.drawn() == r.field.hp.size() - r.field.hp.count(0) and r.field.hp.count(0) == r.field.hp.size() - 62100, "none of them is missing from it, not the one with a hundredth left")
	ok(corn.harm(250) == 0.0 and corn.harm(0) == 1.0, "a health that no plant has does not turn the picture inside out")
	for id: int in row:
		leave(id, 100)
	main.view.resync()
	part("every")

func hit_with(tool: String, id: int, gap: float) -> void:
	if tool != "hand":
		r.tools[tool] = true
	r.hold(tool)
	stand_before(r, id, gap)
	r.pos.y = r.ground(r.place())
	corn.near(r.place(), true)                        # (it was put there, and did not walk: the squares around it are made at once)
	r.ready_at = 0
	r.step(want({"harvest": true}))
	main.view.show_tick()

func clear_before(id: int, rows_ := 4) -> void:       # FIXTURE: the ground before a plant, to stand on
	for dz in range(1, rows_ + 1):
		for dx in range(-3, 4):
			if r.field.cluster_of[id + dz * r.field.grid + dx] > 0:
				leave(id + dz * r.field.grid + dx, 0)
	r._count_up()

func whole(id: int) -> void:
	for dz in range(-6, 1):
		for dx in range(-6, 7):
			if r.field.cluster_of[id + dz * r.field.grid + dx] > 0:
				leave(id + dz * r.field.grid + dx, 100)
	r._count_up()
	main.view.resync()

func deep() -> int:                                    # a plant of the first big field with corn on all sides
	var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return int(c["size"]) == 5000)
	for id: int in r.field.cells_of(k):
		var all := true
		for dz in range(-7, 8):
			for dx in range(-7, 8):
				all = all and r.field.cluster_of[id + dz * r.field.grid + dx] == k + 1
		if all:
			return id
	return -1

## One after another, with every damage a tool can have: the picture has what is left, swings there from what was, and stands still a second later.
func blows() -> void:
	var id: int = deep()
	clear_before(id)
	for way: Array in [[40, 40, 40], [50, 50], [40, 50, 50], [90, 90], [100], [33, 33, 33, 33], [99, 1], [1, 99]]:
		whole(id)
		await ticks(1)
		var left := 100
		var good := true
		var saw: Array = []
		for damage: int in way:
			r.data["hand"]["damage"] = damage              # FIXTURE: what the upgrades of a farm would make of it
			var was: float = corn.harm(left)
			hit_with("hand", id, 1.0)
			left = maxi(0, left - damage)
			var now: Array = corn.says(id)
			saw.append(now.slice(0, 2))
			good = good and r.field.hp[id] == left and (now == [] if left == 0 else now[0] == snappedf(corn.harm(left), 0.001) and now[1] == snappedf(was, 0.001) and absf(now[2] - (r.tick % 512) / 512.0) < 0.002)
			for i in 58:
				r.step(want())
				main.view.show_tick()
			now = corn.says(id)
			good = good and (now == [] if left == 0 else now[0] == now[1] and now[0] == snappedf(corn.harm(left), 0.001))
		ok(good and left == 0, "blows of %s: %s, and still a second after each" % [way, saw])
	r.data["hand"]["damage"] = 40
	part("blows")

func tools() -> void:
	r.data["player"]["carry"] = 1000                    # FIXTURE: a bag for all that falls
	r.corn = 0
	var id: int = deep()
	clear_before(id, 6)
	for tool: String in ["hand", "rake", "vacuum"]:
		whole(id)
		var before: PackedByteArray = r.field.hp.duplicate()
		var seq: int = r.news.back()["seq"] if not r.news.is_empty() else 0
		hit_with(tool, id, 1.2)
		var struck: Array = range(r.field.hp.size()).filter(func(at: int) -> bool: return r.field.hp[at] != before[at])
		var said: Array = struck.map(func(at: int) -> Array: return corn.says(at).slice(0, 2))
		var all: bool = not struck.is_empty() and said.all(func(two: Array) -> bool: return two == [0.4, 0.0])
		ok(all and told(r, seq).count("hit") == struck.size(), "%s: all of the %d it struck at once say so in the same tick, and no other" % [tool, struck.size()])
		var others: Array = [id - 6, id + 6, id - 6 * r.field.grid]
		ok(others.all(func(at: int) -> bool: return corn.says(at)[0] == 0.0), "  and those beside them stand as they stood")
	whole(id)
	leave(id, 60)
	main.view.resync()
	r.tools["rocket"] = true
	r.hold("rocket")
	stand_before(r, id, 5.0)
	r.pos.y = r.ground(r.place())
	r.ready_at = 0
	var had: int = r.harvested
	r.step(want({"harvest": true}))
	for i in 90:
		main.view.show_tick()
		r.step(want())
	main.view.show_tick()
	for i in 30:
		main.view.show_tick()
	ok(r.harvested - had > 10 and corn.drawn() == r.field.hp.size() - r.field.hp.count(0), "rocket: %d fell at once, whatever they had left, and the picture is the field" % (r.harvested - had))
	ok(corn._fell.size() <= 256, "and what they fell from is kept for a few of them only (%d)" % corn._fell.size())
	r.data["player"]["carry"] = int(rows()["player"]["carry"])
	part("tools")

func full() -> void:
	var id: int = deep()
	r.hold("hand")
	whole(id)
	leave(id, 40)
	main.view.resync()
	r.corn = r.carry()
	var drawn: int = corn.drawn()
	var was: Array = corn.says(id)
	for i in 5:
		hit_with("hand", id, 1.0)
	ok(r.field.hp[id] == 40 and corn.says(id) == was and was[0] == 0.6 and corn.drawn() == drawn, "with a full bag the last blow does nothing: the plant keeps its health, its look and its place in the picture")
	leave(id, 100)
	main.view.resync()
	hit_with("hand", id, 1.0)
	ok(r.field.hp[id] == 100 and corn.says(id)[0] == 0.0 and corn.drawn() == drawn, "nor does any blow (#266): one that nobody struck looks like it")
	leave(id, 20)
	main.view.resync()
	ok(not r.cleared(r.field.cluster_of[id] - 1) and corn.says(id)[0] == 0.8, "one that the next blow would fell stands there broken over, and its field is not done")
	r.corn = r.carry() - 1
	var fallen: int = r.harvested
	hit_with("hand", id, 1.0)
	ok(r.field.hp[id] == 0 and corn.says(id) == [] and r.corn == r.carry() and r.harvested == fallen + 1, "with a place in the bag it falls, once")
	ok(corn._fell.get(id, -1.0) == 0.8, "and falls from the way it stood")
	part("full")

func far_off(id: int, metres: float) -> void:
	var at: Vector2 = r.field.centre(id) + Vector2(0, metres)
	r.pos = Vector3(at.x, 0, at.y)
	r.pos.y = r.ground(r.place())
	corn.near(r.place(), true)
	corn.refresh(true, r.tick)

## Near it is each plant's own, far away the block's; and it is the same after going and coming back, also of blows that fell while it was far.
func distance() -> void:
	var id: int = deep()
	whole(id)
	var g: int = r.field.grid
	id = id / g / 2 * 2 * g + id % g / 2 * 2          # the first of a block of four
	var some: Array = [id, id + 1, id + g, id + 2, id + 3]
	for i in 5:
		leave(some[i], [60, 20, 100, 50, 1][i])
	main.view.resync()
	far_off(id, 2.0)
	var near_by: Array = some.map(func(at: int) -> Array: return corn.says(at))
	ok(near_by.map(func(a: Array) -> float: return a[0]) == [0.4, 0.8, 0.0, 0.5, 0.99], "near by each has its own: %s" % [near_by.map(func(a: Array) -> float: return a[0])])
	far_off(id, 45.0)
	var block: Array = corn.says(id)
	var fresh_one: Array = corn.says(id - 4)
	ok(block.size() == 1 and block[0] > 0.1 and block[0] < 0.85 and fresh_one == [0.0], "far away its block has lost %.2f of its green, one that nobody struck none" % block[0])
	ok(corn.says(id + 2)[0] > block[0], "and one that lost more is drier")
	leave(id + g, 60)
	corn.struck(id + g, r.tick)
	corn.refresh(true, r.tick)
	ok(corn.says(id)[0] > block[0], "a blow that falls there while it is far is seen there")
	var then: float = corn.says(id)[0]
	r.tick += 60
	far_off(id, 2.0)
	ok(corn.says(id + g).slice(0, 2) == [0.4, 0.4] and corn.says(id) == near_by[0], "and after coming back each has its own again, and stands still")
	# struck near by, then left: the clumps were not written while they were not seen
	leave(id + g + 1, 20)
	corn.struck(id + g + 1, r.tick)
	corn.refresh(true, r.tick)
	far_off(id, 45.0)
	ok(corn.says(id)[0] > then, "one that was struck near by is seen from afar when the player has gone")
	far_off(id, 2.0)
	part("distance")

func again() -> void:
	var id: int = deep()
	whole(id)
	var some: Array = range(7).map(func(i: int) -> int: return id - i)
	for i in 7:
		leave(some[i], [100, 80, 60, 50, 40, 20, 10][i])
	stand_before(r, id, 1.5)
	r.pos.y = r.ground(r.place())
	main.view.resync()
	r.corn = 0
	hit_with("hand", id, 1.0)                         # the last thing before it is saved: it is still swinging then
	ok(corn.says(id).slice(0, 2) == [0.4, 0.0], "struck, and in the same tick left for the title")
	var before: Array = some.map(func(at: int) -> Array: return corn.says(at))
	main.to_title()
	await ticks(4)
	main.choose(1, false)
	await ticks(4)
	take()
	corn.near(r.place(), true)
	corn.refresh(true, r.tick)
	var after: Array = some.map(func(at: int) -> Array: return corn.says(at))
	ok(before.map(func(a: Array) -> float: return a[0]) == after.map(func(a: Array) -> float: return a[0]) and after.map(func(a: Array) -> float: return a[0]) == [0.4, 0.2, 0.4, 0.5, 0.6, 0.8, 0.9], "gone on with: every plant looks as it did (%s)" % [after.map(func(a: Array) -> float: return a[0])])
	ok(after.all(func(a: Array) -> bool: return a[0] == a[1]), "and none swings from a blow of before")
	part("again")

## All 62,100 of them hurt: no node more, and never more squares written in a tick than before.
func dense() -> void:
	var nodes: int = corn.get_child_count()
	for id in r.field.hp.size():
		if r.field.hp[id] > 0:
			leave(id, 1 + id * 37 % 99)
	main.view.resync()
	ok(corn.get_child_count() == nodes and corn.drawn() == r.field.hp.size() - r.field.hp.count(0), "every plant of the world hurt: %d nodes as before, none missing" % nodes)
	var struck: Array = r.field.cells_of(r.field.cluster_of[deep()] - 1).slice(0, 1500)
	for id: int in struck:
		corn.struck(id, r.tick)
	var waits: int = corn._old.size() + corn._old_big.size()
	var most := 0
	var turns := 0
	while corn._old.size() + corn._old_big.size() > 0 and turns < 400:
		var had: int = corn._old.size() + corn._old_big.size()
		corn.refresh(false, r.tick)
		most = maxi(most, had - corn._old.size() - corn._old_big.size())
		turns += 1
	ok(waits > 0 and most <= corn.WRITE_A_TICK and turns < 400, "1,500 struck in one tick: %d squares to write, at most %d of them in a tick" % [waits, most])
	part("dense")
