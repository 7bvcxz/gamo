extends "res://tests/kit.gd"
## Step 39 (#272): the rocket is thrown. It goes where the eye looked when it left, falls as the data says, and nothing steers it; it bursts once, where it
## comes to the ground, to water or to something solid; and what falls is the round patch of cells about that place, nine across: nothing beside it,
## nothing behind a locked fence, nothing twice, and nothing the bag has no room for.
const Throw := preload("res://tests/throw.gd")

func _init() -> void:
	flight()
	angles()
	patch()
	land()
	solid()
	locked()
	fast()
	often()
	bag()
	saved()
	await screen()
	await force()
	done("rocket", ["flight", "angles", "patch", "land", "solid", "locked", "fast", "often", "bag", "saved", "screen", "force"])

func with_rocket(regions := false, change := Callable()) -> RefCounted:
	var r := fresh(1, func(d: Dictionary) -> void:
		if regions:
			regions_world(d)
		if change.is_valid():
			change.call(d))
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	r.hold("rocket")
	steps(r, 20)
	return let_out(r)

func blasts(r: RefCounted, since := 0) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "blast")

func at_of(n: Dictionary) -> Vector3:
	return Vector3(n["at"][0], n["at"][1], n["at"][2])

## One throw from where the player is and looks: the news of its burst, or {} when it left the world. `meanwhile` is done in every tick of its flight.
func throw_one(r: RefCounted, meanwhile := {}) -> Dictionary:
	var since: int = r.news_count
	r.ready_at = 0
	r.holding = false
	steps(r, 1, {"harvest": true})
	var n := 0
	while not r.flying.is_empty() and n < 700:
		steps(r, 1, meanwhile)
		n += 1
	var got := blasts(r, since)
	return got[0] if got.size() == 1 else ({} if got.is_empty() else {"too many": got.size()})

func flight() -> void:
	var r := with_rocket()
	r.pos = Vector3(9.0, 0, 0.4)
	r.yaw = 0.7
	r.pitch = 0.8
	var g := float(r.data["rocket"]["drop_mps2"])
	var look := Basis.from_euler(Vector3(0.8, 0.7, 0.0))
	var from: Vector3 = r.eye() + look * Vector3(0.16, -0.12, -0.8)
	var way := look * Vector3(0, 0, -float(r.data["rocket"]["speed_mps"]))
	steps(r, 1, {"harvest": true})
	ok(r.flying.size() == 1 and told(r).has("fired"), "a press at the open sky: a rocket leaves, though there is no corn before the eyes")
	var worst := 0.0
	var top := 0.0
	r.owned["thrust"] = 2                                   # FIXTURE: everything that could steer it changes while it flies
	r._add_up()
	r.data["rocket"]["drop_mps2"] = 60.0
	var n := 0
	while not r.flying.is_empty():
		n += 1
		steps(r, 1, {"look": Vector2(0.09, -0.05), "move": Vector2(1, 1), "tool": ["hand", "gun", "rake"][n % 3]})
		if not r.flying.is_empty():
			var at: Vector3 = r.rocket_at(r.flying[0], r.tick - int(r.flying[0]["fired"]))
			var t := n / 60.0
			worst = maxf(worst, at.distance_to(from + way * t - Vector3(0, g * t * t / 2.0, 0)))
			top = maxf(top, at.y)
	var hit := at_of(blasts(r)[0])
	ok(worst < 0.002, "for %d ticks it is where a thrown thing is, to %.4f m, whatever is looked at, held, walked and bought meanwhile" % [n, worst])
	var high := from.y + way.y * way.y / (2.0 * g)
	ok(absf(top - high) < 0.03 and hit.y < 0.01, "it goes up to %.1f m and comes down %.1f m away after %.1f s" % [top, Vector2(hit.x - 9.0, hit.z - 0.4).length(), n / 60.0])
	part("flight")

func angles() -> void:
	var r := with_rocket()
	var wrong := ""
	var far := {}
	var longest := 0
	for deg in range(-85, 86, 5):
		for turn in 8:
			r.pos = Vector3(9.0, 0, 0.4)
			r.going = Vector2.ZERO
			r.yaw = TAU * turn / 8.0 + 0.1
			r.pitch = deg_to_rad(deg)
			var says := Throw.lands(r)
			var before: int = r.tick
			var got := throw_one(r)
			longest = maxi(longest, r.tick - before)
			if got.size() < 3 or says.is_empty() or at_of(got).distance_to(says["at"]) > 0.001 or (deg < 0 and r.tick - before > 60):
				wrong = "%d degrees to %d: %s, %s" % [deg, turn, got, says]
			elif got["by"] == "ground" and turn == 0:
				far[deg] = snappedf(Vector2(at_of(got).x - 9.0, at_of(got).z - 0.4).length(), 0.1)
	ok(wrong == "", "at every angle from -85 to 85 degrees and to eight sides: one burst, where the flight ends %s" % wrong)
	ok(far[-85] < 1.0 and far[0] > 8.0 and far[0] < 14.0 and far[45] > 28.0 and far[85] < 9.0, "how far: at the feet %.1f m, level %.1f, at 45 degrees %.1f, almost straight up %.1f" % [far[-85], far[0], far[45], far[85]])
	ok(longest < 240, "the longest of them takes %.1f s" % (longest / 60.0))
	part("angles")

