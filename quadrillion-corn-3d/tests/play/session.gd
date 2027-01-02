extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 12: one sitting from a new game, with nothing but a hand. Real inputs through the engine, nothing given: every tool and upgrade is paid for with
## corn this run has cut. It writes down when things happened, what the time went into and how much pressing it took. It is a scripted pair of hands: it
## knows where the corn is and does not get tired, so it says what the numbers allow and nothing about whether a person has fun.
##   MINUTES=15 BUYS=all|upgrades|tools|none HANDS=quick|slow GUN=1  PLAY_ARGS="--fixed-fps 60" tests/play.sh session
##   DRAW=1 MINUTES=15 PLAY_TIMEOUT=1200 tests/play.sh session      in real time, with a picture of every first and every minute
## SKIP=bag never buys that one (SKIP=sack,magnet: neither of them).
## Step 47: CAP=off carries any number of popcorn, as until 0.1.12, to compare with. `haul` is the way between the machine and the stall with what the hands hold.
## Step 33: BAG=off is a bag without a bound, as until 0.1.11, to compare with.
## Step 22: ONLY=hand|rake|vacuum|rocket is a player of the demo who takes that one tool and no other. POLICY=paid is the game as it would be sold (the tools
## cost what their tags say): a PROFILE, not the demo that is published. FIRST=tools saves for the next tool before any upgrade but the first of the hand.
## What there is at 90 seconds and at 5, 15 and 30 minutes is written down in passing (marks), so that one long sitting answers for the short ones.
## Step 32: a farm begins in its enclosure: the hands finish the hundred of the first field, turn the key and wait for the fence to fall; the house and its tools are after that.
## PICKS=small is a player who wants the next key (#277): a field is a point whatever its size, so the smallest is cut first. Without it the nearest is.
## EARLY=1 is a player who then goes into the house before anything else.
## `slow` turns at under half the speed and stands still for a moment before everything it does. GUN=1 also buys the gun, which cuts nothing.
## Step 25, 31: the world of regions is what is published since 0.1.11 (WORLD=rings is the world before it). The hands cut only the fields of the regions whose gates are open,
## and with a key in the pocket they walk to the next gate, look at it, press the button before it and walk through (Step 26: until then the script
## opened it). When each point, key and gate came is written down (`keys`), and how many there were at each mark.
## Step 42: ROBOT=1 also saves for the harvest robot (#275) and its steps, and cuts on beside it; ROBOT=alone cuts no more once it has it and only waits at
## the machine and sells: what the robot does by itself. Without ROBOT it is not bought. The robot costs its price in the demo too.
## Step 51: PORTER=1 also saves for the one that brings the popcorn to the stall (#284) and its steps. Once it has it the hands bring corn to the machine and
## go back to the field: they never go to the stall again (what they held at that moment they keep). PORTER=first buys it as soon as the first robot is there.
const Hands := preload("res://tests/play/hands.gd")
var ROBOT: String = OS.get_environment("ROBOT")
var robot_since := {}                  # how things stood when it was bought
var porter_since := {}                 # and the other one
var TAKES: String = OS.get_environment("TAKES") if OS.get_environment("TAKES") != "" else "best"      # under the demo's rule: "best" takes the dearest tool first, "order" the cheapest first, "never" none
const BEST: Array[String] = ["rocket", "vacuum", "rake", "hand"]       # what it cuts with, of what it has
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0
var buys := "all"
var slow := false
var last := 0
var hauls := 0                          # ways back to the machine for more popcorn (#280)
var picked_ticks := 0                  # ticks of cutting that went into walking over corn that lies (#279)
var left_lying := 0                    # the most corn that lay about at once
var spent := {"haul": 0, "cut": 0, "walk": 0, "wait": 0, "page": 0, "shop": 0}      # ticks
var pressed := 0                       # how often the button or a key went down
var held_down := 0                     # ticks with the button down
var firsts := {}
var minutes_log: Array = []
var bought: Array = []
var idle_since := 0                    # the last tick something was bought. Until #277 a finished field set it too, and the wait before it was lost
var longest_gap := 0
var goal_field := -1
var goal := -1
var look_again := 0
var plants: Dictionary = {}
var cleared: Array = []
var ONLY: String = OS.get_environment("ONLY")
var FIRST: String = OS.get_environment("FIRST")
var PICKS: String = OS.get_environment("PICKS")      # "small": the smallest field that can be reached comes next, and only then the nearest
var marks: Array = []
var key_log: Array = []                # {what: point|key|gate, n, at_s}
var _keys_were := [0, 0, 0]
var trips := 0                         # walks to the machine
var full_ticks := 0                    # ticks with a bag in which there was no room (#266)
var visits := 0                        # walks to the stall that sold something
var longest_wait := 0                  # ticks, of one stay at the machine
var _door := Vector2.ZERO              # where a new game begins: the first field this player works on is the one before it. Until Step 22 a place north of the hub stood here, from before
                                       # there was a first field of a hundred, and the hands walked through that field to the 3,000 behind it and never finished it
