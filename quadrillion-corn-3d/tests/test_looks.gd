extends "res://tests/kit.gd"
## Step 54 (#287): what the shapes are made of, and what they cost. Near, further and far away one landmark has one outline; what is drawn of it is
## where the rules say it is solid; every part names a matter that data/looks.json has, and that has a picture; and no shape costs more than its share.
const Shapes := preload("res://src/view/shapes.gd")
var Marks: GDScript = load("res://src/view/landmarks.gd")
const Gear := preload("res://src/view/gear.gd")
const CornView := preload("res://src/view/corn_view.gd")
const KINDS := ["oak", "great_oak", "pine", "palm", "boulder", "windmill", "lighthouse"]
const DOTS := 48

func _initialize() -> void:
	matters()
	outlines()
	where_it_is_solid()
	no_way_through()
	what_it_costs()
	how_it_is_told()
	done("looks", ["matters", "outlines", "where it is solid", "no way through", "what it costs", "how it is told"])

func matters() -> void:
	var looks: Dictionary = Shapes.looks()
	var grains: Array = looks["grains"]
	var all: Dictionary = looks["matters"]
	ok(all.size() <= 24 and all.keys()[0] == "plain" and float(all["plain"]["much"]) == 0.0, "%d matters, of 24 the shader has room for; the first is what a part is that says nothing, and shows nothing" % all.size())
	ok(all.values().all(func(m: Dictionary) -> bool: return m["grain"] in grains and float(m["across_m"]) > 0.0 and float(m["along_m"]) > 0.0 and (float(m["much"]) == -1.0 or float(m["much"]) >= 0.0) and float(m["much"]) <= 0.6), "each has a grain there is a picture of, a size, and no more than six tenths of it is seen, or it shines by itself (-1)")
	ok(grains.all(func(g: String) -> bool: return all.values().any(func(m: Dictionary) -> bool: return m["grain"] == g)), "no picture is there for nothing")
	var made: TextureLayered = load("res://assets/ground/matter.png")
	ok(made.get_layers() == grains.size() and made.get_width() == made.get_height() and made.has_mipmaps(), "the picture has one square for each of the %d grains, and smaller ones of them for far away" % grains.size())
	var strip := Image.load_from_file(ProjectSettings.globalize_path("res://assets/ground/matter.png"))      # (without a screen the engine gives no picture back)
	strip.convert(Image.FORMAT_L8)
	var side := strip.get_width()
	var means: Array = []
	for g in grains.size():
		var data: PackedByteArray = strip.get_data().slice(g * side * side, (g + 1) * side * side)
		var sum := 0
		for b in data:
			sum += b
		means.append(sum / float(data.size()) / 255.0)
	ok(means.all(func(m: float) -> bool: return absf(m - 0.5) < 0.03), "and in the mean each is neither light nor dark: far away a thing has the colour it was given %s" % [means.map(func(m: float) -> String: return "%.2f" % m)])
	part("matters")

## Which dots of a square are covered, seen from the front: DOTS by DOTS over `box`.
static func outline(shape: RefCounted, box: AABB) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(DOTS * DOTS)
	var at: PackedVector3Array = shape._at
	var one := Vector2(box.size.x, box.size.y) / DOTS
	for i in range(0, at.size(), 3):
		var p: Array = range(3).map(func(k: int) -> Vector2: return (Vector2(at[i + k].x, at[i + k].y) - Vector2(box.position.x, box.position.y)) / one)
		var low := Vector2(minf(p[0].x, minf(p[1].x, p[2].x)), minf(p[0].y, minf(p[1].y, p[2].y))).floor()
		var high := Vector2(maxf(p[0].x, maxf(p[1].x, p[2].x)), maxf(p[0].y, maxf(p[1].y, p[2].y))).ceil()
		for y in range(maxi(0, int(low.y)), mini(DOTS, int(high.y))):
			for x in range(maxi(0, int(low.x)), mini(DOTS, int(high.x))):
				if out[y * DOTS + x] == 0 and Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), p[0], p[1], p[2]):
					out[y * DOTS + x] = 1
	return out

func outlines() -> void:
	for kind: String in KINDS:
		var shapes: Array = range(3).map(func(level: int) -> RefCounted: return Marks.call(kind, level))
		var box := AABB(shapes[0]._at[0], Vector3.ZERO)
		for s: RefCounted in shapes:
			for p: Vector3 in s._at:
				box = box.expand(p)
		var seen: Array = shapes.map(func(s: RefCounted) -> PackedByteArray: return outline(s, box))
		var alike: Array = []
		for level in [1, 2]:
			var both := 0
			var either := 0
			for i in DOTS * DOTS:
				both += seen[0][i] & seen[level][i]
				either += seen[0][i] | seen[level][i]
			alike.append(both / float(either))
		var least: Array = [0.55, 0.40] if kind == "palm" else [0.74, 0.62]      # (a palm's leaves are combs: most of what they cover are gaps)
		ok(alike[0] > least[0] and alike[1] > least[1], "%s: of what the three cover, %.0f%% is the same further off and %.0f%% far away" % [kind, alike[0] * 100.0, alike[1] * 100.0])
	part("outlines")

