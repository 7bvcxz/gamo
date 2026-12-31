extends "res://tests/kit.gd"
## Step 44 (#277): the whole farm, from the first plant to the last of the 62,100, in an order nobody thought of. A player that decides by dice cuts, sells,
## buys, turns keys, sends the robot, stops in the middle, is saved and read again. In every tick the accounts must be right: no corn, popcorn or cent
## comes from nowhere or is lost, no bag holds more than it can, nothing falls behind a locked gate, no field gives twice. And it must come to an end:
## with every field cut, every key made and every gate crossed. One farm, and the four older ones of tests/saves; FARMS=n so many new ones, SEED=n that one alone.
## FIXTURE: the player is put down where it wants to be, always on ground it could have walked to by then (one region, or through a gate that is open). What
## the walking itself does is tests/test_walk.gd, test_terrain.gd and tests/play/session.gd. Everything else goes through step() as the hands and keys do.
const FILE := "user://whole.json"
var r: RefCounted = null
var dice := RandomNumberGenerator.new()
var paid := 0                              # cents of every sale, as they were told
var spent := 0
var wrong: Dictionary = {}                 # what was not right -> the first tick of it
var fell: Dictionary = {}                  # field -> how often it was told that it is wholly cut
var turned: Dictionary = {}
var heard := 0
var saves := 0
var most_flying := 0
var most_bag := 0                         # what an older save had in a bag that knew no bound: it may be there, and may only grow less
var before: Array = [0, 0]                # what the sums of an older save did not say, of corn and of popcorn: it stays what it was
var loaded := 0                            # corn that went into the gun
var lines: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func wrongs(what: String, is_wrong: bool) -> void:
	if is_wrong and not wrong.has(what):
		wrong[what] = "tick %d, %s" % [r.tick, r.held]

## The corn that was cut and is nowhere.
func corn_over() -> int:
	var batch: int = r.value("machine.corn")
	return r.harvested - r.corn - r.field.lying - r.falling.size() - loaded - (r.bot.cargo if r.bot != null else 0) - r.hopper - r.popping * batch - r.made / r.value("machine.popcorn") * batch

## The accounts, in every tick.
func check() -> void:
	var carried: int = r.bot.cargo if r.bot != null else 0
	wrongs("corn: what was cut lies on the ground, is in a bag, a crate, the machine, or popcorn, or went into the gun", corn_over() != before[0])
	wrongs("popcorn: what was made is in the tray, in the bag, or sold", r.made - r.tray - r.popcorn - r.sold != before[1])
	wrongs("a bag holds no more than it can", r.corn > maxi(r.carry(), most_bag) or r.room() < 0)
	most_bag = mini(most_bag, r.corn)
	wrongs("nor does the robot's crate", carried > r.value("robot.carry"))
	wrongs("nothing is below nothing", mini(mini(r.corn, r.cents), mini(r.hopper, r.popcorn)) < 0)
	wrongs("money: what was paid is there or was spent", r.cents != paid - spent)
	most_flying = maxi(most_flying, r.flying.size())

## Now and then: the corn counted anew, field by field.
func count() -> void:
	var cut := 0
	for k in r.field.clusters.size():
		var c: Dictionary = r.field.clusters[k]
		cut += r.field.cut[k]
		var region: int = r.plan.region_at(r.field.cells_of(k)[0])
		wrongs("nothing falls behind a locked gate", r.field.cut[k] > 0 and not r.unlocked(region))
		wrongs("while the enclosure stands nothing outside it falls", r.penned() and k != r.pen_field() and r.field.cut[k] > 0)
		wrongs("a field that is wholly cut is in the ledger once", (r.ledger["done"] as Array).count(c["id"]) != (1 if r.cleared(k) else 0))
	wrongs("every plant that fell was counted once", cut != r.harvested)
	wrongs("keys are not spent before they are made", r.keys_spent() > r.keys_made())
	var gives := {}
	for k in r.field.clusters.size():
		if r.cleared(k):
			var b: Dictionary = r.buff(k)
			gives[b["stat"]] = int(gives.get(b["stat"], 0)) + int(b["bp"])
	for stat: String in gives:
		wrongs("what the fields gave for good is the sum of them", int(r.lasting.get(stat, 0)) != gives[stat])

