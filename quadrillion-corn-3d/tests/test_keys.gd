extends "res://tests/kit.gd"
## Step 25 (#258): keys. A field that is wholly cut is a point, once; points make keys at 2, then 3 more, then 3 more (DRAFT); a key opens the next
## gate, once. There is one ledger (the fields done, the gates opened) and everything else is counted from it. The world of regions is DEVELOPMENT:
## the published world of two rings has no keys, and that is asked here too.
const Plan := preload("res://src/world_plan.gd")

func plan_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))

func regions(luck_seed := 1, change := Callable()) -> RefCounted:
	return let_out(fresh(luck_seed, func(d: Dictionary) -> void:
		d["world"]["layout"] = "regions"
		d["world_plan"] = plan_data()
		d["world_plan"]["keys"]["need"] = [2, 3, 3]     # the prices these checks were written with (Step 25): what is asked here is how keys work, not what they cost today
		if change.is_valid():
			change.call(d)))      # (what is asked here is not about the enclosure a farm begins in: tests/test_pen.gd)

func place_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

## FIXTURE: all of a field but its last plant is cut by the test's hand; the last one is struck by the rules, as a player strikes it.
func nearly(r: RefCounted, id: String) -> int:
	var k := place_of(r, id)
	var cells: PackedInt32Array = r.field.cells_of(k)
	for i in cells.size() - 1:
		if r.field.hp[cells[i]] != 0:
			r.field.hp[cells[i]] = 0
			r.field.cut[k] += 1
	return cells[-1]

## The last plant of a field falls by the rules' own blow.
func finish(r: RefCounted, id: String) -> void:
	var last := nearly(r, id)
	if not r.open_land(last):                          # a field of a region that is locked cannot be cut (#259): the test that asks for it is wrong
		ok(false, "%s is in a region that is locked" % id)
		return
	while r.field.standing(last):
		r._blow(last, {"plant": last, "first": last, "of": 1, "by": "hand", "yaw": 0.0})

func state(r: RefCounted) -> Array:
	return [r.points(), r.keys_made(), r.keys_spent(), r.keys_held(), r.gauge()["have"], r.gauge()["need"]]

func kinds(r: RefCounted, since: int, of: Array) -> Array:
	return told(r, since).filter(func(k: String) -> bool: return k in of)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	the_plan()
	points_and_keys()
	together()
	the_gates()
	saves()
	old_farms()
	any_order()
	no_keys_in_the_rings()
	await on_the_glass()
	done("keys", ["the_plan", "points_and_keys", "together", "the_gates", "saves", "old_farms", "any_order", "no_keys_in_the_rings", "on_the_glass"])

func the_plan() -> void:
	var p := Plan.new()
	p.read(plan_data(), rows()["world"]["hub"])
	ok(p.key_needs() == [1, 2, 3] and p.gates.size() == 3, "the plan prices three keys for three gates: 1, 2 and 3 points (DRAFT of Step 31; Step 25 began with 2, 3, 3, and the checks below keep those)")
	ok(["f00", "f01", "f11", "f13"].all(func(id: String) -> bool: return p.key_points(id) == 1), "a field is one point whatever its size: the first of a hundred as the one of ten thousand")
	ok([p.points_within(0), p.points_within(1), p.points_within(2), p.points_within(3)] == [4, 7, 10, 14], "points that can be had with 0, 1, 2 and 3 gates open: 4, 7, 10, 14: more than the 1, 3 and 6 that are asked, so not every field has to be cut")
	ok(p.problems().is_empty(), "and the plan finds nothing wrong with its keys")
	var bad := plan_data()
	bad["keys"]["need"] = [2, 6, 1]                   # 8 points before the second gate, where 7 can be had
	bad["keys"]["none"] = ["f99"]
	var q := Plan.new()
	q.read(bad, rows()["world"]["hub"])
	var said := "; ".join(q.problems())
	ok(said.contains("gate g2 wants 8 points in all, and only 7 can be had") and said.contains("not there: f99"), "a plan whose second key waits for a field behind its own gate is told so (%s)" % said)
	bad = plan_data()
	bad["keys"]["need"] = [2, 3]
	q = Plan.new()
	q.read(bad, rows()["world"]["hub"])
	ok("; ".join(q.problems()).contains("2 are priced, and there are 3 gates"), "and one with a gate that no key opens")
	part("the_plan")

