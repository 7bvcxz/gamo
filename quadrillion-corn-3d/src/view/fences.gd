extends Node3D
## The fences and gates of the world of regions (#259), as the rules have them (rules.fences, rules.fence_high, rules.gate_state): nothing here
## decides anything. A fence is a low part, which always stands, and an upper part with pickets, which stands while nobody may jump it and goes
## into the ground when its gate was passed: what is left is as high as the rules say can be jumped. A gate is two red leaves under a beam, a timber
## that lies across both of them, and a brass lock with a keyhole over it (#273: nothing hangs in the air). When a key was turned it stays in the
## lock, the timber slides off one leaf, and the leaves swing open: a gate that is locked and one that is not are told by what they are.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const Told := preload("res://src/view/told.gd")
const Pen := preload("res://src/view/pen.gd")
const LONG := 3.2                          # metres of one panel, before it is fitted to its piece
const SWING := 26                          # ticks the leaves take to open
const DRAWS := 0.38                        # the part of them in which the timber slides off, before anything swings
const HOLE := 1.24                         # metres over the ground: the keyhole
static var GOLDEN: Color:
	get: return Look.paint(&"gate.golden", Color(1.0, 0.78, 0.22, 0.30))
static var BRASS: Color:
	get: return Look.paint(&"gate.brass", Color(0.86, 0.66, 0.26, 0.35))
const SINKS := 70                          # ticks the upper part takes to go into the ground
const CHUNK := 24                          # panels in one stretch that is drawn, or not, together: 77 m. A stretch is near or far by its middle, so it must be shorter than twice NEAR
const NEAR := 70.0                         # metres up to which a stretch is drawn with its pickets
const NO := 30                             # ticks the leaves shake when the gate was tried without a key

var _rules: RefCounted = null
var _uppers: Dictionary = {}               # the gate a fence belongs to (-1: none, it stands for ever) -> the node of its upper parts
var _boards: Dictionary = {}               # and of the same as it is far away: {upper: the node of those boards, low: the stretches of the low ones}. While the fence stands
var _far: Dictionary = {}                  # whole the low ones are drawn with their upper part in one, and only while it sinks are they two (#287: a draw call for each stretch)
var stretches: Array = []                  # {nodes, box, top}: what of the fences is drawn, or not, together (world_view.gd: a wall may hide it)
var _gates: Array = []                     # for each gate of the plan: {id, leaves: [Node3D, Node3D], bolt: Node3D, slides: how far, key: Node3D, glows: Node3D}
var _opened_at: Dictionary = {}            # gate id -> the tick it was opened, while the news has it
var _crossed_at: Dictionary = {}
var _tried_at: Dictionary = {}
var _seen := 0
var panels := 0                            # how many panels stand, for a test and for the profile
var chunks := 0                            # and in how many stretches

## The low part of a panel: a post and two rails. It lies along +x from 0, and is `low` high. Nothing of it is drawn that nobody sees: the fences are
## 600 panels, and all of them were 120,000 triangles in every picture before they were cut down and before the far ones became boards (build()).
static func low_panel(low: float) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	s.pipe(Vector3(0, 0, 0), Vector3(0, low + 0.06, 0), 0.10, 0.085, 5, Farm.BEAM.lightened(0.12))
	s.box(Vector3(0, low + 0.06, 0), Vector3(0.15, 0.02, 0.15), Farm.BEAM.lightened(0.22), Basis.IDENTITY, 63 - 8)
	for i in 2:
		var y := low * (0.36 + 0.50 * i)
		s.box(Vector3(LONG * 0.5, y, 0.0), Vector3(LONG, 0.13, 0.06), Farm._aged(Farm.WOOD, 960 + i, 0.2), Basis(Vector3.BACK, 0.006 * (i * 2 - 1)), 3)
	return s