func step(want_now: Dictionary) -> void:
	r.step(want_now)
	for i in range(maxi(0, r.news.size() - (r.news_count - heard)), r.news.size()):
		var n: Dictionary = r.news[i]
		match String(n["kind"]):
			"sold":
				paid += int(n["cents"])
			"bought", "got":
				spent += int(n.get("cents", 0))
			"armed":
				loaded += 1                   # the gun takes one corn out of the bag and shoots it, and never touches the popcorn that was made
			"cleared":
				fell[n["field"]] = int(fell.get(n["field"], 0)) + 1
			"gate":
				turned[n["gate"]] = int(turned.get(n["gate"], 0)) + 1
	heard = r.news_count
	check()

func ticks(n: int, w := {}) -> void:
	for i in n:
		step(want(w))

## Put down there, looking that way.
func at(p: Vector2, look: Vector2, pitch := 0.0) -> void:
	r.pos = Vector3(p.x, r.ground(p), p.y)
	r.going = Vector2.ZERO
	r.rising = 0.0
	r.yaw = atan2(p.x - look.x, p.y - look.y)
	r.pitch = pitch
	r._near_at = Vector2.INF
	if r._deepest(r.place()) != Vector2.ZERO:
		r._out_of_it()
		r.yaw = atan2(r.pos.x - look.x, r.pos.z - look.y)

func to_building(id: String) -> void:
	var b: Dictionary = r.data[id]
	var p := Vector2(float(b["x"]), float(b["z"]) + float(b["half_z"]) + 0.6)
	at(p, Vector2(float(b["x"]), float(b["z"])))

## A field with corn that can be struck; any of them, but mostly one that was begun.
func some_field() -> int:
	var all := range(r.field.clusters.size()).filter(func(k: int) -> bool: return not r.cleared(k) and r.unlocked(r.plan.region_at(r.field.cells_of(k)[0])) and (not r.penned() or k == r.pen_field()))
	var begun := all.filter(func(k: int) -> bool: return r.field.cut[k] > 0)
	if not begun.is_empty() and dice.randf() < 0.75:
		return begun[dice.randi() % begun.size()]
	return all[dice.randi() % all.size()] if not all.is_empty() else -1

func cut() -> void:
	var k := some_field()
	if k < 0:
		return
	var from := Vector2.from_angle(dice.randf() * TAU)      # from one side, from the outermost plant inwards: in the middle of a whole field there is no place to stand
	var ids: Array = []
	for id: int in r.field.cells_of(k):
		if r.field.hp[id] > 0:
			ids.append([-from.dot(r.field.centre(id)), id])
	ids.sort()
	var has: Array = ["rocket", "vacuum", "rake", "gun", "hand"].filter(func(t: String) -> bool: return r.owns(t))
	var tool: String = has[0] if dice.randf() < 0.8 else has[dice.randi() % has.size()]
	step(want({"tool": tool}))
	var until: int = r.tick + dice.randi_range(60, 900)
	for pair: Array in ids:
		var id: int = pair[1]
		if r.tick >= until or (r.room() == 0 and not r.to_ground(tool)):
			return
		if r.field.hp[id] <= 0:
			continue
		var c: Vector2 = r.field.centre(id)
		if tool == "rocket" and ids.size() > 60:
			at(c + from * dice.randf_range(3.0, 9.0), c, dice.randf_range(-0.2, 0.7))
			for i in 82:
				step(want({"harvest": i % 40 < 30}))
		else:
			at(c + from * 0.9, c, -0.1)
			if r.place().distance_to(c) > 2.0:
				continue                           # no place to stand there from this side
			var tired: int = r.tick + 200
			while r.field.hp[id] > 0 and (r.room() > 0 or r.to_ground(tool)) and r.tick < tired:
				step(want({"harvest": true}))
			step(want())
		if r.keys_held() > 0 or r.pen_key():
			return

