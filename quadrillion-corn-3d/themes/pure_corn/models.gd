extends RefCounted
## Pure Corn (#293): the farm with everything left out that can be. A thing is one or two plain bodies: a box, a cylinder, a ball, a cone. Cream for what
## stands, mint for what shelters or grows, gold for what is corn, money or a place for the hand, and nothing else. Nothing stands elsewhere than it did.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const CREAM := Color(0.95, 0.94, 0.90, 0.75)            # (the last number: 1 has no shine)
const PALE := Color(0.86, 0.87, 0.84, 0.8)
const MINT := Color(0.58, 0.84, 0.72, 0.75)
const DEEP := Color(0.36, 0.62, 0.54, 0.8)
const GOLD := Color(0.93, 0.76, 0.38, 0.45)
const DARK := Color(0.30, 0.35, 0.35, 0.6)
const LIGHT := Color(1.0, 0.97, 0.88)                   # and this shines

static func _new() -> RefCounted:
	var s := Shapes.new()
	s.as_is = true
	return s

static func _foot(s: RefCounted, from: int, foot := 1.0) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.86 + 0.14 * smoothstep(0.0, foot, p.y)) * (0.80 if out.y < -0.3 else 1.0)))

# ---- the yard ----------------------------------------------------------------------------------------------------------------

static func house(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], true)

static func house_far(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], false)

static func _house(data: Dictionary, near: bool) -> RefCounted:
	var s := _new()
	P.walls(data, func(from: Vector3, along: Vector3, long: float, out: Vector3) -> void:
		s.of("plaster")
		P.sheet(s, from, along, out, 0.0, long, 0.0, 0.40, 0.19, MINT)
		P.sheet(s, from, along, out, 0.0, long, 0.40, 3.5, 0.16, CREAM)
		for end: Vector3 in [from, from + along * long]:      # a post where two walls meet behind: the corner was open (#293's review; a wall drawn past its end came through the posts in front, #294's)
			if end.z > 6.0:
				s.box(end + Vector3(0, 1.75, 0), Vector3(0.40, 3.5, 0.40), CREAM)
		P.sheet(s, from, along, -out, 0.0, long, 0.06, 3.5, 0.15, CREAM.darkened(0.06)))
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._inside(p, out, c))
	s.of("plaster")
	P.room(s, PALE, 1, 0.0, 0.0)
	for x: float in [-6.0, -2.2, 2.2, 6.0]:
		s.box(Vector3(x, 1.80, 2.46), Vector3(0.22, 3.6, 0.22), CREAM)
	s.box(Vector3(0, 3.38, 2.40), Vector3(12.5, 0.30, 0.30), CREAM)
	for z: float in [4.6, 7.0, 9.4]:
		s.box(Vector3(0, 3.62, z), Vector3(11.6, 0.10, 0.10), PALE)
		if near:
			P.pane(s, Vector3(0, 3.54, z), Vector3(3.0, 0.03, 0.12), LIGHT)
	for x: float in [-4.1, 4.1]:                              # a window is a square of light
		P.pane(s, Vector3(x, 1.98, 2.27), Vector3(1.20, 1.20, 0.03), LIGHT)
	var r := P.roof(data)
	var front := float(r["front"])
	var back := float(r["back"])
	for side: float in [-1.0, 1.0]:
		s.of("enamel")
		s.quad(P.on_roof(r, side, 0.0, front, 0.06), P.on_roof(r, side, 0.0, back, 0.06), P.on_roof(r, side, 1.0, back, 0.06), P.on_roof(r, side, 1.0, front, 0.06), MINT, P.roof_up(r, side))
	s.of("plaster")
	P.roof_under(s, r, CREAM.darkened(0.08), CREAM, 0.16)
	P.gables(s, CREAM, CREAM.darkened(0.06))
	s.of("metal")
	s.bar(Vector3(0, float(r["ridge"]) + 0.08, front - 0.05), Vector3(0, float(r["ridge"]) + 0.08, back + 0.05), 0.07, 0.07, 6, GOLD)
	s.bar(Vector3(0, 4.66, 2.28), Vector3(0, 4.66, 2.20), 0.80, 0.80, 28 if near else 12, GOLD)      # the sign: a round of gold
	return s

