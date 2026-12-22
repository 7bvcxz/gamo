extends SceneTree
## Step 29: what a longer frame does to Motorio, measured on the game's own code. Studio's 10x and 20x are more frames of 1/60 s;
## the game's debug speed (F2, Engine.time_scale) makes each frame longer. This runs the same minutes of game time with frames of
## 1/60 (1x), 10/60 and 20/60 s and prints what came out: how fast a splitter passes things on, what a belt delivers, what a
## post digs, and where she stops when she runs at a wall two cells thick, from a hundred starting points.
## Run on a COPY of the game with scratch XDG folders:
##   godot --headless --path <copy> --script <abs>/dt_probe.gd
## Output: one JSON line per frame length.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for n in [1, 2, 10, 20]:
		print("PROBE ", JSON.stringify(_measure(float(n) / 60.0, n)))
	quit(0)

func _bare(seed_value := 4207) -> Sim:
	var sim := Sim.new()
	sim.setup(seed_value)
	for props: Dictionary in [sim.frozen_cats, sim.debris, sim.ground]:
		props.clear()
	sim.stones_in = 100000
	sim._refresh_radius()
	for item in Defs.COUNTED_ITEMS:
		sim.stock[item] = 100000
	for type in Defs.BUILDABLE:
		sim.unlocked[type] = true
	return sim

func _put(sim: Sim, type: int, cell: Vector2i, dir: Vector2i) -> Sim.Machine:
	var m := Sim.Machine.new()
	m.type = type
	m.cell = cell
	m.dir = dir
	sim.machines[cell] = m
	return m

func _measure(dt: float, n: int) -> Dictionary:
	var out := {"times": n, "dt": snappedf(dt, 0.0001)}
	# a belt of eight cells, always given the next stone as soon as it takes one: how many reach its end in two minutes
	var sim := _bare()
	var at: Vector2i = sim.core_cell + Vector2i(20, -20)
	for i in 8:
		_put(sim, Defs.M_BELT, at + Vector2i(i, 0), Vector2i.RIGHT)
	var through := 0
	var t := 0.0
	while t < 120.0:
		sim._accept_into(at, Defs.ITEM_HEATSTONE, at + Vector2i.LEFT)
		sim.tick(dt)
		var end: Vector2i = at + Vector2i(8, 0)
		if sim.ground.has(end):
			through += sim.ground_count(end)
			sim.ground.erase(end)
			sim.ground_stack.erase(end)
		t += dt
	out["belt_items_per_min"] = snappedf(through / 2.0, 0.1)
	sim.free()
	# a splitter fed without end
	sim = _bare()
	_put(sim, Defs.M_SPLITTER, at, Vector2i.RIGHT)
	through = 0
	t = 0.0
	while t < 120.0:
		sim._accept_into(at, Defs.ITEM_HEATSTONE, at + Vector2i.LEFT)
		sim.tick(dt)
		for side: Vector2i in [at + Vector2i(0, 1), at + Vector2i(0, -1)]:
			if sim.ground.has(side):
				through += sim.ground_count(side)
				sim.ground.erase(side)
				sim.ground_stack.erase(side)
		t += dt
	out["splitter_items_per_min"] = snappedf(through / 2.0, 0.1)
	sim.free()
	# she runs at a wall of machines two cells thick, from a hundred places a fraction of a step apart, along a belt that runs with her
	sim = _bare()
	var body: PlayerActor = (load("res://scenes/Main.tscn") as PackedScene).instantiate().get_node("Player").duplicate()
	root.add_child(body)
	body.blocked = func(cell: Vector2i) -> bool: return sim.blocks_player(cell)
	body.belt_drift = func(cell: Vector2i) -> Vector2: return sim.belt_drift(cell)
	var wall: Vector2i = sim.core_cell + Vector2i(60, 0)
	for y in range(-6, 7, 2):
		_put(sim, Defs.M_MINER, wall + Vector2i(0, y), Vector2i.RIGHT)
	for x in range(-40, 0):
		_put(sim, Defs.M_BELT, wall + Vector2i(x, 0), Vector2i.RIGHT)
	var face: float = float(wall.x) * 16.0
	var past := 0
	var gaps: Array = []
	for i in 100:
		body.position = Vector2(face - 500.0 + float(i) * 0.61, float(wall.y) * 16.0 + 8.0)
		body.velocity = Vector2.ZERO
		body.touch_direction = Vector2.RIGHT
		body.touch_sprint = true
		t = 0.0
		while t < 6.0:
			body._physics_process(dt)
			t += dt
		if body.position.x > face + 32.0:
			past += 1
		else:
			gaps.append(face - (body.position.x + Defs.PLAYER_RADIUS))
	out["ran_through_wall"] = past
	out["stops_short_px_max"] = snappedf(gaps.max(), 0.1) if not gaps.is_empty() else null
	body.queue_free()
	sim.free()
	return out
