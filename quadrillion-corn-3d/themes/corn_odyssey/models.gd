extends RefCounted
## Corn Odyssey (#292): the farm as the first village of an adventure. Everything is a size too thick and a shade too bright: timber and plaster, red roofs,
## gold on every cap, flags, and a gem wherever something is worth finding. Few sides and large ones, so that each thing is known by its outline from far off.
## Nothing stands elsewhere than it did.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const RED := Color(0.86, 0.25, 0.19, 0.8)               # (the last number: 1 has no shine)
const BLUE := Color(0.20, 0.44, 0.88, 0.7)
const GOLD := Color(1.0, 0.77, 0.16, 0.35)
const WOOD := Color(0.74, 0.46, 0.22, 0.9)
const DARK := Color(0.42, 0.26, 0.13, 0.9)
const STONE := Color(0.71, 0.67, 0.59, 0.95)
const CREAM := Color(1.0, 0.91, 0.72, 0.9)
const GREEN := Color(0.27, 0.70, 0.24, 0.9)
const PURPLE := Color(0.55, 0.30, 0.84, 0.7)
const STEEL := Color(0.72, 0.76, 0.82, 0.3)
const CORN := Color(1.0, 0.80, 0.20, 0.5)
const GEM := Color(0.45, 0.95, 1.0)                     # and these shine
const FIRE := Color(1.0, 0.62, 0.20)

static func _new() -> RefCounted:
	var s := Shapes.new()
	s.as_is = true
	return s

static func _foot(s: RefCounted, from: int, foot := 1.0) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.74 + 0.26 * smoothstep(0.0, foot, p.y)) * (0.68 if out.y < -0.3 else 1.0)))

## A cut stone that shines by itself: two points, base to base.
static func _gem(s: RefCounted, at: Vector3, r: float, c: Color, sides := 6) -> void:
	var was: String = s.of("lit")
	s.bar(at, at + Vector3(0, r * 1.5, 0), r, 0.0, sides, c, c.lightened(0.45))
	s.bar(at, at - Vector3(0, r * 0.8, 0), r, 0.0, sides, c.darkened(0.12), c.darkened(0.3))
	s.of(was)

## A pole with a pennant that flies to +x.
static func _flag(s: RefCounted, at: Vector3, high: float, c: Color, long := 0.9) -> void:
	s.of("wood")
	s.bar(at, at + Vector3(0, high, 0), 0.045, 0.035, 5, DARK)
	s.of("metal")
	s.lump(at + Vector3(0, high + 0.05, 0), Vector3(0.08, 0.08, 0.08), 6, 4, GOLD)
	s.of("cloth")
	for f: float in [-1.0, 1.0]:
		s.tri(at + Vector3(0.03, high - 0.02, 0.006 * f), at + Vector3(0.03, high - 0.50, 0.006 * f), at + Vector3(long, high - 0.30, 0.10 + 0.006 * f), c, Vector3(0, 0, f))

## A round shield with a cob on it, on a side that looks to -z.
static func _shield(s: RefCounted, at: Vector3, r: float, fine := true) -> void:
	s.of("metal")
	s.bar(at, at + Vector3(0, 0, -0.10), r, r, 10, GOLD)
	s.of("enamel")
	s.bar(at + Vector3(0, 0, -0.10), at + Vector3(0, 0, -0.14), r * 0.84, r * 0.80, 10, BLUE)
	s.of("cob")
	s.lump(at + Vector3(0, 0.03, -0.16), Vector3(r * 0.24, r * 0.58, 0.08), 8 if fine else 6, 6 if fine else 4, CORN)
	s.of("leaf")
	for side: float in [-1.0, 1.0]:
		s.tri(at + Vector3(side * r * 0.06, -r * 0.62, -0.17), at + Vector3(side * r * 0.50, -r * 0.05, -0.17), at + Vector3(side * r * 0.16, r * 0.10, -0.19), GREEN, Vector3.FORWARD)

# ---- the yard ----------------------------------------------------------------------------------------------------------------

static func house(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], true)

static func house_far(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], false)

