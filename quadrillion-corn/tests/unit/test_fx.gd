extends SceneTree
## World feedback on the real Main scene: events start effects, budgets hold,
## popups merge, wobbles hide and restore their plant, landings fire once, every
## lifetime is bounded, and presentation never touches the simulation.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var k := Kit.new("test_fx")
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.sim.enter_area("test_plot")
	main.sim.pos = Vector2(72.0, 24.0)
	for i in 14:
		await process_frame
	var sim = main.sim
	var view: Node2D = main.view
	var fx: Node2D = view.fx
	var near: Array = sim.world.plants_near(sim.area, sim.pos, 4.0)
	k.ok(near.size() >= 20, "there are plants to hit (%d)" % near.size())
	# --- a hit wobbles ONE plant and hides its static copy while it does ----------------
	var p: Dictionary = near[0]
	sim.emit({"t": "hit", "pos": p["pos"], "uid": p["uid"], "variant": p["variant"]})
	await process_frame
	k.eq(fx.wobbles.size(), 1, "a hit starts one wobble")
	k.ok(view.suppressed.has(p["uid"]), "the hit plant is not drawn twice (its band skips it)")
	k.eq(sim.drain_events().size(), 0, "the events were drained exactly once, by Main")
	var node: Node2D = fx.wobbles[0]["node"]
	k.ok(node.visible, "the pooled wobble node is shown")
	k.eq(node.z_index, view._band_of(view._to_view(p["pos"]).y), "the wobble sits at the plant's own depth, not on top of everything")
	for i in 12:
		fx.update(0.06)
	k.eq(fx.wobbles.size(), 0, "the wobble ends")
	k.ok(not view.suppressed.has(p["uid"]), "and the plant is drawn normally again")
	k.ok(not node.visible, "the node returns to the pool")
	# a second hit on a swaying plant restarts it instead of starting another
	sim.emit({"t": "hit", "pos": p["pos"], "uid": p["uid"], "variant": p["variant"]})
	await process_frame
	sim.emit({"t": "hit", "pos": p["pos"], "uid": p["uid"], "variant": p["variant"]})
	await process_frame
	k.eq(fx.wobbles.size(), 1, "hitting a swaying plant again restarts the sway (still one)")
	fx.clear()
	k.ok(view.suppressed.is_empty(), "clear() gives every plant back")
	# --- budgets ---------------------------------------------------------------------------------
	for q in near:
		sim.emit({"t": "hit", "pos": q["pos"], "uid": q["uid"], "variant": q["variant"]})
	await process_frame
	k.ok(fx.wobbles.size() <= Defs.FX_MAX_WOBBLES, "wobbles stay within the budget (%d <= %d)" % [fx.wobbles.size(), Defs.FX_MAX_WOBBLES])
	k.ok(int(fx.stats["dropped"]) > 0, "the excess is dropped and counted (%d)" % int(fx.stats["dropped"]))
	k.ok(fx._wobble_nodes.size() <= Defs.FX_MAX_WOBBLES, "the pool of wobble nodes never grows past the budget (%d)" % fx._wobble_nodes.size())
	fx.clear()
	for i in 500:
		sim.emit({"t": "pickup", "pos": sim.pos + Vector2(float(i % 20) * 0.3, float(i / 20) * 0.3), "n": 1})
	await process_frame
	k.ok(fx.flights.size() <= Defs.FX_MAX_FLIGHTS, "500 pickups: flights within the budget (%d)" % fx.flights.size())
	k.ok(fx.popups.size() <= Defs.FX_MAX_POPUPS, "500 pickups: popups within the budget (%d)" % fx.popups.size())
	# --- popups merge ------------------------------------------------------------------------------
	fx.clear()
	for i in 5:
		sim.emit({"t": "pickup", "pos": sim.pos, "n": 1})
	await process_frame
	k.eq(fx.popups.size(), 1, "five pickups at once are one popup, not five")
	k.eq(fx.popups[0]["text"], "+5", "and it reads +5")
	k.ok(int(fx.stats["merged"]) >= 4, "the merges are counted")
	# --- landings fire once -------------------------------------------------------------------------
	fx.clear()
	var landed: Array = []
	fx.landed.connect(func(kind): landed.append(kind))
	sim.emit({"t": "pickup", "pos": sim.pos, "n": 1})
	await process_frame
	for i in 12:
		fx.update(0.05)
	k.eq(landed, ["pickup"], "one pickup lands exactly once")
	landed.clear()
	sim.emit({"t": "key", "pos": sim.pos})
	sim.emit({"t": "key", "pos": sim.pos})
	await process_frame
	k.eq(fx.keys.size(), 1, "a second key while one is showing is ignored (no duplicate)")
	for i in 20:
		fx.update(0.05)
	k.eq(landed, ["key"], "the key is absorbed exactly once")
	# --- the gate ------------------------------------------------------------------------------------
	sim.emit({"t": "gate_open", "pos": sim.pos + Vector2(2, 0)})
	await process_frame
	k.eq(fx.gates.size(), 1, "a gate opening pulses")
	# --- the player's swing ---------------------------------------------------------------------------
	sim.emit({"t": "swing", "pos": sim.pos})
	await process_frame
	await process_frame
	var f: String = (view._player as Node2D).frame
	k.ok(view.reach > 0.0 and view.anim_state == "reach" and not f.begins_with("char/sickle_"), "a swing is the bare-hand reach pose over the idle/walk frame, not the sickle (%s, reach %.2f)" % [f, view.reach])
	# the pose runs on frame time (delta is clamped per frame): wait for it by FRAMES, up to a generous bound, not by a wall-clock sleep
	for i in 240:
		await process_frame
		if view.reach == 0.0 and view.anim_state != "reach":
			break
	k.ok(view.reach == 0.0 and view.anim_state != "reach", "and the pose returns to idle/walk when the swing is over")
	# --- every lifetime is bounded ------------------------------------------------------------------------
	main._stress(400)
	await process_frame
	k.ok(fx.alive() > 0, "a burst starts effects (%d)" % fx.alive())
	for i in 90:
		fx.update(0.05)
	k.eq(fx.alive(), 0, "after 4.5 s of updates nothing is left alive")
	k.ok(view.suppressed.is_empty(), "and no plant is left hidden")
	# --- presentation never touches the simulation -----------------------------------------------------------
	var _s2: int = sim.state_hash()
	for i in 20:
		await process_frame
	k.eq(sim.pos, Vector2(72.0, 24.0), "effects never moved the player")
	# area change clears the layer and hands every plant back
	sim.emit({"t": "hit", "pos": p["pos"], "uid": p["uid"], "variant": p["variant"]})
	await process_frame
	sim.enter_area("tutorial")
	for i in 4:
		await process_frame
	k.eq(fx.alive(), 0, "entering another area clears the effects")
	k.ok(view.suppressed.is_empty(), "and the hidden plants")
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au._exit_tree()
	main.queue_free()
	await create_timer(0.35).timeout
	await process_frame
	quit(k.finish())
