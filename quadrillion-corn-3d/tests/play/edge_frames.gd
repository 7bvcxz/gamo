extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 40 (#273), seen: where fields end, and the gates' locks. Rendered: tests/play.sh edge_frames     (SIZE=1600x720 for a phone's shape)
## FIXTURE: a QA run, the places and the keys are set. `above` and `beside` are NOT what a player sees.
const Hands := preload("res://tests/play/hands.gd")
var failures := 0
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var side: Camera3D = null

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
	main.view.resync()

func shot(id: String) -> void:
	await h.ticks(8)
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func from(eye: Vector3, to: Vector3, id: String) -> void:
	main.set_physics_process(false)
	main.hud.visible = false
	main.view._hand.visible = false
	side.look_at_from_position(eye, to, Vector3.UP if absf((to - eye).normalized().y) < 0.98 else Vector3.FORWARD)
	side.current = true
	await h.shot(id)
	main.view.camera.current = true
	main.hud.visible = true
	main.view._hand.visible = true
	main.set_physics_process(true)

## Outside a field's edge, some metres from it, on the side of the world's middle: [place, the way to the field's middle].
func before(id: String, far: float) -> Array:
	var c: Dictionary = r.field.clusters.filter(func(x: Dictionary) -> bool: return x["id"] == id)[0]
	var k: int = r.field.clusters.find(c)
	var mid := Vector2(c["x"], c["z"])
	var out := (Vector2.ZERO - mid).normalized() if mid.length() > 1.0 else Vector2.UP
	var p := mid
	while r.field.cluster_of[r.field.at(p)] == k + 1:
		p += out * 0.4
	return [p + out * far, -out]

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	await shot("00_a_new_farm")
	main.set_qa(true)
	r = main.rules
	r.pen_at = r.PEN_GONE
	r.data["player"]["carry"] = 1000000
	r.guide = 8
	side = Camera3D.new()
	side.fov = 60.0
	side.far = 500.0
	root.add_child(side)
	await h.ticks(20)
	for row: Array in [["f01", 3.0, -0.35], ["f01", 14.0, -0.06], ["f04", 40.0, 0.0], ["f04", 5.0, -0.25], ["f05", 12.0, -0.10], ["f07", 6.0, -0.2], ["f08", 4.0, -0.30], ["f10", 8.0, -0.15], ["f12", 25.0, -0.05], ["f13", 5.0, -0.25]]:
		var b := before(row[0], row[1])
		at(b[0].x, b[0].y, atan2(-b[1].x, -b[1].y), row[2])
		await shot("10_%s_from_%02d_m" % [row[0], int(row[1])])
	var c: Dictionary = r.field.clusters[0]
	var between: Vector2 = r.field.centre(r.field.at(Vector2(c["x"], c["z"]))) + Vector2(0.4, 0.4)
	at(between.x, between.y, 0.5, -0.05)
	await shot("11_within_a_field")
	await from(Vector3(0, 60, 14), Vector3(0, 0, -14), "20_the_yard_from_above")
	await h.ticks(4)
	# where two fields touch
	var f: RefCounted = r.field
	for e: Array in main.view.Edges.of(f):
		var beyond: int = int(e[0]) + e[1].x + e[1].y * int(f.grid)
		if f.cluster_of[beyond] != 0:
			var m: Vector2 = f.centre(e[0])
			await from(Vector3(m.x, r.ground(m) + 34.0, m.y + 10.0), Vector3(m.x, r.ground(m), m.y), "21_two_fields_touch")
			break
	# the steepest place where a field ends: the furrow lies on the slope and in nothing
	var steep := 0.0
	var there: Array = []
	for e: Array in main.view.Edges.of(f):
		var m: Vector2 = f.centre(e[0])
		var rise: float = absf(r.ground(m + Vector2(e[1]) * 1.2) - r.ground(m - Vector2(e[1]) * 1.2)) + absf(r.ground(m + Vector2(e[1]).orthogonal() * 1.2) - r.ground(m - Vector2(e[1]).orthogonal() * 1.2))
		if rise > steep:
			steep = rise
			there = [m, Vector2(e[1])]
	var foot: Vector2 = there[0] + there[1] * 4.0 + there[1].orthogonal() * 2.0
	at(foot.x, foot.y, atan2(there[1].x, there[1].y), -0.30)
	await shot("22_the_steepest_edge")
	await from(Vector3(foot.x, r.ground(foot) + 7.0, foot.y) + Vector3(there[1].x, 0, there[1].y) * 6.0, Vector3(there[0].x, r.ground(there[0]), there[0].y), "23_the_steepest_edge_from_beside")
	h.key(KEY_M, true)
	await h.ticks(3)
	h.key(KEY_M, false)
	await h.ticks(10)
	await h.shot("24_the_map")
	h.key(KEY_M, true)
	await h.ticks(3)
	h.key(KEY_M, false)
	await h.ticks(4)
	# the first gate: locked, tried, with the key, opening, open
	var g: Dictionary = r.plan.gate_place(r.plan.gates[0])
	var t: Vector2 = g["through"]
	var yaw := atan2(-t.x, -t.y)
	at((g["at"] - t * 14.0).x, (g["at"] - t * 14.0).y, yaw, 0.03)
	await shot("30_the_gate_from_14_m")
	at((g["at"] - t * 2.3).x, (g["at"] - t * 2.3).y, yaw, -0.12)
	await shot("31_locked")
	for id: String in ["f00", "f01", "f02", "f03"]:            # FIXTURE: fields done, by the rules' own ledger
		var k: int = f.clusters.find_custom(func(x: Dictionary) -> bool: return x["id"] == id)
		for cell: int in f.cells_of(k):
			if f.standing(cell):
				f.hp[cell] = 1
				r._blow(cell, {"plant": cell, "first": cell, "of": 1, "by": "hand", "yaw": 0.0})
	ok(r.keys_held() > 0, "a key in the pocket")
	await h.ticks(700)
	at((g["at"] - t * 14.0).x, (g["at"] - t * 14.0).y, yaw, 0.03)
	await shot("32_with_the_key_from_14_m")
	at((g["at"] - t * 2.3).x, (g["at"] - t * 2.3).y, yaw, -0.12)
	await shot("33_with_the_key")
	await h.ticks(20)
	h.button(true)
	await h.ticks(2)
	h.button(false)
	var opened: int = r.tick
	ok(r.gate_state(0) == r.OPEN, "a press turns it")
	for n: int in [4, 9, 16, 24, 40]:
		while r.tick < opened + n:
			await physics_frame
		main.set_physics_process(false)
		await h.shot("34_opens_%02d" % n)
		main.set_physics_process(true)
	at((g["at"] - t * 9.0).x, (g["at"] - t * 9.0).y, yaw, 0.0)
	await shot("35_open_from_9_m")
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
