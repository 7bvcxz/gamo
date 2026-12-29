extends "res://tests/test_controls.gd"
## Step 23 (#256): no game is played upright on a phone. A phone that is held upright shows the game on its side, a quarter turned, from the title on,
## and no finger has to ask for it. Everything is laid out as on a glass that lies; a finger is where it is on the picture as the player sees it, once;
## the eye sees what it sees on a lying glass. A window on a desk that is higher than wide keeps its own upright layout.
## The same gestures are made on a glass that is held upright and on one that lies, and what the game makes of them is compared.
const Save := preload("res://src/save.gd")
const UP := Vector2i(585, 1266)
const LYING := Vector2i(1266, 585)

func open(size: Vector2i, held: int, title := false) -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	root.size = size
	await process_frame
	main = load("res://scenes/main.tscn").instantiate()
	main.held_upright = held               # FIXTURE: as a phone's browser would say (1), or a desk's (0)
	main.title_first = title               # FIXTURE where false: this is not about the title
	main.luck_seed = 7
	root.add_child(main)
	main.Words.lang = "en"
	await ticks(4)

## A place of the picture as the player sees it, as a place of the screen.
func on(p: Vector2) -> Vector2:
	return main.over.transform * p

func by(v: Vector2) -> Vector2:
	return main.over.transform.basis_xform(v)

func wipe() -> void:
	for f: String in DirAccess.get_files_at("user://"):
		if f.begins_with("quadrillion-corn-3d_") and not f.contains("settings"):
			DirAccess.remove_absolute("user://" + f)

## Two thumbs and a third finger, said in places of the picture: what the game makes of them.
func gestures() -> Dictionary:
	var r: RefCounted = main.rules
	var t: Control = main.touch
	var out := {}
	var stick: Vector2 = middle(t._base)
	finger(0, on(stick), true)
	await ticks(2)
	drag(0, on(stick + Vector2(0, -90)), by(Vector2(0, -90)))
	await ticks(20)
	out["move"] = t.move.snapped(Vector2(0.01, 0.01))
	out["walked_north"] = snappedf(float(r.data["spawn"]["z"]) - r.pos.z, 0.05)
	out["walked_east"] = snappedf(r.pos.x - float(r.data["spawn"]["x"]), 0.05)
	var free := Vector2(main.glass.size.x * 0.6, main.glass.size.y * 0.3)
	var yaw0: float = r.yaw
	var pitch0: float = r.pitch
	finger(1, on(free), true)
	await ticks(2)
	for i in 10:
		drag(1, on(free + Vector2(-10.0 * (i + 1), 0)), by(Vector2(-10, 0)))
		await ticks(1)
	await ticks(3)
	out["yaw_for_100_to_the_left"] = snappedf(wrapf(r.yaw - yaw0, -PI, PI), 0.001)
	out["pitch_meanwhile"] = snappedf(r.pitch - pitch0, 0.001)
	for i in 5:
		drag(1, on(free + Vector2(-100, -10.0 * (i + 1))), by(Vector2(0, -10)))
		await ticks(1)
	await ticks(3)
	out["pitch_for_50_up"] = snappedf(r.pitch - pitch0, 0.001)
	finger(1, on(free + Vector2(-100, -50)), false)
	finger(2, on(middle(t._hand)), true)
	await ticks(3)
	out["strikes"] = t.strikes()
	out["jobs"] = ",".join(t._job.values())
	finger(2, on(middle(t._hand)), false)
	finger(0, on(stick + Vector2(0, -90)), false)
	await ticks(2)
	out["left"] = t._job.is_empty() and t.move == Vector2.ZERO
	return out

