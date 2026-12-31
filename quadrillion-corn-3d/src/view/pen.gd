extends Node3D
## The enclosure a new farm begins in (#265), as the rules have it (rules.pen, rules.pen_at): nothing here decides anything, and nothing here stops
## anybody. A high fence of broad planks, two leaves with a lock post between them, and a keyhole in it at the height of a hand. The key comes out of
## the ground where the last plant stood. When it was turned the pieces topple one after the other, lie for a moment and go into the ground.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const Told := preload("res://src/view/told.gd")
const LONG := 2.4                          # metres of one panel, before it is fitted to its piece
const LIES := 130                          # ticks a fallen piece lies there
const SINKS := 50                          # and those in which it goes into the ground
const NO := 30                             # ticks the leaves shake when the gate was tried without the key
const KEY_WAITS := 140                     # ticks the key stands where the last plant was: the field's feast (bonuses.gd) is first
const KEY_FLIES := 30                      # until it is in the pocket
static var STEEL: Color:
	get: return Look.paint(&"pen.steel", Color(0.70, 0.76, 0.82, 0.30))
static var DARK: Color:
	get: return Look.paint(&"pen.dark", Color(0.16, 0.18, 0.20, 0.45))
const HOLE := 1.18                         # metres over the ground: the keyhole

var shake := 0.0                           # of the eye: world_view.gd adds it to its own
var _rules: RefCounted = null
var _panels: Array[MultiMesh] = []         # two kinds of panel, so that the fence does not repeat itself at every step
var _where: Array = []                     # piece -> [which of the two, its place in it]
var _gate: Node3D = null
var _glow: MeshInstance3D = null           # round the keyhole, while the key is in the pocket
var _ring: MeshInstance3D = null           # and on the ground before it
var _key: MeshInstance3D = null
var _falls: Dictionary = {}                # piece -> which way it topples: 1 outwards, -1 inwards, 0 straight down. Asked when it begins to fall
var _still := false                        # every piece is where it stands
var _seen := 0

## A panel along +x from 0, its outer side to +z: a post with a cap, broad planks with pointed heads, and on the inner side two rails and a brace.
static func panel(tall: float, kind: int) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	s.box(Vector3(0, (tall + 0.16) * 0.5, 0), Vector3(0.24, tall + 0.16, 0.24), Farm.BEAM.lightened(0.18 + 0.05 * kind), Basis.IDENTITY, 63 - 8 - 4 - 48 - 3)
	s.block(Vector3(0, tall + 0.20, 0), Vector3(0.34, 0.09, 0.34), Farm.CREAM.darkened(0.10), 0.02)
	s.lump(Vector3(0, tall + 0.30, 0), Vector3(0.11, 0.11, 0.11), 8, 5, Farm.CREAM.darkened(0.04))
	var count := 7
	var from := 0.12
	var wide := (LONG - 0.24) / count
	for i in count:
		var n := i + kind * 11
		var x := from + wide * (i + 0.5)
		var top := tall - 0.10 - 0.12 * Farm.some(n * 5 + 1)
		var c: Color = Farm._aged(Farm.WOOD.lightened(0.20), 1100 + n, 0.22)
		var half := wide * 0.5 - 0.008
		s.box(Vector3(x, top * 0.5, 0.03), Vector3(half * 2.0, top, 0.06), c, Basis.IDENTITY, 12)
		for face: float in [1.0, -1.0]:                # the pointed head, seen from both sides
			var z := 0.03 + 0.03 * face
			var a := Vector3(x - half, top, z)
			var b := Vector3(x + half, top, z)
			var p := Vector3(x, top + 0.17, z)
			if face > 0.0:
				s.tri(a, b, p, c, Vector3.BACK)
			else:
				s.tri(b, a, p, c, Vector3.FORWARD)
	var rail: Color = Farm.BEAM.lightened(0.30)
	for y: float in [0.42, tall - 0.62]:
		s.box(Vector3(LONG * 0.5, y, -0.045), Vector3(LONG - 0.24, 0.19, 0.09), Farm._aged(rail, 1140 + int(y * 10.0), 0.12), Basis.IDENTITY, 3)
	var a := Vector2(0.20, 0.52) if kind == 0 else Vector2(LONG - 0.20, 0.52)      # the braces of two neighbours lean towards each other
	var b := Vector2(LONG - 0.20, tall - 0.72) if kind == 0 else Vector2(0.20, tall - 0.72)
	s.box(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, -0.032), Vector3(a.distance_to(b), 0.17, 0.064), Farm._aged(rail, 1150 + kind, 0.12), Basis(Vector3.BACK, (b - a).angle() if b.x > a.x else (a - b).angle()), 3)
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return Farm._dim(c, 0.72 + 0.28 * smoothstep(0.0, 0.7, p.y)))      # darker towards the ground
	return s

