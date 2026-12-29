extends SceneTree
## Step 12: one sitting from a new game, with nothing but a hand. Real inputs through the engine, nothing given: every tool and upgrade is paid for with
## corn this run has cut. It writes down when things happened, what the time went into and how much pressing it took. It is a scripted pair of hands: it
## knows where the corn is and does not get tired, so it says what the numbers allow and nothing about whether a person has fun.
##   MINUTES=15 BUYS=all|upgrades|tools|none HANDS=quick|slow GUN=1  PLAY_ARGS="--fixed-fps 60" tests/play.sh session
##   DRAW=1 MINUTES=15 PLAY_TIMEOUT=1200 tests/play.sh session      in real time, with a picture of every first and every minute
## `slow` turns at under half the speed and stands still for a moment before everything it does. GUN=1 also buys the gun, which cuts nothing.
const Hands := preload("res://tests/play/hands.gd")
var TAKES: String = OS.get_environment("TAKES") if OS.get_environment("TAKES") != "" else "best"      # under the demo's rule: "best" takes the dearest tool first, "order" the cheapest first, "never" none
const BEST: Array[String] = ["rocket", "vacuum", "rake", "hand"]       # what it cuts with, of what it has
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0
var buys := "all"
var slow := false
var last := 0
var spent := {"cut": 0, "walk": 0, "wait": 0, "page": 0, "shop": 0}      # ticks
var pressed := 0                       # how often the button or a key went down
var held_down := 0                     # ticks with the button down
var firsts := {}
var minutes_log: Array = []
var bought: Array = []
var idle_since := 0                    # the last tick something new was bought or finished
var longest_gap := 0
var goal_field := -1
var goal := -1
var look_again := 0
var plants: Dictionary = {}
var cleared: Array = []

func _initialize() -> void:
	run.call_deferred()

func over() -> bool:
	return r.tick >= last

func first(what: String) -> void:
	if not firsts.has(what):
		firsts[what] = snappedf(r.tick / 60.0, 0.1)
		h.shot("%04d_first_%s" % [r.tick / 60, what])
		h.note("first " + what, {"cents": r.cents, "corn": r.harvested})

## What an awaited piece of the sitting took is put to its account.
func think() -> void:
	if slow:
		await h.ticks(60)

func account(name: String, from: int) -> void:
	spent[name] += r.tick - from

func _physics_process(_dt: float) -> bool:
	if r != null and r.tick > 0:
		held_down += 1 if r.holding else 0
		if r.tick % 3600 == 0 and (minutes_log.is_empty() or minutes_log[-1]["minute"] != r.tick / 3600):
			minutes_log.append({"minute": r.tick / 3600, "corn": r.harvested, "earned_dollars": earned() / 100, "held": r.held, "upgrades": r.owned.values().reduce(func(a: int, b: int) -> int: return a + b, 0), "tools": r.tools.keys(), "cleared": range(r.field.clusters.size()).filter(r.cleared).size(), "waiting_corn": r.corn + r.hopper + r.popping * r.value("machine.corn"), "unsold_popcorn": r.tray + r.popcorn, "cents": r.cents})
			h.shot("%04d_minute" % (r.tick / 60))
	return false

func earned() -> int:
	var all: int = r.cents
	for id: String in r.owned:
		for i in r.level(id):
			all += int(r.upgrade(id)["cents"][i])
	for id: String in r.tools:
		all += 0 if r.gifts.has(id) else int(r.tool(id)["cents"])      # what the demo gave was not earned
	return all

## The next thing to save for: the cheapest that is on offer, among what this sitting buys. The gun is left out: it cuts nothing.
func wanted() -> Dictionary:
	var all: Array = []
	if buys in ["all", "upgrades"]:
		for u in r.data["upgrades"]:
			if r.shown(u["id"]) and r.price(u["id"]) >= 0:
				all.append({"kind": "upgrade", "id": u["id"], "cents": r.price(u["id"])})
	if buys in ["all", "tools"]:
		for t in r.data["tools"]:
			if not r.owns(t["id"]) and (t["id"] != "gun" or OS.get_environment("GUN") == "1"):
				if r.free_tools():                    # the demo: each is there for the taking. This player goes for them after the first sale, the dearest first
					if r.sold > 0 and TAKES != "never":
						all.append({"kind": "tool", "id": t["id"], "cents": -int(t["cents"]) if TAKES == "best" else int(t["cents"]) - 100000000})
				else:
					all.append({"kind": "tool", "id": t["id"], "cents": int(t["cents"])})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cents"] < b["cents"])
	return {} if all.is_empty() else all[0]

