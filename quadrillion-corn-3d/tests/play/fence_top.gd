extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 37 (#270): coming down on the low fence between Homestead and the Hills, hands off, as the player sees it. Rendered:  tests/play.sh fence_top
## FIXTURE: all gates crossed, no corn, and the player put in the air over the fence. Prints where the feet are in each tick.
const Hands := preload("res://tests/play/hands.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.world_open = true
	root.add_child(main)
	await process_frame
	var h := Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	var r: RefCounted = main.rules
	r.ledger["opened"] = r.plan.gates.map(func(x: Dictionary) -> String: return x["id"])
	r.ledger["crossed"] = r.ledger["opened"].duplicate()
	r._fence_up()
	main.view.build(r)
	for k in 3:
		r.pos = Vector3([-47.75, -47.7, -47.0][k], 0, -40.0)
		r.pos.y = r.ground(r.place()) + [0.95, 0.95, 0.0][k]
		r.yaw = [PI * 0.5, 0.6, PI * 0.5][k]
		r.pitch = -0.7
		r.going = Vector2.ZERO
		r.rising = 0.0
		if k == 2:
			r.going = r.ahead() * 4.6
			r.rising = 5.6
		var from: Vector2 = r.place()
		var line := []
		for i in 60:
			if i in [0, 8, 14, 20, 30]:
				await h.shot("%d_%02d" % [k, i])
			await physics_frame
			line.append("%.2f/%.2f" % [r.place().distance_to(from), r.pos.y - r.ground(r.place())])
		print("SLIP %d %s" % [k, " ".join(line)])
	print("play OK")
	await h.end(0)
