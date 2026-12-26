extends SceneTree
## #188 / #192 / #193: the tools in the hand, their timing, the golden reveal, the depth of what moves, the scenery, the shake. Presentation
## that follows the simulation: each shot is at its target on the tick that cuts, wind-up takes no time from the player, a robot behind the
## farmer is behind her, a machine is one picture at a time.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const ToolLook = preload("res://scripts/ToolLook.gd")
const Decor = preload("res://scripts/Decor.gd")
const Settings = preload("res://scripts/Settings.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const MainScript = preload("res://scripts/Main.gd")
const AudioScript = preload("res://scripts/Audio.gd")

const HARVEST := ["pitchfork", "knife", "boomerang", "grenade", "cannon", "laser", "airstrike", "giant_bomb"]


func _initialize() -> void:
	_run()


func _run() -> void:
	var k := Kit.new("test_tool_look")
	Settings.path = "user://test_tool_look.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	var atlas: RefCounted = load("res://scripts/Atlas.gd").new()
	_poses(k, atlas)
	_sounds(k)
	_decor(k)
	await _live(k)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	quit(k.finish())


## The art points where the farmer aims, and is never upside down.
func _poses(k: Kit, atlas: RefCounted) -> void:
	for t: Dictionary in Defs.TOOLS:
		if t["slot"] == "harvest":
			k.ok(ToolLook.LOOK.has(t["id"]), "%s has a look of its own" % t["id"])
	k.near(ToolLook.CONTACT, float(Defs.HARVEST_HIT_DELAY_TICKS) / 30.0, 0.0001, "the contact is the simulation's own delay")
	for id: String in HARVEST:
		k.near(ToolLook.reach_at(id, ToolLook.CONTACT), 1.0, 0.001, id + ": the hand is out furthest on the contact tick")
		k.near(ToolLook.reach_at(id, ToolLook.swing_seconds(id)), 0.0, 0.001, id + ": and back at the end of the recovery")
	var spans := {}
	for id: String in HARVEST:
		spans[ToolLook.swing_seconds(id)] = true
	k.ok(spans.size() >= 5, "the tools do not all recover alike (%d different)" % spans.size())
	for n: String in ["tool/pitchfork", "tool/knife", "tool/boomerang", "tool/grenade", "tool/rake", "tool/vacuum", "fx/plane"]:
		for q in 16:
			var d := Vector2.from_angle(float(q) / 16.0 * TAU + 0.05)
			var xf: Transform2D = atlas.along(n, Vector2(100.0, 50.0), d)
			var a: Array = atlas.manifest["sprites"][n]["anchor"]
			k.near((xf * Vector2(float(a[0]), float(a[1]))).distance_to(Vector2(100.0, 50.0)), 0.0, 0.01, "%s: its grip is in the hand (%d)" % [n, q])
			var tip: Vector2 = atlas.placed(n, xf) - Vector2(100.0, 50.0)
			k.ok(absf(tip.angle_to(d)) < 0.01, "%s: it points along the aim (%d)" % [n, q])
			# "up" in the art stays up on the screen when the tool is held level
			if absf(d.y) < 0.2:
				var art_tilt: float = absf(Vector2(float(atlas.manifest["sprites"][n]["to"][0]) - float(a[0]), float(atlas.manifest["sprites"][n]["to"][1]) - float(a[1])).angle_to(Vector2.RIGHT))
				if minf(art_tilt, PI - art_tilt) < 1.0:
					k.ok(xf.basis_xform(Vector2.DOWN).y > 0.0, "%s: held level it is not upside down (%d)" % [n, q])
	for n: String in ["tool/cannon", "tool/laser", "fx/bomb"]:
		for d: Vector2 in [Vector2(1, 0.3), Vector2(-1, 0.3)]:
			var st: Transform2D = atlas.standing(n, Vector2.ZERO, d)
			k.ok(st.y.y > 0.0 and absf(st.x.y) < 0.0001, n + ": stands upright")
			k.ok(n == "fx/bomb" or signf(atlas.placed(n, st).x) == signf(d.x), n + ": its muzzle looks to the side of the target")
	# every tool is in the hand, or beside her, in some moment of its swing; the bare hand and the one that calls a plane hold nothing
	for id: String in HARVEST + ["hand"]:
		var held: bool = false
		for m: Array in [[1.0, -1.0], [0.0, 0.05], [0.0, ToolLook.CONTACT]]:
			held = held or ToolLook.pose(atlas, id, Vector2(1, 0), m[0], m[1])["tool"] != ""
		k.eq(held, not id in ["hand", "airstrike"], id + ": it is seen when it is used")
	# the shot leaves the drawn muzzle
	for id: String in ["grenade", "cannon", "laser"]:
		for d: Vector2 in [Vector2(1, 0.2).normalized(), Vector2(-0.7, -0.7)]:
			var p: Dictionary = ToolLook.pose(atlas, id, d, 0.0, ToolLook.CONTACT)
			k.near(atlas.placed(p["tool"], p["xf"]).distance_to(ToolLook.muzzle(atlas, id, d)), 0.0, 0.6, id + ": the shot starts at the muzzle that is drawn")


func _sounds(k: Kit) -> void:
	var used := {}
	for id: String in HARVEST:
		var s: String = MainScript.sounds_of({"t": "swing", "tool": id})[0]
		k.eq(s, "tool_" + id, id + ": its swing sounds like itself")
		k.ok(AudioScript.BANK.has(s) and AudioScript.RULES.has(s) and AudioScript.BUS_OF.has(s), id + ": its swing has a sound with a rule and a bus")
		used[s] = true
	k.eq(used.size(), HARVEST.size(), "no two tools sound alike")
	k.eq(MainScript.sounds_of({"t": "swing", "tool": "hand"}), ["swing"], "the bare hand keeps its own")
	for id: String in ["rake", "vacuum"]:
		k.eq(MainScript.sounds_of({"t": "pickup", "tool": id}), ["pickup", id], id + " is heard as well as the ear")
	k.eq(MainScript.sounds_of({"t": "pickup", "tool": "hand"}), ["pickup"], "a hand is not")
	var g: String = MainScript.sounds_of({"t": "golden_drop"})[0]
	k.ok(g != "upgrade" and g != "key" and g != "pickup", "a golden ear sounds like nothing else (%s)" % g)
	k.ok(int(AudioScript.RULES[g]["pri"]) > int(AudioScript.RULES["tool_giant_bomb"]["pri"]), "and is heard over the loudest tool")


## Scenery has no say in where anybody can walk, stands outside the fence, and is the same every time.
func _decor(k: Kit) -> void:
	var sim := Sim.new()
	for area: String in Defs.AREAS:
		if not Defs.AREAS[area]["enclosed"]:
			continue
		var b: Rect2 = sim.world.bounds(area)
		var list: Array = Decor.of(area, b)
		k.ok(list.size() >= 4 and list.size() <= 4 * Decor.MAX_PER_EDGE, "%s: %d things round it" % [area, list.size()])
		k.ok(list == Decor.of(area, b), area + ": the same place every time")
		var inside: int = 0
		var tall_front: int = 0
		for d: Dictionary in list:
			var p: Vector2 = d["pos"]
			if b.grow(1.5).has_point(p):
				inside += 1
			if (p.y > b.end.y or p.x > b.end.x) and String(d["sprite"]).begins_with("deco/tree"):
				tall_front += 1
		k.eq(inside, 0, area + ": nothing stands where the farmer walks or on the fence")
		k.eq(tall_front, 0, area + ": no tree in front of the field")
		if Defs.AREAS[area].has("gate"):
			var gt: Dictionary = Defs.AREAS[area]["gate"]
			k.ok(list.all(func(d: Dictionary) -> bool: return d["pos"].y > b.position.y or d["pos"].x < b.position.x + float(gt["from"]) - 1.0 or d["pos"].x > b.position.x + float(gt["to"]) + 1.0), area + ": the way out of the gate is free")


func _live(k: Kit) -> void:
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	await process_frame
	main.studio_seam(true, Callable())          # ticks from the physics step only: this test turns the handle itself
	main.set_physics_process(false)
	var sim = main.sim
	var view = main.view
	var fx = view.fx
	sim.enter_area("farm_1")
	sim.set_auto_work(false)
	sim.pos = Vector2(243.0, 28.0)
	sim.prev_pos = sim.pos
	view.update(0.0, Vector2(960, 540), 1.0)
	sim.drain_events()
	await _timing(k, main)
	_golden_is_plain(k, view, sim)
	# --- every tool that throws sends something, and five blows fall where the rule hits
	for id: String in HARVEST:
		var pat: Dictionary = {}
		for t: Dictionary in Defs.TOOLS:
			if t["id"] == id:
				pat = t["pattern"]
		fx.clear()
		fx.handle({"t": "swing", "tool": id, "pattern": pat["kind"], "from": sim.pos, "pos": sim.pos + Vector2(1.5, 0.5), "radius": float(pat.get("radius", 0.0))})
		if fx.shots.is_empty():
			k.ok(pat["kind"] in ["poke", "arc"], id + ": only a tool that stays in the hand sends nothing")
			continue
		k.eq(int(fx.shots[0]["due"]), int(sim.tick) + Defs.HARVEST_HIT_DELAY_TICKS, id + ": what flies is due on the tick that cuts")
	var spread: float = 0.0
	for t: Dictionary in Defs.TOOLS:
		if t["id"] == "airstrike":
			spread = float(t["pattern"]["spread"])
		if t["id"] == "boomerang":
			k.eq(int(t["pattern"]["back_ticks"]), int(fx.BACK_TICKS), "the boomerang flies back as long as the rule says")
	var places: Array = fx.strike_places("airstrike", Vector2(10, 10))
	k.eq(places, [Vector2(10, 10), Vector2(10 + spread, 10), Vector2(10 - spread, 10), Vector2(10, 10 + spread), Vector2(10, 10 - spread)], "the five rings of a strike lie where it hits")
	fx.clear()
	fx.handle({"t": "boomerang_back", "pos": sim.pos + Vector2(1.5, 0.5), "from": sim.pos})
	k.ok(fx.airborne("boomerang"), "the boomerang comes back")
	view.enter_area("farm_1")
	k.ok(fx.shots.is_empty() and fx.pulls.is_empty(), "nothing in the air is taken into another area")
	# --- one action, one tool
	for id: String in ["rake", "vacuum"]:
		fx.clear()
		for q in 9:
			fx.handle({"t": "pickup", "tool": id, "from": sim.pos, "pos": sim.pos + Vector2(1.0, 0.1 * q), "id": 1000 + q, "n": 1})
		k.eq(fx.pulls.size(), 1, id + ": nine ears of one action are brought in by one tool")
		k.ok((fx.pulls[0]["ears"] as Array).size() == 6, id + ": and the picture is bounded")
		fx.update(0.05)
		fx.handle({"t": "pickup", "tool": id, "from": sim.pos, "pos": sim.pos + Vector2(-1.0, 0.0), "id": 2000, "n": 1})
		k.ok(fx.pulls.size() == 1 and (fx.pulls[0]["ears"] as Array).size() == 1, id + ": the next action takes the tool over")
	fx.clear()
	# --- a real swing: wind-up during the cooldown, contact with the cut, and the same simulation with or without a view
	sim.reset()
	for t: Dictionary in Defs.TOOLS:
		sim.owned[t["id"]] = true
	var other := Sim.new()
	for s: Object in [sim, other]:
		s.enter_area("farm_1")
		s.owned = sim.owned.duplicate()
		s.equipped["harvest"] = "pitchfork"
		s._apply_levels()
		s.pos = Vector2(243.0, 28.0)
		s.prev_pos = s.pos
		s.set_auto_work(true)
		s.harvest_cd = 0
	other.tick = sim.tick
	var hits0: int = int(sim.hits)
	var swings0: int = int(sim.swings)
	var seen_wind: float = 0.0
	var swing_tick: int = -1
	var landed_reach: float = -1.0
	for i in 90:
		sim.step()
		other.step()
		var evs: Array = sim.drain_events()
		other.drain_events()
		for e: Dictionary in evs:
			view.on_event(e)
			if e["t"] == "swing":
				swing_tick = int(sim.tick)
		view.update(Defs.TICK, Vector2(960, 540), 1.0)        # as Main does: the event and the frame that shows it are one
		if evs.any(func(e: Dictionary) -> bool: return e["t"] == "hit"):
			landed_reach = view.reach
			k.eq(int(sim.tick) - swing_tick, Defs.HARVEST_HIT_DELAY_TICKS, "the hit comes on the contact tick")
			k.near(view.reach, 1.0, 0.02, "and the hand is at the plant then")
		if view.reach <= 0.0:
			seen_wind = maxf(seen_wind, view.wind)
	k.ok(landed_reach > 0.0, "there was a hit to look at")
	k.ok(seen_wind > 0.5, "the tool is drawn back before the next swing (%.2f)" % seen_wind)
	k.eq(sim.hits - hits0, other.hits, "wind-up takes no time from the player: as many hits as without a view")
	k.eq(sim.swings - swings0, other.swings, "and as many swings")
	# --- a golden ear: found once, two ears lie there, both drawn
	sim.set_auto_work(false)
	var inf: Dictionary = sim.world.info("farm_1")
	var g: int = -1
	for i in int(inf["count"]):
		if AreaGen.is_golden(inf, i) and not sim.world.is_cut("farm_1", AreaGen.cell_of_plant(inf, i)):
			g = i
			break
	sim.drain_events()
	fx.clear()
	sim.cut_plant(g)
	var ids: Array = []
	for e: Dictionary in sim.drain_events():
		view.on_event(e)
		fx.handle(e)
		if e["t"] in ["drop", "golden_drop"]:
			ids.append(int(e["id"]))
	k.ok(ids.size() == 2 and ids[0] != ids[1], "the ear and the golden ear are told apart (%s)" % [ids])
	k.ok(ids.all(func(q: int) -> bool: return view._ear_band.has(q)), "and both are drawn")
	k.eq(fx.glints.size(), 1, "a golden ear reveals itself")
	k.ok(fx.gates.is_empty() and fx.shots.is_empty(), "with a shape of its own, not a ring")
	k.eq(fx.bounces.filter(func(b: Dictionary) -> bool: return b["sprite"] == "corn/golden").size(), 1, "one of the two that fall is golden")
	# she picks it up on the tick it falls: it is seen to fall, then it flies, and only then it counts and sounds
	var heard: Array = []
	var ear_in := func(kind: String) -> void: heard.append(kind)
	fx.landed.connect(ear_in)
	fx.handle({"t": "golden_pickup", "id": ids[0] if fx.bounces.any(func(b: Dictionary) -> bool: return b["id"] == ids[0] and b["sprite"] == "corn/golden") else ids[1], "pos": sim.pos})
	k.ok(fx.flights.size() == 1 and float(fx.flights[0]["delay"]) > 0.5, "the golden ear is seen to fall before it flies")
	k.ok(fx.popups.is_empty(), "and does not count before it is there")
	for i in 40:
		fx.update(0.05)
	k.eq(heard, ["golden"], "it arrives once")
	# she leaves before it has reached her: it arrives all the same; and it is counted on the screen when it arrives
	fx.handle({"t": "golden_pickup", "id": -5, "pos": sim.pos})
	k.eq(fx.golden_coming(), 1, "it is on its way")
	main.hud.golden_coming = fx.golden_coming()
	view.enter_area(sim.area)
	k.ok(heard == ["golden", "golden"] and fx.golden_coming() == 0, "a golden ear is never lost to a gate")
	fx.landed.disconnect(ear_in)
	var au0: Node = root.get_node_or_null("Audio")
	if au0 != null:
		au0.rejected.clear()
		main._on_landed("golden")
		k.ok(int(au0.rejected.get("locked", 0)) == 1 or au0.last_by_event.has("golden_pickup"), "and is heard when it arrives")
	for q in Defs.FX_MAX_FLIGHTS + 3:
		fx.handle({"t": "drop", "pos": sim.pos, "id": 5000 + q, "ear": sim.pos})
	fx.handle({"t": "golden_drop", "pos": sim.pos, "id": 6000, "ear": sim.pos})
	k.ok(fx.bounces.any(func(b: Dictionary) -> bool: return int(b["id"]) == 6000), "among all the ears of a bomb the golden one is seen to fall")
	fx.clear()
	# "+N" stands beside the count of the basket, not under it
	fx.handle({"t": "pickup", "tool": "hand", "pos": sim.pos, "id": 1, "n": 1})
	k.ok((fx.popups[0]["at"] as Vector2).x < view.player_view().x - 20.0, "the popup is not under the count")
	fx.clear()
	# a gift is seen, and is the one that was given
	sim.owned = {"rake": true, "pitchfork": true}
	sim.cleared.erase("farm_2")
	sim.picked["farm_2"] = int(Defs.AREAS["farm_2"]["count"])
	sim.drain_events()
	sim._check_cleared("farm_2")
	var done: Array = sim.drain_events().filter(func(e: Dictionary) -> bool: return e["t"] == "area_cleared")
	k.eq(String(done[0]["reward"]["id"]), "knife", "the event names the tool that was given")
	fx.handle(done[0])
	k.eq(fx.keys.map(func(q: Dictionary) -> String: return q["sprite"]), ["tool/knife"], "and that tool comes up over her head")
	for id: String in fx.GIFT_ART:
		k.ok(view.atlas.has(fx.GIFT_ART[id]), id + ": there is a picture to give")
	k.eq(fx.GIFT_ART.size(), Defs.TOOLS.size(), "for all ten")
	sim.cleared.erase("farm_2")
	sim.picked["farm_2"] = 0
	fx.clear()
	# a robot's cut tells the plain ear's own number too
	var before_id: int = int(sim.next_drop_id)
	var g2: int = -1
	for i in int(inf["count"]):
		if AreaGen.is_golden(inf, i) and not sim.world.is_cut("farm_1", AreaGen.cell_of_plant(inf, i)):
			g2 = i
			break
	sim.drain_events()
	sim.cut_plant(g2, "farm_1")
	var rob: Array = sim.drain_events().filter(func(e: Dictionary) -> bool: return e["t"] == "drop")
	k.ok(rob.size() == 1 and int(rob[0]["id"]) == before_id and sim.drops.any(func(d: Dictionary) -> bool: return int(d["id"]) == int(rob[0]["id"])), "a robot that cuts a golden plant tells the ear that lies there")
	# a twinkle stands over a golden ear that lies here, and over nothing else
	sim.golden_drops = [{"id": 901, "area": "farm_1", "uid": 1, "pos": sim.pos}, {"id": 902, "area": "farm_2", "uid": 2, "pos": sim.pos}, {"id": 903, "area": "farm_1", "uid": 3, "pos": sim.pos}]
	view.hidden_ears[903] = true
	k.eq(fx.golden_marks().map(func(m: Dictionary) -> int: return int(m["id"])), [901], "only one that lies in this area, once it has fallen")
	sim.golden_drops = []
	view.hidden_ears.clear()
	fx.clear()
	# --- robots and machines stand at their own depth
	sim.money = 100000000
	for role in ["harvester", "collector", "hauler"]:
		sim.robots.hire(role)
	var behind: Dictionary = sim.robots.bots[0]
	var front: Dictionary = sim.robots.bots[1]
	sim.pos = Vector2(236.0, 48.0)
	sim.prev_pos = sim.pos
	behind["pos"] = sim.pos + Vector2(-0.7, -0.7)
	front["pos"] = sim.pos + Vector2(0.7, 0.7)
	for b: Dictionary in [behind, front]:
		b["prev"] = b["pos"]
	view.update(0.0, Vector2(960, 540), 1.0)
	var z := {}
	for i: int in view._bands:
		for a: Dictionary in view._bands[i].actors:
			z[a["sprite"]] = int(view._bands[i].z_index)
	k.ok(z.has("robot/harvester") and int(z["robot/harvester"]) < view._player.z_index, "a robot behind the farmer is drawn behind her")
	k.ok(z.has("robot/collector") and int(z["robot/collector"]) > view._player.z_index, "a robot in front of her is drawn in front")
	for a: Dictionary in fx.actors():
		if String(a["sprite"]).begins_with("robot/"):
			k.ok((a["xf"] as Transform2D).x.x > 0.0, "a robot that has not moved faces as it is drawn: left")
	for step: float in [1.0, -1.0]:
		front["prev"] = front["pos"] - Vector2(0.2 * step, 0.0)
		var turned: Array = fx.actors().filter(func(a: Dictionary) -> bool: return a["sprite"] == "robot/collector")
		k.ok(signf((turned[0]["xf"] as Transform2D).x.x) == -step, "a robot looks where it goes")
	sim.unlocks["factory"] = true
	sim.unlocks["seasoning"] = true
	var pr: Dictionary = sim.processor_of("farm_1")
	for st: Array in [[0, 0, 0, "machine/popcorn", "machine/seasoner", "depot/crate_empty"], [5, 0, 3, "machine/popcorn_on", "machine/seasoner_on", "depot/crate_part"],
			[int(Defs.PROCESSOR["cap_in"]), int(Defs.PROCESSOR["cap_pop"]), 0, "machine/popcorn", "machine/seasoner", "depot/crate_full"]]:
		pr["in"] = st[0]
		pr["pop"] = st[1]
		pr["t2"] = st[2]
		var names: Array = fx.actors().map(func(a: Dictionary) -> String: return a["sprite"])
		k.eq(names.filter(func(n: String) -> bool: return n.begins_with("machine/")), [st[3], st[4]], "in %d, out %d: each machine is one picture, the one of its state" % [st[0], st[1]])
		k.ok(names.has(st[5]), "and the bin shows how much waits (%s)" % st[5])
	var site: Vector2 = Defs.processor_site("farm_1")
	for side: float in [-1.5, 1.5]:
		sim.pos = site + Vector2(side, side)
		sim.prev_pos = sim.pos
		view.update(0.0, Vector2(960, 540), 1.0)
		var mz: int = 0
		for i: int in view._bands:
			if view._bands[i].actors.any(func(a: Dictionary) -> bool: return String(a["sprite"]).begins_with("machine/popcorn")):
				mz = int(view._bands[i].z_index)
		k.ok((mz > view._player.z_index) == (side < 0.0), "the machine is %s her" % ["in front of" if side < 0.0 else "behind"])
	# --- the depot shows every crate as it is
	var dp: Dictionary = sim.robots.depot_of("farm_1")
	dp["crates"] = [Defs.CRATE_SIZE, Defs.CRATE_SIZE, 3]
	dp["loose"] = 5
	var dn: Array = fx.actors().filter(func(a: Dictionary) -> bool: return String(a["sprite"]).begins_with("depot/crate") and is_equal_approx((a["xf"] as Transform2D).x.x, view.atlas.scale))      # the machine's bins are drawn larger
	k.eq(dn.map(func(a: Dictionary) -> String: return a["sprite"]), ["depot/crate_full", "depot/crate_full", "depot/crate_part"], "two full crates and a partial one")
	# --- she is seen from behind while she walks away, from the front otherwise, and never between two frames of one walk
	sim.enter_area("farm_1")
	sim.pos = Vector2(243.0, 40.0)
	sim.prev_pos = sim.pos
	view.update(0.0, Vector2(960, 540), 1.0)
	var Iso: GDScript = load("res://scripts/Iso.gd")
	for c: Array in [["up", Vector2(0, -1), true], ["down", Vector2(0, 1), false], ["up left", Vector2(-1, -1), true], ["left", Vector2(-1, 0), false], ["up right", Vector2(1, -1), true], ["right", Vector2(1, 0), false]]:
		var frames := {}
		var pins := {}
		for i in 80:                                 # the first two seconds blend out the turn before
			sim.prev_pos = sim.pos
			sim.pos += Iso.to_world((c[1] as Vector2).normalized() * 5.0)
			sim.facing_right = (c[1] as Vector2).x > 0.0
			view.update(Defs.TICK, Vector2(960, 540), 1.0)
			if i > 60:
				frames[String(view.anim_frame)] = true
				pins[((view.chest_screen() - view.player_screen()) * 10.0).round() / 10.0] = true
		k.ok(frames.keys().all(func(f: String) -> bool: return f.begins_with("char/back_walk_") == bool(c[2])), "walking %s: %s" % [c[0], frames.keys()])
		k.eq(frames.size(), 4, "walking %s: all four frames of the walk" % c[0])
		k.ok(pins.size() == 1, "walking %s: her body does not swim over her feet %s" % [c[0], pins.keys()])
	k.ok(not view.back, "and she stands as she last walked")
	for i in 6:
		sim.prev_pos = sim.pos
		sim.pos += Iso.to_world(Vector2(0, -1) * (float(Defs.MAX_TICKS_PER_FRAME) * Defs.TICK * float(sim.stat("move_speed")) * Iso.px_per_unit))
		view.update(0.3, Vector2(960, 540), 1.0)
		k.eq(view.anim_state, "walk", "a frame of %d ticks is still a walk" % Defs.MAX_TICKS_PER_FRAME)
	# --- the shake: on the contact tick, a few pixels, over soon; none when it is off
	for on: bool in [true, false]:
		Settings.set_shake(on)
		k.eq(bool(Settings.read("view", "shake", not on)), on, "the choice is kept in the settings file")
		sim.pos = Vector2(243.0, 28.0)
		sim.prev_pos = sim.pos
		for i in 60:
			view.update(0.1, Vector2(960, 540), 1.0)          # the camera comes to rest
		var rest: Vector2 = view.position
		view._quake_t = 99.0
		view.on_event({"t": "swing", "tool": "giant_bomb", "from": sim.pos, "pos": sim.pos + Vector2(1.0, 0.0), "tick": sim.tick})
		var before: float = 0.0
		var most: float = 0.0
		var blow: int = int(sim.tick) + Defs.HARVEST_HIT_DELAY_TICKS
		for i in 60:
			if i % 2 == 0:
				sim.tick += 1
			view.update(1.0 / 60.0, Vector2(960, 540), 1.0)
			var off: float = view.position.distance_to(rest)
			if int(sim.tick) < blow:
				before = maxf(before, off)
			else:
				most = maxf(most, off)
		k.eq(before, 0.0, "nothing moves before the bomb lands")
		k.ok(most > 1.0 and most <= 8.0 if on else most == 0.0, "shake %s: %.1f px" % ["on" if on else "off", most])
		k.eq(view.position, rest, "and the picture comes back to where it was")
	Settings.set_shake(true)
	k.eq(view.QUAKE.keys(), ["cannon", "airstrike", "giant_bomb"], "only the three heaviest shake anything")
	k.ok(view.QUAKE.values().all(func(q: float) -> bool: return q <= 5.0), "and none by more than five pixels")
	var shaken: int = 0
	for i in 600:                                    # five bombs a second for ten seconds
		if i % 12 == 0:
			sim.tick += 6
			view.on_event({"t": "swing", "tool": "giant_bomb", "from": sim.pos, "pos": sim.pos + Vector2(1.0, 0.0), "tick": sim.tick - 6})
		view.update(1.0 / 60.0, Vector2(960, 540), 1.0)
		shaken += 1 if view._quake_t < view.QUAKE_SECONDS else 0
	k.ok(shaken > 30 and shaken < 120, "however fast the bombs fall the picture rests: it moved in %d of 600 frames" % shaken)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	k.ok(Settings.shake_for(false) and not Settings.shake_for(true), "who asks the system for less motion has none until they say so")
	Settings.set_shake(true)
	k.ok(Settings.shake_for(true), "and what they chose stands")
	# --- the gate: a door between two posts, and the farmer before it is before it
	sim.enter_area("tutorial")
	view.enter_area("tutorial")
	sim.pos = Vector2(6.0, -2.69)
	sim.prev_pos = sim.pos
	view.update(0.0, Vector2(960, 540), 1.0)
	while not view._pending.is_empty():
		view._apply_pending()
	var door: int = 9999
	var posts: Array = []
	var bands: Dictionary = view._static_bands("tutorial")
	for b: int in bands:
		for it: Dictionary in bands[b]:
			if it.get("src") == view.atlas.src("gate/door"):
				door = b
			if it["t"] == 0 and it.get("src") == view.atlas.src("fence/post"):
				posts.append((it["dst"] as Rect2).position + Vector2((it["dst"] as Rect2).size.x * 0.5, (it["dst"] as Rect2).size.y))
	k.ok(door < 9999, "the locked gate has a door")
	k.ok(door < view._player.z_index, "who stands before the gate is drawn before it (%d < %d)" % [door, view._player.z_index])
	var twice: int = 0
	for i in posts.size():
		for j in range(i + 1, posts.size()):
			if (posts[i] as Vector2).distance_to(posts[j]) < 6.0:
				twice += 1
	k.eq(twice, 0, "one post stands in one place")
	for e: Array in [[Vector2(1.0, -2.6), "north"], [Vector2(0.4, 5.0), "west"]]:
		sim.pos = e[0]
		sim.prev_pos = sim.pos
		view.update(0.0, Vector2(960, 540), 1.0)
		var near_rail: int = -9999
		for b: int in bands:
			for it: Dictionary in bands[b]:
				if it.get("src") == view.atlas.src("fence/rail"):
					var xf: Transform2D = it["xf"]
					var mid: Vector2 = xf * Vector2((it["src"] as Rect2).size.x * 0.5, (it["src"] as Rect2).size.y)
					if mid.distance_to(view._to_view(sim.pos)) < 60.0 and mid.y < view._to_view(sim.pos).y:
						near_rail = maxi(near_rail, b)
		k.ok(near_rail > -9999 and near_rail < view._player.z_index, "the %s fence is behind her" % e[1])
	_wound_up(k, main)
	_looks_ahead(k, main)
	# --- a new game begins as one
	view.back = true
	view.on_event({"t": "swing", "tool": "giant_bomb", "from": sim.pos, "pos": sim.pos + Vector2(1.0, 0.0), "tick": sim.tick})
	main._reset_game()
	view.update(0.1, Vector2(960, 540), 1.0)
	k.ok(not view.back and view.reach == 0.0 and view._quake_due < 0 and view.anim_state == "idle", "a new game keeps nothing of the farmer of the old one")
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au._exit_tree()
	main.queue_free()
	await create_timer(0.35).timeout
	await process_frame


## The game's own frame at five frame rates, with a made-up clock: the shot is on its way in every frame before the cut and has landed on the
## frame that first shows it, and so has the hand. (It ran on the frame's delta once: one frame early at 60 and 30 a second, late at five.)
func _timing(k: Kit, main: Node) -> void:
	var sim = main.sim
	var view = main.view
	var fx = view.fx
	view.tick_clock = false                      # as shipped: the picture runs on between two ticks
	sim.owned["cannon"] = true
	sim.equipped["harvest"] = "cannon"
	sim._apply_levels()
	var strip: float = 208.0
	for fps: float in [144.0, 60.0, 30.0, 20.0, 5.0]:
		sim.enter_area("farm_1")
		strip += 9.0                                 # corn nobody has cut yet
		sim.pos = Vector2(strip, 40.0)
		sim.prev_pos = sim.pos
		sim.set_auto_work(true)
		sim.harvest_cd = 0
		fx.clear()
		var acc: float = 0.0
		var flown: int = 0
		var wrong: Array = []
		var cuts: int = 0
		for f in int(fps * 10.0):
			acc += 1.0 / fps
			while acc >= Defs.TICK:
				acc -= Defs.TICK
				sim.set_move(Vector2(0.0, -0.5))
				sim.step()
			var hit: bool = false
			for e: Dictionary in sim.drain_events():
				view.on_event(e)
				fx.handle(e)
				hit = hit or e["t"] in ["hit", "whiff"]
			view.update(minf(1.0 / fps, 0.133), Vector2(960, 540), acc / Defs.TICK)          # the engine never says more than that
			for sh: Dictionary in fx.shots:
				var there: bool = float(sh["w"]) >= 0.0
				if there != (int(sim.tick) >= int(sh["due"])) or (not there and view.strike(int(sh["due"])) >= 1.0):
					wrong.append([sim.tick, sh["due"], sh["w"]])
				flown += 1 if not there else 0
			if hit:
				cuts += 1
				if not fx.shots.any(func(o: Dictionary) -> bool: return float(o["w"]) == 0.0) or view.reach < 0.9:
					wrong.append(["cut", sim.tick, view.reach])
		k.ok(cuts >= 3 and wrong.is_empty(), "%d frames a second: %d blows, each lands on the frame that shows the cut %s" % [int(fps), cuts, wrong.slice(0, 3)])
		k.ok(flown >= cuts or fps < 10.0, "and was seen to fly (%d frames)" % flown)
	sim.set_auto_work(false)
	sim.equipped["harvest"] = "hand"
	sim._apply_levels()
	sim.set_move(Vector2.ZERO)
	sim.drain_events()
	view.tick_clock = true
	view._swing_due = -1
	fx.clear()


## The owner's rule (#189, #192, #193): nothing marks a golden plant before it is cut.
func _golden_is_plain(k: Kit, view: Node, sim: Object) -> void:
	for area: String in ["farm_1", "farm_2", "farm_3", "farm_4"]:
		sim.enter_area(area)
		view.enter_area(area)
		var inf: Dictionary = sim.world.info(area)
		for i: int in AreaGen.golden_ids(inf):
			if sim.world.is_cut(area, AreaGen.cell_of_plant(inf, i)):
				continue
			var cell: Vector2i = AreaGen.cell_of_plant(inf, i)
			var uid: int = AreaGen.uid(int(inf["id"]), i)
			var gold: Dictionary = {}
			var plain: Dictionary = {}
			var bands: Dictionary = view._chunk_bands(area, cell.x / Defs.CHUNK, cell.y / Defs.CHUNK)
			for b: int in bands:
				for it: Dictionary in bands[b]:
					if int(it["uid"]) == uid:
						gold = it.duplicate()
			for b: int in bands:
				for it: Dictionary in bands[b]:
					if int(it["uid"]) != uid and it["src"] == gold.get("src"):
						plain = it.duplicate()
			var same: bool = not gold.is_empty() and not plain.is_empty() and gold.keys() == plain.keys() and (gold["dst"] as Rect2).size.is_equal_approx((plain["dst"] as Rect2).size)
			# at its own place, as the others are at theirs
			var off_gold: Vector2 = (gold["dst"] as Rect2).position - view._to_view(AreaGen.plant_pos(inf, i)) if not gold.is_empty() else Vector2.INF
			var pi: int = int(plain.get("uid", 0)) & ((1 << 40) - 1)
			var off_plain: Vector2 = (plain["dst"] as Rect2).position - view._to_view(AreaGen.plant_pos(inf, pi)) if not plain.is_empty() else Vector2.ZERO
			same = same and off_gold.distance_to(off_plain) < 0.01
			for key: String in gold:
				if not key in ["uid", "dst"] and gold[key] != plain.get(key):
					same = false
			k.ok(same, "%s: golden plant %d is drawn as any other" % [area, i])
	k.ok(view.fx.golden_marks().is_empty(), "and nothing stands over one")
	sim.enter_area("farm_1")
	view.enter_area("farm_1")


## Every tool is drawn back before a swing, not only those that need several blows for one plant (the plant of the last swing is gone then);
## it is not in the hand while it is in the air, the machine keeps its side, one beam is lit, and a swing does not follow her into another area.
func _wound_up(k: Kit, main: Node) -> void:
	var sim = main.sim
	var view = main.view
	var fx = view.fx
	var strip: float = 262.0
	for id: String in ["hand"] + HARVEST:
		sim.enter_area("farm_1")
		sim.equipped["harvest"] = id
		sim._apply_levels()
		strip -= 5.0
		sim.pos = Vector2(strip, 44.0)
		sim.prev_pos = sim.pos
		sim.set_auto_work(true)
		sim.harvest_cd = 0
		fx.clear()
		var swings: int = 0
		var drawn: int = 0
		var wound: float = 0.0
		var flying: int = 0
		var bare: int = 0
		for i in 600:
			sim.set_move(Vector2(0.0, -0.35))
			sim.step()
			for e: Dictionary in sim.drain_events():
				view.on_event(e)
				fx.handle(e)
				if e["t"] == "swing":
					swings += 1
					drawn += 1 if wound > 0.3 else 0
					wound = 0.0
			view.update(Defs.TICK, Vector2(960, 540), 1.0)
			wound = maxf(wound, view.wind)
			flying += 1 if fx.airborne("boomerang") and view.wind > 0.0 else 0
			if view._swing_due == int(sim.tick) + Defs.HARVEST_HIT_DELAY_TICKS and view._player.since < 0.0:
				bare += 1
		k.ok(swings >= 5 and drawn >= swings - 2, "%s: drawn back before %d of %d swings" % [id, drawn, swings])
		k.eq(flying, 0, id + ": not in the hand while it is in the air")
		k.eq(bare, 0, id + ": and still held on the first frame of a swing")
	# the recovery is as long as the table says
	view.on_event({"t": "swing", "tool": "cannon", "from": sim.pos, "pos": sim.pos + Vector2(1, 0), "tick": sim.tick})
	sim.set_auto_work(false)
	sim.tick += Defs.HARVEST_HIT_DELAY_TICKS
	var rest: int = 0
	while view._swing_due >= 0 and rest < 100:
		view.update(1.0 / 60.0, Vector2(960, 540), 1.0)
		rest += 1
	k.near(float(rest) / 60.0, float(ToolLook.of("cannon")["recover"]), 0.05, "the cannon is put away in its own time")
	# between two ticks the shot moves on
	view.tick_clock = false
	view.robot_alpha = 0.2
	var early: float = view.strike(int(sim.tick) + 3)
	view.robot_alpha = 0.8
	k.ok(view.strike(int(sim.tick) + 3) > early + 0.05, "a shot moves between two ticks")
	view.tick_clock = true
	# the side a machine stands on is kept for a target above or below, and its barrel tips towards it
	view._tool_side = -1.0
	view._reach_dir = Vector2(0.2, -0.98)
	view.update(0.0, Vector2(960, 540), 1.0)
	k.eq(view._tool_side, -1.0, "the machine does not change sides for a plant straight above")
	view._reach_dir = Vector2(0.9, -0.4)
	view.update(0.0, Vector2(960, 540), 1.0)
	k.eq(view._tool_side, 1.0, "it does for one on the other side")
	var up: Dictionary = ToolLook.pose(view.atlas, "cannon", Vector2(0.3, -0.95), 0.0, 0.1, 0.0, 1.0)
	var level: Dictionary = ToolLook.pose(view.atlas, "cannon", Vector2(1.0, 0.0), 0.0, 0.1, 0.0, 1.0)
	k.ok((up["xf"] as Transform2D).y.x != (level["xf"] as Transform2D).y.x, "and it tips towards what it aims at")
	# one beam
	fx.clear()
	for q in 3:
		fx.handle({"t": "swing", "tool": "laser", "pattern": "line", "from": sim.pos, "pos": sim.pos + Vector2(1.0, float(q)), "tick": int(sim.tick) - 6 + q})
	fx.update(0.0)
	fx.update(0.0)
	k.eq(fx.shots.filter(func(o: Dictionary) -> bool: return float(o["w"]) >= 0.0).size(), 1, "several ticks in one frame light one beam")
	fx.clear()
	# a swing ends with the area it was begun in
	view.on_event({"t": "swing", "tool": "giant_bomb", "from": sim.pos, "pos": sim.pos + Vector2(1, 0), "tick": sim.tick})
	view.enter_area("farm_1")
	view.update(0.0, Vector2(960, 540), 1.0)
	k.ok(view.reach == 0.0 and view._player.since < 0.0 and view._quake_due < 0, "a swing does not follow her into another area")
	sim.equipped["harvest"] = "hand"
	sim._apply_levels()
	sim.set_move(Vector2.ZERO)


## While she is steered only a blow turns her, and it turns her for as long as it lasts. The pull-back before it does not (she may leave that plant before
## the blow falls: a tenth of a second the other way, and back), nor does it turn her back from the plants she is working on: with a quick tool there is
## a moment between two blows, and she blinked ahead in it, up to twice a second. Standing still she turns for the pull-back already: the plant stays, and she too.
func _looks_ahead(k: Kit, main: Node) -> void:
	var sim = main.sim
	var view = main.view
	var fx = view.fx
	var ways: Array = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var speed: int = -1
	for i in Defs.UPGRADES.size():
		speed = i if Defs.UPGRADES[i]["id"] == "harvest_speed" else speed
	for c: Array in [["hand", 0], ["pitchfork", 0], ["knife", 0], ["airstrike", 0], ["hand", 4], ["pitchfork", 3], ["pitchfork", 4], ["knife", 3], ["knife", 4], ["grenade", 0], ["cannon", 4]]:
		var name: String = "%s, Harvest Speed %d" % c
		var wrong: int = 0           # looks away with no blow on the screen and none before it
		var left: int = 0            # looks away from the plant of the blow on the screen
		var blinks: int = 0          # looks ahead for a tenth of a second at most between two blows on the other side
		var third: int = 0           # an arm drawn back on the side she looks away from, seen from the front
		var wound: float = 0.0
		var blows: int = 0
		var turned: int = 0
		for way: Vector2 in ways:
			sim.world.cut.clear()
			sim.world.cut_count.clear()
			sim.hp_left.clear()
			sim.drops.clear()
			sim.enter_area("farm_1")
			view.enter_area("farm_1")
			sim.equipped["harvest"] = c[0]
			sim.levels[speed] = c[1]
			sim._apply_levels()
			sim.set_auto_work(true)
			sim.harvest_cd = 0
			sim.pos = Vector2(243.0, 28.0)
			sim.prev_pos = sim.pos
			var side: float = 0.0
			var ahead: int = 99
			for i in 180:
				sim.set_move(way.normalized())
				sim.step()
				for e: Dictionary in sim.drain_events():
					view.on_event(e)
					if e["t"] == "swing":
						blows += 1
						side = view._reach_dir.x
				view.update(Defs.TICK, Vector2(960, 540), 1.0)
				if i <= 5:
					continue
				var on: bool = view._player.since >= 0.0
				var away: bool = view.player_flip() != sim.facing_right
				if on and absf(side) > 0.2:
					left += 1 if view.player_flip() != (side > 0.0) else 0
					turned += 1 if away else 0
				if away:
					blinks += 1 if ahead >= 1 and ahead <= 3 else 0
					wrong += 1 if not on and ahead > 0 else 0
					ahead = 0
				else:
					ahead += 1
				wound = maxf(wound, view.wind if not on else 0.0)
				third += 1 if not on and view.wind > 0.0 and not view.back and absf(view._player.reach_dir.x) > 0.2 and (view._player.reach_dir.x > 0.0) != view.player_flip() else 0
		k.ok(blows >= 5 and turned > 0 and (wound > 0.5 or c[1] == 4), "%s: she swings as she walks, turns for it and draws back for it (%d, %d, %.2f)" % [name, blows, turned, wound])
		k.eq(wrong, 0, "%s: she does not look away before there is a blow" % name)
		k.eq(left, 0, "%s: and looks at its plant while there is one" % name)
		k.eq(third, 0, "%s: she has no third hand" % name)
		k.ok(blinks * 10 <= blows, "%s: she does not blink ahead between two blows (%d of %d)" % [name, blinks, blows])
	# turning round again and again: a heavy tool stays up as long as corn is near, and it must not keep her looking where she came from
	for tool: String in ["grenade", "cannon", "laser", "airstrike", "giant_bomb"]:
		var longest: int = 0
		var backwards: int = 0
		for way: Vector2 in ways:
			sim.world.cut.clear()
			sim.world.cut_count.clear()
			sim.hp_left.clear()
			sim.enter_area("farm_1")
			view.enter_area("farm_1")
			sim.equipped["harvest"] = tool
			sim.levels[speed] = 0
			sim._apply_levels()
			sim.harvest_cd = 0
			sim.pos = Vector2(243.0, 28.0)
			sim.prev_pos = sim.pos
			for i in 210:
				sim.set_move(way.normalized() * (1.0 if i % 42 < 21 else -1.0))
				sim.step()
				for e: Dictionary in sim.drain_events():
					view.on_event(e)
				view.update(Defs.TICK, Vector2(960, 540), 1.0)
				backwards = backwards + 1 if i > 5 and view._player.since < 0.0 and view.player_flip() != sim.facing_right else 0
				longest = maxi(longest, backwards)
		k.ok(longest <= 4, "%s: turning round, she does not go on looking where she came from (%d ticks)" % [tool, longest])
	# pressed against a fence with the key held she is steered too, though she does not move
	var pressed: int = 0
	var off: int = 0
	sim.equipped["harvest"] = "hand"
	sim._apply_levels()
	for c: Array in [["tutorial", Vector2(6.0, 10.6)], ["farm_1", Vector2(262.0, 5.0)]]:
		for way: Vector2 in ways:
			sim.world.cut.clear()
			sim.world.cut_count.clear()
			sim.hp_left.clear()
			sim.enter_area(c[0])
			view.enter_area(c[0])
			sim.harvest_cd = 0
			sim.pos = c[1]
			sim.prev_pos = sim.pos
			for i in 420:
				sim.set_move(way.normalized())
				sim.step()
				for e: Dictionary in sim.drain_events():
					view.on_event(e)
				view.update(Defs.TICK, Vector2(960, 540), 1.0)
				if i > 15 and view._move_hold <= 0.0 and view._player.since < 0.0 and view.wind > 0.0:
					pressed += 1
					off += 1 if view.player_flip() != sim.facing_right else 0
	k.ok(pressed > 0, "she draws back while she is pressed against a fence (%d frames)" % pressed)
	k.eq(off, 0, "and it does not turn her there either")
	sim.enter_area("farm_1")
	view.enter_area("farm_1")
	# standing still she may turn already for the pull-back
	sim.set_move(Vector2.ZERO)
	sim.equipped["harvest"] = "hand"
	sim.levels[speed] = 0
	sim._apply_levels()
	var early: int = 0
	for from: Vector2 in [Vector2(240.0, 36.0), Vector2(246.0, 37.0), Vector2(249.0, 39.0), Vector2(236.0, 36.0)]:
		sim.world.cut.clear()
		sim.world.cut_count.clear()
		sim.hp_left.clear()
		sim.enter_area("farm_1")
		view.enter_area("farm_1")
		sim.harvest_cd = 0
		sim.pos = from
		sim.facing_right = not sim.facing_right
		sim.prev_pos = sim.pos
		for i in 150:
			sim.step()
			for e: Dictionary in sim.drain_events():
				view.on_event(e)
			view.update(Defs.TICK, Vector2(960, 540), 1.0)
			early += 1 if i > 10 and view.reach <= 0.0 and view.wind > 0.0 and view.player_flip() != sim.facing_right else 0
	k.ok(early > 0, "standing still, she turns to the plant with the pull-back (%d frames)" % early)
	sim.drain_events()
	fx.clear()
