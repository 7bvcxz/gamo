extends "res://tests/test_gates.gd"
## Step 37 (#270): running, and what a low fence does to who comes down on it. By the rules alone; the hands are tests/test_controls.gd.
## Until this step the way off a fence's top took one tick and was taken for speed: hands off, 6.67 m at 24 m/s.

func run() -> void:
	speeds()
	slopes()
	tops()
	everywhere()
	shut()
	done("walk", ["speeds", "slopes", "tops", "everywhere", "shut"])

func all_crossed(r: RefCounted) -> void:
	r.ledger["opened"] = r.plan.gates.map(func(x: Dictionary) -> String: return x["id"])
	r.ledger["crossed"] = r.ledger["opened"].duplicate()
	r._fence_up()

## Metres a second over the ground after a second of holding it so, on the bare ground by the stall.
func pace(r: RefCounted, more: Dictionary) -> float:
	put(r, 0.0, -7.6, EAST)
	steps(r, 30, more)
	var was: Vector2 = r.place()
	steps(r, 12, more)
	return was.distance_to(r.place()) / 0.2

func speeds() -> void:
	var r := let_out(fresh(1, regions_world))
	for id: int in r.field.hp.size():
		r.field.hp[id] = 0
	var walks := pace(r, {"move": Vector2(0, 1)})
	var runs := pace(r, {"move": Vector2(0, 1), "sprint": true})
	ok(absf(walks - 4.6) < 0.01 and absf(runs - 6.9) < 0.01 and r.runs, "walking %.2f m/s, running %.2f: half as fast again" % [walks, runs])
	ok(absf(pace(r, {"move": Vector2(1, 1), "sprint": true}) - 6.9) < 0.01 and absf(pace(r, {"move": Vector2(0, -1), "sprint": true}) - 6.9) < 0.01, "and as fast aslant and backwards")
	ok(absf(pace(r, {"move": Vector2(0, 0.5), "sprint": true}) - 3.45) < 0.01, "a stick that is half out: half of it")
	steps(r, 6, {"move": Vector2(0, 1)})
	ok(absf(r.going.length() - 4.6) < 0.01 and not r.runs, "let go, one walks again within a tenth of a second")
	steps(r, 20, {"sprint": true})
	ok(r.going == Vector2.ZERO and not r.runs, "the key alone goes nowhere")
	r.owned = {"feet": 3}
	r._add_up()
	var pct: int = r.value("player.walk_pct")
	ok(pct > 100 and absf(pace(r, {"move": Vector2(0, 1), "sprint": true}) - 6.9 * pct / 100.0 * (r.WHOLE + r.bonus("walk")) / r.WHOLE) < 0.02, "with the shoes (%d%%) and a field's bonus it is half as fast again as with them" % pct)
	put(r, 0.0, -7.6, EAST)
	steps(r, 3600, {"move": Vector2(1, 0.2), "sprint": true})
	ok(r.runs, "a minute of it: it is never used up")
	part("speeds")

## Up and down the hills at the fastest there is: the feet stay on the ground, no step is a wall, and nobody is under it.
func slopes() -> void:
	var r := regions()
	for id: int in r.field.hp.size():
		r.field.hp[id] = 0
	all_crossed(r)
	r.owned = {"feet": 99}
	for u: Dictionary in r.data["upgrades"]:
		if r.owned.has(u["id"]):
			r.owned[u["id"]] = u["cents"].size()
	r._add_up()
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var worst_up := 0.0
	var worst_under := 0.0
	var climbed := 0.0
	for n in 40:
		put(r, dice.randf_range(-190.0, -60.0), dice.randf_range(-50.0, 80.0), dice.randf_range(-PI, PI))
		r.pos.y = r.ground(r.place())
		for i in 180:
			var was: float = r.pos.y
			r.step(want({"move": Vector2(0, 1), "sprint": true}))
			var over: float = r.pos.y - r.ground(r.place())
			worst_up = maxf(worst_up, over)
			worst_under = minf(worst_under, over)
			climbed += absf(r.pos.y - was)
	ok(climbed > 60.0 and worst_up < 0.02 and worst_under > -0.001, "two minutes over the hills at a run, %.0f m up and down: the feet are never more than %.3f m over the ground and never under it" % [climbed, worst_up])
	part("slopes")

