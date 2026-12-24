extends SceneTree

## Two things about the panel over the game (#230): a slider can be taken hold of only where it is drawn, and the list of saves reads the
## disk when it is opened, not when it is painted.

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := load("res://scenes/Main.tscn").instantiate() as Node2D
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var ui: float = main.ui_scale
	var world: float = main.game_scale
	main.clear_save()
	main._start_run(4101)
	main.finish_tutorial()
	main.state = main.State.PLAY
	main.open_settings()
	_the_sliders(main)
	_the_slots(main)
	main.clear_save()
	main.set_ui_scale(ui)
	main.set_game_scale(world)
	print("PASS test_settings_and_slots" if failures == 0 else "FAIL test_settings_and_slots (%d)" % failures)
	preload("res://tests/helpers/quiet_exit.gd").leave(self, failures)

func _tab(main: Node2D, kind: int) -> void:
	main.hud.settings_tab = kind
	main.hud._layout()

func _the_sliders(main: Node2D) -> void:
	var hud = main.hud
	_tab(main, hud.TAB_GAME)
	var places: Array[Vector2] = []
	for index in 2:
		var track: Rect2 = hud.slider_track_rects[index]
		_assert(track.size.x > 0.0 and hud.slider_at(track.get_center()) == index, "slider %d is there on its own tab" % index)
		places.append(track.position + Vector2(track.size.x * 0.9, track.size.y * 0.5))
	for kind: int in hud.settings_tabs():
		if kind == hud.TAB_GAME:
			continue
		_tab(main, kind)
		for at: Vector2 in places:
			_assert(hud.slider_at(at) == -1, "on tab %d there is no slider under its old place" % kind)
	# As a click: on the keyboard's picture.
	_tab(main, hud.TAB_GUIDE)
	var before: Array = [main.ui_scale, main.game_scale]
	for at: Vector2 in places:
		main.touch_hud(hud.get_global_transform() * at)
	_assert([main.ui_scale, main.game_scale] == before, "a click on the guide changes no size (%s)" % str([main.ui_scale, main.game_scale]))
	# Held while the tab changes: let go of, not thrown to the end of a track that is not there.
	main.open_settings()
	_tab(main, hud.TAB_GAME)
	before = [main.ui_scale, main.game_scale]
	hud.begin_slider_drag(0)
	_tab(main, hud.TAB_GUIDE)
	main.touch_hud_drag(hud.get_global_transform() * places[0])
	_assert([main.ui_scale, main.game_scale] == before and hud.dragging_slider == -1, "a drag ends with its tab")

func _the_slots(main: Node2D) -> void:
	_assert(main.save_game(false, 3), "slot 3 is written")
	main.settings_load()
	_assert(bool(main.slot_list[3]["exists"]) and not bool(main.slot_list[4]["exists"]), "the list opens with what the disk holds")
	# What is drawn is the list, so a file that goes while it is open is still on it.
	DirAccess.remove_absolute(main.slot_path(3))
	_assert(bool(main.slot_list[3]["exists"]), "and is not read again while it is open")
	_assert(not FileAccess.get_file_as_string("res://scripts/HUD.gd").contains("slot_cards()"), "the HUD does not ask the disk")
	main.settings_load()
	_assert(not bool(main.slot_list[3]["exists"]), "opened again it is")
	main.close_slot_picker()
	main.settings_save()
	main.confirm_slot(4)
	_assert(bool(main.slot_list[4]["exists"]), "a save into the open list shows on it")
	main.close_slot_picker()

func _assert(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
	else:
		failures += 1
		print("  FAIL %s" % label)