func points_and_keys() -> void:
	var r := regions()
	ok(r.keyed() and state(r) == [0, 0, 0, 0, 0, 2] and r.gauge()["nth"] == 1 and r.next_gate() == 0, "a new game: no point, no key, the first key at two")
	var last := nearly(r, "f00")
	ok(state(r) == [0, 0, 0, 0, 0, 2], "a field with one plant left is no point: 99 of 100 cut")
	var seq: int = r.news_count
	r._blow(last, {"plant": last, "first": last, "of": 1, "by": "hand", "yaw": 0.0})
	while r.field.standing(last):
		r._blow(last, {"plant": last, "first": last, "of": 1, "by": "hand", "yaw": 0.0})
	ok(state(r) == [1, 0, 0, 0, 1, 2] and kinds(r, seq, ["cleared", "point", "key"]) == ["cleared", "point"], "the first field's last plant falls: one point, 1/2, no key yet (the first field counts, DRAFT)")
	seq = r.news_count
	r._blow(last, {"plant": last, "first": last, "of": 1, "by": "hand", "yaw": 0.0})
	r._done(place_of(r, "f00"))
	ok(state(r) == [1, 0, 0, 0, 1, 2] and kinds(r, seq, ["cleared", "point", "key"]).is_empty(), "the last blow struck once more, and the field told done once more: nothing")
	seq = r.news_count
	finish(r, "f01")
	var key: Dictionary = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "key")[-1]
	ok(state(r) == [2, 1, 0, 1, 0, 3] and kinds(r, seq, ["point", "key"]) == ["point", "key"] and key["nth"] == 1 and key["gate"] == "g1" and key["keys"] == 1, "a field of 3,000 after it: exactly two points, and the key is there at once, with nothing to claim: 0/3 towards the next")
	ok(r.cents == 0 and r.gauge()["nth"] == 2, "a key is not money: none was paid")
	finish(r, "f03")
	finish(r, "f02")
	ok(state(r) == [4, 1, 0, 1, 2, 3], "all four fields of Homestead: 2/3 towards the second key, and still one key: there is no second in the first region")
	part("points_and_keys")

func together() -> void:
	# three fields fall in one tick (a rocket's blast over a corner would do it): the points are counted one by one and none is lost
	var r := regions()
	finish(r, "f00")
	finish(r, "f01")
	r.open_gate("g1")                                  # the Hills are open: a field of theirs can fall with two of Homestead
	var lasts: Array = ["f03", "f02", "f04"].map(func(id: String) -> int: return nearly(r, id))
	var seq: int = r.news_count
	for last: int in lasts:
		while r.field.standing(last):
			r._blow(last, {"plant": last, "first": lasts[0], "of": lasts.size(), "by": "rocket", "yaw": 0.0})
	ok(state(r) == [5, 2, 1, 1, 0, 3] and r.ledger["done"] == ["f00", "f01", "f03", "f02", "f04"], "three fields done in one tick, on top of two: five points, the second key (2 + 3), and nothing towards the third yet")
	ok(kinds(r, seq, ["point", "key"]) == ["point", "point", "point", "key"], "each is told in its turn: the key with the point that made it")
	var both := regions()
	var two: Array = ["f00", "f01", "f03"].map(func(id: String) -> int: return nearly(both, id))
	for last: int in two:
		while both.field.standing(last):
			both._blow(last, {"plant": last, "first": two[0], "of": two.size(), "by": "rocket", "yaw": 0.0})
	ok(state(both) == [3, 1, 0, 1, 1, 3], "three in one tick from nothing: the key at the second, and the third counts for the next key: 1/3")
	# every field of the world: three keys and no fourth
	r.open_gate("g2")
	for id: String in ["f08", "f12", "f05"]:
		finish(r, id)
	r.open_gate("g3")
	for c: Dictionary in r.field.clusters:
		if not r.cleared(place_of(r, c["id"])):
			finish(r, c["id"])
	ok(state(r) == [14, 3, 3, 0, 0, 0] and r.gauge()["nth"] == 0, "all fourteen fields: three keys, as many as there are gates, and the gauge is over: six points count for nothing, and nothing piles up")
	part("together")

