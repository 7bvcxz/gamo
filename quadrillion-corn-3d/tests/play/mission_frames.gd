extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 36 (#269): every face of the mission block, on one glass. Rendered:  [SIZE=1600x720] [HANDS=touch] tests/play.sh mission_frames
## FIXTURE: each step is set here. The whole first run from nothing is tests/play/pen.gd and tests/play/session.gd.
const Hands := preload("res://tests/play/hands.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	await process_frame
	var h := Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	var r: RefCounted = main.rules
	main.new_game(true)
	r = main.rules
	main.Words.lang = OS.get_environment("SPEAKS") if OS.get_environment("SPEAKS") != "" else "ko"
	main.touch.visible = OS.get_environment("HANDS") == "touch"
	await h.ticks(20)
	await h.shot("1_hit")
	await h.ticks(r.HELP_AFTER)
	await h.shot("2_hit_after_twenty_seconds")
	r.landed_at = r.tick
	r.harvested = 4
	r.corn = 4
	await h.ticks(20)
	await h.shot("3_done")
	await h.ticks(80)
	await h.shot("4_ten")
	r.harvested = 12
	r.corn = 10
	await h.ticks(80)
	await h.shot("5_pop")
	r.pos = Vector3(r.data["machine"]["x"], 0.0, float(r.data["machine"]["z"]) + float(r.data["machine"]["half_z"]) + 1.0)
	await h.ticks(90)
	await h.shot("6_popping")
	await h.ticks(120)
	await h.shot("7_sell")
	r.pos = Vector3(r.data["stall"]["x"], 0.0, float(r.data["stall"]["z"]) + float(r.data["stall"]["half_z"]) + 1.0)
	await h.ticks(80)
	await h.shot("8_hand")
	r.pos = Vector3(0.4, 0, 2.0)
	r.buy("hand")
	await h.ticks(80)
	await h.shot("9_bag")
	r.buy("bag")
	await h.ticks(80)
	await h.shot("a_field")
	for id: int in r.field.cells_of(r.pen_field()):
		while r.field.standing(id):
			r.corn = 0
			r._blow(id, {"plant": id, "first": id, "of": 1, "by": "hand", "yaw": 0.0})
	await h.ticks(200)
	await h.shot("b_gate")
	r.open_pen()
	await h.ticks(20)
	await h.shot("c_gate_done")
	await h.ticks(500)
	await h.shot("d_nothing_more")
	print("play OK")
	await h.end(0)
