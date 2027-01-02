extends "res://tests/kit.gd"
## Step 64 (#297): the orbit reapers. A press sets them going and another stops them; while they turn, whoever walks cuts what is within their ring,
## each plant with a rest of its own, never more in a tick than the data says; they go through nothing solid and into no region that is not open;
## putting them away or opening a farm stops them; the player walks as they always walk.
const ID := "orbit_reapers"

func with_reapers(world := Callable()) -> RefCounted:
	var r := let_out(fresh(1, world))
	r.data["player"]["carry"] = 10
	r._add_up()
	r.tools[ID] = true
	r.hold(ID)
	steps(r, 30)
	return r

func into_corn(r: RefCounted) -> void:
	stand_before(r, front(r), 0.6)

func said(r: RefCounted, kind: String) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == kind)

func _initialize() -> void:
	turning()
	ring()
	walking()
	barriers()
	bag_and_save()
	done("orbit", ["turning", "ring", "walking", "barriers", "bag_and_save"])

func turning() -> void:
	var r := with_reapers()
	ok(not r.spinning, "in the hand they are still")
	steps(r, 1, {"harvest": true})
	ok(r.spinning and said(r, "orbit").size() == 1 and said(r, "orbit")[0]["on"] == true, "a press sets them going")
	steps(r, 120, {"harvest": true})
	ok(r.spinning and said(r, "orbit").size() == 1, "the button held does nothing more: nobody has to hold it")
	steps(r, 2)
	steps(r, 1, {"harvest": true})
	ok(not r.spinning and said(r, "orbit").size() == 2, "another press stops them")
	steps(r, 20)
	steps(r, 1, {"harvest": true})
	r.hold("hand")
	ok(not r.spinning and said(r, "orbit")[-1]["on"] == false, "put away, they stand still, and the farm is told")
	r.hold(ID)
	steps(r, 30)
	ok(not r.spinning, "taken up again they are still until they are set going")
	r.hold("hand")
	steps(r, 30)
	stand_before(r, front(r), 0.9)
	steps(r, 2, {"harvest": true})                       # a blow of the hand, a press while it rests, the button kept down, and the reapers taken up
	steps(r, 3)
	steps(r, 2, {"harvest": true})
	steps(r, 200, {"harvest": true, "tool": ID})
	ok(r.held == ID and not r.spinning, "a press made for the hand does not set going the reapers that are taken up after it")
	part("turning")

func ring() -> void:
	var r := with_reapers()
	into_corn(r)
	var was: PackedByteArray = r.field.hp.duplicate()
	var wide := float(r.value(ID + ".radius_cm")) / 100.0
	var rest: int = r.value(ID + ".cooldown_ticks")
	var most: int = r.value(ID + ".most")
	var every: int = r.value(ID + ".every_ticks")
	steps(r, 1, {"harvest": true})
	var seen: int = r.news_count
	var last := {}
	var too_soon := 0
	var too_many := 0
	var off_beat := 0
	for i in 240:
		steps(r, 1)
		var now: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seen and n["kind"] in ["hit", "harvested"] and n.get("by") == ID)
		seen = r.news_count
		too_many += int(now.size() > most)
		off_beat += int(not now.is_empty() and int(now[0]["tick"]) % every != 0)
		for n: Dictionary in now:
			too_soon += int(last.has(n["plant"]) and int(n["tick"]) - int(last[n["plant"]]) < rest)
			last[n["plant"]] = n["tick"]
	var harmed: Array = range(was.size()).filter(func(id: int) -> bool: return r.field.hp[id] != was[id])
	var outside: Array = harmed.filter(func(id: int) -> bool: return r.field.centre(id).distance_to(r.place()) > wide + 0.001)
	var inside: Array = range(was.size()).filter(func(id: int) -> bool: return was[id] > 0 and r.field.centre(id).distance_to(r.place()) <= wide)
	ok(harmed.size() > 8 and outside.is_empty(), "standing in the corn they strike %d plants, every one within their ring of %.1f m" % [harmed.size(), wide])
	ok(inside.all(func(id: int) -> bool: return r.field.hp[id] == 0) and r.harvested == inside.size(), "in four seconds all %d that stood within it are cut, and then there is no more to cut: who stands still gets no more" % inside.size())
	ok(too_soon == 0 and too_many == 0 and off_beat == 0, "no plant is struck twice within %d ticks, never more than %d in a tick, and only on every %d. tick" % [rest, most, every])
	part("ring")

