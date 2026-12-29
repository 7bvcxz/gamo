extends "res://tests/kit.gd"
## Step 08: the popcorn gun and the rocket. One corn is seven popcorn, whatever is done in between; popcorn harms nothing; and a rocket strikes the
## plants of its footprint once, a hundred each, and nothing else in the world.

func _init() -> void:
	seven()
	mash()
	air()
	blast()
	many()
	edges()
	saved()
	done("range", ["seven", "mash", "air", "blast", "many", "edges", "saved"])

func holding(tool: String, corn := 0) -> RefCounted:
	var r := fresh()
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	r.held = tool
	r.corn = corn
	return r

func count(r: RefCounted, kind: String, since := 0) -> int:
	return told(r, since).count(kind)

func seven() -> void:
	var r := holding("gun")
	r.popcorn = 50
	r.yaw = PI * 0.5
	steps(r, 30, {"harvest": true})
	ok(r.ammo == 0 and r.shots.is_empty() and count(r, "shot") == 0 and count(r, "empty") == 1, "without corn nothing is loaded and nothing flies, and it is said once for one press")
	ok(r.popcorn == 50, "the popcorn in the bag is not ammunition")
	steps(r, 1)
	r.corn = 1
	steps(r, 1, {"harvest": true})
	ok(r.corn == 0 and r.ammo == 7 and count(r, "shot") == 0, "one corn goes in and is seven popcorn")
	steps(r, 35, {"harvest": true})
	ok(count(r, "shot") == 0, "it takes 36 ticks to load")
	steps(r, 400, {"harvest": true})
	ok(count(r, "shot") == 7 and r.ammo == 0 and r.corn == 0 and count(r, "armed") == 1, "and it is seven shots, not one more")
	r.corn = 3
	steps(r, 1000, {"harvest": true})
	ok(count(r, "shot") == 28 and r.corn == 0 and r.ammo == 0 and r.popcorn == 50, "three more are twenty-one")
	r = holding("gun", 5)
	r.yaw = PI * 0.5
	steps(r, 1, {"harvest": true})
	var from: int = r.tick
	steps(r, 100, {"harvest": true})
	var at: Array = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "shot").map(func(n: Dictionary) -> int: return int(n["tick"]) - from)
	ok(at.slice(0, 3) == [36, 45, 54], "the first after 36 ticks, then one every nine: %s" % [at.slice(0, 3)])
	part("seven")

## Whatever is pressed, changed and let go, at any tick: the corn that is gone is seven times what was fired and what is still loaded.
func mash() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	var wrong := ""
	var fired := 0
	for run in 6:
		var r := holding("gun", 12)
		r.pos = Vector3(-1.0, 0.0, 0.0)              # nothing in reach of a hand, a rake or a vacuum
		r.yaw = PI * 0.5
		var out := 0
		var press := false
		for i in 2500:
			var w := want()
			if dice.randi() % 5 == 0:
				press = not press
			w["harvest"] = press
			if dice.randi() % 11 == 0:
				w["tool"] = ["hand", "rake", "vacuum", "gun", "gun", "gun"][dice.randi() % 6]
			var seen: int = r.news_count
			r.step(w)
			out += count(r, "shot", seen)
			if (12 - r.corn) * 7 != out + r.ammo or r.ammo < 0 or r.ammo > 7:
				wrong = "run %d tick %d: corn %d, fired %d, loaded %d" % [run, i, r.corn, out, r.ammo]
		fired += out
	ok(wrong == "" and fired > 300, "15,000 ticks of anything, %d shots: no corn is paid twice and none is worth more than seven %s" % [fired, wrong])
	part("mash")

