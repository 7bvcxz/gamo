extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 11: the same views every time, to be laid beside each other before and after a change of the picture, and what each costs to draw. QA access and FIXTURE
## places throughout: nothing here is earned. Rendered by software GL: draw calls and triangles are the game's, the milliseconds are this machine's.
##   tests/play.sh views        SIZE=1266x585 or SIZE=585x1266: a phone's shapes, with the thumbs' buttons
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var rows: Array = []
var number := 0

func _initialize() -> void:
	run.call_deferred()

func at(x: float, z: float, yaw: float, pitch := -0.08) -> void:
	var r: RefCounted = main.rules
	r.pos = Vector3(x, 0, z)
	r.going = Vector2.ZERO
	r.yaw = yaw
	r.pitch = pitch
	main.show_now()

func view(id: String, wait := 24) -> void:
	thumbs()
	await h.ticks(wait)
	await snap(id)

## The play strikes with a mouse, which takes the thumbs' buttons away: on a phone's shape they are put back.
func thumbs() -> void:
	main.touch.visible = root.size.x != 1280

## The picture as it is in this very tick, and its cost while it stands.
func snap(id: String) -> void:
	thumbs()
	await physics_frame
	await physics_frame
	main.set_physics_process(false)
	await process_frame
	await process_frame
	var ms: Array = []
	var last := Time.get_ticks_usec()
	for i in 24:
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
	ms.sort()
	number += 1
	rows.append({"view": id, "ms_p50": snappedf(ms[12], 0.1), "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)})
	print("PLAY %s" % JSON.stringify(rows.back()))
	await h.shot("%02d_%s" % [number, id])
	main.set_physics_process(true)

func cut(where: Callable) -> void:
	var f: RefCounted = main.rules.field
	for id in f.hp.size():
		if f.hp[id] > 0 and where.call(f.centre(id)):
			f.hit(id, 100)

func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	main.set_qa(true)
	var r: RefCounted = main.rules
	await view("spawn", 40)
	at(0.4, -8.4, PI, 0.02)
	await view("yard_and_house")
	at(float(r.data["machine"]["x"]) + 3.3, float(r.data["machine"]["z"]) + 1.8, 1.05, -0.05)
	r.corn = 30
	await view("popcorn_maker", 100)
	at(float(r.data["stall"]["x"]) - 3.0, float(r.data["stall"]["z"]) + 2.2, -0.93, -0.03)
	await view("stall")
	r.popcorn = 40
	await view("stall_sale", 22)
	at(0.0, 5.6, PI, -0.10)
	r.cents = 60000
	await view("shop")
	var big: Dictionary = r.field.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 10000)[0]
	cut(func(p: Vector2) -> bool: return p.distance_to(Vector2(big["x"], big["z"])) < 1.0)
	at(big["x"], big["z"], 0.7)
	await view("dense_field")
	at(big["x"], big["z"], 0.7 + PI)
	await view("dense_field_to_the_sun")
	at(0.4, -8.6, 0.0)
	h.button(true)
	await h.ticks(75)
	await snap("hand_strikes")
	h.button(false)
	await h.ticks(70)
	cut(func(p: Vector2) -> bool: return p.y < -8.0 and p.y > -34.0 and absf(p.x - 2.0 * sin(p.y * 0.16)) < 2.2)
	at(0.0, -9.0, 0.0)
	await view("cleared_path")
	at(1.6, -31.0, PI)
	await view("cleared_path_back")
	at(5.6, -8.7, 0.0)
	r.hold("rake")
	await h.ticks(30)
	h.button(true)
	await h.ticks(8)
	await snap("rake")
	h.button(false)
	await h.ticks(80)
	at(-5.6, -8.7, 0.0)
	r.hold("vacuum")
	await h.ticks(30)
	h.button(true)
	await h.ticks(95)
	await snap("vacuum")
	h.button(false)
	await h.ticks(60)
	at(6.4, 4.0, -2.35, -0.02)
	r.hold("gun")
	r.corn = 30
	await h.ticks(30)
	h.button(true)
	await h.ticks(62)
	await snap("gun")
	h.button(false)
	at(-11.0, -6.0, 0.35, -0.04)
	r.hold("rocket")
	await view("rocket_ready", 40)
	h.button(true)
	await h.ticks(20)
	h.button(false)
	while r.flying.is_empty() == false:
		await physics_frame
	await h.ticks(3)
	await snap("rocket_burst")
	await h.ticks(12)
	await snap("rocket_after")
	at(9.6, -8.6, 0.0)
	await h.ticks(110)
	h.button(true)
	await h.ticks(4)
	h.button(false)
	while r.flying.is_empty() == false:
		await physics_frame
	await h.ticks(14)
	await snap("rocket_near")
	r.owned = {}
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = maxi(1, u["cents"].size() - 1)
	r._add_up()
	main._press("upgrades")
	await view("upgrades", 90)
	main._go_on()
	main.set_paused(true)
	main.show_now()
	await process_frame
	await snap("paused")
	print("play OK")
	var out := FileAccess.open(OS.get_environment("PLAY_OUT") + "/views.json", FileAccess.WRITE)
	out.store_string(JSON.stringify({"size": str(root.size), "rows": rows}, "  "))
	out.close()
	await h.end(0)
