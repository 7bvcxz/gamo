extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 39 (#272), the owner 2026-12-31: what each tool does looks the way it works. Rendered: tests/play.sh force_frames     (SIZE=1600x720 for a phone's shape)
## FIXTURE: the farm is a QA run, the place is set and every plant falls at one blow. The blow is the mouse's button. `_side` is NOT what a player sees.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var side: Camera3D = null

func _initialize() -> void:
	run.call_deferred()

func still(id: String, eye := Vector3.INF, to := Vector3.ZERO) -> void:
	main.set_physics_process(false)
	if eye != Vector3.INF:
		main.hud.visible = false
		main.view._hand.visible = false
		side.look_at_from_position(eye, to)
		side.current = true
	await h.shot(id)
	main.view.camera.current = true
	main.hud.visible = true
	main.view._hand.visible = true
	main.set_physics_process(true)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	main.set_qa(true)
	var r: RefCounted = main.rules
	r.pen_at = r.PEN_GONE
	r.data["player"]["carry"] = 1000000
	side = Camera3D.new()
	side.fov = 55.0
	root.add_child(side)
	var k: int = range(r.field.clusters.size()).filter(func(i: int) -> bool: return r.field.clusters[i]["id"] == "f01")[0]
	for id in r.field.cells_of(k):
		r.field.hp[id] = 1
	main.show_now()
	var failures := 0
	for row: Array in [["hand", -6.0], ["rake", -2.0], ["vacuum", 3.6], ["gun", 8.0]]:
		r.hold(row[0])
		r.pos = Vector3(row[1], 0, -9.6)
		r.going = Vector2.ZERO
		r.yaw = 0.0
		r.pitch = -0.12
		while r.pos.z > -14.0 and r.aimed() < 0:                  # up to the edge of the field
			r.pos.z -= 0.1
		main.view.resync()
		await h.ticks(50)
		var had: int = r.harvested
		var from: int = r.news_count
		h.button(true)
		var struck := -1
		for i in 200:
			await physics_frame
			var mine: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > from and n["kind"] in ["harvested", "spent"])
			if not mine.is_empty():
				struck = mine[0]["tick"]
				break
		if row[0] != "gun":
			h.button(false)
		for t: int in [3, 8, 14, 22]:
			while r.tick < struck + t:
				await physics_frame
			await still("%s_%02d" % [row[0], t])
			await still("%s_side_%02d" % [row[0], t], r.pos + Vector3(6.5, 3.4, -0.6), r.pos + Vector3(0, 0.9, -2.4))
		h.button(false)
		var good: bool = struck > 0 and (r.harvested > had) == (row[0] != "gun")
		failures += 0 if good else 1
		print("%s %s: %d plants" % ["ok" if good else "FAIL", row[0], r.harvested - had])
		await h.ticks(60)
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
