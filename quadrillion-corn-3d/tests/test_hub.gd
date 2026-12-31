extends "res://tests/test_controls.gd"
## Step 04 in the real scene: the machine while the game stands, the upgrade button, and that all sounds together never clip.
func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	await standing()
	await button()
	await sounds()
	main.queue_free()
	await create_timer(0.4).timeout               # the audio thread lets go of what it played in its next mix
	print("%s hub (%d checks)" % ["PASS" if failures == 0 and checks >= 17 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 17 else 99)

func at(id: String) -> void:
	var r: RefCounted = main.rules
	r.pos = Vector3(r.data[id]["x"], 0.0, r.data[id]["z"] + r.data[id]["half_z"] + 0.6)
	r.going = Vector2.ZERO

func standing() -> void:
	var r: RefCounted = main.rules
	at("machine")
	r.corn = 20
	await ticks(60)
	var left: int = r.popping_until - r.tick
	main.set_paused(true)
	await ticks(200)
	ok(r.popping_until - r.tick == left and r.made == 0, "two hundred ticks of pause are none for the machine")
	main.set_paused(false)
	while r.popcorn == 0 and r.tick < 2000:
		await physics_frame
	ok(r.popping_until - r.tick == 180 and r.popcorn == 1, "then the batch ends and the next begins")
	ok(main.hud.machine_box.visible and main.hud.popcorn_box.visible, "the machine and the popcorn are shown")
	at("stall")
	await ticks(2)
	ok(r.cents == 1000 and main.hud.gain.visible and main.hud.gain.text == "+$10", "a sale is shown beside the money: %s" % main.hud.gain.text)
	await ticks(100)
	ok(main.hud.cash.text == "$10" and not main.hud.gain.visible, "and then the money is what it is: %s" % main.hud.cash.text)

func button() -> void:
	var r: RefCounted = main.rules
	to_corn()
	var up: Control = main.hud.upgrade
	ok(up.get_global_rect().position.y >= main.hud.cash.get_global_rect().end.y - 14.0 and up.get_global_rect().end.x <= root.get_visible_rect().size.x, "the upgrade button is under the money, on the screen")
	var before := blows()
	var yaw: float = r.yaw
	var there := up.get_global_rect().get_center()
	var heard := [0]
	(up as Button).pressed.connect(func() -> void: heard[0] += 1)
	(up as Button).button_down.connect(func() -> void: heard[0] += 1)
	finger(0, there, true)
	await ticks(3)
	ok(main.page == "", "a finger that lands on it opens nothing yet")
	finger(0, there, false)
	await ticks(3)
	ok(main.page == "upgrades" and main.tree.visible and not main.sheet.visible and not main.paused, "when it leaves the tree is open and the world goes on")
	ok(heard[0] == 0, "it was opened once: the mouse the engine makes of a finger is not heard as well")
	ok(blows() == before and r.yaw == yaw, "the finger struck nothing and turned nothing")
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	await ticks(3)
	ok(main.page == "" and not main.tree.visible, "its key closes it")
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	await ticks(3)
	ok(main.tree.visible, "and opens it")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	ok(not main.paused and not main.tree.visible and not main.sheet.visible, "Escape closes it too, and leaves no pause screen")
	finger(0, there, true)
	await ticks(1)
	drag(0, there + Vector2(-300, 200), Vector2(-300, 200))
	await ticks(1)
	finger(0, there + Vector2(-300, 200), false)
	await ticks(3)
	ok(main.page == "", "a finger that slides off it changes its mind")

func sounds() -> void:
	var s: Node = main.sound
	s.played.clear()
	var worst := 0.0
	for i in 240:                                 # far more at once than any play: four of everything on every second tick
		if i % 2 == 0:
			for k: String in s.HEARD:
				for n in 4:
					s.play(s.HEARD[k][0][n % s.HEARD[k][0].size()], float(s.HEARD[k][1]))
		worst = maxf(worst, s.peak())
		await physics_frame
	ok(worst > 0.5 and worst <= s.MOST + 0.0001, "everything at once reaches %.3f of full scale and never more than %.2f" % [worst, s.MOST])
	s.gain = 0.0
	var was: Dictionary = s.played.duplicate()
	s.play("sale", 0.5)
	ok(s.played == was, "turned off, nothing is played")
	s.gain = 1.0
	await ticks(90)
	s.played.clear()
	var r: RefCounted = main.rules
	at("machine")
	r.corn = 10
	await ticks(200)
	at("stall")
	await ticks(90)                               # (what is heard of it is heard as it is seen to come: #281)
	ok(["feed_1", "done", "coin", "sale"].all(func(id: String) -> bool: return s.played.has(id)) and ["pop_1", "pop_2", "pop_3", "pop_4"].any(func(id: String) -> bool: return s.played.has(id)), "a batch and its sale are heard: %s" % [s.played])
