extends "res://tests/kit.gd"
## Step 66 (#299): the quake ring, the harvest roller and the petal burst. The wave strikes each plant once, in the tick it passes, on the ground it
## began on and behind no wall; the roller cuts a narrow lane where the player chooses to walk, and pushes nobody; the burst strikes what is near
## one of its lanes, once. None reaches land that is not open; a full bag stops none; a farm put away in the middle goes on as it would have.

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

## Into the corn, so that it stands on every side.
func inside(r: RefCounted) -> void:
	var c: Vector2 = r.field.centre(front(r))
	r.pos = Vector3(c.x + 0.4, 0.0, c.y - 6.0)
	r.going = Vector2.ZERO

func _initialize() -> void:
	quake()
	quake_barriers()
	roller()
	roller_barriers()
	petals()
	petal_barriers()
	bag_and_save()
	done("ground", ["quake", "quake_barriers", "roller", "roller_barriers", "petals", "petal_barriers", "bag_and_save"])

func quake() -> void:
	var id := "quake_ring"
	var r := with(id)
	inside(r)
	var from: Vector2 = r.place()
	var far := float(r.value(id + ".radius_cm")) / 100.0
	var was: PackedByteArray = r.field.hp.duplicate()
	var stood: Array = range(was.size()).filter(func(p: int) -> bool: return was[p] > 0 and r.field.centre(p).distance_to(from) <= far)
	var seen: int = r.news_count
	steps(r, 1, {"harvest": true})
	ok(not r.wave.is_empty() and said(r, "quake").size() == 1, "a press and one wave goes out from where the player stands")
	var pos0: Vector3 = r.pos
	var order_ok := true
	var last_away := 0.0
	var ticks := 0
	while not r.wave.is_empty() and ticks < 200:
		var before: int = r.news_count
		steps(r, 1, {"harvest": true})
		ticks += 1
		for n: Dictionary in blows(r, id, before):
			var away: float = r.field.centre(n["plant"]).distance_to(from)
			order_ok = order_ok and away >= last_away - 0.0001 and away <= r.wave_at(ticks) + 0.0001 if not r.wave.is_empty() else order_ok
			last_away = maxf(last_away, away)
	var mine: Array = blows(r, id, seen)
	var per := {}
	for n: Dictionary in mine:
		per[n["plant"]] = int(per.get(n["plant"], 0)) + 1
	var harmed: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p])
	ok(stood.size() > 40 and harmed.size() == stood.size() and harmed.all(func(p: int) -> bool: return stood.has(p)) and per.values().max() == 1, "it strikes all %d plants within %.1f m, each once, and none farther away" % [stood.size(), far])
	ok(order_ok and ticks > 10 and ticks <= ceili(far / (float(r.value(id + ".speed_cmps")) / 100.0 / 60.0)) + 2, "from the middle outwards as the ring passes them, in %d ticks: nothing is struck before the ring is there" % ticks)
	ok(said(r, "quake").size() == 1 and r.pos.is_equal_approx(pos0) and r.rising == 0.0, "the button held all the while starts no second wave while the first is out, and it lifts and moves nobody")
	var rest: int = r.value(id + ".cooldown_ticks")
	steps(r, rest - ticks - 3, {"harvest": true})
	ok(said(r, "quake").size() == 1, "nor within its %d ticks of rest" % rest)
	steps(r, 4, {"harvest": true})
	ok(said(r, "quake").size() == 2, "after them the button that is still held shakes again, as a hand that is held strikes again")
	var lists: Array = []
	for n in 2:
		var q := with(id)
		inside(q)
		steps(q, 1, {"harvest": true})
		steps(q, 60)
		lists.append(blows(q, id).map(func(b: Dictionary) -> Array: return [b["tick"], b["plant"]]))
	ok(lists[0] == lists[1] and lists[0].size() > 40, "the same wave strikes the same plants at the same ticks")
	r = with(id)
	inside(r)
	r.owned["settle"] = 1
	r.owned["tremor"] = 2
	r.owned["weight"] = 2
	r._add_up()
	ok(r.value(id + ".radius_cm") == int(far * 100.0) + 160 and r.value(id + ".damage") == 50, "Wide Quake twice reaches %d cm and Heavy Quake twice strikes with 50" % (int(far * 100.0) + 160))
	steps(r, 1, {"harvest": true})
	steps(r, 60)
	var wide: float = blows(r, id).map(func(b: Dictionary) -> float: return r.field.centre(b["plant"]).distance_to(r.place())).max()
	ok(wide > far + 0.8 and wide <= far + 1.6 + 0.001, "and the wave goes that far: %.1f m" % wide)
	part("quake")

