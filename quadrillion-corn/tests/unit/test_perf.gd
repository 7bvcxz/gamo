extends SceneTree
## Simulation cost and long-session bounds, against perf/budgets.json (the one place
## the budgets live). Native headless on this machine: a CPU measurement, not a phone.
## The environment is printed so the number is never quoted without it.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const World = preload("res://scripts/World.gd")

func _initialize() -> void:
	var k := Kit.new("test_perf")
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://perf/budgets.json"))
	print("environment: ", OS.get_name(), " ", Engine.get_version_info()["string"], " cores=", OS.get_processor_count(), " (", OS.get_processor_name(), ")")
	# --- the fixed step ----------------------------------------------------------------------
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.0, 24.0)
	var batch: Array = []
	var total: int = 0
	for rep in 200:
		s.set_move(Vector2.from_angle(float(rep) * 0.7))
		var t0: int = Time.get_ticks_usec()
		for i in 500:
			s.step()
		var us: int = Time.get_ticks_usec() - t0
		batch.append(float(us) / 500.0)
		total += us
		s.drain_events()
	batch.sort()
	var mean: float = float(total) / 100000.0
	var p99: float = float(batch[int(batch.size() * 0.99)])
	print("sim.step: mean %.1f us, p99 batch %.1f us over 100,000 ticks" % [mean, p99])
	k.ok(mean <= float(b["sim_step_us_mean"]), "sim.step mean %.1f us <= budget %d us" % [mean, int(b["sim_step_us_mean"])])
	k.ok(p99 <= float(b["sim_step_us_p99"]), "sim.step p99 %.1f us <= budget %d us" % [p99, int(b["sim_step_us_p99"])])
	# --- chunk generation --------------------------------------------------------------------------
	var w := World.new()
	var worst: float = 0.0
	for cy in 6:
		for cx in 8:
			var t1: int = Time.get_ticks_usec()
			w.chunk("test_plot", cx, cy)
			worst = maxf(worst, float(Time.get_ticks_usec() - t1) / 1000.0)
	print("chunk build: worst %.2f ms of 48" % worst)
	k.ok(worst <= float(b["chunk_build_ms_max"]), "the slowest chunk build %.2f ms <= %d ms" % [worst, int(b["chunk_build_ms_max"])])
	# --- ledger operations ----------------------------------------------------------------------------
	var l := Sim.new()
	l.enter_area("test_plot")
	var t2: int = Time.get_ticks_usec()
	var ops: int = 0
	for i in 600:
		l.cut_plant(i)
		ops += 1
	for d: Dictionary in l.drops.duplicate():
		l.pick_up(int(d["id"]))
		ops += 1
		if l.carried >= l.capacity:
			l.sell(100)
			ops += 1
	var per_op: float = float(Time.get_ticks_usec() - t2) / float(ops)
	print("ledger: %.1f us per operation (%d ops)" % [per_op, ops])
	k.ok(per_op <= float(b["ledger_op_us_mean"]), "a ledger operation costs %.1f us <= %d us" % [per_op, int(b["ledger_op_us_mean"])])
	# --- a 30-minute session: nothing may grow without bound --------------------------------------------------------
	var g := Sim.new()
	g.enter_area("test_plot")
	g.pos = Vector2(72.0, 24.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var max_events: int = 0
	var max_drops: int = 0
	var tick_budget: int = Defs.TICK_RATE * 60 * 30
	var cut_next: int = 0
	for t in tick_budget:
		if t % 30 == 0:
			g.set_move(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
		g.step()
		if t % 20 == 0 and cut_next < 3000:
			g.cut_plant(cut_next)
			cut_next += 1
		if t % 25 == 0 and not g.drops.is_empty():
			g.pick_up(int(g.drops[0]["id"]))
		if t % 90 == 0:
			g.sell(100)
		max_events = maxi(max_events, g._events.size())
		g.drain_events()
		max_drops = maxi(max_drops, g.drops.size())
	k.eq(g.tick, tick_budget, "thirty simulated minutes ran (%d ticks)" % tick_budget)
	k.ok(max_events < 10, "the event queue never held more than a handful (%d) when drained each frame" % max_events)
	k.ok(g.world.cut.size() <= 48, "the cut structure is bounded by the chunk count (%d)" % g.world.cut.size())
	k.ok(max_drops <= 3000, "ears on the ground are bounded by plants cut (max %d)" % max_drops)
	k.eq(g.check_invariants(), [], "after 30 simulated minutes the invariants hold")
	k.ok(g.world._cache.size() <= Defs.CHUNK_CACHE, "the chunk cache stayed bounded (%d)" % g.world._cache.size())
	quit(k.finish())
