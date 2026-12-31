extends "res://tests/kit.gd"
## Step 08 and Step 49 (#282): the popcorn gun. One shot is one corn out of the bag, in the tick in which it is fired, whatever is done in between; what a gun
## of an older farm was loaded with was paid for and is fired first; popcorn harms nothing. The rocket is tests/test_rocket.gd's.

const Fuse := preload("res://src/view/fuse.gd")

func _init() -> void:
	run.call_deferred()

func run() -> void:
	one_each()
	older()
	magazine()
	deposit()
	mash()
	air()
	saved()
	await spark()
	done("range", ["one_each", "older", "magazine", "deposit", "mash", "air", "saved", "spark"])

func holding(tool: String, corn := 0) -> RefCounted:
	var r := fresh()
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	r.held = tool
	r.corn = corn
	return r

func count(r: RefCounted, kind: String, since := 0) -> int:
	return told(r, since).count(kind)

func ticks_of(r: RefCounted, kind: String) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == kind).map(func(n: Dictionary) -> int: return int(n["tick"]))

func one_each() -> void:
	var r := holding("gun")
	r.popcorn = 50
	r.yaw = PI * 0.5
	steps(r, 30, {"harvest": true})
	ok(r.ammo == 0 and r.clip == 0 and r.shots.is_empty() and count(r, "shot") == 0 and count(r, "armed") == 0 and count(r, "empty") == 1, "without corn nothing is loaded and nothing flies, and it is said once for one press")
	ok(r.popcorn == 50, "the popcorn in the bag is not ammunition")
	steps(r, 1)
	r.corn = 1
	steps(r, 1, {"harvest": true})
	ok(r.corn == 1 and r.clip == 7 and count(r, "armed") == 1 and count(r, "shot") == 0, "getting ready takes no corn: it is in the bag until it is fired")
	steps(r, 35, {"harvest": true})
	ok(count(r, "shot") == 0 and r.corn == 1, "that is 36 ticks")
	steps(r, 1, {"harvest": true})
	ok(count(r, "shot") == 1 and r.corn == 0, "then one corn is one shot, in the same tick")
	steps(r, 400, {"harvest": true})
	ok(count(r, "shot") == 1 and r.corn == 0 and r.ammo == 0 and count(r, "empty") == 1, "and not one more")
	r.corn = 20
	var bad := ""
	for i in 1000:
		var had: int = r.corn
		var seen: int = r.news_count
		r.step(want({"harvest": true}))
		if had - r.corn != count(r, "shot", seen):
			bad = "tick %d: %d corn for %d shots" % [i, had - r.corn, count(r, "shot", seen)]
	ok(bad == "" and count(r, "shot") == 21 and r.corn == 0 and r.popcorn == 50, "twenty more are twenty, each paid in its own tick %s" % bad)
	r = holding("gun", 25)
	r.yaw = PI * 0.5
	steps(r, 1, {"harvest": true})
	var from: int = r.tick
	steps(r, 150, {"harvest": true})
	var at: Array = ticks_of(r, "shot").map(func(t: int) -> int: return t - from)
	ok(at.slice(0, 7) == [36, 45, 54, 63, 72, 81, 90] and at[7] == 90 + 9 + 36, "the first after 36 ticks, seven nine ticks apart, and a pause to get ready again: %s" % [at])
	part("one_each")

## A farm from before Step 49: one corn had gone in and was up to fifteen popcorn. What is left of it is fired, without another corn, and never made more.
func older() -> void:
	for left: int in [0, 1, 5, 7]:
		var old: Dictionary = holding("gun", 3).to_save()
		old["ammo"] = left
		old.erase("clip")
		var r := fresh()
		r.from_save(old)
		r.pos = Vector3(9.0, 0, 0.4)
		r.yaw = PI * 0.5
		ok(r.ammo == left and r.clip == left and r.corn == 3, "%d were loaded, and are, and are ready to fly" % left)
		var seen: int = r.news_count
		steps(r, left * 9 + 1 if left > 0 else 0, {"harvest": true})
		ok(count(r, "shot", seen) == left and r.corn == 3 and r.ammo == 0, "they are fired first, and cost nothing")
		var twice := fresh()                          # put away and read again in the middle of it, by this build
		twice.from_save(r.to_save())
		steps(twice, 600, {"harvest": true})
		steps(r, 600, {"harvest": true})
		ok(count(r, "shot", seen) == left + 3 and r.corn == 0 and twice.corn == 0 and twice.ammo == 0 and count(twice, "shot") == 3, "then each of the three corn is one: %d in all, no more by a save and a read" % count(r, "shot", seen))
	part("older")