func air() -> void:
	var r := holding("gun", 40)
	var before: PackedByteArray = r.field.hp.duplicate()
	for d in r.data["dummies"]:
		r.pos = Vector3(float(d["x"]) + 0.0, 0.0, float(d["z"]) - 4.5)
		r.yaw = PI
		r.pitch = -0.12
		r.ammo = 1
		r.ready_at = 0
		var since: int = r.news_count
		steps(r, 1, {"harvest": true})
		steps(r, 60)
		var hit: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "bonk").map(func(n: Dictionary) -> String: return n["id"])
		ok(hit == [d["id"]], "a popcorn flies to the dummy that is aimed at, once: %s" % [hit])
		var there: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "bonk")[0]["at"]
		var seen: Vector3 = Vector3(there[0], there[1], there[2]) - r.eye()
		ok(seen.normalized().angle_to(Vector3(0, -0.12, 1).normalized()) < 0.03, "and hits it where the middle of the picture is: %.3f rad off" % seen.normalized().angle_to(Vector3(0, -0.12, 1).normalized()))
	for row: Array in [["wall", Vector3(0, 0, 8.0), PI * 0.5, 0.1], ["corn", Vector3(0.4, 0, -8.6), 0.0, -0.1], ["ground", Vector3(0.4, 0, 0.4), PI * 0.5, -0.6]]:
		r.pos = row[1]
		r.yaw = row[2]
		r.pitch = row[3]
		r.ammo = 1
		r.ready_at = 0
		var since: int = r.news_count
		steps(r, 1, {"harvest": true})
		steps(r, 80)
		var by: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "spent").map(func(n: Dictionary) -> String: return n["by"])
		ok(by == [row[0]], "it ends at the %s: %s" % [row[0], by])
	r.pos = Vector3(0.4, 0, 0.4)
	r.pitch = 1.4
	r.ammo = 7
	steps(r, 65, {"harvest": true})
	ok(r.shots.size() == 7, "seven in the air at once")
	steps(r, 100)
	ok(r.shots.is_empty(), "and none of them for ever")
	ok(r.field.hp == before and r.harvested == 0, "no plant was harmed by any of it")
	part("air")

## One rocket at a place, and everything that it did, against a reckoning of its own.
func shoot(r: RefCounted, swap := "") -> Dictionary:
	var f: RefCounted = r.field
	var to: int = r.aimed()
	var hp: PackedByteArray = f.hp.duplicate()
	var cut: PackedInt32Array = f.cut.duplicate()
	var corn: int = r.corn
	var since: int = r.news_count
	var look: Vector2 = r.ahead()
	r.ready_at = 0
	steps(r, 1)
	steps(r, 1, {"harvest": true})
	var fired := count(r, "fired", since)
	if swap != "":
		steps(r, 1, {"tool": swap})
	for i in 80:
		steps(r, 1, {"look": Vector2(0.05, 0.0)})          # who looks away changes nothing any more
	var hit := 0
	var fell := 0
	if to >= 0:
		for id: int in r.footprint(to, [7, 7, 7, 7, 7, 7, 7], look):
			if hp[id] > 0:
				hit += 1
				hp[id] = maxi(0, hp[id] - 100)
				if hp[id] == 0:
					fell += 1
					cut[f.cluster_of[id] - 1] += 1
	return {"to": to, "fired": fired, "hit": hit, "fell": fell, "blasts": count(r, "blast", since), "right": f.hp == hp and f.cut == cut and r.corn == corn + fell and r.flying.is_empty()}

func blast() -> void:
	for quarter in 4:
		var r := holding("rocket")
		var f: RefCounted = r.field
		var id := 0
		for k in range(0, f.hp.size(), 5):                     # a plant with whole corn on every side
			if range(-10, 11, 2).all(func(d: int) -> bool: return f.standing(k + d) and f.standing(k + d * f.grid) and f.standing(k + d * f.grid + d) and f.standing(k + d * f.grid - d)):
				id = k
				break
		var way: Vector2i = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)][quarter]
		for back in range(1, 4):                                # and room for the player before it
			for side in [-1, 0, 1]:
				f.hp[id - way.x * back - way.y * back * f.grid + way.y * side + way.x * side * f.grid] = 0
		var at: Vector2 = f.centre(id) - Vector2(way) * 2.0 * f.cell
		r.pos = Vector3(at.x, 0, at.y)
		r.yaw = PI * 0.5 * quarter
		r.pitch = -0.1
		var got := shoot(r)
		ok(got["to"] == id and got["hit"] == 49 and got["fell"] == 49 and got["blasts"] == 1 and got["right"], "looking to %s: one rocket, one blast, the 49 whole plants of its square and no other" % way)
	part("blast")