func where_it_is_solid() -> void:
	var r := fresh(1, regions_world)
	var wrong: Array = []
	for l: Dictionary in r.landmarks:
		var solid: Rect2 = l["solid"]
		var size: float = l["size"]
		var turned := Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * size)
		var most := 0.0
		var shape: RefCounted = Marks.call(l["kind"], 0)
		var names: Array = Shapes.looks()["matters"].keys()
		for i in shape._at.size():
			var at: Vector3 = turned * shape._at[i]
			if at.y > 0.35 and at.y < 1.5 and not names[int(shape._which[i].x)] in ["leaves", "needles", "frond", "leaf"]:              # where a body is (a root or a stone at the foot may lie further out: one steps over it)
				var from := Vector2(at.x + float(l["x"]), at.z + float(l["z"]))
				most = maxf(most, maxf(maxf(solid.position.x - from.x, from.x - solid.end.x), maxf(solid.position.y - from.y, from.y - solid.end.y)))
		if most > 0.60:                                 # the player's own body is 0.35 wide
			wrong.append("%s %.2f" % [l["kind"], most])
	ok(wrong.is_empty(), "nothing as high as a body stands out of what is solid by more than 0.60 m: nobody walks through a trunk or a wall %s" % [wrong.slice(0, 6)])
	part("where it is solid")

## The shed's back wall was planks sawn off square under a slanting roof: one saw the field through the steps. Looked at from behind, just under the
## roof and lower down, everything is wall.
func no_way_through() -> void:
	var half := Vector2(0.85, 0.9)
	var whole: Array = (load("res://src/view/robot_view.gd").shed(half).mesh(null) as Mesh).surface_get_arrays(0)
	var at := PackedVector3Array()                           # corner after corner of its triangles
	for i: int in whole[Mesh.ARRAY_INDEX]:
		at.append(whole[Mesh.ARRAY_VERTEX][i])
	var holes := 0
	var looks := 0
	for i in 32:
		var x := lerpf(-half.x + 0.05, half.x - 0.05, i / 31.0)
		var plank: float = (x + half.x) / (half.x / 3.0)
		if absf(plank - roundf(plank)) < 0.06:
			continue                                         # the joint between two planks is a dark line, and may be
		var roof := 1.18 + 0.63 * (1.0 - absf(x) / 1.05) - 0.10
		for y: float in [0.3, 0.9, roof - 0.12, roof]:
			var hit := false
			for t in range(0, at.size(), 3):
				hit = hit or Geometry3D.segment_intersects_triangle(Vector3(x, y, half.y + 0.5), Vector3(x, y, 0.0), at[t], at[t + 1], at[t + 2]) != null
			looks += 1
			holes += int(not hit)
	ok(looks > 80 and holes == 0, "one sees through the shed's back wall at %d of %d places" % [holes, looks])
	part("no way through")

func what_it_costs() -> void:
	var most := {"oak": [2000, 320, 100], "great_oak": [3500, 600, 140], "pine": [750, 240, 140], "palm": [1300, 440, 80], "boulder": [600, 120, 60], "windmill": [2200, 1100, 220], "lighthouse": [3200, 2000, 360]}
	for kind: String in KINDS:
		var is_now: Array = range(3).map(func(level: int) -> int: return Marks.call(kind, level).corners() / 3)
		ok(range(3).all(func(i: int) -> bool: return is_now[i] <= most[kind][i]), "%s: %s triangles, of %s" % [kind, is_now, most[kind]])
	var tools := {}
	for id: String in ["rake", "vacuum", "gun", "rocket"]:
		tools[id] = (Gear.mesh(id, null) as ArrayMesh).get_faces().size() / 3
	ok(tools.values().max() <= 4200, "a tool in the hand: %s" % [tools])
	part("what it costs")

## A part says its matter, and that is all that is said of it: the mesh carries the number, and where the grain lies.
func how_it_is_told() -> void:
	var s := Shapes.new()
	s.box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var was: String = s.of("bark")
	s.bar(Vector3.ZERO, Vector3(0, 2, 0), 0.2, 0.2, 8, Color.WHITE)
	ok(was == "plain" and s.of("plain") == "bark", "a part is plain until something else is said, and what it was is told back")
	var told: Array = s.mesh().surface_get_arrays(0)
	var which: PackedVector2Array = told[Mesh.ARRAY_TEX_UV2]
	var metres: PackedVector2Array = told[Mesh.ARRAY_TEX_UV]
	ok(which[0].x == 0.0 and int(which[which.size() - 1].x) == Shapes.looks()["matters"].keys().find("bark"), "the mesh has the number of each part's matter")
	var long := 0.0
	for i in metres.size():
		if which[i].x > 0.0:
			long = maxf(long, metres[i].y)
	var names: Array = Shapes.looks()["matters"].keys()
	var worn := {}
	for pose: String in ["open", "grip", "pole"]:       # these were made beforehand (tools/build_hand.gd), and hold the numbers of that day
		for w: Vector2 in Gear.hand(pose, null).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			worn[names[int(w.x)]] = true
	var parts: Array = worn.keys()
	parts.sort()
	ok(parts == ["cloth", "hide", "plain"], "the hand is skin, a sleeve of cloth and a cuff of leather: %s (else a matter was put in before these: tools/build_hand.gd again)" % [parts])
	ok(absf(long - 2.0) < 0.01, "and a post of two metres has two metres of grain along it (%.2f)" % long)
	part("how it is told")