## What the two upgrades that say how many and how fast do: more before the pause, and quicker. Never a shot without its corn.
func magazine() -> void:
	var r := holding("gun", 100)
	r.yaw = PI * 0.5
	steps(r, 60, {"harvest": true})
	var had: Array = [r.corn, r.clip, r.ammo]
	r.cents = 10000000
	for id: String in ["drum", "drum", "trigger", "trigger", "loader"]:
		r.step(want({"buy": id}))
	ok([r.corn, r.clip, r.ammo] == had and r.value("gun.shots") == 15, "buying a larger one in the middle of it loads nothing: %s" % [had])
	r.corn = 40
	r.clip = 0
	r.ready_at = 0
	steps(r, 1)
	var seen: int = r.news_count
	steps(r, 1, {"harvest": true})
	var from: int = r.tick
	steps(r, 24 + 14 * 5, {"harvest": true})
	var at: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seen and n["kind"] == "shot").map(func(n: Dictionary) -> int: return int(n["tick"]) - from)
	ok(at.size() == 15 and at[0] == 24 and at[14] == 24 + 14 * 5 and r.corn == 25, "with all of them fifteen in a row, five ticks apart, for fifteen corn")
	steps(r, 2000, {"harvest": true})
	ok(r.corn == 0 and count(r, "shot", seen) == 40, "and forty corn are forty shots")
	part("magazine")

## At the machine with the button held: a corn is fired or goes in, and none is both.
func deposit() -> void:
	var r := holding("gun", 0)
	r.pos = beside(r, "machine")
	r.yaw = PI * 0.5
	var put := 0
	var bad := ""
	for i in 1200:
		if i % 40 == 0:
			r.corn += 13
			put += 13
		r.step(want({"harvest": i % 97 != 0}))
		if put != r.corn + r.hopper + r.popping * 10 + (r.tray + r.popcorn + r.sold) * 10 + count(r, "shot"):
			bad = "tick %d" % i
	ok(bad == "" and count(r, "shot") > 20 and r.made > 0, "%d corn brought to it while it is fired: %d shots, %d popcorn, and at every tick each corn is one of them %s" % [put, count(r, "shot"), r.made, bad])
	part("deposit")

## Whatever is pressed, changed and let go, at any tick: the corn that is gone is what was fired.
func mash() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	var wrong := ""
	var fired := 0
	for run in 6:
		var r := holding("gun", 120)
		r.pos = Vector3(-1.0, 0.0, 0.0)              # nothing in reach of a hand, a rake or a vacuum
		r.yaw = PI * 0.5
		r.ammo = run                                 # and what an older farm had loaded
		r.clip = run
		var out := 0
		var press := false
		for i in 2500:
			var w := want()
			if dice.randi() % 5 == 0:
				press = not press
			w["harvest"] = press
			if dice.randi() % 11 == 0:
				w["tool"] = ["hand", "rake", "vacuum", "gun", "gun", "gun"][dice.randi() % 6]
			if dice.randi() % 400 == 0:
				var again := fresh()
				again.from_save(r.to_save())
				r = again
			var seen: int = r.news_count
			r.step(w)
			out += count(r, "shot", seen)
			if 120 - r.corn + run - r.ammo != out or r.ammo < 0 or r.ammo > run or r.clip < 0 or r.clip > 7:
				wrong = "run %d tick %d: corn %d, fired %d, loaded %d, %d until the pause" % [run, i, r.corn, out, r.ammo, r.clip]
		fired += out
	ok(wrong == "" and fired > 300, "15,000 ticks of anything, saved and read in the middle, %d shots: each took one corn, or one that was loaded before %s" % [fired, wrong])
	part("mash")

