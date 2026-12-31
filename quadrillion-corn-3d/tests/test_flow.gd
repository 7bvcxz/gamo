extends "res://tests/kit.gd"
## What is seen and heard of corn, popcorn and money on their way through the hub (#281): src/view/flow.gd, goods.gd, hud.gd, sound.gd. The rules have moved
## all of it already. Here is asked that what is seen comes to the same, is never less than nothing nor more than there is, that it is over soon however
## much it is, and that nothing of it is ever in the rules' way.     tests/run.sh flow
const Flow := preload("res://src/view/flow.gd")
const FILE := "user://quadrillion-corn-3d_flow_test.json"
var main: Node = null

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	schedule()
	chain()
	storm()
	put_away()
	await scene()
	done("flow", ["schedule", "chain", "storm", "put_away", "scene"])

## One schedule for the eye, the numbers and the ear.
func schedule() -> void:
	for id: String in Flow.data()["legs"]:
		var most := 0
		var longest := 0
		var fell := false
		var whole := true
		var last := 0
		for count: int in [1, 2, 3, 7, 10, 12, 13, 25, 100, 500, 5000, 1000000]:
			var of: int = Flow.pieces(id, count)
			fell = fell or of < last
			last = of
			most = maxi(most, of)
			longest = maxi(longest, Flow.lasts(id, count))
			whole = whole and Flow.gone(id, of, -1) == 0 and Flow.gone(id, of, 0) >= 1 and Flow.come(id, of, Flow.lasts(id, count) - 1) < of and Flow.come(id, of, Flow.lasts(id, count)) == of
			for k in of:                           # the count and each piece's own time say the same
				var at: int = Flow.sets_out(id, k, of)
				whole = whole and Flow.gone(id, of, at) >= k + 1 and (at == 0 or Flow.gone(id, of, at - 1) <= k)
		ok(whole and not fell and most <= int(Flow.leg(id)["most"]) and most <= 48 and longest <= 105, "%s: every piece sets out and comes, once; %d at the most and over in %d ticks, however much it is" % [id, most, longest])
	ok(range(1, 13).all(func(n: int) -> bool: return Flow.pieces("load", n) == n and Flow.pieces("take", n) == n and Flow.pieces("sell", n) == n), "one is seen as one and twelve as twelve")
	ok(Flow.lasts("sell", 100) < Flow.lasts("load", 100) * 0.6 and Flow.lasts("sell", 100) < Flow.lasts("take", 100), "over the counter it goes much faster than into the machine")
	part("schedule")

## Everything the glass says, out of the rules and what is still on its way.
func seen(r: RefCounted) -> Dictionary:
	var s: Dictionary = Flow.still(r)
	return {"corn": r.corn + s["corn"], "popcorn": r.popcorn + s["popcorn"], "tray": r.tray + s["tray"], "cents": r.cents + s["cents"], "hopper": r.hopper + s["hopper"]}

## Three popcorn from the kettle to the purse, in a farm whose rings reach over each other: all of it is done in one tick, and seen one after the other.
func chain() -> void:
	var r := fresh()
	r.data["machine"]["zone_m"] = 40.0
	r.data["stall"]["zone_m"] = 40.0
	r.pos = beside(r, "machine")
	r.corn = 30
	r.owned = {"kettle": 0}
	r.data["machine"]["pots"] = 3
	var order: Array = []
	var bad := 0
	var least := 0
	var paid_at := -1
	var tick_of_the_sale := -1
	for i in 600:
		r.step(want())
		var s := seen(r)
		least = mini(least, [s["corn"], s["popcorn"], s["tray"], s["cents"]].min())
		bad += 1 if s["popcorn"] + s["tray"] > 3 or s["cents"] > r.cents else 0
		for w: Array in [["corn is less", s["corn"] < 30], ["it is in the tray", s["tray"] > 0], ["it is in the hand", s["popcorn"] > 0], ["money comes", s["cents"] > 0], ["all of it", s["cents"] == 3000]]:
			if w[1] and not order.has(w[0]):
				order.append(w[0])
		if r.sold == 3 and tick_of_the_sale < 0:
			tick_of_the_sale = r.tick
			ok(r.cents == 3000 and s["cents"] == 0 and r.popcorn == 0 and r.tray == 0, "in the tick in which it is done it is sold and paid; seen is none of it yet")
		if s["cents"] == 3000 and paid_at < 0:
			paid_at = r.tick
	ok(order == ["corn is less", "it is in the tray", "it is in the hand", "money comes", "all of it"], "it is seen to go its way: %s" % [order])
	ok(least >= 0 and bad == 0, "and never less than nothing, nor more than there is (%d, %d)" % [least, bad])
	ok(paid_at - tick_of_the_sale > 40 and paid_at - tick_of_the_sale < 180, "the last cent is seen %d ticks after it is had" % (paid_at - tick_of_the_sale))
	var after := seen(r)
	ok([after["corn"], after["popcorn"], after["tray"], after["cents"], after["hopper"]] == [r.corn, r.popcorn, r.tray, r.cents, r.hopper] and Flow.on(r).is_empty(), "then what is seen is what there is")
	part("chain")