const MARKS: Array[int] = [90, 180, 300, 900, 1800]      # seconds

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
		full_ticks += 1 if r.room() == 0 else 0
		left_lying = maxi(left_lying, r.field.lying)
		if r.struck_at == r.tick and (r.held == "rocket" or r.aimed() >= 0):
			first("hit")                             # the first blow that lands on a plant
		var keys_are := [r.points(), r.keys_made(), r.keys_spent()]
		for i in 3:
			if keys_are[i] != _keys_were[i]:
				key_log.append({"what": ["point", "key", "gate"][i], "n": keys_are[i], "at_s": snappedf(r.tick / 60.0, 0.1), "corn_cut": r.harvested, "held": r.held})
				h.note(["point", "key", "gate"][i], key_log[-1])
		_keys_were = keys_are
		if r.tick % 60 == 0 and marks.size() < MARKS.size() and r.tick / 60 >= MARKS[marks.size()]:
			var levels: int = r.owned.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
			marks.append({"at_s": MARKS[marks.size()], "corn_cut": r.harvested, "popcorn_made": r.made, "popcorn_sold": r.sold, "machine_visits": trips, "sale_visits": visits, "hauls": hauls, "hands_hold": r.popcorn_carry(), "picks_up_from_m": r.pickup(), "lies": r.field.lying, "waits_in_the_machine": r.tray, "bag_holds": r.carry(), "bag_full_s": full_ticks / 60, "dollars_now": r.cents / 100.0, "dollars_earned": earned() / 100.0, "upgrade_levels": levels,
				"tools": r.tools.keys(), "held": r.held, "fields_cleared": cleared.size(), "queued_corn": r.corn + r.hopper + r.popping * r.value("machine.corn"), "finished_unsold_popcorn": r.tray + r.popcorn,
				"share": {"cut": snappedf(float(spent["cut"]) / r.tick, 0.01), "walk": snappedf(float(spent["walk"]) / r.tick, 0.01), "haul": snappedf(float(spent["haul"]) / r.tick, 0.01), "wait": snappedf(float(spent["wait"]) / r.tick, 0.01), "page": snappedf(float(spent["page"]) / r.tick, 0.01), "shop": snappedf(float(spent["shop"]) / r.tick, 0.01)},
				"walked_m": snappedf(r.walked, 1.0), "longest_without_a_purchase_s": maxi(longest_gap, r.tick - idle_since) / 60, "longest_wait_s": longest_wait / 60, "guide": r.guide,
				"presses": pressed, "button_down_s": held_down / 60, "robot": robot_did(),
				"points": r.points(), "keys_made": r.keys_made(), "gates_open": r.keys_spent(), "gauge": "%d/%d" % [r.gauge()["have"], r.gauge()["need"]]})
		if r.tick % 3600 == 0 and (minutes_log.is_empty() or minutes_log[-1]["minute"] != r.tick / 3600):
			minutes_log.append({"minute": r.tick / 3600, "corn": r.harvested, "earned_dollars": earned() / 100, "held": r.held, "upgrades": r.owned.values().reduce(func(a: int, b: int) -> int: return a + b, 0), "tools": r.tools.keys(), "cleared": range(r.field.clusters.size()).filter(r.cleared).size(), "waiting_corn": r.corn + r.hopper + r.popping * r.value("machine.corn"), "unsold_popcorn": r.tray + r.popcorn, "cents": r.cents})
			h.shot("%04d_minute" % (r.tick / 60))
	return false

## What the robot has done by itself.
func robot_did() -> Dictionary:
	return {} if r.bot == null else {"cut": r.bot.cut, "brought": r.bot.brought, "trips": r.bot.trips, "driven_m": snappedf(r.bot.driven, 1.0), "works_in": r.bot.work}