static func _house(data: Dictionary, near: bool) -> RefCounted:
	var s := _new()
	P.walls(data, func(from: Vector3, along: Vector3, long: float, out: Vector3) -> void:
		var mid := from + along * long * 0.5
		var flat := func(high: float, thick: float) -> Vector3: return Vector3(long, high, thick) if along.x > 0.5 else Vector3(thick, high, long)
		s.of("stone")                                            # large stones below, plaster above, and timber as thick as an arm between
		var n := maxi(1, roundi(long / 1.1)) if near else 1
		for k in n:
			var x0 := long * k / n
			var x1 := long * (k + 1) / n
			P.sheet(s, from, along, out, x0 + 0.02, x1 - 0.02, 0.0, 0.52 + 0.14 * (k % 2), 0.24, P.aged(STONE, 20 + k, 0.10))
			P.sheet(s, from, along, out, x0 + 0.02, x1 - 0.02, 0.54 + 0.14 * (k % 2), 1.06, 0.21, P.aged(STONE.darkened(0.06), 40 + k, 0.10))
		s.of("plaster")
		P.sheet(s, from, along, out, 0.0, long, 1.06, 3.5, 0.15, CREAM)
		P.sheet(s, from, along, -out, 0.0, long, 0.06, 3.5, 0.15, CREAM.darkened(0.12))
		s.of("wood")
		P.sheet(s, from, along, out, 0.0, long, 1.02, 1.26, 0.19, DARK)
		var posts := maxi(1, roundi(long / 2.3))
		for k in posts + 1:
			var x := clampf(long * k / posts, 0.14, long - 0.14)
			P.sheet(s, from, along, out, x - 0.14, x + 0.14, 1.26, 3.5, 0.19, P.aged(DARK, k, 0.08))
			if near and k < posts:                                  # and a brace from post to post
				var a := from + along * (x + 0.14) + out * 0.17
				var b := from + along * (long * (k + 1) / posts - 0.14) + out * 0.17
				s.quad(a + Vector3.UP * 1.26, a + Vector3.UP * 1.50, b + Vector3.UP * 3.5, b + Vector3.UP * 3.26, DARK.lightened(0.06), out)
		s.box(mid + Vector3(0, 3.44, 0), flat.call(0.22, 0.40), DARK))
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._inside(p, out, c))
	s.of("wood")
	P.room(s, WOOD.darkened(0.12), 7 if near else 1, 0.03, 0.12)
	s.of("stone")
	s.block(Vector3(0, 0.04, 2.16), Vector3(4.4, 0.10, 0.70), STONE, 0.04)
	s.of("wood")
	for x: float in [-6.0, -2.2, 2.2, 6.0]:                   # posts with a gold cap, and a shoe of stone
		s.block(Vector3(x, 1.80, 2.46), Vector3(0.44, 3.6, 0.44), WOOD, 0.07)
		s.of("stone")
		s.block(Vector3(x, 0.22, 2.46), Vector3(0.60, 0.44, 0.60), STONE, 0.08)
		s.of("metal")
		s.block(Vector3(x, 3.05, 2.46), Vector3(0.50, 0.16, 0.50), GOLD, 0.04)
		s.of("wood")
	s.block(Vector3(0, 3.38, 2.40), Vector3(12.6, 0.46, 0.50), DARK, 0.08)
	for x: float in [-3.7, 3.7]:
		s.box(Vector3(x, 3.42, 6.7), Vector3(0.22, 0.20, 8.2), DARK)
	for z: float in [4.6, 7.0, 9.4]:
		s.box(Vector3(0, 3.62, z), Vector3(11.6, 0.20, 0.20), DARK)
		if near:                                                  # a lantern under each beam
			s.of("metal")
			s.box(Vector3(0, 3.40, z), Vector3(0.05, 0.24, 0.05), GOLD)
			P.bulb(s, Vector3(0, 3.22, z), 0.12, FIRE, 6)
			s.of("wood")
	for x: float in [-4.1, 4.1]:                              # windows with shutters, and a box of flowers under each
		var at := Vector3(x, 1.98, 2.285)
		s.of("wood")
		s.block(at, Vector3(1.40, 1.30, 0.10), DARK, 0.03)
		P.pane(s, at + Vector3(0, 0, -0.06), Vector3(1.10, 1.00, 0.02), Color(1.0, 0.86, 0.50))
		s.box(at + Vector3(0, 0, -0.075), Vector3(0.07, 1.0, 0.02), DARK)
		s.box(at + Vector3(0, 0, -0.075), Vector3(1.10, 0.07, 0.02), DARK)
		s.of("painted")
		for side: float in [-1.0, 1.0]:
			s.block(at + Vector3(side * 0.88, 0, -0.06), Vector3(0.36, 1.20, 0.07), BLUE, 0.03)
		if near:
			s.of("wood")
			s.block(at + Vector3(0, -0.80, -0.16), Vector3(1.30, 0.22, 0.26), WOOD, 0.04)
			s.of("leaf")
			for i in 5:
				s.lump(at + Vector3(-0.50 + 0.25 * i, -0.62, -0.17), Vector3(0.13, 0.12, 0.11), 6, 4, [RED, GOLD, PURPLE][i % 3])
	_roof(s, P.roof(data), near)
	s.of("plaster")
	P.gables(s, CREAM, CREAM.darkened(0.12))
	s.of("wood")
	if near:
		for side: float in [-1.0, 1.0]:                          # timber in the front over the door
			s.box(Vector3(side * 2.4, 4.16, 2.27), Vector3(0.20, 1.40, 0.06), DARK, Basis(Vector3.BACK, side * 0.5), 63 - 16)
			s.box(Vector3(side * 4.6, 3.80, 2.27), Vector3(0.18, 0.70, 0.06), DARK, Basis.IDENTITY, 63 - 16)
	_shield(s, Vector3(0, 4.66, 2.26), 0.98, near)
	return s

## Red slabs in three steps, a gold ridge with a ball at each end, a chimney like a small tower, and two flags.
static func _roof(s: RefCounted, r: Dictionary, near: bool) -> void:
	var front := float(r["front"])
	var back := float(r["back"])
	for side: float in [-1.0, 1.0]:
		var up := P.roof_up(r, side)
		s.of("shingle")
		for row in 3:
			var a := row / 3.0
			var b := (row + 1) / 3.0 + 0.03
			var n := 6 if near else 1
			for k in n:
				var z0 := lerpf(front, back, k / float(n)) + (0.03 if near else 0.0)
				var z1 := lerpf(front, back, (k + 1) / float(n)) - (0.03 if near else 0.0)
				var c := P.aged(RED if (row + k) % 2 == 0 else RED.darkened(0.10), row * 7 + k, 0.08)
				var over := 0.20 - row * 0.05
				s.quad(P.on_roof(r, side, a, z0, over + 0.10), P.on_roof(r, side, a, z1, over + 0.10), P.on_roof(r, side, b, z1, over), P.on_roof(r, side, b, z0, over), c, up)
				s.quad(P.on_roof(r, side, a, z0, over - 0.04), P.on_roof(r, side, a, z1, over - 0.04), P.on_roof(r, side, a, z1, over + 0.10), P.on_roof(r, side, a, z0, over + 0.10), c.darkened(0.25), Vector3(side, -0.4, 0).normalized())
	s.of("wood")
	P.roof_under(s, r, DARK, WOOD, 0.26)
	var ridge := float(r["ridge"])
	s.of("metal")
	s.bar(Vector3(0, ridge + 0.14, front - 0.12), Vector3(0, ridge + 0.14, back + 0.12), 0.17, 0.17, 6, GOLD)
	for z: float in [front - 0.12, back + 0.12]:
		s.lump(Vector3(0, ridge + 0.16, z), Vector3(0.30, 0.30, 0.30), 8, 5, GOLD)
	_flag(s, Vector3(0, ridge + 0.3, front + 0.1), 1.7, BLUE, 1.1)
	_flag(s, Vector3(0, ridge + 0.3, back - 0.1), 1.4, RED, 0.9)
	s.of("stone")
	s.block(Vector3(3.3, 5.6, 8.7), Vector3(0.95, 2.6, 0.95), STONE, 0.08)
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		s.block(Vector3(3.3, 7.04, 8.7) + turn * Vector3(0.36, 0, 0.36), Vector3(0.30, 0.30, 0.30), STONE.lightened(0.06), 0.04)