## Every rocket against a reckoning of its own, over the whole world of plants.
func patch() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 272
	var r := with_rocket()
	var f: RefCounted = r.field
	var planted: Array = []
	for id in range(0, f.hp.size(), 3):
		if f.hp[id] > 0:
			planted.append(id)
	var wrong := ""
	var most := 0
	var partial := 0
	var in_corn := 0
	for n in 160:
		if n % 40 == 0:                                      # whole corn again
			r = with_rocket()
			f = r.field
			if n >= 80:
				r.owned["blast"] = 1                          # FIXTURE: the larger one
				r._add_up()
		var c: Vector2 = f.centre(planted[dice.randi() % planted.size()])
		var id: int = f.at(c)
		if n % 4 == 3:
			for dz in range(-7, 8):
				for dx in range(-7, 8):
					var o: int = id + dz * f.grid + dx
					if o >= 0 and o < f.hp.size() and f.hp[o] > 0:
						f.hp[o] = 0 if dice.randi() % 10 < 3 else [100, 60, 20, 1][dice.randi() % 4]
			r._regrow(f.hp)
		r.pos = Vector3(c.x, 0, c.y)
		r.yaw = dice.randf() * TAU
		r.pitch = [-1.3, -0.5, -0.1, 0.0, 0.4, 1.0, 1.35][n % 7]
		var hp: PackedByteArray = f.hp.duplicate()
		var cut: PackedInt32Array = f.cut.duplicate()
		var had: int = r.harvested
		var got := throw_one(r, {"tool": ["rocket", "hand", "vacuum"][n % 3]})
		r.held = "rocket"
		if got.size() < 3:
			wrong = "%d: %s" % [n, got]
			continue
		if got["by"] != "ground":
			continue
		in_corn += 1
		var at := at_of(got)
		var reach := (9 if n < 80 else 11) * 0.8 * 0.5
		var fell := 0
		for o in f.hp.size():                                # a cell is struck when its middle lies in the circle about the middle of the cell that was hit
			if hp[o] == 0:
				continue
			var p: Vector2 = f.centre(o)
			var m := Vector2(floorf(at.x / 0.8) * 0.8 + 0.4, floorf(at.z / 0.8) * 0.8 + 0.4)
			if p.distance_to(m) < reach + 0.001:
				hp[o] = 0
				cut[f.cluster_of[o] - 1] += 1
				fell += 1
		most = maxi(most, fell)
		partial += int(fell < (69 if n < 80 else 97))
		if f.hp != hp or f.cut != cut or r.harvested != had + fell or int(got["of"]) != fell:
			wrong = "%d: %d fell, the reckoning says %d, at %s" % [n, r.harvested - had, fell, at]
	ok(wrong == "" and in_corn > 120, "%d seeded rockets out of the middle of the corn, each compared over the whole world: the circle of cells about the one it came down on, and nothing else %s" % [in_corn, wrong])
	ok(most == 97 and partial > 30, "up to %d at once with the larger one, and %d on ground with less" % [most, partial])
	r = with_rocket()
	f = r.field
	var id := -1
	for k in range(0, f.hp.size(), 5):
		if r.patch(Vector2i(k % f.grid, k / f.grid), [15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15]).all(f.standing):
			id = k
			break
	var c: Vector2 = f.centre(id)
	var firsts := {}
	for nudge: Vector2 in [Vector2.ZERO, Vector2(0.399, 0.399), Vector2(-0.399, 0.399), Vector2(0.399, -0.399), Vector2(-0.399, -0.399)]:
		var hp: PackedByteArray = f.hp.duplicate()
		r._burst({"way": [0.3, -5.0, 1.0], "fired": r.tick}, {"at": Vector3(c.x + nudge.x, 0.0, c.y + nudge.y), "by": "ground"})
		var gone: Array = range(f.hp.size()).filter(func(o: int) -> bool: return f.hp[o] != hp[o])
		firsts[str(gone)] = gone.size()
		r._regrow(hp)
	ok(firsts.size() == 1 and firsts.values()[0] == 69, "wherever in one cell it comes down, it is the same 69 plants")
	var disc: Array = r.disc(9)
	ok(disc == [5, 7, 9, 9, 9, 9, 9, 7, 5] and r.disc(11) == [5, 7, 9, 11, 11, 11, 11, 11, 9, 7, 5] and r.disc(1) == [1] and r.rows("rocket") == disc, "nine across and round: %s" % [disc])
	r._burst({"way": [0.3, -5.0, 1.0], "fired": r.tick}, {"at": Vector3(c.x + 0.401, 0.0, c.y), "by": "ground"})
	ok(not f.standing(id + 5) and f.standing(id - 4) and f.standing(id + 6), "and a hair over the edge it is the next cell's 69")
	var there: Array = r.patch(Vector2i(0, 0), r.rows("rocket"))
	ok(there.size() == 22 and there.all(func(o: int) -> bool: return o >= 0 and o < f.hp.size()) and r.patch(Vector2i(-9, 4), r.rows("rocket")).is_empty(), "in the corner of the world the patch is what is left of it, and beyond it there is none")
	part("patch")

