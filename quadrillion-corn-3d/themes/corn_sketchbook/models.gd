extends RefCounted
## Corn Sketchbook (#292): the farm as somebody drew it on a morning with nothing else to do. The shapes are the usual ones, a little out of true (the profile's
## wobble does that), washed thin and outlined in pencil; and what was lying on the desk got into the picture: pencils, a pen, a bottle of ink, rolled and folded
## paper. Colours here are the ones the paint box had; the profile washes them out. Nothing stands elsewhere than it did.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const YELLOW := Color(0.96, 0.76, 0.22, 0.8)            # a pencil's paint (the last number: 1 has no shine)
const PINK := Color(0.93, 0.56, 0.58, 0.95)             # its rubber
const TIN := Color(0.72, 0.74, 0.76, 0.4)               # what holds the rubber
const BARE := Color(0.90, 0.76, 0.56, 0.95)             # sharpened wood
const LEAD := Color(0.25, 0.25, 0.29, 0.5)
const PAPER := Color(0.97, 0.95, 0.89, 1.0)
const INK := Color(0.16, 0.22, 0.42, 0.45)
const RED := Color(0.86, 0.36, 0.30, 0.9)
const BLUE := Color(0.36, 0.55, 0.80, 0.9)
const GREEN := Color(0.45, 0.68, 0.38, 0.95)
const CORN := Color(0.98, 0.80, 0.30, 0.6)

## A pencil from its rubber at `from` to its point at `to`.
static func _pencil(s: RefCounted, from: Vector3, to: Vector3, r: float, c := YELLOW, fine := true) -> void:
	var long := from.distance_to(to)
	var along := (to - from) / long
	var tip := minf(long * 0.22, r * 4.2)
	var end := minf(long * 0.10, r * 1.6)
	s.of("enamel")
	s.bar(from + along * end * 1.7, to - along * tip, r, r, 6, c)
	s.of("metal")
	s.bar(from + along * end, from + along * end * 1.7, r * 1.04, r * 1.04, 6 if not fine else 8, TIN)
	s.of("rubber")
	s.bar(from, from + along * end, r * 0.98, r * 0.98, 6 if not fine else 8, PINK)
	s.of("wood")
	s.bar(to - along * tip, to - along * tip * 0.30, r, r * 0.32, 6, BARE)
	s.of("enamel")
	s.bar(to - along * tip * 0.30, to, r * 0.32, 0.0, 6, LEAD)

## A row of small paper flags from `a` to `b`, which hangs a little.
static func _bunting(s: RefCounted, a: Vector3, b: Vector3, count: int, high := 0.34) -> void:
	s.of("cloth")
	var out := (b - a).cross(Vector3.UP).normalized()
	for i in count:
		var t0 := i / float(count)
		var t1 := (i + 1) / float(count)
		var p := a.lerp(b, t0) - Vector3(0, 0.5 * sin(PI * t0), 0) * high
		var q := a.lerp(b, t1) - Vector3(0, 0.5 * sin(PI * t1), 0) * high
		var c: Color = [RED, PAPER, BLUE, YELLOW][i % 4]
		for f: float in [-1.0, 1.0]:
			s.tri(p + out * 0.004 * f, q + out * 0.004 * f, (p + q) * 0.5 - Vector3(0, high, 0) + out * 0.004 * f, c, out * f)