static func machine(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, 0.0, 0), Vector3(0, 0.84, 0), 0.92, 0.92, 28, CREAM)
	s.bar(Vector3(0, 0.84, 0), Vector3(0, 0.98, 0), 1.0, 1.0, 28, MINT)
	_foot(s, 0, 0.6)
	s.of("metal")
	for x: float in [-0.90, 0.90]:
		for z: float in [-0.90, 0.90]:
			s.bar(Vector3(x * 0.74, 0.98, z * 0.74), Vector3(x * 0.74, 2.52, z * 0.74), 0.028, 0.028, 8, GOLD)
	s.of("enamel")
	s.bar(Vector3(0, 2.56, 0), Vector3(0, 2.66, 0), 1.25, 1.25, 28, MINT)      # (over the three lamps, which hang at 2.52)
	s.of("metal")
	s.lump(Vector3(0, 2.86, 0), Vector3(0.26, 0.26, 0.26), 16, 10, GOLD)
	s.lump(Vector3(0, 1.90, 0), Vector3(0.34, 0.18, 0.34), 18, 9, GOLD)      # the kettle
	s.bar(Vector3(0, 2.50, 0), Vector3(0, 2.06, 0), 0.014, 0.014, 5, DARK)
	s.of("enamel")                                            # the trough
	for z: float in [-0.74, 0.74]:
		s.box(Vector3(1.24, 0.82, z), Vector3(0.54, 0.46, 0.06), CREAM)
	s.box(Vector3(1.50, 0.82, 0), Vector3(0.06, 0.46, 1.54), CREAM)
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.06, 1.44), PALE)
	return s

