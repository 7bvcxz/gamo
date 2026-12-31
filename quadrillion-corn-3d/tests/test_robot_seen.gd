extends "res://tests/kit.gd"
## Step 42 (#275): the robot in the real scene: its shed and price, the press that buys it, the key and the button that call it, its page, and that what is
## drawn is what the rules say. FIXTURES: the first field is cut, money is given, the player and the robot are set down where they are looked at.
## What it looks like is in the pictures of tests/play/robot_frames.gd: nothing is drawn here.
const Settings := preload("res://src/settings.gd")
const Pause := preload("res://src/view/pause.gd")
var main: Node = null
var r: RefCounted = null

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()                          # now, and not with the next frame: a frame can hold several ticks, and by then the player may have been set down elsewhere
		await ticks(2)

func stand(at: Vector2, to: Vector2) -> void:
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.going = Vector2.ZERO
	r.yaw = atan2(at.x - to.x, at.y - to.y)
	main.view.resync()
	await ticks(3)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	main.luck_seed = 3
	root.add_child(main)
	await ticks(2)
	main.new_game(true)
	await ticks(40)
	r = main.rules
	var k: int = r.field.starter()
	for c: int in r.field.cells_of(k):
		r.field.hp[c] = 0
	r.field.cut[k] = r.field.cells_of(k).size()
	r.found = ["f00", "f01"]
	r.ledger = {"done": ["f00"], "opened": [], "crossed": []}
	r.guide = r.asks.size()
	r._count_up()
	await the_shed()
	await it_is_bought()
	await as_it_is()
	await it_is_called()
	await its_page()
	await the_key()
	await both()
	main.queue_free()
	await create_timer(0.3).timeout
	done("robot_seen", ["the_shed", "it_is_bought", "as_it_is", "it_is_called", "its_page", "the_key", "both"])

func the_shed() -> void:
	var v: Node3D = main.view.robot
	var shed: Vector2 = r.shed_at()
	ok(v != null and v._tag.visible and v._tag.get_node("price").text == "$300" and v._lids.visible and not v._eyes.visible, "until it is bought it sleeps in its shed, and its price stands before it")
	ok(Vector2(v._is.origin.x, v._is.origin.z).distance_to(shed) < 0.001, "in the middle of the shed")
	await stand(Vector2(2.0, 2.0), Vector2(0, -10))
	ok(not main.hud.deal.visible and not main.hud.robot_button.visible, "from the yard the glass says nothing of it")
	await key(KEY_R)
	ok(not r.robot, "and its key does nothing: there is no robot")
	r.cents = 29999
	await stand(shed + Vector2(0, -2.0), shed)
	ok(main.hud.deal.visible and main.hud.deal_text.text == "$300", "before the shed the glass has the price")
	await key(KEY_F)
	ok(not r.robot and r.cents == 29999, "with a cent too little a press buys nothing and takes nothing")
	part("the_shed")

func it_is_bought() -> void:
	r.cents = 30001
	await ticks(2)
	await key(KEY_F)
	var v: Node3D = main.view.robot
	ok(r.robot and r.cents == 1, "with enough one press buys it, at its price")
	await ticks(3)
	ok(not v._tag.visible and v._eyes.visible and not main.hud.deal.visible, "the price is gone and it opens its eyes")
	await key(KEY_F)
	ok(r.cents == 1 and r.robot, "a second press buys nothing more")
	part("it_is_bought")