## A sheet folded into a wheel that the wind turns: four wings, each of two colours, round a pin.
static func _pinwheel(s: RefCounted, at: Vector3, r: float, way := Vector3.BACK) -> void:
	var x := way.cross(Vector3.UP).normalized()
	var y := x.cross(way).normalized()
	s.of("cloth")
	for i in 4:
		var a := PI * 0.5 * i
		var u := x * cos(a) + y * sin(a)
		var v := x * cos(a + PI * 0.5) + y * sin(a + PI * 0.5)
		var c: Color = [RED, BLUE, YELLOW, GREEN][i]
		for f: float in [-1.0, 1.0]:
			s.tri(at + way * 0.01 * f, at + u * r + way * 0.01 * f, at + (u + v) * r * 0.5 + way * (0.18 * r + 0.01 * f), c, way * f)
			s.tri(at + way * 0.01 * f, at + (u + v) * r * 0.5 + way * (0.18 * r + 0.01 * f), at + (u + v) * r * 0.48 + way * 0.01 * f, PAPER, way * f)
	s.of("metal")
	s.lump(at + way * minf(r * 0.2, 0.16), Vector3.ONE * minf(r * 0.07, 0.16), 6, 4, TIN)

# ---- the yard ----------------------------------------------------------------------------------------------------------------

