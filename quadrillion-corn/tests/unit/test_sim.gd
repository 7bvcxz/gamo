extends SceneTree
## Sim: fixed step, analog movement, determinism, events.
const Kit = preload("res://tests/kit.gd")
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")

func _run_inputs(inputs: Array) -> Sim:
	var s := Sim.new()
	for v: Vector2 in inputs:
		s.set_move(v)
		s.step()
	return s

func _initialize() -> void:
	var k := Kit.new("test_sim")
	# One second of full right input moves exactly one second of speed.
	var s := Sim.new()
	s.set_move(Vector2.RIGHT)
	for i in Defs.TICK_RATE:
		s.step()
	k.near(s.pos.x, Defs.PLAYER_SPEED, 0.0001, "one second right travels PLAYER_SPEED")
	k.near(s.seconds(), 1.0, 0.0001, "30 ticks are one second")
	# A diagonal is never faster than a straight line.
	var d := Sim.new()
	d.set_move(Vector2(1.0, 1.0))
	for i in Defs.TICK_RATE:
		d.step()
	k.near(d.pos.length(), Defs.PLAYER_SPEED, 0.0001, "diagonal speed equals straight speed")
	# Analog strength scales speed; over-long vectors are clamped.
	var h := Sim.new()
	h.set_move(Vector2(0.5, 0.0))
	for i in Defs.TICK_RATE:
		h.step()
	k.near(h.pos.x, Defs.PLAYER_SPEED * 0.5, 0.0001, "half stick is half speed")
	var big := Sim.new()
	big.set_move(Vector2(5.0, 0.0))
	big.step()
	k.near(big.pos.x, Defs.PLAYER_SPEED * Defs.TICK, 0.0001, "an over-long vector is clamped to 1")
	# No input, no movement.
	var idle := Sim.new()
	for i in 90:
		idle.step()
	k.eq(idle.pos, Vector2.ZERO, "idle stays put")
	# Determinism: the same inputs give the same fingerprint, a different one a different fingerprint.
	var seq: Array = []
	for i in 300:
		seq.append(Vector2(sin(i * 0.1), cos(i * 0.07)))
	var a: Sim = _run_inputs(seq)
	var b: Sim = _run_inputs(seq)
	k.eq(a.state_hash(), b.state_hash(), "replaying the same input gives the same state hash")
	seq[150] = Vector2.ZERO
	k.ok(_run_inputs(seq).state_hash() != a.state_hash(), "a different input gives a different state hash")
	# Events are drained once.
	k.eq(a.drain_events().size(), 0, "no events yet")
	quit(k.finish())