func earned() -> int:
	var all: int = r.cents
	for id: String in r.owned:
		for i in r.level(id):
			all += int(r.upgrade(id)["cents"][i])
	if r.robot:
		all += int(r.data["robot"]["cents"])
	if r.porter:
		all += int(r.data["porter"]["cents"])
	for id: String in r.tools:
		all += 0 if r.gifts.has(id) else int(r.tool(id)["cents"])      # what the demo gave was not earned
	return all

## The next thing to save for: the cheapest that is on offer, among what this sitting buys. The gun is left out: it cuts nothing.
func wanted() -> Dictionary:
	var all: Array = []
	var saving: bool = FIRST == "tools" and r.level("hand") >= 1 and ["rake", "vacuum", "rocket"].any(func(id: String) -> bool: return not r.owns(id))
	if buys in ["all", "upgrades"] and not saving:
		for u in r.data["upgrades"]:
			if u.get("when", "") == "porter" and OS.get_environment("PORTER") == "":
				continue
			if not String(u["tab"]) in ["common", best()] and not (r.robot and u["tab"] == "robot"):
				continue                              # a tool's own steps are bought for the tool that is in the hand (#268)
			if not u["id"] in OS.get_environment("SKIP").split(",") and r.shown(u["id"]) and r.price(u["id"]) >= 0 and (FIRST != "tools" or r.level("hand") >= 1 or u["id"] == "hand"):
				all.append({"kind": "upgrade", "id": u["id"], "cents": r.price(u["id"])})
	if buys in ["all", "tools"] and not r.shut_in():      # the house is outside the first enclosure (Step 32)
		for t in r.data["tools"]:
			if ONLY != "" and t["id"] != ONLY:
				continue                              # this player takes one tool and no other
			if not r.owns(t["id"]) and (t["id"] != "gun" or OS.get_environment("GUN") == "1"):
				if r.free_tools():                    # the demo: each is there for the taking. This player goes for them after the first sale, the dearest first
					if r.sold > 0 and TAKES != "never":
						all.append({"kind": "tool", "id": t["id"], "cents": -int(t["cents"]) if TAKES == "best" else int(t["cents"]) - 100000000})
				else:
					all.append({"kind": "tool", "id": t["id"], "cents": int(t["cents"])})
	if ROBOT != "" and buys in ["all", "tools"] and not r.robot and not r.shut_in() and r.plan != null:
		all.append({"kind": "robot", "id": "robot", "cents": int(r.data["robot"]["cents"])})
	if OS.get_environment("PORTER") != "" and buys in ["all", "tools"] and r.robot and not r.porter:
		all.append({"kind": "porter", "id": "porter", "cents": int(r.data["porter"]["cents"])})
		if OS.get_environment("PORTER") == "first":
			return all[-1]
	for i in all.size():
		all[i]["nth"] = i
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cents"] < b["cents"] or (a["cents"] == b["cents"] and a["nth"] < b["nth"]))      # of two at one price the one the data has first: the hand, then the bag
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

## To where a robot sleeps, a look at it, and a press.
func shed(of := "robot") -> bool:
	var s: Vector2 = r.shed_at() if of == "robot" else r.porter_at()
	if not await h.go(s + Vector2(0, -2.0), 0.5, 2400, true):
		return false
	for i in 90:
		if h.turn_to(s, 0.6):
			break
		await physics_frame
	await h.ticks(2)
	h.button(true)
	pressed += 1
	await h.ticks(3)
	h.button(false)
	await h.ticks(20)
	var now := {"at_s": r.tick / 60, "corn": r.harvested, "earned": earned(), "presses": pressed, "held_down": held_down, "trips": trips, "visits": visits, "hauls": hauls, "walked": r.walked}
	if of == "porter":
		porter_since = now
		return r.porter
	robot_since = now
	return r.robot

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
		goal_field = -1
		var least := INF
		for id in range(0, r.field.hp.size()):
			if r.field.hp[id] > 0 and not r.cleared(r.field.cluster_of[id] - 1) and reached(r.field.cluster_of[id] - 1):
				var far: float = r.field.centre(id).distance_squared_to(_door if cleared.is_empty() else r.place())
				if PICKS == "small":
					far += 1.0e6 * float(r.field.clusters[r.field.cluster_of[id] - 1]["size"])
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