static func house(usual: Callable, of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var r := P.roof(of[0])
	_pencil(s, Vector3(0, float(r["ridge"]) + 0.24, float(r["back"]) - 0.2), Vector3(0, float(r["ridge"]) + 0.24, float(r["front"]) - 0.5), 0.22)      # one lies along the ridge, its point over the door,
	_pencil(s, Vector3(6.75, 0.0, 2.75), Vector3(6.55, 5.3, 2.62), 0.15, BLUE)        # one leans at the corner,
	_bunting(s, Vector3(-6.0, 3.25, 2.16), Vector3(-2.2, 3.25, 2.16), 5)
	_bunting(s, Vector3(2.2, 3.25, 2.16), Vector3(6.0, 3.25, 2.16), 5)
	_pinwheel(s, Vector3(-3.3, 5.75, 2.05), 0.62, Vector3.FORWARD)
	return s

## (From afar the pencil on the ridge is still there.)
static func house_far(usual: Callable, of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var r := P.roof(of[0])
	_pencil(s, Vector3(0, float(r["ridge"]) + 0.24, float(r["back"]) - 0.2), Vector3(0, float(r["ridge"]) + 0.24, float(r["front"]) - 0.5), 0.22, YELLOW, false)
	return s

static func machine(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.of("cloth")                                            # a hat folded from a sheet, as a painter wears
	for side: float in [-1.0, 1.0]:
		s.tri(Vector3(-1.25, 2.66, side * 0.02), Vector3(1.25, 2.66, side * 0.02), Vector3(0, 3.62, side * 0.02), PAPER, Vector3(0, 0.2, side).normalized())
		s.quad(Vector3(-1.32, 2.62, side * 0.05), Vector3(1.32, 2.62, side * 0.05), Vector3(1.20, 2.90, side * 0.16), Vector3(-1.20, 2.90, side * 0.16), PAPER.darkened(0.06), Vector3(0, 0.3, side).normalized())
	_pencil(s, Vector3(-0.98, 0.0, -1.04), Vector3(-0.98, 2.3, -1.04), 0.07, RED)
	_pinwheel(s, Vector3(0.0, 3.25, 0.12), 0.34, Vector3.BACK)
	return s

static func stall(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_bunting(s, Vector3(-1.55, 2.42, 1.02), Vector3(1.55, 2.42, 1.02), 8, 0.28)
	_bunting(s, Vector3(1.55, 2.42, -1.02), Vector3(-1.55, 2.42, -1.02), 8, 0.28)
	s.of("enamel")                                           # a jar with brushes and pencils on the counter
	s.pipe(Vector3(-1.02, 1.04, -0.42), Vector3(-1.02, 1.32, -0.42), 0.12, 0.13, 8, BLUE)
	for i in 4:
		var a := i * 1.7
		_pencil(s, Vector3(-1.02 + cos(a) * 0.12, 1.78 + 0.05 * i, -0.42 + sin(a) * 0.12), Vector3(-1.02 + cos(a) * 0.03, 1.08, -0.42 + sin(a) * 0.03), 0.028, [YELLOW, RED, GREEN, BLUE][i], false)
	return s

# ---- what is held: all of it from the desk ---------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := Shapes.new()
	_pencil(s, Vector3(0, -0.125, 0.49), Vector3(0, 0.094, -0.60), 0.024)            # a long pencil, and across its point a ruler with seven short ones in it
	s.of("wood")
	s.block(Vector3(0, 0.098, -0.655), Vector3(0.62, 0.016, 0.075), BARE.lightened(0.1), 0.004)
	s.of("enamel")
	for i in 13:
		s.box(Vector3(-0.288 + 0.048 * i, 0.107, -0.635 if i % 2 else -0.642), Vector3(0.004, 0.002, 0.030 if i % 2 else 0.045), LEAD)
	for i in 7:
		var x := -0.27 + i * 0.09
		_pencil(s, Vector3(x, 0.135, -0.665), Vector3(x, -0.085, -0.745), 0.015, [RED, YELLOW, BLUE, GREEN][i % 4], false)
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := Shapes.new()
	s.of("metal")                                            # a bottle of ink that lies on its side, and a sheet rolled to a horn in its neck
	s.block(Vector3(0, 0.02, 0.17), Vector3(0.24, 0.23, 0.26), Color(0.62, 0.72, 0.80, 0.15), 0.05)
	s.block(Vector3(0, -0.02, 0.17), Vector3(0.215, 0.13, 0.235), Color(0.30, 0.42, 0.72, 0.45), 0.04)
	s.of("enamel")
	s.block(Vector3(0, 0.03, 0.17), Vector3(0.245, 0.10, 0.18), PAPER, 0.012)        # its label
	s.box(Vector3(0, 0.03, 0.26), Vector3(0.14, 0.012, 0.004), LEAD)
	s.box(Vector3(0.124, 0.03, 0.17), Vector3(0.004, 0.012, 0.11), LEAD)
	s.bar(Vector3(0, 0.02, 0.04), Vector3(0, 0.02, -0.04), 0.075, 0.060, 8, Color(0.62, 0.72, 0.80, 0.15))
	s.of("metal")
	s.bar(Vector3(0, 0.02, -0.03), Vector3(0, 0.02, -0.07), 0.068, 0.068, 8, TIN)
	s.of("cloth")
	s.pipe(Vector3(0, 0.024, -0.05), Vector3(0, 0.03, -0.655), 0.050, 0.210, 12, PAPER)
	s.pipe(Vector3(0, 0.03, -0.654), Vector3(0, 0.024, -0.06), 0.204, 0.044, 12, PAPER.darkened(0.16), true)
	s.quad(Vector3(0.050, 0.024, -0.05), Vector3(0.215, 0.03, -0.655), Vector3(0.190, 0.11, -0.655), Vector3(0.044, 0.050, -0.05), PAPER.darkened(0.08), Vector3(1, 0.4, 0).normalized())      # where the sheet ends
	for k in 3:                                              # and something was written on it
		s.quad(Vector3(-0.04 - 0.045 * k, 0.078 + 0.038 * k, -0.20 - 0.14 * k), Vector3(0.04 + 0.045 * k, 0.078 + 0.038 * k, -0.20 - 0.14 * k), Vector3(0.04 + 0.045 * k, 0.081 + 0.038 * k, -0.215 - 0.14 * k), Vector3(-0.04 - 0.045 * k, 0.081 + 0.038 * k, -0.215 - 0.14 * k), INK, Vector3.UP)
	s.of("rubber")
	s.block(Vector3(0, 0.165, 0.17), Vector3(0.05, 0.05, 0.16), PINK, 0.015)
	s.block(Vector3(0, -0.14, 0.10), Vector3(0.055, 0.16, 0.075), PINK, 0.018)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := Shapes.new()
	s.of("enamel")                                           # a fountain pen: a blue barrel, a ring of gold, a nib; and a paper bag of popcorn taped onto it
	s.bar(Vector3(0, 0.02, 0.26), Vector3(0, 0.02, 0.22), 0.040, 0.052, 10, INK)
	s.bar(Vector3(0, 0.02, 0.22), Vector3(0, 0.03, -0.14), 0.052, 0.050, 10, INK)
	s.of("metal")
	s.bar(Vector3(0, 0.03, -0.14), Vector3(0, 0.03, -0.17), 0.054, 0.054, 10, YELLOW)
	s.bar(Vector3(0, 0.03, -0.17), Vector3(0, 0.03, -0.38), 0.048, 0.036, 10, INK.lightened(0.12))
	s.quad(Vector3(-0.040, 0.034, -0.38), Vector3(0.040, 0.034, -0.38), Vector3(0.012, 0.030, -0.54), Vector3(-0.012, 0.030, -0.54), YELLOW, Vector3.UP)      # the nib
	s.quad(Vector3(-0.040, 0.032, -0.38), Vector3(0.040, 0.032, -0.38), Vector3(0.012, 0.028, -0.54), Vector3(-0.012, 0.028, -0.54), YELLOW.darkened(0.2), Vector3.DOWN)
	s.box(Vector3(0, 0.0345, -0.47), Vector3(0.003, 0.001, 0.12), LEAD)
	s.block(Vector3(0.0, 0.075, 0.10), Vector3(0.012, 0.012, 0.22), YELLOW, 0.004)      # its clip
	s.of("rubber")
	s.block(Vector3(0, -0.12, 0.13), Vector3(0.055, 0.19, 0.078), PINK, 0.02, Basis(Vector3.RIGHT, 0.25))
	s.of("metal")
	s.bar(Vector3(0, -0.035, 0.03), Vector3(0, -0.10, 0.045), 0.010, 0.009, 5, TIN)
	s.of("cloth")                                            # the bag
	s.pipe(Vector3(0, 0.070, 0.03), Vector3(0, 0.225, 0.03), 0.036, 0.108, 8, PAPER)
	s.pipe(Vector3(0, 0.225, 0.03), Vector3(0, 0.090, 0.03), 0.100, 0.030, 8, PAPER.darkened(0.12), true)
	for k in 4:
		var a := TAU * k / 4.0
		s.quad(Vector3(cos(a) * 0.050, 0.10, 0.03 + sin(a) * 0.050), Vector3(cos(a + 0.5) * 0.050, 0.10, 0.03 + sin(a + 0.5) * 0.050), Vector3(cos(a + 0.5) * 0.111, 0.222, 0.03 + sin(a + 0.5) * 0.111), Vector3(cos(a) * 0.111, 0.222, 0.03 + sin(a) * 0.111), RED, Vector3(cos(a + 0.25), 0.4, sin(a + 0.25)).normalized())
	s.of("plain")
	for i in 7:
		var a := i * TAU / 7.0
		Farm.popcorn(s, Vector3(cos(a) * 0.060, 0.226, 0.03 + sin(a) * 0.060), 0.046, 2)
	Farm.popcorn(s, Vector3(0, 0.255, 0.03), 0.060, 3)
	s.of("cloth")                                            # a string on its right, to the end that burns (fuse.gd)
	var was := Vector3(0.050, 0.020, 0.120)
	for i in 7:
		var p := Vector3(0.050, 0.020, 0.120).bezier_interpolate(Vector3(0.140, 0.018, 0.125), Vector3(0.172, 0.030, 0.118), Fuse.END, (i + 1) / 7.0)
		s.pipe(was, p, 0.008, 0.008, 5, PAPER.darkened(0.25))
		was = p
	return s

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := Shapes.new()
	s.of("cloth")                                            # a sheet rolled to a tube and held by two rubber bands; a drawing of the farm is on it
	s.pipe(Vector3(0, 0.08, 0.47), Vector3(0, 0.08, -0.40), 0.116, 0.116, 14, PAPER)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.47), 0.108, 0.108, 14, PAPER.darkened(0.2), true)
	s.bar(Vector3(0, 0.08, 0.462), Vector3(0, 0.08, 0.47), 0.112, 0.112, 14, PAPER.darkened(0.14))      # (closed behind: one does not look into the dark of it)
	s.pipe(Vector3(0, 0.08, -0.4001), Vector3(0, 0.08, -0.40), 0.108, 0.116, 14, PAPER.darkened(0.1))
	s.quad(Vector3(0.116, 0.08, 0.47), Vector3(0.116, 0.08, -0.40), Vector3(0.108, 0.14, -0.40), Vector3(0.108, 0.14, 0.47), PAPER.darkened(0.1), Vector3(1, 0.3, 0).normalized())
	s.of("rubber")
	for z: float in [0.34, -0.26]:
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.03), 0.120, 0.120, 14, RED if z > 0.0 else BLUE)
	s.of("enamel")
	for k in 5:                                              # the drawing: a hill, and corn on it
		var z := 0.18 - 0.07 * k
		s.quad(Vector3(-0.02, 0.1975, z), Vector3(0.02, 0.1975, z), Vector3(0.02, 0.1975, z - 0.012), Vector3(-0.02, 0.1975, z - 0.012), GREEN if k % 2 else CORN, Vector3.UP)
	_pencil(s, Vector3(0, -0.02, 0.30), Vector3(0, -0.26, 0.20), 0.030, YELLOW, false)      # two pencils to hold it by
	_pencil(s, Vector3(0, -0.02, -0.10), Vector3(0, -0.20, -0.14), 0.028, GREEN, false)
	s.of("metal")
	s.block(Vector3(0, 0.215, -0.16), Vector3(0.012, 0.05, 0.08), TIN, 0.004)      # a paper clip to aim over
	s.pipe(Vector3(0, 0.275, -0.14), Vector3(0, 0.275, -0.18), 0.042, 0.042, 8, TIN)
	s.pipe(Vector3(0, 0.275, -0.18), Vector3(0, 0.275, -0.14), 0.036, 0.036, 8, TIN, true)
	s.of("cob")
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 10, 8, CORN)
	s.of("leaf")
	for i in 5:
		var a := TAU * i / 5.0
		s.leaf(Vector3(cos(a) * 0.075, 0.08 + sin(a) * 0.075, -0.36), Vector3(cos(a), sin(a), -0.9).normalized(), 0.13, 0.05, 0.0, 0.0, 2, GREEN.darkened(0.2), GREEN.lightened(0.1))
	return s

