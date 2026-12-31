extends "res://tests/kit.gd"
## Step 50 (#283): what is said of the harvest robot for the eye and the ear (src/view/worker.gd), and what is heard of it (src/view/sound.gd with
## data/voices.json): that each thing it does is said once and in its tick, that a loop is heard only while it does so, near by and not from afar, not
## while the game stands or is turned off, and that nobody who listens changes what it does. FIXTURES: the farm, the robot and where the player stands.
## Nothing is played here (no speakers): what is asked of the engine is counted. What is really heard is tests/play/robot_sounds.gd and tests/e2e/robot.mjs.
const Robot := preload("res://src/robot.gd")
const Worker := preload("res://src/view/worker.gd")
const Sound := preload("res://src/view/sound.gd")
const EVENTS: Array[String] = ["cuts", "loads", "tips", "wakes", "rests", "full", "waits", "home"]
const CARRIER: Array[String] = ["takes", "sells", "wakes", "rests", "blocked", "home"]      # and those of the one that brings the popcorn to the stall (#284)
var table: Dictionary = {}
var ends := true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	table = JSON.parse_string(FileAccess.get_file_as_string("res://data/voices.json"))
	the_table()
	each_once()
	its_states()
	near_and_far()
	loops_live()
	gives_way()
	stands_still()
	read_again()
	nobody_minds()
	done("workers", ["the_table", "each_once", "its_states", "near_and_far", "loops_live", "gives_way", "stands_still", "read_again", "nobody_minds"])

func farm(known := ["f01"]) -> RefCounted:
	var r: RefCounted = let_out(fresh(1, regions_world))
	var k: int = r.field.starter()
	for c: int in r.field.cells_of(k):
		r.field.hp[c] = 0
	r.field.cut[k] = r.field.cells_of(k).size()
	r.found = ["f00"] + known
	r.ledger = {"done": ["f00"], "opened": [], "crossed": []}
	r._fence_up()
	r.robot = true
	r.bot = Robot.new()
	r.bot.begin(r)
	r.pos = Vector3(0.4, 0.0, 2.0)
	return r

## Someone who watches it and someone who hears it.
func ears(r: RefCounted) -> Array:
	var w: RefCounted = Worker.new()
	w.resync(r)
	var s: Node = Sound.new()
	root.add_child(s)
	s.build()
	s.forget(r)
	s.workers = [w]
	return [w, s]

## The player is so far from it, wherever it goes.
func beside_it(r: RefCounted, gap: float) -> void:
	var at: Vector2 = r.bot.at + Vector2(gap, 0.0)
	r.pos = Vector3(at.x, r.ground(r.bot.at) + 0.45 - (r.eye().y - r.pos.y), at.y)

func tick(r: RefCounted, w: RefCounted, s: Node, gap := -1.0) -> void:
	r.step(want())
	if gap >= 0.0:
		beside_it(r, gap)
	w.take(r)
	s.show_tick(r)
	if ends:
		for v: Node in s._voices:                              # no time goes by in here, so no sound would ever come to its end and leave its voice to another
			v.stop()

func heard(s: Node, files: Array) -> int:
	return files.reduce(func(n: int, id: String) -> int: return n + int(s.played.get(id, 0)), 0)

func the_table() -> void:
	var bad: Array = []
	for kind: String in table:
		if not table[kind] is Dictionary:
			continue
		for id: String in table[kind]["loops"]:
			var row: Dictionary = table[kind]["loops"][id]
			var wav: AudioStreamWAV = load("res://assets/sounds/%s.wav" % row["file"])
			if wav == null or wav.loop_mode != AudioStreamWAV.LOOP_FORWARD or wav.loop_end < 1000 or Worker.new().get(id) == null:
				bad.append(row["file"])
		for id: String in table[kind]["events"]:
			for file: String in table[kind]["events"][id]["files"]:
				var wav: AudioStreamWAV = load("res://assets/sounds/%s.wav" % file)
				if wav == null or wav.loop_mode != AudioStreamWAV.LOOP_DISABLED or not id in (CARRIER if kind == "porter" else EVENTS):
					bad.append(file)
	ok(bad.is_empty(), "each loop goes round, each other sound does not, and all belong to a word that is said %s" % [bad])
	ok(EVENTS.all(func(id: String) -> bool: return table["harvester"]["events"].has(id)) and CARRIER.all(func(id: String) -> bool: return table["porter"]["events"].has(id)), "and each robot has a sound for each of its words")
	part("the_table")