## Hills, the bridge and the water of the world that is published.
func land() -> void:
	var r := with_rocket(true)
	var dice := RandomNumberGenerator.new()
	dice.seed = 39
	var off := 0.0
	var by := {}
	var steep := 0.0
	var high := 0.0
	var wrong := ""
	for n in 260:
		var p := Vector2(dice.randf_range(-130, 130), dice.randf_range(-130, 130))
		if not r.plan.walkable(r.field.at(p)):
			continue
		r.pos = Vector3(p.x, r.ground(p), p.y)
		r.yaw = dice.randf() * TAU
		r.pitch = dice.randf_range(-1.2, 1.3)
		r.news.clear()
		var got := throw_one(r)
		if got.is_empty():
			continue
		if got.has("too many"):
			wrong = "burst %d times" % got["too many"]
			continue
		by[got["by"]] = int(by.get(got["by"], 0)) + 1
		if got["by"] == "ground":
			var at := at_of(got)
			off = maxf(off, absf(at.y - r.ground(Vector2(at.x, at.z))))
			steep = maxf(steep, r.plan.slope(Vector2(at.x, at.z)))
			high = maxf(high, at.y)
	ok(wrong == "" and by["ground"] > 120 and off < 0.02, "over the hills: %s, and on the ground to %.3f m %s" % [by, off, wrong])
	ok(steep > 0.3 and high > 2.0, "slopes of up to %.2f and ground up to %.1f m high among them" % [steep, high])
	var plan: RefCounted = r.plan
	var deck := -1
	var pool := -1
	for c in plan.ground.size():
		var p: Vector2 = r.field.centre(c)
		if deck < 0 and plan.ground[c] == plan.BRIDGE and plan.height(p) < plan.ground_is("water_m") - 0.3:
			deck = c
		if pool < 0 and plan.ground[c] == plan.WATER and plan.height(p) < plan.ground_is("water_m") - 1.0:
			pool = c
	for row: Array in [["bridge", deck, plan.ground_is("bridge_m"), "ground"], ["water", pool, plan.ground_is("water_m"), "water"]]:
		var p: Vector2 = r.field.centre(row[1])
		var met: Dictionary = r._stopped(Vector3(p.x, 9.0, p.y), Vector3(p.x, -9.0, p.y))
		ok(met["by"] == row[3] and absf((met["at"] as Vector3).y - float(row[2])) < 0.02, "over the %s it bursts on it, at %.2f m, and not on the bed under it at %.2f" % [row[0], (met["at"] as Vector3).y, plan.height(p)])
	part("land")

