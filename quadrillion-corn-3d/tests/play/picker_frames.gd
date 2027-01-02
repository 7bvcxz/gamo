extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 63 (#296): the page of all tools and the row on the glass as they look. FIXTURE: the fourteen tools that are designed and not made are tools of
## this run, each a rake by another name (tests/test_arsenal.gd with_all): the game has five.
## Rendered: tests/play.sh picker_frames      SIZE=1280x720 | 960x432 (a phone that lies) | 720x1280      FINGERS=1: as on a phone      THEME=<id>
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func with_all(d: Dictionary) -> void:
	for p: Dictionary in d["arsenal"]["planned"]:
		var t: Dictionary = p.duplicate()
		t["act"] = "rows"
		t["icon"] = ["rake", "vacuum", "gun", "rocket", "magnet", "sweep", "blast"][d["tools"].size() % 7]
		t["shape"] = "rake"
		d[t["id"]] = d["rake"].duplicate(true)
		d["tools"].append(t)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.data_change = with_all
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	main.settings.calm = true
	var fingers := OS.get_environment("FINGERS") == "1"
	await h.ticks(20)
	var theme := OS.get_environment("THEME")
	if theme != "":
		main.set_paused(true)                  # a theme is put on while the game stands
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
	r.cents = 260000
	main.touch.visible = fingers
	main.hud.for_fingers(fingers) if main.hud.has_method("for_fingers") else null
	await h.ticks(10)
	await h.shot("01_row_of_five")
	var bar: Control = main.hud.bar
	ok(not bar.has_more() and not bar.has_spare(), "with the five first tools the row is the five and nothing more")
	main._press("tools")
	await h.ticks(12)
	await h.shot("02_page_nothing_owned")
	var pick: Control = main.picker
	var glass := Rect2(Vector2.ZERO, main.glass.size).grow(0.5)
	var least := 56.0
	ok(pick.visible and pick.cells.size() == 19 and pick.cells.values().all(func(c: Rect2) -> bool: return glass.encloses(Rect2(pick.global_position + c.position, c.size)) and c.size.x >= least),
		"the page has all nineteen on the glass (%s), none smaller than %d: %d in a row, each %d wide" % [main.glass.size, least, pick.across(), pick.cells.values()[0].size.x])
	main._go_on()
	for id: String in ["rake", "vacuum", "crescent_scythe", "chain_spark", "orbit_reapers", "solar_lance"]:
		r.tools[id] = true
	r.hold("orbit_reapers")
	await h.ticks(30)
	await h.shot("03_row_with_spare_and_grid")
	var counts: Rect2 = (main.hud.bags as Control).get_global_rect()
	ok(bar.has_more() and bar.has_spare() and Rect2(Vector2.ZERO, main.glass.size).encloses(bar.get_global_rect()) and not bar.get_global_rect().intersects(counts),
		"with one more in the hand the row has its place to spare and the grid, lies on the glass and not on the two numbers that are carried: %s, %s" % [bar.get_global_rect(), counts])
	main._press("tools")
	await h.ticks(12)
	await h.shot("04_page_six_owned")
	ok(pick.order.slice(0, 7) == ["hand", "rake", "vacuum", "orbit_reapers", "solar_lance", "crescent_scythe", "chain_spark"], "the player's seven first: %s" % [pick.order.slice(0, 7)])
	pick.take("frost_bloom")
	await h.ticks(6)
	await h.shot("05_not_the_players")
	main._go_on()
	# the house with eighteen stands
	r.pos = Vector3(0.0, 0.0, 5.6)
	r.yaw = PI
	r.pitch = -0.12
	r.going = Vector2.ZERO
	main.view.resync()
	await h.ticks(30)
	await h.shot("06_house_from_the_door")
	r.pos = Vector3(0.0, 0.0, 9.8)
	r.yaw = PI * 0.5
	main.view.resync()
	await h.ticks(30)
	await h.shot("07_house_left")
	r.yaw = -PI * 0.5
	main.view.resync()
	await h.ticks(30)
	await h.shot("08_house_right")
	await h.end(failures)
