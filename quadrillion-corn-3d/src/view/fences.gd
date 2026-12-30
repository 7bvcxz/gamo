extends Node3D
## The fences and gates of the world of regions (#259), as the rules have them (rules.fences, rules.fence_high, rules.gate_state): nothing here
## decides anything. A fence is a low part, which always stands, and an upper part with pickets, which stands while nobody may jump it and goes
## into the ground when its gate was passed: what is left is as high as the rules say can be jumped. A gate is two leaves with a lock on them
## under a beam with a key on it; the leaves swing open when a key was turned, and the lock is gone.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const LONG := 3.2                          # metres of one panel, before it is fitted to its piece
const SWING := 26                          # ticks the leaves take to open
const SINKS := 70                          # ticks the upper part takes to go into the ground
const CHUNK := 24                          # panels in one stretch that is drawn, or not, together: 77 m. A stretch is near or far by its middle, so it must be shorter than twice NEAR
const NEAR := 70.0                         # metres up to which a stretch is drawn with its pickets
const NO := 30                             # ticks the lock shakes when it was tried without a key

var _rules: RefCounted = null
var _uppers: Dictionary = {}               # the gate a fence belongs to (-1: none, it stands for ever) -> the node of its upper parts
var stretches: Array = []                  # {nodes, box, top}: what of the fences is drawn, or not, together (world_view.gd: a wall may hide it)
var _gates: Array = []                     # for each gate of the plan: {id, leaves: [Node3D, Node3D], lock: Sprite3D, way: float}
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
	s.pipe(Vector3(0, 0, 0), Vector3(0, low + 0.06, 0), 0.10, 0.085, 5, Farm.BEAM.lightened(0.12))
	s.box(Vector3(0, low + 0.06, 0), Vector3(0.15, 0.02, 0.15), Farm.BEAM.lightened(0.22), Basis.IDENTITY, 63 - 8)
	for i in 2:
		var y := low * (0.36 + 0.50 * i)
		s.box(Vector3(LONG * 0.5, y, 0.0), Vector3(LONG, 0.13, 0.06), Farm._aged(Farm.WOOD, 960 + i, 0.2), Basis(Vector3.BACK, 0.006 * (i * 2 - 1)), 3)
	return s

## The upper part: the post goes on, two rails, and pointed pickets from the low part up to `tall`.
static func upper_panel(low: float, tall: float) -> RefCounted:
	var s := Shapes.new()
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
	for i in 2:
		s.box(Vector3(LONG * 0.5, low * (0.36 + 0.50 * i), 0.0), Vector3(LONG, 0.13, 0.06), Farm._aged(Farm.WOOD, 960 + i, 0.2), Basis.IDENTITY, 3 + 12)
	return s

static func far_upper(low: float, tall: float) -> RefCounted:
	var s := Shapes.new()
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
	var meshes := {"low": low_panel(low).mesh(paint), "upper": upper_panel(low, tall).mesh(paint), "far_low": far_low(low).mesh(paint), "far_upper": far_upper(low, tall).mesh(paint), "whole": whole.mesh(paint), "far_whole": far_whole.mesh(paint)}
	_uppers = {}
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
						_many(meshes["upper"], some, _uppers[g], 0.0, NEAR), _many(meshes["far_upper"], some, _uppers[g], NEAR, 0.0)]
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

