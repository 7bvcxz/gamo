extends SceneTree

## What a cat has in its paws is in the save, and so is where the dice were (#230).
##
## A cat on its way home with a stone was saved without the stone: the pile it came from was one lower, the base never got it, and nobody
## was told. And the three streams the run draws from -- the slot machine's, the strolls', the wrecks' -- began again from the seed on every
## load, so a run that was read back pulled its first cats a second time.
##
## The save's number has not moved: both are read where they are, and a save without them (tests/fixtures, 1.0.46 and before) reads as it did.

const SEED := 4101
const SLOT := 6

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main: Node2D = await _game()
	main.clear_save()
	main._start_run(SEED)
	main.finish_tutorial()
	var sim = main.sim
	sim.cats.clear()
	sim._spawn_cats([Defs.RARITY_O] as Array[int])
	var cat: Sim.Cat = sim.cats[0]
	cat.state = Defs.CAT_HAUL_TO_BASE
	cat.carrying = Defs.ITEM_HEATSTONE
	cat.pos = sim.core_centre() + Vector2(0.0, 7.0 * Grid.TILE)
	for pull in 5:
		sim.gacha_rng.randf()
	sim.wander_rng.randf()
	sim.debris_rng.randf()
	_assert(main.save_game(false, SLOT), "saved with a stone in its paws")
	var goes_on: Array = await _on(main)
	main.queue_free()
	await process_frame

	var again: Node2D = await _game()
	_assert(again.load_game(SLOT), "read back")
	_assert(again.sim.cats[0].carrying == Defs.ITEM_HEATSTONE, "the stone is still in its paws")
	var came_back: Array = await _on(again)
	_assert(int(goes_on[0]) == 1, "the run that went on: the stone reaches the base (%d)" % int(goes_on[0]))
	_assert(came_back == goes_on, "the run read back does the same: %s, %s" % [str(came_back), str(goes_on)])

	# A save from before has neither, and is a save all the same.
	var config := ConfigFile.new()
	config.load(again.slot_path(SLOT))
	var state: Dictionary = config.get_value("motorio", "state")
	(state["sim"] as Dictionary).erase("rng")
	for row: Dictionary in state["sim"]["cats"]:
		row.erase("carrying")
	config.set_value("motorio", "state", state)
	config.save(again.slot_path(SLOT))
	_assert(again.load_game(SLOT), "a save of 1.0.46 is read")
	var fresh := Sim.new()
	fresh.setup(SEED)
	_assert(again.sim.cats[0].carrying == -1 and again.sim.gacha_rng.state == fresh.gacha_rng.state, "with empty paws and the streams at their beginning, as before")
	fresh.free()
	again.clear_save()
	print("PASS test_save_keeps_what_was_carried" if failures == 0 else "FAIL test_save_keeps_what_was_carried (%d)" % failures)
	preload("res://tests/helpers/quiet_exit.gd").leave(self, failures)

## Ten seconds on: what the base was brought, and what each stream says next.
func _on(main: Node2D) -> Array:
	var sim = main.sim
	var before: int = int(sim.collected.get(Defs.ITEM_HEATSTONE, 0))
	var next: Array = [sim.gacha_rng.randi(), sim.wander_rng.randi(), sim.debris_rng.randi()]
	for tick in 600:
		sim.tick(1.0 / 60.0)
	return [int(sim.collected.get(Defs.ITEM_HEATSTONE, 0)) - before] + next

func _game() -> Node2D:
	var main := load("res://scenes/Main.tscn").instantiate() as Node2D
	root.add_child(main)
	main.set_process(false)
	await process_frame
	return main

func _assert(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
	else:
		failures += 1
		print("  FAIL %s" % label)
