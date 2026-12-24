extends SceneTree

## Three things a frame does whether or not anything happens -- mark the ground she sees, find what she would swing at, ask what stops her --
## are not done where the answer is known: she has not moved, she is not swinging, she is standing still (#230). The answers are the same.
## The oracles below are the old code, word for word, beside the new on the same frames.

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := load("res://scenes/Main.tscn").instantiate() as Node2D
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.clear_save()
	for seed_value: int in [1, 7, 4101]:
		main._start_run(seed_value)
		main.finish_tutorial()
		main.state = main.State.PLAY
		_the_map(main, seed_value)
		_the_swing(main, seed_value)
		_standing(main, seed_value)
	main.clear_save()
	print("PASS test_idle_frame_same_answer" if failures == 0 else "FAIL test_idle_frame_same_answer (%d)" % failures)
	preload("res://tests/helpers/quiet_exit.gd").leave(self, failures)

func _old_mark(sim: Sim, into: Dictionary, centre: Vector2i, radius: int) -> void:
	var span: int = radius
	for dy in range(-span, span + 1):
		for dx in range(-span, span + 1):
			if dx * dx + dy * dy > radius * radius:
				continue
			into[sim.chunk_of(centre + Vector2i(dx, dy) * Grid.SCALE)] = true

## A walk that stops and starts, with a save read in the middle of it and the map emptied under it.
func _the_map(main: Node2D, seed_value: int) -> void:
	var sim: Sim = main.sim
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var old := {}
	for chunk: Vector2i in sim.explored:
		old[chunk] = true
	var at := Vector2i.ZERO
	var same := true
	var stood := 0
	for frame in 600:
		if rng.randf() < 0.4:
			at += Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		else:
			stood += 1
		if frame == 200:
			var kept: Dictionary = sim.to_save()
			sim.setup(seed_value)
			sim.from_save(kept)
		if frame == 400:
			sim.explored.clear()
			old.clear()
		var radius: int = Defs.SIGHT_RADIUS if rng.randf() < 0.95 else 3
		sim.mark_explored(at, radius)
		_old_mark(sim, old, at, radius)
		same = same and sim.explored.size() == old.size()
	for chunk: Vector2i in old:
		same = same and sim.explored.has(chunk)
	_assert(same and stood > 200, "world %d: the same ground is on the map after 600 frames, %d of them standing" % [seed_value, stood])

func _old_hand_mining(main: Node2D) -> Vector2i:
	var facing: Vector2i = main._hand_target()
	if not main.holding_pickaxe() or not main.mine_held or not main.sim.can_hand_mine(facing):
		return Sim.NONE
	return facing

func _the_swing(main: Node2D, seed_value: int) -> void:
	var sim: Sim = main.sim
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 5
	sim.warm_radius = 60.0      # the seams within it are ground she may touch
	var nodes: Array = sim.ore_nodes.keys().filter(func(node: Vector2i) -> bool: return sim.can_touch(node))
	var pick: int = main.TOOLS.find(main.TOOL_PICKAXE)
	var same := true
	var swung := 0
	for round in 400:
		var node: Vector2i = nodes[rng.randi_range(0, nodes.size() - 1)]
		main.player.position = Grid.centre(node) + Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-48.0, 48.0))
		main.player.facing = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
		main.tool_index = pick if rng.randf() < 0.75 else pick + 1
		main.mine_held = rng.randf() < 0.75
		sim.cancel_hand_mine()
		var want: Vector2i = _old_hand_mining(main)
		if want != Sim.NONE:
			sim.hand_mine(want, 1.0 / 60.0)
		var old: Array = [sim.hand_cell, sim.hand_progress, sim.hand_fraction()]
		sim.cancel_hand_mine()
		main._update_hand_mining(1.0 / 60.0)
		same = same and [sim.hand_cell, sim.hand_progress, main.player.mining] == old
		swung += int(want != Sim.NONE)
	main.mine_held = false
	main.tool_index = 0
	sim.cancel_hand_mine()
	_assert(same and swung > 60 and swung < 380, "world %d: she swings at the same seam or at none, %d times of 400" % [seed_value, swung])

func _old_move(player: Node2D, at: Vector2, step: Vector2) -> Vector2:
	if not player._free_at(at):
		return at + step
	if not player._free_at(Vector2(at.x + step.x, at.y)):
		step.x = 0.0
	at.x += step.x
	if not player._free_at(Vector2(at.x, at.y + step.y)):
		step.y = 0.0
	at.y += step.y
	return at

func _standing(main: Node2D, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 9
	var same := true
	var inside := 0
	for round in 500:
		var at: Vector2 = main.sim.core_centre() + Vector2(rng.randf_range(-160.0, 160.0), rng.randf_range(-160.0, 160.0))
		inside += int(not main.player._free_at(at))
		var step: Vector2 = Vector2.ZERO if round % 2 == 0 else Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
		var want: Vector2 = _old_move(main.player, at, step)
		main.player.position = at
		main.player.velocity = Vector2(1.0, 1.0)
		main.player._move(step)
		same = same and main.player.position == want and (step != Vector2.ZERO or main.player.velocity == Vector2(1.0, 1.0))
	main.player.velocity = Vector2.ZERO
	_assert(same and inside > 20, "world %d: she ends where she did, %d times from inside a wall" % [seed_value, inside])

func _assert(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
	else:
		failures += 1
		print("  FAIL %s" % label)
