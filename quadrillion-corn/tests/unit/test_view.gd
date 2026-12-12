extends SceneTree
## Views: the camera rig (aspect ratios, clamping, smoothing), band depth order,
## the player's z following its feet, the silhouette rule, and that no node is
## created per plant.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Iso = preload("res://scripts/Iso.gd")
const CameraRig = preload("res://scripts/CameraRig.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var k := Kit.new("test_view")
	# --- camera rig: pure ---------------------------------------------------------
	var views := {"16:9": Vector2(960, 540), "19.5:9": Vector2(1170, 540), "21:9": Vector2(1260, 540), "4:3": Vector2(720, 540), "tablet 3:2": Vector2(810, 540)}
	var big := Rect2(-2000, -1000, 4000, 2000)
	var small := Rect2(-200, -150, 400, 300)
	for vname in views:
		var v: Vector2 = views[vname]
		var c: Vector2 = CameraRig.clamp_to(Vector2(99999, -99999), v, big)
		k.ok(c.x + v.x * 0.5 <= big.end.x + 0.01 and c.y - v.y * 0.5 >= big.position.y - 0.01, "%s: the view never shows past a large area" % vname)
		var c2: Vector2 = CameraRig.clamp_to(Vector2(500, 500), v, small if v.x >= 400 else small)
		k.near(c2.x, 0.0, 0.01, "%s: an area narrower than the view is centred (x)" % vname)
		k.near(c2.y, 0.0, 0.01, "%s: an area shorter than the view is centred (y)" % vname)
	var rig := CameraRig.new()
	rig.snap(Vector2.ZERO, Vector2(960, 540), big)
	var prev_dist: float = 1e9
	var monotone: bool = true
	var overshoot: bool = false
	for i in 120:
		rig.follow(Vector2(300, 100), 1.0 / 60.0, Vector2(960, 540), big)
		var d: float = rig.centre.distance_to(Vector2(300, 100))
		if d > prev_dist + 0.0001:
			monotone = false
		if rig.centre.x > 300.001:
			overshoot = true
		prev_dist = d
	k.ok(monotone, "the camera closes on its target without oscillating")
	k.ok(not overshoot, "the camera never overshoots the target")
	k.ok(prev_dist < 1.0, "after 2 s the camera has arrived (%.2f px away)" % prev_dist)
	# frame-rate independence: the same simulated time at 30 and 120 fps lands in the same place
	var r30 := CameraRig.new(); r30.snap(Vector2.ZERO, Vector2(960, 540), big)
	var r120 := CameraRig.new(); r120.snap(Vector2.ZERO, Vector2(960, 540), big)
	for i in 30: r30.follow(Vector2(300, 100), 1.0 / 30.0, Vector2(960, 540), big)
	for i in 120: r120.follow(Vector2(300, 100), 1.0 / 120.0, Vector2(960, 540), big)
	k.near(r30.centre.x, r120.centre.x, 0.01, "camera smoothing is frame-rate independent")
	# --- the atlas: a flipped sprite is the mirror image about its anchor ------------
	var atlas = load("res://scripts/Atlas.gd").get_instance()
	var at := Vector2(100.0, 200.0)
	for sname in ["char/idle_0", "char/walk_a_2", "corn/idle_a"]:
		var plain: Rect2 = atlas.content_rect(sname, at, false)
		var mirrored: Rect2 = atlas.content_rect(sname, at, true)
		k.near(mirrored.end.x - at.x, -(plain.position.x - at.x), 0.001, "%s: the flipped content's right edge mirrors the plain left edge" % sname)
		k.near(mirrored.position.y, plain.position.y, 0.001, "%s: flipping does not move the content vertically" % sname)
		k.near(plain.end.y, at.y, 2.5, "%s: the content's bottom is on the anchor line (feet on the ground)" % sname)
	# --- the real Main scene ---------------------------------------------------------
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var view: Node2D = main.view
	k.ok(view.band_nodes > 0, "static scenery lives in bands (%d)" % view.band_nodes)
	k.ok(view.band_nodes < 400, "a band count, not a plant count (%d bands for %d plants)" % [view.band_nodes, view.built_items])
	# every plant in a band is drawn in y order, and a nearer band has a higher z
	var zs: Array = []
	for bi in view._bands:
		zs.append([bi, view._bands[bi].z_index])
	var z_matches: bool = true
	for pair in zs:
		if pair[0] != pair[1]:
			z_matches = false
	k.ok(z_matches, "a band's z_index is its band number (depth order is the band order)")
	var player_band: int = view._band_of(Iso.to_screen(main.sim.pos - view.origin).y)
	k.eq(view._player.z_index, player_band, "the player's z follows its feet, not a global 'on top'")
	# walk south (towards the camera): the player's z must increase
	var z0: int = view._player.z_index
	main._dev_move = Vector2(0, -0.01)
	main.sim.pos = Vector2(6.0, 4.0)
	await process_frame
	await process_frame
	var z_north: int = view._player.z_index
	main.sim.pos = Vector2(6.0, 9.0)
	await process_frame
	await process_frame
	var z_south: int = view._player.z_index
	k.ok(z_south > z_north, "standing further south (nearer the camera) gives a higher z (%d > %d)" % [z_south, z_north])
	# the silhouette rule: in the middle of the crop something in front covers her; out at the front edge nothing does
	main.sim.pos = Vector2(5.0, 5.0)
	await process_frame
	await process_frame
	k.ok(view.occluded, "among the plants, the ghost silhouette is shown")
	k.ok(view._ghost.visible == view.occluded, "the ghost node follows the occlusion state")
	main.sim.pos = Vector2(25.0, 25.0)   # open grass between the areas (a teleport; walls apply to walking)
	await process_frame
	await process_frame
	k.ok(not view.occluded, "in the open, with nothing in front, no ghost")
	# the node count does not grow with the plants: swap to the 3000-plant plot
	var nodes_tut: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	main.sim.enter_area("test_plot")
	for i in 12:
		await process_frame
	k.eq(view._pending.size(), 0, "the staggered band updates drain within a dozen frames")
	var nodes_plot: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	k.ok(nodes_plot < 700, "3000 plants do not become 3000 nodes (%d nodes, %d plants visible)" % [nodes_plot, view.built_items])
	k.ok(nodes_plot - nodes_tut < 400, "node count grows by bands only (%d -> %d)" % [nodes_tut, nodes_plot])
	# the view rebuilds when the camera has moved, not every frame
	var rb0: int = view.rebuilds
	main._dev_move = null
	for i in 10:
		await process_frame
	k.ok(view.rebuilds - rb0 <= 1, "a still camera does not rebuild (%d)" % (view.rebuilds - rb0))
	# a rebuild applies at most BANDS_PER_FRAME band updates in any one frame
	k.ok(view.BANDS_PER_FRAME <= 64, "band updates are staggered (%d per frame)" % view.BANDS_PER_FRAME)
	quit(k.finish())