# ---- who works ---------------------------------------------------------------------------------------------------------------

## The usual one, with a key in its back as a toy has, and a rubber for a bumper.
static func robot_hull(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.of("rubber")
	s.block(Vector3(0, 0.215, -0.395), Vector3(0.46, 0.085, 0.06), PINK, 0.02)
	s.of("metal")
	s.bar(Vector3(0, 0.30, 0.36), Vector3(0, 0.30, 0.50), 0.018, 0.018, 6, TIN)
	for side: float in [-1.0, 1.0]:
		s.pipe(Vector3(side * 0.055, 0.30, 0.49), Vector3(side * 0.055, 0.30, 0.51), 0.055, 0.055, 8, TIN)
	return s

static func porter_body(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.of("cloth")                                            # a label on a string, as on a parcel
	for f: float in [-1.0, 1.0]:
		s.quad(Vector3(0.215, 0.44, -0.02 + 0.003 * f), Vector3(0.345, 0.40, -0.02 + 0.003 * f), Vector3(0.325, 0.31, -0.02 + 0.003 * f), Vector3(0.195, 0.35, -0.02 + 0.003 * f), PAPER, Vector3(0, 0, f))
	s.of("enamel")
	s.box(Vector3(0.27, 0.385, -0.024), Vector3(0.07, 0.008, 0.002), LEAD, Basis(Vector3.BACK, -0.3))
	s.box(Vector3(0.262, 0.360, -0.024), Vector3(0.05, 0.008, 0.002), LEAD, Basis(Vector3.BACK, -0.3))
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

## A tree as one draws it first: a stem, and a cloud of scribble on it.
static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.0, int(of[0]) if not of.is_empty() else 0)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.75, int(of[0]) if not of.is_empty() else 0)

