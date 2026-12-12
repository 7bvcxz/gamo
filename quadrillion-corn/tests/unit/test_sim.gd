extends SceneTree
## Sim: fixed step, analog screen-space movement, determinism, collision.
const Kit = preload("res://tests/kit.gd")
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")
const Iso = preload("res://scripts/Iso.gd")

func _run_inputs(inputs: Array) -> Sim:
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.0, 24.0)
	s.pos = Vector2(72.0, 24.0)
	for v: Vector2 in inputs:
		s.set_move(v)
		s.step()
	return s

## Screen-space distance travelled from the start.
func _screen_move(s: Sim, start: Vector2) -> Vector2:
	return Iso.to_screen(s.pos) - Iso.to_screen(start)

func _initialize() -> void:
	var k := Kit.new("test_sim")
	Iso.load_spec()
	var want: float = Defs.PLAYER_SPEED * Iso.px_per_unit
	# One second of full right input moves the screen position by exactly speed px.
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.0, 24.0)
	var start: Vector2 = s.pos
	s.set_move(Vector2.RIGHT)
	for i in Defs.TICK_RATE:
		s.step()
	k.near(_screen_move(s, start).x, want, 0.01, "one second right moves PLAYER_SPEED*px_per_unit on screen")
	k.near(_screen_move(s, start).y, 0.0, 0.01, "moving right stays level on screen")
	k.near(s.seconds(), 1.0, 0.0001, "30 ticks are one second")
	# Screen-isotropic: a diagonal and a vertical cover the same screen distance as a horizontal.
	for dir in [Vector2(1, 1), Vector2(0, -1), Vector2(-1, 1)]:
		var d := Sim.new()
		d.enter_area("test_plot")
		d.pos = Vector2(72.0, 24.0)
		var st: Vector2 = d.pos
		d.set_move(dir)
		for i in Defs.TICK_RATE:
			d.step()
		k.near(_screen_move(d, st).length(), want, 0.05, "direction %s covers the same screen distance" % dir)
	# Analog strength scales speed; over-long vectors are clamped.
	var h := Sim.new()
	h.enter_area("test_plot")
	h.pos = Vector2(72.0, 24.0)
	var hs: Vector2 = h.pos
	h.set_move(Vector2(0.5, 0.0))
	for i in Defs.TICK_RATE:
		h.step()
	k.near(_screen_move(h, hs).x, want * 0.5, 0.01, "half stick is half speed")
	var big := Sim.new()
	big.enter_area("test_plot")
	big.pos = Vector2(72.0, 24.0)
	var bs: Vector2 = big.pos
	big.set_move(Vector2(5.0, 0.0))
	big.step()
	k.near(_screen_move(big, bs).x, want * Defs.TICK, 0.01, "an over-long vector is clamped to 1")
	# No input, no movement.
	var idle := Sim.new()
	var p0: Vector2 = idle.pos
	for i in 90:
		idle.step()
	k.eq(idle.pos, p0, "idle stays put")
	# Walls: the enclosed area stops the player, sliding along the wall.
	var w := Sim.new()
	w.set_move(Vector2(0, -1))   # screen-up for 20 s walks into the north fence
	for i in Defs.TICK_RATE * 20:
		w.step()
	var b: Rect2 = w.world.bounds("tutorial")
	k.ok(w.pos.x - Defs.PLAYER_RADIUS >= b.position.x - 0.001 and w.pos.y - Defs.PLAYER_RADIUS >= b.position.y - 0.001, "the player never leaves the enclosed clearing (%s in %s)" % [w.pos, b])
	# Determinism.
	var seq: Array = []
	for i in 300:
		seq.append(Vector2(sin(i * 0.1), cos(i * 0.07)))
	var a: Sim = _run_inputs(seq)
	var c: Sim = _run_inputs(seq)
	k.eq(a.state_hash(), c.state_hash(), "replaying the same input gives the same state hash")
	seq[150] = Vector2.ZERO
	k.ok(_run_inputs(seq).state_hash() != a.state_hash(), "a different input gives a different state hash")
	var evs: Array = a.drain_events()
	var only_steps: bool = true
	var step_events: int = 0
	for e: Dictionary in evs:
		if e["t"] == "step":
			step_events += 1
		elif not ["swing", "hit", "whiff", "drop", "pickup", "full"].has(e["t"]):
			only_steps = false         # the automatic harvest and pickup (Step 08) are the only other things that happen
	k.ok(step_events > 0 and only_steps, "walking emits footfall events, and nothing but harvest/pickup events besides (%d steps of %d events)" % [step_events, evs.size()])
	k.eq(a.drain_events().size(), 0, "events are drained exactly once")
	# footfalls follow the distance walked: two per walk cycle of 4 frames
	var fs := Sim.new()
	fs.enter_area("test_plot")
	fs.pos = Vector2(72.0, 24.0)
	fs.set_move(Vector2.RIGHT)
	for i in Defs.TICK_RATE * 6:
		fs.step()
	var steps: int = 0
	for e: Dictionary in fs.drain_events():
		if e["t"] == "step":
			steps += 1
	var expect: float = fs.walked / Defs.FOOTFALL_UNITS
	k.ok(absf(float(steps) - expect) <= 1.0, "one footfall per FOOTFALL_UNITS walked (%d steps for %.1f units)" % [steps, fs.walked])
	var still := Sim.new()
	for i in 90:
		still.step()
	var still_steps: int = 0
	for e: Dictionary in still.drain_events():
		if e["t"] == "step":
			still_steps += 1
	k.eq(still_steps, 0, "standing still makes no footfalls")
	quit(k.finish())