## The gate, along +x from 0 to `wide`, its outer side to +z: two high posts under a beam, two leaves, and the lock post between them.
static func gate(wide: float, tall: float) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	for x: float in [0.0, wide]:
		s.block(Vector3(x, (tall + 0.62) * 0.5, 0), Vector3(0.34, tall + 0.62, 0.34), Farm.BEAM.lightened(0.04), 0.03)
		s.block(Vector3(x, tall + 0.92, 0), Vector3(0.46, 0.10, 0.46), Farm.CREAM.darkened(0.10), 0.02)
		s.lump(Vector3(x, tall + 1.06, 0), Vector3(0.15, 0.15, 0.15), 10, 6, Farm.CREAM.darkened(0.04))
	s.block(Vector3(wide * 0.5, tall + 0.70, 0), Vector3(wide + 0.62, 0.26, 0.24), Farm.BEAM.lightened(0.14), 0.03)
	var half := wide * 0.5 - 0.17
	for side: float in [0.0, 1.0]:
		var x0 := 0.17 + side * half
		var planks := 5
		for i in planks:
			var x := x0 + half * (i + 0.5) / planks
			var arch := 0.42 * (1.0 - absf(x - wide * 0.5) / (wide * 0.5))      # the leaves rise to the middle
			s.of("painted")
			s.box(Vector3(x, (tall + arch) * 0.5 + 0.03, 0.02), Vector3(half / planks - 0.014, tall + arch - 0.10, 0.07), Farm._aged(Farm.TEAL.lerp(Farm.WOOD, 0.25), 1200 + i + int(side) * 7, 0.18))
		s.of("wood")
		for y: float in [0.45, tall - 0.45]:
			s.box(Vector3(x0 + half * 0.5, y, -0.045), Vector3(half - 0.03, 0.18, 0.07), Farm.CREAM.darkened(0.12))
			s.box(Vector3(x0 + half * (0.24 if side == 0.0 else 0.76), y, -0.087), Vector3(half * 0.46, 0.075, 0.02), DARK)      # iron straps
		var lean := Vector2(half - 0.10, tall - 1.10)
		s.box(Vector3(x0 + half * 0.5, tall * 0.5, -0.040), Vector3(lean.length(), 0.15, 0.06), Farm.CREAM.darkened(0.12), Basis(Vector3.BACK, lean.angle() * (1.0 if side == 0.0 else -1.0)))
	var mid := wide * 0.5
	s.box(Vector3(mid, tall * 0.5 + 0.16, 0.07), Vector3(0.22, tall + 0.20, 0.03), Farm.TEAL.darkened(0.30))      # no light between the leaves
	s.block(Vector3(mid, 0.80, -0.14), Vector3(0.34, 1.60, 0.20), Farm.BEAM.lightened(0.10), 0.03)      # the lock post stands on the ground, before where the leaves meet
	s.block(Vector3(mid, 1.64, -0.14), Vector3(0.42, 0.09, 0.28), Farm.CREAM.darkened(0.10), 0.02)
	s.of("metal")
	s.block(Vector3(mid, HOLE, -0.25), Vector3(0.29, 0.42, 0.035), Color(0.80, 0.62, 0.25, 0.35), 0.015)
	for p: Vector2 in [Vector2(-0.11, 0.17), Vector2(0.11, 0.17), Vector2(-0.11, -0.17), Vector2(0.11, -0.17)]:
		s.lump(Vector3(mid + p.x, HOLE + p.y, -0.27), Vector3(0.017, 0.017, 0.010), 6, 4, Farm.BEAM)
	var black := Color(0.05, 0.04, 0.04)
	s.of("plain")
	s.bar(Vector3(mid, HOLE + 0.045, -0.262), Vector3(mid, HOLE + 0.045, -0.272), 0.056, 0.056, 16, black)      # the keyhole
	s.quad(Vector3(mid + 0.028, HOLE + 0.04, -0.272), Vector3(mid - 0.028, HOLE + 0.04, -0.272), Vector3(mid - 0.052, HOLE - 0.12, -0.272), Vector3(mid + 0.052, HOLE - 0.12, -0.272), black, Vector3.FORWARD)
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return Farm._dim(c, 0.74 + 0.26 * smoothstep(0.0, 0.7, p.y)))
	return s

