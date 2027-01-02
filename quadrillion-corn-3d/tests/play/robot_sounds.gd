extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 50 (#283), heard: the robot at its work to the left and to the right, near and far, on the road, at the machine, told to rest, beside a player who
## cuts, and the game standing. Rendered with its sound: tests/play.sh robot_sounds --movie; tests/play/robot_heard.py then measures each piece of the
## film's own sound. FIXTURE: the farm, the robot and, in the measured pieces, the player's place, which is moved along with the robot.
const Hands := preload("res://tests/play/hands.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var b: RefCounted = null
var from := 0
var _all: Dictionary = {}

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func stand(at: Vector2, to: Vector2, pitch := -0.2) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO
	r.yaw = atan2(at.x - to.x, at.y - to.y)
	r.pitch = pitch

## (One frame is one tick in a film.)
func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func begins() -> void:
	from = Engine.get_process_frames()

func piece(id: String) -> void:
	print("PLAY piece %s %d %d" % [id, from, Engine.get_process_frames()])

## The rules alone go on, nothing is drawn, until something is so.
func until(what: Callable, most := 9000) -> bool:
	main.set_physics_process(false)
	var n := 0
	while not what.call() and n < most:
		r.step()
		n += 1
	main.set_physics_process(true)
	main.view.resync()
	main.sound.forget(r)
	return n < most

func cutting() -> bool:
	return b.doing(r) == "cuts" and b.aim >= 0 and b.cargo >= 3 and b.cargo <= 8

## The wind, the leaves, the birds and the machine are left out of the measured pieces, or they would be measured, too.
func alone(yes: bool) -> void:
	var s: Node = main.sound
	if _all.is_empty():
		_all = s._files.duplicate()
		_all["wind"] = s._wind.stream
	var nothing := AudioStreamWAV.new()
	nothing.format = AudioStreamWAV.FORMAT_16_BITS
	nothing.data.resize(4410)
	for id: String in _all:
		if ["bird", "brush", "step", "pop", "wind", "done", "feed"].any(func(x: String) -> bool: return id.begins_with(x)):
			if id == "wind":
				s._wind.stream = nothing if yes else _all[id]
			else:
				s._files[id] = nothing if yes else _all[id]

## So many ticks with the player held beside it: `side` metres to its east, looking north. The robot is then to the left when `side` is more than nought.
func held(id: String, side: float, n: int, back := 0.0) -> void:
	await wait_for_it(side, back)
	begins()
	for i in n:
		stand(b.at + Vector2(side, back), b.at + Vector2(side, back - 5.0))
		await ticks(1)
	piece(id)

func wait_for_it(side: float, back: float) -> void:
	until(cutting)
	for i in 50:                                                    # what sounded before dies away, and it is heard as loud as it is here
		stand(b.at + Vector2(side, back), b.at + Vector2(side, back - 5.0))
		await ticks(1)

func watched(id: String, at: Vector2, done: Callable, most: int) -> bool:
	begins()
	var n := 0
	while not done.call() and n < most:
		stand(at, b.at, -0.14)
		await ticks(1)
		n += 1
	piece(id)
	return n < most

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await ticks(4)
	main.settings.music = false                                       # what is measured is the robot; the two together are tests/e2e/music.mjs's
	main.music.gain = 0.0
	r = main.rules
	r.pen_at = r.PEN_GONE
	r.guide = r.asks.size()
	var k: int = r.field.starter()
	for c: int in r.field.cells_of(k):
		r.field.hp[c] = 0
	r.field.cut[k] = r.field.cells_of(k).size()
	r.found = ["f00", "f01"]
	r.ledger = {"done": ["f00"], "opened": [], "crossed": []}
	r._count_up()
	r.own_robot()
	b = r.bot
	var s: Node = main.sound
	alone(true)
	b.rests = true
	stand(Vector2(2.0, 1.0), Vector2(0, -8))
	main.view.resync()
	await ticks(120)
	begins()
	await ticks(180)
	piece("no_robot")
	b.rests = false
	await held("left_2m", 2.0, 240)
	ok(s._loops["harvester.works"]["on"] and s._loops["harvester.works"]["player"].playing, "at its work beside the player its reel is really playing")
	await held("right_2m", -2.0, 240)
	await held("left_7m", 7.0, 240)
	await held("left_40m", 40.0, 240)
	ok(s._loops.values().all(func(l: Dictionary) -> bool: return not l["player"].playing), "forty metres off no loop of it plays")
	alone(false)
	# its way to the machine, seen from the yard
	ok(until(func() -> bool: return b.state == "road" and b.cargo > 20 and b.along < 9.0), "it comes with its crate full")
	var poured: int = b.trips
	var yard: Vector2 = b.place(r, "f01", 0.0) + Vector2(-2.1, 2.4)
	ok(await watched("comes_and_pours", yard, func() -> bool: return b.trips > poured and b.along > 5.0, 1500), "it drives by, tips its crate into the machine and goes again")
	# at its work, and told to rest
	until(cutting)
	begins()
	var at: Vector2 = b.at + Vector2(1.7, 2.2)
	await watched("at_work", at, func() -> bool: return false, 260)
	b.rests = true
	await watched("told_to_rest", at, func() -> bool: return false, 90)
	begins()
	for i in 120:
		stand(at, b.at, -0.14)
		await ticks(1)
	piece("at_rest")
	ok(s._loops.values().all(func(l: Dictionary) -> bool: return not l["player"].playing), "at rest no loop of it plays")
	b.rests = false
	await watched("goes_on", at, func() -> bool: return false, 100)
	# the game stands in the middle of it
	main.set_paused(true)
	await ticks(50)
	begins()
	await ticks(90)
	piece("game_stands")
	ok(s._loops.values().all(func(l: Dictionary) -> bool: return not l["player"].playing or l["player"].stream_paused), "the game stands, and its loops stand")
	main._go_on()
	await watched("game_goes_on", at, func() -> bool: return false, 90)
	# beside a player who cuts
	until(cutting)
	var other: int = r.field.at(b.at)
	var best := 1e9
	for c: int in r.field.cells_of(r.field.clusters.find_custom(func(x: Dictionary) -> bool: return x["id"] == "f01")):
		var d: float = r.field.centre(c).distance_to(b.at)
		if r.field.hp[c] > 0 and d > 2.0 and d < best:
			best = d
			other = c
	stand(r.field.centre(other) + (b.at - r.field.centre(other)).normalized() * 1.0, r.field.centre(other), -0.1)
	main._holds = true
	begins()
	await ticks(300)
	piece("both_cut")
	main._holds = false
	# turned off
	main.settings.sound = false
	s.gain = 0.0
	await ticks(60)
	begins()
	await ticks(120)
	piece("turned_off")
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	main.queue_free()
	await create_timer(0.2).timeout
	quit(failures)