## The upper part: the post goes on, two rails, and pointed pickets from the low part up to `tall`.
static func upper_panel(low: float, tall: float) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	s.pipe(Vector3(0, low, 0), Vector3(0, tall + 0.1, 0), 0.085, 0.07, 5, Farm.BEAM.lightened(0.16))
	s.box(Vector3(LONG * 0.5, tall - 0.32, 0.0), Vector3(LONG, 0.12, 0.05), Farm._aged(Farm.WOOD, 971, 0.2), Basis.IDENTITY, 3)
	s.box(Vector3(LONG * 0.5, low + 0.30, 0.0), Vector3(LONG, 0.12, 0.05), Farm._aged(Farm.WOOD, 972, 0.2), Basis.IDENTITY, 3)
	var count := 6
	for i in count:
		var x := LONG * (i + 0.5) / count
		var top := tall - 0.05 * Farm.some(i * 7 + 3)
		var c: Color = Farm._aged(Farm.WOOD.lightened(0.05), 980 + i, 0.22)
		s.box(Vector3(x, (low + 0.12 + top - 0.16) * 0.5, 0.045), Vector3(0.30, top - 0.16 - low - 0.12, 0.035), c, Basis.IDENTITY, 12)
		for face: float in [1.0, -1.0]:                # the point of the picket, seen from both sides
			var z := 0.045 + 0.0175 * face
			var a := Vector3(x - 0.15, top - 0.16, z)
			var b := Vector3(x + 0.15, top - 0.16, z)
			var p := Vector3(x, top, z)
			if face > 0.0:
				s.tri(a, b, p, c, Vector3.BACK)
			else:
				s.tri(b, a, p, c, Vector3.FORWARD)
	return s

## The same from far away, where nobody tells a picket from the gap beside it: the rails as they are, and one board for the pickets.
static func far_low(low: float) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	for i in 2:
		s.box(Vector3(LONG * 0.5, low * (0.36 + 0.50 * i), 0.0), Vector3(LONG, 0.13, 0.06), Farm._aged(Farm.WOOD, 960 + i, 0.2), Basis.IDENTITY, 3 + 12)
	return s

static func far_upper(low: float, tall: float) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	s.box(Vector3(LONG * 0.5, (low + 0.12 + tall - 0.1) * 0.5, 0.045), Vector3(LONG, tall - 0.1 - low - 0.12, 0.035), Farm.WOOD.lightened(0.02).darkened(0.16), Basis.IDENTITY, 3 + 12)
	return s

func build(rules: RefCounted, paint: Material) -> void:
	_rules = rules
	var plan: RefCounted = rules.plan
	var low: float = plan.fence("low_m")
	var tall: float = plan.fence("tall_m")
	var whole := low_panel(low)                        # a fence that never goes down (the world's end, two regions with no gate) is one mesh, low part and upper part
	whole.join(upper_panel(low, tall), Vector3.ZERO)
	var far_whole := far_low(low)
	far_whole.join(far_upper(low, tall), Vector3.ZERO)
	var meshes := {"low": Look.model(&"fence_low", low_panel.bind(low), [low]).mesh(paint), "upper": Look.model(&"fence_upper", upper_panel.bind(low, tall), [low, tall]).mesh(paint), "far_low": Look.model(&"fence_far_low", far_low.bind(low), [low]).mesh(paint), "far_upper": Look.model(&"fence_far_upper", far_upper.bind(low, tall), [low, tall]).mesh(paint), "whole": whole.mesh(paint), "far_whole": far_whole.mesh(paint)}
	_far = {"whole": meshes["far_whole"], "low": meshes["far_low"]}
	_uppers = {}
	_boards = {}
	panels = 0
	chunks = 0
	stretches = []
	for f: Dictionary in rules.fences:
		if f["opening"]:
			continue
		var g := int(f["gate"])
		if g >= 0 and not _uppers.has(g):
			_uppers[g] = Node3D.new()
			add_child(_uppers[g])
			_boards[g] = {"upper": Node3D.new(), "low": []}
			_uppers[g].add_child(_boards[g]["upper"])
		var r: Rect2 = f["rect"]
		var along_z: bool = f["along"] == "z"
		var long: float = r.size.y if along_z else r.size.x
		var from := Vector3(r.get_center().x, 0, r.position.y) if along_z else Vector3(r.position.x, 0, r.get_center().y)
		var turn := Basis(Vector3.UP, -PI * 0.5) if along_z else Basis.IDENTITY
		var n := maxi(1, roundi(long / LONG))
		var fit := long / (n * LONG)
		var per := CHUNK if g < 0 else 40                   # the fence of a gate is a few long stretches (each has four meshes to its name); the rest is many of one mesh
		var some: Array[Transform3D] = []
		for i in n:                                        # each panel stands on the ground at its own two ends (#261): its posts upright, its rails along the slope
			var a: Vector3 = from + turn * Vector3(i * LONG * fit, 0, 0)
			var b: Vector3 = from + turn * Vector3((i + 1) * LONG * fit, 0, 0)
			a.y = rules.ground(Vector2(a.x, a.z))
			b.y = rules.ground(Vector2(b.x, b.z))
			some.append(Transform3D(Basis((b - a) / LONG, Vector3.UP, turn.z), a))
			if some.size() == per or i == n - 1:           # a stretch of fence that is near is drawn whole, one that is far as boards, one behind the eye not at all
				var nodes := []
				if g < 0:
					nodes = [_many(meshes["whole"], some, self, 0.0, NEAR), _many(meshes["far_whole"], some, self, NEAR, 0.0)]
				else:
					nodes = [_many(meshes["low"], some, self, 0.0, NEAR), _many(meshes["far_low"], some, self, NEAR, 0.0),
						_many(meshes["upper"], some, _uppers[g], 0.0, NEAR), _many(meshes["far_upper"], some, _boards[g]["upper"], NEAR, 0.0)]
					_boards[g]["low"].append(nodes[1].multimesh)
				var box := Rect2(some[0].origin.x, some[0].origin.z, 0, 0)
				var top := -INF
				for t in some:
					box = box.expand(Vector2(t.origin.x, t.origin.z)).expand(Vector2(t.origin.x, t.origin.z) + Vector2(t.basis.x.x, t.basis.x.z) * LONG)
					top = maxf(top, maxf(t.origin.y, t.origin.y + t.basis.x.y * LONG) + tall + 0.2)
				stretches.append({"nodes": nodes, "box": box, "top": top})
				chunks += 1
				some = []
		panels += n
	_gates = []
	for g in plan.gates.size():
		_gates.append(_gate(g, paint, tall))
	resync()