func the_gates() -> void:
	var r := regions()
	ok(not r.open_gate("g1") and r.keys_spent() == 0, "without a key no gate opens")
	finish(r, "f00")
	finish(r, "f01")
	ok(not r.open_gate("g2") and not r.open_gate("g3") and not r.open_gate("nowhere") and state(r) == [2, 1, 0, 1, 0, 3], "with a key: not the second gate, nor the third, nor one that is not there. The key is kept")
	var seq: int = r.news_count
	ok(r.open_gate("g1") and state(r) == [2, 1, 1, 0, 0, 3] and r.gate_open("g1") and not r.gate_open("g2") and r.next_gate() == 1 and kinds(r, seq, ["gate"]) == ["gate"], "the first gate takes it: one key spent, none left, the gate is open")
	ok(not r.open_gate("g1") and state(r) == [2, 1, 1, 0, 0, 3], "opened once more: nothing, and no key is asked a second time")
	finish(r, "f03")
	finish(r, "f02")
	ok(r.keys_held() == 0 and not r.open_gate("g2"), "four points: no key for the second gate")
	finish(r, "f04")
	ok(r.keys_held() == 1 and r.open_gate("g2") and r.keys_held() == 0 and r.next_gate() == 2, "a fifth: the second key, and the second gate")
	for id: String in ["f08", "f12", "f05"]:
		finish(r, id)
	ok(r.open_gate("g3") and state(r) == [8, 3, 3, 0, 0, 0] and r.next_gate() == -1 and r.ledger["opened"] == ["g1", "g2", "g3"], "eight points: the third, and all gates are open: made 3, spent 3, held 0")
	for id: String in ["f09", "f13", "f06"]:
		finish(r, id)
	ok(state(r) == [11, 3, 3, 0, 0, 0] and not r.open_gate("g3"), "what is cut after that makes no key")
	part("the_gates")

func saves() -> void:
	var r := regions()
	for id: String in ["f00", "f03", "f01", "f02"]:
		finish(r, id)
	r.open_gate("g1")
	finish(r, "f04")
	var was := state(r)
	var s: Dictionary = Save.exact(Save.plain(r.to_save()))
	var b := regions(5)
	b.from_save(s)
	ok(state(b) == was and was == [5, 2, 1, 1, 0, 3] and b.ledger == r.ledger and b.gate_open("g1") and kinds(b, 0, ["point", "key", "gate"]).is_empty(), "saved and read: the same points, keys and gate, and nothing is told as if it had just happened")
	for i in 3:
		var again := regions(7 + i)
		again.from_save(Save.exact(Save.plain(b.to_save())))
		b = again
	ok(state(b) == was and b.ledger == r.ledger, "saved and read three more times: the same")
	ok(not b.open_gate("g1") and b.open_gate("g2") and state(b) == [5, 2, 2, 0, 0, 3], "the key that was kept opens the second gate after the reading, and only that")
	# a save that says more than is true
	var lie: Dictionary = s.duplicate(true)
	lie["ledger"] = {"done": ["f00", "f00", "f01", "f01", "f02", "f03", "f04", "f05", "f99", 7], "opened": ["g2", "g3"]}
	var c := regions()
	c.from_save(lie)
	ok(c.ledger["done"].count("f00") == 1 and c.ledger["done"].count("f01") == 1 and not "f99" in c.ledger["done"] and c.ledger["opened"].is_empty(), "a ledger with a field twice, a field that is not there and a gate open behind one that is shut: each field once, and no gate")
	var no: Dictionary = s.duplicate(true)
	no["ledger"] = "keys please"
	var d := regions()
	d.from_save(no)
	ok(state(d) == [5, 2, 0, 2, 0, 3], "a ledger that is no ledger: counted from the corn, with no gate open")
	# the price of a key is changed after the farm was saved: nothing that was opened is shut again
	var dear := regions(1, func(data: Dictionary) -> void: data["world_plan"]["keys"]["need"] = [4, 4, 4])
	dear.from_save(Save.exact(Save.plain(b.to_save())))
	ok(dear.ledger["opened"] == ["g1", "g2"] and dear.keys_made() == 1 and dear.keys_held() == 0 and dear.gauge() == {"have": 1, "need": 4, "nth": 2}, "the keys cost more today than when the farm was saved: both gates stay open, no key is owed, and the gauge goes on from the points there are")
	part("saves")