func solid() -> void:
	var r := with_rocket(true)
	for t: Dictionary in r.data["tools"]:                   # all of them the player's: a press before a stand would take what is on it, and throw nothing (the lance stands in the middle of the back row since #297)
		if t["id"] != "hand":
			r.tools[t["id"]] = true
	r.pos = Vector3(0.0, 0, 9.0)                            # in the house
	for row: Array in [["the roof from within", 0.0, 0.9, 3.0, 6.5], ["the back wall", PI, 0.0, 1.0, 2.0], ["the roof over the back wall", PI, 1.2, 3.2, 6.5]]:
		r.yaw = row[1]
		r.pitch = row[2]
		var got := throw_one(r)
		ok(got.get("by", "") == "wall" and at_of(got).y > row[3] and at_of(got).y < row[4] and absf(at_of(got).x) < 6.0 and at_of(got).z > 3.7 and at_of(got).z < 14.3, "in the house: %s stops it, %.1f m up" % [row[0], at_of(got).y])
	r.pitch = 0.0
	r.yaw = 0.0
	var out := throw_one(r)
	ok(out["by"] == "ground" and at_of(out).z < 4.0, "and through the open front it leaves")
	r.pos = Vector3(0.0, 0, -4.0)
	r.yaw = PI
	r.pitch = 1.0
	var down := {}
	for deg in range(20, 89, 2):                           # over the yard, onto the house
		r.pitch = deg_to_rad(deg)
		var got := throw_one(r)
		if got.get("by", "") == "wall" and at_of(got).y > 3.3:
			down = got
	ok(not down.is_empty() and at_of(down).y <= 6.41, "one that comes down on the house bursts on its roof, %.1f m up" % (at_of(down).y if not down.is_empty() else -1.0))
	var hits := 0
	var tried := 0
	for l: Dictionary in r.landmarks:
		var box: Rect2 = l["solid"]
		var c := box.get_center()
		var top: float = float(l["high"]) + r.ground(c)
		tried += 1
		var met: Dictionary = r._stopped(Vector3(c.x, top + 6.0, c.y), Vector3(c.x, r.ground(c) - 1.0, c.y))
		hits += int(met.get("by", "") == "wall" and absf((met["at"] as Vector3).y - top) < 0.05)
	ok(tried > 20 and hits == tried, "every one of the %d trees and rocks stops what falls on it, at its own height" % tried)
	r.pos = beside(r, "machine", 2.0)
	r.yaw = 0.0
	r.pitch = 0.0
	var before: PackedByteArray = r.field.hp.duplicate()
	var got := throw_one(r)
	ok(got["by"] == "wall" and at_of(got).z > float(r.data["machine"]["z"]) and at_of(got).distance_to(r.eye()) < 2.0, "the machine stops it before the player's nose")
	r.field.hp = before
	r.pos = beside(r, "machine", 1.3)
	r.news.clear()
	r.ready_at = 0
	steps(r, 1, {"harvest": true})
	ok(r.flying.is_empty() and blasts(r).size() == 1 and blasts(r)[0]["by"] == "wall", "and where there is no room for it to leave it bursts at once, and never on the other side")
	var d: Dictionary = r.data["dummies"][0]
	r.pos = Vector3(d["x"], 0, float(d["z"]) + 4.0)
	r.pitch = -0.02
	got = throw_one(r)
	ok(got.get("by", "") == "dummy" and told(r).has("bonk"), "a dummy stops it, and rocks")
	part("solid")

## Nothing of a region that is locked, and nothing outside the enclosure a farm begins in: from every side, at every angle, over the fence and into it.
func locked() -> void:
	var r := with_rocket(true)
	var home: int = r.plan.place("homestead")
	var mine := func(o: int) -> bool: return r.plan.region_at(o) == home
	var before: PackedByteArray = r.field.hp.duplicate()
	var beyond := 0
	var stopped := 0
	var landed := 0
	var counted := 0                                        # plants the bursts said they struck
	var under := 0                                          # plants of a locked region that stood in a patch
	var along: Array = []                                   # a place every seven metres of every piece of fence
	for piece: Dictionary in r.fences:
		var one: Rect2 = piece["rect"]
		for i in maxi(1, int(maxf(one.size.x, one.size.y) / 7.0)):
			along.append([one, one.position + one.size * ((i + 0.5) / maxi(1, int(maxf(one.size.x, one.size.y) / 7.0)))])
	for spot: Array in along:
		var rect: Rect2 = spot[0]
		var c: Vector2 = spot[1]
		for side: float in [-1.0, 1.0]:
			var out := (Vector2(side, 0) if rect.size.x < rect.size.y else Vector2(0, side))
			var p := c + out * 3.0
			if not mine.call(r.field.at(p)) or not r.plan.walkable(r.field.at(p)):
				continue
			for pitch: float in [-0.35, 0.0, 0.5, 1.1]:
				r.pos = Vector3(p.x, r.ground(p), p.y)
				r.yaw = atan2(out.x, out.y)
				r.pitch = pitch
				var got := throw_one(r)
				if got.has("by"):
					stopped += int(got["by"] == "wall")
					landed += int(got["by"] == "ground" and not mine.call(r.field.at(Vector2(got["at"][0], got["at"][2]))))
					counted += int(got["of"])
					under += r.patch(Vector2i(r.field.column(got["at"][0]), r.field.column(got["at"][2])), r.rows("rocket")).filter(func(o: int) -> bool: return r.field.standing(o) and not mine.call(o)).size()
	for o in before.size():
		if before[o] != r.field.hp[o] and not mine.call(o):
			beyond += 1
	ok(landed > 20 and stopped > 20 and beyond == 0, "at the locked fences of Homestead: %d rockets burst on the fence and %d behind it, and not a plant there lost anything" % [stopped, landed])
	ok(under > 0 and counted == r.harvested, "and none of the %d that stood under them was counted, or was given a place in the bag: %d struck, %d brought in" % [under, counted, r.harvested])
	var gates: Array = r.plan.gates
	ok(r.keys_spent() == 0 and gates.size() == 3 and r.pos.y == r.ground(r.place()), "no gate was opened by it, and nobody was moved")
	var s := with_rocket(true)
	s.pen_at = s.PEN_STANDS
	var whole: PackedByteArray = s.field.hp.duplicate()
	var far := 0
	var said := 0
	for turn in 24:
		for pitch: float in [-0.6, 0.0, 0.3, 0.8, 1.3]:
			s.pos = Vector3(8.0, 0, 1.5)
			s.yaw = TAU * turn / 24.0
			s.pitch = pitch
			var got := throw_one(s)
			far += int(got.has("at") and not s.in_pen(Vector2(got["at"][0], got["at"][2])))
			said += int(got.get("of", 0))
	var lost := range(whole.size()).filter(func(o: int) -> bool: return whole[o] != s.field.hp[o])
	ok(far > 40 and lost.size() > 20 and said == s.harvested and lost.all(func(o: int) -> bool: return s.field.cluster_of[o] == s.pen_field() + 1) and s.penned(), "within the first enclosure: %d came down outside it, and what fell are %d plants of the first field" % [far, lost.size()])
	var plant := -1
	for o in range(0, whole.size(), 7):
		if whole[o] > 0 and r.plan.region_at(o) == r.plan.place("hills"):
			plant = o
			break
	var p: Vector2 = r.field.centre(plant)
	for open: bool in [false, true]:                        # FIXTURE: one that falls out of the sky on the Hills' corn, and what is asked is asked when it lands
		r.flying = [{"from": [p.x, 30.0, p.y], "way": [0.0, 0.0, 0.0], "drop": 14.0, "fired": r.tick}]
		steps(r, 20)
		if open:
			r.ledger["opened"] = [gates[0]["id"]]
			r.ledger["crossed"] = [gates[0]["id"]]
		steps(r, 300)
		ok(r.field.standing(plant) != open, "corn of a region %s" % ("whose gate was opened and passed while the rocket was in the air falls" if open else "that is locked stands under a rocket out of the sky"))
	part("locked")

