extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 64 (#297): the solar lance and the orbit reapers as they look: in the hand, on their stands under their boards, the pulse of light and the lane
## it leaves, the blades round the player. FIXTURE: the tools are given, and the player is set down; the pulse and the blades are the rules' own.
## Rendered: tests/play.sh arsenal_frames      THEME=<id>      SIZE=960x432 FINGERS=1
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	main.settings.calm = true
	await h.ticks(20)
	var theme := OS.get_environment("THEME")
	if theme != "":
		main.set_paused(true)
		main.wardrobe.wear(StringName(theme))
		for i in 3000:
			await process_frame
			if not main.wardrobe.busy():
				break
		main.set_paused(false)
		await h.ticks(20)
		ok(main.wardrobe.worn() == StringName(theme), "it is worn: %s" % main.wardrobe.worn())
	var r: RefCounted = main.rules
	r.pen_at = r.PEN_GONE
	for t: Dictionary in r.data["tools"]:
		if t["id"] != "hand":
			r.tools[t["id"]] = true
	main.touch.visible = OS.get_environment("FINGERS") == "1"
	var view: Node3D = main.view
	# the house: the back row and its boards
	r.pos = Vector3(0.0, 0.0, 7.6)
	r.yaw = PI
	r.pitch = 0.05
	r.going = Vector2.ZERO
	view.resync()
	await h.ticks(30)
	await h.shot("01_back_row")
	# the lance in the hand, before a field
	var edge: Dictionary = r.field.clusters[0]
	r.pos = Vector3(float(edge["x"]), 0.0, float(edge["z"]) + 9.0)
	r.pos.y = r.ground(r.place())
	r.yaw = 0.0
	r.pitch = -0.04
	r.hold("solar_lance")
	view.resync()
	await h.ticks(40)
	await h.shot("02_lance_in_hand")
	var cut0: int = r.harvested
	main._taps = true
	await h.ticks(3)
	ok(float(view.arsenal.drawn()["beam_m"]) > 20.0, "the pulse is drawn, %.0f m long" % view.arsenal.drawn()["beam_m"])
	main.set_physics_process(false)                    # the moment is held for the picture: the pulse is there for less than half a second
	await h.shot("03_pulse")
	if OS.get_environment("THEME") == "monochrome":    # a theme without colours has none in the light either (the QA of this Step found it yellow there)
		var seen := root.get_texture().get_image()
		var coloured := 0
		for y in range(0, seen.get_height(), 2):
			for x in range(0, seen.get_width(), 2):
				var c := seen.get_pixel(x, y)
				coloured += int(maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.06)
		ok(coloured == 0, "in Monochrome the pulse has no colour: %d coloured points of the picture" % coloured)
	main.set_physics_process(true)
	await h.ticks(9)
	main.set_physics_process(false)
	await h.shot("04_pulse_going_out")
	main.set_physics_process(true)
	await h.ticks(70)
	ok(float(view.arsenal.drawn()["beam_m"]) == 0.0 and r.harvested - cut0 > 20, "a second later it is gone, and %d plants with it" % (r.harvested - cut0))
	await h.shot("05_lane")
	ok(r.tick < r.lance_at, "the lance rests")
	# the reapers
	r.hold("orbit_reapers")
	await h.ticks(30)
	await h.shot("06_reapers_in_hand")
	main._taps = true
	await h.ticks(30)
	ok(r.spinning and int(view.arsenal.drawn()["blades"]) == 3 and float(view.arsenal.drawn()["ring_m"]) > 2.0, "set going, three blades are round the player, %.1f m out" % view.arsenal.drawn()["ring_m"])
	r.pitch = -0.55
	await h.ticks(10)
	await h.shot("07_blades_looking_down")
	r.pitch = -0.2
	r.yaw = 0.5
	cut0 = r.harvested
	for i in 120:
		main._down["move_forward"] = true
		Input.action_press("move_forward")
		await h.ticks(1)
	Input.action_release("move_forward")
	await h.shot("08_walking_with_them")
	ok(r.harvested - cut0 > 10, "walking with them cuts: %d plants on the way" % (r.harvested - cut0))
	r.hold("hand")
	await h.ticks(30)
	ok(int(view.arsenal.drawn()["blades"]) == 0, "put away, the blades are gone")
	main._press("tools")
	await h.ticks(12)
	await h.shot("09_page_of_seven")
	main._go_on()
	await h.end(failures)