## One gate: two posts and a beam, a plate with a key on the beam, two leaves on their hinges, and the lock.
func _gate(g: int, paint: Material, tall: float) -> Dictionary:
	var plan: RefCounted = _rules.plan
	var where: Dictionary = plan.gate_place(plan.gates[g])
	var mid := Vector3(where["at"].x, 0, where["at"].y)
	var through := Vector3(where["through"].x, 0, where["through"].y)
	var wide: float = where["wide_m"]
	var turn := Basis.looking_at(-through, Vector3.UP)      # the gate's own +z is the way through it, its +x along it
	var frame := Shapes.new()
	for side: float in [-1.0, 1.0]:
		frame.bar(Vector3(side * wide * 0.5, 0, 0), Vector3(side * wide * 0.5, tall + 1.25, 0), 0.19, 0.16, 8, Farm.BEAM, Farm.BEAM.lightened(0.16))
	frame.box(Vector3(0, tall + 1.02, 0), Vector3(wide + 0.7, 0.24, 0.26), Farm._aged(Farm.BEAM.lightened(0.08), 990, 0.1))
	frame.box(Vector3(0, tall + 0.52, 0), Vector3(1.05, 0.86, 0.10), Farm._aged(Farm.WOOD.lightened(0.18), 991, 0.1))      # the plate the key is on
	var node := Node3D.new()
	node.transform = Transform3D(turn, mid)
	add_child(node)
	var body := MeshInstance3D.new()
	body.mesh = frame.mesh(paint)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(body)
	for face: float in [1.0, -1.0]:                     # on both faces of the plate
		var key := Sprite3D.new()
		key.texture = preload("res://assets/icons/key.svg")
		key.pixel_size = 0.74 / 128.0
		key.shaded = false
		key.double_sided = false
		key.position = Vector3(0, tall + 0.52, 0.06 * face)
		key.rotation.y = 0.0 if face > 0.0 else PI
		node.add_child(key)
	var leaves: Array = []
	var half := wide * 0.5 - 0.19
	for side: float in [-1.0, 1.0]:
		var leaf := Shapes.new()
		var planks := 5
		for i in planks:
			var x := -side * half * (i + 0.5) / planks
			leaf.box(Vector3(x, tall * 0.5 + 0.04, 0), Vector3(half / planks - 0.03, tall - 0.12, 0.06), Farm._aged(Farm.WOOD, 1000 + i + int(side) * 7, 0.2))
		for y: float in [0.32, tall - 0.3]:
			leaf.box(Vector3(-side * half * 0.5, y, 0.0), Vector3(half, 0.16, 0.11), Farm.BEAM.lightened(0.1))
		var hinge := MeshInstance3D.new()                  # the leaf is its own hinge: it turns about the post it hangs on
		hinge.mesh = leaf.mesh(paint)
		hinge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hinge.position = Vector3(side * (wide * 0.5 - 0.19), 0, 0)
		node.add_child(hinge)
		leaves.append(hinge)
	var lock := Node3D.new()
	lock.position = Vector3(0, 1.08, 0)
	node.add_child(lock)
	for face: float in [1.0, -1.0]:                     # before the leaves on both sides
		var one := Sprite3D.new()
		one.texture = preload("res://assets/icons/lock.svg")
		one.pixel_size = 0.82 / 128.0
		one.shaded = false
		one.double_sided = false
		one.position = Vector3(0, 0, 0.09 * face)
		one.rotation.y = 0.0 if face > 0.0 else PI
		lock.add_child(one)
	return {"id": plan.gates[g]["id"], "leaves": leaves, "lock": lock}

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
	for n: Dictionary in _rules.news:
		if int(n["seq"]) > _seen:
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
		var eased := 1.0 - (1.0 - open) * (1.0 - open)
		(gate["leaves"][0] as Node3D).rotation.y = -1.75 * eased
		(gate["leaves"][1] as Node3D).rotation.y = 1.75 * eased
		var lock: Node3D = gate["lock"]
		lock.visible = open < 1.0
		lock.scale = Vector3.ONE * (1.0 + 0.9 * open)
		lock.position.y = 1.08 + 1.4 * open
		var tried: int = _rules.tick - int(_tried_at.get(gate["id"], -100000))
		lock.rotation.z = 0.42 * sin(tried * 0.85) * (1.0 - tried / float(NO)) if tried >= 0 and tried < NO else 0.0
		if _uppers.has(g):
			var upper: Node3D = _uppers[g]
			var sunk := sunk_part(g)
			upper.visible = sunk < 1.0
			upper.position.y = -(tall - low + 0.2) * sunk * sunk * (3.0 - 2.0 * sunk)