## However fast, nothing is jumped over: the way of a tick is asked and not its end.
func fast() -> void:
	var r := with_rocket(true, func(d: Dictionary) -> void: d["rocket"]["speed_mps"] = 900.0)      # FIXTURE: fifteen metres in a tick
	for t: Dictionary in r.data["tools"]:                   # (as in solid(): a press before a stand would take what is on it)
		if t["id"] != "hand":
			r.tools[t["id"]] = true
	r.pos = Vector3(0.0, 0, 9.0)
	var out := 0
	for turn in range(-15, 16):                            # to the back and to the sides: the front is open
		r.yaw = PI + TAU * turn / 48.0
		r.pitch = 0.3 if turn % 2 == 0 else 1.2
		var got := throw_one(r)
		out += int(not got.has("at") or at_of(got).z > 14.3 or absf(at_of(got).x) > 7.1)
	ok(out == 0, "at 900 m/s, from within the house: none gets through a wall or the roof")
	var over := 0
	r.pos = Vector3(9.0, 0, 0.4)
	for turn in 48:
		r.yaw = TAU * turn / 48.0
		r.pitch = -0.06
		var got := throw_one(r)
		if got.get("by", "") == "ground":
			over += int(absf(at_of(got).y - r.ground(Vector2(at_of(got).x, at_of(got).z))) > 0.05)
	ok(over == 0, "nor under the ground")
	part("fast")