## One coming down on the fence at x -48, hands off from the moment the feet touch its top: {far, one tick, fastest, side changed, off after}
func comes_down(r: RefCounted, at: float, angle: float, speed: float) -> Dictionary:
	put(r, -48.0 + at, -40.0, WEST + angle)
	r.pos.y = r.ground(r.place()) + 1.0
	r.going = r.ahead() * speed
	var out := {"top": -1, "far": 0.0, "one": 0.0, "fast": 0.0, "from": Vector2.ZERO, "turns": 0, "off": -1}
	var was_side := Vector2.ZERO
	for i in 90:
		var was: Vector2 = r.place()
		r.step(want())
		if out["top"] < 0 and r._fence_top(r.place()) > -INF and r.pos.y <= r._fence_top(r.place()) + 0.001:
			out["top"] = i
			out["from"] = r.place()
			out["speed"] = r.going.length()
			continue
		if out["top"] >= 0:
			out["one"] = maxf(out["one"], was.distance_to(r.place()))
			out["fast"] = maxf(out["fast"], r.going.length())
			if r.slips != Vector2.ZERO:
				out["turns"] += int(was_side != Vector2.ZERO and was_side != r.slips)
				was_side = r.slips
			if out["off"] < 0 and r._fence_top(r.place()) == -INF:
				out["off"] = i - int(out["top"])
	out["far"] = (out["from"] as Vector2).distance_to(r.place())
	return out

func tops() -> void:
	var r := regions()
	all_crossed(r)
	var n := 0
	var far := 0.0
	var one := 0.0
	var fast := 0.0
	var turns := 0
	var late := 0
	for angle: float in [0.0, 0.7, 1.4, 2.4, PI]:
		for k in 17:
			var c := comes_down(r, -0.4 + k * 0.05, angle, 0.0)
			if int(c["top"]) >= 0:
				n += 1
				far = maxf(far, c["far"])
				one = maxf(one, c["one"])
				fast = maxf(fast, c["fast"])
				turns += int(c["turns"])
				late = maxi(late, c["off"])
	ok(n >= 60 and far < 0.55 and one < 0.05 and fast < 2.5 and turns == 0 and late <= 14, "dropped on a low fence %d times, hands off: %.2f m at the most, %.3f m in a tick, %.1f m/s, never this way and that, off it within %.2f s" % [n, far, one, fast, late / 60.0])
	var c := comes_down(r, 0.3, 0.0, 0.0)
	ok(c["from"].x > -48.0 and r.pos.x > -48.0, "from the near half to the near side")
	comes_down(r, -0.3, 0.0, 0.0)
	ok(r.pos.x < -48.0, "from the far half to the far side")
	# at a walk, a run, and the fastest there is: nothing is added to what one had, and beyond it stands only the ordinary way of stopping
	var more := 0.0
	n = 0
	for speed: float in [4.6, 6.9, 11.0]:
		for angle: float in [0.0, 0.5, 1.0, 1.5]:
			for k in 60:
				var d := comes_down(r, 0.3 + k * 0.05, angle, speed)
				if int(d["top"]) >= 0:
					n += 1
					more = maxf(more, float(d["far"]) - float(d["speed"]) * float(d["speed"]) / 90.0)
					fast = maxf(fast, float(d["fast"]) - maxf(float(d["speed"]), 2.4))
	ok(n > 60 and more < 0.75 and fast < 2.5, "%d more at 4.6 to 11 m/s: %.2f m at the most beyond the way of stopping, and nobody is made faster" % [n, more])
	# a farm that was put away with the player inside a fence: set beside it, and not thrown
	put(r, -47.95, -40.0, WEST)
	r.pos.y = r.ground(r.place())
	r.going = Vector2(0.0, 1.0)
	var from: Vector2 = r.place()
	steps(r, 60)
	ok(from.distance_to(r.place()) < 0.45 and r._deepest(r.place()).length() < 0.001, "found inside a fence, one is beside it at once and stands there: %.2f m" % from.distance_to(r.place()))
	# held against it one cannot stay on it, walk along it for long, or jump from it
	put(r, -48.0, -40.0, NORTH)
	r.pos.y = r.ground(r.place()) + 0.8
	var highest := 0.0
	var on_it := 0
	for i in 60:
		r.step(want({"move": Vector2(0, 1), "sprint": true, "jump": i > 4 and i < 14}))
		highest = maxf(highest, r.pos.y - r.ground(r.place()))
		on_it += int(r._fence_top(r.place()) > -INF)
	ok(on_it < 22 and highest < 0.81, "run along the top: off it after %d ticks, and it is no step to jump from" % on_it)
	part("tops")