static func stall(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.box(Vector3(0, 0.50, 0), Vector3(2.66, 1.0, 1.46), CREAM, Basis.IDENTITY, Shapes.BOTTOM)
	s.box(Vector3(0, 1.015, 0), Vector3(2.80, 0.05, 1.60), GOLD)
	_foot(s, 0, 0.6)
	for x: float in [-1.28, 1.28]:
		s.bar(Vector3(x, 1.03, 0), Vector3(x, 2.52, 0), 0.035, 0.035, 8, DARK.lightened(0.5))
	s.box(Vector3(0, 2.56, 0), Vector3(3.3, 0.08, 2.1), MINT)
	s.of("metal")
	s.bar(Vector3(0, 2.60, 0), Vector3(0, 3.24, 0), 0.02, 0.02, 6, DARK.lightened(0.5))
	s.bar(Vector3(0, 3.62, -0.03), Vector3(0, 3.62, 0.03), 0.40, 0.40, 28, GOLD)
	for side: float in [-1.0, 1.0]:                           # popcorn for a coin: two rounds on each side
		s.of("plain")
		s.bar(Vector3(-0.5, 0.52, side * 0.73), Vector3(-0.5, 0.52, side * 0.745), 0.20, 0.20, 20, Color(1.0, 0.98, 0.92))
		s.of("metal")
		s.bar(Vector3(0.5, 0.52, side * 0.73), Vector3(0.5, 0.52, side * 0.745), 0.20, 0.20, 20, GOLD)
	for i in 3:
		var at := Vector3(0.34 + i * 0.38, 1.04, 0.0)
		s.of("enamel")
		s.pipe(at, at + Vector3(0, 0.30, 0), 0.11, 0.15, 14, MINT if i == 1 else CREAM)
		s.of("plain")
		for k in 5:
			Farm.popcorn(s, at + Vector3(cos(k * 2.4) * 0.06, 0.32 + 0.03 * (k % 2), sin(k * 2.4) * 0.06), 0.08, 2)
	return s

# ---- what is held ------------------------------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.62), 0.016, 0.016, 10, CREAM)
	s.of("metal")
	s.bar(Vector3(0, -0.075, 0.245), Vector3(0, -0.034, 0.045), 0.022, 0.022, 12, GOLD)
	s.bar(Vector3(-0.30, 0.095, -0.66), Vector3(0.30, 0.095, -0.66), 0.018, 0.018, 8, GOLD)
	for i in 7:
		var x := -0.27 + i * 0.09
		s.bar(Vector3(x, 0.09, -0.665), Vector3(x, -0.08, -0.745), 0.008, 0.006, 6, CREAM)
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, 0.02, 0.32), Vector3(0, 0.02, 0.0), 0.12, 0.12, 24, MINT)
	s.pipe(Vector3(0, 0.025, 0.0), Vector3(0, 0.03, -0.655), 0.05, 0.205, 24, CREAM)
	s.pipe(Vector3(0, 0.03, -0.654), Vector3(0, 0.025, -0.02), 0.198, 0.045, 24, PALE.darkened(0.25), true)
	s.of("metal")
	s.bar(Vector3(0, 0.02, 0.005), Vector3(0, 0.02, -0.02), 0.125, 0.125, 24, GOLD)
	s.bar(Vector3(0, 0.03, -0.645), Vector3(0, 0.03, -0.66), 0.208, 0.208, 24, GOLD)
	s.bar(Vector3(0, -0.04, 0.10), Vector3(0, -0.21, 0.13), 0.03, 0.03, 10, CREAM)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, 0.02, 0.24), Vector3(0, 0.03, -0.14), 0.055, 0.055, 16, MINT)
	s.bar(Vector3(0, 0.03, -0.14), Vector3(0, 0.03, -0.52), 0.034, 0.034, 14, CREAM)
	s.pipe(Vector3(0, 0.03, -0.52), Vector3(0, 0.03, -0.40), 0.026, 0.026, 14, DARK, true)
	s.bar(Vector3(0, -0.03, 0.10), Vector3(0, -0.21, 0.16), 0.03, 0.03, 10, CREAM)
	s.of("metal")
	s.bar(Vector3(0, 0.03, -0.50), Vector3(0, 0.03, -0.525), 0.040, 0.040, 14, GOLD)
	s.bar(Vector3(0, -0.035, 0.03), Vector3(0, -0.10, 0.045), 0.009, 0.009, 6, GOLD)
	s.of("enamel")                                            # a bowl of popcorn on it
	s.pipe(Vector3(0, 0.075, 0.03), Vector3(0, 0.215, 0.03), 0.04, 0.105, 18, CREAM)
	s.pipe(Vector3(0, 0.215, 0.03), Vector3(0, 0.10, 0.03), 0.098, 0.03, 18, PALE, true)
	s.of("plain")
	for i in 7:
		var a := i * TAU / 7.0
		Farm.popcorn(s, Vector3(cos(a) * 0.058, 0.222, 0.03 + sin(a) * 0.058), 0.046, 2)
	Farm.popcorn(s, Vector3(0, 0.25, 0.03), 0.058, 3)
	s.of("metal")                                             # one thread to the end that burns (fuse.gd)
	var was := Vector3(0.055, 0.02, 0.12)
	for i in 6:
		var p := Vector3(0.055, 0.02, 0.12).bezier_interpolate(Vector3(0.14, 0.018, 0.125), Vector3(0.172, 0.03, 0.118), Fuse.END, (i + 1) / 6.0)
		s.pipe(was, p, 0.006, 0.006, 5, GOLD)
		was = p
	return s

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.pipe(Vector3(0, 0.08, 0.47), Vector3(0, 0.08, -0.40), 0.112, 0.112, 24, CREAM)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.47), 0.104, 0.104, 24, DARK, true)
	s.bar(Vector3(0, 0.08, 0.462), Vector3(0, 0.08, 0.47), 0.108, 0.108, 24, PALE)
	s.of("metal")
	s.pipe(Vector3(0, 0.08, -0.34), Vector3(0, 0.08, -0.40), 0.118, 0.118, 24, GOLD)
	s.pipe(Vector3(0, 0.08, -0.401), Vector3(0, 0.08, -0.40), 0.104, 0.118, 24, GOLD)
	s.of("enamel")
	s.bar(Vector3(0, -0.02, 0.22), Vector3(0, -0.24, 0.22), 0.03, 0.03, 10, MINT)
	s.bar(Vector3(0, -0.02, -0.12), Vector3(0, -0.18, -0.12), 0.028, 0.028, 10, MINT)
	s.of("cob")
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 14, 10, GOLD.lightened(0.1))
	return s

