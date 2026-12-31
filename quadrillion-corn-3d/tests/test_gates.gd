extends "res://tests/kit.gd"
## Step 26 (#259): fences and gates, by the rules alone. A fence on every boundary; a gate LOCKED until a key is turned in it, OPEN from then on,
## CROSSED once it was walked through, and only then is the fence of that boundary low enough to jump. Nothing harms a fence, and no plant of a
## locked region is aimed at or struck. The world of regions is DEVELOPMENT; the published world of two rings has no fence of this kind.
## Places are in metres: Homestead is x -48..112, z -64..64; the Hills x -208..-48, z -64..96; the Ridge x -208..-48, z -224..-64; the Coast
## x -48..144, z -224..-64. Gate 1 is in the fence at x -48 (z -57.6..-52.8), gate 2 in the fence at z -64 (x -60.8..-56), gate 3 at x -48 (z -75.2..-70.4).
const Plan := preload("res://src/world_plan.gd")
const WEST := PI * 0.5                                 # the yaw that looks to -x
const NORTH := 0.0
const EAST := -PI * 0.5
const SOUTH := PI

func plan_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))

func regions(change := Callable()) -> RefCounted:
	return let_out(fresh(1, func(d: Dictionary) -> void:
		d["world"]["layout"] = "regions"
		d["world_plan"] = plan_data()
		d["world_plan"]["keys"]["need"] = [2, 3, 3]     # the prices these checks were written with (Step 25): what is asked here is how keys work, not what they cost today
		if change.is_valid():
			change.call(d)))      # (what is asked here is not about the enclosure a farm begins in: tests/test_pen.gd)