static func machine(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("stone")                                             # a hearth of large stones with a fire in it, and a black kettle over it under a small red roof
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		for k in 3:
			s.block(turn * Vector3(-0.62 + 0.62 * k, 0.21, 0.78), Vector3(0.60, 0.42, 0.30), P.aged(STONE, i * 3 + k, 0.10), 0.06, turn)
			s.block(turn * Vector3(-0.31 + 0.62 * (k % 2), 0.63, 0.78), Vector3(0.60, 0.42, 0.28), P.aged(STONE.darkened(0.05), 20 + i * 3 + k, 0.10), 0.06, turn)
	s.block(Vector3(0, 0.90, 0), Vector3(1.96, 0.14, 1.96), STONE.lightened(0.08), 0.05)
	s.box(Vector3(0, 0.42, 0), Vector3(1.30, 0.84, 1.30), STONE.darkened(0.35))
	_foot(s, 0, 0.7)
	for side: float in [-1.0, 1.0]:                           # the fire is seen through an arch on two sides
		var was: String = s.of("lit")
		for k in 5:
			var x := -0.30 + 0.15 * k
			var high := 0.20 + 0.26 * sin(PI * (k + 0.5) / 5.0)
			s.tri(Vector3(x - 0.09, 0.10, side * 0.94), Vector3(x + 0.09, 0.10, side * 0.94), Vector3(x, 0.10 + high, side * 0.94), FIRE if k % 2 == 0 else Color(1.0, 0.86, 0.36), Vector3(0, 0, side))
		s.of(was)
	s.of("wood")
	for x: float in [-0.90, 0.90]:
		for z: float in [-0.90, 0.90]:
			s.block(Vector3(x, 1.72, z), Vector3(0.17, 1.60, 0.17), WOOD, 0.04)
			s.of("metal")
			s.block(Vector3(x, 1.02, z), Vector3(0.23, 0.12, 0.23), GOLD, 0.03)
			s.of("wood")
	s.block(Vector3(0, 2.56, 0), Vector3(2.24, 0.16, 2.24), DARK, 0.05)
	s.of("shingle")
	for i in 4:                                               # the roof: four sides in two steps
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		s.quad(turn * Vector3(-1.30, 2.62, 1.30), turn * Vector3(1.30, 2.62, 1.30), turn * Vector3(0.62, 3.14, 0.62), turn * Vector3(-0.62, 3.14, 0.62), RED if i % 2 == 0 else RED.darkened(0.10), turn * Vector3(0, 0.78, 0.62))
		s.quad(turn * Vector3(-0.70, 3.10, 0.70), turn * Vector3(0.70, 3.10, 0.70), turn * Vector3(0.0, 3.72, 0.0), turn * Vector3(0.0, 3.72, 0.0), RED.lightened(0.06) if i % 2 == 0 else RED.darkened(0.04), turn * Vector3(0, 0.75, 0.66))
	s.of("metal")
	s.lump(Vector3(0, 3.78, 0), Vector3(0.15, 0.15, 0.15), 8, 5, GOLD)
	_gem(s, Vector3(0, 3.98, 0), 0.10, GEM)
	s.bar(Vector3(0, 2.50, 0), Vector3(0, 2.10, 0), 0.03, 0.03, 5, DARK.darkened(0.3))
	s.lump(Vector3(0, 1.90, 0), Vector3(0.36, 0.22, 0.36), 10, 6, Color(0.16, 0.15, 0.17, 0.35))
	s.bar(Vector3(0, 2.02, 0), Vector3(0, 2.07, 0), 0.31, 0.33, 10, GOLD)
	# the trough: a chest without its lid
	s.of("wood")
	for z: float in [-0.74, 0.74]:
		s.block(Vector3(1.24, 0.82, z), Vector3(0.56, 0.50, 0.10), WOOD, 0.03)
	s.block(Vector3(1.50, 0.82, 0), Vector3(0.10, 0.50, 1.58), WOOD, 0.03)
	s.box(Vector3(1.24, 0.61, 0), Vector3(0.52, 0.08, 1.44), DARK)
	s.of("metal")
	for z: float in [-0.76, 0.0, 0.76]:
		s.block(Vector3(1.515, 0.82, z), Vector3(0.14, 0.54, 0.14), GOLD, 0.03)
	return s

static func stall(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("wood")                                              # a merchant's table under a striped tent
	for k in 6:
		s.block(Vector3(-1.15 + 0.46 * k, 0.52, 0), Vector3(0.44, 0.96, 1.50), P.aged(WOOD, k, 0.10), 0.04)
	s.block(Vector3(0, 0.97, 0), Vector3(2.90, 0.13, 1.68), DARK.lightened(0.08), 0.04)
	_foot(s, 0, 0.7)
	s.of("metal")
	for x: float in [-1.40, 1.40]:
		for z: float in [-0.78, 0.78]:
			s.block(Vector3(x, 0.52, z), Vector3(0.14, 1.0, 0.14), GOLD, 0.03)
	for side: float in [-1.0, 1.0]:                           # what is sold here, and what for: painted on both sides
		s.of("painted")
		s.bar(Vector3(-0.56, 0.50, side * 0.76), Vector3(-0.56, 0.50, side * 0.80), 0.28, 0.28, 8, BLUE)
		s.bar(Vector3(0.56, 0.50, side * 0.76), Vector3(0.56, 0.50, side * 0.80), 0.28, 0.28, 8, RED)
		s.of("plain")
		for i in 4:
			var a := i * TAU / 3.0 + 0.4
			var r := 0.085 if i < 3 else 0.0
			s.lump(Vector3(-0.56 + cos(a) * r, 0.50 + sin(a) * r, side * 0.81), Vector3(0.085, 0.085, 0.04), 7, 4, Color(1.0, 0.94, 0.76))
		s.of("metal")
		s.bar(Vector3(0.56, 0.50, side * 0.80), Vector3(0.56, 0.50, side * 0.83), 0.16, 0.16, 8, GOLD)
	s.of("wood")
	for x: float in [-1.34, 1.34]:
		for z: float in [-0.70, 0.70]:
			s.bar(Vector3(x, 1.03, z), Vector3(x * 1.22, 2.50, z * 1.5), 0.06, 0.05, 6, DARK)
	s.of("cloth")
	var rim := [Vector3(-1.80, 2.46, -1.20), Vector3(1.80, 2.46, -1.20), Vector3(1.80, 2.46, 1.20), Vector3(-1.80, 2.46, 1.20)]
	var top := Vector3(0, 3.30, 0)
	for i in 4:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % 4]
		var n := 6 if i % 2 == 0 else 4
		var out := (a + b) * 0.5
		out.y = 0.0
		var way := (out.normalized() + Vector3.UP * 1.3).normalized()
		for k in n:
			var p := a.lerp(b, k / float(n))
			var q := a.lerp(b, (k + 1) / float(n))
			var c := RED if k % 2 == 0 else CREAM
			s.tri(p, q, top, c, way)
			s.tri(p, q, (p + q) * 0.5 - Vector3(0, 0.30, 0), c.darkened(0.08), out.normalized())      # and what hangs down from its edge
	s.of("metal")
	s.bar(top - Vector3(0, 0.05, 0), Vector3(0, 3.28, 0), 0.04, 0.04, 5, GOLD)
	s.bar(Vector3(0, 3.62, -0.06), Vector3(0, 3.62, 0.06), 0.40, 0.40, 10, GOLD)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(0, 3.62, side * 0.06), Vector3(0, 3.62, side * 0.075), 0.30, 0.30, 10, CORN.lightened(0.15))
	# on the table: tubs of popcorn, and a small chest
	for i in 3:
		var at := Vector3(0.30 + i * 0.40, 1.04, 0.12 * (i % 2) - 0.10)
		s.of("wood")
		s.pipe(at, at + Vector3(0, 0.30, 0), 0.13, 0.17, 7, WOOD)
		s.of("metal")
		s.pipe(at + Vector3(0, 0.20, 0), at + Vector3(0, 0.25, 0), 0.165, 0.172, 7, GOLD)
		s.of("plain")
		for k in 5:
			Farm.popcorn(s, at + Vector3(cos(k * 2.4) * 0.07, 0.33 + 0.03 * (k % 2), sin(k * 2.4) * 0.07), 0.085, 2)
	s.of("wood")
	s.block(Vector3(-0.80, 1.18, 0.0), Vector3(0.52, 0.30, 0.36), DARK.lightened(0.1), 0.05)
	s.of("metal")
	s.block(Vector3(-0.80, 1.18, 0.0), Vector3(0.12, 0.33, 0.39), GOLD, 0.03)
	return s

