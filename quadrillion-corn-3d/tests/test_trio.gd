extends "res://tests/kit.gd"
## Step 65 (#298): the crescent scythe, the returning disc and the chain spark. What each strikes is a list the rules can be asked for, the same every
## time; nothing is struck through something solid or on land that is not open; nothing twice where the tool says once; a full bag stops none of them,
## and every plant that is cut lies on the ground; a farm put away in the middle of any of it goes on as it would have.

func with(id: String, world := Callable()) -> RefCounted:
	var r := let_out(fresh(1, world))
	r.data["player"]["carry"] = 10
	r._add_up()
	r.tools[id] = true
	r.hold(id)
	steps(r, 30)
	stand_before(r, front(r), 0.9)
	return r

func said(r: RefCounted, kind: String) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == kind)

func blows(r: RefCounted, by: String, since := 0) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] in ["hit", "harvested"] and n.get("by") == by)

func again(r: RefCounted) -> RefCounted:
	var back := let_out(fresh())
	back.from_save(Save.exact(JSON.parse_string(JSON.stringify(Save.plain(r.to_save())))))
	return back

func shut_plant(r: RefCounted) -> int:
	var shut := -1
	var near := INF
	for id in r.field.hp.size():
		if r.field.hp[id] > 0 and not r.open_land(id) and r.field.centre(id).length() < near:
			near = r.field.centre(id).length()
			shut = id
	return shut

func _initialize() -> void:
	scythe()
	scythe_barriers()
	disc()
	disc_barriers()
	disc_saved()
	spark()
	spark_barriers()
	bag()
	done("trio", ["scythe", "scythe_barriers", "disc", "disc_barriers", "disc_saved", "spark", "spark_barriers", "bag"])

func scythe() -> void:
	var id := "crescent_scythe"
	var r := with(id)
	var far := float(r.value(id + ".reach_cm")) / 100.0
	var near := float(r.value(id + ".inner_cm")) / 100.0
	var half := deg_to_rad(float(r.value(id + ".arc_deg"))) * 0.5
	var all: Array = r.swath()
	var same: Array = r.swath()
	ok(all.size() >= 12 and all == same, "one sweep strikes %d plants, and asked again the list is the same" % all.size())
	var out: Array = all.filter(func(p: int) -> bool:
		var to: Vector2 = r.field.centre(p) - r.place()
		return to.length() > far + 0.001 or to.length() < near - 0.001 or absf(r.ahead().angle_to(to)) > half + 0.001)
	var missed: Array = range(r.field.hp.size()).filter(func(p: int) -> bool:
		var to: Vector2 = r.field.centre(p) - r.place()
		return r.field.hp[p] > 0 and to.length() <= far and to.length() >= near and absf(r.ahead().angle_to(to)) <= half and not all.has(p))
	ok(out.is_empty() and missed.is_empty(), "every one of them within its band: %.1f to %.1f m away and %d degrees wide, and none in the band left out" % [near, far, r.value(id + ".arc_deg")])
	var wide: float = all.map(func(p: int) -> float: return absf(r.field.centre(p).x - r.place().x)).max()
	var deep: float = all.map(func(p: int) -> float: return r.place().y - r.field.centre(p).y).max()
	ok(wide > 2.0 and wide > float(r.data["rake"]["reach_m"]) * 0.5 + 0.8 and all.size() > 9, "it is broad and shallow: %.1f m to each side and %.1f m deep, more plants than the rake's nine" % [wide, deep])
	ok(all.size() == (all.duplicate() as Array).reduce(func(seen: Dictionary, p: int) -> Dictionary:
		seen[p] = true
		return seen, {}).size(), "no plant is in it twice")
	var seen: int = r.news_count
	steps(r, 1, {"harvest": true})
	var first: Array = blows(r, id, seen)
	ok(first.size() == all.size() and first.map(func(n: Dictionary) -> int: return n["plant"]) == all and said(r, "swept").size() == 1, "a press is one sweep: each of the %d is struck once, in the list's order, and the farm is told of the sweep" % all.size())
	var rest: int = r.value(id + ".cooldown_ticks")
	steps(r, rest - 2, {"harvest": true})
	ok(said(r, "swept").size() == 1, "the button held, nothing more for %d ticks" % (rest - 1))
	steps(r, 3, {"harvest": true})
	ok(said(r, "swept").size() == 2 and all.all(func(p: int) -> bool: return r.field.hp[p] == 0) and r.harvested == all.size(), "then the second sweep, and with it all %d are cut" % all.size())
	r = with(id)
	r.yaw = PI                                       # FIXTURE: turned to where no corn is
	steps(r, 2)
	steps(r, 1, {"harvest": true})
	ok(said(r, "swept").size() == 1 and int(said(r, "swept")[0]["of"]) == 0 and r.harvested == 0, "swung at nothing it is swung all the same, and cuts nothing")
	part("scythe")