func walking() -> void:
	var cut := {}
	var went := {}
	for how: String in ["walk", "sprint", "jump"]:
		var r := with_reapers()
		into_corn(r)
		steps(r, 1, {"harvest": true})
		var z0: float = r.place().y
		var c0: int = r.harvested
		for i in 600:
			steps(r, 1, {"move": Vector2(0, 1), "sprint": how == "sprint", "jump": how == "jump" and i % 50 == 0})
		cut[how] = r.harvested - c0
		went[how] = z0 - r.place().y
	var free := float(rows()["player"]["walk_mps"]) * 10.0      # what ten seconds of walking are on open ground
	var fast := free * float(rows()["player"]["sprint_pct"]) / 100.0
	ok(cut["walk"] > 150 and went["walk"] > 30.0, "who walks into the corn with them cuts their way: %d plants in ten seconds, %.0f m far" % [cut["walk"], went["walk"]])
	ok(went["walk"] <= free + 0.01 and went["sprint"] <= fast + 0.01 and went["sprint"] >= went["walk"], "and is no faster than anybody walks or runs on open ground (%.1f m of %.1f, running %.1f of %.1f): the blades push nobody" % [went["walk"], free, went["sprint"], fast])
	ok(cut["sprint"] > 150 and cut["jump"] > 100, "running and jumping they go on cutting: %d and %d" % [cut["sprint"], cut["jump"]])
	part("walking")

func barriers() -> void:
	# FIXTURE: a wall put between the player and one plant of the ring
	var r := with_reapers()
	into_corn(r)
	var wide := float(r.value(ID + ".radius_cm")) / 100.0
	var behind := -1
	for id in r.field.hp.size():
		var c: Vector2 = r.field.centre(id)
		if r.field.hp[id] > 0 and absf(c.x - r.place().x) < 0.1 and r.place().y - c.y > 1.5 and r.place().y - c.y < wide:
			behind = id
	var c: Vector2 = r.field.centre(behind)
	r._solid(Rect2(c.x - 0.5, c.y + 0.45, 1.0, 0.1), 3.0)
	steps(r, 1, {"harvest": true})
	steps(r, 180)
	ok(behind >= 0 and r.field.hp[behind] == int(r.data["plant"]["hp"]) and r.harvested > 5, "FIXTURE: a plant of the ring that stands behind a wall is not touched, while %d others are cut" % r.harvested)
	# no region that is not open
	r = with_reapers(regions_world)
	var shut := -1
	var near := INF
	for id in r.field.hp.size():
		if r.field.hp[id] > 0 and not r.open_land(id) and r.field.centre(id).length() < near:
			near = r.field.centre(id).length()
			shut = id
	var to: Vector2 = r.field.centre(shut)
	var was: PackedByteArray = r.field.hp.duplicate()
	r.pos = Vector3(to.x, r.ground(to) , to.y) + Vector3(0.0, 0.0, 0.0)      # FIXTURE: set down right at it, as no walk could bring one there
	steps(r, 1, {"harvest": true})
	steps(r, 120)
	var lost: Array = range(was.size()).filter(func(id: int) -> bool: return r.field.hp[id] != was[id] and not r.open_land(id))
	ok(shut >= 0 and lost.is_empty() and r.field.hp[shut] == was[shut], "FIXTURE: set down in a region that is not open and turning, they cut nothing of it")
	part("barriers")

func bag_and_save() -> void:
	var r := with_reapers()
	into_corn(r)
	r.corn = r.carry()
	steps(r, 1, {"harvest": true})
	steps(r, 240)
	ok(r.harvested > 8 and r.corn == r.carry() and r.field.lying + r.falling.size() == r.harvested, "with a full bag they cut as they always do: the bag holds its ten, and all %d lie on the ground" % r.harvested)
	ok(r.spinning, "they are still turning")
	var back := let_out(fresh())
	back.from_save(Save.exact(JSON.parse_string(JSON.stringify(Save.plain(r.to_save())))))
	ok(back.held == ID and not back.spinning and back.reaped.is_empty(), "a farm that was saved while they turned is opened with them in the hand, and still")
	var c0: int = back.harvested
	steps(back, 60)
	ok(back.harvested == c0, "and nothing is cut until they are set going again")
	part("bag_and_save")