# ---- what is held ------------------------------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("wood")                                              # a thick staff, and at its end a comb of gold with a red stone in it
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.58), 0.026, 0.024, 6, WOOD)
	s.of("metal")
	s.lump(Vector3(0, -0.125, 0.48), Vector3(0.04, 0.04, 0.04), 6, 4, GOLD)
	s.of("cloth")
	s.bar(Vector3(0, -0.075, 0.245), Vector3(0, -0.034, 0.045), 0.031, 0.031, 6, RED)
	s.of("metal")
	for t: float in [0.0, 1.0]:
		s.bar(Vector3(0, -0.075, 0.245).lerp(Vector3(0, -0.034, 0.045), t), Vector3(0, -0.075, 0.245).lerp(Vector3(0, -0.034, 0.045), t + (0.08 if t < 0.5 else -0.08)), 0.034, 0.034, 6, GOLD)
	s.block(Vector3(0, 0.098, -0.655), Vector3(0.64, 0.075, 0.085), GOLD, 0.02)
	s.block(Vector3(0, 0.094, -0.60), Vector3(0.10, 0.09, 0.10), GOLD.darkened(0.1), 0.02)
	_gem(s, Vector3(0, 0.148, -0.655), 0.030, Color(1.0, 0.30, 0.35))
	for i in 7:
		var x := -0.27 + i * 0.09
		s.bar(Vector3(x, 0.09, -0.68), Vector3(x, 0.02, -0.77), 0.018, 0.016, 5, GOLD)
		s.bar(Vector3(x, 0.02, -0.77), Vector3(x, -0.085, -0.75), 0.016, 0.004, 5, GOLD.lightened(0.15))
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("wood")                                              # a bellows behind, a blue barrel with gold hoops, and a horn of brass that swallows
	for side: float in [-1.0, 1.0]:
		s.block(Vector3(0, 0.02 + side * 0.075, 0.30), Vector3(0.20, 0.022, 0.20), WOOD, 0.008, Basis(Vector3.RIGHT, side * 0.16))
	s.of("cloth")
	s.bar(Vector3(0, 0.02, 0.33), Vector3(0, 0.02, 0.24), 0.060, 0.105, 6, RED.darkened(0.15))
	s.of("painted")
	s.bar(Vector3(0, 0.02, 0.245), Vector3(0, 0.02, 0.15), 0.118, 0.132, 8, BLUE)
	s.bar(Vector3(0, 0.02, 0.15), Vector3(0, 0.02, 0.055), 0.132, 0.118, 8, BLUE)
	s.bar(Vector3(0, 0.02, 0.055), Vector3(0, 0.02, -0.03), 0.118, 0.066, 8, BLUE.darkened(0.12))
	s.of("metal")
	for z: float in [0.235, 0.15, 0.065]:
		s.bar(Vector3(0, 0.02, z + 0.012), Vector3(0, 0.02, z - 0.012), 0.137 if z == 0.15 else 0.126, 0.137 if z == 0.15 else 0.126, 8, GOLD)
	_gem(s, Vector3(0, 0.165, 0.15), 0.028, GEM)
	s.pipe(Vector3(0, 0.024, -0.03), Vector3(0, 0.026, -0.36), 0.056, 0.060, 8, GOLD.darkened(0.08))
	s.pipe(Vector3(0, 0.03, -0.36), Vector3(0, 0.03, -0.54), 0.060, 0.125, 10, GOLD)
	s.pipe(Vector3(0, 0.03, -0.54), Vector3(0, 0.03, -0.655), 0.125, 0.215, 10, GOLD.lightened(0.08))
	s.pipe(Vector3(0, 0.03, -0.655), Vector3(0, 0.03, -0.6551), 0.222, 0.200, 10, GOLD.lightened(0.2))
	s.pipe(Vector3(0, 0.03, -0.654), Vector3(0, 0.03, -0.54), 0.200, 0.115, 10, DARK.darkened(0.3), true)
	s.pipe(Vector3(0, 0.03, -0.54), Vector3(0, 0.03, -0.36), 0.115, 0.050, 10, DARK.darkened(0.5), true)
	s.of("wood")
	s.block(Vector3(0, 0.185, 0.15), Vector3(0.04, 0.035, 0.24), DARK, 0.012)
	for z: float in [0.05, 0.25]:
		s.block(Vector3(0, 0.155, z), Vector3(0.036, 0.055, 0.03), DARK, 0.010)
	s.block(Vector3(0, -0.125, 0.10), Vector3(0.055, 0.17, 0.075), WOOD, 0.018)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("wood")                                              # a blunderbuss: a stock of wood, a barrel that opens like a bell, and a pan of popcorn on it
	s.block(Vector3(0, 0.0, 0.07), Vector3(0.105, 0.125, 0.36), WOOD, 0.028)
	s.block(Vector3(0, -0.13, 0.13), Vector3(0.062, 0.19, 0.088), DARK, 0.022, Basis(Vector3.RIGHT, 0.25))
	s.of("metal")
	s.block(Vector3(0, 0.0, -0.09), Vector3(0.115, 0.135, 0.05), GOLD, 0.015)
	s.block(Vector3(0, 0.0, 0.235), Vector3(0.115, 0.135, 0.04), GOLD, 0.015)
	s.bar(Vector3(0, -0.052, 0.03), Vector3(0, -0.105, 0.045), 0.012, 0.010, 5, GOLD)
	s.bar(Vector3(0, 0.03, -0.10), Vector3(0, 0.03, -0.40), 0.042, 0.046, 8, STEEL)
	for z: float in [-0.16, -0.28]:
		s.bar(Vector3(0, 0.03, z), Vector3(0, 0.03, z - 0.03), 0.052, 0.052, 8, GOLD)
	s.pipe(Vector3(0, 0.03, -0.40), Vector3(0, 0.03, -0.54), 0.046, 0.100, 8, GOLD)
	s.pipe(Vector3(0, 0.03, -0.54), Vector3(0, 0.03, -0.5401), 0.106, 0.090, 8, GOLD.lightened(0.2))
	s.pipe(Vector3(0, 0.03, -0.539), Vector3(0, 0.03, -0.41), 0.090, 0.034, 8, DARK.darkened(0.5), true)
	s.of("wood")                                              # the pan
	s.pipe(Vector3(0, 0.060, 0.03), Vector3(0, 0.215, 0.03), 0.050, 0.108, 7, WOOD.lightened(0.08))
	s.pipe(Vector3(0, 0.215, 0.03), Vector3(0, 0.100, 0.03), 0.098, 0.040, 7, DARK, true)
	s.of("metal")
	s.pipe(Vector3(0, 0.196, 0.03), Vector3(0, 0.222, 0.03), 0.106, 0.113, 7, GOLD)
	s.of("plain")
	for i in 7:
		var a := i * TAU / 7.0
		Farm.popcorn(s, Vector3(cos(a) * 0.060, 0.226, 0.03 + sin(a) * 0.060), 0.046, 2)
	Farm.popcorn(s, Vector3(0, 0.255, 0.03), 0.060, 3)
	s.of("metal")                                             # the match on its right, to the end that burns (fuse.gd)
	s.bar(Vector3(0.050, 0.020, 0.120), Vector3(0.082, 0.020, 0.120), 0.024, 0.020, 6, GOLD)
	s.of("cloth")
	var was := Vector3(0.080, 0.020, 0.120)
	for i in 6:
		var p := Vector3(0.080, 0.020, 0.120).bezier_interpolate(Vector3(0.140, 0.018, 0.125), Vector3(0.172, 0.030, 0.118), Fuse.END, (i + 1) / 6.0)
		s.pipe(was, p, 0.010, 0.010, 5, CREAM.darkened(0.2 + 0.1 * (i % 2)))
		was = p
	return s

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("painted")                                           # a hand cannon: a red barrel in gold bands, with a dragon's teeth round its mouth
	s.pipe(Vector3(0, 0.08, 0.47), Vector3(0, 0.08, -0.40), 0.118, 0.118, 8, RED)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.47), 0.104, 0.104, 8, DARK.darkened(0.5), true)
	s.bar(Vector3(0, 0.08, 0.462), Vector3(0, 0.08, 0.476), 0.122, 0.122, 8, RED.darkened(0.15))      # (closed behind)
	s.of("metal")
	for z: float in [0.48, 0.20, -0.08, -0.34]:
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.065), 0.132, 0.132, 8, GOLD)
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z + 0.001), 0.132, 0.104, 8, GOLD)
		s.pipe(Vector3(0, 0.08, z - 0.066), Vector3(0, 0.08, z - 0.065), 0.104, 0.132, 8, GOLD)
	for i in 8:                                               # the teeth
		var a := TAU * (i + 0.5) / 8.0
		s.bar(Vector3(cos(a) * 0.118, 0.08 + sin(a) * 0.118, -0.405), Vector3(cos(a) * 0.105, 0.08 + sin(a) * 0.105, -0.475), 0.026, 0.0, 4, CREAM.lightened(0.3))
	for side: float in [-1.0, 1.0]:                           # and its eyes
		_gem(s, Vector3(side * 0.085, 0.185, -0.30), 0.028, GEM)
	s.of("wood")
	s.block(Vector3(0, -0.12, 0.22), Vector3(0.055, 0.25, 0.078), DARK, 0.02)
	s.block(Vector3(0, -0.09, -0.12), Vector3(0.052, 0.19, 0.068), DARK, 0.018)
	s.of("metal")
	s.block(Vector3(0, 0.225, -0.16), Vector3(0.03, 0.06, 0.08), GOLD, 0.01)
	s.pipe(Vector3(0, 0.285, -0.14), Vector3(0, 0.285, -0.18), 0.046, 0.046, 6, GOLD)
	s.pipe(Vector3(0, 0.285, -0.18), Vector3(0, 0.285, -0.14), 0.036, 0.036, 6, DARK, true)
	s.of("cob")
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 8, 7, CORN)
	s.of("leaf")
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		s.leaf(Vector3(cos(a) * 0.07, 0.08 + sin(a) * 0.07, -0.37), Vector3(cos(a), sin(a), -0.9).normalized(), 0.14, 0.06, 0.0, 0.0, 2, GREEN.darkened(0.2), GREEN.lightened(0.1))
	return s

