extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 41 (#274), seen: the roads and trails, the hills and what stands on them, at the height of who walks there. Rendered: tests/play.sh ways_frames
## (SIZE=1600x720 for a phone's shape). FIXTURE: a QA run, the places are set. What begins with `z` is NOT what a player sees.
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

## Standing at a place, looking at another.
func look(from: Vector2, to: Vector2, id: String, pitch := 0.0) -> void:
	r.pos = Vector3(from.x, r.ground(from), from.y)
	r.going = Vector2.ZERO
	r.yaw = atan2(from.x - to.x, from.y - to.y)
	r.pitch = pitch
	main.view.resync()
	await h.ticks(8)
	main.set_physics_process(false)
	await h.shot(id)
	main.set_physics_process(true)

func above(eye: Vector3, to: Vector3, id: String) -> void:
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

func way(id: String) -> PackedVector2Array:
	return r.plan.ways.filter(func(w: Dictionary) -> bool: return w["id"] == id)[0]["line"]

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	r = main.rules
	main.set_physics_process(false)
	await h.shot("00_a_new_farm")
	main.set_physics_process(true)
	main.set_qa(true)
	side = Camera3D.new()
	side.fov = 60.0
	side.far = 700.0
	root.add_child(side)
	await look(Vector2(0, 1.5), Vector2(33, -50), "01_over_the_fence_to_the_mill", 0.10)
	r.pen_at = r.PEN_GONE
	r.data["player"]["carry"] = 1000000
	r.guide = 8
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}
	r._fence_up()
	main.view.fences.resync()
	await look(Vector2(0, -2.0), Vector2(33, -50), "02_when_the_fence_is_gone")
	await look(Vector2(0, -2.0), Vector2(40, 40), "03_the_other_way")
	await look(Vector2(10.5, -3.0), Vector2(30, -6), "04_the_east_road", -0.15)
	# along each road and trail: a third of the way in, looking on along it
	for w: Dictionary in r.plan.ways:
		var line: PackedVector2Array = w["line"]
		var i := line.size() / 3
		await look(line[i], line[mini(i + 6, line.size() - 1)], "10_%s" % w["id"], -0.12)
	var mill: Dictionary = r.landmarks.filter(func(l: Dictionary) -> bool: return l["kind"] == "windmill")[0]
	var light: Dictionary = r.landmarks.filter(func(l: Dictionary) -> bool: return l["kind"] == "lighthouse")[0]
	await look(Vector2(mill["x"], mill["z"]) + Vector2(-3, 14), Vector2(mill["x"], mill["z"]), "20_the_mill", 0.18)
	await look(Vector2(mill["x"], mill["z"]) + Vector2(-2, 5), Vector2(0, 0), "21_from_the_mill", -0.08)
	await look(Vector2(light["x"], light["z"]) + Vector2(-16, 8), Vector2(light["x"], light["z"]), "22_the_light", 0.22)
	await look(Vector2(37, 34), Vector2(39, 41), "23_up_the_knoll", 0.05)
	await look(Vector2(38, 38), Vector2(0, 0), "24_from_the_knoll", -0.05)
	h.key(KEY_M, true)
	await h.ticks(3)
	h.key(KEY_M, false)
	await h.ticks(10)
	await h.shot("30_the_map")
	h.key(KEY_M, true)
	await h.ticks(3)
	h.key(KEY_M, false)
	await h.ticks(4)
	await above(Vector3(10, 70, 40), Vector3(8, 0, -14), "z1_the_yard_from_above")
	await above(Vector3(-52, 46, -46), Vector3(-52, 0, -60), "z2_the_crossroads_from_above")
	ok(h.shots > 0 and h.flat.is_empty(), "%d pictures were taken, and there is something to be seen in each: %s" % [h.shots, h.flat])
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	quit(0 if failures == 0 else 1)