func place_of(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

## FIXTURE: fields are cut at once and written down, as the rules write them: so many points.
func earn(r: RefCounted, ids: Array) -> void:
	for id: String in ids:
		var k := place_of(r, id)
		for c in r.field.cells_of(k):
			r.field.hp[c] = 0
		r.field.cut[k] = int(r.field.clusters[k]["size"])
		r._done(k)

## FIXTURE: the player is put somewhere, standing still, looking one way.
func put(r: RefCounted, x: float, z: float, yaw: float) -> void:
	r.pos = Vector3(x, 0, z)
	r.yaw = yaw
	r.pitch = 0.0
	r.going = Vector2.ZERO
	r.rising = 0.0
	r.holding = false

func region(r: RefCounted) -> String:
	return r.region()

## Forward for so many ticks; `jump_at`: the tick at which the jump key goes down (-1 never, -2 in every tick).
func forward(r: RefCounted, n: int, jump_at := -1, side := 0.0) -> void:
	for i in n:
		r.step(want({"move": Vector2(side, 1.0), "jump": jump_at == -2 or i == jump_at}))

func press(r: RefCounted) -> void:
	r.step(want({"harvest": true}))
	r.step(want({"harvest": false}))

## The key of harvesting, as a keyboard sends it: the game hears the key go down, and not only that it is down (#277).
func hold(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_F
	e.keycode = KEY_F
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

const Throw := preload("res://tests/throw.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	the_fences()
	locked()
	the_key_in_the_gate()
	open_is_not_crossed()
	crossed()
	no_harm()
	saves()
	both_worlds()
	await in_the_scene()
	done("gates", ["the_fences", "locked", "the_key_in_the_gate", "open_is_not_crossed", "crossed", "no_harm", "saves", "both_worlds", "in_the_scene"])

func the_fences() -> void:
	var r := regions()
	var p: RefCounted = r.plan
	var all: Array = r.fences
	var openings: Array = all.filter(func(f: Dictionary) -> bool: return f["opening"])
	ok(openings.size() == 3 and openings.all(func(f: Dictionary) -> bool: return int(f["after"]) - int(f["first"]) == 6 and int(f["gate"]) >= 0), "three openings, one for each gate, each six cells wide")
	# every edge between two cells of different regions (or a region and the outside) has exactly one piece on it, and no piece stands anywhere else
	var covered := {}
	for f: Dictionary in all:
		for n in range(int(f["first"]), int(f["after"])):
			var key := "%s %d %d" % [f["along"], f["at"], n]
			covered[key] = int(covered.get(key, 0)) + 1
	var missing := 0
	var edges := 0
	for row in range(-p.half + 1, p.half - 1):
		for col in range(-p.half + 1, p.half - 1):
			var here: int = p.region_at(p.id(col, row))
			if p.region_at(p.id(col - 1, row)) != here:
				edges += 1
				missing += 0 if covered.get("z %d %d" % [col, row], 0) == 1 else 1
			if p.region_at(p.id(col, row - 1)) != here:
				edges += 1
				missing += 0 if covered.get("x %d %d" % [row, col], 0) == 1 else 1
	ok(missing == 0 and edges == covered.size() and edges > 2400, "every one of the %d edges between two regions, or a region and the outside, has one piece of fence or gate on it, and there is none anywhere else (%d not)" % [edges, missing])
	var outer: Array = all.filter(func(f: Dictionary) -> bool: return int(f["a"]) < 0 or int(f["b"]) < 0)
	var no_gate: Array = all.filter(func(f: Dictionary) -> bool: return int(f["a"]) >= 0 and int(f["b"]) >= 0 and int(f["gate"]) < 0)
	ok(outer.size() >= 8 and outer.all(func(f: Dictionary) -> bool: return int(f["gate"]) < 0 and not f["opening"]) and no_gate.size() == 1 and [p.regions[no_gate[0]["a"]]["id"], p.regions[no_gate[0]["b"]]["id"]] == ["coast", "homestead"], "the fence round the world has no gate (%d pieces), and neither has the one between the Coast and Homestead, which only lie side by side" % outer.size())
	ok(Array(r.fence_high).all(func(h: float) -> bool: return is_equal_approx(h, 1.9)) and p.fence("low_m") < 0.87 and p.fence("tall_m") > 0.87 * 2.0, "in a new game every piece stands tall, the gates too: 1.9 m, where a jump rises 0.87 m; what is left of a fence once its gate was passed is 0.62 m")
	var jump: float = float(r.data["player"]["jump_mps"]) ** 2 / (2.0 * float(r.data["player"]["gravity_mps2"]))
	ok(absf(jump - 0.871) < 0.001, "(a jump rises %.3f m, by the data)" % jump)
	part("the_fences")

## However one runs at a fence that is locked, one stays where one is.
func locked() -> void:
	var tried := 0
	var out: Array = []
	var nearest := INF
	# [x, z, the way that looks at the fence, the fence's own place on that axis, +1 when the player is on the greater side]
	var spots: Array = [[-46.5, -30.0, WEST, -48.0, "x"], [-46.5, 20.0, WEST, -48.0, "x"], [-46.5, -55.2, WEST, -48.0, "x"],      # the fence to the Hills, and its gate
		[20.0, -62.5, NORTH, -64.0, "z"], [-30.0, -62.5, NORTH, -64.0, "z"],                                   # the fence to the Coast, which has no gate
		[110.5, 10.0, EAST, 112.0, "x"], [40.0, 62.5, SOUTH, 64.0, "z"],                                       # the world's end
		[-46.6, -62.6, WEST * 0.5, -48.0, "x"]]                                                                # the corner where four regions meet
	for fast: float in [1.0, 2.5, 6.0]:
		var r := regions(func(d: Dictionary) -> void: d["player"]["walk_mps"] = 4.6 * fast)
		for s: Array in spots:
			for turn: float in [-1.1, -0.5, 0.0, 0.5, 1.1]:
				for jumps: int in [-1, -2, 4, 9, 14]:
					put(r, s[0], s[1], float(s[2]) + turn)
					forward(r, 100, jumps)
					tried += 1
					var at: float = r.pos.x if s[4] == "x" else r.pos.z
					nearest = minf(nearest, absf(at - float(s[3])))
					if region(r) != "homestead":
						out.append([fast, s, turn, jumps, region(r)])
	ok(out.is_empty(), "%d runs at the fences of Homestead with every gate locked (straight and askew, without a jump, with one at three moments and with the key held down, at 1, 2.5 and 6 times the speed, at the gate, at the corner of four regions, at the world's end): nobody leaves Homestead%s" % [tried, "" if out.is_empty() else " %s" % [out.slice(0, 3)]])
	ok(nearest >= 0.28 + 0.12 - 0.002 and nearest < 0.5, "and the body comes to the fence and no further: its middle stays %.3f m from the line, its own radius and half the fence" % nearest)
	# FIXTURE for the ground that is to come (hills, a bridge): a body that is high above the ground, as one who stands on a height beside the fence
	var high := regions()
	var over := 0
	for up: float in [1.0, 2.5, 6.0, 30.0]:
		for s: Array in [[-46.5, 20.0, WEST], [-46.5, -55.2, WEST], [20.0, -62.5, NORTH], [110.5, 10.0, EAST]]:
			put(high, s[0], s[1], s[2])
			high.pos.y = up
			forward(high, 160, -2)
			over += 0 if region(high) == "homestead" else 1
	ok(over == 0, "from 1, 2.5, 6 and 30 m above the ground (the heights that are to come), at a fence, a gate and the world's end that are locked: sixteen falls with the forward key down, none over. A tall fence is not a matter of height")
	put(high, -47.0, 20.0, WEST)
	high.pos.y = 8.0
	high.pitch = -0.5
	high.tools = {"rocket": true}
	high.held = "rocket"
	ok(high.sighted(12.0) == -1 and high.targets().is_empty(), "and from 8 m up, looking down over the fence at the Hills' corn with the rocket: nothing is aimed at")
	# set down inside the thickness of the fence, or beyond it: the rules put nobody through
	var r2 := regions()
	put(r2, -47.95, 10.0, WEST)
	forward(r2, 30)
	ok(region(r2) == "homestead" and r2.pos.x > -48.0 + 0.39, "a body that is set down inside the fence itself, 5 cm from its middle, and walks on into it comes out on the side of the region it is in (x %.2f)" % r2.pos.x)
	put(r2, -47.9, 10.0, WEST)
	r2.going = Vector2(-60.0, 0.0)                    # FIXTURE: thrown at it at 60 m/s, a metre a tick: no fence is thick enough for that
	r2.step(want())
	ok(region(r2) == "homestead", "thrown at the fence at a metre a tick, which no wall would hold: the regions hold (x %.2f)" % r2.pos.x)
	part("locked")

func the_key_in_the_gate() -> void:
	var r := regions()
	r.tools = {"gun": true}
	r.held = "gun"
	r.corn = 5
	put(r, -46.0, -55.2, WEST)
	ok(r.gate_faced() == 0 and r.gate_state(0) == r.LOCKED, "two metres before the first gate, looking at it: it is the gate that is faced")
	var seq: int = r.news_count
	press(r)
	var no: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seq and n["kind"] == "locked")
	ok(no.size() == 1 and no[0]["gate"] == "g1" and no[0]["keys"] == 0 and no[0]["need"] == 2 and no[0]["next"] and r.gate_state(0) == r.LOCKED, "a press without a key: the gate says no, and what it wants: a key, which is 0/2 away")
	ok(r.corn == 5 and r.ammo == 0 and r.clip == 0 and r.shots.is_empty() and not told(r, seq).has("armed") and not told(r, seq).has("shot"), "and the gun in the hand took no corn for it and shot nothing")
	earn(r, ["f00", "f01"])
	ok(r.keys_held() == 1, "(two fields done: a key)")
	put(r, -40.0, -55.2, WEST)
	r.held = "hand"
	seq = r.news_count
	for i in 90:                                       # the button is down all the way to the gate, as one who walks up cutting
		r.step(want({"move": Vector2(0, 1), "harvest": true}))
	ok(r.gate_faced() == 0 and r.gate_state(0) == r.LOCKED and r.keys_held() == 1 and not told(r, seq).has("gate") and not told(r, seq).has("locked") and r.corn == 5, "walking up to the gate with the button held down turns no key: it is kept, and the gate stays shut")
	r.step(want({"harvest": false}))
	put(r, -46.0, -55.2, EAST)
	press(r)
	ok(r.gate_state(0) == r.LOCKED and r.keys_held() == 1, "nor does a press with the back to it")
	put(r, -44.5, -55.2, WEST)
	press(r)
	ok(r.gate_state(0) == r.LOCKED and r.keys_held() == 1, "nor one from 3.5 m away")
	put(r, -46.0, -50.0, WEST)
	press(r)
	ok(r.gate_state(0) == r.LOCKED and r.keys_held() == 1 and r.gate_faced() == -1, "nor one before the fence beside the gate")
	put(r, -46.0, -55.2, WEST)
	seq = r.news_count
	r.step(want({"harvest": true}))
	ok(r.gate_state(0) == r.OPEN and r.keys_held() == 0 and r.keys_spent() == 1 and told(r, seq).count("gate") == 1 and r.ledger["opened"] == ["g1"] and r.ledger["crossed"].is_empty(), "one press before it, looking at it: the key is turned, exactly one, and the gate is open in the same tick")
	for i in 30:
		r.step(want({"harvest": true}))                  # and the button stays down
	r.step(want({"harvest": false}))
	press(r)
	ok(r.keys_spent() == 1 and r.gate_faced() == -1 and told(r, seq).count("gate") == 1, "held on, and pressed again: no second key is asked, and the gate is no longer something to press")
	# the wrong gate
	var w := regions()
	earn(w, ["f00", "f01"])
	put(w, -58.4, -66.0, SOUTH)                        # FIXTURE: set down on the Ridge, before the second gate, with the first one shut
	seq = w.news_count
	press(w)
	var said: Array = w.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seq and n["kind"] == "locked")
	ok(w.gate_faced() == 1 and w.keys_held() == 1 and w.gate_state(1) == w.LOCKED and said.size() == 1 and not said[0]["next"], "a key is not turned in a gate that is not its turn: the second gate, with the first one shut, keeps shut and the key is kept")
	part("the_key_in_the_gate")

func open_is_not_crossed() -> void:
	var r := regions()
	earn(r, ["f00", "f01"])
	put(r, -46.0, -55.2, WEST)
	press(r)
	var hills_fence: Array = range(r.fences.size()).filter(func(i: int) -> bool: return int(r.fences[i]["gate"]) == 0 and not r.fences[i]["opening"])
	var the_opening: int = range(r.fences.size()).filter(func(i: int) -> bool: return int(r.fences[i]["gate"]) == 0 and r.fences[i]["opening"])[0]
	ok(r.gate_state(0) == r.OPEN and r.fence_high[the_opening] == 0.0 and hills_fence.all(func(i: int) -> bool: return is_equal_approx(r.fence_high[i], 1.9)), "the gate is open: its opening is free, and the fence to both sides of it stands as tall as before")
	var over := 0
	for z: float in [-30.0, 20.0]:
		for jumps: int in [-2, 4, 9, 14]:
			put(r, -46.5, z, WEST)
			forward(r, 100, jumps)
			over += 0 if region(r) == "homestead" else 1
	ok(over == 0 and r.gate_state(0) == r.OPEN, "with the gate open and not yet passed, nobody jumps its fence: eight runs at it, none over")
	put(r, -100.0, 0.0, WEST)                          # FIXTURE: set down in the Hills without having walked there
	forward(r, 20)
	ok(r.gate_state(0) == r.OPEN and r.ledger["crossed"].is_empty(), "being set down in the Hills is not having passed the gate")
	var back := regions()
	back.from_save(Save.exact(Save.plain(r.to_save())))
	ok(back.gate_state(0) == back.OPEN and back.ledger["crossed"].is_empty() and region(back) == "hills", "saved and read: open, not passed, and the player is where they were, for the Hills are open")
	# through the gate, on foot
	put(r, -46.0, -55.2, WEST)
	var seq: int = r.news_count
	forward(r, 60)
	var told_it: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seq and n["kind"] == "crossed")
	ok(region(r) == "hills" and r.gate_state(0) == r.CROSSED and told_it.size() == 1 and told_it[0]["gate"] == "g1" and told_it[0]["from"] == "homestead" and told_it[0]["to"] == "hills" and r.ledger["crossed"] == ["g1"], "walked through the open gate into the Hills: the gate is passed, and that is told once")
	ok(hills_fence.all(func(i: int) -> bool: return is_equal_approx(r.fence_high[i], 0.62)) and range(r.fences.size()).filter(func(i: int) -> bool: return int(r.fences[i]["gate"]) != 0).all(func(i: int) -> bool: return is_equal_approx(r.fence_high[i], 1.9)), "from that tick the fence between Homestead and the Hills stands low, 0.62 m, all along; every other fence is as tall as it was")
	put(r, -50.0, -55.2, EAST)
	forward(r, 60)
	put(r, -46.0, -55.2, WEST)
	forward(r, 60)
	ok(r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "crossed").size() == 1 and region(r) == "hills", "back through it and through it again: it is not passed a second time")
	part("open_is_not_crossed")

