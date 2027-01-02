extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Hands on the real scene: fingers, keys and a mouse sent through the engine's own input, as a browser or a phone sends them. No screen is needed:
## what is asked is what the rules are told, never how it looks.
var main: Node = null
var failures := 0
var checks := 0

func ok(condition: bool, what: String) -> void:
	checks += 1
	failures += 0 if condition else 1
	print("%s %s" % ["ok" if condition else "FAIL", what])

func _initialize() -> void:
	run.call_deferred()

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func finger(id: int, at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = at * root.get_final_transform().get_scale() + root.get_final_transform().origin
	e.pressed = down
	e.canceled = canceled
	Input.parse_input_event(e)
	Input.flush_buffered_events()                  # now, and not with the next drawn frame: several ticks may pass before that

func drag(id: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	var much: Vector2 = root.get_final_transform().get_scale()
	e.index = id
	e.position = at * much + root.get_final_transform().origin
	e.relative = by * much
	e.screen_relative = by * much
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func mouse(down: bool, at := Vector2(640, 200)) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.global_position = at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func middle(t: Control) -> Vector2:
	return t.position + t.size * 0.5

func blows() -> int:
	return main.rules.news.filter(func(n: Dictionary) -> bool: return n["kind"] in ["hit", "harvested"]).size()

## Before the plant straight ahead, a step away.
func to_corn() -> void:
	var r: RefCounted = main.rules
	var id: int = r.field.at(Vector2(0.4, 0.4))
	while not r.field.standing(id):
		id -= r.field.grid
	var at: Vector2 = r.field.centre(id)
	r.pos = Vector3(at.x, 0, at.y + 1.1)
	r.going = Vector2.ZERO
	r.yaw = 0.0
	r.pitch = 0.0
	r.ready_at = 0

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                         # what is asked here is not about the enclosure a farm begins in (tests/test_pen.gd)
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	await fingers()
	await thumbs()
	await cancelled()
	await upright()
	await keyboard()
	await running()
	await far_out()
	await pointer()
	main.queue_free()
	await process_frame
	print("%s controls (%d checks)" % ["PASS" if failures == 0 and checks >= 84 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 84 else 99)

func fingers() -> void:
	var r: RefCounted = main.rules
	var t: Control = main.touch
	to_corn()
	r.pos.z += 3.0
	finger(0, Vector2(200, 500), true)
	drag(0, Vector2(200, 420), Vector2(0, -80))
	await ticks(30)
	ok(r.going.y < -3.0 and absf(r.going.x) < 0.01, "a thumb pushed up walks forward")
	ok(t.visible, "the first touch brings the thumbs' buttons")
	finger(1, Vector2(900, 200), true)
	drag(1, Vector2(800, 200), Vector2(-100, 0))
	await ticks(2)
	ok(absf(r.yaw - 0.42) < 0.02 and r.going.length() > 3.0, "the other turns the head meanwhile (%.3f), and the walk goes on" % r.yaw)
	drag(0, Vector2(700, 420), Vector2(500, 0))
	await ticks(2)
	ok(absf(r.yaw - 0.42) < 0.02 and t.move.x > 0.5, "the walking thumb stays the walking thumb wherever it slides")
	finger(2, Vector2(1000, 250), true)
	drag(2, Vector2(1100, 250), Vector2(100, 0))
	await ticks(2)
	ok(absf(r.yaw - 0.42) < 0.02, "a third finger on the glass turns nothing")
	for i in 3:
		finger(i, Vector2.ZERO, false)
	await ticks(20)
	ok(r.going == Vector2.ZERO and t.move == Vector2.ZERO, "with the thumb gone one stands")
	# the striking thumb
	to_corn()
	var before := blows()
	var yaw: float = r.yaw
	finger(5, middle(t._hand), true)
	drag(5, middle(t._hand) + Vector2(9, 0), Vector2(9, 0))
	await ticks(62)
	ok(blows() - before == 2, "a held thumb strikes at once and again after exactly a second: %d" % (blows() - before))
	ok(r.yaw == yaw, "and a thumb that only trembles turns nothing")
	drag(5, middle(t._hand) + Vector2(30, 0), Vector2(21, 0))
	await ticks(2)                                 # the engine makes one event of what moves within a frame
	drag(5, middle(t._hand) + Vector2(60, 0), Vector2(30, 0))
	await ticks(2)
	ok(r.yaw < yaw - 0.1 and t.harvest, "one that moves on turns the head and goes on striking")
	finger(5, Vector2.ZERO, false)
	# many taps
	to_corn()
	await ticks(1)
	before = blows()
	for i in 90:
		finger(5, middle(t._hand), i % 2 == 0)
		await ticks(1)
	finger(5, Vector2.ZERO, false)
	ok(blows() - before == 2, "forty-five taps in a second and a half are two blows: %d" % (blows() - before))
	to_corn()
	before = blows()
	finger(5, middle(t._hand), true)
	finger(5, middle(t._hand), false)
	await ticks(3)
	ok(blows() - before == 1 and not t.harvest, "a tap shorter than a tick is one blow")
	# the engine makes a mouse out of every touch: it must do nothing
	to_corn()
	before = blows()
	yaw = r.yaw
	finger(0, Vector2(900, 250), true)
	await ticks(5)
	finger(0, Vector2(900, 250), false)
	await ticks(2)
	ok(blows() == before and not main._holds and r.yaw == yaw, "a tap on the world strikes nothing and turns nothing")
	# jump
	finger(3, middle(t._jump), true)
	await ticks(3)
	ok(r.pos.y > 0.1 and r.yaw == yaw and blows() == before, "the jumping thumb jumps, and does nothing else")
	finger(3, middle(t._jump), false)
	var asked := [0]
	t.wide_wanted.disconnect(t.wide_wanted.get_connections()[0]["callable"])
	t.wide_wanted.connect(func() -> void: asked[0] += 1)
	ok(t.job_at(middle(t._wide)) == "look", "where a page cannot have the whole glass, no button takes a finger")
	t.widens = true
	await process_frame
	await process_frame
	finger(3, middle(t._wide), true)
	await ticks(2)
	ok(asked[0] == 0, "the button for the whole glass asks nothing while a finger lands")
	finger(3, middle(t._wide), false)
	await ticks(2)
	finger(3, middle(t._wide), true)
	finger(3, middle(t._wide), false, true)
	await ticks(60)
	ok(asked[0] == 1 and r.yaw == yaw, "but once when it leaves, and not when it is taken away")
	ok(r.pos.y == 0.0, "once")

## Step 14: several fingers at once. The engine's `relative` is given wrong on purpose throughout, as a phone's browser gives it when only
## one of several fingers moves: measured from another finger's place. Only where a finger was itself may turn the head.
func thumbs() -> void:
	var r: RefCounted = main.rules
	var t: Control = main.touch
	var wrong := Vector2(-1160, -40)
	var stick := Vector2(200, 500)
	var hand := middle(t._hand)
	var jump := middle(t._jump)
	to_corn()
	r.pos.z += 3.0
	var yaw: float = r.yaw
	var pitch: float = r.pitch
	# the walking thumb moves, the striking one rests: each event of the one carries the distance to the other
	finger(0, stick, true)
	finger(1, hand, true)
	for i in 30:
		drag(0, stick + Vector2(80, 0).rotated(i / 4.0), wrong)
		drag(1, hand + Vector2(i % 2 * 3, 0), -wrong)
		await ticks(1)
	ok(r.yaw == yaw and r.pitch == pitch and t.harvest and t.move != Vector2.ZERO, "stick and a resting striking thumb, with relatives from each other: the head stays (%.3f, %.3f)" % [r.yaw - yaw, r.pitch - pitch])
	# a third finger: jump, resting
	finger(2, jump, true)
	for i in 20:
		drag(0, stick + Vector2(80, 0).rotated(i / 4.0), wrong)
		drag(2, jump + Vector2(0, i % 2 * 3), -wrong)
		drag(1, hand + Vector2(i % 2 * 3, 0), -wrong)
		await ticks(1)
	ok(r.yaw == yaw and r.pitch == pitch, "three fingers, two resting on their buttons: the head stays")
	finger(2, jump, false)
	# the striking thumb turns on purpose while the other walks: as much as one finger alone would
	for i in 21:
		drag(0, stick + Vector2(80, 0).rotated(i / 4.0), wrong)
		drag(1, hand + Vector2(-5 * i, 0), -wrong)
		await ticks(1)
	ok(absf(r.yaw - yaw - 80.0 * t.TURN) < 0.002 and r.pitch == pitch and t.harvest, "walking, striking and turning with the striking thumb: 100 to the left, less its slip of 20, turn by %.3f (%.3f)" % [80.0 * t.TURN, r.yaw - yaw])
	# the walking thumb crosses the whole glass, over the other one
	yaw = r.yaw
	for i in 12:
		drag(0, stick + Vector2(100 * i, -10 * i), wrong)
		await ticks(1)
	ok(r.yaw == yaw and t.move.x > 0.9, "the walking thumb turns nothing wherever it goes")
	# the striking thumb leaves, the other stays and moves
	finger(1, hand + Vector2(-100, 0), false)
	drag(0, stick, -wrong)
	await ticks(2)
	ok(r.yaw == yaw and not t.harvest and t._job.get(0, "") == "stick", "one leaves, the other is what it was")
	finger(0, stick, false)
	# reversed: the right thumb lands first
	finger(4, hand, true)
	finger(3, stick, true)
	for i in 20:
		drag(3, stick + Vector2(80, 0).rotated(i / 4.0), wrong)
		drag(4, hand, -wrong)
		await ticks(1)
	ok(r.yaw == yaw and r.pitch == pitch, "landed the other way round: the same")
	finger(3, stick, false)
	finger(4, hand, false)
	# the same number again and again, each time somewhere else: nothing of the last touch is left in the next
	for i in 12:
		var at := Vector2(700 + 40 * (i % 5), 150 + 30 * (i % 3))
		finger(0, at, true)
		drag(0, at, wrong)
		finger(0, at, false)
		finger(0, stick, true)
		drag(0, stick + Vector2(0, -60), wrong)
		finger(0, stick, false)
		await ticks(1)
	ok(r.yaw == yaw and r.pitch == pitch, "a finger's number used again and again, here to look and there to walk: the head stays")
	# two fingers that may both turn: the one that began does, until it leaves; the other takes over from where it is then
	finger(5, Vector2(800, 200), true)
	drag(5, Vector2(790, 200), wrong)
	finger(6, hand, true)
	drag(6, hand + Vector2(-40, 0), wrong)
	drag(6, hand + Vector2(-140, 0), wrong)
	await ticks(2)
	ok(absf(r.yaw - yaw - 10.0 * t.TURN) < 0.002, "while a finger looks, the striking thumb's own drag turns nothing more (%.3f)" % (r.yaw - yaw))
	finger(5, Vector2(790, 200), false)
	await ticks(2)
	ok(absf(r.yaw - yaw - 10.0 * t.TURN) < 0.002, "the looking finger leaves: nothing snaps")
	drag(6, hand + Vector2(-190, 0), wrong)
	await ticks(2)
	ok(absf(r.yaw - yaw - 60.0 * t.TURN) < 0.002 and t.harvest, "and the thumb turns from where it is, by what it moves from then on (%.3f)" % (r.yaw - yaw))
	finger(6, hand, false)
	# a place that cannot be the finger's next one
	yaw = r.yaw
	finger(7, Vector2(800, 200), true)
	drag(7, Vector2(1250, 600), wrong)
	await ticks(2)
	ok(r.yaw == yaw and r.pitch == pitch, "a finger that is suddenly far away turns nothing")
	drag(7, Vector2(1240, 600), wrong)
	await ticks(2)
	ok(absf(r.yaw - yaw - 10.0 * t.TURN) < 0.002, "and goes on from there")
	# the glass changes under a finger, then the game is put away under it
	yaw = r.yaw
	t.resized.emit()
	drag(7, Vector2(900, 300), wrong)
	await ticks(2)
	ok(r.yaw == yaw, "after the glass changed, a finger begins from where it is")
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	drag(7, Vector2(700, 300), wrong)
	await ticks(2)
	ok(r.yaw == yaw and t._job.is_empty(), "and after the game was put away it is no finger at all")
	finger(7, Vector2.ZERO, false)
	# the jumping thumb, like the striking one
	finger(8, jump, true)
	await ticks(1)
	drag(8, jump + Vector2(-10, 0), wrong)
	await ticks(1)
	ok(r.yaw == yaw and r.pos.y > 0.0, "the jumping thumb jumps and, resting, turns nothing")
	drag(8, jump + Vector2(-20, 0), wrong)
	drag(8, jump + Vector2(-70, 0), wrong)
	await ticks(2)
	ok(absf(r.yaw - yaw - 50.0 * t.TURN) < 0.002, "dragged on purpose it turns the head as the striking one does (%.3f)" % (r.yaw - yaw))
	finger(8, jump, false)
	await ticks(40)

func cancelled() -> void:
	var r: RefCounted = main.rules
	var t: Control = main.touch
	to_corn()
	finger(0, Vector2(200, 500), true)
	drag(0, Vector2(200, 420), Vector2(0, -80))
	finger(1, middle(t._hand), true)
	await ticks(3)
	finger(0, Vector2(200, 420), false, true)
	finger(1, middle(t._hand), false, true)
	await ticks(2)
	ok(t.move == Vector2.ZERO and not t.harvest and t._job.is_empty(), "a touch the system takes away ends like any other")
	finger(0, Vector2(200, 500), true)
	drag(0, Vector2(200, 420), Vector2(0, -80))
	finger(1, middle(t._hand), true)
	await ticks(3)
	finger(2, middle(t._stop), true)
	await ticks(2)
	var at: int = r.tick
	ok(main.paused and main.sheet.visible and t._job.is_empty() and not t.harvest, "the pause button pauses and lets every finger go")
	drag(0, Vector2(200, 300), Vector2(0, -80))
	drag(1, Vector2(700, 300), Vector2(-200, 0))
	await ticks(20)
	ok(r.tick == at and t.move == Vector2.ZERO and t._turned == Vector2.ZERO, "no tick passes, and fingers still on the glass gather nothing")
	for i in 3:
		finger(i, Vector2.ZERO, false)
	main.sheet.go_on.emit()
	await ticks(5)
	ok(not main.paused and r.tick > at and t.move == Vector2.ZERO, "it goes on, standing still")
	finger(0, Vector2(200, 500), true)
	drag(0, Vector2(200, 420), Vector2(0, -80))
	await ticks(2)
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await ticks(2)
	ok(t.move == Vector2.ZERO, "a phone that is put away forgets the fingers")
	finger(0, Vector2.ZERO, false)

func upright() -> void:
	var t: Control = main.touch
	for size: Vector2i in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = size
		await ticks(3)
		var room := Rect2(Vector2.ZERO, t.size)
		var all: Array = [t._hand, t._jump, t._stop, t._wide, t._base, main.hud.upgrade]
		var inside: bool = all.all(func(c: Control) -> bool: return room.encloses(c.get_rect()))
		var apart := true
		for a in all.size():
			for b in a:
				apart = apart and middle(all[a]).distance_to(middle(all[b])) > (all[a].size.x + all[b].size.x) * 0.5
		var thumb: float = t._hand.size.x * root.get_final_transform().get_scale().x
		ok(inside and apart and thumb > 70.0, "%s: every button is on the glass, none on another, and the striking one is %d px wide" % [size, thumb])
		# Step 16: what the field gives is under the count, in both languages, cut or not, and on nothing else
		var r: RefCounted = main.rules
		var k: int = r.field.starter()
		var was: Vector3 = r.pos
		var over := ""
		for lang: String in ["en", "ko"]:
			for cut: bool in [false, true]:
				main.Words.lang = lang
				r.field.cut[k] = 100 if cut else 0
				r.pos = Vector3(r.field.clusters[k]["x"], 0, r.field.clusters[k]["z"])      # in it: that is the field one is in, whatever was cut there before
				r.going = Vector2.ZERO
				if main.paused:
					main.set_paused(false)
				await ticks(2)
				await process_frame
				await process_frame
				var box: Rect2 = main.hud.bonuses.here_box
				var block: Rect2 = main.hud.field_box.get_rect()
				var count: Rect2 = Rect2(block.position + main.hud.field_text.get_parent().position, main.hud.field_text.get_parent().size)
				var others: Array = [t._stop.get_rect(), t._wide.get_rect(), main.hud.upgrade.get_rect(), main.hud.bags.get_rect(), main.hud.bar.get_rect(), t._base.get_rect(), t._hand.get_rect(), t._jump.get_rect()]
				if box.size.x < 100.0 or absf(box.position.x - count.position.x) > 1.0 or box.position.y < count.end.y - 6.0 or box.position.y > count.end.y + 12.0 or not block.encloses(box) or not room.encloses(box) or others.any(func(o: Rect2) -> bool: return o.intersects(box)):
					over += " %s %s %s" % [lang, "cut" if cut else "standing", box]
		r.field.cut[k] = 0
		r.pos = was
		ok(over == "", "%s: what the field gives is written right under the count and touches nothing else%s" % [size, over])
	root.size = Vector2i(1280, 720)
	await ticks(3)

func keyboard() -> void:
	var r: RefCounted = main.rules
	to_corn()
	r.pos.z += 3.0
	key(KEY_W, true)
	key(KEY_J, true)
	await ticks(30)
	key(KEY_W, false)
	key(KEY_J, false)
	ok(r.going.length() > 3.0 and absf(r.yaw - deg_to_rad(130.0) * 0.5) < 0.1, "W walks and J turns, 65 degrees in half a second")
	await ticks(20)
	var s: RefCounted = main.settings
	s.bind("harvest", KEY_E)
	main.sheet.changed.emit()
	to_corn()
	var before := blows()
	key(KEY_F, true)
	await ticks(3)
	key(KEY_F, false)
	ok(blows() == before, "a key that was given up does nothing")
	key(KEY_E, true)
	await ticks(3)
	key(KEY_E, false)
	ok(blows() == before + 1, "the new one strikes")
	s.bind("harvest", KEY_W)
	ok(s.keys["harvest"] == KEY_W and s.keys["move_forward"] == KEY_E, "a key that was in use changes places: none does two things")
	s.bind("jump", KEY_UP)
	s.bind("jump", KEY_ESCAPE)
	ok(s.keys["jump"] == KEY_SPACE, "the arrows and Escape cannot be given away")
	s.keys = s.KEYS.duplicate()
	s.swapped = true
	s.look = 2.0
	main.sheet.changed.emit()
	to_corn()
	r.pos.z += 3.0
	var z: float = r.pos.z
	key(KEY_W, true)
	key(KEY_A, true)
	await ticks(20)
	key(KEY_W, false)
	key(KEY_A, false)
	ok(r.pitch > 0.3 and r.yaw > 0.3 and r.pos.z == z, "changed over, W and A turn the head and do not walk")
	r.yaw = 0.0
	key(KEY_UP, true)
	await ticks(20)
	key(KEY_UP, false)
	ok(r.pos.z < z - 0.5 and r.yaw == 0.0, "and the arrow walks")
	var used := {}
	var twice := 0
	for a in s.KEYS:
		for e in InputMap.action_get_events(a):
			twice += 1 if used.has(e.physical_keycode) else 0
			used[e.physical_keycode] = true
	ok(twice == 0, "no key is in two actions")
	var again: RefCounted = main.Settings.new()
	again.read()
	ok(again.swapped and again.look == 2.0 and again.keys == s.keys, "the player's own settings are there the next time")
	main.new_game(true)
	again = main.Settings.new()
	again.read()
	ok(again.swapped, "also after a new game")
	s.swapped = false
	s.look = 1.0
	main.sheet.changed.emit()
	# the pause screen's own keys
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(2)
	ok(main.paused, "Escape pauses")
	main.sheet._ask("jump")
	key(KEY_G, true)
	key(KEY_G, false)
	await ticks(2)
	ok(s.keys["jump"] == KEY_G and main.paused, "a key is chosen on the pause screen by pressing it")
	main.sheet._ask("jump")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(2)
	ok(s.keys["jump"] == KEY_G and main.paused and main.sheet.asks == "", "Escape there only gives up choosing")
	s.keys = s.KEYS.duplicate()
	main.sheet.changed.emit()
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(2)
	ok(not main.paused, "and Escape goes on")
	# Android's Back. A third one would end the game: tests/android.sh does that on a phone
	main._press("upgrades")
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok(main.page == "" and not main.paused, "Back on the upgrade page closes the page and nothing else")
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok(main.paused and not quit_on_go_back, "Back in the field pauses, and the engine does not end the game by itself")
	main._go_on()

var stood: Variant = null

## Step 37 (#270): Shift, held, runs; and it is let go by whatever takes the hands from the world.
func running() -> void:
	var r: RefCounted = main.rules
	main.settings.keys = main.settings.KEYS.duplicate()
	main.sheet.changed.emit()
	main._go_on()
	stood = r.field.hp.duplicate()
	for id: int in r.field.hp.size():
		r.field.hp[id] = 0                             # FIXTURE: open ground, until far_out() is over
	var yaw: float = r.yaw
	var start := func() -> void:
		r.pos = Vector3(0.4, 0, 2.0)
		r.going = Vector2.ZERO
	start.call()
	key(KEY_W, true)
	await ticks(12)
	ok(absf(r.going.length() - 4.6) < 0.05 and not r.runs, "W walks: %.2f m/s" % r.going.length())
	start.call()
	key(KEY_SHIFT, true)
	await ticks(12)
	ok(absf(r.going.length() - 6.9) < 0.05 and r.runs, "Shift, and it runs: %.2f" % r.going.length())
	start.call()
	key(KEY_SHIFT, false)
	await ticks(12)
	ok(absf(r.going.length() - 4.6) < 0.05 and not r.runs, "Shift is let go, and it walks: %.2f" % r.going.length())
	start.call()
	key(KEY_SHIFT, true)
	key(KEY_SPACE, true)
	key(KEY_F, true)
	await ticks(6)
	ok(r.runs and r.pos.y > 0.2 and r.holding, "running, jumping and striking at once")
	key(KEY_SPACE, false)
	key(KEY_F, false)
	await ticks(60)
	for what: String in ["a page", "the pause", "another window"]:
		start.call()
		key(KEY_SHIFT, false)
		key(KEY_SHIFT, true)
		await ticks(4)
		var ran: bool = r.runs
		match what:
			"a page":
				main._press("upgrades")
				await ticks(4)
				ok(ran and not r.runs and r.going.length() < 0.8, "the page of upgrades is open: nobody runs")
				main._go_on()
			"the pause":
				main.set_paused(true)
				await ticks(4)
				main._go_on()
			"another window":
				main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		start.call()
		await ticks(8)
		ok(ran and not r.runs and r.going.length() < 4.65, "after %s with Shift still down: it walks until Shift is pressed anew" % what)
	start.call()
	key(KEY_SHIFT, false)
	key(KEY_SHIFT, true)
	await ticks(4)
	ok(r.runs, "pressed anew, it runs")
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await ticks(10)
	ok(r.going == Vector2.ZERO and r.yaw == yaw, "all let go: it stands, and looks where it looked")
	main.settings.bind("sprint", KEY_C)
	main.sheet.changed.emit()
	start.call()
	key(KEY_C, true)
	key(KEY_W, true)
	await ticks(4)
	ok(r.runs and main.sheet._keys.has("sprint"), "another key can be given to it, on the page of keys")
	key(KEY_C, false)
	key(KEY_W, false)
	main.settings.keys = main.settings.KEYS.duplicate()
	main.sheet.changed.emit()
	await ticks(4)

## The walking thumb far outside its ring runs. It never turns the head, and the other thumb does all that it did.
func far_out() -> void:
	var r: RefCounted = main.rules
	var t: Control = main.touch
	var stick := Vector2(260, 480)
	var up := func(rings: float) -> Vector2: return stick + Vector2(0, -t.REACH * rings)
	r.pos = Vector3(0.4, 0, 2.6)
	var yaw: float = r.yaw
	var pitch: float = r.pitch
	var at := stick
	finger(0, stick, true)
	var says := []
	for rings: float in [0.5, 1.0, 1.4, 1.55, 1.4, 1.25, 1.15, 1.4, 1.6]:
		drag(0, up.call(rings), (up.call(rings) as Vector2) - at)
		at = up.call(rings)
		await ticks(1)
		says.append(r.runs)
	ok(says == [false, false, false, true, true, true, false, false, true], "out over the ring it runs, and walks again only when it is well back: %s" % [says])
	var half: float = 0.0
	drag(0, up.call(0.5), Vector2.ZERO)
	await ticks(1)
	half = t.move.y
	ok(half > 0.3 and half < 0.6 and not t.runs, "half out it is as fine as it was: %.2f" % half)
	# trembling at the edge
	var changes := 0
	var last := false
	for i in 40:
		drag(0, up.call(1.5 + 0.08 * (i % 2) - 0.04), Vector2.ZERO)
		await ticks(1)
		changes += int(t.runs != last)
		last = t.runs
	ok(changes == 1, "a thumb that trembles at the edge starts to run once: %d" % changes)
	ok(t._knob.position.distance_to(up.call(t.OUT) - t._knob.size * 0.5) < 1.0 and t._base.modulate.b < 0.8, "the knob stands outside its ring, and both are gold")
	# the other thumb strikes, jumps and turns meanwhile
	r.pos = Vector3(0.4, 0, 2.6)
	finger(1, middle(t._hand), true)
	finger(2, middle(t._jump), true)
	await ticks(6)
	ok(r.runs and r.holding and r.pos.y > 0.2 and r.yaw == yaw and r.pitch == pitch, "running, striking and jumping with three fingers: the head stays")
	finger(1, middle(t._hand), false)
	finger(2, middle(t._jump), false)
	var look := Vector2(900, 200)
	finger(3, look, true)
	for i in 10:
		drag(0, (up.call(1.6) as Vector2) + Vector2(i * 9, 0), Vector2(-500, 40))
		drag(3, look + Vector2(-10 * (i + 1), 0), Vector2(500, -40))
		await ticks(1)
	ok(absf(r.yaw - yaw - 100.0 * t.TURN) < 0.002 and r.pitch == pitch and t.runs, "the right one turns the head by its own way only (%.3f), the left one by nothing" % (r.yaw - yaw))
	finger(3, look, false)
	finger(0, up.call(1.6), false)
	await ticks(12)
	ok(not t.runs and not r.runs and r.going == Vector2.ZERO and t._base.modulate == Color(1, 1, 1, 0.45), "the thumb leaves: nothing runs, and the stick is white")
	for how: String in ["canceled", "the pause", "put away"]:
		finger(0, stick, true)
		drag(0, up.call(1.7), Vector2.ZERO)
		await ticks(2)
		var ran: bool = t.runs
		match how:
			"canceled":
				finger(0, up.call(1.7), false, true)
			"the pause":
				main.set_paused(true)
				await ticks(2)
				main._go_on()
			"put away":
				main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		await ticks(3)
		ok(ran and not t.runs and t.move == Vector2.ZERO and not r.runs, "%s: the run is over" % how)
		finger(0, stick, false)
	finger(0, stick, true)
	await ticks(1)
	ok(not t.runs, "and the next touch begins at a walk")
	finger(0, stick, false)
	r.field.hp = stood

func pointer() -> void:
	var r: RefCounted = main.rules
	to_corn()
	var before := blows()
	mouse(true)
	await ticks(62)
	ok(blows() - before == 2, "the mouse button held strikes twice in a second and a tick")
	ok(not main.touch.visible, "and the thumbs' buttons are gone")
	main.set_paused(true)
	await ticks(1)
	mouse(false)
	main.set_paused(false)
	await ticks(1)
	before = blows()
	r.ready_at = 0
	await ticks(30)
	ok(blows() == before, "a button that was down when the game paused does not strike after it")
	main.set_paused(true)
	await ticks(1)
	mouse(true, Vector2(640, 700))
	await ticks(1)
	mouse(false, Vector2(640, 700))
	await ticks(2)
	ok(main.paused and blows() == before, "a click beside the pause screen's buttons does nothing to the world")
	main.set_paused(false)
