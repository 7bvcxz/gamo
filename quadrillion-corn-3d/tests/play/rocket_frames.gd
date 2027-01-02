extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 39 (#272): a rocket that is thrown, seen. Rendered: tests/play.sh rocket_frames     (SIZE=1600x720 for a phone's shape)
## FIXTURE: the farm is a QA run, the places are set. The throws are the mouse's button. NOT what a player sees: the pictures from the side and from above.
## `arc`: one throw at eight moments in one picture. That is made by putting the same rocket in the air eight times, each fired a little earlier.
## ONLY=throw PLAY_ARGS="--max-fps 10": one throw alone at so many pictures a second. It comes down where and when the rules said before it left, whatever that number is.
const Hands := preload("res://tests/play/hands.gd")
const Throw := preload("res://tests/throw.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var side: Camera3D = null
var _since := 0
var _drawn := 0                          # pictures so far

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func at(x: float, z: float, yaw: float, pitch := 0.0) -> void:
	r.pos = Vector3(x, r.ground(Vector2(x, z)), z)
	r.going = Vector2.ZERO
	r.yaw = yaw
	r.pitch = pitch
	r.ready_at = 0
	r.flying = []
	main.view.resync()

## A picture from somewhere else than the player's eye.
func from(eye: Vector3, to: Vector3, id: String) -> void:
	main.set_physics_process(false)
	main.hud.visible = false
	main.view._hand.visible = false
	side.look_at_from_position(eye, to, Vector3.UP if absf((to - eye).normalized().y) < 0.99 else Vector3.FORWARD)
	side.current = true
	await h.shot(id)
	main.view.camera.current = true
	main.hud.visible = true
	main.view._hand.visible = true
	main.set_physics_process(true)

func still(id: String) -> void:
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func throw() -> int:
	_since = r.news_count
	h.button(true)
	for i in 30:
		await physics_frame
		if r.news.any(func(n: Dictionary) -> bool: return int(n["seq"]) > _since and n["kind"] == "fired"):
			break
	h.button(false)
	return r.tick

func burst() -> Dictionary:
	for i in 700:
		if r.flying.is_empty():
			break
		await physics_frame
	for i in range(r.news.size() - 1, -1, -1):
		if r.news[i]["kind"] == "blast" and int(r.news[i]["seq"]) > _since:
			return r.news[i]
	ok(false, "it burst")
	return {"at": [0, 0, 0], "by": "", "of": 0, "tick": r.tick}

func same() -> void:
	at(-4.0, -9.4, 0.1, 0.8)
	await h.ticks(20)
	var had: int = r.harvested
	var says := Throw.lands(r)
	var before := _drawn
	await throw()
	var got := await burst()
	var lasted: int = int(got["tick"]) - int(got["flight"]["fired"])
	ok(Vector3(got["at"][0], got["at"][1], got["at"][2]).distance_to(says["at"]) < 0.0001 and lasted == says["ticks"] and r.harvested - had == int(got["of"]) and int(got["of"]) > 0, "%d pictures in a flight of %d ticks: it ends where and when the rules said before it left, %s, and cuts %d" % [_drawn - before, lasted, got["at"], got["of"]])

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	process_frame.connect(func() -> void: _drawn += 1)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	main.set_qa(true)
	r = main.rules
	r.pen_at = r.PEN_GONE
	r.data["player"]["carry"] = 1000000
	side = Camera3D.new()
	side.fov = 55.0
	side.far = 400.0
	root.add_child(side)
	r.hold("rocket")
	await h.ticks(40)
	if OS.get_environment("ONLY") == "throw":
		await same()
		print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
		await h.end(failures)
		return
	# what one sees who throws it: up, over the corn, and down
	at(-4.0, -9.4, 0.0, 0.62)
	await h.ticks(30)
	await still("10_looking_up")
	var began := await throw()
	for t: int in [3, 14, 40, 70, 100]:
		while r.tick < began + t:
			await physics_frame
		await still("11_%03d_ticks" % t)
	var got := await burst()
	for t: int in [2, 7, 16, 30]:
		while r.tick < int(got["tick"]) + t:
			await physics_frame
		await still("12_down_%02d" % t)
	ok(got["by"] == "ground" and int(got["of"]) > 40, "thrown up at 36 degrees: %d plants, %.1f m away" % [got["of"], Vector3(got["at"][0], got["at"][1], got["at"][2]).distance_to(r.pos)])
	# level, and at the feet
	await h.ticks(60)
	at(-4.0, -9.0, 0.35, -0.12)
	await h.ticks(30)
	await throw()
	got = await burst()
	for t: int in [2, 7, 16]:
		while r.tick < int(got["tick"]) + t:
			await physics_frame
		await still("20_ahead_%02d" % t)
	ok(int(got["of"]) >= 40, "a little below level: %d plants" % got["of"])
	at(-20.0, -40.0, 0.35, -1.3)
	await h.ticks(30)
	var had: int = r.harvested
	await throw()
	got = await burst()
	for t: int in [1, 4, 9, 18]:
		while r.tick < int(got["tick"]) + t:
			await physics_frame
		await still("21_at_the_feet_%02d" % t)
	ok(r.harvested > had, "at one's own feet: %d plants round the player, who stands as before" % (r.harvested - had))
	# the arc from the side: one throw at eight moments
	for row: Array in [["steep", 1.1], ["middle", 0.7], ["level", 0.0]]:
		at(-4.0, -9.4, 0.0, row[1])
		var says := Throw.lands(r)
		var look := Basis.from_euler(Vector3(r.pitch, 0, 0))
		var nose: Vector3 = r.eye() + look * Vector3(0.16, -0.12, -0.8)
		var way := look * Vector3(0, 0, -float(r.data["rocket"]["speed_mps"]))
		await h.ticks(2)
		main.set_physics_process(false)
		r.flying = []
		for k in 8:
			r.flying.append({"from": [nose.x, nose.y, nose.z], "way": [way.x, way.y, way.z], "drop": float(r.data["rocket"]["drop_mps2"]), "fired": r.tick - int(float(says["ticks"]) * (k + 0.5) / 8.0)})
		main.view._flights.show_tick()
		var mid: Vector3 = (nose + says["at"]) * 0.5
		var wide: float = nose.distance_to(says["at"])
		await from(mid + Vector3(maxf(14.0, wide * 0.95), 5.0 + wide * 0.18, 0), mid + Vector3(0, wide * 0.10 + 1.0, 0), "30_arc_" + String(row[0]))
		r.flying = []
	# one burst from four sides
	at(-4.0, -9.4, 0.0, 0.25)
	await h.ticks(30)
	r.ready_at = 0
	for view: Array in [["side", Vector3(15, 5, 0)], ["behind", Vector3(0, 7, 17)], ["above", Vector3(0, 24, 0.1)], ["low", Vector3(-11, 1.2, 9)]]:
		await throw()
		got = await burst()
		while r.tick < int(got["tick"]) + 9:
			await physics_frame
		var mid := Vector3(got["at"][0], got["at"][1], got["at"][2])
		await from(mid + view[1], mid + Vector3(0, 1.0, 0), "40_burst_" + String(view[0]))
		while r.tick < int(got["tick"]) + 60:
			await physics_frame
		if view[0] == "above":
			await from(mid + Vector3(0, 24, 0.1), mid, "41_what_is_left")
		at(r.pos.x + 13.0, r.pos.z, 0.0, 0.25)
		await h.ticks(30)
	# a hillside, the house, the river
	for row: Array in [["hill", -127.6, 58.0, -PI * 0.5, 0.05, "ground"], ["roof", 0.0, -2.5, PI, 0.62, "wall"], ["wall", 0.0, 7.4, PI, 0.05, "wall"]]:
		at(row[1], row[2], row[3], row[4])
		await h.ticks(30)
		r.ready_at = 0
		await throw()
		got = await burst()
		while r.tick < int(got["tick"]) + 6:
			await physics_frame
		await still("50_" + String(row[0]))
		ok(got["by"] == row[5], "on the %s: %s" % [row[0], got["by"]])
		if row[0] == "hill":
			var mid := Vector3(got["at"][0], got["at"][1], got["at"][2])
			await from(mid + Vector3(-9, 6, 9), mid, "51_hill_from_the_side")
	at(4.2, 8.2, PI, 0.22)                                 # what the board behind its stand says
	await h.ticks(30)
	await still("60_the_board")
	await from(Vector3(1.5, 2.2, 8.4), Vector3(1.5, 2.2, 13.0), "61_the_boards")
	r.hold("rocket")
	await same()
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
