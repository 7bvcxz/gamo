extends "res://tests/kit.gd"
## Step 12: a thing that costs more cuts more, before the tree and after it, and what the tree adds to cutting it adds to whatever is in the hand.
## FIXTURE: tools and upgrades are given here, nothing is earned. How long a sitting takes from nothing is tests/play/session.gd.
##   godot --headless --path . --script res://tests/test_pacing.gd -- 60 whole      prints corn a second over 60 s and the minutes a field of 3,000 takes
const SWUNG: Array[String] = ["hand", "rake", "vacuum"]
const CUTS: Array[String] = ["hand", "rake", "vacuum", "rocket"]
const Throw := preload("res://tests/throw.gd")
const TURN := 0.075                     # radians a tick: 260 degrees a second, as tests/play/hands.gd

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		report(int(args[0]), args.has("whole"))
		quit()
		return
	order()
	every_tool()
	faster()
	prices()
	first_field()
	done("pacing", ["order", "every_tool", "faster", "prices", "first field"])

func whole_tree() -> Dictionary:
	var all := {}
	for u: Dictionary in rows()["upgrades"]:
		all[u["id"]] = u["cents"].size()
	return all

func given(id: String, tree: Dictionary) -> RefCounted:
	var r := fresh()
	r.qa = true
	r.owned = tree.duplicate()
	r._add_up()
	r.pos = Vector3(0.4, 0, -8.8)                 # between the starter field and the first large one, looking at the large one
	steps(r, 1, {"tool": id})
	return r

## Cut the first large field for so many ticks or until it is done: always at the closest plant, walking up to it, the button held.
func work(r: RefCounted, most: int, k := -1) -> void:
	if k < 0:
		k = r.field.cluster_of[front(r)] - 1
	var left := {}
	for id in r.field.hp.size():
		if r.field.cluster_of[id] == k + 1:
			left[id] = true
	var to := -1
	while r.tick < most and not r.cleared(k):
		if to < 0 or r.field.hp[to] == 0 or r.tick % 120 == 0:
			var least := INF
			for id: int in left.keys():
				var far: float = r.place().distance_squared_to(r.field.centre(id))
				if r.field.hp[id] == 0:
					left.erase(id)
				elif far < least:
					least = far
					to = id
		var d: Vector2 = r.field.centre(to) - r.place()
		var turn := wrapf(atan2(-d.x, -d.y) - r.yaw, -PI, PI)
		var throw: Dictionary = Throw.next(r, to) if r.held == "rocket" else {"pitch": -0.12, "walk": true}      # the rocket is thrown (#272): the look is lowered to where it is to come down
		var w := want({"harvest": r.held != "rocket" or (not throw["walk"] and absf(turn) < 0.05 and absf(throw["pitch"] - r.pitch) < 0.03)})
		w["look"] = Vector2(clampf(turn, -TURN, TURN), clampf(throw["pitch"] - r.pitch, -0.05, 0.05))
		w["move"] = Vector2(0, 1) if absf(turn) < 0.6 and throw["walk"] else Vector2.ZERO
		r.step(w)

## Step 16: how long the hundred plants before the door take, from the first step. QA access for the tools: they are given, as the next step gives them.
func first_field() -> void:
	var took := {}
	for row: Array in [["hand", {}], ["hand", {"hand": 1}], ["hand", {"hand": 1, "wide": 2, "quick": 1}], ["rake", {}], ["vacuum", {}], ["rocket", {}]]:
		var r := given(row[0], row[1])
		r.pos = Vector3(float(r.data["spawn"]["x"]), 0, float(r.data["spawn"]["z"]))
		var k: int = r.field.starter()
		work(r, 60 * 60 * 20, k)
		took["%s%s" % [row[0], "" if row[1].is_empty() else " +%d" % row[1].size()]] = snappedf(r.tick / 60.0, 0.1) if r.cleared(k) else -1.0
	print("FIRST FIELD %s" % JSON.stringify(took))
	ok(took.values().all(func(t: float) -> bool: return t > 0.0) and took["hand"] < 420.0 and took["rake"] < took["hand"] and took["vacuum"] < took["rake"] and took["rocket"] <= took["vacuum"], "the hundred plants before the door: by bare hand in %.0f s, with the first upgrades in %.0f, by rake %.0f, vacuum %.0f, rocket %.0f" % [took["hand"], took["hand +3"], took["rake"], took["vacuum"], took["rocket"]])
	part("first field")