func run() -> void:
	wipe()
	await open(UP, 1)
	var r: RefCounted = main.rules
	var g: Vector2 = main.glass.size
	ok(main.sideways and main.view.sideways and absf(g.x - 720.0 * 1266.0 / 585.0) < 1.0 and g.y == 720.0, "a phone held upright (585 by 1266): the game is on its side, and its glass is the lying one's (%s)" % g)
	ok(main.over.transform.is_equal_approx(Transform2D(PI * 0.5, Vector2(720, 0))), "all that lies over the world is turned a quarter about the screen's upper right corner")
	ok([main.hud, main.touch, main.title, main.sheet, main.tree].all(func(c: Control) -> bool: return c.size.is_equal_approx(g)), "the HUD, the thumbs' buttons, the title, the pause screen and the tree are all as large as that glass")
	ok(root.get_camera_3d() == main.view.lens and main.view.lens.keep_aspect == Camera3D.KEEP_WIDTH and main.view.lens.fov == 74.0 and not main.view._upright, "the world is seen through the rolled eye, as wide as on a lying glass (74 degrees of its height)")
	await ticks(3)
	var eye: Vector3 = main.view.camera.global_position
	var ahead: Vector3 = -main.view.camera.global_transform.basis.z
	var up_of: Vector3 = main.view.camera.global_transform.basis.y
	var right_of: Vector3 = main.view.camera.global_transform.basis.x
	var mid: Vector2 = main.view.on_glass(eye + ahead * 6.0)
	var above: Vector2 = main.view.on_glass(eye + ahead * 6.0 + up_of)
	var beside: Vector2 = main.view.on_glass(eye + ahead * 6.0 + right_of)
	ok(mid.distance_to(g * 0.5) < 2.0 and above.y < mid.y - 40.0 and absf(above.x - mid.x) < 2.0 and beside.x > mid.x + 40.0 and absf(beside.y - mid.y) < 2.0, "what is straight ahead is in the middle of the picture, what is above it above, what is to the right to the right (%s %s %s)" % [mid, above, beside])
	var held := await gestures()
	ok(held["move"] == Vector2(0, 1) and float(held["walked_north"]) > 0.5 and absf(float(held["walked_east"])) < 0.06, "the left thumb pushes the stick up on the picture: forward, and not to a side (%s)" % [held])
	ok(absf(float(held["yaw_for_100_to_the_left"])) > 0.2 and absf(float(held["pitch_meanwhile"])) < 0.002 and absf(float(held["pitch_for_50_up"])) > 0.08, "the right thumb dragged along the picture turns the head, and dragged up it, raises it")
	ok(bool(held["strikes"]) and String(held["jobs"]).contains("harvest") and bool(held["left"]), "a finger on the striking button strikes, and when all have left nothing is held")
	var was := {"tick": r.tick, "harvested": r.harvested, "yaw": r.yaw, "pos": r.pos}
	# the glass is turned while a thumb is down
	var stick: Vector2 = middle(main.touch._base)
	finger(0, on(stick), true)
	await ticks(1)
	drag(0, on(stick + Vector2(0, -90)), by(Vector2(0, -90)))
	await ticks(3)
	ok(main.touch.move.y > 0.9, "a thumb is on the stick")
	root.size = LYING
	await ticks(3)
	ok(not main.sideways and main.over.transform == Transform2D.IDENTITY and root.get_camera_3d() == main.view.camera and main.glass.size.is_equal_approx(g), "the phone is laid down: nothing is turned any more, the eye is the eye, and the glass is as large as it was")
	ok(main.touch._job.is_empty() and main.touch.move == Vector2.ZERO and not main.touch.strikes(), "the thumb that was down when it turned holds nothing: where it was is no place of the new picture")
	var turn: float = r.yaw
	await ticks(20)
	ok(r.yaw == turn and r.tick > int(was["tick"]) and r.harvested == int(was["harvested"]) and not main.paused and not main.titled, "the head stands, time goes on, nothing is begun anew and nothing is paused by it")
	finger(0, stick + Vector2(0, -90), false)
	await ticks(2)
	root.size = UP
	await ticks(3)
	ok(main.sideways and main.over.transform.is_equal_approx(Transform2D(PI * 0.5, Vector2(720, 0))) and root.get_camera_3d() == main.view.lens, "held upright again: on its side again, turned once and not twice")
	# the same gestures on a glass that lies
	await open(LYING, 1)
	ok(not main.sideways and main.glass.size.is_equal_approx(g) and main.over.transform == Transform2D.IDENTITY, "the same phone lying (1266 by 585): nothing is turned, and the glass is the same")
	await ticks(3)
	var lying := await gestures()
	ok(lying == held, "the same gestures, said in places of the picture, do the same on both: walking, turning, raising the head, striking (held %s, lying %s)" % [held, lying])
	# the title, by fingers on the turned glass
	wipe()
	await open(UP, 1, true)
	var t: Control = main.title
	ok(main.titled and main.sideways and t.size.is_equal_approx(g) and t.state == "menu", "opened held upright: the title is on its side from the first frame")
	var b: Button = t.buttons["new_game"]
	finger(5, on(b.position + b.size * 0.5), true)
	await ticks(2)
	finger(5, on(b.position + b.size * 0.5), false)
	await ticks(3)
	ok(t.state == "new" and t.cards[0].size.x < t.cards[0].size.y * 1.6, "a finger where New Game is seen opens the three saves, side by side as on a lying glass")
	var c: Button = t.cards[1]
	finger(5, on(c.position + c.size * 0.5), true)
	await ticks(2)
	finger(5, on(c.position + c.size * 0.5), false)
	await ticks(4)
	ok(not main.titled and main.slot == 2 and main.touch.visible and main.sideways, "a finger where the second save is seen begins a farm in the second, with the thumbs' buttons, still on its side")
	main.set_paused(true)
	await ticks(2)
	ok(main.sheet.visible and main.sheet.size.is_equal_approx(g) and main.sheet._out.is_visible_in_tree(), "the pause screen, with its door to the title, is laid over the same glass")
	main.set_paused(false)
	wipe()
	# a window on a desk that is higher than wide
	await open(UP, 0)
	await ticks(3)
	ok(not main.sideways and main.over.transform == Transform2D.IDENTITY and main.glass.size.y > main.glass.size.x and main.view._upright and root.get_camera_3d() == main.view.camera, "a desk's window that is higher than wide is not a phone: it keeps its upright layout, and nothing is turned")
	main.queue_free()
	root.size = Vector2i(1280, 720)
	wipe()
	await create_timer(0.3).timeout
	print("%s sideways (%d checks)" % ["PASS" if failures == 0 and checks >= 19 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 19 else 99)