## Whether a field is in a region whose gate is open. In the world of two rings every field is.
func reached(k: int) -> bool:
	if r.shut_in():
		return k == r.pen_field()
	return not r.keyed() or (r.plan.data["chain"] as Array).find(r.field.clusters[k]["region"]) <= r.keys_spent()

## With a key in the pocket: to the gate it opens, on foot; a press before it, looking at it; and through it.
func to_the_gate() -> void:
	if r.pen_key():
		await out_of_the_pen()
	while r.keyed() and r.keys_held() > 0 and r.next_gate() >= 0 and not over():
		var n: int = r.next_gate()
		var g: Dictionary = r.plan.gates[n]
		var where: Dictionary = r.plan.gate_place(g)
		var mid: Vector2 = where["at"]
		var from: int = r.tick
		await think()
		var there: bool = await h.go(mid - (where["through"] as Vector2) * 2.0, 0.6, 4800, true)
		account("walk", from)
		h.note("at the gate" if there else "not at the gate", {"gate": g["id"], "walk_s": (r.tick - from) / 60, "far_m": snappedf(r.place().distance_to(mid), 0.1)})
		for i in 300:
			if h.turn_to(mid, 1.1):
				break
			await physics_frame
		await h.ticks(2)
		h.button(true)
		pressed += 1
		await h.ticks(4)
		h.button(false)
		await h.ticks(30)
		if r.gate_state(n) == r.LOCKED:
			print("FAIL the gate %s did not open to a press before it" % g["id"])
			failures += 1
			return
		from = r.tick
		if not await h.go(mid + (where["through"] as Vector2) * 3.0, 0.8, 1200) or r.gate_state(n) != r.CROSSED:
			print("FAIL the gate %s was not walked through" % g["id"])
			failures += 1
			return
		account("walk", from)
		h.note("through the gate", {"gate": g["id"], "region": r.region()})
		await over_the_fence(where, g["id"])
		await the_map(g["id"])

## Step 32: with the key of the first enclosure: to its gate, one press before it, and out when the fence is down.
func out_of_the_pen() -> void:
	var from: int = r.tick
	var gate: Vector2 = r.pen["gate"]["at"]
	first("pen_key")
	await think()
	var there: bool = await h.go(gate + Vector2(0, 1.5), 0.6)
	for i in 300:
		if h.turn_to(gate, 1.1):
			break
		await physics_frame
	await h.ticks(2)
	h.button(true)
	pressed += 1
	await h.ticks(4)
	h.button(false)
	first("pen_turned")
	while r.shut_in() and r.tick < from + 3600 and not over():
		await physics_frame
	if not over() and (not there or r.shut_in()):
		print("FAIL the first enclosure did not open")
		failures += 1
		return
	first("pen_down")
	account("walk", from)
	if OS.get_environment("EARLY") == "1" and ONLY != "" and ONLY != "hand" and r.free_tools():
		from = r.tick                                   # a player of the demo who goes into the house before anything else
		if not await shop(ONLY):
			failures += 1
			print("FAIL %s was not taken before anything else" % ONLY)
		account("shop", from)
		first(ONLY)
		h.note("taken first", {"id": ONLY, "guide": r.guide, "cents": r.cents})

## Step 31: the fence of the gate that was just passed is jumped, back and forth, by Space, six metres along it from the gate. Written down, and a
## failure of the run if it does not carry over: this is the route's own claim (#264).
func over_the_fence(where: Dictionary, gate: String) -> void:
	var from: int = r.tick
	var through: Vector2 = where["through"]
	var along := Vector2(-through.y, through.x)
	var here: String = r.region()
	var beside: Vector2 = (where["at"] as Vector2) + along * 6.0
	if not await h.go(beside + through * 2.4, 0.5, 1200, true):
		h.note("no place beside the fence", {"gate": gate})
		return
	var went: Array = []
	for way: float in [-1.0, 1.0]:                      # back into the region one came from, and over again
		var far: Vector2 = beside + through * way * 8.0
		for i in 300:
			if h.turn_to(far, 1.6):
				break
			await physics_frame
		h.key(KEY_W, true)
		for i in 300:
			if absf((r.place() - beside).dot(through)) < 1.0:
				break
			await physics_frame
		h.key(KEY_SPACE, true)
		await h.ticks(8)
		h.key(KEY_SPACE, false)
		await h.ticks(50)
		h.key(KEY_W, false)
		await h.ticks(6)
		went.append(r.region())
	account("walk", from)
	h.note("over the fence and back", {"gate": gate, "regions": went, "s": snappedf((r.tick - from) / 60.0, 0.1)})
	if went.size() != 2 or went[0] == here or went[1] != here:
		print("FAIL the fence of %s was not jumped back and forth: %s" % [gate, went])
		failures += 1