func quake_barriers() -> void:
	var id := "quake_ring"
	var r := with(id)
	inside(r)
	var from: Vector2 = r.place()
	r._solid(Rect2(from.x - 6.0, from.y - 1.25, 12.0, 0.1), 3.0)      # FIXTURE: a wall north of the player, a metre away
	var was: PackedByteArray = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	steps(r, 60)
	var beyond: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and r.field.centre(p).y < from.y - 1.25)
	var south: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and r.field.centre(p).y > from.y - 1.25)
	ok(beyond.is_empty() and south.size() > 20, "FIXTURE: a wall stops the wave: nothing behind it is struck, %d plants on this side are" % south.size())
	r = with(id, regions_world)
	var shut := shut_plant(r)
	var to: Vector2 = r.field.centre(shut)
	r.pos = Vector3(to.x, r.ground(to), to.y + 1.5)   # FIXTURE: set down right before land that is not open
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	steps(r, 60)
	var lost: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and not r.open_land(p))
	ok(shut >= 0 and lost.is_empty() and said(r, "quake").size() == 1, "FIXTURE: shaken at the border of land that is not open, nothing of that land is harmed")
	r = with(id)
	inside(r)
	r.pos.y += 3.0                                   # FIXTURE: begun three metres over the ground
	steps(r, 1, {"harvest": true})
	steps(r, 60)
	ok(blows(r, id).is_empty(), "FIXTURE: a wave that began three metres over the corn's ground reaches none of it: it stays on the ground it began on")
	r = with(id)
	inside(r)
	steps(r, 1, {"harvest": true})
	steps(r, 5)
	r.hold("hand")
	steps(r, 60)
	ok(r.wave.is_empty() and blows(r, id).size() > 40, "put away while the wave is out, the wave goes on to its end")
	part("quake_barriers")