# ---- who works ---------------------------------------------------------------------------------------------------------------

## A squire on wheels: a blue cart with gold edges, and a helmet with a plume for a head.
static func robot_hull(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("painted")
	s.block(Vector3(0, 0.25, 0), Vector3(0.52, 0.20, 0.76), BLUE, 0.05)
	s.of("wood")
	s.block(Vector3(0, 0.14, 0), Vector3(0.40, 0.08, 0.64), DARK, 0.02)
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		s.block(Vector3(side * 0.245, 0.25, 0), Vector3(0.05, 0.24, 0.80), GOLD, 0.02)
		s.block(Vector3(side * 0.27, 0.21, -0.40), Vector3(0.04, 0.07, 0.18), STEEL, 0.012, Basis(Vector3.RIGHT, 0.35))
	s.block(Vector3(0, 0.25, -0.385), Vector3(0.44, 0.13, 0.04), GOLD, 0.02)
	_gem(s, Vector3(0, 0.255, -0.415), 0.035, Color(1.0, 0.30, 0.35), 4)
	P.bulb(s, Vector3(0, 0.27, 0.385), 0.035, FIRE, 6)
	return s

static func robot_crate(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	var c := Vector3(0, 0.45, 0.24)
	s.of("wood")                                              # a chest that stands open
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), DARK)
	for side: float in [-1.0, 1.0]:
		s.block(c + Vector3(side * 0.228, 0.015, 0), Vector3(0.032, 0.21, 0.40), WOOD, 0.01)
		s.block(c + Vector3(0, 0.015, side * 0.184), Vector3(0.47, 0.21, 0.032), WOOD, 0.01)
	s.of("metal")
	for x: float in [-0.236, 0.236]:
		for z: float in [-0.192, 0.192]:
			s.block(c + Vector3(x, 0.02, z), Vector3(0.052, 0.235, 0.052), GOLD, 0.012)
	s.block(c + Vector3(0, 0.03, 0.205), Vector3(0.08, 0.09, 0.02), GOLD, 0.01)
	return s

