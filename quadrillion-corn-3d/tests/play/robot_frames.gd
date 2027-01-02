extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 42 (#275), seen: the shed and its price, the robot asleep in it, on the road, at its work, with its crate full, at the machine, on the glass, on
## its page and on the map. Rendered: tests/play.sh robot_frames (SIZE=1600x720 for a phone's shape). FIXTURE: a QA run, money and places are given.
## What begins with `z` is NOT what a player sees.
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
	r.found = ["f00"]
	r.ledger = {"done": ["f00"], "opened": [], "crossed": []}
	r._count_up()
	main.view.resync()
	var shed: Vector2 = r.shed_at()
	await look(Vector2(-3.0, 0.5), shed, "00_the_shed_from_the_yard", -0.08)
	r.cents = 12000
	await look(shed + Vector2(0.1, -2.4), shed, "01_not_enough_money", -0.28)
	r.cents = 41000
	await look(shed + Vector2(0.1, -2.4), shed, "02_enough", -0.28)
	await above(at3(shed + Vector2(0.9, -2.3), 1.0), at3(shed, 0.45), "z0_asleep")
	main._holds = true
	main._taps = true
	await h.ticks(3)
	main._holds = false
	ok(r.robot and r.cents == 11000, "pressed before the shed: it is the player's")
	r.found = ["f00", "f01"]
	ok(until(func() -> bool: return r.bot.state == "road" and r.bot.at.distance_to(shed) > 2.5), "it comes out")
	await look(r.bot.at + Vector2(0.8, -3.0), r.bot.at, "03_out_of_the_shed", -0.32)
	ok(until(func() -> bool: return r.bot.cargo >= 9 and r.bot.aim >= 0 and r.bot.path.is_empty() and r.tick >= r.bot.ready - 20), "it is at its work")
	await look(r.bot.at + Vector2(1.6, 2.6), r.bot.at, "04_at_work", -0.32, 2)
	var seen: int = await h.drawn(main.view.robot)
	ok(seen > 1000.0 * root.size.x * root.size.y / (1280 * 720), "and is really in the picture (%d points of it)" % seen)
	for i in 3:
		await h.ticks(14)
		main.set_physics_process(false)
		await h.shot("05_at_work_%d" % i)
		main.set_physics_process(true)
	await above(at3(r.bot.at + Vector2(1.5, 1.7), 1.5), at3(r.bot.at, 0.45), "z1_at_work")
	ok(until(func() -> bool: return r.bot.doing(r) == "carries" and r.bot.state == "road" and r.bot.along < 4.5), "its crate is full")
	var b: RefCounted = r.bot
	var ahead := Vector2(-sin(b.yaw), -cos(b.yaw))
	await look(b.at + ahead * 2.6 + ahead.orthogonal() * 1.0, b.at, "06_with_its_crate_full", -0.34, 2)
	await above(at3(b.at - ahead * 1.5 + ahead.orthogonal() * 1.2, 1.5), at3(b.at, 0.45), "z2_the_crate")
	await above(at3(b.at + ahead * 1.7 + ahead.orthogonal() * 0.5, 0.75), at3(b.at, 0.42), "z3_its_face")
	r.hopper = 900
	ok(until(func() -> bool: return b.waits), "so much waits in the machine that it has to wait")
	await look(b.at + Vector2(-1.9, 2.3), b.at + Vector2(0.4, 0), "07_it_waits_at_the_machine", -0.22, 20)
	r.hopper = 0
	main.view.resync()
	var trips: int = b.trips
	main.set_physics_process(true)
	b.cargo = r.value("robot.carry")
	b.ready = r.tick + 40
	for i in 5:
		var at_tick: int = b.ready - 12 if i == 0 else r.tick + 6
		while r.tick < at_tick:
			await physics_frame
		await above(at3(b.at + Vector2(-1.9, 0.7), 1.0), at3(b.at, 0.6), "z4_it_pours_%d" % i)
	while b.trips == trips:
		await physics_frame
	ok(b.cargo == 0, "with room in the machine it pours, and its crate tips")
	r.found = ["f00", "f01", "f03"]
	# called
	var door: Vector2 = b.way(r, "f03")["at"].back()
	await look(door + Vector2(-0.4, -0.2), door + Vector2(0, 6), "08_a_field_it_can_be_called_to", -0.05, 12)
	ok(main.hud.robot_button.visible, "in a field where it does not work the glass has a button to call it")
	main._press("robot")
	await h.ticks(3)
	ok(b.work == "f03" and not main.hud.robot_button.visible, "called: it is on its way, and the button is gone")
	main._press("upgrades")
	await h.ticks(3)
	main.tree.turn_to("robot")
	await h.ticks(50)
	main.set_physics_process(false)
	await h.shot("09_its_page")
	main.set_physics_process(true)
	main.tree.robot_button.pressed.emit()
	await h.ticks(4)
	ok(b.rests, "its page can let it rest")
	main.set_physics_process(false)
	await h.shot("10_its_page_at_rest")
	main.set_physics_process(true)
	main._go_on()
	await h.ticks(2)
	await look(b.at + Vector2(1.2, -2.2), b.at, "11_at_rest", -0.35, 4)
	main._press("map")
	await h.ticks(10)
	main.set_physics_process(false)
	await h.shot("12_on_the_map")
	main.set_physics_process(true)
	main._go_on()
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	quit(failures)