## The fence of a gate that was passed: no way through on foot, a way over with a jump, both ways, and only that fence.
func crossed() -> void:
	var r := regions()
	earn(r, ["f00", "f01"])
	put(r, -46.0, -55.2, WEST)
	press(r)
	forward(r, 60)
	ok(r.gate_state(0) == r.CROSSED, "(the first gate is passed)")
	var walked := 0
	for z: float in [-30.0, 20.0, 50.0]:
		for turn: float in [-0.8, 0.0, 0.8]:
			put(r, -46.5, z, WEST + turn)
			forward(r, 100)
			walked += 0 if region(r) == "homestead" else 1
			put(r, -49.5, z, EAST + turn)
			forward(r, 100)
			walked += 0 if region(r) == "hills" else 1
	ok(walked == 0, "on foot the low fence is a fence: eighteen walks into it from both sides, none through")
	# a jump: from how far before the fence the key may go down
	var west: Array = []
	var east: Array = []
	for cm in range(10, 260, 10):
		put(r, -48.0 + 0.40 + cm / 100.0, 20.0, WEST)
		r.going = Vector2(-4.6, 0.0)                   # at a walk, as one who comes running
		forward(r, 60, 0)
		if region(r) == "hills":
			west.append(cm)
		put(r, -48.0 - 0.40 - cm / 100.0, 20.0, EAST)
		r.going = Vector2(4.6, 0.0)
		forward(r, 60, 0)
		if region(r) == "homestead":
			east.append(cm)
	ok(west.size() >= 8 and east == west and west[-1] - west[0] == (west.size() - 1) * 10, "running at it and jumping: over when the jump begins between %.1f and %.1f m before the fence, a band of %.1f m; the same from the other side" % [west[0] / 100.0, west[-1] / 100.0, (west[-1] - west[0]) / 100.0])
	put(r, -48.0 + 0.41, 20.0, WEST)
	forward(r, 120, -2)                                 # against the fence, the jump key held down, walking on
	ok(region(r) == "hills", "standing against it and jumping while walking on carries over too: no run-up is needed")
	put(r, -48.0 + 0.41, 20.0, WEST)
	for i in 80:
		r.step(want({"jump": true}))                   # jumping on the spot
	ok(region(r) == "homestead" and r.pos.x > -48.0, "jumping on the spot beside it goes nowhere")
	# only that fence
	var other := 0
	for s: Array in [[20.0, -62.5, NORTH], [110.5, 10.0, EAST], [40.0, 62.5, SOUTH]]:
		for jumps: int in [-2, 4, 9, 14]:
			put(r, s[0], s[1], s[2])
			forward(r, 100, jumps)
			other += 0 if region(r) == "homestead" else 1
	for jumps: int in [-2, 4, 9, 14]:
		put(r, -100.0, -62.5, NORTH)                    # in the Hills, at the fence to the Ridge, whose gate is locked
		forward(r, 100, jumps)
		other += 0 if region(r) == "hills" else 1
		put(r, -206.5, 0.0, WEST)                       # in the Hills, at the world's end
		forward(r, 100, jumps)
		other += 0 if region(r) == "hills" else 1
	ok(other == 0, "the fence to the Coast (no gate), the world's end and the fence to the Ridge (gate locked) are as tall as ever: twenty runs with jumps, none over")
	# all three gates, in their order, by the hand at each
	earn(r, ["f03", "f02", "f04"])
	put(r, -58.4, -62.0, NORTH)
	press(r)
	forward(r, 80)
	ok(region(r) == "ridge" and r.gate_state(1) == r.CROSSED and r.keys_held() == 0, "the second key in the second gate, and through it: the Ridge")
	earn(r, ["f08", "f12", "f05"])
	put(r, -50.0, -72.8, EAST)
	press(r)
	forward(r, 80)
	ok(region(r) == "coast" and r.gate_state(2) == r.CROSSED and r.ledger["crossed"] == ["g1", "g2", "g3"] and r.keys_made() == 3 and r.keys_spent() == 3, "the third, and through it: the Coast. Three keys made, three spent, three gates passed")
	# home from the Coast round the corner post: over the fence to the Ridge, the one to the Hills, the one to Homestead
	put(r, -46.5, -68.0, WEST)
	forward(r, 120, -2)
	var hops: Array = [region(r)]
	put(r, r.pos.x, -65.5, SOUTH)
	forward(r, 120, -2)
	hops.append(region(r))
	put(r, -49.5, r.pos.z, EAST)
	forward(r, 120, -2)
	hops.append(region(r))
	ok(hops == ["ridge", "hills", "homestead"], "from the Coast home in three hops round the corner post, without going to a gate: %s" % [hops])
	put(r, 20.0, -62.5, NORTH)
	forward(r, 120, -2)
	ok(region(r) == "homestead", "and still not over the fence between Homestead and the Coast, which has no gate")
	part("crossed")

