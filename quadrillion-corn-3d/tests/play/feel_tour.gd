extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 55 (#288): what answers each thing a player does, and after how many ticks. The same script runs on the build before it, for both to be compared:
##   tests/play.sh feel_tour          pictures           SIZE=640x360 tests/play.sh feel_tour --movie          its film and sound, for tests/play/tour_heard.py
## It writes timeline.json: for each act the keys and when they went down, what the rules told, what was heard, how far the eye went from where the rules
## have it, and how wide it saw. FIXTURE: the farm, its tools and the player's place before each act.
const Hands := preload("res://tests/play/hands.gd")
const Told := preload("res://src/view/told.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var v: Node3D = null
var failures := 0
var film := false
var acts: Array = []
var now: Dictionary = {}
var _heard: Dictionary = {}
var _news := 0
var _from := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func stand(at: Vector2, yaw: float, pitch := -0.12) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO
	r.rising = 0.0
	r.yaw = yaw
	r.pitch = pitch

func before(id: String, off: Vector2, pitch := -0.16) -> void:
	var b: Dictionary = r.data[id]
	stand(Vector2(float(b["x"]), float(b["z"])) + off, atan2(off.x, off.y), pitch)

func begins(id: String) -> void:
	await h.ticks(20)
	now = {"act": id, "from_frame": Engine.get_process_frames(), "keys": [], "told": [], "heard": [], "eye_down_mm": 0.0, "fov": [v.camera.fov, v.camera.fov], "hand": []}
	_heard = main.sound.played.duplicate()
	_news = r.news_count
	_from = r.tick

func key(code: Key, down: bool) -> void:
	now["keys"].append([r.tick - _from, OS.get_keycode_string(code), down])
	h.key(code, down)

func press(down: bool) -> void:
	now["keys"].append([r.tick - _from, "left button", down])
	h.button(down)

## So many ticks go by, and what comes of it is written down; `at`: the ages at which a picture is taken.
func goes(n: int, at: Array = []) -> void:
	var till: int = r.tick + n
	var seen := -1
	while r.tick < till:
		await physics_frame
		var age: int = r.tick - _from
		if age == seen:
			continue
		seen = age
		for x: Dictionary in Told.fresh(r, _news):
			now["told"].append([int(x["tick"]) - _from, x["kind"]])
		_news = r.news_count
		for id: String in main.sound.played:
			if main.sound.played[id] != _heard.get(id, 0):
				now["heard"].append([age, id, main.sound.played[id] - _heard.get(id, 0)])
				_heard[id] = main.sound.played[id]
		now["eye_down_mm"] = maxf(now["eye_down_mm"], snappedf((v._is.y - v.camera.position.y) * 1000.0, 0.1) if v._is == v._was else 0.0)
		now["fov"] = [minf(now["fov"][0], v.camera.fov), maxf(now["fov"][1], v.camera.fov)]
		if age in at and not film:
			main.set_physics_process(false)
			await h.shot("%s_%03d" % [now["act"], age])
			main.set_physics_process(true)

func ends() -> void:
	now["to_frame"] = Engine.get_process_frames()
	now["ticks"] = r.tick - _from
	acts.append(now)
	h.let_go()
	var both := func(key_of: String, i: int) -> String: return " ".join(now[key_of].map(func(x: Array) -> String: return "%s@%d" % [x[1 - i], x[i]]).slice(0, 24))
	print("PLAY act %s %d ticks | told %s | heard %s" % [now["act"], now["ticks"], both.call("told", 0), both.call("heard", 0)])

func run() -> void:
	film = OS.has_feature("movie")
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	r = main.rules
	v = main.view
	r.guide = r.asks.size()
	r.harvested = 2000
	r.owned = {"hand": 1, "bag": 6, "sack": 1}
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	r._add_up()
	var road := Vector2(-12, -12)
	stand(road, PI * 1.5)
	await begins("1_run_and_jump")
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await goes(70, [10, 40, 68])
	key(KEY_SPACE, true)
	await goes(4)
	key(KEY_SPACE, false)
	await goes(66, [90, 108, 111, 114, 120, 130])
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await goes(30)
	ends()
	# into standing corn at a run, then blows until plants fall, and what falls is picked up
	var id: int = r.field.at(Vector2(0.4, 0.4))
	while not r.field.standing(id):
		id -= r.field.grid
	var c: Vector2 = r.field.centre(id)
	stand(c + Vector2(0, 5.0), 0.0, -0.05)
	await begins("2_into_the_corn")
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await goes(60, [40, 50])
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await goes(20)
	ends()
	stand(c + Vector2(0, 1.1), 0.0, 0.0)
	await begins("3_cut_by_hand")
	press(true)
	await goes(240, [30, 60, 90, 120, 180])
	press(false)
	await goes(50, [260])
	ends()
	# one tool after the other
	stand(c + Vector2(0, 1.6), 0.0, 0.0)
	r.held = "hand"
	var plants: Array = []                              # one for each, that stands with open ground to its south
	for k in range(id - r.field.grid * 12, id + r.field.grid * 12):
		if r.field.cluster_of[k] == r.field.cluster_of[id] and r.field.standing(k) and not r.field.standing(k + r.field.grid) and not r.field.standing(k + 2 * r.field.grid) and absf(r.field.centre(k).x - c.x) > 1.6 and plants.all(func(p: int) -> bool: return absf(r.field.centre(k).x - r.field.centre(p).x) > 1.6):
			plants.append(k)
	for t: Array in [["rake", KEY_2, 80], ["vacuum", KEY_3, 80], ["gun", KEY_4, 80], ["rocket", KEY_5, 60]]:
		stand(r.field.centre(plants.pop_front() if plants.size() > 1 else plants[0]) + Vector2(0, 1.15), 0.0, 0.0)
		await begins("4_take_%s" % t[0])
		key(t[1], true)
		await goes(2, [1])
		key(t[1], false)
		await goes(int(t[2]) - 40, [3, 6, 9, 12, 16, 24])
		if t[0] != "rocket":
			press(true)
			await goes(60, [48, 56, 64, 80])
			press(false)
		ends()
	stand(road, PI * 1.5 + 0.55, 0.06)
	await begins("5_rocket")
	press(true)
	await goes(4)
	press(false)
	await goes(150, [8, 20, 40, 52, 58, 64, 76, 100, 150])
	ends()
	# the machine, the popcorn, the stall
	r.corn = 23
	before("machine", Vector2(1.9, 1.75))
	await begins("6_load")
	await goes(110, [12, 40, 80])
	ends()
	r.made = 3
	r.popping = 3
	r.popping_until = r.tick + 30
	before("machine", Vector2(0.4, 2.15), -0.08)
	await begins("7_popcorn")
	await goes(100, [20, 40, 60, 90])
	ends()
	before("stall", Vector2(0.3, 2.2), -0.2)
	await begins("8_sell")
	await goes(110, [10, 40, 60, 80])
	ends()
	# a page, and a thing bought on it
	r.cents = 500000
	await begins("9_upgrades")
	key(KEY_TAB, true)
	await goes(2, [1, 2])
	key(KEY_TAB, false)
	await goes(24, [3, 5, 8, 14])
	await goes(20)                                      # a branch that is seen for the first time has grown
	now["keys"].append([r.tick - _from, "click on a node", true])
	await h.click(main.tree._nodes["wide"].get_global_rect().get_center())
	var at: int = r.tick - _from
	await goes(40, [at + 2, at + 6, at + 14, at + 30])
	key(KEY_TAB, true)
	await goes(2)
	key(KEY_TAB, false)
	await goes(20)
	ends()
	await begins("10_map")
	key(KEY_M, true)
	await goes(2, [1, 2])
	key(KEY_M, false)
	await goes(30, [6, 30])
	key(KEY_M, true)
	await goes(2)
	key(KEY_M, false)
	await goes(10)
	ends()
	var f := FileAccess.open(OS.get_environment("PLAY_OUT") + "/timeline.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"size": [root.size.x, root.size.y], "acts": acts}, " "))
	f.close()
	ok(acts.size() == 13, "%d acts" % acts.size())
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
