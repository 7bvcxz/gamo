extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 54 (#287): each kind of thing in the world as a player sees it standing before it, always from the same places, to be laid beside the same picture of
## another version, and what each view costs to draw. Rendered: tests/play.sh looks      SIZE=844x390 for a phone's shape
## It uses only what older versions have as well. FIXTURE throughout: nobody walks, the player is put there, and money, tools and robots are given.
## Each view has to stay within what a picture may cost, and in some of them what things are made of has to be seen, without a change of the colours' mean.
## ONLY=oak,house: these only. SOME=1: a few that have most of what there is, for the fast lane. HUD=1 leaves what lies on the glass. PARTS=1 says what each part of the world adds to a view.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var rows: Array = []
var failures := 0
const TRIANGLES := 200000                  # what a picture may cost (design/DESIGN.md, 39)
const CALLS := 220
const GRAINED := ["house", "stall", "oak", "pine", "boulder", "lighthouse", "gate", "corn_near", "held_rake"]
var only: Array = ["house", "oak", "boulder", "lighthouse", "corn_row", "gate", "robots", "rake", "rocket"] if OS.get_environment("SOME") == "1" else Array(OS.get_environment("ONLY").split(",", false))

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

## Everything that is drawn with a grain (an older version has none).
func grained(from: Node, into := {}) -> Dictionary:
	for n: Node in from.get_children(true):
		if n is GeometryInstance3D:
			var mesh: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh != null else null)
			var all: Array = [n.material_override]
			if mesh != null:
				for i in mesh.get_surface_count():
					all.append(mesh.surface_get_material(i))
			for m: Material in all:
				if m is ShaderMaterial and m.get_shader_parameter("matters") != null:
					into[m] = m.get_shader_parameter("matters")
		grained(n, into)
	return into

## The same picture with the grain and without: how much of it is another, and how much lighter or darker it is in the mean.
func grain_shows(id: String) -> void:
	var all := grained(main)
	if all.is_empty():
		return
	main.set_process(false)
	var seen: Array[Image] = []
	for there: bool in [true, false, true]:
		for m: ShaderMaterial in all:
			var is_now: PackedVector4Array = all[m].duplicate()
			for i in is_now.size():
				is_now[i].w *= 1.0 if there else 0.0
			m.set_shader_parameter("matters", is_now)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		seen.append(root.get_texture().get_image())
	main.set_process(true)
	var other := 0
	var points := 0
	var lighter := 0.0
	for y in range(0, seen[0].get_height(), 2):
		for x in range(0, seen[0].get_width(), 2):
			var with := seen[0].get_pixel(x, y)
			var without := seen[1].get_pixel(x, y)
			points += 1
			if with == seen[2].get_pixel(x, y) and with != without:
				other += 1
				lighter += with.get_luminance() - without.get_luminance()
	lighter /= maxf(1.0, other)
	ok(other > points * 0.03 and absf(lighter) < 0.02, "%s: %.0f%% of the picture shows what things are made of, and is %+.3f lighter by it" % [id, 100.0 * other / points, lighter])

func used() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0.0
	var parts := f.get_line().get_slice(") ", 1).split(" ")
	return (float(parts[11]) + float(parts[12])) / 100.0

## The eye at `from`, turned to `to`, which is `high` metres over the ground there.
func see(id: String, from: Vector2, to: Vector2, high := 1.2, wait := 20) -> void:
	if not only.is_empty() and id not in only:
		return
	var y: float = r.ground(from)
	r.pos = Vector3(from.x, y, from.y)
	r.going = Vector2.ZERO
	r.yaw = atan2(from.x - to.x, from.y - to.y)
	r.pitch = atan2(r.ground(to) + high - y - 1.62, from.distance_to(to))
	main.view.resync()
	await h.ticks(wait)
	await snap(id)

func snap(id: String) -> void:
	main.hud.visible = OS.get_environment("HUD") == "1"
	main.set_physics_process(false)
	await process_frame
	await process_frame
	var from := used()
	for i in 20:
		await process_frame
		await RenderingServer.frame_post_draw
	rows.append({"view": id, "cpu_ms": snappedf((used() - from) / 0.020, 0.1), "draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), "triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))})
	print("PLAY %s" % JSON.stringify(rows.back()))
	ok(rows.back()["triangles"] <= TRIANGLES and rows.back()["draw_calls"] <= CALLS, "%s is not too much to draw: %d triangles, %d things" % [id, rows.back()["triangles"], rows.back()["draw_calls"]])
	if id in GRAINED:
		await grain_shows(id)
	if OS.get_environment("PARTS") == "1":
		var all: int = rows.back()["triangles"]
		var parts: Array = []
		for part: Node in main.view.get_children():
			if part is Node3D and part.visible and not part is Camera3D:
				part.visible = false
				await process_frame
				await RenderingServer.frame_post_draw
				await process_frame
				await RenderingServer.frame_post_draw
				var less: int = all - int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
				part.visible = true
				if less > 800:
					var made: Script = part.get_script()
					parts.append("%d %s" % [less, made.resource_path.get_file() if made != null else (str((part as MultiMeshInstance3D).multimesh.visible_instance_count) + " of one" if part is MultiMeshInstance3D else part.get_class() + " " + str(part.position))])
		parts.sort_custom(func(a: String, b: String) -> bool: return int(a) > int(b))
		print("PLAY parts ", " | ".join(PackedStringArray(parts)))
	await h.shot(id)
	main.set_physics_process(true)