func scythe_barriers() -> void:
	var id := "crescent_scythe"
	var r := with(id)
	var all: Array = r.swath()
	var one: int = all[-1]                            # the farthest of them
	var c: Vector2 = r.field.centre(one)
	var way: Vector2 = (r.place() - c).normalized()
	r._solid(Rect2(c.x + way.x * 0.45 - 0.5, c.y + way.y * 0.45 - 0.06, 1.0, 0.12), 3.0)      # FIXTURE: a wall right before it
	ok(not r.swath().has(one) and r.swath().size() < all.size(), "FIXTURE: a plant of the band that stands behind a wall is not in the sweep (%d of %d are)" % [r.swath().size(), all.size()])
	r = with(id, regions_world)
	var shut := shut_plant(r)
	var to: Vector2 = r.field.centre(shut)
	r.pos = Vector3(to.x, r.ground(to), to.y + 1.2)   # FIXTURE: set down right before land that is not open
	r.yaw = 0.0
	var was: PackedByteArray = r.field.hp.duplicate()
	var listed: Array = r.swath().filter(func(p: int) -> bool: return not r.open_land(p))
	steps(r, 1, {"harvest": true})
	var lost: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and not r.open_land(p))
	ok(shut >= 0 and lost.is_empty() and listed.is_empty() and said(r, "swept").size() == 1, "FIXTURE: swung at land that is not open, it harms nothing of it, and its list names nothing of it")
	r = with(id)
	r.pos.y += 3.0                                   # FIXTURE: held three metres over the ground, as no jump brings one
	ok(r.swath().is_empty(), "FIXTURE: from over the corn the blade reaches none of it")
	part("scythe_barriers")