func _many(mesh: Mesh, at: Array, parent: Node, from: float, to: float) -> MultiMeshInstance3D:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = mesh
	m.instance_count = at.size()
	for i in at.size():
		m.set_instance_transform(i, at[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = from
	node.visibility_range_end = to
	parent.add_child(node)
	return node

## One gate: two posts and a beam, two leaves on their hinges, the timber across them, and the lock on one of them with its keyhole on both faces.
func _gate(g: int, paint: Material, tall: float) -> Dictionary:
	var plan: RefCounted = _rules.plan
	var where: Dictionary = plan.gate_place(plan.gates[g])
	var mid := Vector3(where["at"].x, 0, where["at"].y)
	var through := Vector3(where["through"].x, 0, where["through"].y)
	var wide: float = where["wide_m"]
	var turn := Basis.looking_at(-through, Vector3.UP)      # the gate's own +z is the way through it, its +x along it
	var frame := Shapes.new()
	frame.of("wood")
	for side: float in [-1.0, 1.0]:
		frame.bar(Vector3(side * wide * 0.5, 0, 0), Vector3(side * wide * 0.5, tall + 1.25, 0), 0.19, 0.16, 8, Farm.BEAM, Farm.BEAM.lightened(0.16))
		var up := Vector2(0.72, 0.72)                    # a brace under each end of the beam
		frame.box(Vector3(side * (wide * 0.5 - 0.42), tall + 0.62, 0), Vector3(up.length(), 0.13, 0.12), Farm.BEAM.lightened(0.10), Basis(Vector3.BACK, -side * PI * 0.25))
	frame.box(Vector3(0, tall + 1.02, 0), Vector3(wide + 0.7, 0.24, 0.26), Farm._aged(Farm.BEAM.lightened(0.08), 990, 0.1))
	var node := Node3D.new()
	node.transform = Transform3D(turn, mid)
	add_child(node)
	_mesh(Look.shape(&"gate_frame", frame, [wide, tall]), paint, node)
	var half := wide * 0.5 - 0.19
	var red := Farm.RED.lerp(Farm.WOOD, 0.22)
	var leaves: Array = []
	for side: float in [-1.0, 1.0]:                     # each leaf is its own hinge: it turns about the post it hangs on, and its free end is at -side * half
		var leaf := Shapes.new()
		leaf.of("painted")
		var planks := 6
		for i in planks:
			var x := -side * half * (i + 0.5) / planks
			leaf.box(Vector3(x, tall * 0.5 + 0.04, 0), Vector3(half / planks - 0.016, tall - 0.12, 0.06), Farm._aged(red, 1000 + i + int(side) * 7, 0.16))
		for y: float in [0.34, tall - 0.32]:
			leaf.box(Vector3(-side * half * 0.5, y, 0.0), Vector3(half - 0.02, 0.17, 0.12), Farm.CREAM.darkened(0.14))
		var lean := Vector2(half - 0.16, tall - 0.80)
		leaf.box(Vector3(-side * half * 0.5, tall * 0.5, 0.0), Vector3(lean.length(), 0.14, 0.10), Farm.CREAM.darkened(0.18), Basis(Vector3.BACK, side * lean.angle()))
		leaf.of("metal")
		for face: float in [1.0, -1.0]:                 # the irons the timber lies in: one near each end of the leaf
			for far: float in [0.62, 0.90]:
				leaf.box(Vector3(-side * half * far, HOLE - 0.36, 0.13 * face), Vector3(0.07, 0.28, 0.16), Farm.IRON.darkened(0.35))
		if side > 0.0:                                  # the lock: a case over the seam, with a brass plate and a keyhole on either face
			for face: float in [1.0, -1.0]:
				var x := -half
				leaf.of("metal")
				leaf.block(Vector3(x, HOLE, 0.075 * face), Vector3(0.44, 0.52, 0.10), Farm.IRON.darkened(0.45), 0.02)
				leaf.block(Vector3(x, HOLE, 0.135 * face), Vector3(0.33, 0.42, 0.03), BRASS, 0.012)
				for p: Vector2 in [Vector2(-0.13, 0.17), Vector2(0.13, 0.17), Vector2(-0.13, -0.17), Vector2(0.13, -0.17)]:
					leaf.lump(Vector3(x + p.x, HOLE + p.y, 0.152 * face), Vector3(0.018, 0.018, 0.012), 6, 4, Farm.BEAM)
				var black := Color(0.05, 0.04, 0.04)
				leaf.of("plain")
				leaf.bar(Vector3(x, HOLE + 0.05, 0.150 * face), Vector3(x, HOLE + 0.05, 0.156 * face), 0.062, 0.062, 16, black)
				leaf.quad(Vector3(x - 0.03, HOLE + 0.04, 0.156 * face), Vector3(x + 0.03, HOLE + 0.04, 0.156 * face), Vector3(x + 0.058, HOLE - 0.13, 0.156 * face), Vector3(x - 0.058, HOLE - 0.13, 0.156 * face), black, Vector3(0, 0, face))
		var hinge := _mesh(Look.shape(&"gate_leaf", leaf, [side, half, tall]), paint, node)
		hinge.position = Vector3(side * (wide * 0.5 - 0.19), 0, 0)
		leaves.append(hinge)
	var timber := Shapes.new()                          # it hangs on the left leaf, and slides along it
	for face: float in [1.0, -1.0]:
		timber.of("wood")
		timber.block(Vector3(half, HOLE - 0.36, 0.14 * face), Vector3(half * 0.92, 0.15, 0.09), Farm._aged(Farm.WOOD.lightened(0.16), 1021, 0.1), 0.02)
		timber.of("metal")
		for x: float in [-0.44, 0.44]:
			timber.box(Vector3(half + x * half, HOLE - 0.36, 0.14 * face), Vector3(0.05, 0.17, 0.11), Farm.IRON.darkened(0.35))
	var bolt := _mesh(Look.shape(&"gate_bolt", timber, [half]), paint, leaves[0])
	bolt.visibility_range_end = NEAR                    # a hand wide: from there it is a point high
	var glow := Shapes.new()                            # round the keyholes and on the ground before the gate, while the key that fits is in the pocket: one mesh, they come and go together
	var key := _mesh(Look.model(&"key", Pen.key.bind(GOLDEN, Color("2f8f83")), [true]), paint, leaves[1])      # it stays where it was turned: on the side one comes from
	key.visibility_range_end = NEAR
	key.transform = Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT).scaled(Vector3.ONE * 1.05), Vector3(-half, HOLE + 0.03, -0.46))
	for face: float in [-1.0, 1.0]:
		var rim := Shapes.new()
		for i in 4:
			var a := Vector2.from_angle(PI * 0.5 * i + PI * 0.25)
			var b := Vector2.from_angle(PI * 0.5 * (i + 1) + PI * 0.25)
			var at := func(v: Vector2, far: float) -> Vector3: return Vector3(v.x * far * 0.335 * -face, v.y * far * 0.40, 0)
			rim.quad(at.call(b, 1.0), at.call(a, 1.0), at.call(a, 1.16), at.call(b, 1.16), Color("ffd23f"), Vector3(0, 0, face))
		glow.join(rim, Vector3(0, HOLE, 0.158 * face))
	var ring := Shapes.new()
	for i in 32:
		var a := Vector3(cos(TAU * i / 32.0), 0, sin(TAU * i / 32.0))
		var b := Vector3(cos(TAU * (i + 1) / 32.0), 0, sin(TAU * (i + 1) / 32.0))
		ring.quad(a * 0.86, b * 0.86, b, a, Color("ffd23f"), Vector3.UP)
	glow.join(ring, Vector3(0, 0.03, -1.35))
	var glows := _mesh(glow, Shapes.bright(), node)
	return {"id": plan.gates[g]["id"], "leaves": leaves, "bolt": bolt, "slides": half * 0.50, "key": key, "glows": glows}