## The key: a steel ring, a shaft, two teeth, and a red ribbon. It lies along +z from its ring at 0, its teeth down: another key than the regions' golden one.
static func key(steel := STEEL, ribbon := Color("d8492f")) -> RefCounted:
	var s := Shapes.new()
	s.of("metal")
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		s.pipe(Vector3(cos(a), sin(a), 0) * 0.085, Vector3(cos(b), sin(b), 0) * 0.085, 0.020, 0.020, 6, steel)
	s.bar(Vector3(0.085, 0, 0), Vector3(0.40, 0, 0), 0.020, 0.018, 8, steel)
	s.block(Vector3(0.33, -0.055, 0), Vector3(0.036, 0.10, 0.026), steel, 0.005)
	s.block(Vector3(0.385, -0.045, 0), Vector3(0.036, 0.08, 0.026), steel, 0.005)
	s.lump(Vector3(0.115, 0, 0), Vector3(0.022, 0.032, 0.032), 8, 4, steel.darkened(0.2))
	s.of("cloth")
	for side: float in [-1.0, 1.0]:
		s.quad(Vector3(-0.08, 0.0, 0.012 * side), Vector3(-0.10, -0.03, 0.012 * side), Vector3(-0.17, -0.20 + 0.05 * side, 0.03 * side), Vector3(-0.12, -0.17 + 0.05 * side, 0.03 * side), ribbon)
		s.quad(Vector3(-0.10, -0.03, 0.012 * side), Vector3(-0.08, 0.0, 0.012 * side), Vector3(-0.12, -0.17 + 0.05 * side, 0.03 * side), Vector3(-0.17, -0.20 + 0.05 * side, 0.03 * side), ribbon)
	return s

func build(rules: RefCounted, paint: Material) -> void:
	_rules = rules
	var pen: Dictionary = rules.pen
	var tall: float = pen["tall"]
	var pieces: Array = pen["pieces"]
	var count := [0, 0]
	_where = []
	for i in pieces.size():
		_where.append([-1, 0] if pieces[i]["gate"] else [i % 2, count[i % 2]])
		if not pieces[i]["gate"]:
			count[i % 2] += 1
	for kind in 2:
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.mesh = Look.model(&"pen_panel", panel.bind(tall, kind), [tall, kind]).mesh(paint)
		m.instance_count = count[kind]
		_panels.append(m)
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(pen["rect"].position.x - 4.0, -4.0, pen["rect"].position.y - 4.0), Vector3(pen["rect"].size.x + 8.0, 10.0, pen["rect"].size.y + 8.0))      # wherever its pieces fall
		add_child(node)
	_gate = _part(Look.model(&"pen_gate", gate.bind(pen["gate"]["wide"], tall), [pen["gate"]["wide"], tall]), paint)
	var round_it := Shapes.new()
	for i in 4:
		var a := Vector2.from_angle(PI * 0.5 * i + PI * 0.25)
		var b := Vector2.from_angle(PI * 0.5 * (i + 1) + PI * 0.25)
		var at := func(v: Vector2, far: float) -> Vector3: return Vector3(v.x * far * 0.235, v.y * far * 0.325, 0)
		round_it.quad(at.call(b, 1.0), at.call(a, 1.0), at.call(a, 1.22), at.call(b, 1.22), Color("ffd23f"), Vector3.FORWARD)
	_glow = _part(round_it, Shapes.bright(), _gate)
	_glow.position = Vector3(float(pen["gate"]["wide"]) * 0.5, HOLE, -0.276)
	var ring := Shapes.new()
	for i in 32:
		var a := Vector3(cos(TAU * i / 32.0), 0, sin(TAU * i / 32.0))
		var b := Vector3(cos(TAU * (i + 1) / 32.0), 0, sin(TAU * (i + 1) / 32.0))
		ring.quad(a * 0.80, b * 0.80, b * 0.92, a * 0.92, Color("ffd23f"), Vector3.UP)
	_ring = _part(ring, Shapes.bright())
	var at: Vector2 = pen["gate"]["at"] - pen["gate"]["out"] * 1.25
	_ring.position = Vector3(at.x, 0.03, at.y)
	_key = _part(Look.model(&"key", key, [false]), paint)
	resync()

