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
	var by_plant := {}
	for n: Dictionary in r.news:
		if n["kind"] in ["hit", "harvested"] and n.get("by") == ID:
			by_plant[n["plant"]] = int(by_plant.get(n["plant"], 0)) + 1
	ok(by_plant.size() == harmed.size() and by_plant.values().all(func(k: int) -> bool: return k == 1), "each of them is struck once, and the farm is told of each once")
	var behind: Array = harmed.filter(func(id: int) -> bool: return r.field.centre(id).y > from.z + 0.001)
	ok(behind.is_empty(), "none of them stands behind the player")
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
	var held := with_lance()
	stand_before(held, front(held), 1.5)
	steps(held, long * 3 + 50, {"harvest": true})       # the button held for half a minute
	ok(beams(held).size() == 1, "the button held for half a minute is one pulse: a press is a pulse, and holding is none (found by the QA of this Step: it was four)")
	var swapped := let_out(fresh())                     # pressed while the hand rests from a blow, the button kept down, and the lance taken up: that press was the hand's
	swapped.tools[ID] = true
	stand_before(swapped, front(swapped), 0.9)
	steps(swapped, 2, {"harvest": true})
	steps(swapped, 3)
	steps(swapped, 2, {"harvest": true})
	steps(swapped, 300, {"harvest": true, "tool": ID})
	ok(swapped.held == ID and beams(swapped).is_empty(), "a press made for the hand while it rested does not fire the lance that is taken up after it (found by the QA of this Step)")
	var taken := let_out(fresh())
	taken.tools[ID] = true
	stand_before(taken, front(taken), 1.5)
	steps(taken, 5, {"harvest": true})                  # the button is down (the hand strikes), and the lance is taken up with it down
	steps(taken, 200, {"harvest": true, "tool": ID})
	ok(taken.held == ID and beams(taken).is_empty(), "taken up with the button already down, it gives none until the button is pressed anew")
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
	# FIXTURE: the same with every fence lying down: the border itself stops the light, and not only the fence that stands on it
	r = with_lance(regions_world)
	for i in r.fence_high.size():
		r.fence_high[i] = 0.0
	r.pos = Vector3(0.4, 0.0, 2.0)
	r.yaw = atan2(-to.x, -to.y)
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	b = beams(r)[0]
	end = v(b["to"])
	there = r.field.at(Vector2(end.x, end.z))
	var reach: Array = r.lane(v(b["from"]), end, float(r.value(ID + ".width_cm")) / 100.0)
	ok(v(b["from"]).distance_to(end) < float(r.value(ID + ".range_m")) - 1.0 and there >= 0 and r.unlocked(r.plan.region_at(there)) and r.field.hp[best] == was[best] and reach.all(r.open_land),
		"FIXTURE: with all fences down the pulse still ends at the border of what is open (after %.1f m), and its lane names no plant beyond it" % v(b["from"]).distance_to(end))
	# and the lane itself, asked straight through the border, names no plant of what is not open (whatever ends the light)
	var near_it: Vector2 = target - to * 14.0           # from open land fourteen metres before the locked corn to fourteen metres into it, a metre over each end's own ground
	var deep: Vector2 = target + to * 14.0
	var through: Array = r.lane(Vector3(near_it.x, r.ground(near_it) + 1.0, near_it.y), Vector3(deep.x, r.ground(deep) + 1.0, deep.y), 1.7)
	var all_there: Array = range(r.field.hp.size()).filter(func(id: int) -> bool: return r.field.hp[id] > 0 and not r.open_land(id) and r.field.centre(id).distance_to(target) < 1.0)
	ok(not all_there.is_empty() and through.all(r.open_land), "FIXTURE: a lane laid straight through the border, over locked corn that stands there (%d plants within a metre of its middle), names none of it (%d of open land)" % [all_there.size(), through.size()])
	# FIXTURE: a wall beside the lane, and one just before the corn: the light goes round neither
	r = with_lance()
	var first: int = front(r)
	stand_before(r, first, 1.5)
	var c: Vector2 = r.field.centre(first)
	r._solid(Rect2(c.x + 0.45, c.y - 40.0, 0.1, 41.0), 4.0)      # a long wall along the right side of the middle column
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	var beyond: Array = range(was.size()).filter(func(id: int) -> bool: return r.field.hp[id] != was[id] and r.field.centre(id).x > c.x + 0.5 and r.field.centre(id).y > c.y - 39.5)      # (beyond the wall's end the light is wide again)
	ok(beyond.is_empty() and int(beams(r)[0]["of"]) > 50, "FIXTURE: a wall along one side of the light keeps the corn behind it (%d cut on this side, %d beyond)" % [beams(r)[0]["of"], beyond.size()])
	r = with_lance()
	stand_before(r, first, 1.5)
	r._solid(Rect2(c.x - 3.0, c.y + 0.45, 6.0, 0.1), 4.0)        # and a wall across, a hand before the first plant
	was = r.field.hp.duplicate()
	steps(r, 1, {"harvest": true})
	ok(r.field.hp == was and int(beams(r)[0]["of"]) == 0, "FIXTURE: a wall across, a hand before the corn, keeps all of it: the light's end is no wider than the light")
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