func many() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 49
	var r := holding("rocket")
	var f: RefCounted = r.field
	var planted: Array = []
	for id in range(0, f.hp.size(), 3):
		if f.hp[id] > 0:
			planted.append(id)
	var wrong := ""
	var used := 0
	var partial := 0
	var most := 0
	for n in 120:
		var c: int = planted[dice.randi() % planted.size()]
		for dz in range(-9, 10):
			for dx in range(-9, 10):
				var o: int = c + dz * f.grid + dx
				if o >= 0 and o < f.hp.size() and f.hp[o] > 0:
					if n % 3 != 0:
						f.hp[o] = 0 if dice.randi() % 10 < 3 else [100, 60, 20, 1][dice.randi() % 4]
					if absi(dz) <= 1 and absi(dx) <= 1:
						f.hp[o] = 0
		r._regrow(f.hp)                                        # the counts are those of the ground as it is now
		r.pos = Vector3(f.centre(c).x, 0, f.centre(c).y)
		r.yaw = dice.randf() * TAU
		r.pitch = -0.08
		r.held = "rocket"
		var got := shoot(r, ["", "hand", "gun", "vacuum"][n % 4])
		if got["to"] >= 0:
			used += 1
			partial += 1 if got["hit"] < 49 else 0
			most = maxi(most, got["hit"])
		if not got["right"] or got["blasts"] != (1 if got["to"] >= 0 else 0) or got["fired"] != got["blasts"] or got["fell"] != got["hit"]:
			wrong = "%d: %s" % [n, got]
	ok(wrong == "" and used > 100, "%d seeded rockets, each compared over the whole field, three of four with another tool taken in its flight %s" % [used, wrong])
	ok(most <= 49 and most >= 45 and partial > 50, "never more than %d at once, and %d on broken ground" % [most, partial])
	part("many")

func edges() -> void:
	var r := holding("rocket")
	r.pitch = -0.02
	r.pos = Vector3(0.4, 0, 0.4)
	r.yaw = 0.0
	ok(r.aimed() >= 0 and r.targets().size() >= 28, "from the middle of the hub it reaches the first field")
	ok(r.here() == -1 and r.where() == "hub", "which does not make the hub a field")
	r.yaw = PI
	ok(r.aimed() < 0, "through the house it does not")
	r.pos = beside(r, "machine", 2.8)
	r.yaw = 0.0
	ok(r.aimed() < 0, "nor through the machine")
	r.pos = beside(r, "machine", 2.8) + Vector3(3.6, 0, 0)
	ok(r.aimed() >= 0, "beside it, it does")
	r.pitch = 0.6
	var since: int = r.news_count
	steps(r, 5, {"harvest": true})
	ok(count(r, "fired", since) == 0 and r.flying.is_empty() and r.ready_at == 0, "aimed at the sky it stays where it is, ready")
	r.pitch = -0.05
	r.pos = Vector3(0.4, 0, -8.6)
	since = r.news_count
	var began: int = r.tick
	var at: Array = []
	for i in 260:
		var seen: int = r.news_count
		steps(r, 1, {"harvest": true})
		if count(r, "fired", seen) == 1:
			at.append(r.tick - began)
	ok(at.size() == 2 and at[1] - at[0] == 120, "one every two seconds, and none when the corn is out of reach: %s" % [at])
	r = holding("rocket")
	r.data["rocket"]["cooldown_ticks"] = 1
	r.pos = Vector3(0.4, 0, 0.4)
	r.pitch = -0.02
	since = r.news_count
	steps(r, 12, {"harvest": true})
	ok(count(r, "fired", since) == 1 and count(r, "blast", since) == 0, "and never two in the air, however quick the hand")
	part("edges")

## A game put away in the middle of it goes on as if it had not been.
func saved() -> void:
	for tool: String in ["gun", "rocket"]:
		var r := holding(tool, 3)
		r.pos = Vector3(0.4, 0, 0.4)
		r.pitch = 0.05 if tool == "gun" else -0.02
		steps(r, 60 if tool == "gun" else 8, {"harvest": true})
		ok(not r.shots.is_empty() if tool == "gun" else not r.flying.is_empty(), "%s: something is in the air" % tool)
		Save.write(r.to_save(), "user://range.json")
		var again := fresh()
		again.from_save(Save.read("user://range.json"))
		ok([again.ammo, again.corn, again.shots, again.flying] == [r.ammo, r.corn, r.shots, r.flying], "%s: it is there again" % tool)
		steps(r, 200, {"harvest": true})
		steps(again, 200, {"harvest": true})
		ok(again.field.hp == r.field.hp and [again.ammo, again.corn, again.harvested, again.shots] == [r.ammo, r.corn, r.harvested, r.shots], "%s: and 200 ticks later both games are the same" % tool)
	var r := holding("gun")
	var odd: Dictionary = r.to_save()
	odd["ammo"] = 900
	odd["shots"] = [3, "x", [1, 2]]
	odd["flying"] = {"to": -4, "yaw": 0}
	r = fresh()
	r.from_save(odd)
	steps(r, 5)
	ok(r.ammo == 7 and r.shots.is_empty() and r.flying.is_empty(), "nonsense in a save loads no more than seven and flies nowhere")
	part("saved")