func _part(s: RefCounted, paint: Material, parent: Node = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = s.mesh(paint)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func resync() -> void:
	_falls = {}
	shake = 0.0
	_seen = _rules.news_count
	show_tick()

## Which way a piece topples: outwards where nothing stands there, else inwards, else it goes straight into the ground. The picture only: what the body
## may walk through is the rules' to say.
func way_of(i: int) -> int:
	if not _falls.has(i):
		var p: Dictionary = _rules.pen["pieces"][i]
		_falls[i] = 0
		for way: int in [1, -1]:
			if _free(p, way):
				_falls[i] = way
				break
	return _falls[i]

func _free(p: Dictionary, way: int) -> bool:
	var tall: float = _rules.pen["tall"]
	var from: Vector2 = p["from"]
	var out: Vector2 = p["out"] * way
	var box := Rect2(from + out * 0.2, Vector2.ZERO).expand(from + p["way"] * float(p["long"]) + out * 0.2).expand(from + out * tall).expand(from + p["way"] * float(p["long"]) + out * tall)
	if _rules.solids.any(func(s: Rect2) -> bool: return s.intersects(box)):
		return false
	var f: RefCounted = _rules.field
	for z in range(f.column(box.position.y), f.column(box.end.y) + 1):
		for x in range(f.column(box.position.x), f.column(box.end.x) + 1):
			if f.standing(z * f.grid + x):
				return false
	return true

## How a piece lies now, out of its upright place: a turn about its own foot, and how deep it has gone. {gone: it is not seen any more}
func lean(i: int) -> Dictionary:
	if _rules.pen_at == _rules.PEN_GONE:
		return {"turn": 0.0, "deep": 0.0, "gone": true}
	if _rules.penned():
		return {"turn": 0.0, "deep": 0.0, "gone": false}
	var age: int = _rules.tick - _rules.pen_falls_at(_rules.pen["pieces"][i])
	var falls: int = _rules.pen["fall"]
	if age <= 0:
		return {"turn": 0.0, "deep": 0.0, "gone": false}
	var way := way_of(i)
	var t := minf(1.0, age / float(falls))
	var sinks := clampf((age - falls - LIES) / float(SINKS), 0.0, 1.0)
	if way == 0:
		return {"turn": 0.0, "deep": (float(_rules.pen["tall"]) + 0.5) * t * t, "gone": t >= 1.0}
	var turn := (PI * 0.5 - 0.03) * t * t * (0.55 + 0.45 * t)      # slowly at first, then all at once
	var after := age - falls
	if after > 0 and after < 16:
		turn -= 0.075 * sin(PI * after / 16.0)                     # it springs once
	return {"turn": turn * way, "deep": 0.45 * sinks * sinks, "gone": sinks >= 1.0}

func show_tick() -> void:
	for n: Dictionary in Told.fresh(_rules, _seen):
		if String(n["kind"]) == "pen_fell":
			var p: Dictionary = _rules.pen["pieces"][int(n["piece"])]
			var far: float = _rules.place().distance_to((p["rect"] as Rect2).get_center())
			shake = maxf(shake, (0.017 if p["gate"] else 0.010) / (1.0 + 0.10 * far))
	_seen = _rules.news_count
	shake = 0.0 if shake < 0.0004 else shake * 0.86
	visible = _rules.pen_at != _rules.PEN_GONE and _rules.tick < _rules.pen_down() + LIES + SINKS + 2 or _rules.penned()
	if not visible:
		return
	var pieces: Array = _rules.pen["pieces"]
	var tried := _since("pen_locked")
	var still: bool = _rules.penned() and tried > NO + 1       # it stands: nothing of it is put anywhere anew (#270: thirty places in every tick)
	for i in pieces.size() if not (still and _still) else 0:
		var p: Dictionary = pieces[i]
		var how := lean(i)
		var way := Vector3(p["way"].x, 0, p["way"].y)
		var out := Vector3(p["out"].x, 0, p["out"].y)
		var stretch: float = 1.0 if p["gate"] else float(p["long"]) / LONG
		var stands := Transform3D(Basis(way * stretch, Vector3.UP, out), Vector3(p["from"].x, -float(how["deep"]), p["from"].y))
		var place := stands * Transform3D(Basis(Vector3.RIGHT, float(how["turn"])), Vector3.ZERO)
		if how["gone"]:
			place = Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -3, 0))
		if p["gate"]:
			if tried < NO:                             # no key: the leaves are pulled at, and hold
				place.origin += out * 0.035 * sin(tried * 1.1) * (1.0 - tried / float(NO))
			_gate.transform = place
		else:
			_panels[_where[i][0]].set_instance_transform(_where[i][1], place)
	_still = still
	var has: bool = _rules.pen_key()
	_glow.visible = has
	_glow.scale = Vector3.ONE * (1.0 + 0.06 * sin(_rules.tick * 0.12))
	_ring.visible = has
	_ring.scale = Vector3.ONE * (1.0 + 0.05 * sin(_rules.tick * 0.12))
	_show_key()

