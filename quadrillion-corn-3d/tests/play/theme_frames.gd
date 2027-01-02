extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 56 (#289): everything a theme dresses, in one row of pictures: the title, what lies on the glass, every page, and the world from the places where most
## of its kinds of things are seen. Always the same places and the same tick, so that two themes, or two versions, can be laid beside each other.
## Rendered: tests/play.sh theme_frames      THEME=neon_corn: in that one, its pack and all; THEME=res://tests/themes/grey.tres: a profile by itself      ONLY=title,map: these only
## With THEME=res://tests/themes/grey.tres every colour of the game has to be gone: what still has one was not asked of the theme (src/theme/look.gd).
## FIXTURE throughout: nobody walks; the player is put there, and money, tools, keys and robots are given.
const Hands := preload("res://tests/play/hands.gd")
const COLOURED := 0.10                     # a point whose brightest and darkest parts are farther apart than this has a colour
const MOST := 200000                       # triangles, in any theme (design/THEMES.md)
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0
var rows := {}
var only: Array = Array(OS.get_environment("ONLY").split(",", false))
var theme := OS.get_environment("THEME")
var grey := theme.ends_with("grey.tres")

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

## What the picture looks like, saved whole: a theme is compared point by point.
func snap(id: String, frames := 3) -> void:
	if not only.is_empty() and id not in only:
		return
	main.set_physics_process(false)
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var seen := root.get_texture().get_image()
	seen.save_png("%s/%s.png" % [OS.get_environment("PLAY_OUT"), id])
	var many := 0
	var most := 0.0
	var where := Vector2i.ZERO
	var dark := 1.0
	var bright := 0.0
	for y in range(0, seen.get_height(), 2):
		for x in range(0, seen.get_width(), 2):
			var c := seen.get_pixel(x, y)
			var apart := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			many += 1 if apart > COLOURED else 0
			dark = minf(dark, c.get_luminance())
			bright = maxf(bright, c.get_luminance())
			if apart > most:
				most = apart
				where = Vector2i(x, y)
	rows[id] = {"coloured": snappedf(100.0 * many * 4 / (seen.get_width() * seen.get_height()), 0.01), "most": snappedf(most, 0.01), "at": str(where), "triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), "calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
	print("PLAY %s %s" % [id, JSON.stringify(rows[id])])
	ok(bright - dark > 0.3 and int(rows[id]["triangles"]) in range(1, MOST + 1), "%s: there is something to be seen (from %.2f to %.2f), of %d triangles" % [id, dark, bright, rows[id]["triangles"]])
	if id == "map":
		ok(int(rows[id]["calls"]) <= 220, "the open map is drawn with %d commands, and not with one for each of its strokes (756 before #295)" % rows[id]["calls"])
	if grey:
		ok(many == 0, "%s: no colour is left that the theme was not asked for (%d points, the strongest %.2f at %s)" % [id, many * 4, most, where])
	main.set_physics_process(true)

func see(id: String, from: Vector2, to: Vector2, high := 1.2, wait := 20) -> void:
	if not only.is_empty() and id not in only:
		return
	var y: float = r.ground(from)
	r.pos = Vector3(from.x, y, from.y)
	r.going = Vector2.ZERO
	r.yaw = atan2(from.x - to.x, from.y - to.y)
	r.pitch = atan2(r.ground(to) + high - y - 1.62, from.distance_to(to))
	main.show_now()
	await h.ticks(wait)
	await snap(id)

func at2(d: Dictionary) -> Vector2:
	return Vector2(float(d["x"]), float(d["z"]))

func fell(id: String, share: float) -> void:
	for k in r.field.clusters.size():
		if r.field.clusters[k]["id"] == id:
			var cells: PackedInt32Array = r.field.cells_of(k)
			for i in int(cells.size() * share):
				if r.field.hp[cells[i]] != 0:
					r.field.hp[cells[i]] = 0
					r.field.cut[k] += 1
			if share >= 1.0:
				r._find(k, "done")
				r.cleared_at[id] = r.tick
				r._count_up()
				r._done(k)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = true
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	main.settings.calm = true
	if theme != "":
		if theme.begins_with("res://"):
			var dress: RefCounted = load("res://src/theme/dress.gd").of(load(theme))
			ok(dress.wrong.is_empty(), "the theme can be worn: %s" % "; ".join(dress.wrong))
			await main.put_on(dress)
		else:                                  # one that is made: with its pack, as a player gets it
			main.wardrobe.wear(StringName(theme))
			for i in 3000:
				if main.wardrobe.busy():
					await process_frame
			ok(main.wardrobe.worn() == StringName(theme), "it is worn: %s" % main.wardrobe.worn())
	if grey:
		main.sheet.themes.modulate.a = 0.0    # (the picture on that button is of a theme, and has its colours: #290)
	r = main.rules
	main.view._round = 6.0
	main.view.set_process(false)
	await h.ticks(12)
	main.view._round = 6.0
	await snap("title")
	main.title._to("new")
	await h.ticks(4)
	main.view._round = 6.0
	await snap("saves")
	main.set_paused(true)
	for i in 8:
		await process_frame
	await snap("settings", 20)
	main.set_paused(false)
	main.choose(1, true)
	await h.ticks(4)
	r = main.rules
	main.catch_mouse()
	# the enclosure a farm begins in, its key and its gate
	r.guide = 2
	await see("pen", Vector2(0.4, -9.4), Vector2(0.4, 3.0), 1.4, 40)
	r.guide = r.asks.size()
	r.pen_at = r.PEN_GONE
	main.world_open = true
	main.set_qa(true)
	r = main.rules
	r.guide = r.asks.size()
	r.corn = 17
	r.cents = 123456
	await see("yard", Vector2(0.4, -8.4), Vector2(0.4, 3.0), 2.0)
	await see("shop", Vector2(-1.4, 3.6), Vector2(-2.6, 7.6), 1.2, 30)
	var machine := at2(r.data["machine"])
	await see("machine", machine + Vector2(1.9, -1.9), machine, 1.4, 90)
	var stall := at2(r.data["stall"])
	await see("stall", stall + Vector2(-2.6, -2.8), stall, 1.3, 40)
	fell("start", 1.0)
	fell("nw_100", 0.5)
	r.cents = 5000000
	r.own_robot()
	r.porter = true
	main.show_now()
	await h.ticks(30)
	await snap("feast")
	var shed: Vector2 = r.shed_at()
	await see("robots", shed + Vector2.from_angle(shed.angle_to_point(Vector2(0.0, -2.0))) * 4.4, shed, 0.7, 40)
	for kind: String in ["great_oak", "pine", "palm", "boulder", "windmill", "lighthouse"]:
		for l: Dictionary in r.landmarks:
			if l["kind"] == kind:
				var there := at2(l)
				await see(kind, there + Vector2(-0.62, -0.78) * {"boulder": 4.0, "windmill": 15.0, "lighthouse": 17.0, "great_oak": 11.0}.get(kind, 8.0), there, {"boulder": 0.6, "windmill": 5.0, "lighthouse": 6.0, "great_oak": 3.6}.get(kind, 2.6))
				break
	var gate: Vector2 = r.plan.gate_place(r.plan.gates[0])["at"]
	await see("gate", gate + Vector2(-2.6, 5.4), gate, 1.5)
	await see("shore", Vector2(14.0, -100.0) * r.field.cell + Vector2(-8.0, 6.0), Vector2(14.0, -110.0) * r.field.cell, -0.4)
	var big: Dictionary = r.field.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 7000)[0]
	var foot: Vector2 = r.field.centre(h.nearest_plant(at2(big) + Vector2(40, 40)))
	var out := (foot - at2(big)).normalized()
	await see("corn", foot + out * 1.5, foot, 1.2)
	for id: int in r.field.cells_of(r.field.clusters.find(big)):
		var q: Vector2 = r.field.centre(id) - foot
		if q.length() < 4.0:
			r.field.hp[id] = clampi(int(r.field.full * (0.55 + q.dot(out.orthogonal()) * 0.16)), 1, r.field.full)
	await see("hurt", foot + out * 3.4, foot, 1.2)
	# what each tool looks like at work
	r.corn = 30
	for tool: String in ["hand", "rake", "vacuum", "gun", "rocket"]:
		if only.is_empty() or "held_" + tool in only:
			r.hold(tool)
			await see("held_" + tool, foot + out * (1.5 if tool != "rocket" else 7.0), foot, 1.2, 40)
			main.set_physics_process(true)
			h.button(true)
			await h.ticks(30 if tool != "rocket" else 64)
			h.button(false)
			await snap("works_" + tool) if only.is_empty() else null
	await h.ticks(200)
	# the pages
	await see("map_from", Vector2(0.4, -8.4), Vector2(0.4, 3.0), 2.0)
	main._press("map")
	await h.ticks(20)
	await snap("map", 20)
	main._press("map") if main.page == "map" else null
	await h.ticks(4)
	for u: Dictionary in r.data["upgrades"]:       # the first level of each, so that every page has something on it
		if r.level(u["id"]) == 0:
			r.owned[u["id"]] = 1
	main._press("upgrades")
	await h.ticks(80)
	await snap("upgrades", 20)
	main.tree.pin(main.tree._on_page()[0]["id"])
	await h.ticks(20)
	await snap("card", 20)
	for t: String in main.tree._tabs:
		main.tree.turn_to(t)
		await h.ticks(60)
		await snap("tab_" + t, 20)
	main._go_on()
	await h.ticks(4)
	main.set_paused(true)
	await snap("pause", 20)
	main.set_paused(false)
	main.touch.visible = true
	await see("fingers", Vector2(0.4, -8.4), Vector2(0.4, 3.0), 2.0)
	print("play OK" if failures == 0 else "play FAILED: %d" % failures)
	h.write(OS.get_environment("PLAY_OUT") + "/theme_frames.json", {"views": rows})
	await h.end(1 if failures > 0 else 0)