func _mesh(s: RefCounted, paint: Material, parent: Node) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = s.mesh(paint)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## After a save was read: everything stands as the rules have it, at once.
func resync() -> void:
	_opened_at = {}
	_crossed_at = {}
	_tried_at = {}
	_seen = _rules.news_count
	show_tick()

## How far a gate's leaves are open, 0 to 1, and how far its fence's upper part has gone down: for a test.
func open_part(g: int) -> float:
	if _rules.gate_state(g) == _rules.LOCKED:
		return 0.0
	return clampf((_rules.tick - int(_opened_at.get(_gates[g]["id"], -100000))) / float(SWING), 0.0, 1.0)

func sunk_part(g: int) -> float:
	if _rules.gate_state(g) != _rules.CROSSED:
		return 0.0
	return clampf((_rules.tick - int(_crossed_at.get(_gates[g]["id"], -100000))) / float(SINKS), 0.0, 1.0)

func show_tick() -> void:
	for n: Dictionary in Told.fresh(_rules, _seen):
		match String(n["kind"]):
			"gate":
				_opened_at[n["gate"]] = int(n["tick"])
			"crossed":
				_crossed_at[n["gate"]] = int(n["tick"])
			"locked":
				_tried_at[n["gate"]] = int(n["tick"])
	_seen = _rules.news_count
	var tall: float = _rules.plan.fence("tall_m")
	var low: float = _rules.plan.fence("low_m")
	for g in _gates.size():
		var gate: Dictionary = _gates[g]
		var open := open_part(g)
		var tried: int = _rules.tick - int(_tried_at.get(gate["id"], -100000))
		var pulled := 0.016 * sin(tried * 1.1) * (1.0 - tried / float(NO)) if tried >= 0 and tried < NO else 0.0      # no key: the leaves are pulled at, and hold
		var swings := clampf((open - DRAWS) / (1.0 - DRAWS), 0.0, 1.0)
		var eased := 1.0 - (1.0 - swings) * (1.0 - swings)
		(gate["leaves"][0] as Node3D).rotation.y = -1.75 * eased + pulled
		(gate["leaves"][1] as Node3D).rotation.y = 1.75 * eased - pulled
		(gate["bolt"] as Node3D).position.x = -float(gate["slides"]) * smoothstep(0.08, DRAWS, open)
		(gate["key"] as Node3D).visible = open > 0.0
		var fits: bool = open == 0.0 and _rules.keys_held() > 0 and _rules.next_gate() == g
		(gate["glows"] as Node3D).visible = fits
		if fits:
			(gate["glows"] as Node3D).scale = Vector3(1.0 + 0.03 * sin(_rules.tick * 0.12), 1.0, 1.0)
		if _uppers.has(g):
			var upper: Node3D = _uppers[g]
			var sunk := sunk_part(g)
			upper.visible = sunk < 1.0
			upper.position.y = -(tall - low + 0.2) * sunk * sunk * (3.0 - 2.0 * sunk)
			(_boards[g]["upper"] as Node3D).visible = sunk > 0.0
			var far: Mesh = _far["whole" if sunk == 0.0 else "low"]
			for m: MultiMesh in _boards[g]["low"]:
				if m.mesh != far:
					m.mesh = far