func disc() -> void:
	var id := "returning_disc"
	var r := with(id)
	var far := float(r.value(id + ".range_cm")) / 100.0
	var wide := float(r.value(id + ".radius_cm")) / 100.0
	var from: Vector2 = r.place()
	var seen: int = r.news_count
	steps(r, 1, {"harvest": true})
	ok(not r.flung.is_empty() and said(r, "disc").size() == 1, "a press throws it")
	var dir := Vector2(float(r.flung["dx"]), float(r.flung["dz"]))
	var farthest := 0.0
	var off_line := 0.0
	var ticks := 1
	var turned_at := -1
	while not r.flung.is_empty() and ticks < 600:
		steps(r, 1, {"harvest": true, "yaw": r.yaw + 0.05})      # the button held and the player turning: it is not thrown again and does not follow the look
		if r.flung.is_empty():
			break
		ticks += 1
		var at: Vector2 = r.disc_at()
		farthest = maxf(farthest, at.distance_to(from))
		if int(r.flung["pass"]) == 0:
			off_line = maxf(off_line, absf((at - from).cross(dir)))
		elif turned_at < 0:
			turned_at = ticks
	steps(r, 40, {"harvest": true})                   # and the button is still down when it is caught
	var what: Array = said(r, "disc").map(func(n: Dictionary) -> String: return n["what"])
	ok(what == ["thrown", "turns", "back"], "it goes out, turns once and is caught, and the button that was held all the while throws it no second time: %s, in %d ticks" % [what, ticks])
	ok(farthest <= far + 0.3 and farthest > far - 0.6 and off_line < 0.001, "out along the way it was thrown, straight (%.3f m off it), as far as %.1f m of its %.1f" % [off_line, farthest, far])
	var mine: Array = blows(r, id, seen)
	var per := {}
	for n: Dictionary in mine:
		var key := "%d/%d" % [n["plant"], n["pass"]]
		per[key] = int(per.get(key, 0)) + 1
	var passes := {}
	for n: Dictionary in mine:
		passes[int(n["pass"])] = true
	ok(mine.size() > 20 and per.values().max() == 1 and passes.keys().size() == 2, "%d blows: no plant more than once on the way out and once on the way back (each blow says which way it was)" % mine.size())
	var away: float = mine.map(func(n: Dictionary) -> float: return absf((r.field.centre(n["plant"]) - from).cross(dir))).max()
	ok(away <= wide + 0.001, "every one of them within %.2f m of its way" % wide)
	ok(r.harvested > 10, "what it passed twice is cut: %d plants" % r.harvested)
	steps(r, 30)
	var c0: int = said(r, "disc").size()
	steps(r, 1, {"harvest": true})
	ok(said(r, "disc").size() == c0 + 1 and not r.flung.is_empty(), "in the hand again it can be thrown again")
	# the same throw gives the same blows
	var lists: Array = []
	for n in 2:
		var q := with(id)
		steps(q, 1, {"harvest": true})
		steps(q, 300)
		lists.append(blows(q, id).map(func(b: Dictionary) -> Array: return [b["tick"], b["plant"], b["pass"]]))
	ok(lists[0] == lists[1] and lists[0].size() > 20, "thrown twice from the same place it strikes the same plants at the same ticks")
	# it comes to where the player has gone
	var w := with(id)
	steps(w, 1, {"harvest": true})
	for i in 400:
		steps(w, 1, {"move": Vector2(1, 0)})
		if w.flung.is_empty():
			break
	ok(w.flung.is_empty() and absf(w.place().x - from.x) > 2.0, "walked away from, it comes back to where the player is by then")
	part("disc")