# ---- who works ---------------------------------------------------------------------------------------------------------------

static func robot_hull(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	P.pod(s, Vector2(0.25, 0.37), 0.14, 0.34, 0.12, CREAM, 1.0, 4)
	P.pod(s, Vector2(0.256, 0.376), 0.20, 0.24, 0.123, MINT, 1.0, 4, false)
	return s

static func robot_crate(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	var c := Vector3(0, 0.45, 0.24)
	s.of("enamel")
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), PALE)
	for side: float in [-1.0, 1.0]:
		s.box(c + Vector3(side * 0.232, 0.01, 0), Vector3(0.014, 0.20, 0.38), CREAM)
		s.box(c + Vector3(0, 0.01, side * 0.187), Vector3(0.46, 0.20, 0.014), CREAM)
	return s

static func robot_head(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, 0.335, -0.09), Vector3(0, 0.44, -0.09), 0.04, 0.04, 10, PALE)
	s.lump(Vector3(0, 0.555, -0.11), Vector3(0.22, 0.155, 0.16), 18, 10, CREAM)
	s.of("metal")
	s.block(Vector3(0, 0.545, -0.245), Vector3(0.30, 0.12, 0.04), DARK, 0.03)
	return s

static func robot_eyes(_usual: Callable, of: Array) -> RefCounted:
	var s := _new()
	var plain: bool = not of.is_empty() and of[0]
	s.of("lit")
	for side: float in [-1.0, 1.0]:
		s.lump(Robot.EYES + Vector3(side * 0.085, 0.024, -0.008), Vector3(0.030, 0.030, 0.010), 6 if plain else 12, 4 if plain else 6, Color(1.0, 0.86, 0.50))
	return s

static func robot_wheel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("rubber")
	s.bar(Vector3(-0.045, 0, 0), Vector3(0.045, 0, 0), Robot.WHEEL, Robot.WHEEL, 20, DARK)
	s.of("enamel")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.045, 0, 0), Vector3(side * 0.052, 0, 0), 0.09, 0.09, 16, CREAM)
	return s

static func porter_body(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, 0.145, 0.02), Vector3(0, 0.50, 0.02), 0.19, 0.19, 24, CREAM)
	s.bar(Vector3(0, 0.26, 0.02), Vector3(0, 0.30, 0.02), 0.195, 0.195, 24, MINT)
	s.of("metal")
	s.bar(Vector3(-0.20, Porter.WHEEL, 0.03), Vector3(0.20, Porter.WHEEL, 0.03), 0.03, 0.03, 8, DARK)
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 8, 6, DARK)
	return s

static func porter_top(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.lump(Vector3(0, 0.685, -0.02), Vector3(0.19, 0.135, 0.14), 18, 9, CREAM)
	s.of("metal")
	s.block(Vector3(0, 0.712, -0.145), Vector3(0.26, 0.10, 0.03), DARK, 0.025)      # (its eyes are at 0.71: porter_view.gd, FACE)
	s.of("enamel")
	s.pipe(Vector3(0, 0.765, 0), Vector3(0, Porter.RIM, 0), 0.15, 0.203, 24, CREAM)
	s.pipe(Vector3(0, Porter.RIM, 0), Vector3(0, 0.775, 0), 0.196, 0.144, 24, PALE, true)
	s.bar(Vector3(0, 0.765, 0), Vector3(0, 0.78, 0), 0.15, 0.15, 18, PALE)
	s.of("metal")
	s.pipe(Vector3(0, Porter.RIM - 0.012, 0), Vector3(0, Porter.RIM + 0.004, 0), 0.205, 0.207, 24, GOLD)
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.0, int(of[0]) if not of.is_empty() else 0)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.75, int(of[0]) if not of.is_empty() else 0)

