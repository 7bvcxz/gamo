extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 46 (#279): corn that falls to the ground, lies there and is picked up, seen. Rendered: tests/play.sh drop_frames     (SIZE=844x390 for a phone's shape)
## FIXTURE: a QA run; the places, the bag and most of what is cut are set. The strikes are the mouse's button, the walk is the W key.
const Hands := preload("res://tests/play/hands.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func still(id: String) -> void:
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func at(p: Vector2, yaw: float, pitch: float) -> void:
	r.pos = Vector3(p.x, r.ground(p), p.y)
	r.going = Vector2.ZERO
	r.yaw = yaw
	r.pitch = pitch
	r.ready_at = 0
	main.view.resync()

## Every corn that is drawn, where it is drawn: only with a screen, a headless engine keeps no transforms.
func in_place() -> String:
	for q: Dictionary in main.view.drops._squares.values():
		for i in (q["ids"].size() if q["node"] != null else 0):
			if not q["node"].multimesh.get_instance_transform(i).origin.is_equal_approx(main.view.drops.rest(r.field, q["ids"][i]).origin):
				return "(plant %d is not)" % q["ids"][i]
	return ""

func inside(id: String, deep: int) -> int:
	var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)
	for c: int in r.field.cells_of(k):
		if range(-deep, deep + 1).all(func(d: int) -> bool: return r.field.standing(c + d * r.field.grid) and r.field.standing(c + d) and r.field.standing(c + d * r.field.grid + d) and r.field.standing(c + d * r.field.grid - d)):
			return c
	return -1

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	main.set_qa(true)
	r = main.rules
	r.pen_at = r.PEN_GONE
	r.data["player"]["carry"] = 1000000
	r.data["rake"]["damage"] = 100                      # one stroke, so that a picture has all nine
	r.hold("rake")
	await h.ticks(40)
	# a rake: the stroke, the fall, how it lies
	var id := inside("f01", 9)
	for dz in range(1, 9):
		for dx in range(-3, 4):
			r.field.hit(id + dz * r.field.grid + dx, 100000)
	at(r.field.centre(id) + Vector2(0, 2.1), 0.0, -0.30)
	await h.ticks(30)
	var had: int = r.harvested
	h.button(true)
	while r.harvested == had:
		await physics_frame
	h.button(false)
	var from: int = r.tick
	for t: int in [6, 14, 22, 30, 38, 46]:
		while r.tick < from + t:
			await physics_frame
		await still("10_rake_%02d" % t)
	ok(r.harvested - had == 9 and r.field.lying == 9 and r.corn == 0, "nine cut, nine on the ground, none in the bag")
	# walking over it with a key
	h.key(KEY_W, true)
	while r.corn == 0:
		await physics_frame
	for t: int in 4:
		await still("11_picked_%d" % t)
		await h.ticks(5)
	await h.ticks(40)
	h.key(KEY_W, false)
	ok(r.corn >= 5 and r.corn + r.field.lying == 9, "a walk over them with W: %d in the bag" % r.corn)
	ok(in_place() == "", "what is left is drawn where it lies %s" % in_place())
	# a rocket's circle, from the player's eye and later
	r.hold("rocket")
	at(r.field.centre(id) + Vector2(0, 5.8), 0.0, -0.10)
	await h.ticks(40)
	r.ready_at = 0
	had = r.harvested
	h.button(true)
	while r.harvested == had:
		await physics_frame
	h.button(false)
	from = r.tick
	for t: int in [8, 16, 24, 32, 44, 90]:
		while r.tick < from + t:
			await physics_frame
		await still("20_rocket_%02d" % t)
	ok(r.field.lying > 40, "a rocket: %d on the ground" % r.field.lying)
	# what a field looks like in which much lies: near, far, and on the map
	for c: int in r.field.cells_of(r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f01")):
		if r.field.hp[c] > 0 and absi(c % r.field.grid - id % r.field.grid) < 14:
			r.field.hit(c, 100000)
			if hash(c) % 3 != 0:
				r.field.lay(c)
	r.corn = 1000000
	at(r.field.centre(id) + Vector2(0, 9.0), 0.3, -0.16)
	await h.ticks(10)
	await still("30_much")
	var seen: int = await h.drawn(main.view.drops)
	ok(seen > 400, "what lies there is really in the picture (%d points of it)" % seen)
	r.pitch = -0.75
	await h.ticks(5)
	await still("31_at_the_feet")
	print("PLAY %s" % [main.view.drops.drawn()])
	r.corn = 0
	h.key(KEY_W, true)
	await h.ticks(60)
	h.key(KEY_W, false)
	await h.ticks(20)
	ok(r.corn >= 5 and in_place() == "", "a second's walk through it: %d picked up, and all the rest is drawn where it lies %s" % [r.corn, in_place()])
	# on a hill
	r.corn = 0
	var hill := -1
	var steep := 0.0
	for k in r.field.clusters.size():
		for c: int in r.field.cells_of(k):
			var s: float = r.plan.slope(r.field.centre(c))
			if s > steep and r.unlocked(r.plan.region_at(c)):
				steep = s
				hill = c
	for c: int in r.patch(r.cell_of(hill), r.rows("rocket")):
		if r.field.hp[c] > 0:
			r.field.hit(c, 100000)
			r.field.lay(c)
	var up: Vector2 = r.plan.rise(r.field.centre(hill)).normalized()
	at(r.field.centre(hill) - up * 3.2, atan2(-up.x, -up.y), -0.25)
	await h.ticks(10)
	await still("40_on_a_slope")
	h.key(KEY_M, true)
	await h.ticks(4)
	h.key(KEY_M, false)
	await h.ticks(30)
	await h.shot("50_the_map")
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