## What lies about (#279): from one of them to a next one, until the bag is full or `most` were stood at.
func gather(most: int) -> void:
	var lie: Array = []
	for k in r.field.clusters.size():
		if r.field.lies_in[k] > 0:
			for id: int in r.field.cells_of(k):
				if r.field.lies[id] != 0:
					lie.append(id)
	var first: int = dice.randi() % maxi(1, lie.size())
	for i in mini(most, lie.size()):
		var id: int = lie[(first + i) % lie.size()]
		if r.room() == 0:
			return
		if r.field.lies[id] != 0:
			var c: Vector2 = r.field.centre(id)
			at(c, c + Vector2.UP)
			step(want())
			while r.room() > 0 and r.field.lies[id] != 0 and r.place().distance_to(c) <= r.pickup():
				step(want())

func sell() -> void:
	to_building("machine")
	ticks(dice.randi_range(2, 400))
	if dice.randf() < 0.85:
		to_building("machine")
		ticks(2)
		to_building("stall")
		ticks(3)

func buy() -> void:
	var all: Array = r.data["upgrades"].filter(func(u: Dictionary) -> bool: return r.can_buy(u["id"]))
	if not all.is_empty():
		var u: Dictionary = all[dice.randi() % all.size()]
		step(want({"buy": u["id"]}))
	if r.penned():
		return
	for t: Dictionary in r.data["tools"]:
		if not r.owns(t["id"]) and (r.free_tools() or r.cents >= int(t["cents"])) and dice.randf() < 0.5:
			var s: Vector2 = r.stand(t)
			at(s + Vector2(0, -1.4), s)
			step(want())
			step(want({"harvest": true}))
			step(want())
	if not r.robot and r.cents >= int(r.data["robot"]["cents"]) and dice.randf() < 0.5:
		at(r.shed_at() + Vector2(0, -1.8), r.shed_at())
		step(want())
		step(want({"harvest": true}))
		step(want())

## The keys: the enclosure's, and each region's gate, which is walked through.
func gates() -> void:
	if r.pen_key():
		var g: Vector2 = r.pen["gate"]["at"]
		at(g + Vector2(0, 1.2), g)
		step(want())
		step(want({"harvest": true}))
		step(want())
		ticks(dice.randi_range(0, 60))
		for i in 1200:
			if not r.shut_in():
				break
			step(want())
	if r.keys_held() > 0 and r.next_gate() >= 0 and not r.shut_in():
		var n: int = r.next_gate()
		var where: Dictionary = r.plan.gate_place(r.plan.gates[n])
		var mid: Vector2 = where["at"]
		var through: Vector2 = where["through"]
		at(mid - through * 1.6, mid)
		step(want())
		step(want({"harvest": true}))
		step(want())
		for i in 240:
			if r.gate_state(n) == r.CROSSED:
				break
			step(want({"move": Vector2(0, 1)}))

func robot() -> void:
	if r.bot == null:
		return
	var k := some_field()
	if k >= 0 and dice.randf() < 0.6:
		var ids: PackedInt32Array = r.field.cells_of(k)
		var c: Vector2 = r.field.centre(ids[dice.randi() % ids.size()])
		at(c, c + Vector2.UP)
		ticks(2)
		step(want({"call": true}))
	elif dice.randf() < 0.3:
		step(want({"rest": true}))
	ticks(dice.randi_range(10, 600))

## At a fence that is still shut: whatever one has in the hand is tried on the corn behind it.
func trespass() -> void:
	var shut := range(r.field.clusters.size()).filter(func(k: int) -> bool: return not r.unlocked(r.plan.region_at(r.field.cells_of(k)[0])) or r.shut_in() and k != r.pen_field())
	if shut.is_empty():
		return
	var ids: PackedInt32Array = r.field.cells_of(shut[dice.randi() % shut.size()])
	var near := ids[0]
	var from: Vector2 = r.place()
	for id in ids:
		if r.field.centre(id).distance_squared_to(from) < r.field.centre(near).distance_squared_to(from):
			near = id
	var to: Vector2 = r.field.centre(near)
	var last := from
	for i in 400:                                 # as far as one gets on the way there
		var p := from.move_toward(to, i * 0.4)
		if not r.unlocked(r.plan.region_at(r.field.at(p))) or (r.shut_in() and not r.in_pen(p)):
			break
		last = from.move_toward(to, maxf(0.0, i * 0.4 - 1.2))      # not in the fence itself: out of it by its nearest side would be behind it
	for t: String in ["hand", "rake", "vacuum", "gun", "rocket", "rocket", "rocket"]:
		if r.owns(t):                             # a rocket from a few steps back and high enough to go over the fence
			at(last.move_toward(from, dice.randf_range(2.0, 9.0)) if t == "rocket" else last, to, dice.randf_range(0.3, 0.9) if t == "rocket" else -0.05)
			step(want({"tool": t}))
			ticks(130, {"harvest": true})
			step(want())
	ticks(100)