## A stem and a ball.
static func _tree(big: float, level: int) -> RefCounted:
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 2.9, 0) * big, 0.16 * big, 0.12 * big, [10, 6, 5][level], CREAM.darkened(0.12))
	var from: int = s.corners()
	s.of("leaves")
	s.lump(Vector3(0, 4.05, 0) * big, Vector3(2.05, 1.85, 2.05) * big, [22, 12, 8][level], [12, 7, 5][level], MINT)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, 0.72 + 0.32 * smoothstep(-0.9, 0.8, out.y)))
	return s

## A stem and a cone.
static func pine(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 1.4, 0), 0.14, 0.12, [10, 6, 4][level], CREAM.darkened(0.12))
	s.of("needles")
	var from: int = s.corners()
	s.bar(Vector3(0, 1.2, 0), Vector3(0, 7.3, 0), 1.55, 0.02, [22, 10, 7][level], DEEP)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.62 if out.y < -0.5 else 1.0) * (0.88 + 0.16 * smoothstep(1.0, 7.0, p.y))))
	return s

static func boulder(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("stone")
	s.lump(Vector3(0, 0.45, 0), Vector3(1.24, 1.16, 1.12), [18, 10, 7][level], [10, 6, 4][level], PALE)
	if level < 2:
		s.lump(Vector3(0.74, 0.16, 0.50), Vector3(0.62, 0.54, 0.58), [12, 8][level], [7, 4][level], PALE.darkened(0.06))
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return P.dim(c, 0.80 + 0.22 * smoothstep(-0.1, 1.1, p.y)))
	return s

static func windmill(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 7.6, 0), 2.20, 0.62, [24, 12, 8][level], CREAM)
	s.lump(Vector3(0, 7.6, 0), Vector3(0.66, 0.66, 0.66), [16, 10, 6][level], [8, 5, 4][level], MINT)
	s.bar(Vector3(0, Marks.AXLE.y, 0.3), Vector3(0, Marks.AXLE.y, 2.0), 0.14, 0.14, 8, CREAM)
	return s

static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	for i in 3:
		var turn := Basis(Vector3.BACK, TAU * i / 3.0)
		for f: float in [-1.0, 1.0]:
			s.quad(turn * Vector3(-0.10, 0.25, 0.03 * f), turn * Vector3(0.22, 0.25, 0.03 * f + 0.05), turn * Vector3(0.05, Marks.ARM, 0.03 * f), turn * Vector3(-0.05, Marks.ARM, 0.03 * f), CREAM, Vector3(0, 0, f))
	s.of("metal")
	s.lump(Vector3(0, 0, 0.12), Vector3(0.30, 0.30, 0.30), 14, 8, GOLD)
	return s

static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [24, 12, 8][level]
	s.of("enamel")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 11.15, 0), 2.30, 1.10, round, CREAM)
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.95, 0), 1.10, 1.10, round, LIGHT)
	s.of(was)
	s.bar(Vector3(0, 12.95, 0), Vector3(0, 14.9, 0), 1.40, 0.0, round, MINT)
	if level < 2:
		s.of("metal")
		s.bar(Vector3(0, 11.05, 0), Vector3(0, 11.15, 0), 1.30, 1.30, round, GOLD)
	return s

static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, -0.02, 0), Vector3(0, 1.30, 0), 0.05, 0.05, 6, CREAM)
	s.pipe(Vector3(0, 1.0, 0), Vector3(long, 1.0, 0), 0.02, 0.02, 4, CREAM)
	return s