func at2(d: Dictionary) -> Vector2:
	return Vector2(float(d["x"]), float(d["z"]))

## A place `away` metres from there from which nothing but open ground lies between, the sun behind the eye if it can be.
func before(to: Vector2, away: float, solid := 0.0) -> Vector2:
	for n in 24:
		var way := Vector2.from_angle(deg_to_rad(124.0) + (n / 2 if n % 2 == 0 else -(n + 1) / 2) * TAU / 24.0)
		var clear := true
		for s in range(ceili(solid / 0.4) + 1, ceili(away / 0.4) + 3):
			var id: int = r.field.at(to + way * s * 0.4)
			if id < 0 or r.field.cluster_of[id] != 0 or r.solids.any(func(q: Rect2) -> bool: return q.has_point(to + way * s * 0.4)):
				clear = false
				break
		if clear:
			return to + way * away
	return to + Vector2(0, away)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.world_open = true
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	await h.ticks(4)
	r = main.rules
	r.guide = 9
	main.set_qa(true)
	for c: int in r.field.cells_of(r.field.starter()):          # (nothing before the house and the machine)
		r.field.hp[c] = 0
	main.view.corn.grow(r.field)
	var machine := at2(r.data["machine"])
	var stall := at2(r.data["stall"])
	await see("yard", Vector2(0.4, -8.4), Vector2(0.4, 3.0), 2.0)
	await see("house", Vector2(4.6, -3.4), Vector2(1.0, 3.6), 1.9)
	await see("machine", machine + Vector2(2.6, -2.6), machine, 1.2, 60)
	await see("stall", stall + Vector2(-2.6, -2.8), stall, 1.3)
	for kind: String in ["oak", "great_oak", "pine", "palm", "boulder", "windmill", "lighthouse"]:
		for l: Dictionary in r.landmarks:
			if l["kind"] == kind:
				var there := at2(l)
				var tall: float = {"boulder": 0.6, "windmill": 5.0, "lighthouse": 6.0, "great_oak": 3.6}.get(kind, 2.6)
				await see(kind, before(there, {"boulder": 3.6, "windmill": 13.0, "lighthouse": 15.0, "great_oak": 10.0}.get(kind, 7.0), 2.4), there, tall)
				break
	var big: Dictionary = r.field.clusters.filter(func(c: Dictionary) -> bool: return int(c["size"]) == 7000)[0]
	var edge: int = h.nearest_plant(before(at2(big), 60.0, 50.0))
	var foot: Vector2 = r.field.centre(edge)
	r.ledger = {"done": [], "opened": [], "crossed": []}
	var out := (foot - at2(big)).normalized()
	await see("corn_near", foot + out * 1.5, foot, 1.2)
	await see("corn_row", foot - out * 1.2 + out.orthogonal() * 0.4, foot - out * 6.0, 1.3)
	for id: int in r.field.cells_of(r.field.clusters.find(big)):      # hurt more and more from left to right, and a few felled, whose corn lies there
		var q: Vector2 = r.field.centre(id) - foot
		if q.length() < 4.0:
			r.field.hp[id] = clampi(int(r.field.full * (0.55 + q.dot(out.orthogonal()) * 0.16)), 1, r.field.full)
	await see("corn_hurt", foot + out * 3.4, foot, 1.2)
	var gate: Vector2 = r.plan.gate_place(r.plan.gates[0])["at"]
	await see("gate", before(gate, 6.5, 1.0), gate, 1.5)
	await see("fence", gate + Vector2(5.5, 3.4), gate + Vector2(8.0, 0.0), 1.0)
	var bridge: Vector2 = Vector2(14.0, -90.0) * r.field.cell
	await see("bridge", bridge + Vector2(-11.0, 3.0), bridge, 0.0)
	await see("shore", Vector2(14.0, -100.0) * r.field.cell + Vector2(-8.0, 6.0), Vector2(14.0, -110.0) * r.field.cell, -0.4)
	r.own_robot()
	var shed: Vector2 = r.shed_at()
	await see("shed", before(shed, 3.6, 1.4), shed, 0.7)
	r.cents = 200000
	main.set_physics_process(false)
	r.porter = true
	main.set_physics_process(true)
	await h.ticks(10)
	await see("robots", r.porter_at() + Vector2(0.5, 2.2), r.porter_at(), 0.7)
	for n in 900:
		if r.bot.state == "road" and r.bot.at.distance_to(shed) > 3.0:
			break
		r.step()
	await see("harvest_robot", r.bot.at + Vector2(-1.9, -1.5), r.bot.at, 0.6, 1)
	main.view.resync()
	r.corn = 30
	r.pos = Vector3(0.4, 0, -8.4)
	r.yaw = 0.0
	r.pitch = -0.08
	for tool: String in ["hand", "rake", "vacuum", "gun", "rocket"]:
		if only.is_empty() or "tools" in only or tool in only:
			r.hold(tool)
			await h.ticks(45)
			await snap("held_" + tool)
	print("play OK" if failures == 0 else "play FAILED: %d" % failures)
	h.write(OS.get_environment("PLAY_OUT") + "/looks.json", {"views": rows})
	await h.end(1 if failures > 0 else 0)