static func robot_head(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	s.bar(Vector3(0, 0.335, -0.09), Vector3(0, 0.43, -0.09), 0.07, 0.10, 6, STEEL.darkened(0.3))
	s.block(Vector3(0, 0.545, -0.11), Vector3(0.40, 0.26, 0.30), STEEL, 0.07)      # the helmet
	s.block(Vector3(0, 0.655, -0.11), Vector3(0.30, 0.10, 0.24), STEEL.lightened(0.08), 0.05)
	s.block(Vector3(0, 0.545, -0.262), Vector3(0.34, 0.10, 0.03), Color(0.10, 0.10, 0.14, 0.4), 0.01)      # the slit it looks out of
	s.block(Vector3(0, 0.615, -0.255), Vector3(0.42, 0.045, 0.05), GOLD, 0.015)
	s.block(Vector3(0, 0.47, -0.255), Vector3(0.42, 0.045, 0.05), GOLD, 0.015)
	s.block(Vector3(0, 0.57, -0.27), Vector3(0.05, 0.22, 0.04), GOLD, 0.015)
	s.of("cloth")                                             # the plume
	for i in 4:
		s.lump(Vector3(0, 0.74 + 0.045 * sin(PI * i / 3.0), -0.20 + 0.10 * i), Vector3(0.05, 0.09 - 0.012 * i, 0.075), 6, 4, RED if i % 2 == 0 else RED.lightened(0.12))
	return s

static func robot_eyes(_usual: Callable, of: Array) -> RefCounted:
	var s := _new()
	var plain: bool = not of.is_empty() and of[0]
	s.of("lit")
	for side: float in [-1.0, 1.0]:
		var at := Robot.EYES + Vector3(side * 0.085, 0.024, -0.012)
		s.block(at, Vector3(0.060, 0.060, 0.012), GEM, 0.018 if not plain else 0.0)
	return s

static func robot_wheel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("wood")
	s.bar(Vector3(-0.045, 0, 0), Vector3(0.045, 0, 0), Robot.WHEEL, Robot.WHEEL, 10, DARK)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.045, 0, 0), Vector3(side * 0.056, 0, 0), 0.105, 0.100, 10, WOOD)
		s.of("metal")
		s.bar(Vector3(side * 0.056, 0, 0), Vector3(side * 0.072, 0, 0), 0.045, 0.030, 6, GOLD)
		s.of("wood")
	return s

static func porter_body(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("wood")                                              # a barrel on two wheels
	s.bar(Vector3(0, 0.145, 0.02), Vector3(0, 0.30, 0.02), 0.165, 0.215, 8, WOOD)
	s.bar(Vector3(0, 0.30, 0.02), Vector3(0, 0.40, 0.02), 0.215, 0.215, 8, WOOD.lightened(0.06))
	s.bar(Vector3(0, 0.40, 0.02), Vector3(0, 0.515, 0.02), 0.215, 0.165, 8, WOOD)
	s.of("metal")
	for y: float in [0.20, 0.345, 0.47]:
		s.bar(Vector3(0, y, 0.02), Vector3(0, y + 0.03, 0.02), 0.222 if y > 0.3 and y < 0.4 else 0.198, 0.222 if y > 0.3 and y < 0.4 else 0.198, 8, GOLD)
	_gem(s, Vector3(0, 0.35, -0.215), 0.04, Color(1.0, 0.30, 0.35), 4)
	s.bar(Vector3(-0.20, Porter.WHEEL, 0.03), Vector3(0.20, Porter.WHEEL, 0.03), 0.035, 0.035, 6, DARK)
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 6, 5, DARK)
	s.pipe(Vector3(0, 0.10, 0.19), Vector3(0, 0.22, 0.12), 0.022, 0.030, 5, STEEL)
	return s

static func porter_top(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	s.block(Vector3(0, 0.665, -0.02), Vector3(0.36, 0.26, 0.27), STEEL, 0.06)
	s.block(Vector3(0, 0.712, -0.155), Vector3(0.30, 0.085, 0.03), Color(0.10, 0.10, 0.14, 0.4), 0.01)      # (its eyes are at 0.71: porter_view.gd, FACE)
	s.block(Vector3(0, 0.775, -0.15), Vector3(0.38, 0.04, 0.05), GOLD, 0.012)
	s.block(Vector3(0, 0.650, -0.15), Vector3(0.38, 0.04, 0.05), GOLD, 0.012)
	s.of("wood")                                              # and a tub on its head
	s.pipe(Vector3(0, 0.765, 0), Vector3(0, Porter.RIM, 0), 0.150, 0.205, 8, WOOD)
	s.pipe(Vector3(0, Porter.RIM, 0), Vector3(0, 0.775, 0), 0.192, 0.140, 8, DARK, true)
	s.bar(Vector3(0, 0.765, 0), Vector3(0, 0.79, 0), 0.150, 0.150, 8, DARK)
	s.of("metal")
	s.pipe(Vector3(0, Porter.RIM - 0.03, 0), Vector3(0, Porter.RIM + 0.006, 0), 0.207, 0.214, 8, GOLD)
	s.pipe(Vector3(0, Porter.RIM + 0.006, 0), Vector3(0, Porter.RIM + 0.007, 0), 0.214, 0.190, 8, GOLD)
	s.pipe(Vector3(0, 0.84, 0), Vector3(0, 0.87, 0), 0.170, 0.176, 8, GOLD.darkened(0.1))
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.0, int(of[0]) if not of.is_empty() else 0)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.75, int(of[0]) if not of.is_empty() else 0)

