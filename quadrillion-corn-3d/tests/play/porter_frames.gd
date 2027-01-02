extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 51 (#284), seen: the delivery robot asleep beside the machine with its price, bought, taking popcorn, on its way with its bucket full, at the
## counter, round a player who stands in its way, and on the robots' page. Rendered: tests/play.sh porter_frames (SIZE=844x390 for a phone's shape).
## FIXTURE: a QA run, money and places are given. What begins with `z` is NOT what a player sees.
const Hands := preload("res://tests/play/hands.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var side: Camera3D = null

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func look(from: Vector2, to: Vector2, id: String, pitch := 0.0, wait := 8) -> void:
	r.pos = Vector3(from.x, r.ground(from), from.y)
	r.going = Vector2.ZERO
	r.yaw = atan2(from.x - to.x, from.y - to.y)
	r.pitch = pitch
	main.view.resync()
	await h.ticks(wait)
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func above(eye: Vector3, to: Vector3, id: String) -> void:
	main.set_physics_process(false)
	main.hud.visible = false
	main.view._hand.visible = false
	side.look_at_from_position(eye, to, Vector3.UP)
	side.current = true
	await h.shot(id)
	main.view.camera.current = true
	main.hud.visible = true
	main.view._hand.visible = true
	main.set_physics_process(true)

## The rules alone go on, nothing is drawn, until something is so.
func until(what: Callable, most := 6000) -> bool:
	main.set_physics_process(false)
	var n := 0
	while not what.call() and n < most:
		r.step()
		n += 1
	main.set_physics_process(true)
	main.view.resync()
	return n < most

func at3(p: Vector2, high := 0.0) -> Vector3:
	return Vector3(p.x, r.ground(p) + high, p.y)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	r = main.rules
	side = Camera3D.new()
	side.fov = 45.0
	side.far = 300.0
	root.add_child(side)
	r.pen_at = r.PEN_GONE
	r.guide = 8
	var k: int = r.field.starter()
	for c: int in r.field.cells_of(k):
		r.field.hp[c] = 0
	r.field.cut[k] = r.field.cells_of(k).size()
	r.found = ["f00", "f01"]
	r.ledger = {"done": ["f00"], "opened": [], "crossed": []}
	r._count_up()
	main.view.resync()
	var home: Vector2 = r.porter_at()
	await look(Vector2(-2.0, 3.0), Vector2(-5.6, -4.0), "00_before_the_first_robot", -0.08)
	ok(not main.view.porter.visible, "before the first robot is bought there is nothing of a second one")
	r.own_robot()
	r.cents = 60000
	await look(Vector2(-1.0, 3.0), Vector2(-5.6, -4.0), "01_it_has_come", -0.08)
	await look(home + Vector2(0.2, 2.2), home, "02_not_enough_money", -0.28)
	r.cents = 81000
	await look(home + Vector2(0.2, 2.2), home, "03_enough", -0.28)
	await above(at3(home + Vector2(1.0, 1.7), 1.2), at3(home, 0.60), "z0_asleep")
	main._holds = true
	main._taps = true
	await h.ticks(3)
	main._holds = false
	ok(r.porter and r.cents == 6000, "pressed before it: it is the player's")
	await h.ticks(20)
	await look(home + Vector2(0.4, 2.0), home, "04_awake", -0.30, 20)
	var b: RefCounted = r.porter_bot
	r.tray = 9
	r.made = 9
	ok(until(func() -> bool: return b.there and b.goal == "tray" and b.cargo == 0), "it goes to the machine")
	await look(Vector2(-4.6, -1.6), Vector2(-6.9, -4.6), "05_at_the_tray", -0.12, 14)
	for i in 4:
		await above(at3(b.at + Vector2(1.7, 1.2), 1.5), at3(b.at + Vector2(0, -0.5), 0.9), "z1_it_takes_%d" % i)
		await h.ticks(12)
	ok(b.cargo == 5 and r.tray == 4, "its bucket is full, and the rest waits in the tray")
	ok(until(func() -> bool: return b.goal == "stall" and b.at.distance_to(b._place(r)) < 7.0), "it is on its way")
	var ahead := Vector2(-sin(b.yaw), -cos(b.yaw))
	await look(b.at + ahead * 3.0 + ahead.orthogonal() * 1.4, b.at, "06_with_its_bucket_full", -0.24, 2)
	var seen: int = await h.drawn(main.view.porter)
	ok(seen > 1000.0 * root.size.x * root.size.y / (1280 * 720), "and is really in the picture (%d points of it)" % seen)
	await above(at3(b.at + ahead * 1.7 + ahead.orthogonal() * 0.6, 1.1), at3(b.at, 0.62), "z2_its_face")
	await above(at3(b.at - ahead * 1.6 + ahead.orthogonal() * 1.2, 1.6), at3(b.at, 0.60), "z3_its_back")
	# somebody in its way
	r.pos = Vector3(b.at.x + ahead.x * 2.0, 0.0, b.at.y + ahead.y * 2.0)
	r.yaw = atan2(ahead.x, ahead.y)
	r.pitch = -0.35
	main.view.resync()
	await h.ticks(56)
	main.set_physics_process(false)
	await h.shot("07_you_stand_in_its_way")
	main.set_physics_process(true)
	var had: int = r.cents
	ok(until(func() -> bool: return b.there and b.goal == "stall"), "it finds its way round")
	await look(Vector2(3.4, -2.4), Vector2(5.0, -5.4), "08_at_the_counter", -0.10, 2)
	for i in 5:
		await above(at3(b.at + Vector2(-1.2, 2.2), 1.5), at3(b.at + Vector2(0.5, 0), 0.9), "z4_it_sells_%d" % i)
		await h.ticks(9)
	ok(b.cargo == 0 and r.cents == had + 5000 and r.sold == 5, "its five popcorn are sold for what they are worth")
	await look(Vector2(3.0, -2.2), Vector2(5.4, -5.2), "09_sold", -0.05, 6)
	main._press("upgrades")
	await h.ticks(3)
	main.tree.turn_to("robot")
	await h.ticks(50)
	main.set_physics_process(false)
	await h.shot("10_their_page")
	main.set_physics_process(true)
	main.tree.porter_button.pressed.emit()
	await h.ticks(4)
	ok(b.rests and not r.bot.rests, "each of them is told to rest by its own button")
	r.cents = 900000
	r.buy("bucket")
	r.buy("crate")
	await h.ticks(60)
	main.set_physics_process(false)
	await h.shot("11_their_page_at_rest")
	main.set_physics_process(true)
	main._go_on()
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	quit(failures)