func old_farms() -> void:
	# a farm of the published world of two rings, which never had keys, comes to the world of regions
	var a := fresh(3)
	for id: String in ["f00", "f01", "f07", "f05", "f11", "f12"]:
		for c in a.field.cells_of(place_of(a, id)):
			a.field.hp[c] = 0
	a._regrow(a.field.hp)
	a._count_up()
	a.cleared_at = {"f07": 900, "f00": 100, "f01": 500, "f05": 1300}       # the last two fell before that was written down
	var saved: Dictionary = Save.exact(Save.plain(a.to_save()))
	ok(not a.keyed() and a.ledger == {"done": [], "opened": [], "crossed": []} and state(a) == [0, 0, 0, 0, 0, 0], "in the world of two rings there are no keys: six cleared fields are no point")
	var b := regions()
	b.from_save(saved)
	ok(b.carried == "rings" and state(b) == [6, 2, 0, 2, 1, 3] and kinds(b, 0, ["point", "key"]).is_empty(), "read in the world of regions: six points and two keys, counted once and without a show")
	ok(b.ledger["done"] == ["f11", "f12", "f00", "f01", "f07", "f05"], "in the order in which they fell, as far as the farm knows it (%s)" % [b.ledger["done"]])
	var c := regions()
	c.from_save(Save.exact(Save.plain(b.to_save())))
	c.from_save(Save.exact(Save.plain(c.to_save())))
	ok(state(c) == [6, 2, 0, 2, 1, 3] and c.ledger == b.ledger, "saved there and read twice more: the same six points, not twelve")
	ok(c.open_gate("g1") and c.open_gate("g2") and not c.open_gate("g3") and state(c) == [6, 2, 2, 0, 1, 3], "both keys open the first two gates; the third waits for two more fields")
	part("old_farms")

func any_order() -> void:
	# whatever a player cuts first of what can be reached, and whenever a key is spent, every gate is opened in the end
	var worst := 0
	var all_open := true
	for run in 300:
		var dice := RandomNumberGenerator.new()
		dice.seed = run + 1
		var r := regions()
		var chain: Array = r.plan.data["chain"]
		var done := 0
		while r.next_gate() >= 0:
			if r.keys_held() > 0 and (dice.randf() < 0.5 or done >= 14):
				r.open_gate(r.plan.gates[r.next_gate()]["id"])
				continue
			var can: Array = r.field.clusters.filter(func(c: Dictionary) -> bool: return chain.find(c["region"]) <= r.keys_spent() and not c["id"] in r.ledger["done"])
			if can.is_empty():
				if r.keys_held() == 0:
					break                               # nothing to cut and no key: stuck
				r.open_gate(r.plan.gates[r.next_gate()]["id"])
				continue
			var c: Dictionary = can[dice.randi() % can.size()]
			for cell in r.field.cells_of(place_of(r, c["id"])):      # FIXTURE: cut at once
				r.field.hp[cell] = 0
			r.field.cut[place_of(r, c["id"])] = int(c["size"])
			r._done(place_of(r, c["id"]))
			done += 1
		all_open = all_open and r.next_gate() == -1 and r.keys_held() == 0 and r.keys_made() == 3
		worst = maxi(worst, done)
	ok(all_open, "300 farms that cut what they can reach in any order and spend a key whenever they like: all three gates open in every one, and no key is left over")
	ok(worst <= 14 and worst >= 8, "the one that cut most before the last gate cut %d fields; eight are enough" % worst)
	part("any_order")