func roller() -> void:
	var id := "harvest_roller"
	var r := with(id)
	ok(not r.spinning and r.under_roller().size() >= 1, "in the hand it stands still; %d plants are before it" % r.under_roller().size())
	steps(r, 1, {"harvest": true})
	ok(r.spinning and said(r, "roll").size() == 1 and said(r, "roll")[0]["on"] == true and said(r, "orbit").is_empty(), "a press sets it going, and the farm is told of a roller and not of reapers")
	steps(r, 60, {"harvest": true})
	ok(r.spinning and said(r, "roll").size() == 1, "the button held does nothing more: nobody has to hold it")
	var x0: float = r.place().x
	var z0: float = r.place().y
	var c0: int = r.harvested
	var was: PackedByteArray = r.field.hp.duplicate()
	for i in 600:
		steps(r, 1, {"move": Vector2(0, 1)})
	var went: float = z0 - r.place().y
	var free := float(rows()["player"]["walk_mps"]) * 10.0
	var harmed: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p])
	var half := float(r.value(id + ".width_cm")) / 200.0
	var off: float = harmed.map(func(p: int) -> float: return absf(r.field.centre(p).x - x0)).max()
	ok(r.harvested - c0 > 30 and went > 30.0, "walked on with for ten seconds it cuts a lane: %d plants, %.0f m long" % [r.harvested - c0, went])
	ok(off <= half + 0.001 and absf(r.place().x - x0) < 0.001, "a narrow one: nothing farther than %.2f m from the way walked, and the walk was not turned aside" % half)
	ok(went <= free + 0.01, "and it pushed nobody: %.1f m of the %.1f m that ten seconds of walking are" % [went, free])
	var sprint := with(id)
	steps(sprint, 1, {"harvest": true})
	var s0: float = sprint.place().y
	var sc: int = sprint.harvested
	for i in 600:
		steps(sprint, 1, {"move": Vector2(0, 1), "sprint": true})
	ok(sprint.harvested - sc > 30 and s0 - sprint.place().y <= free * float(rows()["player"]["sprint_pct"]) / 100.0 + 0.01 and s0 - sprint.place().y > went, "running, it cuts on (%d) and is no faster than anybody runs (%.1f m)" % [sprint.harvested - sc, s0 - sprint.place().y])
	# each plant with a rest of its own
	var q := with(id)
	q.data[id]["damage"] = 4                         # FIXTURE: a blunt drum, so that a plant is struck many times
	q._add_up()
	steps(q, 1, {"harvest": true})
	steps(q, 240)
	var rest: int = q.value(id + ".cooldown_ticks")
	var last := {}
	var soon := 0
	var off_beat := 0
	for n: Dictionary in blows(q, id):
		soon += int(last.has(n["plant"]) and int(n["tick"]) - int(last[n["plant"]]) < rest)
		off_beat += int(int(n["tick"]) % int(q.value(id + ".every_ticks")) != 0)
		last[n["plant"]] = n["tick"]
	ok(blows(q, id).size() >= 10 and soon == 0 and off_beat == 0, "FIXTURE: standing still with a blunt drum, no plant is struck twice within %d ticks, and only on every %d. tick (%d blows, %d too soon, %d off the beat)" % [rest, q.value(id + ".every_ticks"), blows(q, id).size(), soon, off_beat])
	steps(r, 1, {"harvest": true})
	ok(not r.spinning and said(r, "roll")[-1]["on"] == false, "another press stops it")
	steps(r, 20)
	steps(r, 1, {"harvest": true})
	r.hold("hand")
	ok(not r.spinning and said(r, "roll")[-1]["on"] == false, "put away it stands still")
	r.owned["gearing"] = 1
	r.owned["wide_drum"] = 2
	r.owned["long_drum"] = 2
	r._add_up()
	r.hold(id)
	steps(r, 30)
	stand_before(r, front(r), 0.9)
	ok(r.value(id + ".width_cm") == int(half * 200.0) + 60 and r.under_roller().size() > q.under_roller().size(), "Wide Drum and Long Reach twice: %d cm wide, and %d plants under it where %d were" % [r.value(id + ".width_cm"), r.under_roller().size(), q.under_roller().size()])
	part("roller")

func roller_barriers() -> void:
	var id := "harvest_roller"
	var r := with(id)
	var under: Array = r.under_roller()
	var c: Vector2 = r.field.centre(under[0])
	r._solid(Rect2(c.x - 1.0, c.y + 0.42, 2.0, 0.08), 3.0)      # FIXTURE: a wall between the player and the corn
	ok(r.under_roller().is_empty(), "FIXTURE: with a wall before the drum nothing is under it")
	steps(r, 1, {"harvest": true})
	steps(r, 60)
	ok(r.harvested == 0, "and nothing is cut through it")
	r = with(id, regions_world)
	var shut := shut_plant(r)
	var to: Vector2 = r.field.centre(shut)
	r.pos = Vector3(to.x, r.ground(to), to.y + 1.0)   # FIXTURE: set down right before land that is not open
	r.yaw = 0.0
	var was: PackedByteArray = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	steps(r, 120)
	var lost: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and not r.open_land(p))
	ok(shut >= 0 and lost.is_empty() and r.under_roller().all(func(p: int) -> bool: return r.open_land(p)), "FIXTURE: turning at the border of land that is not open, it cuts nothing of it")
	part("roller_barriers")