func report(seconds: int, whole: bool) -> void:
	for tree: Dictionary in [{}, whole_tree()]:
		for id in CUTS:
			var r := given(id, tree)
			work(r, seconds * 60)
			var row := {"tree": "none" if tree.is_empty() else "whole", "tool": id, "corn_per_s": snappedf(float(r.harvested) / seconds, 0.01)}
			if whole and (id != "hand" or not tree.is_empty()):
				r = given(id, tree)
				work(r, 60 * 60 * 40)
				row["minutes_for_3000"] = snappedf(r.tick / 3600.0, 0.1) if r.harvested >= 3000 else -1.0
			print("RATE %s" % JSON.stringify(row))

func order() -> void:
	for tree: Dictionary in [{}, whole_tree()]:
		var got: Array = CUTS.map(func(id: String) -> int:
			var r := given(id, tree)
			work(r, 15 * 60)
			return r.harvested)
		ok(got[0] > 0 and got[1] > got[0] and got[2] > got[1] and got[3] > got[2], "%s: each tool cuts more than the one before it in the same 15 seconds %s" % ["with nothing bought" if tree.is_empty() else "with the whole tree", got])
	part("order")

## What is on a tool's page changes that tool and no other (#268); what is shared is shared by all. The hand's own steps cost less than the rake.
func every_tool() -> void:
	var data := rows()
	for u: Dictionary in data["upgrades"]:
		var mine: bool = u["adds"].keys().all(func(k: String) -> bool: return k.begins_with(u["tab"] + ".") or u["tab"] == "robot" and k.begins_with("porter."))      # one page for both robots (#284)
		var none: bool = not u["adds"].keys().any(func(k: String) -> bool: return CUTS.has(k.get_slice(".", 0)) or k.begins_with("gun."))
		ok(none if u["tab"] == "common" else mine, "%s is on the page of what it changes: %s" % [u["id"], u["tab"]])
		if u["tab"] == "hand":
			ok(u["cents"].all(func(c: float) -> bool: return c < data["tools"][1]["cents"]), "%s is for the bare hand, and costs less than the rake that follows it" % u["id"])
	var blows := func(id: String, tree: Dictionary) -> int:
		return ceili(float(data["plant"]["hp"]) / given(id, tree).value(id + ".damage"))
	ok(SWUNG.map(func(id: String) -> int: return blows.call(id, {})) == [3, 3, 3], "with nothing bought a plant takes three blows of each")
	ok(SWUNG.map(func(id: String) -> int: return blows.call(id, {"hand": 1, "fist": 1, "grip": 1, "nozzle": 1})) == [1, 2, 2], "and with the strong step of each, one of the hand, two of the rake and the vacuum")
	ok(SWUNG.map(func(id: String) -> int: return blows.call(id, {"grip": 1})) == [3, 2, 3], "the strong rake is the rake's alone")
	part("every_tool")

## The ticks between two uses, in which a plant is always there to be struck.
func between(id: String, tree: Dictionary) -> int:
	var r := given(id, tree)
	stand_before(r, front(r))
	var at: Array = []
	var was: int = r.struck_at
	for i in 2000:
		r.field.hp.fill(100)
		r.step(want({"harvest": true}))
		if r.struck_at != was:
			was = r.struck_at
			at.append(was)
		if at.size() == 5:
			break
	return roundi((at[4] - at[0]) / 4.0) if at.size() == 5 else -1

func faster() -> void:
	var before: Array = CUTS.map(func(id: String) -> int: return between(id, {}))
	ok(before == [60, 60, 30, 120], "with nothing bought: %s ticks between two uses" % [before])
	for n in [1, 4]:
		var then: Array = CUTS.map(func(id: String) -> int: return between(id, {"hand": 1, "quick": n}))
		ok(range(4).all(func(i: int) -> bool: return absf(then[i] - before[i] / (1.0 + 0.15 * n)) <= 1.0), "%d of the quick hand make every tool %d%% as fast: %s" % [n, 100 + 15 * n, then])
	part("faster")

## What the owner decided stays as it is; a further step of the same kind is never cheaper than the one before.
func prices() -> void:
	var data := rows()
	ok(data["upgrades"][0]["id"] == "hand" and data["upgrades"][0]["cents"] == [500.0] and data["upgrades"][0]["needs"].is_empty(), "the root is the hand, and costs exactly $5")
	ok(data["tools"].slice(0, 5).map(func(t: Dictionary) -> int: return int(t["cents"])) == [0, 10000, 50000, 150000, 500000], "the five first tools cost $100, $500, $1,500 and $5,000")
	ok(data["upgrades"].all(func(u: Dictionary) -> bool: return range(1, u["cents"].size()).all(func(i: int) -> bool: return u["cents"][i] > u["cents"][i - 1])), "every step costs more than the one before it")
	part("prices")