## The map is opened by M, looked at for a second, and shut by M: the game goes on behind it and the hands are back in the world after.
func the_map(gate: String) -> void:
	var at: Vector3 = r.pos
	h.key(KEY_M, true)
	await h.ticks(3)
	h.key(KEY_M, false)
	await h.ticks(6)
	var open: bool = main.page == "map" and main.map.visible
	await h.shot("%04d_map_after_%s" % [r.tick / 60, gate])
	await h.ticks(60)
	h.key(KEY_M, true)
	await h.ticks(3)
	h.key(KEY_M, false)
	await h.ticks(6)
	h.note("the map", {"after": gate, "opened": open, "shut": main.page == "", "moved_m": snappedf(r.pos.distance_to(at), 0.01)})
	if not open or main.page != "" or r.pos.distance_to(at) > 0.3:      # (the body comes to rest over a few centimetres when the hands leave it: that is not walking)
		print("FAIL the map did not open and shut by M after %s" % gate)
		failures += 1

## Corn for the next thing, or for as long as a person might stay before looking at the shop again.
func cut() -> void:
	var from: int = r.tick
	if ROBOT == "alone" and r.robot:           # the robot's corn, and no other
		await h.ticks(60)
		account("wait", from)
		return
	await take(best())
	var w := wanted()
	var each: float = float(r.value("machine.popcorn")) / r.value("machine.corn") * r.value("stall.cents")
	var need: int = 10 if r.harvested == 0 else (600 if w.is_empty() else ceili(maxf(0.0, float(w["cents"]) - r.cents - r.tray * r.value("stall.cents") - r.hopper * each) / each / 10.0) * 10)
	need = maxi(need, 10)
	if w.is_empty():
		need = 1000000000                      # there is nothing left to buy: it cuts on, and a sale is only a walk
	need = mini(need, maxi(10, r.carry()))     # what the bag holds (#266)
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
	var over_it: bool = OS.get_environment("OVER") == "1" and not r.cleared(r.pen_field()) and r.penned()      # who cuts the whole of the first field and lets fall what has no place (#279)
	while (r.corn < need and r.room() > 0 or over_it and r.penned() and not r.pen_key()) and r.tick < until:
		if r.pen_key() or (r.keyed() and r.keys_held() > 0 and r.next_gate() >= 0):
			break                                    # a key: the gate first
		if r.to_ground(r.held) and (r.tick < r.ready_at or r.field.lying >= r.room()) and h.step_to_lying(9.0):      # while the rake comes back and the next rocket goes in: over what lies
			picked_ticks += 1
			await physics_frame
			continue
		h.button(true)
		var at: int = r.aimed()
		if r.held == "rocket" or at < 0 or r.field.hp[at] <= 0:
			var id := plant()
			if id < 0:
				break
			h.step_up_to(id)
		else:
			h.key(KEY_W, false)
		if r.harvested > 0:
			first("corn")
		await physics_frame
	h.button(false)
	h.key(KEY_W, false)
	account("cut", from)

## At the machine: whether to stand there. For the very first popcorn, and when what is in the machine pays for the next thing: up to twelve seconds.
## Else back to the corn, and what is done by then is taken the next time (#266: with a small bag one comes by often).
func worth_waiting(from: int) -> bool:
	if r.tick >= from + 720 or (r.popping_until == 0 and r.tray == 0 and r.hopper < r.value("machine.corn")):
		return false
	if r.sold == 0:
		return true
	var want := wanted()
	var has: int = r.cents + r.popcorn * r.value("stall.cents")
	return not want.is_empty() and has < want["cents"] and has + (r.hopper / r.value("machine.corn") + r.popping + r.tray) * r.value("stall.cents") >= want["cents"]

func walk(at: Vector2, near: float) -> bool:
	var from: int = r.tick
	await think()
	var there: bool = await h.go(at, near)
	account("walk", from)
	if not there:
		print("FAIL no way to %s" % at)
		failures += 1
	return there

