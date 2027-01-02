extends "res://tests/kit.gd"
## Step 64 (#297): the solar lance. One pulse of light the way the player looks, long and narrow: every plant in its lane is struck once and no other;
## it has a rest of its own; the ground, a wall and the border of what is open stop it; a full bag stops nothing.
const ID := "solar_lance"

func with_lance(world := Callable()) -> RefCounted:
	var r := let_out(fresh(1, world))
	r.data["player"]["carry"] = 10
	r._add_up()
	r.tools[ID] = true
	r.hold(ID)
	steps(r, 30)
	return r

func beams(r: RefCounted) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "beam")

func v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func _initialize() -> void:
	pulse()
	rest()
	aim()
	stopped()
	bag_and_save()
	done("lance", ["pulse", "rest", "aim", "stopped", "bag_and_save"])

func pulse() -> void:
	var r := with_lance()
	stand_before(r, front(r), 1.5)
	var was: PackedByteArray = r.field.hp.duplicate()
	var cut0: int = r.harvested
	steps(r, 1, {"harvest": true})
	var b := beams(r)
	var from := v(b[0]["from"])
	var to := v(b[0]["to"])
	var wide := float(r.value(ID + ".width_cm")) / 100.0
	ok(b.size() == 1 and absf(from.distance_to(to) - float(r.value(ID + ".range_m"))) < 0.01 and absf(to.y - from.y) < 0.01, "one press is one pulse, straight ahead and as long as the lance reaches: %.1f m" % from.distance_to(to))
	var harmed: Array = []
	var outside: Array = []
	for id in was.size():
		if r.field.hp[id] != was[id]:
			harmed.append(id)
			var c: Vector2 = r.field.centre(id)
			if absf(c.x - from.x) > wide * 0.5 + 0.001 or c.y > from.z + wide * 0.5 or c.y < to.z - wide * 0.5:
				outside.append(id)
	ok(harmed.size() == int(b[0]["of"]) and harmed.size() > 150 and outside.is_empty() and harmed.all(func(id: int) -> bool: return r.field.hp[id] == 0),
		"every plant whose middle lies in the lane, %d of them through rank after rank, is cut by it, and no plant beside or beyond it lost anything (%d outside)" % [harmed.size(), outside.size()])
	var columns := {}
	for id: int in harmed:
		columns[id % r.field.grid] = true
	ok(columns.size() == 3, "the lane is narrow: %d columns of corn, of a light %.1f m wide" % [columns.size(), wide])
	ok(r.harvested - cut0 == harmed.size() and r.falling.size() == harmed.size() and r.corn == 0, "each is counted as cut there and then, and its corn falls where it stood")
	steps(r, int(r.data["plant"]["land_ticks"]) + 2)
	ok(r.field.lying + r.corn == harmed.size(), "and lies there, or is in the bag of who stands on it: %d lie, %d are carried" % [r.field.lying, r.corn])
	var again := with_lance()
	stand_before(again, front(again), 1.5)
	steps(again, 1, {"harvest": true})
	ok(beams(again)[0]["of"] == b[0]["of"] and again.field.hp == r.field.hp or again.field.hp.size() == r.field.hp.size() and beams(again)[0]["to"] == b[0]["to"], "the same press in the same farm is the same pulse")
	part("pulse")

func rest() -> void:
	var r := with_lance()
	stand_before(r, front(r), 1.5)
	steps(r, 1, {"harvest": true})
	var long: int = r.value(ID + ".cooldown_ticks")
	ok(r.lance_at - r.tick in [long - 1, long] and r.ready_at - r.tick <= int(r.data[ID]["after_ticks"]), "the lance rests for %d ticks, and the hand that holds it for %d" % [long, r.ready_at - r.tick])
	steps(r, 3)
	for i in 100:                                       # held, and pressed again and again
		steps(r, 2, {"harvest": true})
		steps(r, 2)
	ok(beams(r).size() == 1, "held or pressed a hundred times while it rests, it gives no second pulse")
	r.hold("hand")
	steps(r, int(r.data["house"]["draw_ticks"]) + 1)
	ok(r.tick >= r.ready_at and r.tick < r.lance_at, "the hand that is taken up meanwhile does not wait for the lance")
	r.hold(ID)
	steps(r, long)
	stand_before(r, front(r), 1.5)
	r.yaw = 0.6
	steps(r, 1, {"harvest": true})
	ok(beams(r).size() == 2, "rested, it gives the next")
	part("rest")