static func _tree(big: float, level: int) -> RefCounted:
	var s := Shapes.new()
	s.of("bark")
	var stem := Color(0.52, 0.40, 0.30, 0.95)
	s.pipe(Vector3(0, -0.3, 0), Vector3(0.04, 3.0, 0) * big, 0.30 * big, 0.17 * big, [8, 6, 5][level], stem)      # (in one piece: two left a crack, #292's review)
	var from: int = s.corners()
	s.of("leaves")
	var crown := [[Vector3(0.0, 4.0, 0.0), 1.72, 0], [Vector3(1.42, 3.2, 0.5), 1.02, 1], [Vector3(-1.38, 3.3, -0.55), 1.08, 2], [Vector3(-0.2, 5.4, 0.1), 1.0, 1], [Vector3(0.3, 3.1, -1.32), 0.88, 2]]
	var leaf := [Color(0.42, 0.62, 0.36, 0.95), Color(0.56, 0.72, 0.40, 0.95), Color(0.34, 0.54, 0.38, 0.95)]
	for c: Array in crown if level == 0 else (crown.slice(0, 4) if level == 1 else crown.slice(0, 1)):
		var r: float = float(c[1]) * big * (1.0 if level < 2 else 1.14)
		s.knob(c[0] * big, Vector3(r, r * 0.92, r), [11, 7, 5][level], [7, 5, 4][level], leaf[c[2]], 0.22, int(c[1] * 17), 0.0)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.66 + 0.38 * smoothstep(-0.9, 0.7, out.y)) * (0.88 + 0.14 * smoothstep(2.4, 5.6, p.y / big))))
	return s