## All that the money is there for, one after the other.
func buy_all() -> void:
	while not over():
		var w := wanted()
		if w.is_empty() or w["cents"] > r.cents:
			break
		var from: int = r.tick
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
			var has: bool = false
			if w["kind"] in ["robot", "porter"]:
				has = await shed(w["kind"])
			else:
				has = await shop(w["id"])
			if not has:
				failures += 1
				print("FAIL %s was not bought in the house" % w["id"])
				break
			account("shop", from)
		got(w)
	if main.page != "":
		await h.close_page()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	if OS.get_environment("WORLD") == "rings":
		main.world_layout = "rings"                     # the world before 0.1.11, to compare with (#264)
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
	_door = Vector2(float(r.data["spawn"]["x"]), float(r.data["spawn"]["z"]))
	if OS.get_environment("POLICY") == "paid":
		r.data["policy"]["tools"] = "paid"             # PROFILE: the game as it would be sold. The demo that is published gives the tools away
	if OS.get_environment("BAG") == "off":
		h.big_bag()                                    # to compare with: the game until 0.1.11, whose bag had no bound (#266)
	if OS.get_environment("CAP") == "off":
		r.data["player"]["popcorn"] = 1000000          # to compare with: until 0.1.12 the hands held any number of popcorn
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
		await to_the_gate()
		if r.corn == 0 and r.hopper == 0 and r.tray == 0 and r.popcorn == 0 and r.popping_until == 0:
			if plant() < 0:
				break                                # nothing in the bag, and nothing left to cut that can be reached
			continue
		if over() or not await walk(m, 2.3):
			break
		await h.ticks(2)
		trips += 1
		var from: int = r.tick
		while worth_waiting(from) and not over():
			await physics_frame
		account("wait", from)
		longest_wait = maxi(longest_wait, r.tick - from)
		if r.porter and r.popcorn == 0 or r.porter and r.tray == 0:      # the other one goes to the stall
			await buy_all()
			continue
		var want := wanted()
		if r.popcorn == 0 or (r.sold > 0 and r.popcorn < 25 and r.popcorn_room() > 0 and (want.is_empty() or r.cents + r.popcorn * r.value("stall.cents") < want["cents"])):
			continue                                     # not worth the way to the stall yet
		first("popcorn")
		if over() or not await walk(s, 2.5):
			break
		await h.ticks(3)
		first("sale")
		visits += 1
		await buy_all()
		# more waits in the machine than the hands could take: back and forth, until less than a handful is left
		while r.tray >= r.popcorn_carry() and not r.porter and not over() and failures == 0:
			var walked: int = spent["walk"]
			if not await walk(m, 2.3):
				break
			await h.ticks(2)
			trips += 1
			hauls += 1
			if not await walk(s, 2.5):
				break
			await h.ticks(3)
			visits += 1
			spent["haul"] += spent["walk"] - walked
			spent["walk"] = walked
			var w := wanted()
			if not w.is_empty() and w["cents"] <= r.cents and w["kind"] == "upgrade":
				if not await h.buy(w["id"]):
					failures += 1
					print("FAIL %s was not bought" % w["id"])
					break
				pressed += 1
				got(w)
				await h.close_page()
	h.let_go()
	longest_gap = maxi(longest_gap, r.tick - idle_since)
	if OS.get_environment("AGAIN") == "1" and failures == 0:      # Step 31: out to the title (the game's own call: the door of the pause page has tests/e2e/slots.mjs) and on with the same save by the title's buttons
		var had := [r.cents, r.harvested, r.ledger.duplicate(true), r.found.duplicate(), r.tools.duplicate(), r.owned.duplicate()]
		main.to_title()
		await h.ticks(20)
		var on: bool = await h.play()
		r = main.rules
		var has := [r.cents, r.harvested, r.ledger, r.found, r.tools, r.owned]
		h.note("on with the save", {"through_the_title": on, "the_same": has == had})
		if not on or has != had:
			print("FAIL the farm that was gone on with is not the farm that was left")
			failures += 1
	var all := {"kind": "scripted hands, a normal start, nothing given", "minutes": minutes, "buys": buys, "hands": "slow" if slow else "quick", "only": ONLY, "first": FIRST, "picks": PICKS, "tools_cost": "as tagged (PROFILE of a paid release)" if not r.free_tools() else "nothing (the demo)", "marks": marks, "most_corn_lying": left_lying, "s_walking_over_lying_corn": picked_ticks / 60, "hauls": hauls, "machine_visits": trips, "sale_visits": visits, "bag_full_s": full_ticks / 60, "bag_holds": r.carry(), "longest_wait_s": longest_wait / 60, "popcorn_made": r.made, "popcorn_sold": r.sold, "firsts_s": firsts, "bought": bought, "by_minute": minutes_log, "cleared": cleared,
		"share": spent, "walked_m": snappedf(r.walked, 1.0), "presses": pressed, "button_down_share": snappedf(float(held_down) / r.tick, 0.01), "longest_without_a_purchase_s": longest_gap / 60, "corn": r.harvested, "earned_dollars": earned() / 100,
		"world": "regions (published since 0.1.11; the hands press before a gate and walk through it)" if r.keyed() else "rings (the world until 0.1.10)", "keys": key_log, "ledger": r.ledger,
		"left": {"bag": r.corn, "hopper": r.hopper, "in_the_pots": r.popping * r.value("machine.corn"), "tray": r.tray, "popcorn": r.popcorn, "cents": r.cents}}
	if r.robot:                                      # what changed when it came: each a minute, before and after
		var before: float = robot_since["at_s"] / 60.0
		var after: float = maxf(0.01, r.tick / 3600.0 - before)
		all["robot"] = {"mode": ROBOT, "bought_at_s": robot_since["at_s"], "did": robot_did(), "corn_a_minute": [snappedf(robot_since["corn"] / before, 0.1), snappedf((r.harvested - robot_since["corn"]) / after, 0.1)],
			"of_which_the_robot": snappedf(r.bot.cut / after, 0.1), "dollars_a_minute": [snappedf(robot_since["earned"] / 100.0 / before, 0.1), snappedf((earned() - robot_since["earned"]) / 100.0 / after, 0.1)],
			"presses_a_minute": [snappedf(robot_since["presses"] / before, 0.1), snappedf((pressed - robot_since["presses"]) / after, 0.1)],
			"button_down_share": [snappedf(robot_since["held_down"] / (robot_since["at_s"] * 60.0), 0.01), snappedf((held_down - robot_since["held_down"]) / maxf(1.0, r.tick - robot_since["at_s"] * 60.0), 0.01)],
			"walks_to_the_machine_a_minute": [snappedf(robot_since["trips"] / before, 0.1), snappedf((trips - robot_since["trips"]) / after, 0.1)]}
	if r.porter:
		var before: float = porter_since["at_s"] / 60.0 - (robot_since["at_s"] / 60.0)      # from the first robot to the second, and from the second on
		var after: float = maxf(0.01, r.tick / 3600.0 - porter_since["at_s"] / 60.0)
		var two := func(k: String, now: float, unit := 1.0) -> Array: return [snappedf((porter_since[k] - robot_since[k]) / unit / maxf(0.01, before), 0.1), snappedf((now - porter_since[k]) / unit / after, 0.1)]
		all["porter"] = {"bought_at_s": porter_since["at_s"], "did": {"sold": r.porter_bot.carried, "dollars": r.porter_bot.earned / 100, "trips": r.porter_bot.trips, "driven_m": snappedf(r.porter_bot.driven, 1.0)},
			"a_minute_from_the_first_robot_to_it_and_after": {"dollars": two.call("earned", earned(), 100.0), "corn": two.call("corn", r.harvested), "walks_to_the_stall": two.call("visits", visits), "of_these_only_for_popcorn": two.call("hauls", hauls),
				"walks_to_the_machine": two.call("trips", trips), "presses": two.call("presses", pressed), "walked_m": two.call("walked", r.walked)}}
	for k: String in spent:
		spent[k] = snappedf(float(spent[k]) / r.tick, 0.01)
	var tag: String = OS.get_environment("TAG")
	h.write(OS.get_environment("PLAY_OUT") + "/session_%s.json" % (tag if tag != "" else "%s_%s" % [buys, str(minutes).replace(".", "_")]), all)
	h.note("the end", {"share": spent, "corn": r.harvested, "earned_dollars": earned() / 100, "presses": pressed, "longest_gap_s": longest_gap / 60})
	var whole: bool = r.harvested > 0 and earned() > 0      # (that every corn is somewhere is test_flow's and test_carry's; this says the hands got as far as selling)
	print("%s the sitting came to its end after %d minutes of the game: %d corn cut, $%d earned, %d presses" % ["ok" if whole and failures == 0 else "FAIL", r.tick / 3600, r.harvested, earned() / 100, pressed])
	failures += 0 if whole else 1
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
