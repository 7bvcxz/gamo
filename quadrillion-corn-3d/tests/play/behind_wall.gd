extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 37 (#270): in the enclosure a farm begins in, the fields and fences behind its wall are not drawn. The same picture has to come out as when
## they are: from many places and ways of looking, each drawn twice in one standstill. Rendered:  tests/play.sh behind_wall
## FIXTURE: the player is put there, and the first field is cut, so that nothing nearer hides a mistake.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	await process_frame
	var r: RefCounted = main.rules
	for id: int in r.field.cells_of(r.pen_field()):
		r.field.hp[id] = 0
	main.view.resync()
	main.hud.visible = false
	for i in 30:
		await physics_frame
	var v: Node = main.view
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var bad := 0
	var most := 0
	var hid := 0
	var all := 0
	var box: Rect2 = r.pen["rect"]
	for k in 48:
		var at := Vector2(dice.randf_range(box.position.x + 0.5, box.end.x - 0.5), dice.randf_range(box.position.y + 0.5, box.end.y - 0.5))
		if k < 4:                                          # its corners, from where one looks the farthest along the wall
			at = [box.position, box.end, Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y)][k].lerp(box.get_center(), 0.05)
		if r._deepest(at) != Vector2.ZERO:
			continue
		main.set_physics_process(true)
		r.pos = Vector3(at.x, r.ground(at), at.y)
		r.going = Vector2.ZERO
		r.yaw = dice.randf_range(-PI, PI) if k >= 4 else [-PI * 0.75, PI * 0.25, -PI * 0.25, PI * 0.75][k]
		r.pitch = dice.randf_range(-0.1, 0.35)
		for i in 4:
			await physics_frame
		main.set_physics_process(false)
		await process_frame
		await RenderingServer.frame_post_draw
		var one: Image = root.get_texture().get_image()
		var off := []
		for b in v.corn._big:
			if v.corn._big[b]["hid"]:
				off.append(v.corn._big[b]["node"])
		hid += off.size()
		all += v.corn._big.size()
		for s: Dictionary in v.fences.stretches:
			off.append_array(s["nodes"].filter(func(n: Node3D) -> bool: return not n.visible))
		for n: Node3D in off:
			n.visible = true
		await process_frame
		await RenderingServer.frame_post_draw
		var two: Image = root.get_texture().get_image()
		for n: Node3D in off:
			n.visible = false
		var a := one.get_data()
		var b := two.get_data()
		var differ := 0
		if a != b:
			for i in a.size():
				differ += int(absi(a[i] - b[i]) > 2)
		most = maxi(most, differ)
		if differ > a.size() / 1000:                       # through the hairs between the planks something green shines all the same: up to 0.04 % of a picture
			bad += 1
			one.save_jpg("%s/wall_%02d_a.jpg" % [OS.get_environment("PLAY_OUT"), k])
			two.save_jpg("%s/wall_%02d_b.jpg" % [OS.get_environment("PLAY_OUT"), k])
	print("%s: of %d big squares of corn %.0f%% were left out behind the wall, and the picture is the same but for the hairs between its planks: %d pictures differ by more than a thousandth, %.3f %% at the most" % ["ok" if bad == 0 and hid > all / 2 else "FAIL", v.corn._big.size(), 100.0 * hid / all, bad, 100.0 * most / (1280 * 720 * 3)])
	# who jumps sees over it, and who opens the gate sees out
	main.set_physics_process(true)
	r.pos = Vector3(0.4, 0, 2.0)
	r.rising = 5.6
	for i in 6:
		await physics_frame
	ok(v.corn._big.values().all(func(b: Dictionary) -> bool: return not b["hid"]) and v.fences.stretches.all(func(s: Dictionary) -> bool: return s["nodes"][0].visible), "in the air: all of it is drawn")
	for i in 60:
		await physics_frame
	ok(v.corn._big.values().any(func(b: Dictionary) -> bool: return b["hid"]), "on the ground: what is behind the wall is left out again")
	r.pen_at = r.tick                                    # FIXTURE: the key is turned
	for i in 3:
		await physics_frame
	ok(v.corn._big.values().all(func(b: Dictionary) -> bool: return not b["hid"]) and v.fences.stretches.all(func(s: Dictionary) -> bool: return s["nodes"][0].visible), "the key is turned: all of it is drawn before the first board moves")
	print("play %s" % ("OK" if failed == 0 and bad == 0 else "FAILED"))
	quit(0 if failed == 0 and bad == 0 else 1)

var failed := 0
func ok(yes: bool, what: String) -> void:
	failed += int(not yes)
	print("%s %s" % ["ok" if yes else "FAIL", what])