func _since(kind: String) -> int:
	return Told.since(_rules, kind)

## Whether the key is on its way to the pocket: until then the glass does not show it there (keys.gd).
static func on_its_way(rules: RefCounted) -> bool:
	return Told.since(rules, "pen_key") < KEY_WAITS + KEY_FLIES

## The key: out of the ground where the last plant stood, there until the field's feast is over, then to the player; and in the lock while it is turned.
func _show_key() -> void:
	_key.visible = false
	if _rules.pen_key():
		if on_its_way(_rules):
			var n: Dictionary = Told.last(_rules, "pen_key")
			var age: int = _rules.tick - int(n["tick"])
			var from: Vector2 = _rules.field.centre(int(n["plant"]))
			var up := smoothstep(14.0, 44.0, age)
			var at := Vector3(from.x, -0.45 + 1.15 * up + 0.05 * sin(age * 0.09) * up, from.y)
			var t := smoothstep(float(KEY_WAITS), float(KEY_WAITS + KEY_FLIES), age)
			var f: Vector2 = _rules.ahead()
			var to: Vector3 = _rules.eye() + Vector3(f.x * 0.5, -0.55, f.y * 0.5)
			_key.visible = true
			_key.transform = Transform3D((Basis(Vector3.UP, age * 0.07) * Basis(Vector3.BACK, -PI * 0.5)).scaled(Vector3.ONE * lerpf(1.9, 0.7, t)), at.lerp(to, t * t) + Vector3(0, 0.5 * sin(PI * t), 0))
	elif _rules.pen_at >= 0 and not lean(0)["gone"]:
		var age: int = _rules.tick - _rules.pen_at                # it goes in, turns once, stays there, and falls with the gate
		var goes := smoothstep(0.0, 14.0, age)
		var turn := smoothstep(18.0, 36.0, age)
		var at := Vector3(float(_rules.pen["gate"]["wide"]) * 0.5, HOLE + 0.02, -lerpf(0.95, 0.60, goes))      # in the gate's own measures: its outer side is +z
		_key.visible = true
		_key.transform = _gate.transform * Transform3D((Basis(Vector3.BACK, -PI * 0.5 * turn) * Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)).scaled(Vector3.ONE * 0.95), at)