## A large farm at work: loads, batches, visits and sales on top of each other, by the player and by the robot. The same farm that nobody looks at has the
## same corn, popcorn and money in every tick, and what is seen is never out of bounds.
func storm() -> void:
	var pair: Array = []
	var bounds := 0
	var most := 0
	var never_long := 0
	for looks: bool in [true, false]:
		var r := fresh(7)
		r.data["machine"]["pots"] = 16
		r.data["machine"]["ticks"] = 60
		var way := hash("storm")
		var log_of: Array = []
		for i in 3000:
			way = hash([way, i])
			if i % 37 == 0:
				r.pos = beside(r, ["machine", "stall"][(way >> 3) & 1])
			if i % 23 == 0:
				r.corn += [3, 10, 40, 900][(way >> 5) & 3]
			if i % 41 == 0:
				r.robot_pours([1, 7, 30, 120][(way >> 7) & 3])
			r.step(want())
			if looks:
				var s := seen(r)
				bounds += 1 if [s["corn"], s["popcorn"], s["tray"], s["cents"], s["hopper"]].min() < 0 or s["cents"] > r.cents else 0
				most = maxi(most, Flow.on(r).size())
				Flow.arrivals(r)
			log_of.append(hash([r.corn, r.popcorn, r.tray, r.hopper, r.cents, r.sold, r.made, r.popping_until]))
		if looks:
			var began := Time.get_ticks_usec()
			for i in 200:
				Flow.still(r)
				Flow.arrivals(r)
			print("  still and arrivals with %d legs: %.1f us" % [Flow.on(r).size(), (Time.get_ticks_usec() - began) / 200.0])
			r.hopper = 0
			r.popping = 0
			r.popping_until = 0
			for i in 400:
				r.pos = Vector3(0, 0, 500)
				r.step(want())
				never_long = i if not Flow.on(r).is_empty() else never_long
		pair.append(log_of)
	ok(pair[0] == pair[1], "whether anybody looks or not, every tick has the same corn, popcorn and money")
	ok(bounds == 0, "and what is seen of it is never less than nothing, and never money that is not there")
	ok(most <= Flow.KEPT and never_long < 300, "no more than %d on their way at once, and all over when everybody has gone" % most)
	part("storm")