## Every fence of the world, everywhere on it, all gates crossed: many come down on it from anywhere, at any speed, and go on as they like.
func everywhere() -> void:
	var r := regions()
	all_crossed(r)
	var dice := RandomNumberGenerator.new()
	dice.seed = 37
	var low: Array = range(r.fences.size()).filter(func(i: int) -> bool: return r.fence_high[i] > 0.0 and r.fence_high[i] < 1.0)
	var n := 0
	var deep := 0.0
	var one := 0.0
	var stuck := 0
	var out := 0
	for k in 400:
		var rect: Rect2 = r.fences[low[k % low.size()]]["rect"]
		var at := Vector2(dice.randf_range(rect.position.x, rect.end.x), dice.randf_range(rect.position.y, rect.end.y))
		if k % 3 == 0:                                       # an end of it, where it meets another
			at = rect.position if k % 2 == 0 else rect.end
		if r._deepest(at, INF) != Vector2.ZERO or not r.unlocked(r.plan.region_at(r.field.at(at))):
			continue
		put(r, at.x, at.y, dice.randf_range(-PI, PI))
		r.pos.y = r.ground(at) + dice.randf_range(0.7, 1.4)
		r.going = r.ahead() * dice.randf_range(0.0, 11.0)
		n += 1
		var over := 0
		var w := want({"move": Vector2(dice.randf_range(-1, 1), dice.randf_range(-1, 1)) if k % 2 == 0 else Vector2.ZERO, "sprint": k % 4 == 0})
		for i in 90:
			var was: Vector2 = r.place()
			var had: float = r.going.length()
			r.step(w)
			one = maxf(one, was.distance_to(r.place()) - maxf(maxf(had, r.going.length()), 6.9) / 60.0)
			over = over + 1 if r._fence_top(r.place()) > -INF else 0
			if r._fence_top(r.place()) == -INF:
				deep = maxf(deep, r._deepest(r.place()).length())
			out += int(r.plan.region_at(r.field.at(r.place())) < 0)
		stuck += int(over > 45)
	ok(n > 200 and deep < 0.006 and one < 0.01 and stuck == 0 and out == 0, "%d on every low fence and its ends: nobody in anything (%.4f m), no step longer than the speed (%.3f), nobody left on it (%d), nobody out of the world (%d)" % [n, deep, one, stuck, out])
	part("everywhere")

## What is shut stays shut, at a run, with a jump in every tick, along every fence: the enclosure, a locked region, the world's end.
func shut() -> void:
	# the rule behind the fences, asked by itself: a body that got past one all the same is not let through
	var z := regions()
	z.pos.y = 5.0
	var over := func(a: Vector2, b: Vector2) -> bool: return z._passes(a, b)
	ok(not over.call(Vector2(-47.9, -40), Vector2(-48.1, -40)) and not over.call(Vector2(-47.9, -55), Vector2(-48.1, -55)) and not over.call(Vector2(111.9, 0), Vector2(112.1, 0)), "a locked region is behind its rule too, by the gate and beside it, and so is the world's end")
	all_crossed(z)
	ok(over.call(Vector2(-47.9, -40), Vector2(-48.1, -40)) and not over.call(Vector2(111.9, 0), Vector2(112.1, 0)), "crossed, one may go over it; out of the world never")
	z.pos.y = z.ground(Vector2(-48, -40)) + 0.3
	ok(not over.call(Vector2(-47.9, -40), Vector2(-48.1, -40)), "but not through what is left of the fence")
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for what: String in ["the enclosure", "the locked gate", "all crossed, the end of the world"]:
		var r := fresh(1, regions_world) if what == "the enclosure" else regions()
		if what.begins_with("all"):
			all_crossed(r)
		for id: int in r.field.hp.size():
			r.field.hp[id] = 0
		r.data["player"]["walk_pct"] = 200
		var bad := 0
		var touched := 0
		for n in 60:
			var home := Vector2(dice.randf_range(-8.0, 8.0), dice.randf_range(-1.0, 2.0)) if r.penned() else Vector2(dice.randf_range(-46.0, 100.0), dice.randf_range(-62.0, 60.0))
			if r._deepest(home) != Vector2.ZERO:
				continue
			put(r, home.x, home.y, dice.randf_range(-PI, PI))
			r.pos.y = r.ground(home)
			var at: int = r.plan.region_at(r.field.at(home))
			for i in 240:
				var was: Vector2 = r.place()
				r.step(want({"move": Vector2(0, 1), "sprint": true, "jump": n % 3 != 0, "look": Vector2(0.02 if i > 120 else 0.0, 0.0)}))
				touched += int(was.distance_to(r.place()) < 0.02)
				var now: int = r.plan.region_at(r.field.at(r.place()))
				bad += int(now < 0 or (not what.begins_with("all") and now != at) or (r.penned() and not r.in_pen(r.place())))
		ok(bad == 0 and touched > 0, "%s: four minutes at 13.8 m/s with a jump in every tick, and nobody is behind it" % what)
	part("shut")