## It is written, read by a game that knows nothing yet, and gone on with there.
func saved() -> void:
	Save.write(r.to_save(), FILE)
	var had := JSON.stringify(Save.plain(r.to_save()), "", true, true)
	var again := Rules.new()
	var data := rows()
	regions_world(data)
	data["policy"]["tools"] = r.data["policy"]["tools"]
	again.begin(data, 99)
	again.from_save(Save.read(FILE))
	var now := JSON.stringify(Save.plain(again.to_save()), "", true, true)
	if had != now:
		var a: Dictionary = JSON.parse_string(had)
		var b: Dictionary = JSON.parse_string(now)
		for key: String in a:
			if JSON.stringify(a[key]) != JSON.stringify(b.get(key)):
				wrongs("a save is the farm it was made of: %s, %s, and read again %s" % [key, _apart(a[key], b.get(key)), _apart(b.get(key), a[key])], true)
	r = again
	heard = r.news_count
	saves += 1

## From nothing, or from a save (`from`): one that the rules and the save.gd of an older build wrote (tests/saves/README.md). It is played on to the end too.
func farm(luck_seed: int, from := "") -> void:
	dice.seed = luck_seed * 7919
	paid = 0
	spent = 0
	loaded = 0
	wrong = {}
	fell = {}
	turned = {}
	saves = 0
	most_flying = 0
	most_bag = 0
	var data := rows()
	regions_world(data)
	var policy: String = ["demo", "paid"][luck_seed % 2]
	if policy == "paid":
		data["policy"]["tools"] = "paid"
	r = Rules.new()
	r.begin(data, luck_seed)
	before = [0, 0]
	if from != "":
		Save.clear(FILE)
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(FileAccess.get_file_as_string(from))
		f.close()
		var was: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from))["rules"]
		r.from_save(Save.read(FILE))
		var gates_were: Array = was["ledger"]["opened"]
		ok([r.harvested, r.corn, r.cents, r.popcorn, r.hopper, r.made, r.sold] == ["harvested", "corn", "cents", "popcorn", "hopper", "made", "sold"].map(func(k: String) -> int: return int(was[k])), "%s: what was cut (%d), the bag (%d), the money ($%d) are what they were" % [from.get_file(), r.harvested, r.corn, r.cents / 100])
		ok(r.ledger["opened"] == gates_were and r.tools.keys().all(func(t: String) -> bool: return was["tools"].has(t)) and r.tools.size() == was["tools"].size() and (was["owned"] as Dictionary).keys().all(func(u: String) -> bool: return r.level(u) == int(was["owned"][u])), "the gates %s, the tools and all upgrades too" % [gates_were])
		ok(not r.penned() and not r.shut_in() and r._deepest(r.place()).length() < 0.001, "nobody is shut into the enclosure, and one stands where one can")
		paid = r.cents
		before = [corn_over(), r.made - r.tray - r.popcorn - r.sold]
		most_bag = r.corn
		for id: String in r.ledger["done"]:
			fell[id] = 1
		for g: String in gates_were:
			turned[g] = 1
	heard = r.news_count
	var all: int = r.field.clusters.reduce(func(a: int, c: Dictionary) -> int: return a + int(c["size"]), 0)
	var began := Time.get_ticks_msec()
	var rounds := 0
	while r.harvested < all and rounds < 60000 and Time.get_ticks_msec() - began < 400000:
		rounds += 1
		gates()
		var d := dice.randf()
		if r.room() == 0 or d < 0.12:
			sell()
		elif d < 0.30 and r.field.lying > 0:
			gather(dice.randi_range(20, 900))
		elif d < 0.80:
			cut()
		elif d < 0.90:
			buy()
		elif d < 0.93:
			robot()
		elif d < 0.95:
			trespass()
		elif d < 0.97:
			saved()
		else:
			ticks(dice.randi_range(1, 200), {"jump": dice.randf() < 0.5, "move": Vector2.from_angle(dice.randf() * TAU), "sprint": dice.randf() < 0.5})
		if rounds % 20 == 0:
			count()
	if r.bot != null and r.bot.rests:            # what is still on the way is brought in and sold: a robot at rest keeps what is in its crate
		step(want({"rest": true}))
	ticks(200)
	for i in 4000:
		if r.field.lying == 0:
			break
		gather(100000)
		sell()
	ok(r.field.lying == 0 and r.falling.is_empty(), "farm %d%s: all that lay on the ground was picked up" % [luck_seed, from.get_file()])
	for i in 40:
		sell()
		ticks(600)
	to_building("machine")
	ticks(3)
	to_building("stall")
	ticks(3)
	count()
	var name := ("farm %d (%s)" % [luck_seed, policy]) if from == "" else from.get_file()
	ok(r.harvested == all and all == 62100, "%s: all of the %d plants were cut (%d), in %d ticks and %d turns" % [name, all, r.harvested, r.tick, rounds])
	ok(wrong.is_empty(), "%s: in every tick the accounts were right %s" % [name, wrong])
	ok(fell.size() == r.field.clusters.size() and fell.values().all(func(n: int) -> bool: return n == 1), "%s: each of the %d fields was finished once %s" % [name, r.field.clusters.size(), fell.values()])
	ok(r.keys_made() == 3 and r.keys_spent() == 3 and turned.values() == [1, 1, 1] and range(3).all(func(g: int) -> bool: return r.gate_state(g) == r.CROSSED), "%s: three keys, three gates, each turned once and walked through %s %s" % [name, turned, r.ledger["crossed"]])
	var on_the_way: int = r.corn + r.hopper + r.popping * r.value("machine.corn") + (r.bot.cargo if r.bot != null else 0)
	ok((r.sold * 10 == all - loaded - on_the_way or from != "") and on_the_way < 10, "%s: and sold: %d popcorn, %d corn went into the gun, %d are left over (bag %d, machine %d, pot %d, robot %d)" % [name, r.sold, loaded, on_the_way, r.corn, r.hopper, r.popping * r.value("machine.corn"), r.bot.cargo if r.bot != null else 0])
	print("WHOLE %s" % JSON.stringify({"farm": luck_seed, "policy": policy, "ticks": r.tick, "saves": saves, "dollars": paid / 100, "spent": spent / 100, "upgrades": r.owned.values().reduce(func(a: int, b: int) -> int: return a + b, 0), "tools": r.tools.keys(), "robot": r.robot,
		"robot_cut": r.bot.cut if r.bot != null else 0, "rockets_at_once": most_flying, "loaded": loaded, "seconds": (Time.get_ticks_msec() - began) / 1000}))

func run() -> void:
	var one := OS.get_environment("SEED")
	var many := int(OS.get_environment("FARMS")) if OS.get_environment("FARMS") != "" else 1
	for n: int in ([] if OS.get_environment("OLD") != "" else [int(one)] if one != "" else range(1, many + 1)):
		farm(n)
	var old := OS.get_environment("OLD")
	if one == "" or old != "":
		for f in DirAccess.get_files_at("res://tests/saves"):
			if f.ends_with(".json") and (old in ["", "all"] or f.contains(old)):
				farm(many + 1, "res://tests/saves/" + f)
	Save.clear(FILE)
	part("farms")
	done("whole", ["farms"])

## What of the one is not so in the other: of two dictionaries the entries, else the thing itself.
static func _apart(one: Variant, other: Variant) -> String:
	if not (one is Dictionary and other is Dictionary):
		return JSON.stringify(one).left(200)
	var out := {}
	for k: String in one:
		if JSON.stringify(one[k]) != JSON.stringify(other.get(k)):
			out[k] = one[k]
	return JSON.stringify(out).left(300)