func aim() -> void:
	var r := with_lance()
	var first: int = front(r)
	stand_before(r, first, 1.5)
	r.pitch = 0.4                                       # at the sky
	var was: PackedByteArray = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	var far := 0.0
	var n := 0
	for id in was.size():
		if r.field.hp[id] != was[id]:
			n += 1
			far = maxf(far, r.place().distance_to(r.field.centre(id)))
	var tall := float(r.data["plant"]["height_m"])
	var leaves := (tall - float(r.data["player"]["eye_m"])) / tan(0.4)      # where the light is over the corn
	ok(n > 0 and far <= leaves + 0.6 and int(beams(r)[0]["of"]) == n, "aimed at the sky it cuts what it still passes through, %d plants within %.1f m, and nothing under the light beyond (it leaves the corn at %.1f m)" % [n, far, leaves])
	r = with_lance()
	stand_before(r, front(r), 1.5)
	r.pitch = -0.5                                      # at the ground
	steps(r, 1, {"harvest": true})
	var b: Dictionary = beams(r)[0]
	ok(v(b["from"]).distance_to(v(b["to"])) < 4.0 and absf(v(b["to"]).y) < 0.05 and int(b["of"]) <= 6, "aimed at the ground it ends in the ground, %.1f m away, and cuts the %d it met on the way" % [v(b["from"]).distance_to(v(b["to"])), b["of"]])
	part("aim")

func stopped() -> void:
	var r := with_lance(regions_world)
	r.pos = Vector3(0.0, 0.0, 9.0)                      # in the house, at its back wall
	r.yaw = PI
	r.pitch = 0.0
	for t: Dictionary in r.data["tools"]:
		if t["id"] != "hand":
			r.tools[t["id"]] = true                     # (a press before a stand would take what is on it)
	var was: PackedByteArray = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	var b: Dictionary = beams(r)[0]
	ok(v(b["to"]).z <= float(r.data["house"]["z1"]) + 0.01 and int(b["of"]) == 0 and r.field.hp == was, "a wall stops it: the pulse ends at the back wall of the house (z %.2f) and no corn behind it is touched" % v(b["to"]).z)
	# to the border of what is open: from the hub towards a region that is locked
	var shut := []
	r = with_lance(regions_world)
	var best := -1
	var least := INF
	for id in r.field.hp.size():
		if r.field.hp[id] > 0 and not r.open_land(id) and r.field.centre(id).length() < least:
			least = r.field.centre(id).length()
			best = id
	var target: Vector2 = r.field.centre(best)
	r.pos = Vector3(0.4, 0.0, 2.0)
	var to: Vector2 = (target - r.place()).normalized()
	r.yaw = atan2(-to.x, -to.y)
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	b = beams(r)[0]
	for id in was.size():
		if r.field.hp[id] != was[id] and not r.open_land(id):
			shut.append(id)
	var end := v(b["to"])
	var long: float = v(b["from"]).distance_to(end)
	ok(best >= 0 and shut.is_empty() and r.field.hp[best] == was[best] and long < r.place().distance_to(target) + 0.5,
		"aimed at the nearest corn of a region that is not open (%.0f m away), the pulse ends before it, after %.1f m, and that region loses nothing" % [r.place().distance_to(target), long])
	var there: int = r.field.at(Vector2(end.x, end.z))
	ok(there >= 0 and r.unlocked(r.plan.region_at(there)), "where it ends is still open land")
	part("stopped")

func bag_and_save() -> void:
	var r := with_lance()
	stand_before(r, front(r), 1.5)
	r.corn = r.carry()
	steps(r, 1, {"harvest": true})
	var n: int = beams(r)[0]["of"]
	steps(r, int(r.data["plant"]["land_ticks"]) + 2)
	ok(n > 150 and r.corn == r.carry() and r.field.lying == n, "with a full bag it cuts as it always does: the bag holds its ten, and all %d lie on the ground" % n)
	var text := JSON.stringify(Save.plain(r.to_save()))
	var back := let_out(fresh())
	back.data["player"]["carry"] = 10
	back.from_save(Save.exact(JSON.parse_string(text)))
	ok(back.held == ID and back.lance_at == r.lance_at and back.field.lying == n, "a farm that is saved while the lance rests is read with the lance still resting, and the corn where it lay")
	stand_before(back, front(back), 1.5)
	back.yaw = 0.8
	steps(back, 5, {"harvest": true})
	ok(beams(back).is_empty(), "and gives no pulse before its time")
	part("bag_and_save")