func disc_barriers() -> void:
	var id := "returning_disc"
	var r := with(id)
	var from: Vector2 = r.place()
	r._solid(Rect2(from.x - 1.5, from.y - 5.0, 3.0, 0.12), 3.0)      # FIXTURE: a wall across its way, five metres out
	var was: PackedByteArray = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	var farthest := 0.0
	for i in 300:
		steps(r, 1)
		if r.flung.is_empty():
			break
		farthest = maxf(farthest, from.y - r.disc_at().y)
	var beyond: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and r.field.centre(p).y < from.y - 5.0)
	ok(r.flung.is_empty() and farthest < 5.0 and beyond.is_empty() and r.field.hp != was, "FIXTURE: a wall in its way turns it there (%.1f m out): nothing beyond the wall is touched, and it is caught" % farthest)
	# thrown with the nose at a wall (the QA's: it began a step ahead, beyond the wall)
	r = with(id)
	from = r.place()
	r._solid(Rect2(from.x - 2.0, from.y - 0.45, 4.0, 0.12), 3.0)      # FIXTURE: a thin wall a hand before the player
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	var north := 0.0
	for i in 200:
		steps(r, 1)
		if r.flung.is_empty():
			break
		north = maxf(north, from.y - r.disc_at().y)
	beyond = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and r.field.centre(p).y < from.y - 0.45)
	ok(r.flung.is_empty() and north < 0.45 and beyond.is_empty(), "FIXTURE: thrown with the nose at a wall it does not begin beyond it (%.2f m out at the most), and nothing behind the wall is touched" % north)
	# land that is not open
	r = with(id, regions_world)
	var shut := shut_plant(r)
	var to: Vector2 = r.field.centre(shut)
	r.pos = Vector3(to.x, r.ground(to), to.y + 3.0)   # FIXTURE: three metres before land that is not open, looking at it
	r.yaw = 0.0
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	steps(r, 300)
	var lost: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and not r.open_land(p))
	ok(shut >= 0 and lost.is_empty() and r.flung.is_empty(), "FIXTURE: thrown at land that is not open, it harms nothing of it and comes back")
	# shut in behind a wall on its way home, it is in the hand again when its time is up
	r = with(id)
	steps(r, 1, {"harvest": true})
	steps(r, 40)
	var at: Vector2 = r.disc_at()
	r._solid(Rect2(at.x - 30.0, at.y + 1.0, 60.0, 0.12), 6.0)      # FIXTURE: a long wall between it and the player
	var south := -INF
	for i in int(r.data[id]["most_ticks"]) + 2:
		steps(r, 1)
		if not r.flung.is_empty():
			south = maxf(south, r.disc_at().y)
	ok(r.flung.is_empty() and said(r, "disc")[-1]["what"] == "back" and south < at.y + 1.0, "FIXTURE: walled off from the player it does not go through (never nearer than %.1f m to the wall's far side): after %d ticks it is in the hand again" % [at.y + 1.0 - south, int(r.data[id]["most_ticks"])])
	# a disc of a damaged save is no disc
	var broken := with(id)
	var text: Dictionary = JSON.parse_string(JSON.stringify(Save.plain(broken.to_save())))
	text["flung"] = {"x": 1.0}
	var opened := let_out(fresh())
	opened.from_save(Save.exact(text))
	steps(opened, 5, {"harvest": true})
	ok(opened.flung.is_empty() or opened._is_disc(opened.flung), "a save whose disc is damaged is opened with the disc in the hand, and it can be thrown")
	var good := with(id)
	steps(good, 1, {"harvest": true})
	steps(good, 10)
	var taken := 0
	var shapes: Array = [["x", NAN], ["z", INF], ["dx", "a"], ["dz", 5.0], ["gone_m", -1.0], ["pass", 2], ["pass", -1], ["fired", good.tick + 1000000], ["fired", -100000], ["struck", 3], ["x", 100000.0]]
	for shape: Array in shapes:
		var f: Dictionary = good.flung.duplicate(true)
		f[shape[0]] = shape[1]
		taken += int(good._is_disc(f))
	var less := 0
	for k: String in good.flung:
		var f: Dictionary = good.flung.duplicate(true)
		f.erase(k)
		less += int(good._is_disc(f))
	ok(good._is_disc(good.flung) and taken == 0 and less == 0, "a disc in the air is one; with any of %d values spoilt (not a number, none at all, out of the world, a tick to come) or any of its %d parts missing it is none" % [shapes.size(), good.flung.size()])
	# over water it flies over the water
	var wet := with(id, regions_world)
	var sea := Vector2.INF
	var half: float = wet.field.grid * wet.field.cell * 0.5
	for i in 10000:                                  # FIXTURE: the first place found where the ground is under water
		var spot := Vector2((i % 100 - 50) / 50.0 * half, (i / 100 - 50) / 50.0 * half)
		if wet.plan.ground_is("water_m") - wet.ground(spot) > 0.8:
			sea = spot
			break
	ok(sea != Vector2.INF and wet._disc_high(sea) >= wet.plan.ground_is("water_m") + float(wet.data[id]["height_m"]) - 0.001 and wet._disc_high(sea) > wet.ground(sea) + float(wet.data[id]["height_m"]) + 0.5, "FIXTURE: over ground that is under water it flies its height over the water, and not over the bed (%.1f m deep there)" % (wet.plan.ground_is("water_m") - wet.ground(sea) if sea != Vector2.INF else 0.0))
	part("disc_barriers")

func disc_saved() -> void:
	var id := "returning_disc"
	var r := with(id)
	steps(r, 1, {"harvest": true})
	steps(r, 25)
	ok(not r.flung.is_empty() and int(r.flung["pass"]) == 0, "a farm is put away while the disc is on its way out")
	var back := again(r)
	ok(var_to_str(back.flung) == var_to_str(r.flung), "opened again the disc is where it was, going the way it went")
	steps(r, 300)
	steps(back, 300)
	ok(back.flung.is_empty() and back.harvested == r.harvested and back.field.hp == r.field.hp and r.harvested > 10, "and both farms end the same: %d cut, the same plants" % r.harvested)
	r = with(id)
	steps(r, 1, {"harvest": true})
	steps(r, 20)
	r.hold("hand")
	steps(r, 400)
	ok(r.flung.is_empty() and r.held == "hand", "put away while it flies, it still comes back and is gone from the air")
	var b := let_out(fresh())
	b.tools[id] = true
	b.hold(id)
	steps(b, 30)
	stand_before(b, front(b), 0.9)
	steps(b, 1, {"harvest": true})
	steps(b, 10)
	b.begin(rows(), 3)
	ok(b.flung.is_empty(), "a farm that is begun anew has no disc in its air")
	part("disc_saved")

