extends SceneTree

## The two doors into a run -- a new game and a save read back -- lead to the same place whatever was going on before (#230).
##
## Three defects had one shape: something of the last run was still there in the next. The hut's keys stayed on when a save was loaded from
## inside it (B, 2, R, X and Z all dead under an open sky); the hidden route stayed on, so the same seed made another world; the pause before
## the second mission had already run out. Each was a variable that one door cleared and the other did not, or that neither did.
##
## So this does not test the three. It puts every plain variable of the game, the world and the player out of place, goes through a door, and
## compares them all with a game that has only just been started. A variable added tomorrow and forgotten at either door fails here by name;
## one that is meant to stay says why in STAYS.

const SEED := 4101
const SLOT := 7

## What is meant to outlive a run, and why.
const STAYS := {
	"Main:ui_scale": "a setting", "Main:game_scale": "a setting", "Main:view_scale": "easing towards that setting",
	"Main:state": "which screen: whoever opened the door says", "Main:state_before_settings": "which screen the settings lie over",
	"Main:resumed": "whether the title offers 이어하기", "Main:title_index": "the title's cursor", "Main:speed_index": "a debug key's speed",
	"Main:cutscene_panel": "the opening, set by whoever shows it", "Main:cutscene_time": "the opening", "Main:cutscene_cued": "the opening",
	"Main:map_zoom": "how near she likes her map", "Player:touch_direction": "where the thumb on the pad is", "Player:touch_sprint": "the thumb",
	"Main:build_seen": "which rows the player has read in this sitting", "Main:new_in_menu": "the same, for the list that was last opened",
	"Player:animation_time": "the clock her breathing is drawn from: it only runs",
	"Main:migration_report": "what the last load moved, for the tests",
}

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var first: Node2D = await _game()
	first.clear_save()
	first._start_run(SEED)
	first.finish_tutorial()
	first.sim.stones_in = 3
	_assert(first.save_game(false, SLOT), "a run is saved")
	await _gone(first)

	for door in ["load", "new"]:
		var fresh: Node2D = await _game()
		_through(fresh, door)
		var want: Dictionary = _all(fresh)
		await _gone(fresh)

		var used: Node2D = await _game()
		used._start_run(99)
		used.finish_tutorial()
		var moved: int = _out_of_place(used)
		_through(used, door)
		var got: Dictionary = _all(used)
		_assert(moved > 120, "%s: %d variables were put out of place" % [door, moved])
		var left: Array[String] = []
		for id: String in want:
			if got.get(id) != want[id] and not STAYS.has(id):
				left.append("%s is %s, not %s" % [id, str(got.get(id)).left(60), str(want[id]).left(60)])
		_assert(left.is_empty(), "%s: nothing of the run before is left%s" % [door, "" if left.is_empty() else ": " + "; ".join(left)])
		await _gone(used)
	await _test_the_hut()
	await _test_the_crew()
	await _test_the_village()
	var last: Node2D = await _game()
	last.clear_save()
	print("PASS test_into_a_run" if failures == 0 else "FAIL test_into_a_run (%d)" % failures)
	preload("res://tests/helpers/quiet_exit.gd").leave(self, failures)

## The one a player met: a save loaded from inside the hut, and then the build list's key under the open sky.
func _test_the_hut() -> void:
	var main: Node2D = await _game()
	main._start_run(SEED)
	main.finish_tutorial()
	main.state = main.State.PLAY
	main.open_room()
	_assert(main.room_open and main.sim.indoors, "she is in the hut")
	main.hud.slot_picker = 2
	main.confirm_slot(SLOT)
	_assert(not main.sim.indoors and main.state == main.State.PLAY, "the save is outside")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.keycode = KEY_B
	key.pressed = true
	main._unhandled_input(key)
	_assert(main.build_menu_open, "B opens the build list there")
	await _gone(main)

## The crew after a load is the crew after the door: a run saved in the hut by day, or while they woke, comes back with everybody at work.
func _test_the_crew() -> void:
	for how in ["out of the door", "saved in the hut", "saved while they slept in daylight", "saved in the hut at night"]:
		var main: Node2D = await _game()
		main._start_run(SEED)
		main.finish_tutorial()
		main.state = main.State.PLAY
		var sim = main.sim
		sim.stones_in = int(Defs.BASE_LEVELS[-1]["stones"])
		sim._refresh_radius()
		sim.cats.clear()
		sim._spawn_cats([Defs.RARITY_O, Defs.RARITY_O, Defs.RARITY_O] as Array[int])
		for index in 3:
			sim.cats[index].assigned = Sim.STARTER_PATCH[index]      # a seam is a post too: it digs by hand
			sim.cats[index].state = Defs.CAT_TO_MINER
		if how == "saved in the hut at night":
			main.time_left = Defs.NIGHT_SECONDS * 0.5
		if how == "saved while they slept in daylight":
			sim.force_cats_home()
		else:
			main.open_room()
		if how == "out of the door":
			main.close_room()
		else:
			_assert(main.save_game(false, SLOT), "%s: saved" % how)
			_assert(main.load_game(SLOT), "%s: read back" % how)
		var asleep: int = sim.cats.filter(func(cat: Sim.Cat) -> bool: return cat.state == Defs.CAT_ASLEEP).size()
		if how == "saved in the hut at night":
			_assert(asleep == 3, "%s: the crew sleeps on (%d of 3)" % [how, asleep])
		else:
			for tick in 60 * 40:
				sim.tick(1.0 / 60.0)
			var at_work: int = sim.cats.filter(func(cat: Sim.Cat) -> bool: return cat.state == Defs.CAT_WORKING).size()
			_assert(at_work == 3, "%s: forty seconds on, %d of 3 are at work" % [how, at_work])
		await _gone(main)

