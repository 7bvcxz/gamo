extends "res://tests/kit.gd"
## Step 08: the popcorn gun. One corn is seven popcorn, whatever is done in between, and popcorn harms nothing. The rocket is tests/test_rocket.gd's.

func _init() -> void:
	seven()
	mash()
	air()
	saved()
	done("range", ["seven", "mash", "air", "saved"])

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
	for row: Array in [["wall", Vector3(0, 0, 8.0), PI * 0.5, 0.1], ["corn", Vector3(0.4, 0, -8.6), 0.0, -0.1], ["ground", Vector3(9.0, 0, 0.4), PI * 0.5, -0.6]]:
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
	r.pos = Vector3(9.0, 0, 0.4)
	r.pitch = 1.4
	r.ammo = 7
	steps(r, 65, {"harvest": true})
	ok(r.shots.size() == 7, "seven in the air at once")
	steps(r, 100)
	ok(r.shots.is_empty(), "and none of them for ever")
	ok(r.field.hp == before and r.harvested == 0, "no plant was harmed by any of it")
	part("air")

## A game put away in the middle of it goes on as if it had not been.
func saved() -> void:
	for tool: String in ["gun", "rocket"]:
		var r := holding(tool, 3)
		r.pos = Vector3(9.0, 0, 0.4)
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
	r = fresh()
	r.from_save(odd)
	steps(r, 5)
	ok(r.ammo == 7 and r.shots.is_empty(), "nonsense in a save loads no more than seven and flies nowhere")
	part("saved")