func petals() -> void:
	var id := "petal_burst"
	var r := with(id)
	var far := float(r.value(id + ".reach_cm")) / 100.0
	var wide := float(r.data[id]["petal_cm"]) / 100.0
	var lanes: Array = r.petal_lanes()
	var all: Array = r.petals()
	ok(lanes.size() == int(r.value(id + ".lanes")) and all.size() > 10 and all == r.petals(), "%d lanes, and one burst strikes %d plants, the same list each time" % [lanes.size(), all.size()])
	var spread := rad_to_deg(absf((lanes[0] as Vector2).angle_to(lanes[-1])))
	ok(absf(spread - float(r.value(id + ".spread_deg"))) < 0.01 and absf((lanes[lanes.size() / 2] as Vector2).angle_to(r.ahead())) < 0.0001, "the lanes are spread evenly over %d degrees, the middle one straight ahead" % r.value(id + ".spread_deg"))
	var off := 0
	var uniq := {}
	for p: int in all:
		uniq[p] = true
		var to: Vector2 = r.field.centre(p) - r.place()
		off += int(to.length() > far + 0.001 or not lanes.any(func(d: Vector2) -> bool: return to.dot(d) > 0.0 and absf(to.cross(d)) <= wide + 0.001))
	var missed: Array = range(r.field.hp.size()).filter(func(p: int) -> bool:
		var to: Vector2 = r.field.centre(p) - r.place()
		return r.field.hp[p] > 0 and to.length() <= far and not all.has(p) and lanes.any(func(d: Vector2) -> bool: return to.dot(d) > 0.2 and absf(to.cross(d)) <= wide))
	ok(off == 0 and uniq.size() == all.size() and missed.is_empty(), "every one of them nearer than %.2f m to a lane and within %.1f m, none twice (a plant near two lanes is one plant), none on a lane left out" % [wide, far])
	var between: Array = range(r.field.hp.size()).filter(func(p: int) -> bool:
		var to: Vector2 = r.field.centre(p) - r.place()
		return r.field.hp[p] > 0 and to.length() <= far and to.length() > far * 0.6 and absf(r.ahead().angle_to(to)) < deg_to_rad(float(r.value(id + ".spread_deg"))) * 0.5 and not all.has(p))
	ok(between.size() > 3, "it is lanes and not a filled fan: %d plants stand between the lanes, far out, and are not struck" % between.size())
	var seen: int = r.news_count
	steps(r, 1, {"harvest": true})
	ok(blows(r, id, seen).map(func(n: Dictionary) -> int: return n["plant"]) == all and said(r, "petals").size() == 1, "a press is one burst: each is struck once, in the list's order")
	var rest: int = r.value(id + ".cooldown_ticks")
	steps(r, rest - 2, {"harvest": true})
	ok(said(r, "petals").size() == 1, "nothing more for %d ticks" % (rest - 1))
	steps(r, 3, {"harvest": true})
	ok(said(r, "petals").size() == 2 and all.all(func(p: int) -> bool: return r.field.hp[p] == 0), "then the second, and with it all %d are cut" % all.size())
	r = with(id)
	r.owned["quicken"] = 2
	r.owned["bloom"] = 2
	r.owned["stretch"] = 2
	r._add_up()
	ok(r.petal_lanes().size() == lanes.size() + 4 and r.value(id + ".cooldown_ticks") == rest - 16 and r.petals().size() > all.size() and r.value(id + ".reach_cm") == int(far * 100.0) + 160, "More Petals twice: %d lanes; Far Petals twice: %d cm; Quick Bloom twice: %d ticks; and a burst strikes %d" % [r.petal_lanes().size(), r.value(id + ".reach_cm"), r.value(id + ".cooldown_ticks"), r.petals().size()])
	part("petals")