func spark() -> void:
	var id := "chain_spark"
	var r := with(id)
	var jumps: int = r.value(id + ".jumps")
	var jump := float(r.value(id + ".jump_cm")) / 100.0
	var all: Array = r.chain()
	ok(all.size() == jumps + 1 and all[0] == r.sighted(float(r.data[id]["reach_m"])) and all == r.chain(), "aimed at a plant the spark takes it and %d more, the same list each time it is asked" % jumps)
	var uniq := {}
	for p: int in all:
		uniq[p] = true
	var too_far := 0
	var not_nearest := 0
	for i in range(1, all.size()):
		var c: Vector2 = r.field.centre(all[i - 1])
		var d: float = r.field.centre(all[i]).distance_to(c)
		too_far += int(d > jump + 0.001)
		for p in r.field.hp.size():                    # nothing that was still free was nearer, and of two equally near the lower number was taken
			if r.field.hp[p] == 0 or all.slice(0, i).has(p) or p == all[i]:
				continue
			var e: float = r.field.centre(p).distance_to(c)
			not_nearest += int(e < d - 0.0001 or (absf(e - d) <= 0.0001 and p < all[i]))
	ok(uniq.size() == all.size() and too_far == 0 and not_nearest == 0, "no plant twice, no jump longer than %.1f m, and each jump to the nearest plant not yet struck (of equals the lower number)" % jump)
	var seen: int = r.news_count
	steps(r, 1, {"harvest": true})
	var mine: Array = blows(r, id, seen)
	ok(mine.map(func(n: Dictionary) -> int: return n["plant"]) == all and said(r, "spark").size() == 1 and said(r, "spark")[0]["plants"] == all, "a press strikes them in that order, each once, and the farm is told the way it went")
	var rest: int = r.value(id + ".cooldown_ticks")
	steps(r, rest - 2, {"harvest": true})
	ok(said(r, "spark").size() == 1, "nothing more for %d ticks" % (rest - 1))
	steps(r, 3, {"harvest": true})
	ok(said(r, "spark").size() == 2, "then the next")
	r = with(id)
	r.pitch = 1.2                                    # FIXTURE: looking at the sky
	steps(r, 1, {"harvest": true})
	steps(r, 5)
	steps(r, 1, {"harvest": true})
	ok(said(r, "spark").is_empty() and r.harvested == 0, "aimed at nothing, nothing happens")
	r.pitch = 0.0
	steps(r, 3)
	steps(r, 1, {"harvest": true})
	ok(said(r, "spark").size() == 1, "and it has not rested for it: aimed at a plant again it goes at once")
	# the upgrades: more jumps
	r = with(id)
	r.owned["coil"] = 1
	r.owned["links"] = 2
	r._add_up()
	ok(r.chain().size() == jumps + 5, "with More Jumps twice it takes %d" % (jumps + 5))
	r.owned["coil"] = 2
	r.owned["leap"] = 2
	r._add_up()
	ok(r.value(id + ".cooldown_ticks") == rest - 12 and r.value(id + ".jump_cm") == int(jump * 100.0) + 80, "Quick Spark twice rests %d ticks and Long Jumps twice reach %d cm" % [rest - 12, int(jump * 100.0) + 80])
	steps(r, 1, {"harvest": true})
	steps(r, rest - 12 - 2, {"harvest": true})
	var one: int = said(r, "spark").size()
	steps(r, 3, {"harvest": true})
	ok(one == 1 and said(r, "spark").size() == 2, "and the next spark comes after those %d ticks" % (rest - 12))
	r = with(id)                                     # and the longer jump is used: FIXTURE, every second row and column of the corn taken away, so that the nearest is 1.6 m off and the next 2.26
	var near_one: int = r.sighted(float(r.data[id]["reach_m"]))
	for p in r.field.hp.size():
		if (p % r.field.grid - near_one % r.field.grid) % 3 != 0 or (p / r.field.grid - near_one / r.field.grid) % 3 != 0:
			r.field.hp[p] = 0
	var short: int = r.chain().size()
	r.owned["coil"] = 1
	r.owned["leap"] = 2
	r._add_up()
	ok(near_one >= 0 and short == 1 and r.chain().size() > 3, "FIXTURE: in corn that stands 2.4 m apart the spark takes one plant, and with Long Jumps twice (2.6 m) it goes on: %d" % r.chain().size())
	r = with(id)
	var aimed: int = r.chain()[0]
	var c0: Vector2 = r.field.centre(aimed)
	r._solid(Rect2(c0.x - 0.6, c0.y + 0.42, 1.2, 0.08), 3.0)      # FIXTURE: a wall between the player and the plant aimed at
	ok(not r.chain().has(aimed), "FIXTURE: a plant that is aimed at through a wall is not where a spark begins")
	part("spark")