func often() -> void:
	var r := with_rocket()
	r.pos = Vector3(9.0, 0, 0.4)
	r.pitch = 1.3
	r.ready_at = 0
	var since: int = r.news_count
	var at: Array = []
	for i in 605:
		var seen: int = r.news_count
		steps(r, 1, {"harvest": true})
		if told(r, seen).has("fired"):
			at.append(i)
	ok(at == [0, 120, 240, 360, 480, 600], "the button held at the sky: one every two seconds, and not one the less because another is still in the air: %s" % [at])
	steps(r, 400)
	ok(r.flying.is_empty() and told(r, since).count("fired") == 6 and told(r, since).count("blast") == 6, "six went up and six came down")
	r = with_rocket(false, func(d: Dictionary) -> void: d["rocket"]["cooldown_ticks"] = 1)
	r.pos = Vector3(9.0, 0, 0.4)
	r.pitch = 1.3
	var most := 0
	since = r.news_count
	for i in 60:
		steps(r, 1, {"harvest": true})
		most = maxi(most, r.flying.size())
	ok(most == int(r.data["rocket"]["most"]) and told(r, since).count("fired") == most and r.tick >= r.ready_at, "however quick the hand, never more than %d in the air, and the next stays ready" % most)
	steps(r, 400)
	ok(r.flying.is_empty(), "and none stays there")
	var lost := 0
	for turn in 16:                                        # out of the world, and with no ground to come down on
		r.pos = Vector3(139.0, 0, 139.0)
		r.yaw = TAU * turn / 16.0
		r.pitch = 0.7
		r.ready_at = 0
		var before: int = r.news_count
		steps(r, 1, {"harvest": true})
		steps(r, 400)
		lost += int(told(r, before).count("blast") == 0)
	ok(r.flying.is_empty() and lost > 3, "%d of 16 left the world, and are gone" % lost)
	var up := {"from": [0.0, 5.0, 0.0], "way": [0.0, 900.0, 0.0], "drop": 0.5, "fired": r.tick}
	r.flying = [up]
	steps(r, int(r.data["rocket"]["life_ticks"]) + 1)
	ok(r.flying.is_empty(), "nor does one fly for longer than %d s, whatever threw it" % (int(r.data["rocket"]["life_ticks"]) / 60))
	r = with_rocket()
	since = r.news_count
	r.tools = {}
	r.hold("hand")
	steps(r, 60, {"harvest": true})
	steps(r, 5, {"tool": "rocket"})
	ok(r.held == "hand" and not told(r, since).has("fired"), "without a rocket of one's own none is fired")
	# the press that takes it from its stand is not the press that fires it
	r = fresh()
	r.pos = Vector3(r.stand(r.tool("rocket")).x, 0, r.stand(r.tool("rocket")).y - 1.5)
	r.yaw = PI
	steps(r, 1)
	since = r.news_count
	steps(r, 90, {"harvest": true})
	ok(r.owns("rocket") and r.held == "rocket" and not told(r, since).has("fired"), "the press that takes it from its stand does not fire it in the house, however long it is held")
	steps(r, 1)
	steps(r, 1, {"harvest": true})
	ok(told(r, since).count("fired") == 1, "the next one does")
	part("often")

func bag() -> void:
	var r := with_rocket()
	r.data["player"]["carry"] = 10
	var f: RefCounted = r.field
	var id: int = range(f.hp.size()).filter(func(o: int) -> bool: return f.hp[o] > 0 and r.patch(r.cell_of(o), r.rows("rocket")).all(f.standing))[40]
	r.corn = 7
	r.pos = Vector3(f.centre(id).x, 0, f.centre(id).y)
	r.pitch = -1.45
	var before: PackedByteArray = f.hp.duplicate()
	var got := throw_one(r)
	var gone: Array = range(before.size()).filter(func(o: int) -> bool: return before[o] != f.hp[o])
	var mid: Vector2i = Vector2i(f.column(at_of(got).x), f.column(at_of(got).z))
	var near: Array = r.patch(mid, r.rows("rocket"))
	near.sort_custom(func(a: int, b: int) -> bool: return [(r.cell_of(a) - mid).length_squared(), a] < [(r.cell_of(b) - mid).length_squared(), b])
	near.sort()
	ok(got["of"] == 69 and gone == near and r.harvested == 69 and r.corn >= 7, "with three places left in the bag it fells all 69 (#279): what falls to the ground needs no place")
	var lands := int(r.data["plant"]["land_ticks"])
	steps(r, lands + 40)
	ok(r.corn == 10 and r.field.lying == 66 and r.falling.is_empty(), "three of them go into the bag of the one who stands there, 66 lie")
	var since: int = r.news_count
	r.ready_at = 0
	steps(r, 1)
	steps(r, 30, {"harvest": true})
	ok(told(r, since).count("fired") == 1, "with a full bag it leaves as it always does")
	steps(r, 300)
	ok(r.corn == 10 and r.field.lying == r.harvested - 3 and r.falling.is_empty(), "and what it cuts lies: %d" % r.field.lying)
	part("bag")