func got(what: Dictionary) -> void:
	longest_gap = maxi(longest_gap, r.tick - idle_since)
	idle_since = r.tick
	bought.append({"id": what["id"], "level": r.level(what["id"]) if what["kind"] == "upgrade" else 1, "dollars": (0 if what["kind"] == "tool" and r.free_tools() else what["cents"] / 100), "at_s": snappedf(r.tick / 60.0, 0.1), "corn": r.harvested})
	h.note("bought", bought[-1])
	first("upgrade" if what["kind"] == "upgrade" else String(what["id"]))

func shop(id: String) -> bool:
	var s: Vector2 = r.stand(r.tool(id))
	if not await h.go(Vector2(0, 4.6), 0.6) or not await h.go(s + Vector2(0, -1.6), 0.4):
		return false
	for i in 90:
		if h.turn_to(s, 1.2):
			break
		await physics_frame
	h.button(true)
	pressed += 1
	await h.ticks(3)
	h.button(false)
	await h.ticks(20)
	return r.owns(id)

func take(id: String) -> void:
	if r.held != id and r.owns(id):
		var code: Key = KEY_1 + ["hand", "rake", "vacuum", "gun", "rocket"].find(id)
		h.key(code, true)
		pressed += 1
		await h.ticks(2)
		h.key(code, false)
		await h.ticks(2)

func best() -> String:
	for id in BEST:
		if r.owns(id):
			return id
	return "hand"

## The plant to go for next: the closest one of the field that was begun, for a field is a thing to finish; then of the field nearest to the hub.
func plant() -> int:
	if goal_field < 0 or r.cleared(goal_field):
		if goal_field >= 0:
			cleared.append({"field": r.field.clusters[goal_field]["id"], "size": r.field.clusters[goal_field]["size"], "at_s": r.tick / 60})
			h.note("cleared", cleared[-1])
			idle_since = r.tick
		goal_field = -1
		var least := INF
		for id in range(0, r.field.hp.size()):
			if r.field.hp[id] > 0 and not r.cleared(r.field.cluster_of[id] - 1):
				var far: float = r.field.centre(id).distance_squared_to(Vector2(0, -9.0) if cleared.is_empty() else r.place())
				if far < least:
					least = far
					goal_field = r.field.cluster_of[id] - 1
		plants = {}
		for id in range(0, r.field.hp.size()):
			if r.field.hp[id] > 0 and r.field.cluster_of[id] == goal_field + 1:
				plants[id] = true
		goal = -1
	if goal_field < 0:
		return -1
	if goal < 0 or r.field.hp[goal] == 0 or r.tick >= look_again:
		look_again = r.tick + 120
		goal = -1
		var least := INF
		for id: int in plants.keys():
			if r.field.hp[id] == 0:
				plants.erase(id)
			elif r.place().distance_squared_to(r.field.centre(id)) < least:
				least = r.place().distance_squared_to(r.field.centre(id))
				goal = id
	return goal

## Corn for the next thing, or for as long as a person might stay before looking at the shop again.
func cut() -> void:
	var from: int = r.tick
	await take(best())
	var w := wanted()
	var each: float = float(r.value("machine.popcorn")) / r.value("machine.corn") * r.value("stall.cents")
	var need: int = 10 if r.harvested == 0 else (600 if w.is_empty() else ceili(maxf(0.0, float(w["cents"]) - r.cents - r.tray * r.value("stall.cents") - r.hopper * each) / each / 10.0) * 10)
	need = maxi(need, 10)
	if w.is_empty():
		need = 1000000000                      # there is nothing left to buy: it cuts on, and a sale is only a walk
	var near := plant()
	if r.harvested > 0 and near >= 0 and r.place().distance_to(r.field.centre(near)) > 3.0:      # out of the house, or over cut ground: by the open way
		var out: int = r.tick
		await think()
		if not await h.go(r.field.centre(near), 2.0, 2400, true):      # a field may lie behind another: then what stands between falls first
			print("FAIL no way to the corn")
			failures += 1
			return
		account("walk", out)
		from = r.tick
	h.button(true)
	pressed += 1
	var until: int = last if w.is_empty() else mini(last, r.tick + 60 * 60)
	while r.corn < need and r.tick < until:
		var at: int = r.aimed()
		if at < 0 or r.field.hp[at] <= 0:
			var id := plant()
			if id < 0:
				break
			h.turn_to(r.field.centre(id), 1.2)
			h.key(KEY_W, r.place().distance_to(r.field.centre(id)) > 1.3)
		else:
			h.key(KEY_W, false)
		if r.harvested > 0:
			first("corn")
		await physics_frame
	h.button(false)
	h.key(KEY_W, false)
	account("cut", from)