func each_once() -> void:
	var r := farm()
	var e := ears(r)
	var w: RefCounted = e[0]
	var s: Node = e[1]
	var said: Dictionary = {}
	var cut_at: Array = []
	var late: Array = []
	var up: Array = []
	var from: int = r.news_count
	var rolled := 0.0
	for i in 9000:
		var was: float = w.rolled
		tick(r, w, s, 2.0)
		rolled += fposmod(w.rolled - was, 1000.0)
		for what: String in w.said:
			said[what] = int(said.get(what, 0)) + 1
			if what == "cuts":
				cut_at.append(r.tick)
			if what == "pours":
				up.append(w.tips)
			if what == "loads":
				late.append(r.tick - int(cut_at[int(said["loads"]) - 1]))
	var b: RefCounted = r.bot
	ok(b.cut > 60 and int(said["cuts"]) == b.cut, "in two and a half minutes it cut %d, and each was said once" % b.cut)
	ok(b.trips >= 2 and int(said["pours"]) == b.trips and int(said["tips"]) == b.trips and int(said["full"]) >= b.trips, "it tipped its crate and poured %d times, each said once, and its crate was full %d times" % [b.trips, said.get("full", 0)])
	ok(up.all(func(t: float) -> bool: return t == 1.0) and w.tips == 0.0, "and each time its crate was up in the tick in which its corn is the machine's, and is down again: %s" % [up])
	ok(late.all(func(n: int) -> bool: return n == Worker.TOPPLES) and b.cut - int(said["loads"]) <= 2, "each corn is said to come down in its crate %d ticks after its plant was cut" % Worker.TOPPLES)
	ok(absf(rolled - b.driven) < 0.05, "its wheels went as far as it did: %.1f m of %.1f" % [rolled, b.driven])
	var ev: Dictionary = table["harvester"]["events"]
	ok(heard(s, ev["cuts"]["files"]) == b.cut and heard(s, ev["loads"]["files"]) == int(said["loads"]) and heard(s, ev["tips"]["files"]) == b.trips, "beside it, all of these are heard, each once: %s" % [s.played])
	ok(s.begun <= 2 + 4 * b.trips, "and its two loops were begun %d times in all that, not at every plant" % s.begun)
	s.free()
	part("each_once")

func its_states() -> void:
	var r := farm()
	var w: RefCounted = Worker.new()
	w.resync(r)
	var said: Array = []
	var go := func(n: int) -> void:
		for i in n:
			r.step(want())
			w.take(r)
			said.append_array(w.said.filter(func(x: String) -> bool: return not x in ["cuts", "loads", "tips"]))
	go.call(200)
	ok(said[0] == "wakes" and w.goes > 0.3 and w.doing in ["goes", "cuts"], "it wakes, once, and drives: %s" % [said])
	said.clear()
	r.bot.rests = true
	go.call(5)
	var runs_out: float = w.goes
	go.call(60)
	ok(said == ["rests"] and w.goes == 0.0 and w.works == 0.0, "told to rest it says so once, and is still (%.2f after five ticks)" % runs_out)
	said.clear()
	r.bot.rests = false
	go.call(30)
	ok(said == ["wakes"], "and wakes when it is let go on")
	said.clear()
	r.hopper = 100000
	var most := 0
	while not r.bot.waits and most < 6000:
		go.call(1)
		most += 1
	go.call(300)
	ok(said == ["full", "waits"] and w.goes == 0.0, "before a machine with too much in it, it says that it is full and that it waits, each once: %s" % [said])
	said.clear()
	r.hopper = 0
	var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f01")
	for c: int in r.field.cells_of(k):
		if r.field.hp[c] > 0:
			r.field.hp[c] = 0
			r.field.cut[k] += 1
	most = 0
	while r.bot.state != "shed" and most < 6000:
		go.call(1)
		most += 1
	go.call(120)
	ok(said == ["pours", "home"] and w.goes == 0.0 and w.works == 0.0, "with nothing left to cut it pours, comes home, and there it is quiet: %s" % [said])
	part("its_states")

func near_and_far() -> void:
	var loud: Array = []
	var ev: Dictionary = table["harvester"]["events"]
	var gaps := [2.0, 6.0, 12.0, 40.0]
	for gap: float in gaps:
		var r := farm()
		var e := ears(r)
		var s: Node = e[1]
		var top := 0.0
		for i in 2400:
			tick(r, e[0], s, gap)
			for id: String in s._loops:
				top = maxf(top, float(s._loops[id]["loud"]))
		loud.append([snappedf(top, 0.001), heard(s, ev["cuts"]["files"]), s.begun])
		s.free()
	ok(loud[0][0] > loud[1][0] and loud[1][0] > loud[2][0] and loud[2][0] > 0.0 and loud[0][0] <= 0.2, "its loops are softer with every metre: %s at %s m" % [loud.map(func(l: Array) -> float: return l[0]), gaps])
	ok(loud[3] == [0.0, 0, 0] and loud[0][1] > 10, "and forty metres away nothing of it is heard, nor played: %s" % [loud[3]])
	part("near_and_far")