## Ice that was carried off from the hidden route's village stays carried off, loaded in the same sitting or in another.
func _test_the_village() -> void:
	var main: Node2D = await _game()
	main._start_run(SEED)
	main.sim.story_enabled = true
	main.sim.setup(SEED)
	main.finish_tutorial()
	var there: Array = main.sim.frozen_cats.keys().filter(func(cell: Vector2i) -> bool: return main.sim.village_rect.has_point(cell))
	_assert(there.size() == Defs.VILLAGE_FROZEN.size(), "the village has its ice (%d)" % there.size())
	for index in 3:
		main.sim.frozen_cats.erase(there[index])
	var left: int = main.sim.frozen_cats.size()
	_assert(main.save_game(false, SLOT) and main.load_game(SLOT), "saved and read back")
	_assert(main.sim.frozen_cats.size() == left, "in the same sitting: %d pieces of ice, as there were (%d)" % [main.sim.frozen_cats.size(), left])
	await _gone(main)
	var again: Node2D = await _game()
	_assert(again.load_game(SLOT) and again.sim.story_enabled and again.sim.frozen_cats.size() == left, "in another: %d" % again.sim.frozen_cats.size())
	var bare := Sim.new()
	bare.setup(SEED)
	bare.from_save(again.sim.to_save())
	_assert(bare.frozen_cats.size() == left, "read into a world made without it: %d" % bare.frozen_cats.size())
	bare.free()
	await _gone(again)

func _through(main: Node2D, door: String) -> void:
	if door == "load":
		_assert(main.load_game(SLOT), "load: the save is read")
	else:
		main._start_run(SEED)

func _game() -> Node2D:
	var main := load("res://scenes/Main.tscn").instantiate() as Node2D
	root.add_child(main)
	main.set_process(false)
	await process_frame
	return main

func _gone(main: Node2D) -> void:
	main.queue_free()
	await process_frame
	await process_frame

## The layers that draw are not here: Main tells them what to draw every frame. Nor is the HUD, whose windows belong to whoever opens them.
func _parts(main: Node2D) -> Dictionary:
	return {"Main": main, "Sim": main.sim, "Player": main.player}

## Every plain variable of the scripts: what an object, a call or a node is stays out.
func _names(of: Object) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in of.get_property_list():
		if int(row["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not int(row["type"]) in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID]:
			out.append(String(row["name"]))
	return out

func _all(main: Node2D) -> Dictionary:
	var out := {}
	var parts: Dictionary = _parts(main)
	for part: String in parts:
		for id: String in _names(parts[part]):
			out["%s:%s" % [part, id]] = _said(parts[part].get(id))
	return out

## A value as text: what is in it, not which object it is.
func _said(value: Variant) -> String:
	if value is Dictionary:
		var rows: Array = []
		for key in value:
			rows.append("%s=%s" % [_said(key), _said(value[key])])
		return "{%s}" % ", ".join(rows)
	if value is Array:
		return "[%s]" % ", ".join((value as Array).map(func(v: Variant) -> String: return _said(v)))
	if value is Object:
		var rows: Array = []
		for id: String in _names(value):
			rows.append("%s=%s" % [id, _said(value.get(id))])
		return "(%s)" % ", ".join(rows)
	return var_to_str(value)

func _out_of_place(main: Node2D) -> int:
	var moved := 0
	var parts: Dictionary = _parts(main)
	for part: String in parts:
		for id: String in _names(parts[part]):
			var was: Variant = parts[part].get(id)
			var now: Variant = null
			match typeof(was):
				TYPE_BOOL: now = not was
				TYPE_INT: now = was + 1
				TYPE_FLOAT: now = was + 3.5
				TYPE_VECTOR2: now = was + Vector2(3.0, 5.0)
				TYPE_VECTOR2I: now = was + Vector2i(3, 5)
				TYPE_STRING: now = was + "?"
				TYPE_DICTIONARY: now = _with_more(was)
				TYPE_ARRAY: now = _with_more(was)
			if now != null and not STAYS.has("%s:%s" % [part, id]):
				parts[part].set(id, now)
				moved += 1
	return moved

## An array or a table with something in it that no run puts there, or null where nothing of its kind can be made up.
func _with_more(was: Variant) -> Variant:
	var now: Variant = was.duplicate()
	if now is Dictionary:
		var key: Variant = _made_up(now.get_typed_key_builtin() if now.is_typed_key() else TYPE_STRING)
		var value: Variant = _made_up(now.get_typed_value_builtin() if now.is_typed_value() else TYPE_INT)
		if key == null or value == null:
			return null
		now[key] = value
	else:
		var value: Variant = _made_up(now.get_typed_builtin() if now.is_typed() else TYPE_STRING)
		if value == null:
			return null
		now.append(value)
	return now

func _made_up(type: int) -> Variant:
	match type:
		TYPE_VECTOR2I: return Vector2i(77, 78)
		TYPE_VECTOR2: return Vector2(7.0, 8.0)
		TYPE_INT: return 3
		TYPE_FLOAT: return 0.7
		TYPE_BOOL: return true
		TYPE_STRING: return "of the run before"
		TYPE_DICTIONARY: return {"of the run before": 1}
	return null

func _assert(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
	else:
		failures += 1
		print("  FAIL %s" % label)