func petal_barriers() -> void:
	var id := "petal_burst"
	var r := with(id)
	var all: Array = r.petals()
	var one: int = all[-1]
	var c: Vector2 = r.field.centre(one)
	var way: Vector2 = (r.place() - c).normalized()
	r._solid(Rect2(c.x + way.x * 0.45 - 0.5, c.y + way.y * 0.45 - 0.06, 1.0, 0.12), 3.0)      # FIXTURE: a wall right before the farthest of them
	ok(not r.petals().has(one), "FIXTURE: a plant on a lane that stands behind a wall is not struck")
	r = with(id, regions_world)
	var shut := shut_plant(r)
	var to: Vector2 = r.field.centre(shut)
	r.pos = Vector3(to.x, r.ground(to), to.y + 1.2)   # FIXTURE: set down right before land that is not open
	r.yaw = 0.0
	var was: PackedByteArray = r.field.hp.duplicate()
	var listed: Array = r.petals().filter(func(p: int) -> bool: return not r.open_land(p))
	steps(r, 1, {"harvest": true})
	var lost: Array = range(was.size()).filter(func(p: int) -> bool: return r.field.hp[p] != was[p] and not r.open_land(p))
	ok(shut >= 0 and lost.is_empty() and listed.is_empty(), "FIXTURE: burst at land that is not open, it harms nothing of it and its list names nothing of it")
	r = with(id)
	r.pos.y += 3.0
	ok(r.petals().is_empty(), "FIXTURE: from over the corn the petals reach none of it")
	part("petal_barriers")

func bag_and_save() -> void:
	for id: String in ["quake_ring", "harvest_roller", "petal_burst"]:
		var r := with(id)
		r.corn = r.carry()
		for i in 8:
			steps(r, 1, {"harvest": i % 2 == 0 or id != "harvest_roller"})
			steps(r, 180)
		ok(r.harvested > 0 and r.corn == r.carry() and r.field.lying + r.falling.size() == r.harvested, "%s with a full bag cuts as always: the bag holds its ten, and all %d lie on the ground" % [id, r.harvested])
	var r := with("quake_ring")
	inside(r)
	steps(r, 1, {"harvest": true})
	steps(r, 8)
	ok(not r.wave.is_empty(), "a farm is put away while the wave goes out")
	var back := again(r)
	ok(var_to_str(back.wave) == var_to_str(r.wave), "opened again the wave is where it was")
	steps(r, 120)
	steps(back, 120)
	ok(back.wave.is_empty() and back.field.hp == r.field.hp and back.harvested == r.harvested, "and both farms end the same")
	var broken: Dictionary = JSON.parse_string(JSON.stringify(Save.plain(with("quake_ring").to_save())))
	var bad := 0
	for shape: Variant in [{"x": 1.0}, {"x": NAN, "z": 0.0, "y": 0.0, "fired": 0}, {"x": 0.0, "z": 0.0, "y": 0.0, "fired": 999999999}, {"x": 0.0, "z": "a", "y": 0.0, "fired": 0}, {"x": 1e9, "z": 0.0, "y": 0.0, "fired": 0}]:
		broken["wave"] = shape
		var opened := let_out(fresh())
		opened.from_save(Save.exact(broken))
		bad += int(not opened.wave.is_empty())
	ok(bad == 0, "a wave of a damaged save is no wave")
	var roll := with("harvest_roller")
	steps(roll, 1, {"harvest": true})
	steps(roll, 30)
	var opened := again(roll)
	var c0: int = opened.harvested
	steps(opened, 60)
	ok(opened.held == "harvest_roller" and not opened.spinning and opened.harvested == c0, "a farm saved while the roller turned is opened with it in the hand, and still")
	var b := with("quake_ring")
	inside(b)
	steps(b, 1, {"harvest": true})
	steps(b, 3)
	b.begin(rows(), 3)
	ok(b.wave.is_empty() and not b.spinning, "a farm begun anew has no wave")
	part("bag_and_save")