func spark_barriers() -> void:
	var id := "chain_spark"
	var r := with(id)
	var all: Array = r.chain()
	var a: Vector2 = r.field.centre(all[1])
	var b: Vector2 = r.field.centre(all[2])
	var mid := (a + b) * 0.5
	var along := absf(a.x - b.x) > absf(a.y - b.y)
	r._solid(Rect2(mid.x - (0.05 if along else 0.5), mid.y - (0.5 if along else 0.05), 0.1 if along else 1.0, 1.0 if along else 0.1), 3.0)      # FIXTURE: a wall between the second and the third
	var now: Array = r.chain()
	ok(now.slice(0, 2) == all.slice(0, 2) and now[2] != all[2], "FIXTURE: a wall between two plants: the spark does not jump through it, and goes another way")
	r = with(id, regions_world)
	var shut := shut_plant(r)
	var to: Vector2 = r.field.centre(shut)
	stand_before(r, shut, 0.9)                       # FIXTURE: set down right before a plant of land that is not open, aiming at it
	r.pos.y = r.ground(r.place())
	var was: PackedByteArray = r.field.hp.duplicate()
	ok(r.chain().all(func(p: int) -> bool: return r.open_land(p)), "FIXTURE: aimed at a plant of land that is not open, the spark's way has no plant of such land (%d plants)" % r.chain().size())
	steps(r, 1, {"harvest": true})
	ok(range(was.size()).all(func(p: int) -> bool: return r.field.hp[p] == was[p] or r.open_land(p)), "and a press harms nothing of it")
	r = with(id, regions_world)
	var first: Array = r.chain()
	var moved: int = first[1]
	r.plan.region_of[moved] = r.plan.region_at(shut) + 1      # FIXTURE: the second plant of a spark's way put on land that is not open
	ok(first.size() > 2 and not r.open_land(moved) and not r.chain().has(moved) and r.chain()[0] == first[0] and r.chain().size() == first.size(), "FIXTURE: the second plant of its way put on land that is not open: the spark leaves it out and goes on to another")
	part("spark_barriers")

func bag() -> void:
	for id: String in ["crescent_scythe", "returning_disc", "chain_spark"]:
		var r := with(id)
		r.corn = r.carry()
		for i in 8:
			steps(r, 1, {"harvest": true})
			steps(r, 100)
		steps(r, 120)
		ok(r.harvested > 5 and r.corn == r.carry() and r.field.lying + r.falling.size() == r.harvested, "%s with a full bag cuts as always: the bag holds its ten, and all %d lie on the ground" % [id, r.harvested])
		var back := again(r)
		ok(back.held == id and back.harvested == r.harvested and back.field.lying == r.field.lying, "%s: the farm put away and opened is the same" % id)
	part("bag")