func as_it_is() -> void:
	var v: Node3D = main.view.robot
	var b: RefCounted = r.bot
	await stand(Vector2(-2.0, 0.5), Vector2(-9, -5))
	var rolled: float = v.is_doing.rolled
	var drove: float = b.driven
	var worst := 0.0
	var seen := 0
	while seen < 700 and b.cut < 2:
		await ticks(1)
		seen += 1
		worst = maxf(worst, Vector2(v._is.origin.x, v._is.origin.z).distance_to(b.at))
	ok(b.cut >= 2 and worst < 0.001 and b.driven > drove and v.is_doing.rolled != rolled, "it drives out and cuts, and is drawn where the rules have it in every tick (%.4f m at the most), with its wheels turning" % worst)
	await ticks(2)
	ok(v.cobs_seen == ceili(b.cargo * v.COBS / float(r.value("robot.carry"))) and v.cobs_seen >= 1 and v._cobs.visible_instance_count == v.cobs_seen, "in its crate lies as much as it carries: %d of %d corn, %d of %d cobs" % [b.cargo, r.value("robot.carry"), v.cobs_seen, v.COBS])
	b.cargo = r.value("robot.carry")
	await ticks(2)
	var out_of_it: Array = []
	for i in v.COBS:
		for p: Vector3 in v._cobs.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var q: Vector3 = v.cobs_lie[i] * p
			if absf(q.x) > 0.235 or q.z < 0.05 or q.z > 0.43 or q.y < 0.355:      # the middle of its walls, and of its floor
				out_of_it.append([i, q.snappedf(0.001)])
				break
	ok(out_of_it.is_empty(), "and none of them sticks out through its walls or its floor %s" % [out_of_it])
	ok(v.cobs_seen == v.COBS and v._lamp_paint.albedo_color == v.LAMPS["carries"], "with the crate full all of them, and its lamp is yellow")
	var cut: int = b.cut
	b.cargo = 0
	var from: int = r.news_count
	seen = 0
	while b.cut == cut and seen < 900:
		await ticks(1)
		seen += 1
	var mown: Array = r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "mown" and int(n["seq"]) >= from)
	await ticks(12)
	var g: int = r.field.grid
	var fell := int(mown[-1]["plant"]) if not mown.is_empty() else -1
	var stands: int = r.field.hp.find(100)
	ok(fell >= 0 and main.view._earth.get_pixel(fell % g, fell / g).a == 1.0 and main.view._earth.get_pixel(stands % g, stands / g).a < 1.0, "the plant it cut falls and leaves its stubble, as the player's do")
	ok(v.crate().distance_to(Vector3(b.at.x, r.ground(b.at) + 0.6, b.at.y)) < 0.4, "and its cob flies into the crate, not into the player's bag")
	var home: Vector2 = b.at
	b.at = r.place() + Vector2(0, 61)                          # FIXTURE: far off, for one tick's picture
	v.show_tick()
	var hidden: bool = ([v._eyes, v._lids, v._lamp, v._load] + v._fine).all(func(n: Node3D) -> bool: return not n.visible) and v._whole.visible
	var parts: int = v._fine.reduce(func(sum: int, n: MeshInstance3D) -> int: return sum + n.mesh.get_faces().size(), 0)
	b.at = r.place() + Vector2(0, 20)
	v.show_tick()
	hidden = hidden and v._whole.visible and v._head.visible and v._lamp.visible and not v._reel.visible
	var one: int = v._whole.mesh.get_faces().size()
	b.at = r.place() + Vector2(0, 5)
	v.show_tick()
	ok(hidden and v._reel.visible and not v._whole.visible, "sixty metres off it is one piece, twenty metres off one with a head that turns, and from close by it is all its own")
	b.at = home
	v.resync()
	ok(one == parts and parts > 0, "that one piece is the hull, the crate, the wheels and the blades, all of them: %d triangles of %d" % [one / 3, parts / 3])
	await ticks(1)
	v.show_tick()                                              # a tick with no frame after it: what is left on the screen when the game is paused between two ticks of one frame
	var stays: float = v._body.position.distance_to(v._is.origin)
	ok(stays < 0.2 and b.at.length() > 1.0, "a tick alone leaves it standing where it stood, not in the middle of the world (%.2f m off)" % stays)
	part("as_it_is")

func it_is_called() -> void:
	var b: RefCounted = r.bot
	r.found = ["f00", "f01", "f03"]
	await stand(Vector2(0, 2.0), Vector2(0, 10))
	ok(r.robot_wanted() < 0 and not main.hud.robot_button.visible, "in the yard there is nothing to call it to")
	await key(KEY_R)
	ok(b.work == "f01", "and its key does nothing there")
	var door: Vector2 = b.way(r, "f03")["at"].back()
	await stand(door, door + Vector2(0, 5))
	ok(r.zone >= 0 and r.field.clusters[r.zone]["id"] == "f03" and main.hud.robot_button.visible, "in another field the button is on the glass")
	main.touch.visible = true
	await ticks(3)
	var button: Button = main.hud.robot_button
	var place := Rect2(button.get_global_rect())
	ok(main.touch.job_at(place.get_center()) == "button:robot" and button.size.x >= 72.0 and not place.intersects(main.hud.map_button.get_global_rect()), "a thumb on it is a press of it: %d wide, and it lies on nothing else" % button.size.x)
	button.pressed.emit()
	await ticks(3)
	main.touch.visible = false
	ok(b.work == "f03" and not button.visible, "pressed: the robot is on its way there, and the button is gone")
	b.send(r, "f01")
	await ticks(3)
	await key(KEY_R)
	ok(b.work == "f03", "and so with its key")
	part("it_is_called")