func walk(at: Vector2, near: float) -> bool:
	var from: int = r.tick
	await think()
	var there: bool = await h.go(at, near)
	account("walk", from)
	if not there:
		print("FAIL no way to %s" % at)
		failures += 1
	return there

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var draw := OS.get_environment("DRAW") == "1"
	main.view.visible = draw
	root.disable_3d = not draw
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT") if draw else "")
	r = main.rules
	if not await h.play():                           # in by the title's own button, as a player
		print("FAIL the title did not let the hands in")
		failures += 1
	var minutes := float(OS.get_environment("MINUTES")) if OS.get_environment("MINUTES") != "" else 5.0
	buys = OS.get_environment("BUYS") if OS.get_environment("BUYS") != "" else "all"
	last = int(minutes * 3600)
	slow = OS.get_environment("HANDS") == "slow"
	if slow:
		h.turn_speed = deg_to_rad(110.0)
	var m := Vector2(r.data["machine"]["x"], r.data["machine"]["z"])
	var s := Vector2(r.data["stall"]["x"], r.data["stall"]["z"])
	while not over() and failures == 0:
		await cut()
		if over() or not await walk(m, 2.3):
			break
		await h.ticks(2)
		var from: int = r.tick
		while (r.popping_until != 0 or r.tray > 0 or r.hopper >= r.value("machine.corn")) and r.tick < from + 720 and not over():
			await physics_frame                          # up to twelve seconds: longer, and it takes what there is and comes back for the rest
		account("wait", from)
		if r.popcorn == 0:
			continue
		first("popcorn")
		if over() or not await walk(s, 2.5):
			break
		await h.ticks(3)
		first("sale")
		while not over():
			var w := wanted()
			if w.is_empty() or w["cents"] > r.cents:
				break
			from = r.tick
			await think()
			if w["kind"] == "upgrade":
				if not await h.buy(w["id"]):
					failures += 1
					print("FAIL %s was not bought" % w["id"])
					break
				pressed += 1
				account("page", from)
			else:
				if main.page != "":
					await h.close_page()
				if not await shop(w["id"]):
					failures += 1
					print("FAIL %s was not bought in the house" % w["id"])
					break
				account("shop", from)
			got(w)
		if main.page != "":
			await h.close_page()
	h.let_go()
	longest_gap = maxi(longest_gap, r.tick - idle_since)
	var all := {"kind": "scripted hands, a normal start, nothing given", "minutes": minutes, "buys": buys, "hands": "slow" if slow else "quick", "firsts_s": firsts, "bought": bought, "by_minute": minutes_log, "cleared": cleared,
		"share": spent, "walked_m": snappedf(r.walked, 1.0), "presses": pressed, "button_down_share": snappedf(float(held_down) / r.tick, 0.01), "longest_without_a_purchase_s": longest_gap / 60, "corn": r.harvested, "earned_dollars": earned() / 100,
		"left": {"bag": r.corn, "hopper": r.hopper, "in_the_pots": r.popping * r.value("machine.corn"), "tray": r.tray, "popcorn": r.popcorn, "cents": r.cents}}
	for k: String in spent:
		spent[k] = snappedf(float(spent[k]) / r.tick, 0.01)
	h.write(OS.get_environment("PLAY_OUT") + "/session_%s_%s.json" % [buys, str(minutes).replace(".", "_")], all)
	h.note("the end", {"share": spent, "corn": r.harvested, "earned_dollars": earned() / 100, "presses": pressed, "longest_gap_s": longest_gap / 60})
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