## A thick trunk and a few large lumps with flat sides: a tree as a child cuts it from a potato.
static func _tree(big: float, level: int) -> RefCounted:
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 1.1, 0) * big, 0.42 * big, 0.30 * big, [7, 6, 5][level], DARK)
	s.pipe(Vector3(0, 1.1, 0) * big, Vector3(0, 3.0, 0) * big, 0.30 * big, 0.22 * big, [7, 6, 5][level], DARK.lightened(0.06))
	var from: int = s.corners()
	s.of("leaves")
	var crown := [[Vector3(0.0, 4.0, 0.0), 1.75, 0], [Vector3(1.45, 3.1, 0.5), 1.05, 1], [Vector3(-1.4, 3.3, -0.55), 1.10, 2], [Vector3(-0.2, 5.4, 0.1), 1.0, 1], [Vector3(0.3, 3.1, -1.35), 0.9, 2]]
	var leaf := [GREEN, Color(0.50, 0.80, 0.22, 0.9), Color(0.18, 0.58, 0.28, 0.9)]
	for c: Array in crown if level == 0 else (crown.slice(0, 4) if level == 1 else crown.slice(0, 1)):
		var r: float = float(c[1]) * big * (1.0 if level < 2 else 1.14)
		s.knob(c[0] * big, Vector3(r, r * 0.9, r), [8, 6, 5][level], [5, 4, 3][level], leaf[c[2]], 0.10, int(c[1] * 10), 1.0)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.60 + 0.44 * smoothstep(-0.9, 0.7, out.y)) * (0.86 + 0.16 * smoothstep(2.4, 5.6, p.y / big))))
	if level == 0:                                            # apples, as every such tree has
		s.of("enamel")
		for i in 7:
			var a := i * 2.4
			s.lump(Vector3(cos(a) * 1.22, 3.5 + 0.4 * sin(i * 1.7), sin(a) * 1.22) * big, Vector3(0.13, 0.13, 0.13) * big, 6, 4, RED)
	return s

static func pine(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 1.6, 0), 0.26, 0.20, [6, 5, 4][level], DARK)
	s.of("needles")
	var from: int = s.corners()
	var tiers: int = [3, 3, 2][level]
	for i in tiers:
		var t := i / float(tiers)
		var low := lerpf(1.2, 5.4, t)
		s.bar(Vector3(0, low, 0), Vector3(0, minf(low + 6.6 / tiers + 0.7, 7.35), 0), lerpf(1.65, 0.75, t), 0.02, [7, 6, 5][level], [Color(0.13, 0.50, 0.36, 0.9), Color(0.16, 0.58, 0.40, 0.9), Color(0.22, 0.66, 0.44, 0.9)][i])
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.55 if out.y < -0.5 else 1.0) * (0.84 + 0.20 * smoothstep(1.0, 7.0, p.y))))
	return s

## The stone with the sword in it.
static func boulder(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("stone")
	s.knob(Vector3(0, 0.50, 0), Vector3(1.24, 1.20, 1.12), [8, 6, 5][level], [5, 4, 3][level], STONE, 0.16, 4, 1.0, Basis(Vector3.UP, 0.4))
	if level < 2:
		s.knob(Vector3(0.74, 0.18, 0.50), Vector3(0.64, 0.56, 0.60), [7, 5][level], [4, 3][level], STONE.darkened(0.08), 0.16, 7, 1.0, Basis(Vector3.UP, 1.1))
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return P.dim(c, 0.70 + 0.32 * smoothstep(-0.1, 1.1, p.y)))
	if level == 1:                                            # (from afar a blade and its guard are enough)
		s.of("metal")
		s.box(Vector3(-0.15, 1.95, 0.0), Vector3(0.10, 0.95, 0.03), STEEL, Basis(Vector3.BACK, 0.12))
		s.box(Vector3(-0.215, 2.47, 0.0), Vector3(0.46, 0.08, 0.08), GOLD, Basis(Vector3.BACK, 0.12))
	if level == 0:
		s.of("metal")
		s.block(Vector3(-0.15, 1.95, 0.0), Vector3(0.10, 0.95, 0.03), STEEL, 0.01, Basis(Vector3.BACK, 0.12))
		s.block(Vector3(-0.215, 2.47, 0.0), Vector3(0.46, 0.08, 0.08), GOLD, 0.02, Basis(Vector3.BACK, 0.12))
		s.block(Vector3(-0.245, 2.68, 0.0), Vector3(0.07, 0.34, 0.07), DARK, 0.02, Basis(Vector3.BACK, 0.12))
		_gem(s, Vector3(-0.27, 2.88, 0.0), 0.06, Color(1.0, 0.30, 0.35), 4)
	return s

## A mill of stone with a red hat, as stands at the edge of every first village.
static func windmill(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [8, 8, 6][level]
	s.of("stone")
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 0.5, 0), 2.28, 2.20, round, STONE.darkened(0.10))
	s.bar(Vector3(0, 0.5, 0), Vector3(0, 6.0, 0), 2.10, 1.50, round, STONE)
	s.of("wood")
	s.bar(Vector3(0, 6.0, 0), Vector3(0, 6.35, 0), 1.72, 1.72, round, DARK)
	s.of("shingle")
	s.bar(Vector3(0, 6.35, 0), Vector3(0, 9.3, 0), 1.95, 0.0, round, RED, RED.lightened(0.1))
	s.of("wood")
	s.bar(Vector3(0, Marks.AXLE.y, 0.8), Vector3(0, Marks.AXLE.y, 2.0), 0.26, 0.22, 6, DARK)
	if level < 2:
		s.of("metal")
		s.lump(Vector3(0, 9.35, 0), Vector3(0.22, 0.22, 0.22), 6, 4, GOLD)
		s.of("wood")
		s.block(Vector3(0, 1.45, -2.02), Vector3(1.1, 1.9, 0.20), DARK, 0.05)
		for k in 3:                                            # small windows up its side
			var a := 1.2 + k * 2.1
			var r := lerpf(2.10, 1.50, (2.2 + k * 1.3 - 0.5) / 5.5)
			P.pane(s, Vector3(cos(a) * r, 2.2 + k * 1.3, sin(a) * r), Vector3(0.12 + 0.4 * absf(sin(a)), 0.55, 0.12 + 0.4 * absf(cos(a))), Color(1.0, 0.86, 0.50))
	if level == 0:
		_flag(s, Vector3(0, 9.4, 0), 1.2, BLUE, 0.9)
	return s