func its_page() -> void:
	var b: RefCounted = r.bot
	await key(KEY_TAB)
	await ticks(3)
	ok(main.page == "upgrades" and not main.tree.robot_button.visible, "on the other pages of the upgrades there is nothing of the robot")
	main.tree.turn_to("robot")
	ok(main.tree._tab == "robot", "its own page opens, now that it is the player's")
	await ticks(3)
	var t: Control = main.tree
	ok(t.robot_button.visible and t.robot_box.encloses(Rect2(t.robot_button.position, t.robot_button.size)) and not t.robot_box.intersects(t._room()), "it has a strip with how the robot is and a button to let it rest, and the upgrades are above it")
	var drove: float = b.driven
	await ticks(40)
	ok(b.driven > drove, "the robot works on while its page is looked at")
	t.robot_button.pressed.emit()
	await ticks(1)
	ok(b.rests, "a press: it stands still")
	drove = b.driven
	await ticks(40)
	ok(b.rests and b.driven == drove and t.robot_button.icon == t._pictures["play"], "one press is one word: it stays so, and the button now lets it go on")
	t.robot_button.pressed.emit()
	await ticks(30)
	ok(not b.rests and b.driven > drove, "pressed again it goes on")
	await key(KEY_TAB)
	await ticks(2)
	part("its_page")

func the_key() -> void:
	var s := Settings.new()
	ok(s.keys["robot"] == KEY_R and s.keys.values().count(KEY_R) == 1 and Pause.ROWS.any(func(row: Array) -> bool: return "robot" in row) and Pause.PICTURE.has("robot"), "the robot's key is R, no other action's, and the pause page lets one choose another")
	part("the_key")

## The delivery robot (#284): in the yard when the first one is the player's, bought by a press, and with a strip of its own on their page.
func both() -> void:
	var home: Vector2 = r.porter_at()
	var v: Node3D = main.view.porter
	r.cents = 80000
	await stand(home + Vector2(0.2, 2.0), home)
	ok(v.visible and v._tag.visible and v._tag.get_node("price").text == "$750" and v._lids.visible and not v._eyes.visible, "it sleeps beside the machine with its price next to it")
	ok(main.hud.deal.visible and main.hud.deal_text.text == "$750", "and the glass says it too")
	await key(KEY_F)
	ok(r.porter and r.cents == 5000 and not main.hud.deal.visible, "a press buys it")
	await ticks(60)
	ok(not v._tag.visible and v._eyes.visible and main.view.workers.size() == 2 and v.is_doing.here, "the price is gone, it opens its eyes, and is heard as the other one is")
	var b: RefCounted = r.porter_bot
	r.tray = 40
	r.made += 40
	for i in 600:
		if b.there and b.goal == "tray" and b.cargo > 0:
			break
		await physics_frame
	await ticks(20)
	ok(b.cargo == 5 and v.seen == v.PIECES, "its bucket is as full as it is")
	ok(v.bucket().distance_to(Vector3(b.at.x, r.ground(b.at) + 1.45, b.at.y)) < 0.25, "it holds the bucket up to the tray (%s)" % v.bucket())
	ok(absf(v._body.position.x - b.at.x) < 0.1 and absf(v._body.position.z - b.at.y) < 0.1, "and is drawn where it is")
	await key(KEY_TAB)
	main.tree.turn_to("robot")
	var t: Control = main.tree
	for s: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(390, 844), Vector2i(800, 360)]:
		root.size = s
		await ticks(4)
		var glass := root.get_visible_rect()
		var strips: Array = [t.robot_box, t.porter_box]
		ok(strips.all(func(q: Rect2) -> bool: return glass.encloses(q) and q.size.x > 200.0 and not q.intersects(t._room())) and not t.robot_box.intersects(t.porter_box) \
			and t.robot_box.encloses(Rect2(t.robot_button.position, t.robot_button.size)) and t.porter_box.encloses(Rect2(t.porter_button.position, t.porter_button.size)), "%s: a strip for each on the glass, and the upgrades above them" % s)
	root.size = Vector2i(1280, 720)
	await ticks(3)
	t.porter_button.pressed.emit()
	await ticks(2)
	ok(b.rests and not r.bot.rests and t.porter_button.icon == t._pictures["play"] and t.robot_button.icon == t._pictures["pause"], "each button is its own robot's")
	r.tray = 2
	r.popcorn = 0
	r.corn = 0
	ok(main.view.wanted() == "machine", "while it stands still the arrow is over the machine, for what is done there")
	b.rests = false
	ok(main.view.wanted() != "machine", "and not while it works: it brings that to the stall itself")
	b.rests = true
	r.tray = 0
	t.porter_button.pressed.emit()
	await ticks(2)
	ok(not b.rests, "and lets it go on")
	await key(KEY_TAB)
	part("both")