func no_harm() -> void:
	var r := regions()
	# the nearest plant of the Hills to the fence, and a place in Homestead from which a rocket would reach it
	var best := -1
	var least := INF
	for c in r.field.cells_of(place_of(r, "f04")) + r.field.cells_of(place_of(r, "f08")) + r.field.cells_of(place_of(r, "f12")):
		var at: Vector2 = r.field.centre(c)
		if absf(at.x + 48.0) < least and at.y > -60.0 and at.y < 60.0:
			least = absf(at.x + 48.0)
			best = c
	var plant: Vector2 = r.field.centre(best)
	ok(least >= 3.2 and least < 9.0, "(the corn of the Hills nearest to Homestead's fence stands %.1f m behind it: nearer than a rocket flies)" % least)
	r.tools = {"rocket": true, "vacuum": true}
	r.held = "rocket"
	put(r, -47.0, plant.y, WEST)
	r.pitch = 0.12                                     # over the fence
	ok(r.sighted(12.0) == -1 and r.aimed() == -1 and r.targets().is_empty(), "from Homestead, with the rocket, looking over the fence at the Hills' corn %.1f m away: nothing is aimed at" % absf(plant.x + 47.0))
	var before: int = r.field.hp[best]
	for i in 200:
		r.step(want({"harvest": true}))
	var bursts := func(by: String) -> Array: return r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "blast" and n["by"] == by)
	var lost := func() -> int: return ["f04", "f05", "f08", "f09", "f12"].map(func(id: String) -> int: return r.field.cut[place_of(r, id)]).reduce(func(a: int, b: int) -> int: return a + b)
	ok(bursts.call("wall").size() == 2 and lost.call() == 0, "the button held for 200 ticks: two rockets burst on the tall fence, and nothing behind it is cut")
	var here_cut: int = r.harvested
	r.pitch = PI * 0.5                                 # and over it: as steep as it takes to come down on that corn
	while r.pitch > 0.8 and (not Throw.lands(r).has("at") or absf(Throw.lands(r)["at"].x - plant.x) > 1.0):
		r.pitch -= 0.005
	var steep: float = r.pitch
	steps(r, 420, {"harvest": true})
	var blast: Array = bursts.call("ground")
	ok(blast.size() >= 2 and blast.all(func(n: Dictionary) -> bool: return n["of"] == 0 and r.plan.region_at(r.field.at(Vector2(n["at"][0], n["at"][2]))) == r.plan.place("hills")) and r.field.hp[best] == before and lost.call() == 0 and r.harvested == here_cut, "%d more thrown over it come down among the Hills' corn: bursts of no plants" % blast.size())
	r.flying = []
	r._blow(best, {"plant": best, "first": best, "of": 1, "by": "hand", "yaw": 0.0})
	ok(r.field.hp[best] == before, "nor does a blow that is struck at it by whatever means")
	var gap: float = 2.0 * int(r.plan.data["margin"]) * r.plan.cell
	ok(gap > 7 * 0.8, "no blast lies over two regions' corn: the corn of two regions is %.1f m apart at least, and a blast is %.1f m deep" % [gap, 7 * 0.8])
	# the fence itself: popcorn stops at it, and it stands
	r.tools = {"gun": true}
	r.held = "gun"
	r.ready_at = 0
	r.corn = 30
	put(r, -45.0, 30.0, WEST)
	var seq: int = r.news_count
	var high: PackedFloat32Array = r.fence_high.duplicate()
	for i in 120:
		r.step(want({"harvest": true}))
	var stopped: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > seq and n["kind"] == "spent" and n["by"] == "wall")
	ok(stopped.size() >= 5 and stopped.all(func(n: Dictionary) -> bool: return absf(float(n["at"][0]) + 48.0) < 0.2) and r.fence_high == high and r.fences.size() == high.size(), "popcorn shot at the tall fence from 3 m stops at it (%d of them, at x %.2f), and the fence stands as it stood" % [stopped.size(), stopped[0]["at"][0] if not stopped.is_empty() else 0.0])
	# once the Hills are open their corn can be struck
	earn(r, ["f00", "f01"])
	r.open_gate("g1")
	r.held = "rocket"
	r.tools = {"rocket": true}
	put(r, -47.0, plant.y, WEST)
	r.pitch = 0.12
	ok(r.sighted(12.0) >= 0 and r.plan.region_at(r.sighted(12.0)) == r.plan.place("hills") and r.aimed() == -1, "with the first gate open the Hills' corn is in the line of sight; from a metre before the tall fence the fence is in the way of it")
	put(r, -46.0, -55.2, WEST)
	forward(r, 60)                                     # through the gate: the fence is low
	put(r, -47.0, plant.y, WEST)
	r.pitch = 0.12
	ok(r.gate_state(0) == r.CROSSED and r.sighted(12.0) >= 0 and not r._behind(r.sighted(12.0)), "and once the gate was passed the same look over the low fence finds it")
	r.pitch = steep
	r.holding = false
	r.ready_at = 0
	steps(r, 1, {"harvest": true})
	steps(r, 400)
	ok(lost.call() > 10 and r.field.hp[best] == 0, "and the same throw cuts %d plants there" % lost.call())
	# and what is locked behind them is still not: from the Hills, at the Ridge
	var ridge_plant: int = r.field.cells_of(place_of(r, "f05"))[-1]
	r._blow(ridge_plant, {"plant": ridge_plant, "first": ridge_plant, "of": 1, "by": "rocket", "yaw": 0.0})
	ok(r.field.hp[ridge_plant] == 100 and not r.open_land(ridge_plant) and r.open_land(r.field.cells_of(place_of(r, "f04"))[0]), "the Ridge's corn is still out of reach of every blow")
	part("no_harm")

