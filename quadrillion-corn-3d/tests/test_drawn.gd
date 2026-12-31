extends "res://tests/kit.gd"
## What is drawn is what is before the eye that looks, and nothing else (#287, its review): the title looks at the farm from another place than the
## player and has its trees; a tower beside one is there when one looks up; a group of which there is nothing now is not asked of the card; and
## neither a cob nor a chip of a rock is made as nobody meant it.
const Shapes := preload("res://src/view/shapes.gd")
var Marks: GDScript = load("res://src/view/landmarks.gd")
var main: Node = null

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 4:
		await physics_frame
		await process_frame
	title()
	await nothing_of_nothing()
	towers()
	kernels()
	chips()
	done("drawn", ["title", "nothing of nothing", "towers", "kernels", "chips"])

## Which landmarks are in the picture, by their places.
func drawn() -> Dictionary:
	var out := {}
	var l: Node3D = main.view.landmarks
	for kind: String in l._kinds:
		for i: int in l._kinds[kind]["seen"]:
			var at: Vector2 = l._kinds[kind]["where"][i]
			out[Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))] = kind
	return out

func title() -> void:
	ok(main.titled, "the title")
	var eye: Camera3D = main.view.camera
	var there := drawn()
	var before := 0
	var missing := 0
	for l: Dictionary in main.rules.landmarks:
		var at := Vector3(float(l["x"]), 3.0, float(l["z"]))
		if eye.is_position_in_frustum(at):
			before += 1
			missing += 0 if there.has(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))) else 1
	ok(before > 20 and missing == 0, "of %d trees, rocks and towers before the title's eye %d are not drawn" % [before, missing])
	part("title")

func nothing_of_nothing() -> void:
	main.titled = false
	for i in 8:
		await physics_frame
	var asked: Array = []
	var todo: Array = [main.view]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		var many := n as MultiMeshInstance3D
		if many != null and many.is_visible_in_tree() and many.multimesh != null and many.multimesh.visible_instance_count == 0 and many.multimesh.mesh != null:
			asked.append(many.multimesh.mesh.get_faces().size() / 3)
	var sum := 0
	for a: int in asked:
		sum += a
	ok(sum < 600, "groups with nothing in them that the card is asked to draw: %d, of %d triangles" % [asked.size(), sum])
	part("nothing of nothing")

func towers() -> void:
	var l: Node3D = main.view.landmarks
	var gone: Array = []
	for m: Dictionary in main.rules.landmarks:
		if not String(m["kind"]) in ["windmill", "lighthouse"]:
			continue
		var at := Vector2(m["x"], m["z"])
		for turn in 8:
			var off := Vector2.from_angle(turn * TAU / 8.0)
			l._eye = Vector2.INF
			l.near(at + off * 16.0, off.rotated(0.3))          # beside it, and the back half to it: looking up one sees its top
			if not drawn().has(Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))):
				gone.append(m["kind"])
	ok(gone.is_empty(), "a tower one stands beside is there whichever way one looks %s" % [gone])
	part("towers")

func kernels() -> void:
	var flat := {}
	for sides: int in [4, 5, 7, 8]:
		var s := Shapes.new()
		s.of("cob")
		s.lump(Vector3.ZERO, Vector3(0.05, 0.15, 0.05), sides, 4, Color.WHITE)
		var told: Array = s.mesh().surface_get_arrays(0)
		var metres: PackedVector2Array = told[Mesh.ARRAY_TEX_UV]
		var at: PackedInt32Array = told[Mesh.ARRAY_INDEX] if told[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(metres.size()))
		for i in range(0, at.size(), 3):
			if absf((metres[at[i + 1]] - metres[at[i]]).cross(metres[at[i + 2]] - metres[at[i]])) < 1e-7:
				flat[sides] = int(flat.get(sides, 0)) + 1
	ok(flat.is_empty(), "every side of a cob has its kernels, whatever the number of sides: without any %s" % [flat])
	var l: MultiMesh = main.view.robot._cobs
	ok(l.mesh.get_faces().size() / 3 <= 160, "one of the fourteen cobs a robot carries is %d triangles" % (l.mesh.get_faces().size() / 3))
	part("kernels")

func chips() -> void:
	var r: RefCounted = main.rules
	var hang := 0
	var of := 0
	for l: Dictionary in r.landmarks:
		if l["kind"] != "boulder":
			continue
		var at := Vector2(l["x"], l["z"])
		var turn := Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * float(l["size"]))
		for i in 6:
			var c: Array = Marks.call("chip", i)
			var place := turn * (c[0] as Vector3) + Vector3(at.x, r.ground(at) - 0.06, at.y)
			of += 1
			hang += 1 if place.y - float(c[1].y) * 0.85 * float(l["size"]) > r.ground(Vector2(place.x, place.z)) + 0.01 else 0
	ok(of > 100 and hang == 0, "of %d chips beside the rocks %d hang in the air" % [of, hang])
	part("chips")
