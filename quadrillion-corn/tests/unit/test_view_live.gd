extends SceneTree
## What the player SEES changes when the simulation changes: a plant that was cut is a stump on screen (not a standing
## plant), a damaged plant shows its damaged sprite, a picked-up ear leaves the ground, an open gate is drawn open.
## (A band's signature once ignored a changed chunk list, so cut plants stayed drawn as standing until a reload; the unit
## tests of state were all green. This test reads the DRAW LISTS the bands will draw.)
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")

func _initialize() -> void:
	_run()

func _items_for(view: Node, uid: int) -> Array:
	var out: Array = []
	for b: Node in view._bands.values():
		for part: Array in (b as Node).parts:
			for it: Dictionary in part:
				if it.has("uid") and int(it["uid"]) == uid:
					out.append(it)
	return out

func _run() -> void:
	var k := Kit.new("test_view_live")
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	main.sim.set_auto_work(false)
	for i in 10:
		await process_frame
	var sim = main.sim
	var view = main.view
	var near: Array = sim.world.plants_near("tutorial", sim.pos, 3.0)
	var p: Dictionary = near[0]
	var uid: int = int(p["uid"])
	var stump_src: Rect2 = view.atlas.src("corn/stump")
	var before: Array = _items_for(view, uid)
	k.eq(before.size(), 1, "the plant is drawn once")
	k.ok(before.size() == 1 and before[0]["src"] != stump_src, "and it is drawn standing")
	# cut it: the sim emits drop; Main hands it to the view on the next frame
	sim.cut_plant(int(p["i"]))
	for i in 12:
		await process_frame
	var after: Array = _items_for(view, uid)
	k.eq(after.size(), 1, "still drawn exactly once after the cut")
	k.ok(after.size() == 1 and after[0]["src"] == stump_src, "a cut plant is drawn as a stump on screen, in the live view")
	# an ear lies on the ground and is drawn; picking it up removes it
	var ear_id: int = int(sim.drops[0]["id"])
	k.ok(view._ear_band.has(ear_id), "the ear that landed is in the ground layer")
	view.reveal_ear(ear_id)
	sim.bank(ear_id)
	for i in 6:
		await process_frame
	k.ok(not view._ear_band.has(ear_id), "a picked-up ear leaves the ground layer")
	# partial damage: hp 3 area, one hit -> the damaged sprite
	sim.enter_area("test_plot")
	sim.pos = Vector2(72.0, 24.0)
	sim.prev_pos = sim.pos
	for i in 12:
		await process_frame
	var q: Dictionary = sim.world.plants_near("test_plot", sim.pos, 3.0)[0]
	var quid: int = int(q["uid"])
	sim.hp_left[quid] = 2
	view.on_plant_cut(quid)
	for i in 12:
		await process_frame
	var dm: Array = _items_for(view, quid)
	k.ok(dm.size() == 1 and dm[0]["src"] == view.atlas.src("corn/hit_1"), "a plant that lost HP is drawn damaged (hit_1)")
	sim.hp_left[quid] = 1
	view.on_plant_cut(quid)
	for i in 12:
		await process_frame
	dm = _items_for(view, quid)
	k.ok(dm.size() == 1 and dm[0]["src"] == view.atlas.src("corn/hit_2"), "and with one HP left, hit_2")
	# the gate drawn open
	sim.enter_area("tutorial")
	for i in 12:
		await process_frame
	var locked_items: int = 0
	for b: Node in view._bands.values():
		for part: Array in (b as Node).parts:
			for it: Dictionary in part:
				if it.get("t", -1) == 3 and it.get("text", "") == "LOCKED":
					locked_items += 1
	k.ok(locked_items >= 1, "a locked gate is drawn with its LOCKED label")
	sim.gates_open["tutorial"] = true
	view.on_event({"t": "gate_open", "pos": sim.world.gate_centre("tutorial")})
	for i in 14:
		await process_frame
	locked_items = 0
	for b: Node in view._bands.values():
		for part: Array in (b as Node).parts:
			for it: Dictionary in part:
				if it.get("t", -1) == 3 and it.get("text", "") == "LOCKED":
					locked_items += 1
	k.eq(locked_items, 0, "once opened the gate is drawn open: no LOCKED label, no padlock")
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au._exit_tree()
	main.queue_free()
	await create_timer(0.35).timeout
	await process_frame
	quit(k.finish())