func saves() -> void:
	var r := regions()
	earn(r, ["f00", "f01", "f03", "f02", "f04"])
	put(r, -46.0, -55.2, WEST)
	press(r)
	forward(r, 60)                                     # g1 passed
	put(r, -58.4, -62.0, NORTH)
	press(r)                                           # g2 open, not passed
	var s: Dictionary = Save.exact(Save.plain(r.to_save()))
	var b := regions()
	b.from_save(s)
	ok([b.gate_state(0), b.gate_state(1), b.gate_state(2)] == [b.CROSSED, b.OPEN, b.LOCKED] and b.fence_high == r.fence_high and b.ledger == r.ledger, "saved with the first gate passed, the second open and the third locked: read, they are that, and every fence is as high as it was")
	put(b, -49.5, 20.0, EAST)
	forward(b, 120, -2)
	ok(region(b) == "homestead", "after the reading the low fence is jumped as before")
	put(b, -100.0, -62.5, NORTH)
	forward(b, 120, -2)
	ok(region(b) == "hills", "and the fence of the open, not yet passed gate is not")
	# what a save may claim
	var lie: Dictionary = s.duplicate(true)
	lie["ledger"] = {"done": r.ledger["done"], "opened": ["g1"], "crossed": ["g1", "g2", "g3", "g1"]}
	var c := regions()
	c.from_save(lie)
	ok(c.ledger["crossed"] == ["g1"] and c.gate_state(1) == c.LOCKED and c.gate_state(2) == c.LOCKED, "a save that says three gates were passed and one was opened: one was passed")
	var inside: Dictionary = Save.exact(Save.plain(regions().to_save()))
	inside["pos"] = Save.exact(Save.plain({"p": Vector3(-100.0, 0, 0.0)}))["p"]
	var d := regions()
	d.from_save(inside)
	ok(region(d) == "homestead" and d.pos.distance_to(Vector3(float(d.data["spawn"]["x"]), 0, float(d.data["spawn"]["z"]))) < 0.01, "a save that has the player in the Hills with the gate locked: the player stands before the door")
	inside["pos"] = Save.exact(Save.plain({"p": Vector3(300.0, 0, 0.0)}))["p"]
	d = regions()
	d.from_save(inside)
	ok(region(d) == "homestead", "and one that has the player outside the world, too")
	var old: Dictionary = s.duplicate(true)                 # a save from before there were fences: a ledger with no word of passing
	old["ledger"] = {"done": r.ledger["done"], "opened": ["g1", "g2"]}
	var e := regions()
	e.from_save(old)
	ok(e.ledger["crossed"].is_empty() and e.gate_state(0) == e.OPEN and region(e) == "hills", "a save of the step before this one, with gates opened and no word of passing them: they are open, and none is passed yet")
	part("saves")

