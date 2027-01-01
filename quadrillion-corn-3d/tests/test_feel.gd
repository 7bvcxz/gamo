extends "res://tests/test_controls.gd"
## Step 55 (#288) in the real scene: what each thing is for the ear, the hand and the eye is one table; the body's footfalls, jumps, landings and what stops
## it are told once each; a tool goes down before the next one comes up; whoever wants a picture that keeps still gets one; a page opens at once; and
## however long and however much happens, there is never more of anything than the table allows.

const Feel := preload("res://src/view/feel.gd")
const Body := preload("res://src/view/body.gd")
const Settings := preload("res://src/settings.gd")
var r: RefCounted = null
var v: Node3D = null
var body: RefCounted = null

func run() -> void:
	table()
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	main.glides = true                         # as on a glass
	root.add_child(main)
	await ticks(3)
	r = main.rules
	v = main.view
	body = v.body
	main.settings.calm = false
	v.calm = false
	await steps()
	await jumps()
	await in_the_air()
	await stops()
	await hands_change()
	await hands_in_a_hurry()
	await whole_in_the_hand()
	await still()
	await pages()
	await missions()
	await title_from_afar()
	await the_fence_falls()
	await long()
	print("%s feel (%d checks)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(failures)

func table() -> void:
	var rules_text := FileAccess.get_file_as_string("res://src/rules.gd")
	var body_text := FileAccess.get_file_as_string("res://src/view/body.gd")
	var glass_text := FileAccess.get_file_as_string("res://src/main.gd") + FileAccess.get_file_as_string("res://src/view/upgrades.gd")
	var nobodys: Array = []
	var silent: Array = []
	for part: String in ["events", "ways"]:
		for id: String in Feel.table()[part]:
			var row: Dictionary = Feel.table()[part][id]
			for f: String in row.get("sounds", []):
				if not ResourceLoader.exists("res://assets/sounds/%s.wav" % f):
					silent.append(f)
			if part == "events" and not ("\"%s\"" % id in rules_text or "\"%s\"" % id in body_text or "\"%s\"" % id in glass_text or (id.begins_with("step_") and "\"%s\"" % id.trim_prefix("step_") in body_text)):
				nobodys.append(id)
	ok(silent.is_empty(), "every sound that the table names is there %s" % [silent])
	ok(nobodys.is_empty(), "every event in it is told by the rules or by the body %s" % [nobodys])
	var plain := {}                                    # what a player does by the thousand is never twice quite the same
	for id: String in ["hit", "harvested", "picked", "shot", "step_way", "step_grass", "step_straw", "step_leaves"]:
		if float(Feel.event(id).get("varies", 0.0)) <= 0.0:
			plain[id] = true
	ok(plain.is_empty(), "what is heard by the thousand is a little different each time %s" % [plain.keys()])

## So many ticks with these keys down; what the body said in them, by name.
func does(codes: Array, n: int) -> Dictionary:
	var out := {}
	for c: Key in codes:
		key(c, true)
	for i in n:
		await ticks(1)
		for did: Array in body.said:
			out[did[0]] = out.get(did[0], []) + [[r.tick, did[1]]]
	for c: Key in codes:
		key(c, false)
	return out

func put(at: Vector2, yaw := 0.0) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO
	r.rising = 0.0
	r.yaw = yaw
	r.pitch = 0.0
	v.resync()
	main.sound.forget(r)

## An open place in the yard with room to run, and the direction of it.
func open_place() -> Array:
	var hub: Dictionary = r.data["world"]["hub"]
	for z in range(-8, 9):
		for x in range(-8, 9):
			for yaw: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
				var at := Vector2(float(hub.get("x", 0.0)) + x * 1.5, float(hub.get("z", 0.0)) + z * 1.5)
				var way := Vector2(-sin(yaw), -cos(yaw))
				var free := true
				for i in 26:
					var p := at + way * 0.5 * i
					if r._deepest(p, r.ground(p)) != Vector2.ZERO or Body.in_leaves_at(r, p) or absf(r.ground(p) - r.ground(at)) > 0.4:
						free = false
						break
				if free:
					return [at, yaw]
	return []

func steps() -> void:
	var at := open_place()
	ok(not at.is_empty(), "there is a place to run in the yard %s" % [at])
	put(at[0], at[1])
	main.sound.played.clear()
	var from: float = r.walked
	var walks := await does([KEY_W], 120)
	var n := 0
	for id: String in walks:
		n += (walks[id] as Array).size() if id.begins_with("step_") else 0
	var each: float = (r.walked - from) / maxf(1.0, n)
	ok(n >= 3 and each > 1.5 and each < 2.8, "a walk of %.1f m is %d footfalls" % [r.walked - from, n])
	ok(walks.keys().all(func(id: String) -> bool: return id.begins_with("step_")), "and nothing else %s" % [walks.keys()])
	ok(main.sound.played.get("step", 0) == n, "each is heard (%d)" % main.sound.played.get("step", 0))
	var wide: float = v.camera.fov
	put(at[0], at[1])
	key(KEY_SHIFT, true)
	var runs := await does([KEY_W], 60)
	ok(body.fast == 1.0 and v.camera.fov > wide + 3.0 and v.camera.fov < wide + 4.5, "who runs sees a little more: %.1f and %.1f degrees" % [wide, v.camera.fov])
	key(KEY_SHIFT, false)
	await ticks(60)
	ok(body.fast == 0.0 and is_equal_approx(v.camera.fov, wide), "and who stands no more than before")
	ok(runs.keys().all(func(id: String) -> bool: return id.begins_with("step_")), "to begin and to end a run is no blow to the body %s" % [runs.keys()])

func jumps() -> void:
	var at := open_place()
	put(at[0], at[1])
	var floor: float = r.pos.y
	main.sound.played.clear()
	var low := 0.0
	var fell := -1
	key(KEY_SPACE, true)
	await ticks(1)
	key(KEY_SPACE, false)
	var said := {}
	var aim: Array = [r.yaw, r.pitch]
	for i in 90:
		await ticks(1)
		for did: Array in body.said:
			said[did[0]] = said.get(did[0], []) + [did[1]]
			fell = i
		if r.rising == 0.0 and r.pos.y == floor:
			low = maxf(low, r.eye().y - v.camera.position.y)
	ok(said.keys() == ["came_down"] and (said["came_down"] as Array).size() == 1 and absf(said["came_down"][0] - 1.0) < 0.1, "a jump is one landing, as heavy as an ordinary one %s" % [said])
	ok(low > 0.04 and low <= 0.1001, "the eye goes %.0f mm down at it" % (low * 1000.0))
	ok(is_equal_approx(v.camera.position.y, r.eye().y) and [r.yaw, r.pitch] == aim, "and is back where the rules have it: the aim never moved")
	ok(main.sound.played.get("step", 0) == 2, "the jump and the landing are heard (%d)" % main.sound.played.get("step", 0))

## What the review of this Step found: no foot falls in the air; who lands and is off again in the one tick has landed; and a second blow to the body while
## the eye still comes up from the first does not throw it up.
func in_the_air() -> void:
	var at := open_place()
	put(at[0], at[1])
	var air := 0
	var steps := 0
	var downs := 0
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	key(KEY_SPACE, true)
	for i in 400:
		if i % 100 == 99:
			put(at[0], at[1])
		await ticks(1)
		var high: bool = r.pos.y > r.ground(r.place()) + 0.05
		air += 1 if high else 0
		for did: Array in body.said:
			steps += 1 if high and String(did[0]).begins_with("step_") else 0
			downs += 1 if did[0] == "came_down" else 0
	ok(air > 150 and steps == 0 and downs >= 5, "no foot falls in the air: %d of 400 ticks up there, %d landings, %d footfalls" % [air, downs, steps])
	put(at[0], at[1])
	for i in 90:                                     # the ground comes up to who is falling, with the key still down: down and off in one tick
		await ticks(1)
		if r.rising < -3.0:
			break
	r.pos.y = r.ground(r.place()) - 0.02
	var told: int = r.news_count
	await ticks(1)
	var kinds: Array = r.news.slice(r.news.size() - (r.news_count - told)).map(func(n: Dictionary) -> String: return n["kind"])
	ok("landed" in kinds and "jumped" in kinds and body.said.any(func(d: Array) -> bool: return d[0] == "came_down"), "down and off again in one tick is a landing too (%s, %s)" % [kinds, body.said])
	for k: Key in [KEY_SHIFT, KEY_W, KEY_SPACE]:
		key(k, false)
	await ticks(60)
	var most := 0.0
	for gap in range(1, 16):                         # a heavy landing, and so many ticks later a plant that stops one
		body._struck(r.tick, 0.10)
		await ticks(gap)
		body._struck(r.tick, 0.018)
		for i in 20:
			await ticks(1)
			most = maxf(most, body.dip_was - body.dip)
	ok(most < 0.016, "the eye never leaps up: %.0f mm in a tick at the most" % (most * 1000.0))

func stops() -> void:
	to_corn()                                        # a step away from a plant, and running at it
	r.pos.z += 2.2
	v.resync()
	key(KEY_SHIFT, true)
	var hits := await does([KEY_W], 60)
	key(KEY_SHIFT, false)
	var late: Array = hits.get("step_leaves", []).filter(func(s: Array) -> bool: return s[0] > hits["bumped_leaves"][0][0] and s[0] < hits["bumped_leaves"][0][0] + 12)
	ok(late.is_empty(), "and no footfall right behind it %s" % [late])
	ok((hits.get("bumped_leaves", []) as Array).size() == 1 and not hits.has("bumped_wood"), "who runs into standing corn feels leaves, once and not at every tick %s" % [hits.keys()])

func hands_change() -> void:
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	r.held = "rake"
	v.resync()
	await ticks(30)
	var up: float = v._hand.position.y
	ok(v._gear.mesh == v._gears["rake"], "a rake in the hand")
	key(KEY_4, true)
	await ticks(1)
	key(KEY_4, false)
	var shown: Array = []
	var heights: Array = []
	for i in 30:
		shown.append("rake" if v._gear.mesh == v._gears["rake"] else ("gun" if v._gear.mesh == v._gears["gun"] else "?"))
		heights.append(v._hand.position.y)
		await ticks(1)
	var turned := shown.find("gun")
	ok(r.held == "gun" and shown[0] == "rake" and turned > 0 and turned <= 6 and not "?" in shown, "the rules have the gun at once; the rake goes down first (%d ticks)" % turned)
	var least: float = heights.min()
	ok(heights.find(least) >= turned - 1 and heights.find(least) <= turned + 1 and least < up - 0.25 * v.NEAR, "one takes the other's place below the glass (%.2f m lower)" % ((up - least) / v.NEAR))
	var ready: int = int(r.data["house"]["draw_ticks"])
	ok(absf(heights[ready] - heights.back()) < 0.05 * v.NEAR, "it is up when it may strike, after %d ticks (%.3f and %.3f)" % [ready, heights[ready], heights.back()])
	ok(heights.max() > heights.back() + 0.005 * v.NEAR and heights.max() < heights.back() + 0.06 * v.NEAR, "a little past its place, and back")
	ok(v._fuse.visible, "and its fuse glows")

func seen() -> String:
	for id: String in v._gears:
		if v._gear.visible and v._gear.mesh == v._gears[id]:
			return id
	return "hand"

## The wheel turned four notches on at once, and another tool taken in the middle of a blow: what is on the glass goes from where it is, and never leaps.
func hands_in_a_hurry() -> void:
	r.harvested = 200
	var wild := {}
	var order: Array = ["hand", "rake", "vacuum", "gun", "rocket"]
	for gap: int in [1, 2, 3, 4, 5, 6, 8, 10, 14]:
		r.held = "hand"
		v.resync()
		await ticks(40)
		var was: float = v._hand.position.y
		var with := seen()
		for i in gap * 4 + 30:
			if i % gap == 0 and i / gap < 4:
				r.hold(order[i / gap + 1])
			await ticks(1)
			var y: float = v._hand.position.y
			if seen() == with and y - was > 0.16 * v.NEAR:
				wild["%d ticks apart, at %d" % [gap, i]] = snappedf((y - was) / v.NEAR, 0.01)
			with = seen()
			was = y
		ok(seen() == "rocket" and absf(v._hand.position.y - was) < 0.001, "four notches, %d ticks apart: the last one is in the hand" % gap) if gap == 1 else null
	ok(wild.is_empty(), "however quickly one goes through them, no tool leaps up (metres in a tick) %s" % [wild])
	var jumps := {}
	for from: String in ["rake", "hand", "gun", "rocket"]:
		for to: String in ["hand", "vacuum"]:
			for after: int in [1, 3, 6, 12]:
				if from == to:
					continue
				to_corn()
				r.corn = 9
				r.popcorn = 9
				r.held = from
				v.resync()
				await ticks(40)
				var blow: int = r.struck_at
				key(KEY_F, true)
				for i in 120:
					await ticks(1)
					if r.struck_at != blow:
						break
				key(KEY_F, false)
				await ticks(after)
				var before: Transform3D = v._hand.transform
				r.hold(to)
				await ticks(1)
				var now: Transform3D = v._hand.transform
				var turned := rad_to_deg((before.basis.orthonormalized().get_rotation_quaternion()).angle_to(now.basis.orthonormalized().get_rotation_quaternion()))
				if seen() != from or turned > 1.0 or before.origin.distance_to(now.origin) > 0.12 * v.NEAR or not is_equal_approx(now.basis.get_scale().x, v.NEAR):
					jumps["%s to %s, %d after the blow" % [from, to, after]] = [seen(), snappedf(turned, 0.1), snappedf(before.origin.distance_to(now.origin) / v.NEAR, 0.01)]
				await ticks(30)
	ok(jumps.is_empty(), "and in the middle of a blow the old one goes down from where it is %s" % [jumps])

## Whatever one does with it, no part of a tool that is on the glass comes so near to the eye that it is cut open.
func whole_in_the_hand() -> void:
	r.harvested = 200
	r.corn = 0
	var cut := {}
	var cam: Camera3D = v.camera
	var shot := Vector2(1280, 720)
	for id: String in ["rake", "vacuum", "gun", "rocket"]:
		var at := open_place()
		put(at[0], at[1])
		r.held = id
		await ticks(40)
		var corners: PackedVector3Array = v._gears[id].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var least := INF
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		key(KEY_F, true)
		for i in 170:
			if i == 60:
				key(KEY_SPACE, true)
			elif i == 62:
				key(KEY_SPACE, false)
			await ticks(1)
			var to: Transform3D = cam.global_transform.affine_inverse() * v._gear.global_transform
			var wide := tan(deg_to_rad(cam.fov * 0.5))
			for n in range(0, corners.size(), 3):
				var p: Vector3 = to * corners[n]
				var near := maxf(-p.z, cam.near)
				if absf(p.y) < near * wide and absf(p.x) < near * wide * shot.x / shot.y:
					least = minf(least, -p.z)
		for k: Key in [KEY_SHIFT, KEY_W, KEY_F]:
			key(k, false)
		if least < cam.near * 1.04:
			cut[id] = snappedf(least, 0.0001)
		await ticks(20)
	ok(cut.is_empty(), "no tool is cut open by the glass, running, jumping and striking (nothing nearer than %.3f m): %s" % [cam.near, cut])

func still() -> void:
	v.calm = true
	r.held = "hand"
	var at := open_place()
	put(at[0], at[1])
	await ticks(2)
	var fov: float = v.camera.fov
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	key(KEY_SPACE, true)
	var off := 0.0
	var wide := 0.0
	for i in 90:
		await ticks(1)
		off = maxf(off, body.dip)
		wide = maxf(wide, absf(v.camera.fov - fov))
	v._flights.shake = 0.5
	v.look(1.0, Vector2.ZERO)
	ok(off < 0.0001 and wide < 0.0001 and is_equal_approx(v.camera.rotation.z, 0.0), "who wants a picture that keeps still: no dip, no wider view, no shaking")
	for k: Key in [KEY_SHIFT, KEY_W, KEY_SPACE]:
		key(k, false)
	v._flights.shake = 0.0
	v.calm = false
	await ticks(40)
	var s := Settings.new()
	ok(not s.calm, "a new player's picture moves")
	s.calm = true
	s.write()
	var again := Settings.new()
	again.read()
	ok(again.calm, "and who turned it off finds it so the next time")
	s.calm = false
	s.write()

func pages() -> void:
	put(open_place()[0])
	for p: String in ["upgrades", "map"]:
		var page_of: Control = main.tree if p == "upgrades" else main.map
		main.sound.played.clear()
		main._press(p)
		var first: float = page_of.modulate.a
		ok(page_of.visible and first >= 0.3 and page_of.scale.x < 1.05, "%s is there in the frame in which it is asked for (%.2f)" % [p, first])
		for i in 20:
			await process_frame
			await physics_frame
		ok(page_of.scale == Vector2.ONE and page_of.modulate.a == 1.0, "and at rest after a moment")
		if p == "upgrades":
			main.tree.turn_to("rake")
			main.tree.turn_to("rake")
			ok(main.sound.played.get("tap", 0) == 1, "a tab is heard, once")
		main._go_on()
		ok(not page_of.visible and main.sound.played.get("brush_1", 0) == 1 and main.sound.played.get("brush_2", 0) == 1, "closed, it is gone at once; its coming and going are heard once each %s" % [main.sound.played])
	main.set_paused(true)
	main.set_paused(false)
	main.set_paused(true)
	for i in 20:
		await process_frame
		await physics_frame
	ok(main.sheet.scale == Vector2.ONE and main.sheet.modulate.a == 1.0, "opened twice in a blink it still comes to rest")
	main.set_paused(false)

## A mission that is done says so and makes room for the next one; neither is there or gone from one frame to the next, and the bar runs to where it is.
func missions() -> void:
	var g: Control = main.hud.guide
	r.guide = r.asks.find("ten")
	r.harvested = 9
	r.guide_at = r.tick - 1000
	await ticks(40)
	ok(g.self_modulate.a == 1.0 and absf(g._bar - 0.9) < 0.001, "nine of ten, and the bar is there (%.3f)" % g._bar)
	main.sound.played.clear()
	r.harvested = 10
	var seen: Array = []
	var moves: Array = []
	for i in 90:
		await ticks(1)
		if g.visible:
			seen.append(g.self_modulate.a)
			moves.append(g.words)
	var jump := 0.0
	for i in range(1, seen.size()):
		jump = maxf(jump, absf(seen[i] - seen[i - 1]))
	ok(r.guide_now() == "pop" and seen.min() < 0.1 and seen.back() == 1.0 and jump < 0.45, "one goes and the next one comes: never more than %.2f of it in a tick" % jump)
	ok(main.sound.played.get("collect", 0) == 1, "it is heard once, softly %s" % [main.sound.played])
	ok(String(moves.back()).begins_with("Make popcorn"), "and the next one is asked for: %s" % [moves.back()])
	r.guide = r.asks.size()
	await ticks(2)

## Two and a half minutes of everything at once: a rocket every second into the thick of it, running, jumping, tools changed. Nothing grows.
## Who goes to the title from the far end of the land sees the farm as whoever begins there does.
## The first enclosure comes down plank by plank, two every tenth of a second, and then the farm is free: all of that is heard. (#288's review counted
## six planks of twenty-two in a film, and never the end: each plank was so loud that two of them left no room for a third.)
func the_fence_falls() -> void:
	var feel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/feel.json"))["events"]
	var q: RefCounted = load("res://src/rules.gd").new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	q.begin(data, 7)
	var pieces: int = q.pen["pieces"].size()
	for i in 90:
		await physics_frame
	main.sound.played.clear()
	for i in pieces:
		main.sound.play(feel["pen_fell"]["sounds"][i % 3], float(feel["pen_fell"]["loud"]))
		if i % 2 == 1:
			for k in 6:
				await physics_frame
	main.sound.play(feel["pen_down"]["sounds"][0], float(feel["pen_down"]["loud"]))
	var planks := 0
	for id: String in feel["pen_fell"]["sounds"]:
		planks += int(main.sound.played.get(id, 0))
	ok(pieces >= 12 and planks == pieces and main.sound.played.get(feel["pen_down"]["sounds"][0], 0) == 1, "the enclosure falls: %d of %d planks are heard, and its end %d time" % [planks, pieces, main.sound.played.get(feel["pen_down"]["sounds"][0], 0)])
	for i in 60:
		await physics_frame

func title_from_afar() -> void:
	var out: Array = []
	for far: Vector2 in [Vector2(-47, -40), Vector2(0, 40), Vector2(3, 4)]:
		put(far)
		await ticks(40)
		main.to_title()
		await process_frame
		await process_frame
		out.append([v.corn.drawn(), v.corn._old.size() + v.corn._old_big.size()])
		main.enter(true)
		await ticks(5)
	var stand: int = Array(r.field.hp).filter(func(h: int) -> bool: return h > 0).size()
	ok(out.all(func(o: Array) -> bool: return o == [stand, 0]), "from wherever one goes to the title, every plant that stands is there (%d; seen, still to come: %s)" % [stand, out])

func long() -> void:
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	to_corn()
	await ticks(5)
	var before := {}
	var most := {}
	main.set_physics_process(false)
	var s: Node = main.sound
	for i in 9000:
		if i == 1800:                                   # by then everything has been in the picture once
			before = counts()
		r.going = Vector2(sin(i * 0.02), cos(i * 0.02)) * 6.0
		if i % 90 == 0:
			r.held = ["hand", "rake", "vacuum", "gun", "rocket"][i / 90 % 5]
		if i % 60 == 0:
			r._tell("came_down_twice", {})              # a kind nobody knows is nothing to anyone
			r.pos.y = r.ground(r.place()) + 1.0
			r.rising = -1.0
		r.step({"move": Vector2(0, 1), "look": Vector2(0.03, 0), "jump": i % 47 == 0, "sprint": true, "harvest": true, "buy": "", "tool": "", "call": false, "rest": false})
		v.show_tick()
		s.show_tick(r)
		most["mists"] = maxi(most.get("mists", 0), v._mist.visible_instance_count)
		most["bits"] = maxi(most.get("bits", 0), v._bits.visible_instance_count)
		most["falling"] = maxi(most.get("falling", 0), v._stems.visible_instance_count)
		most["loose"] = maxi(most.get("loose", 0), v._loose.visible_instance_count)
		most["puffs"] = maxi(most.get("puffs", 0), v._puffs.size())
	main.set_physics_process(true)
	await ticks(5)
	ok(most["mists"] <= Feel.budget("mists") and most["bits"] <= Feel.budget("bits") + Feel.budget("pulled") and most["falling"] <= Feel.budget("falling") and most["loose"] <= Feel.budget("loose") and most["puffs"] <= 6 and most["puffs"] > 0,
		"never more of anything than the table allows %s" % [most])
	var after := counts()
	ok(after["nodes"] <= before["nodes"] and after["orphans"] <= before["orphans"] and after["voices"] == before["voices"], "two minutes later there are no more nodes than before %s %s" % [before, after])

func counts() -> Dictionary:
	return {"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), "voices": main.sound._voices.size()}
