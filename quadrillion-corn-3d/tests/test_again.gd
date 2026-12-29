extends "res://tests/test_controls.gd"
## A new farm from the pause page: only by holding the seedling down for three seconds, and the old farm is still there beside it.
const Save := preload("res://src/save.gd")

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await ticks(3)
	var r: RefCounted = main.rules
	r.cents = 777
	r.corn = 5
	main.set_qa(true)
	main.rules.cents = 55
	main.set_qa(false)
	var other := Save._text(Save.slot_path(1, true))
	main.save()
	main.set_paused(true)
	await ticks(3)
	var again: Button = main.sheet._again
	var at: Vector2 = root.get_final_transform() * again.get_global_rect().get_center()
	ok(again.is_visible_in_tree() and again.size.x >= 60.0, "the seedling is on the pause page")
	for size: Vector2i in [Vector2i(585, 1266), Vector2i(720, 1280), Vector2i(1280, 720)]:
		root.size = size
		await ticks(3)
		var glass := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		main.sheet._qa.visible = true                         # the widest the row can be
		await ticks(2)
		var row := true
		for c: Control in (again.get_parent() as Control).get_children():
			row = row and glass.encloses(c.get_global_rect().grow(12.0))
		ok(row, "everything in its row is on the glass at %s, and the ring round it" % size)
	at = root.get_final_transform() * again.get_global_rect().get_center()
	mouse(true, at)
	await ticks(4)
	mouse(false, at)
	await ticks(4)
	ok(main.paused and r.cents == 777, "a click does nothing")
	mouse(true, at)
	await seconds(2.4)
	ok(main.sheet._held > 2.0 and r.cents == 777, "nor does holding it for two seconds and a half")
	mouse(false, at)
	await seconds(0.3)
	ok(main.sheet._held == 0.0, "and what was held is forgotten")
	mouse(true, at)
	await seconds(1.0)
	ok(r.cents == 777, "so another second is not the rest of the three")
	main.save()
	var was := Save._text(Save.slot_path(1))
	await seconds(2.4)
	ok(main.rules.cents == 0 and main.rules.corn == 0 and main.rules.tick < 200 and not main.paused, "three seconds begin the farm anew")
	await seconds(3.5)
	ok(main.rules.tick > 100, "once, and not again while it is still held")
	mouse(false, at)
	var when := RegEx.create_from_string("\"at\":\\d+,")      # it was saved once more on the way out, seconds later: the farm in it is the same
	ok(when.sub(Save._text(Save._kept(Save.slot_path(1), 1)), "") == when.sub(was, "") and was != "", "the old farm is kept beside the new one")
	ok(Save._text(Save.slot_path(1, true)) == other, "and the QA run is as it was")
	main.queue_free()
	await process_frame
	print("%s again (%d checks)" % ["PASS" if failures == 0 else "FAILED", checks])
	quit(mini(failures, 100))

func seconds(s: float) -> void:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < s * 1000.0:
		await process_frame