func no_keys_in_the_rings() -> void:
	var r := fresh()
	finish(r, "f00")
	finish(r, "f01")
	ok(not r.keyed() and state(r) == [0, 0, 0, 0, 0, 0] and r.next_gate() == -1 and not r.open_gate("g1") and kinds(r, 0, ["point", "key", "gate"]).is_empty() and r.ledger == {"done": [], "opened": [], "crossed": []}, "the published world: no key, no point, no gate, and nothing is told of them")
	var s: Dictionary = Save.exact(Save.plain(r.to_save()))
	s["ledger"] = {"done": ["f00", "f01"], "opened": ["g1"]}
	var b := fresh()
	b.from_save(s)
	ok(b.ledger == {"done": [], "opened": [], "crossed": []} and b.cleared(place_of(b, "f01")), "and a save that brings a ledger there has none")
	part("no_keys_in_the_rings")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

## The real scene, in the world of regions (DEVELOPMENT): where the gauge and the keys are on three shapes of glass, with thumbs and without, with
## the most that can stand beside them: a long sum of money, all three sums of what is given for good, the first run's panel and a field's own bonus.
func on_the_glass() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                       # FIXTURE: straight into the game
	main.world_layout = "regions"
	main.world_open = true
	main.luck_seed = 3
	root.add_child(main)
	await ticks(4)
	var r: RefCounted = main.rules
	r.plan.data["keys"]["need"] = [2, 3, 3]          # FIXTURE: the prices of Step 25, which the numbers below were written with
	var k: Control = main.hud.keys
	await ticks(2)
	ok(r.keyed() and k.visible and k.box.size.x > 60.0 and k.held_box == Rect2() and k.state()["have"] == 0 and k.state()["need"] == 2, "a new game in the world of regions: the gauge is on the glass at 0/2, and no key beside it")
	r.pos = Vector3(float(r.field.clusters[-1]["x"]), 0, float(r.field.clusters[-1]["z"]))      # in the first field: its own bonus is written
	finish(r, "f00")
	await ticks(2)
	ok(k.state()["have"] == 1 and not k.showing, "the first field done: 1/2")
	finish(r, "f01")
	await ticks(2)
	var s: Dictionary = k.state()
	ok(r.keys_held() == 1 and s["full"] and s["have"] == 2 and s["need"] == 2 and s["held"] == 0 and not k.showing, "the second: the rules have the key at once; the glass shows the gauge full, 2/2, while the field's feast is on, and no key in the pocket yet")
	await ticks(k.WAITS + 30)
	s = k.state()
	ok(k.showing and s["held"] == 0 and s["have"] == 0 and s["need"] == 3 and k.held_box.size.x > 0.0, "%d ticks on, the key is in the middle of the glass: the gauge has begun the next, 0/3" % (k.WAITS + 30))
	await ticks(k.LANDS)
	s = k.state()
	ok(not k.showing and s["held"] == 1 and k.held_box.size.x > 40.0, "and %d ticks after that it is in the pocket: one key, with nothing pressed for it" % k.LANDS)
	ok(main.view.gate_spot() != null and Vector2(main.view.gate_spot().x, main.view.gate_spot().z).distance_to(r.plan.gate_place(r.plan.gates[0])["at"]) < 0.01 and main.view.fences._gates[0]["glows"].visible, "with the key in the pocket the lock of the first gate shines, and the arrow at the rim knows the way")
	finish(r, "f03")                                   # three sums given for good
	finish(r, "f02")
	r.cents = 99999999999900
	r.guide = 2
	main.touch.visible = true                          # FIXTURE: thumbs on the glass
	var over := ""
	var widest := 0.0
	var moved := 0
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1560, 720), Vector2i(1280, 960), Vector2i(844, 390)]:
		for thumbs: bool in [true, false]:
			for cents: int in [0, 999999900, 99999999900, 99999999999900]:      # $0, $9,999,999, $999.99M, $999.99B: the money's row is as long as it gets
				root.size = size
				main.touch.visible = thumbs
				r.cents = cents
				await ticks(5)
				var t: Control = main.touch
				var glass := Rect2(Vector2.ZERO, main.hud.size)
				var row: Rect2 = main.hud.bonuses.row_box
				widest = maxf(widest, main.hud.purse.size.x)
				moved += 1 if absf(row.get_center().x - glass.size.x * 0.5) > 1.0 else 0
				var others: Array = [main.hud.purse.get_rect(), main.hud.upgrade.get_rect(), main.hud.guide.box, main.hud.bonuses.here_box, row, main.hud.field_box.get_rect(), main.hud.bags.get_rect(), main.hud.bar.get_rect()]
				if thumbs:
					others.append_array([t._stop.get_rect(), t._hand.get_rect(), t._jump.get_rect(), t._base.get_rect()])
				for mine: Rect2 in [k.box, k.held_box]:
					if mine.size.x < 40.0 or not glass.encloses(mine) or others.any(func(o: Rect2) -> bool: return o.size.x > 0.0 and o.intersects(mine)):
						over += " %s %s $%d %s" % [size, "thumbs" if thumbs else "mouse", cents / 100, mine]
				if k.box.intersects(k.held_box) or absf(k.box.end.x - (main.hud.purse.position.x - 22.0)) > 0.5 or row.position.x < main.hud.field_box.get_rect().end.x:
					over += " %s $%d apart" % [size, cents / 100]
	ok(over == "", "on four glasses, with thumbs and with a mouse, with $999 billions and all three sums given for good: the gauge and the key are beside the money and on nothing: not the money, the upgrade button, the first run's panel, what the field gives, what is given for good, the pause button, the thumbs' buttons, the bags or the tools%s" % over)
	ok(main.hud.bonuses.row_box.size.x > 300.0 and widest > 150.0 and moved > 0, "the row of what is given for good is there, all three sums of it; the longest money is %d wide, and on %d of the 32 glasses the row has moved to the left to make room" % [widest, moved])
	root.size = Vector2i(1280, 720)
	r.cents = 5000
	r._tell("sold", {"count": 10, "cents": 2500})      # FIXTURE: a sale, so that what it brought is written beside the money
	await ticks(20)
	var gain: Rect2 = main.hud.gain.get_rect()
	ok(main.hud.gain.visible and gain.size.x > 20.0 and not gain.intersects(k.box) and not gain.intersects(k.held_box) and gain.end.x <= k.left(), "what a sale brought is written to the left of the keys, and not on them (%s, the keys from %d)" % [gain, k.left()])
	await ticks(100)
	r.open_gate("g1")
	await ticks(3)
	ok(k.held_box == Rect2() and k.box.size.x > 60.0 and k.state()["have"] == 2 and k.state()["need"] == 3 and main.view.fences._gates.all(func(g: Dictionary) -> bool: return not g["glows"].visible), "the key spent on the first gate: no key on the glass, no lock that shines, the gauge at 2/3")
	main.save()
	main.new_game(false)
	await ticks(3)
	r = main.rules
	r.plan.data["keys"]["need"] = [2, 3, 3]
	await ticks(2)
	ok(r.gate_open("g1") and r.points() == 4 and main.hud.keys.state()["have"] == 2 and not main.hud.keys.showing and main.hud.keys.held_box == Rect2(), "the game saved and read again: the same, and no key is shown as if it had just been made")
	main.world_layout = "rings"
	main.new_game(true)
	await ticks(3)
	ok(not main.rules.keyed() and not main.hud.keys.visible and main.hud.keys.box == Rect2() and main.view.gate_spot() == null, "in the published world of two rings nothing of keys is on the glass")
	main.queue_free()
	await create_timer(0.3).timeout
	part("on_the_glass")