## The wheel of the mill is the one every child has folded.
static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := Shapes.new()
	_pinwheel(s, Vector3(0, 0, 0.12), Marks.ARM, Vector3.BACK)
	return s

## The tallest pencil there is, standing on its rubber; the light is where its paint ends.
static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := Shapes.new()
	s.of("rubber")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 1.5, 0), 2.10, 2.10, [12, 8, 6][level], PINK)
	s.of("metal")
	s.bar(Vector3(0, 1.5, 0), Vector3(0, 2.9, 0), 2.18, 2.18, [12, 8, 6][level], TIN)
	if level < 2:
		for y: float in [1.8, 2.25]:
			s.bar(Vector3(0, y, 0), Vector3(0, y + 0.16, 0), 2.24, 2.24, [12, 8][level], TIN.darkened(0.2))
	s.of("enamel")
	s.bar(Vector3(0, 2.9, 0), Vector3(0, 11.15, 0), 2.05, 2.05, 6, YELLOW)
	if level == 0:
		s.box(Vector3(0, 6.6, -1.80), Vector3(0.9, 2.6, 0.02), PAPER, Basis.IDENTITY, 63 - 16)      # the maker's mark
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.95, 0), 1.95, 1.95, 6, Color(1.0, 0.93, 0.70))
	s.of(was)
	s.of("wood")
	s.bar(Vector3(0, 12.95, 0), Vector3(0, 16.2, 0), 2.05, 0.62, 6, BARE)
	s.of("enamel")
	s.bar(Vector3(0, 16.2, 0), Vector3(0, 17.7, 0), 0.62, 0.0, 6, LEAD)
	return s

static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := Shapes.new()
	_pencil(s, Vector3(0, -0.02, 0), Vector3(0, 1.50, 0), 0.075, [YELLOW, RED, BLUE, GREEN][int(long * 7.0) % 4], false)
	s.of("wood")
	for y: float in [0.42, 0.98]:
		s.box(Vector3(long * 0.5, y, 0), Vector3(long, 0.11, 0.035), BARE)
	return s
