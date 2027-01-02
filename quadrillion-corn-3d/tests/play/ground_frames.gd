extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 66 (#299): the harvest roller, the petal burst and the quake ring as they look: on their stands along the right wall under their boards,
## in the hand, and what each shows when it is used. FIXTURE: the tools are given and the player is set down; the lane, the petals and the
## wave are the rules' own.
## Rendered: tests/play.sh ground_frames      THEME=<id>      SIZE=960x432 FINGERS=1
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
	main.touch.visible = OS.get_environment("FINGERS") == "1"
	var view: Node3D = main.view
	# the right wall: the three stands and their boards
	r.pos = Vector3(-0.6, 0.0, 6.0)
	r.yaw = -PI * 0.62
	r.pitch = 0.04
	r.going = Vector2.ZERO
	view.resync()
	await h.ticks(30)
	await h.shot("01_right_wall")
	for t: Dictionary in r.data["tools"]:
		if t["id"] != "hand":
			r.tools[t["id"]] = true
	var edge: Dictionary = r.field.clusters[0]
	var before := Vector3(float(edge["x"]), 0.0, float(edge["z"]) + 7.0)
	var n := 2
	for id: String in ["harvest_roller", "petal_burst", "quake_ring"]:
		r.pos = before + Vector3((n - 4) * 5.0, 0.0, 0.0)
		r.pos.y = r.ground(r.place())
		r.yaw = 0.0
		r.pitch = -0.10
		r.going = Vector2.ZERO
		r.hold(id)
		view.resync()
		await h.ticks(40)
		main.set_physics_process(false)
		await h.shot("%02d_%s_in_hand" % [n, id])
		main.set_physics_process(true)
		ok(view._glove.visible and view._gears.has(id), "%s is in the hand" % id)
		var cut0: int = r.harvested
		main._taps = true
		if id == "harvest_roller":
			await h.ticks(20)
			for i in 90:
				main._down["move_forward"] = true
				Input.action_press("move_forward")
				await h.ticks(1)
			var d: Dictionary = view.arsenal.drawn()
			ok(d["drum"] == true and (d["drum_at"] as Vector3).distance_to(r.pos) < 2.4 and r.harvested > cut0 + 5, "the drum is on the ground before the feet, and %d plants are cut on the way" % (r.harvested - cut0))
			main.set_physics_process(false)
			await h.shot("%02d_%s_used" % [n + 1, id])
			main.set_physics_process(true)
			Input.action_release("move_forward")
			main._down["move_forward"] = false
			r.hold("hand")
			await h.ticks(20)
			ok(view.arsenal.drawn()["drum"] == false, "put away, the drum is gone")
		else:
			await h.ticks(5 if id == "petal_burst" else 16)
			var d: Dictionary = view.arsenal.drawn()
			if id == "petal_burst":
				ok(d["flash"] == "petals" and int(d["branches"]) == 0 and float(d["flash_alpha"]) > 0.3, "the petals are drawn (%.2f)" % d["flash_alpha"])
			else:
				ok(d["flash"] == "quake" and float(d["ring_wide"]) > 1.0 and absf(float(d["ring_wide"]) - r.wave_at(r.tick - int(r.wave["fired"]))) < 0.3, "the ring is drawn as wide as the wave is: %.1f m" % d["ring_wide"])
			main.set_physics_process(false)
			await h.shot("%02d_%s_used" % [n + 1, id])
			main.set_physics_process(true)
			await h.ticks(120)
			d = view.arsenal.drawn()
			var struck: int = r.news.filter(func(b: Dictionary) -> bool: return b["kind"] in ["hit", "harvested"] and b.get("by") == id).size()
			ok(d["flash"] == "" and struck > 4, "afterwards nothing of it is left in the air; %d blows" % struck)
		n += 2
	ok(view.arsenal.get_child_count() == 0, "and the farm has no node of theirs left")
	main._press("tools")
	await h.ticks(12)
	await h.shot("08_page_of_thirteen")
	main._go_on()
	await h.end(failures)
