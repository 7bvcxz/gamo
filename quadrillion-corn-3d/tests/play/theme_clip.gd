extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 58 (#291): three quarters of a minute of the game in one theme, picture and sound: the title, the yard, the sale, every tool, two pages, a walk. The
## same hands and the same places in every theme, so that two can be watched beside each other.
##   THEME=neon_corn SIZE=640x360 tests/play.sh theme_clip --movie        -> $PLAY_OUT/theme_clip.avi, and when each part began in theme_clip.json
## FIXTURE: the farm, its tools and the player's place before each part. What is heard is the film's own sound: no speaker is asked.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0
var parts: Array = []

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func begins(what: String) -> void:
	parts.append([what, Engine.get_process_frames()])

func stand(at: Vector2, yaw: float, pitch := -0.12) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO
	r.yaw = yaw
	r.pitch = pitch

func before(id: String, off: Vector2, pitch := -0.14) -> void:
	var b: Dictionary = r.data[id]
	stand(Vector2(float(b["x"]), float(b["z"])) + off, atan2(off.x, off.y), pitch)

func press(code: Key) -> void:
	h.key(code, true)
	await h.ticks(3)
	h.key(code, false)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = true
	main.luck_seed = 77
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	var theme := StringName(OS.get_environment("THEME"))
	if theme not in [&"", &"golden_harvest"]:
		main.wardrobe.wear(theme)
		for i in 3000:
			if main.wardrobe.busy():
				await process_frame
		ok(main.wardrobe.worn() == theme, "in %s" % theme)
	begins("title")
	for i in 480:
		await process_frame
	main.choose(1, true)
	while main.titled:
		await process_frame
	r = main.rules
	r.guide = r.asks.size()
	r.harvested = 2000
	r.cents = 250000
	r.owned = {"hand": 1, "bag": 6, "sack": 1}
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	r._add_up()
	r.corn = 40
	begins("the yard")
	stand(Vector2(-7.5, 7.5), -0.75, 0.0)
	h.key(KEY_W, true)
	await h.ticks(150)
	h.key(KEY_W, false)
	begins("the machine")
	before("machine", Vector2(1.9, 1.75))
	await h.ticks(170)
	r.made = maxi(r.made, 3)
	before("machine", Vector2(0.4, 2.15), -0.08)
	await h.ticks(130)
	begins("the sale")
	before("stall", Vector2(0.3, 2.2), -0.2)
	await h.ticks(180)
	var id: int = r.field.at(Vector2(0.4, 0.4))
	while not r.field.standing(id):
		id -= r.field.grid
	var c: Vector2 = r.field.centre(id)
	for t: Array in [["hand", KEY_1, 270], ["rake", KEY_2, 240], ["vacuum", KEY_3, 270], ["gun", KEY_4, 210]]:
		begins(t[0])
		if t[0] == "hand":
			stand(c + Vector2(0, 1.2), 0.0, -0.05)
		await press(t[1])
		await h.ticks(20)
		h.button(true)
		h.key(KEY_W, t[0] in ["rake", "vacuum"])
		await h.ticks(int(t[2]) - 40)
		h.button(false)
		h.key(KEY_W, false)
		await h.ticks(20)
	begins("rocket")
	var big: Dictionary = r.field.clusters.filter(func(k: Dictionary) -> bool: return int(k["size"]) == 3000)[0]
	stand(Vector2(float(big["x"]), float(big["z"]) + 34.0), 0.0, 0.16)
	await press(KEY_5)
	for i in 2:
		h.button(true)
		await h.ticks(10)
		h.button(false)
		await h.ticks(170)
	begins("the upgrades")
	await press(KEY_TAB)
	await h.ticks(120)
	await press(KEY_TAB)
	begins("the map")
	await press(KEY_M)
	await h.ticks(100)
	await press(KEY_M)
	begins("a walk by the windmill")
	var mill: Dictionary = r.landmarks.filter(func(l: Dictionary) -> bool: return l["kind"] == "windmill")[0]
	var at := Vector2(float(mill["x"]), float(mill["z"]))
	stand(at + Vector2(7.0, 15.0), atan2(7.0, 15.0), 0.14)
	h.key(KEY_W, true)
	await h.ticks(180)
	h.key(KEY_W, false)
	begins("end")
	ok(r.harvested > 2040 and r.sold > 0, "%d plants cut, %d popcorn sold" % [r.harvested - 2000, r.sold])
	h.write(OS.get_environment("PLAY_OUT") + "/theme_clip.json", {"theme": theme, "parts": parts, "frames": Engine.get_process_frames()})
	h.end(failures)