func loops_live() -> void:
	var r := farm([])
	var e := ears(r)
	var w: RefCounted = e[0]
	var s: Node = e[1]
	for i in 400:
		tick(r, w, s, 1.5)
	ok(r.bot.state == "shed" and s.begun == 0 and s.peak() < 0.3, "in its shed with nothing to do it makes no sound")
	r.found = ["f00", "f01"]
	var jump := 0.0
	var both := 0
	var works_on_the_road := 0.0
	var was: Dictionary = {}
	for i in 3000:
		tick(r, w, s, 1.5)
		for id: String in s._loops:
			var now: float = s._loops[id]["loud"]
			jump = maxf(jump, absf(now - float(was.get(id, 0.0))))
			was[id] = now
		both += 1 if float(was["harvester.works"]) > 0.05 else 0
		if r.bot.state == "road" and r.bot.along < 2.0:
			works_on_the_road = maxf(works_on_the_road, float(was["harvester.works"]))
	ok(both > 300 and works_on_the_road == 0.0, "its reel is heard in the field (%d ticks) and not on the road" % both)
	ok(jump <= float(table["rises_per_tick"]) + 0.0001, "no loop begins, ends or changes at one stroke: at most %.3f in a tick" % jump)
	var high: Dictionary = table["harvester"]["loops"]["goes"]
	var p: AudioStreamPlayer3D = s._loops["harvester.goes"]["player"]
	ok(p.pitch_scale >= float(high["high"][0]) - 0.001 and p.pitch_scale <= float(high["high"][1]) + 0.001 and p.position.distance_to(w.at) < 0.001, "it is as high as it is fast, within what is written (%.2f), and is heard where the robot is" % p.pitch_scale)
	s.free()
	part("loops_live")

func gives_way() -> void:
	var r := farm()
	var e := ears(r)
	var s: Node = e[1]
	var worst := 0.0
	ends = false                                               # and here all that ever began still sounds: the most there can be
	for i in 2400:
		tick(r, e[0], s, 1.0)
		if i % 3 == 0:                                         # the player cuts beside it, with all that is loud
			for id: String in ["cut_1", "blow_1", "boom", "collect"]:
				s.play(id, 0.6)
		worst = maxf(worst, s.peak())
	ok(worst > 0.6 and worst <= s.most + float(table["rises_per_tick"]) * 2.0 * s.PEAK + 0.0001, "beside a player who is as loud as can be, all of it together stays below %.2f (%.3f)" % [s.most, worst])
	ends = true
	s.free()
	part("gives_way")

func stands_still() -> void:
	var r := farm()
	var e := ears(r)
	var s: Node = e[1]
	var l: Dictionary = {}
	for i in 1200:
		tick(r, e[0], s, 1.5)
		l = s._loops["harvester.goes"]
		if i > 100 and float(l["loud"]) > 0.1:
			break
	ok(l["on"] and float(l["loud"]) > 0.1, "it drives by")
	s.hush()                                                   # (that nothing is heard then can only be seen where something plays: tests/play/robot_sounds.gd)
	var begun: int = s.begun
	tick(r, e[0], s, 1.5)
	ok(l["on"] and s.begun == begun and float(l["loud"]) > 0.08, "the game goes on: they go on where they were, and are not begun anew")
	s.gain = 0.0
	var was: Dictionary = s.played.duplicate()
	for i in 300:
		tick(r, e[0], s, 1.5)
	ok(s._loops.values().all(func(x: Dictionary) -> bool: return not x["on"]) and s.begun == begun and s.played == was, "turned off, no loop plays and nothing is begun")
	s.gain = 1.0
	for i in 900:
		tick(r, e[0], s, 1.5)
	ok(s.begun > begun and s.played != was, "turned on again, it is heard again")
	s.free()
	part("stands_still")

func read_again() -> void:
	var r := farm()
	var e := ears(r)
	var w: RefCounted = e[0]
	var s: Node = e[1]
	for i in 1500:
		tick(r, w, s, 1.5)
	var save: Dictionary = r.to_save()
	var again: RefCounted = farm()
	again.from_save(save)
	w.resync(again)
	s.forget(again)
	ok(w.said.is_empty() and w.ago("cuts") > 1000 and w.tips == 0.0 and s._loops.values().all(func(x: Dictionary) -> bool: return not x["on"]), "a farm that is read says nothing of what was, and no loop of before goes on")
	s.played.clear()
	tick(again, w, s, 1.5)
	ok(not w.said.has("wakes") and heard(s, ["says_wakes"]) == 0 and w.here and w.doing == again.bot.doing(again), "nor does the robot wake because of it: it goes on with what it did (%s)" % w.doing)
	again.bot = null
	again.robot = false
	for i in 200:
		tick(again, w, s)
	ok(not w.here and w.doing == "asleep" and s._loops.values().all(func(x: Dictionary) -> bool: return not x["on"]), "a farm without a robot is quiet")
	s.free()
	part("read_again")

func nobody_minds() -> void:
	var alone := farm()
	var watched := farm()
	var e := ears(watched)
	for i in 3000:
		alone.step(want())
		watched.step(want())
		e[0].take(watched)
		e[1].show_tick(watched)
	ok(var_to_str(alone.to_save()) == var_to_str(watched.to_save()) and alone.bot.cut > 20, "watched and listened to, it does in every tick what it does alone (%d cut)" % alone.bot.cut)
	e[1].free()
	part("nobody_minds")