func both_worlds() -> void:
	var r := fresh()
	ok(r.fences.is_empty() and r.fence_high.is_empty() and r.gate_faced() == -1 and r.open_land(0) and r.ledger == {"done": [], "opened": [], "crossed": []}, "the published world of two rings has no fence of this kind, no gate, and all its corn can be struck")
	var first := front(r)
	stand_before(r, first)
	steps(r, 400, {"harvest": true})
	ok(r.harvested >= 2, "and it is cut as ever (%d plants in 400 ticks)" % r.harvested)
	# with every gate passed, every field of the world can be walked up to, by the lanes and the gates and nothing else: asked of the rules' own steps
	var g := regions()
	earn(g, ["f00", "f01", "f03", "f02", "f04", "f08", "f12", "f05"])
	for id: String in ["g1", "g2", "g3"]:
		g.open_gate(id)
	ok(range(g.field.clusters.size()).all(func(k: int) -> bool: return g.open_land(g.field.cells_of(k)[0])), "with the three gates open, no field of the world is locked")
	part("both_worlds")

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

## The real scene, in the world of regions (DEVELOPMENT): what is drawn is what the rules have, by the game's own input.
func in_the_scene() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                       # FIXTURE: straight into the game
	main.world_layout = "regions"
	main.world_open = true
	main.luck_seed = 3
	root.add_child(main)
	await ticks(4)
	var r: RefCounted = main.rules
	var f: Node3D = main.view.fences
	ok(f != null and f.panels > 500 and f.panels < 800 and f._gates.size() == 3 and f._uppers.keys().size() == 3, "the fences stand in the scene: %d panels of 3.2 m, three gates, and the upper parts of each gate's fence in a group of their own (the fences that stay for ever are one mesh, low and upper part)" % (f.panels if f != null else 0))
	var faces := func(shape: RefCounted) -> int: return (shape.mesh() as ArrayMesh).get_faces().size() / 3
	var near: int = faces.call(f.low_panel(0.62)) + faces.call(f.upper_panel(0.62, 1.9))
	var far: int = faces.call(f.far_low(0.62)) + faces.call(f.far_upper(0.62, 1.9))
	ok(near <= 170 and far <= 30 and f.chunks >= 20 and f.chunks <= 40 and f.get_child_count() <= 80, "a panel is %d triangles with its pickets and %d as the boards that are drawn from %d m on; the panels stand in %d stretches, each of which is drawn or not as a whole (before this was so, every picture had all of them: 120,000 triangles)" % [near, far, int(f.NEAR), f.chunks])
	var long := 0.0
	for piece: Dictionary in r.fences:
		if not piece["opening"]:
			long += maxf((piece["rect"] as Rect2).size.x, (piece["rect"] as Rect2).size.y)
	ok(absf(long - f.panels * 3.2) < f.panels * 3.2 * 0.02, "the panels are as long together as the fences of the rules: %.0f m" % long)
	var first: Dictionary = f._gates[0]                       # (#273) a timber across both leaves and a lock with a keyhole; nothing of a gate is a picture in the air
	var spans := func() -> Array:                             # how far the timber reaches on either side of the seam, in the gate's own measures
		var box: AABB = (first["bolt"] as MeshInstance3D).mesh.get_aabb()
		var hinge: Node3D = first["leaves"][0]
		return [hinge.position.x + first["bolt"].position.x + box.position.x, hinge.position.x + first["bolt"].position.x + box.end.x]
	ok(f.find_children("*", "Sprite3D", true, false).is_empty() and f.find_children("*", "Label3D", true, false).is_empty(), "no picture hangs on or over a gate")
	ok(not first["key"].visible and not first["glows"].visible and spans.call()[0] < -0.5 and spans.call()[1] > 0.5, "locked: the timber lies across both leaves (%.2f to %.2f m from the seam), no key is in the lock, and it does not shine without one in the pocket" % spans.call())
	put(r, -46.0, -55.2, WEST)
	await ticks(3)
	var turn: Control = main.hud.turn
	ok(turn.visible and main.hud.turn_icon.texture == main.hud._lock and main.hud.turn_text.text == "0/%d" % r.gauge()["need"] and main.hud.turn_text.visible, "who stands before it reads a lock and how far the key is: %s" % main.hud.turn_text.text)
	hold(true)
	await ticks(4)
	hold(false)
	var shakes := 0.0
	for i in 12:
		await ticks(1)
		shakes = maxf(shakes, absf((first["leaves"][0] as Node3D).rotation.y))
	ok(shakes > 0.004 and shakes < 0.03 and r.gate_state(0) == r.LOCKED, "a press without a key: the leaves are pulled at, and hold (%.3f rad)" % shakes)
	put(r, -46.0, -40.0, WEST)
	await ticks(40)
	ok(not turn.visible, "away from it the glass says nothing of it")
	ok(f.open_part(0) == 0.0 and is_zero_approx((f._gates[0]["leaves"][0] as Node3D).rotation.y) and (f._uppers[0] as Node3D).visible, "the first gate is shut")
	earn(r, ["f00", "f01"])
	await ticks(3)
	ok(first["glows"].visible and not f._gates[1]["glows"].visible and not f._gates[2]["glows"].visible, "with the key in the pocket the lock that it fits shines, and no other")
	put(r, -46.0, -55.2, WEST)
	await ticks(3)
	ok(turn.visible and main.hud.turn_icon.texture == main.hud._gold_key and not main.hud.turn_text.visible, "and before it the glass shows the key and a press")
	hold(true)
	await ticks(3)
	hold(false)
	await ticks(2)
	ok(r.gate_state(0) == r.OPEN and f.open_part(0) > 0.0 and f.open_part(0) < 1.0 and first["key"].visible and not first["glows"].visible, "the button before it, with the key: open by the rules at once, the key is in the lock, and the timber is on its way (%.2f)" % f.open_part(0))
	await ticks(f.SWING + 2)
	ok(f.open_part(0) == 1.0 and first["key"].visible and first["key"] is MeshInstance3D and (first["key"] as MeshInstance3D).mesh.get_faces().size() > 60 and spans.call()[1] < 0.0 and not turn.visible and absf((f._gates[0]["leaves"][0] as Node3D).rotation.y) > 1.5 and (f._uppers[0] as Node3D).visible and (f._uppers[0] as Node3D).position.y == 0.0, "%d ticks later they stand open, the timber lies on one leaf alone, the key stays in the lock, and the fence is as it was" % f.SWING)
	Input.action_press("move_forward")
	for i in 200:
		if r.gate_state(0) == r.CROSSED:
			break
		await physics_frame
	await ticks(10)
	Input.action_release("move_forward")
	var k: Control = main.hud.keys
	ok(r.gate_state(0) == r.CROSSED and r.region() == "hills" and f.sunk_part(0) > 0.0 and f.sunk_part(0) < 1.0 and (f._uppers[0] as Node3D).position.y < 0.0 and k.over_box.size.x > 100.0, "forward through it: passed, the fence's upper part is on its way into the ground (%.2f), and the glass shows the jump over a fence" % f.sunk_part(0))
	var others: Array = [main.hud.purse.get_rect(), main.hud.upgrade.get_rect(), main.hud.guide.box, main.hud.bonuses.here_box, main.hud.bonuses.row_box, main.hud.field_box.get_rect(), main.hud.bags.get_rect(), main.hud.bar.get_rect(), k.box, k.held_box]
	var on := ""
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1280, 960)]:
		for thumbs: bool in [false, true]:
			root.size = size
			main.touch.visible = thumbs
			await ticks(3)
			var mine: Rect2 = k.over_box
			var all: Array = [main.hud.purse.get_rect(), main.hud.upgrade.get_rect(), main.hud.guide.box, main.hud.bonuses.here_box, main.hud.bonuses.row_box, main.hud.field_box.get_rect(), main.hud.bags.get_rect(), main.hud.bar.get_rect(), k.box, k.held_box]
			if thumbs:
				all.append_array([main.touch._stop.get_rect(), main.touch._hand.get_rect(), main.touch._jump.get_rect(), main.touch._base.get_rect()])
			if mine.size.x < 100.0 or all.any(func(o: Rect2) -> bool: return o.size.x > 0.0 and o.intersects(mine)):
				on += " %s %s" % [size, "thumbs" if thumbs else "mouse"]
	ok(on == "" and others.size() == 10, "that sign lies on nothing else of the glass, on three glasses with thumbs and without%s" % on)
	root.size = Vector2i(1280, 720)
	main.touch.visible = false
	await ticks(f.SINKS + 4)
	ok(f.sunk_part(0) == 1.0 and not (f._uppers[0] as Node3D).visible and (f._uppers[1] as Node3D).visible and (f._uppers[2] as Node3D).visible and is_equal_approx(r.fence_high[range(r.fences.size()).filter(func(i: int) -> bool: return int(r.fences[i]["gate"]) == 0 and not r.fences[i]["opening"])[0]], 0.62), "%d ticks later only the low part of that fence is drawn, as high as the rules have it; the other fences are whole" % f.SINKS)
	await ticks(k.OVER)
	ok(k.over_box == Rect2(), "and the sign is gone")
	main.save()
	main.new_game(false)
	await ticks(3)
	f = main.view.fences
	ok(main.rules.gate_state(0) == main.rules.CROSSED and f.open_part(0) == 1.0 and f.sunk_part(0) == 1.0 and not (f._uppers[0] as Node3D).visible and main.hud.keys.over_box == Rect2() and (f._gates[0]["key"] as Node3D).visible and not (f._gates[0]["glows"] as Node3D).visible, "the game saved and read again: the gate stands open and the fence low at once, and nothing is shown as if it had just happened")
	main.world_layout = "rings"
	main.new_game(true)
	await ticks(3)
	ok(main.view.fences == null and main.rules.fences.is_empty(), "in the published world of two rings none of it is in the scene")
	main.queue_free()
	await create_timer(0.3).timeout
	part("in_the_scene")