## A farm put away with rockets in the air goes on as if it had not been; and it gains nothing by that.
func saved() -> void:
	var r := with_rocket(true)
	r.owned = {"reload": 2, "thrust": 2}
	r._add_up()
	r.pos = Vector3(9.0, 0, 0.4)
	r.pitch = 1.1
	r.yaw = 1.0
	r.ready_at = 0
	steps(r, 200, {"harvest": true})
	ok(r.flying.size() >= 2, "%d in the air" % r.flying.size())
	Save.write(r.to_save(), "user://rocket.json")
	var again := fresh(1, regions_world)
	again.from_save(Save.read("user://rocket.json"))
	ok(again.flying == r.flying and again.ready_at == r.ready_at and again.tick == r.tick, "they are there again, and the next is ready no sooner")
	var had: int = r.news_count
	for q: RefCounted in [r, again]:
		steps(q, 500, {"harvest": true})
	var places := func(q: RefCounted) -> Array: return blasts(q).slice(-5).map(func(n: Dictionary) -> Array: return [n["at"], n["of"], n["tick"]])
	ok(r.news_count > had and places.call(again) == places.call(r) and again.field.hp == r.field.hp and again.corn == r.corn, "500 ticks later both farms are the same: every rocket came down once, on the same spot")
	var whole: Dictionary = r.to_save()
	var good := {"from": [9.0, 2.0, 0.0], "way": [1.0, 9.0, 0.0], "drop": 14.0, "fired": int(r.tick) - 5}
	var odd := func(flying: Variant) -> int:
		var q := fresh(1, regions_world)
		var s := whole.duplicate(true)
		s["flying"] = flying
		q.from_save(s)
		var n: int = q.flying.size()
		steps(q, 700)
		return n if q.flying.is_empty() else -1
	var bad: Array = [3, "x", {}, {"from": [1, 2], "way": [1, 2, 3], "drop": 1, "fired": 0}]
	for change: Dictionary in [{"from": [NAN, 0.0, 0.0]}, {"way": [INF, 0.0, 0.0]}, {"way": "x"}, {"drop": 0.0}, {"drop": -3.0}, {"fired": int(r.tick) + 500}, {"fired": -100000}, {"fired": null}]:
		var b := good.duplicate()
		b.merge(change, true)
		bad.append(b)
	ok(odd.call(bad) == 0 and odd.call(bad + [good]) == 1, "of what a spoiled save says is in the air only what can be is")
	var many: Array = []
	many.resize(500)
	many.fill(good)
	ok(odd.call(many) == int(r.data["rocket"]["most"]), "and never more than may be")
	ok(odd.call({"to": 5000, "yaw": 0.3, "from": [1.0, 1.0, 1.0], "fired": int(r.tick) - 3, "lands": int(r.tick) + 9}) == 0, "one that 0.1.11 left on its way to a plant is not there; the rest of that farm is")
	part("saved")

func screen() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.new_game(true)
	await process_frame
	var r: RefCounted = main.rules
	main.set_physics_process(false)
	r.pen_at = r.PEN_GONE
	r.tools = {"rocket": true}
	r.hold("rocket")
	r.data["player"]["carry"] = 100000
	var fl: Node3D = main.view._flights
	var shown := func() -> int: return fl._rockets.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()
	r.pos = Vector3(9.0, 0, 0.4)
	r.data["rocket"]["cooldown_ticks"] = 14
	var wrong := ""
	var puffs := 0
	var both := 0
	for i in 700:
		r.pitch = [PI * 0.5, 1.3, -PI * 0.5, 0.3, 0.0][(i / 40) % 5]
		r.yaw = i * 0.013
		r.step(want({"harvest": i < 560}))
		fl.show_tick()
		puffs = maxi(puffs, fl._puffs.visible_instance_count)
		both = maxi(both, fl._waves.filter(func(m: MeshInstance3D) -> bool: return m.visible).size())
		if shown.call() != r.flying.size() or fl._puffs.visible_instance_count > fl._puffs.instance_count or fl._rockets.any(func(m: MeshInstance3D) -> bool: return m.visible and not m.transform.is_finite()) or fl.shake > 0.0145:
			wrong = "tick %d: %d in the air, %d seen" % [i, r.flying.size(), shown.call()]
	ok(wrong == "" and both == 2, "every rocket in the air is seen, straight up and straight down too; at most %d puffs of %d %s" % [puffs, fl._puffs.instance_count, wrong])
	r.pitch = 1.2
	r.ready_at = 0
	steps(r, 1)
	steps(r, 1, {"harvest": true})
	fl.show_tick()
	ok(shown.call() == 1, "one more in the air")
	main.new_game(true)
	await process_frame
	ok(main.rules.flying.is_empty() and main.view._flights._rockets.all(func(m: MeshInstance3D) -> bool: return not m.visible), "a new farm has none of the old one's in its sky")
	# how far away it is, is seen and heard
	var sound: Node = main.sound
	var near := {"kind": "blast", "at": [main.rules.eye().x, 0.0, main.rules.eye().z]}
	var away := {"kind": "blast", "at": [main.rules.eye().x + 90.0, 0.0, main.rules.eye().z]}
	ok(sound._from_afar(main.rules, near, 80.0) == 1.0 and sound._from_afar(main.rules, away, 80.0) == 0.25 and sound._from_afar(main.rules, {"kind": "fired"}, 80.0) == 1.0, "a burst at the feet is heard whole, one across the fields a quarter of it")
	part("screen")

