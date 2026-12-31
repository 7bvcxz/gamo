extends "res://tests/kit.gd"
## Step 51 (#284): the delivery robot. FIXTURES: a farm whose enclosure was opened long ago, money, popcorn in the tray and corn that is cut are given here.
## A farm that comes to it from nothing: PORTER=1 tests/play.sh session.
const PARTS := ["it_comes", "a_round", "accounts", "who_is_first", "in_its_way", "corn_in_its_way", "nothing_to_do", "told_to_rest", "where_the_player_is", "the_pipe", "upgrades", "kept", "broken_saves"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for p: String in PARTS:
		call(p)
		part(p)
	done("porter", PARTS)

## `corn`: whether the first field, which lies between the machine and the stall, still stands.
func farm(corn := false) -> RefCounted:
	var r: RefCounted = let_out(fresh(1, func(d: Dictionary) -> void:
		regions_world(d)
		d["player"]["popcorn"] = 3))
	if not corn:
		for c: int in r.field.cells_of(r.field.starter()):
			if r.field.hp[c] > 0:
				r.field.hp[c] = 0
				r.field.cut[r.field.starter()] += 1
	r.found = ["f00"]
	r.pos = Vector3(0.4, 0.0, 9.0)
	return r

func with_porter(tray := 0, corn := false) -> RefCounted:
	var r := farm(corn)
	r.own_robot()
	r.bot.rests = true
	r.own_porter()
	r.tray = tray
	r.made = tray
	return r

## Popcorn is made by the machine and by nobody else, and each is in the tray, in a hand, in the bucket, or was sold for the stall's price.
func balance(r: RefCounted) -> int:
	return r.tray + r.popcorn + (r.porter_bot.cargo if r.porter_bot != null else 0) + r.sold - r.made

## What must hold in every tick.
class Watch:
	var was := Vector2.INF
	var wrong: Array = []
	var far := 0.0
	func look(r: RefCounted) -> void:
		var b: RefCounted = r.porter_bot
		if was != Vector2.INF:
			far += b.at.distance_to(was)
			if b.at.distance_to(was) > r.value("porter.speed_cm") / 100.0 / 60.0 + 0.0001:
				wrong.append("%d: %.2f m in a tick" % [r.tick, b.at.distance_to(was)])
		was = b.at
		if r.field.hp[r.field.at(b.at)] > 0:
			wrong.append("%d: it stands in corn" % r.tick)
		if r.solids.any(func(s: Rect2) -> bool: return s.grow(0.2).has_point(b.at)):
			wrong.append("%d: it stands in something solid" % r.tick)
		if b.cargo < 0 or b.cargo > r.value("porter.carry") or r.tray < 0:
			wrong.append("%d: %d in its bucket, %d in the tray" % [r.tick, b.cargo, r.tray])

func until(r: RefCounted, what: Callable, watch: Watch = null, most := 6000) -> int:
	for i in most:
		if what.call():
			return i
		r.step(want())
		if watch != null:
			watch.look(r)
	return -1

func it_comes() -> void:
	var r := farm()
	r.cents = 200000
	r.pos = Vector3(r.porter_at().x, 0.0, r.porter_at().y + 1.6)
	r.yaw = 0.0
	ok(not r.porter_here() and not r.porter_offered() and r.robot_for_sale() == "", "without the first robot nothing of the second is there, for whatever money")
	r.step(want({"harvest": true}))
	r.step(want())
	ok(not r.porter and r.cents == 200000, "and a press there buys nothing")
	ok(not r.shown("bucket") and not r.can_buy("bucket"), "nor is there anything of its branch")
	r.own_robot()
	ok(r.porter_here() and r.robot_for_sale() == "porter", "with the first it has come, and is offered to who stands before it")
	ok(not r.shown("bucket") and r.shown("crate"), "its branch grows when it is bought, not before")
	r.yaw = PI
	ok(r.robot_for_sale() == "", "and not to who has it behind them")
	r.yaw = 0.0
	r.cents = 74999
	r.step(want({"harvest": true}))
	ok(not r.porter and r.cents == 74999 and told(r).back() == "refused" and r.news.back()["id"] == "porter", "a cent is missing: refused, and nothing is taken")
	r.step(want())
	r.cents = 75000
	r.step(want({"harvest": true}))
	ok(r.porter and r.porter_bot != null and r.cents == 0 and r.news.any(func(n: Dictionary) -> bool: return n["kind"] == "got" and n["id"] == "porter"), "$750 and it is the player's")
	steps(r, 30, {"harvest": true})
	ok(r.cents == 0 and r.robot_for_sale() == "", "once")
	ok(r.shown("bucket") and not r.shown("rollers"), "now its branch is there, from its root on")
	var free := farm()
	free.data["policy"]["free_tools"] = true
	free.own_robot()
	free.cents = 0
	free.pos = Vector3(free.porter_at().x, 0.0, free.porter_at().y + 1.6)
	free.step(want({"harvest": true}))
	ok(not free.porter, "where the tools cost nothing it costs what it costs")
	var shut := fresh(1, regions_world)
	shut.own_robot()
	ok(shut.penned() and not shut.porter_offered(), "and in the enclosure of a new farm nobody is offered one")

func a_round() -> void:
	var r := with_porter(7)
	var b: RefCounted = r.porter_bot
	var w := Watch.new()
	var out := until(r, func() -> bool: return b.there and b.goal == "tray" and b.cargo > 0, w)
	ok(out > 0 and b.cargo == 5 and r.tray == 2, "it wakes, drives to the machine and takes what goes into its bucket: 5 of 7 (tick %d)" % out)
	ok(r.cents == 0 and r.sold == 0, "nothing is sold by that")
	var on_the_way := until(r, func() -> bool: return b.goal == "stall" and not b.there, w)
	ok(on_the_way >= 5 * r.value("porter.ticks") - 1, "it takes its time for each of them (%d ticks)" % on_the_way)
	var road := until(r, func() -> bool: return r.sold > 0, w)
	ok(road > 200 and r.sold == 5 and r.cents == 5000 and b.cargo == 0, "%d ticks later they are sold over the counter, at the stall's price" % road)
	ok(r.at_building("stall") == false and Vector2(b.at.x - 6.4, b.at.y + 5.4).length() < 2.8, "by the robot, which stands there; the player is somewhere else")
	until(r, func() -> bool: return r.sold == 7, w)
	ok(r.sold == 7 and r.cents == 7000 and b.trips == 2 and b.carried == 7 and b.earned == 7000, "then it brings the other two")
	until(r, func() -> bool: return b.goal == "home" and b.there and b.doing(r) == "idle", w)
	ok(b.at.distance_to(r.porter_at()) < 0.01, "and with nothing more to bring it goes to its place")
	ok(w.wrong.is_empty() and w.far > 40.0, "all of it on its wheels: %.0f m, never faster than it can and through nothing %s" % [w.far, w.wrong.slice(0, 3)])

## Ten minutes in which the player runs about, brings corn, takes popcorn, sells and tells it to rest: after every tick all is accounted for.
func accounts() -> void:
	for dice_seed in [1, 2, 3]:
		var dice := RandomNumberGenerator.new()
		dice.seed = dice_seed
		var r := with_porter(4)
		var b: RefCounted = r.porter_bot
		var w := Watch.new()
		var wrong := ""
		var places := [Vector2(-5.4, -3.4), Vector2(-7.0, -3.2), Vector2(5.8, -3.4), Vector2(4.0, -5.2), Vector2(0.0, -4.4), Vector2(-5.2, -1.0)]
		var stood_by := 0
		for i in 36000:
			if i % 240 == 0:
				var p: Vector2 = places[dice.randi_range(0, places.size() - 1)]
				r.pos = Vector3(p.x, 0.0, p.y)
				r.corn += dice.randi_range(0, 40)
			var way := Vector2.from_angle(dice.randf() * TAU) if dice.randf() < 0.3 else Vector2.ZERO
			r.step(want({"move": way, "rest_porter": dice.randi_range(0, 900) == 0}))
			stood_by += int(b.yields > 0)
			w.look(r)
			if balance(r) != 0 or r.cents != r.sold * 1000:
				wrong = "tick %d: %d too many, $%d for %d" % [r.tick, balance(r), r.cents / 100, r.sold]
				break
		ok(wrong == "" and w.wrong.is_empty() and b.carried > 40 and r.sold > b.carried and stood_by > 60, "farm %d: %d made, %d sold, %d of them by the robot, which waited for somebody in %d ticks; never one too many or too few %s %s" % [dice_seed, r.made, r.sold, b.carried, stood_by, wrong, w.wrong.slice(0, 3)])

func who_is_first() -> void:
	var r := with_porter(0)
	var b: RefCounted = r.porter_bot
	r.hopper = 1000
	r.pos = Vector3(-5.8, 0.0, -3.6)
	until(r, func() -> bool: return b.there and b.goal == "tray")
	until(r, func() -> bool: return r.made == 1)
	ok(r.popcorn == 1 and b.cargo == 0, "both stand at the tray as one popcorn comes out: the player has it")
	r.tray = 4
	r.made += 4
	r.step(want())
	ok(r.popcorn == 3 and b.cargo == 2 and r.tray == 0, "of four the player takes the two that go into a full hand of three, and the robot has the rest, in that tick")
	r.tray = 1
	r.made += 1
	steps(r, 60)
	ok(r.popcorn == 3 and b.cargo == 3, "with the player's hands full it is all for the robot")
	ok(balance(r) == 0, "and none is there twice")
	# both at the counter
	var s := with_porter(5)
	var c: RefCounted = s.porter_bot
	until(s, func() -> bool: return c.goal == "stall" and c.at.distance_to(c._place(s)) < 0.3)
	s.pos = Vector3(6.4, 0.0, -3.4)
	s.popcorn = 2
	s.made += 2
	until(s, func() -> bool: return s.sold == 7, null, 200)
	ok(s.sold == 7 and s.cents == 7000 and balance(s) == 0, "both sell at the counter, each what they had")

func in_its_way() -> void:
	# on the line it drives
	var r := with_porter(5)
	var b: RefCounted = r.porter_bot
	var w := Watch.new()
	until(r, func() -> bool: return b.goal == "stall" and b.at.x > -3.0, w)
	var way := Vector2(-sin(b.yaw), -cos(b.yaw))
	var stands: Vector2 = b.at + way * 1.6
	r.pos = Vector3(stands.x, 0.0, stands.y)
	steps(r, 12)
	ok(b.doing(r) == "blocked" and b.moved == 0.0, "somebody stands in its way: it stops")
	var nearest := INF
	var took := 0
	while r.sold == 0 and took < 1500:
		r.step(want())
		w.look(r)
		nearest = minf(nearest, b.at.distance_to(r.place()))
		took += 1
	ok(r.sold == 5 and nearest > 0.6 and took < 420, "and goes round them after a moment: never nearer than %.2f m, sold after %d ticks %s" % [nearest, took, w.wrong.slice(0, 3)])
	# in the place it goes to
	r = with_porter(5)
	b = r.porter_bot
	until(r, func() -> bool: return b.goal == "stall" and b.at.x > 0.0)
	var meant: Vector2 = b._place(r)
	r.pos = Vector3(meant.x, 0.0, meant.y)
	took = until(r, func() -> bool: return r.sold == 5, null, 1500)
	ok(took > 0 and took < 600 and b._place(r) != meant, "who stands where it sells is left there: it sells beside them (%d ticks)" % took)
	# shut in from all sides, as no player can: it goes on after its patience
	r = with_porter(5)
	b = r.porter_bot
	until(r, func() -> bool: return b.goal == "stall" and b.at.x > -3.0)
	took = 0
	while r.sold == 0 and took < 6000:
		way = Vector2(-sin(b.yaw), -cos(b.yaw))
		var there: Vector2 = b.at + way * 0.9
		r.pos = Vector3(there.x, 0.0, there.y)
		r.step(want())
		took += 1
	ok(r.sold == 5, "and who walks backwards before it all the way cannot keep it from the stall (%d ticks)" % took)
	# the other robot
	r = with_porter(5)
	b = r.porter_bot
	until(r, func() -> bool: return b.goal == "stall" and b.at.x > -3.0)
	r.bot.at = b.at + Vector2(-sin(b.yaw), -cos(b.yaw)) * 1.5
	nearest = INF
	took = 0
	while r.sold == 0 and took < 1500:
		r.step(want())
		nearest = minf(nearest, b.at.distance_to(r.bot.at))
		took += 1
	ok(r.sold == 5 and nearest > 0.6, "it goes round the harvest robot in the same way (%.2f m)" % nearest)

## A farm from before the enclosure may have its first robot while the first field still stands between the machine and the stall.
func corn_in_its_way() -> void:
	var r := with_porter(5, true)
	var b: RefCounted = r.porter_bot
	var w := Watch.new()
	until(r, func() -> bool: return r.sold == 5, w)
	ok(r.sold == 5 and w.wrong.is_empty(), "with a field between the machine and the stall it goes round it: %.0f m %s" % [w.far, w.wrong.slice(0, 3)])
	for c: int in r.field.cells_of(r.field.starter()):
		if r.field.hp[c] > 0:
			r.field.hit(c, 1000)
			r._fallen(c)
	until(r, func() -> bool: return b.goal == "home" and b.there, w)
	var before := w.far
	r.tray = 5
	r.made += 5
	until(r, func() -> bool: return r.sold == 10, w)
	ok(r.sold == 10 and w.far - before < before - 1.0, "and when that is cut, across it: %.0f m" % (w.far - before))
	r = with_porter(5, true)
	b = r.porter_bot
	until(r, func() -> bool: return b.goal == "stall" and not b.there)
	steps(r, 60)
	for c: int in r.field.cells_of(r.field.starter()):
		r.field.hit(c, 1000)
		r._fallen(c)
	ok(until(r, func() -> bool: return r.sold == 5) > 0, "a field that falls while it is on its way round it does not stop it")

func nothing_to_do() -> void:
	var r := with_porter(0)
	var b: RefCounted = r.porter_bot
	steps(r, 600)
	ok(b.doing(r) == "idle" and b.driven == 0.0, "with an empty machine it stays in its place")
	r.hopper = 5
	steps(r, 300)
	ok(b.driven == 0.0, "and with less than a batch in it, which will not be popped")
	r.hopper = 10
	until(r, func() -> bool: return b.goal == "tray" and b.there)
	ok(b.cargo == 0 and r.made <= 1, "it is there before the first popcorn is")
	ok(until(r, func() -> bool: return r.sold == 1) > 0, "and a single one is brought too, when no more is coming")
	r = with_porter(1)
	b = r.porter_bot
	r.hopper = 100000
	r.pos = Vector3(-5.6, 0.0, -3.0)
	until(r, func() -> bool: return b.cargo >= 1 or r.popcorn >= 3)
	var left := false
	for i in 4000:
		r.popcorn = 0                                # somebody who carries off every one that comes
		r.made = r.tray + r.sold + b.cargo
		r.step(want())
		left = left or (b.goal == "stall" and b.cargo > 0)
	ok(left or b.cargo == 0, "with somebody who takes every new one it does not wait for ever with what it has")

func told_to_rest() -> void:
	var r := with_porter(5)
	var b: RefCounted = r.porter_bot
	until(r, func() -> bool: return b.goal == "stall" and b.at.x > -2.0)
	r.step(want({"rest_porter": true}))
	var at: Vector2 = b.at
	steps(r, 600)
	ok(b.rests and b.at == at and b.cargo == 5 and b.doing(r) == "rests" and r.sold == 0, "told to rest it stands where it is, with what it has")
	ok(r.bot.rests, "the first robot is told by itself")
	r.step(want({"rest": true}))
	ok(not r.bot.rests and b.rests, "and so is this one")
	r.step(want({"rest_porter": true}))
	ok(until(r, func() -> bool: return r.sold == 5) > 0, "told to go on it brings it to the stall")

## What a field that still stands gives counts where the player stands, for the player: what somebody else sells at the stall meanwhile is paid the same.
func where_the_player_is() -> void:
	var got: Array = []
	for inside: bool in [false, true]:
		var r := with_porter(5)
		var k: int = range(r.field.clusters.size()).filter(func(i: int) -> bool: return not r.cleared(i))[0]
		r.gifts_now[k]["stat"] = "price"                # FIXTURE: this field gives Sale Price, much of it
		r.gifts_now[k]["bp"] = 3000
		var here: Vector2 = r.place()
		if inside:
			var cells: PackedInt32Array = r.field.cells_of(k)
			var id: int = cells[cells.size() / 2]
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					r.field.hp[id + dz * r.field.grid + dx] = 0
			here = r.field.centre(id)
		r.pos = Vector3(here.x, r.ground(here), here.y)
		var sold: int = until(r, func() -> bool: return r.sold == 5)
		ok(sold > 0 and (r.local("price") == 3000) == inside, "sold while the player is %s" % ["in that field" if inside else "in the yard"])
		got.append(r.cents)
	ok(got[0] == got[1] and got[0] == 5000, "five popcorn for %s cents either way" % [got])

## Corn that nobody touches becomes money: harvest robot, machine, delivery robot, stall. And how many ways that saves the player.
func the_pipe() -> void:
	var r := with_porter(0)
	r.found = ["f00", "f01"]
	r.bot.rests = false
	var b: RefCounted = r.porter_bot
	var w := Watch.new()
	for i in 18000:
		r.step(want())
		w.look(r)
	ok(r.sold >= 12 and b.trips > 3 and r.popcorn == 0 and balance(r) == 0 and r.cents == r.sold * 1000, "in five minutes %d corn were cut, %d popcorn made and %d sold for $%d in %d trips, and the player stood before the house" % [r.bot.cut, r.made, r.sold, r.cents / 100, b.trips])
	ok(r.bot.cut == r.bot.cargo + r.hopper + r.popping * 10 + r.made * 10, "no corn is missing on the way")
	ok(w.wrong.is_empty(), "%s" % ["and it stood in nothing" if w.wrong.is_empty() else w.wrong.slice(0, 3)])

func upgrades() -> void:
	var r := with_porter(0)
	r.cents = 10000000
	ok(r.buy("bucket") and r.value("porter.carry") == 10 and r.shown("rollers") and r.shown("scoop"), "a larger bucket: 10")
	ok(r.buy("rollers") and r.value("porter.speed_cm") == 300 and r.value("robot.speed_cm") == 300, "faster wheels, for this one alone")
	ok(r.buy("scoop") and r.value("porter.ticks") == 8 and r.value("robot.ticks") == 30, "and a quicker scoop")
	for i in 2:
		for id: String in ["bucket", "rollers", "scoop"]:
			r.buy(id)
	ok(r.value("porter.carry") == 70 and r.value("porter.speed_cm") == 480 and r.value("porter.ticks") == 1 and r.price("bucket") < 0, "three of each: 70 popcorn, 4.8 m/s, a tick for each")
	r.tray = 200
	r.made = 200
	var w := Watch.new()
	var took := until(r, func() -> bool: return r.sold == 200, w)
	ok(took > 0 and r.porter_bot.trips == 3 and w.wrong.is_empty(), "200 popcorn in three trips and %.0f s %s" % [took / 60.0, w.wrong.slice(0, 3)])

func again(r: RefCounted) -> RefCounted:
	var path := "user://test_porter.json"
	Save.write(r.to_save(), path)
	var out := farm()
	out.from_save(Save.read(path))
	Save.clear(path)
	return out

func kept() -> void:
	var plain := again(farm())
	ok(not plain.robot and not plain.porter and plain.porter_bot == null, "a farm without it is read without it")
	var s: Dictionary = with_porter(3).to_save()
	s.erase("porter")
	s.erase("porter_bot")
	var old := farm()
	old.from_save(s)
	ok(old.robot and not old.porter and old.porter_here(), "a save from before there was one: the first robot is there, and the second is for sale")
	# read at any moment, it goes on as if nothing had been
	var wrong: Array = []
	for n in 16:
		var r := with_porter(12)
		steps(r, 40 + n * 67)
		if n % 5 == 4:
			r.step(want({"rest_porter": true}))
		var a := again(r)
		var same: bool = a.porter_bot.at.distance_to(r.porter_bot.at) < 0.0001 and a.porter_bot.cargo == r.porter_bot.cargo and a.tray == r.tray and a.sold == r.sold and a.cents == r.cents and a.porter_bot.doing(a) == r.porter_bot.doing(r)
		steps(r, 1500)
		steps(a, 1500)
		if not same or a.sold != r.sold or a.cents != r.cents or a.tray != r.tray or a.porter_bot.cargo != r.porter_bot.cargo or a.porter_bot.at.distance_to(r.porter_bot.at) > 0.001 or balance(a) != 0:
			wrong.append("%d: %s %s" % [n, r.porter_bot.doing(r), [a.sold, r.sold, a.porter_bot.at, r.porter_bot.at]])
	ok(wrong.is_empty(), "read at sixteen moments of its round it goes on to the same tick and the same cent %s" % [wrong.slice(0, 3)])

func broken_saves() -> void:
	var good: Dictionary = with_porter(5).to_save()
	var wrong: Array = []
	var cases := {"cargo": [-5, 9999, "x", null, 2.5], "at": [Vector2(900, 900), Vector2(NAN, 0), Vector2(6.4, -5.4), "x", null], "goal": ["moon", 3, null], "spot": [-1, 99, "x"], "path": [[-1], [999999999], ["x"], "x", [null]],
		"ready": [-1, 999999999, "x"], "yaw": [NAN, INF, "x"], "there": ["x", null, true], "since": [999999999], "yields": [-7, 999999], "rests": ["x"], "driven": [NAN, -4.0]}
	for key: String in cases:
		for v: Variant in cases[key]:
			var s := good.duplicate(true)
			s["porter_bot"][key] = v
			var r := farm()
			r.from_save(s)
			r.tray = 3
			r.made = r.tray + r.sold + r.popcorn + r.porter_bot.cargo
			var had: int = r.sold + r.porter_bot.cargo + 3
			if r.porter_bot.cargo > r.value("porter.carry") or r.porter_bot.cargo < 0:
				wrong.append("%s=%s: %d in its bucket" % [key, v, r.porter_bot.cargo])
			r.porter_bot.rests = false
			if until(r, func() -> bool: return r.sold == had, null, 2400) < 0:
				wrong.append("%s=%s: it sold %d of %d, %s at %s" % [key, v, r.sold, had, r.porter_bot.doing(r), r.porter_bot.at])
	ok(wrong.is_empty(), "whatever is broken in what was written of it, it goes on selling %s" % [wrong.slice(0, 4)])
	var s := good.duplicate(true)
	s["porter_bot"] = 7
	var r := farm()
	r.from_save(s)
	ok(r.porter and r.porter_bot.cargo == 0 and r.porter_bot.at == r.porter_at(), "and with nothing readable it stands in its place")
	s = good.duplicate(true)
	s["robot"] = false
	r = farm()
	r.from_save(s)
	ok(not r.porter and r.porter_bot == null, "one that says the second is there without the first has neither")