## Put away in the middle of it: the save has all of it, and the farm that is read shows what it has, at once.
func put_away() -> void:
	var r := fresh()
	r.popcorn = 57
	r.corn = 40
	r.pos = beside(r, "stall")
	r.step(want())
	r.pos = beside(r, "machine")
	steps(r, 3)
	ok(r.cents == 57000 and seen(r)["cents"] < 57000 and seen(r)["corn"] > 0 and r.corn == 0, "a sale and a load are on their way")
	ok(Save.write(r.to_save(), FILE), "it is put away")
	var again := fresh()
	again.from_save(Save.read(FILE))
	var s := seen(again)
	ok(again.cents == 57000 and s["cents"] == 57000 and s["corn"] == again.corn and again.corn == 0 and again.hopper + again.popping * 10 == 40 and Flow.on(again).is_empty(), "and read: every cent and every corn is there, and seen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	part("put_away")

func ticks(n: int) -> void:
	var from: int = main.rules.tick
	for i in n * 20:
		if main.rules.tick - from >= n:
			return
		await physics_frame

## In the real scene: the numbers on the glass, the trough, the tray, and the ear.
func scene() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.world_open = true
	root.add_child(main)
	await ticks(3)
	var r: RefCounted = main.rules
	r.data["player"]["popcorn"] = 1000
	r.data["player"]["carry"] = 10000
	r.guide = r.asks.size()
	r.corn = 23
	r.pos = beside(r, "machine", 2.0)
	main.sound.played.clear()
	var steps_down: Array = []
	var trough := 0
	for i in 110:
		await ticks(1)
		if steps_down.is_empty() or steps_down[-1] != main.hud.corn_text.text:
			steps_down.append(main.hud.corn_text.text)
		trough = maxi(trough, main.view._goods.in_trough)
	ok(r.corn == 3 and steps_down.size() >= 12 and steps_down[-1] == "3", "twenty corn leave the bag one after another: %s" % [steps_down])
	ok(trough >= 8 and trough <= 20, "and lie in the trough until the kettle has them: %d at the most" % trough)
	var fed: int = main.sound.played.get("feed_1", 0) + main.sound.played.get("feed_2", 0) + main.sound.played.get("feed_3", 0)
	ok(fed >= 8 and fed <= 20 and not main.sound.played.has("load"), "each is heard as it comes: %d" % fed)
	main.set_paused(true)
	var held: String = main.hud.corn_text.text
	for i in 30:
		await physics_frame
	main.set_paused(false)
	ok(main.hud.corn_text.text == held, "a pause stops what is on its way, too")
	r.tray = 7
	r.pos = Vector3(0, 0, 0)
	r.popping_until = 0
	r.popping = 0
	r.hopper = 0
	await ticks(90)
	r.tray = 7
	await ticks(2)
	ok(main.view._goods.in_tray == 7 and main.view._goods._few.visible_instance_count == 7 and not main.view._goods._heap.visible, "seven popcorn in the tray are seven")
	r.tray = 400
	await ticks(2)
	ok(main.view._goods._heap.visible and main.view._goods._few.visible_instance_count == 0, "four hundred are a heap")
	r.tray = 0
	# a large sale
	r.popcorn = 1000
	r.cents = 0
	main.sound.played.clear()
	main.sound.felt = 0
	r.pos = beside(r, "stall", 2.0)
	var sums: Array = []
	var pieces := 0
	var took := 0
	var worst := 0.0
	for i in 130:
		await ticks(1)
		sums.append(main.hud.cash.text)
		worst = maxf(worst, main.sound.peak())
		pieces = maxi(pieces, main.view._goods._air["kernel"].visible_instance_count + main.view._goods._air["coin"].visible_instance_count)
		took = i if main.hud.cash.text != "$10,000" else took
	var climbs: Array = []
	for t: String in sums:
		if climbs.is_empty() or climbs[-1] != t:
			climbs.append(t)
	var runs := climbs.map(func(t: String) -> int: return int(t.replace("$", "").replace(",", "")))
	var sorted := runs.duplicate()
	sorted.sort()
	ok(r.cents == 1000000 and runs == sorted and runs.size() >= 12 and runs[0] == 0 and runs[-1] == 10000, "a thousand popcorn: the money is had at once and runs up to it in %d steps, never back: %s" % [runs.size(), runs.slice(0, 5)])
	ok(took < 80, "and is there %.1f seconds later" % (took / 60.0))
	ok(pieces <= 72, "no more than %d pieces are in the air" % pieces)
	var sounds: int = main.sound.played.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	ok(main.sound.played.get("sale", 0) == 1 and main.sound.played.get("coin", 0) >= 4 and sounds <= 40 and worst <= main.sound.most + 0.0001, "the till rings once, %d coins, %d sounds in all, and never over %.2f of full scale" % [main.sound.played.get("coin", 0), sounds, main.sound.most])
	# two sales close to each other are one sum
	r.cents = 0
	r.popcorn = 2
	await ticks(100)
	r.popcorn = 1
	await ticks(20)
	r.popcorn = 1
	await ticks(3)
	ok(main.hud.gain.text == "+$20", "two sales a third of a second apart are written as one: %s" % main.hud.gain.text)
	# whoever runs away in the middle of it has sold it
	await ticks(120)
	r.popcorn = 500
	await ticks(3)
	var had: int = r.cents
	r.pos = Vector3(0, 0, -30)
	await ticks(150)
	ok(r.cents == had and had == 504000 and main.hud.cash.text == "$5,040", "who leaves in the middle of a sale has all of it: %s" % main.hud.cash.text)
	main.queue_free()
	await create_timer(0.4).timeout
	part("scene")