## What a tool does is seen the way it works (the owner, 2026-12-31): a burst throws outwards and reaches what is near first, a rake lays its plants along
## the sweep, a vacuum draws them to its mouth and never through the eye, a hand pushes away. Read from what is sent to the card.
func force() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var v: Node3D = main.view
	for tool: String in ["hand", "rake", "vacuum", "rocket"]:
		main.new_game(true)
		await process_frame
		main.set_physics_process(false)
		var r: RefCounted = main.rules
		r.pen_at = r.PEN_GONE
		r.data["player"]["carry"] = 100000
		r.tools = {"rake": true, "vacuum": true, "rocket": true}
		r.held = tool
		for id in r.field.cells_of(r.pen_field()):
			r.field.hp[id] = 1                                   # FIXTURE: each blow fells
		r.pos = Vector3(-0.8, 0, 1.0)
		r.yaw = 0.0
		r.pitch = -0.45 if tool == "rocket" else 0.0
		steps(r, 2)
		var had: int = r.news_count
		steps(r, 1, {"harvest": true})
		var fell: Array = []
		for t in 60:
			fell = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "harvested" and int(n["seq"]) > had)
			if not fell.is_empty():
				break
			steps(r, 1)
		var early := {}                                          # plant -> how far it leans a few ticks after the blow
		var least := INF                                         # the nearest any stem came to the eye
		var way := {}
		var broken := 0
		for n: Dictionary in fell:
			for age in range(0, v.FALL_TICKS + int(v.LATE)):
				var stem: Transform3D = v.stem_at(n, clampf((age - v.late(n)) / v.FALL_TICKS, 0.0, 1.0))
				var up: Vector3 = stem.basis.y
				broken += 0 if stem.is_finite() else 1
				for part: float in [0.6, 1.2, 1.8]:
					least = minf(least, r.eye().distance_to(stem.origin + up * part))
				if age == 10:
					early[n["plant"]] = Vector2(up.x, up.z).length()
				elif age == 18:
					way[n["plant"]] = Vector2(up.x, up.z).normalized()
		v.show_tick()
		broken += int(v._stems.visible_instance_count != fell.size())
		var wanted := func(id: int) -> Vector2:
			var at: Vector2 = r.field.centre(id)
			match tool:
				"rake":
					return Vector2.LEFT
				"vacuum":
					return (r.place() - at).normalized()
				"rocket":
					return (at - Vector2(fell[0]["from"][0], fell[0]["from"][1])).normalized()
			return (at - r.place()).normalized()
		var worst := 1.0
		for id: int in way:
			if tool != "rocket" or r.field.centre(id).distance_to(Vector2(fell[0]["from"][0], fell[0]["from"][1])) > 1.2:
				worst = minf(worst, (way[id] as Vector2).dot(wanted.call(id)))
		var many := {"hand": 1, "rake": 9, "vacuum": 12, "rocket": 40}
		ok(fell.size() >= many[tool] and way.size() >= many[tool] / 2 and worst > 0.8 and broken == 0, "%s: %d plants, each goes the way it is pushed (the worst %.2f of 1)" % [tool, fell.size(), worst])
		if tool == "vacuum":
			ok(least > 0.45, "and no stem comes nearer to the eye than %.2f m" % least)
		if tool == "rocket":
			var mid := Vector2(fell[0]["from"][0], fell[0]["from"][1])
			var near: Array = early.keys().filter(func(id: int) -> bool: return r.field.centre(id).distance_to(mid) < 1.4)
			var edge: Array = early.keys().filter(func(id: int) -> bool: return r.field.centre(id).distance_to(mid) > 3.0)
			var first: float = near.reduce(func(m: float, id: int) -> float: return minf(m, early[id]), INF)
			var last: float = edge.reduce(func(m: float, id: int) -> float: return maxf(m, early[id]), 0.0)
			ok(near.size() > 4 and edge.size() > 10 and first > 0.2 and last < first * 0.5, "a sixth of a second after it what stood by the burst leans %.2f at least, and its edge %.2f at most" % [first, last])
	# a popcorn that hits corn: its leaves shake the way it flew, and it is not hurt
	main.new_game(true)
	await process_frame
	main.set_physics_process(false)
	var g: RefCounted = main.rules
	g.pen_at = g.PEN_GONE
	g.tools = {"gun": true}
	g.held = "gun"
	g.ammo = 5
	g.clip = 5
	g.pos = Vector3(-0.8, 0, 1.0)
	g.yaw = 0.0
	g.pitch = -0.1
	var before: PackedByteArray = g.field.hp.duplicate()
	steps(g, 2)
	steps(g, 1, {"harvest": true})
	var shook := 0.0
	var told := false
	for t in 40:
		steps(g, 1)
		v.show_tick()
		var spent: Array = g.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "spent" and n["by"] == "corn")
		if not spent.is_empty():
			told = true
			var push: Vector2 = (v.corn.material as ShaderMaterial).get_shader_parameter("gust_to")[0]
			shook = maxf(shook, push.dot(Vector2(spent[0]["way"][0], spent[0]["way"][2]).normalized()))
	var after: PackedByteArray = g.field.hp.duplicate()
	ok(told and shook > 0.6 and before == after, "a popcorn shakes the corn it hits, the way it flew (%.2f), and hurts none" % shook)
	part("force")