func air() -> void:
	var r := holding("gun", 40)
	var before: PackedByteArray = r.field.hp.duplicate()
	for d in r.data["dummies"]:
		r.pos = Vector3(float(d["x"]) + 0.0, 0.0, float(d["z"]) - 4.5)
		r.yaw = PI
		r.pitch = -0.12
		r.clip = 1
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
		r.clip = 1
		r.ready_at = 0
		var since: int = r.news_count
		steps(r, 1, {"harvest": true})
		steps(r, 80)
		var by: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since and n["kind"] == "spent").map(func(n: Dictionary) -> String: return n["by"])
		ok(by == [row[0]], "it ends at the %s: %s" % [row[0], by])
	r.pos = Vector3(9.0, 0, 0.4)
	r.pitch = 1.4
	r.clip = 7
	steps(r, 65, {"harvest": true})
	ok(r.shots.size() == 7 and r.corn == 27, "seven in the air at once, and seven corn less")
	steps(r, 100)
	ok(r.shots.is_empty(), "and none of them for ever")
	ok(r.field.hp == before and r.harvested == 0, "no plant was harmed by any of it")
	part("air")

## A game put away in the middle of it goes on as if it had not been.
func saved() -> void:
	for tool: String in ["gun", "rocket"]:
		var r := holding(tool, 30)
		r.pos = Vector3(9.0, 0, 0.4)
		r.pitch = 0.05 if tool == "gun" else -0.02
		steps(r, 60 if tool == "gun" else 8, {"harvest": true})
		ok(not r.shots.is_empty() if tool == "gun" else not r.flying.is_empty(), "%s: something is in the air" % tool)
		Save.write(r.to_save(), "user://range.json")
		var again := fresh()
		again.from_save(Save.read("user://range.json"))
		ok([again.ammo, again.clip, again.corn, again.shots, again.flying] == [r.ammo, r.clip, r.corn, r.shots, r.flying], "%s: it is there again" % tool)
		steps(r, 200, {"harvest": true})
		steps(again, 200, {"harvest": true})
		ok(again.field.hp == r.field.hp and [again.ammo, again.clip, again.corn, again.harvested, again.shots] == [r.ammo, r.clip, r.corn, r.harvested, r.shots], "%s: and 200 ticks later both games are the same" % tool)
	var r := holding("gun")
	var odd: Dictionary = r.to_save()
	odd["ammo"] = 900
	odd["clip"] = -40
	odd["shots"] = [3, "x", [1, 2]]
	r = fresh()
	r.from_save(odd)
	steps(r, 5)
	ok(r.ammo == 7 and r.clip == 0 and r.shots.is_empty(), "nonsense in a save loads no more than seven and flies nowhere")
	part("saved")

## The spark at the fuse: on the gun and nowhere else, never many pieces, never a flash, and the same for the same tick.
func spark() -> void:
	var f: MultiMeshInstance3D = Fuse.new()
	f.build()
	var most := 0
	var jump := 0.0
	var low := 1.0
	var high := 0.0
	var none := 0
	for t in 20000:
		f.show_tick(t)
		most = maxi(most, f.multimesh.visible_instance_count)
		none += int(f.multimesh.visible_instance_count == 1 + Fuse.RAYS)
		jump = maxf(jump, absf(Fuse.glow(t + 1) - Fuse.glow(t)))
		low = minf(low, Fuse.glow(t))
		high = maxf(high, Fuse.glow(t))
	ok(most <= 1 + Fuse.RAYS + Fuse.SPARKS and most <= 10, "in 20,000 ticks never more than %d pieces of it" % most)
	ok(jump < 0.2 and high - low > 0.5, "it glows from %.2f to %.2f and by %.2f at most from one tick to the next: no flash" % [low, high, jump])
	ok(none > 2000 and none < 18000, "a spark jumps off it now and then: in %d of them there is none" % none)
	ok(f.get_child_count() == 0 and f.multimesh.mesh.get_faces().size() / 3 * f.multimesh.instance_count <= 100, "one thing to draw, of %d triangles at most, without a lamp or a sound" % (f.multimesh.mesh.get_faces().size() / 3 * f.multimesh.instance_count))
	f.free()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	main.set_physics_process(false)
	var r: RefCounted = main.rules
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	var seen := {}
	for id: String in ["hand", "gun", "rake", "gun", "vacuum", "rocket", "hand"]:
		r.held = id
		main.view.show_tick()
		r.tick += main.view.PUTS_AWAY                 # the one before goes down first (#288)
		main.view.show_tick()
		seen[id] = main.view._fuse.is_visible_in_tree()
	ok(seen == {"hand": false, "gun": true, "rake": false, "vacuum": false, "rocket": false}, "it is seen while the gun is in the hand, and with nothing else in it: %s" % seen)
	main.queue_free()
	await process_frame
	part("spark")
