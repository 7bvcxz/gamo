extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 48 (#281): the way of corn, popcorn and money through the hub, small and large. Rendered; with --movie as a film:
##   tests/play.sh goods_frames            SIZE=844x390 for a phone's shape            PLAY_TIMEOUT=900 tests/play.sh goods_frames --movie
## FIXTURE: what is in the bag, the hands and the machine is set here. The same script runs on the build before it, for the film of both.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func stand(id: String, off: Vector2, pitch := -0.16) -> void:
	var b: Dictionary = r.data[id]
	var at := Vector2(float(b["x"]), float(b["z"])) + off
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.yaw = atan2(off.x, off.y)
	r.pitch = pitch
	r.going = Vector2.ZERO

func strip(id: String, ages: Array) -> void:
	var from: int = r.tick
	for age: int in ages:
		await h.ticks(maxi(1, from + age - r.tick))
		if not film:
			await h.shot("%s_%03d" % [id, age])

var film := false

func run() -> void:
	film = OS.get_cmdline_args().has("--write-movie")
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	r = main.rules
	r.guide = r.asks.size()
	r.harvested = 2000
	r.owned = {"hand": 1, "bag": 1, "sack": 1}
	r._add_up()
	await h.ticks(20)
	# a small load, and three popcorn
	r.corn = 23
	stand("machine", Vector2(1.9, 1.75))
	await strip("1_twenty_corn", [6, 24, 48, 80, 150])
	r.tray = 0
	r.made = 3
	r.popping = 3                                       # FIXTURE: three batches in the pots
	r.popping_until = r.tick + 30
	stand("machine", Vector2(0.4, 2.15), -0.08)
	await strip("2_three_done", [28, 40, 52, 70, 110])
	ok(r.popcorn == 3, "three popcorn are in the hand (%d)" % r.popcorn)
	stand("stall", Vector2(0.3, 2.2), -0.2)
	await strip("3_sold", [8, 20, 32, 40, 48, 70, 100])
	ok(r.cents == 3000, "sold for $%d" % (r.cents / 100))
	# and a large one
	r.owned = {"hand": 1, "bag": 8, "sack": 6, "pots": 4, "kettle": 4}
	r._add_up()
	r.corn = 5000
	stand("machine", Vector2(1.9, 1.75))
	await strip("4_five_thousand", [6, 30, 60, 100])
	r.tray = 500
	stand("machine", Vector2(0.4, 2.15), -0.08)
	await strip("5_five_hundred_taken", [10, 30, 60, 90])
	var had: int = r.cents
	stand("stall", Vector2(0.3, 2.2), -0.2)
	await strip("6_five_hundred_sold", [8, 20, 32, 48, 62, 70, 78, 100])
	ok(r.cents - had >= 5000 * 100, "a large sale is $%d" % ((r.cents - had) / 100))
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