## Four arms, each with cloth in another colour: it was mended with what there was.
static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for i in 4:
		var turn := Basis(Vector3.BACK, PI * 0.5 * i + 0.3)
		s.of("wood")
		s.box(turn * Vector3(0, Marks.ARM * 0.5, 0), Vector3(0.16, Marks.ARM, 0.12), DARK, turn)
		s.of("cloth")
		var c: Color = [CREAM, RED, CREAM.darkened(0.08), BLUE][i]
		for f: float in [-1.0, 1.0]:
			s.quad(turn * Vector3(0.08, 0.9, 0.07 * f), turn * Vector3(1.05, 0.9, 0.07 * f), turn * Vector3(1.05, Marks.ARM - 0.1, 0.07 * f), turn * Vector3(0.08, Marks.ARM - 0.1, 0.07 * f), c, Vector3(0, 0, f))
		s.of("wood")
		for k in 4:
			s.box(turn * Vector3(0.56, 0.9 + (Marks.ARM - 1.0) * k / 3.0, 0), Vector3(1.0, 0.07, 0.16), DARK.lightened(0.08), turn)
	s.of("metal")
	s.lump(Vector3(0, 0, 0.12), Vector3(0.36, 0.36, 0.30), 8, 5, GOLD)
	return s

## The tower of somebody who reads at night: stone, a hat of purple slate that leans, and a stone of light that floats over it.
static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [8, 8, 6][level]
	s.of("stone")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 0.7, 0), 2.36, 2.25, round, STONE.darkened(0.10))
	s.bar(Vector3(0, 0.7, 0), Vector3(0, 10.6, 0), 1.95, 1.20, round, STONE)
	s.bar(Vector3(0, 10.6, 0), Vector3(0, 11.15, 0), 1.25, 1.85, round, STONE.lightened(0.05))
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.6, 0), 1.45, 1.45, round, Color(1.0, 0.84, 0.46))
	s.of(was)
	s.of("stone")
	for k in round if level < 2 else 0:
		var a := TAU * (k + 0.5) / round
		s.block(Vector3(cos(a) * 1.50, 11.88, sin(a) * 1.50), Vector3(0.34, 1.50, 0.34), STONE, 0.05, Basis(Vector3.UP, -a))
	s.bar(Vector3(0, 12.6, 0), Vector3(0, 12.95, 0), 1.95, 1.95, round, STONE.darkened(0.05))
	s.of("shingle")
	s.bar(Vector3(0, 12.95, 0), Vector3(0.5, 15.4, 0.2), 2.15, 0.55, round, PURPLE, PURPLE.lightened(0.1))
	s.bar(Vector3(0.5, 15.4, 0.2), Vector3(1.1, 16.6, 0.4), 0.55, 0.0, round, PURPLE.lightened(0.1))
	if level < 2:
		_gem(s, Vector3(0, 17.4, 0), 0.42, GEM, 6)
		s.of("wood")
		s.block(Vector3(0, 1.7, -1.88), Vector3(1.1, 2.0, 0.2), DARK, 0.05)
		s.of("metal")
		for y: float in [4.0, 7.4]:
			s.bar(Vector3(0, y, 0), Vector3(0, y + 0.22, 0), lerpf(1.95, 1.20, (y - 0.7) / 9.9) + 0.05, lerpf(1.95, 1.20, (y - 0.7) / 9.9) + 0.04, round, GOLD)
	return s

static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := _new()
	s.of("wood")
	s.block(Vector3(0, 0.66, 0), Vector3(0.20, 1.36, 0.20), WOOD, 0.04)
	s.bar(Vector3(0, 1.34, 0), Vector3(0, 1.54, 0), 0.13, 0.0, 4, DARK)
	for y: float in [0.50, 1.02]:
		s.box(Vector3(long * 0.5, y, 0), Vector3(long, 0.15, 0.07), WOOD.darkened(0.08 if y > 0.8 else 0.0))
	return s

## Far off: a castle on every other hill, and islands that have not come down yet.
static func horizon(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var Sky := preload("res://src/view/sky.gd")
	var c := Color(0.62, 0.72, 0.90)
	var a := 0.3
	var i := 0
	while a < TAU - 0.3:
		var k := i * 7
		if i % 2 == 0:                                            # a castle: a wall, and towers with hats
			var wide := 0.05 + 0.03 * P.some(k)
			Sky.board(s, a, a + wide, -0.01, 0.022, c, 0.976, 0.3)
			for j in 3:
				var x := a + wide * (0.08 + 0.38 * j)
				var high := 0.040 + 0.022 * P.some(k + j)
				Sky.board(s, x, x + wide * 0.16, 0.0, high, c.darkened(0.04), 0.975, 0.25)
				Sky.board(s, x - wide * 0.03, x + wide * 0.19, high, high + 0.018, Color(0.80, 0.52, 0.56), 0.975, 0.25, high + 0.0)
				Sky.board(s, x + wide * 0.04, x + wide * 0.12, high + 0.018, high + 0.030, Color(0.80, 0.52, 0.56), 0.975, 0.25)
		else:                                                    # an island in the air, with a tree on it
			var wide := 0.045 + 0.03 * P.some(k + 3)
			var at := 0.13 + 0.07 * P.some(k + 4)
			Sky.board(s, a, a + wide, at, at + 0.010, Color(0.56, 0.80, 0.52), 0.972, 0.15)
			Sky.board(s, a + wide * 0.12, a + wide * 0.88, at - 0.016, at, Color(0.66, 0.60, 0.62), 0.972, 0.15)
			Sky.board(s, a + wide * 0.34, a + wide * 0.66, at - 0.030, at - 0.016, Color(0.60, 0.54, 0.58), 0.972, 0.15)
			Sky.board(s, a + wide * 0.40, a + wide * 0.62, at + 0.010, at + 0.030, Color(0.42, 0.70, 0.46), 0.972, 0.15)
		a += 0.34 + 0.22 * P.some(k + 5)
		i += 1
	return s
