extends RefCounted
## Monochrome (#293): the farm as a print in black and white. The shapes are the usual ones; what colour told is told by how light a thing is and by a
## pattern on it: what sells has stripes, what is the farm's own has squares, and each thing to hold has its number of white rings. Nothing stands elsewhere.

const Shapes := preload("res://src/view/shapes.gd")
const P := preload("res://themes/parts.gd")
const Marks := preload("res://src/view/landmarks.gd")

const WHITE := Color(0.96, 0.96, 0.96, 0.9)
const BLACK := Color(0.10, 0.10, 0.10, 0.9)

## Squares of black and white in a row from `a` to `b`, `high` tall, that look to `out`.
static func _squares(s: RefCounted, a: Vector3, b: Vector3, high: float, out: Vector3, count: int, rows := 2) -> void:
	s.of("painted")
	for row in rows:
		for i in count:
			var p := a.lerp(b, i / float(count)) + Vector3(0, high * row / rows, 0)
			var q := a.lerp(b, (i + 1) / float(count)) + Vector3(0, high * row / rows, 0)
			s.quad(p, q, q + Vector3(0, high / rows, 0), p + Vector3(0, high / rows, 0), WHITE if (i + row) % 2 == 0 else BLACK, out)

## Stripes that stand, the same way.
static func _stripes(s: RefCounted, a: Vector3, b: Vector3, high: float, out: Vector3, count: int) -> void:
	_squares(s, a, b, high, out, count, 1)

## White rings round a rod from `from` towards `to`: how many says which thing this is.
static func _rings(s: RefCounted, from: Vector3, to: Vector3, r: float, count: int) -> void:
	s.of("enamel")
	var along := (to - from).normalized()
	for i in count:
		var at := from + along * (i * maxf(r * 2.6, 0.11 if r > 0.1 else 0.0))
		s.bar(at, at + along * r * 1.1, r, r, 14, WHITE)

static func house(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_squares(s, Vector3(-6.1, 3.16, 2.17), Vector3(6.1, 3.16, 2.17), 0.44, Vector3.FORWARD, 14, 1)
	return s

static func house_far(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_squares(s, Vector3(-6.1, 3.16, 2.17), Vector3(6.1, 3.16, 2.17), 0.44, Vector3.FORWARD, 7, 1)
	return s

static func machine(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		_stripes(s, turn * Vector3(-0.93, 0.16, 0.935), turn * Vector3(0.93, 0.16, 0.935), 0.66, turn * Vector3.BACK, 5)
	return s

static func stall(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	for side: float in [-1.0, 1.0]:
		_stripes(s, Vector3(-1.38, 0.10, side * 0.785), Vector3(1.38, 0.10, side * 0.785), 0.84, Vector3(0, 0, side), 8)
	return s

static func tool_rake(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_rings(s, Vector3(0, -0.12, 0.46).lerp(Vector3(0, 0.09, -0.58), 0.62), Vector3(0, 0.09, -0.58), 0.030, 1)      # (beyond the hand, where it is seen)
	return s

static func tool_vacuum(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_rings(s, Vector3(0, 0.024, -0.20), Vector3(0, 0.024, -0.60), 0.074, 2)
	return s

static func tool_gun(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_rings(s, Vector3(0, 0.03, -0.20), Vector3(0, 0.03, -0.60), 0.040, 3)
	return s

static func tool_rocket(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	_rings(s, Vector3(0, 0.08, 0.16), Vector3(0, 0.08, -0.40), 0.130, 4)
	return s

static func robot_hull(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	for side: float in [-1.0, 1.0]:
		_squares(s, Vector3(side * 0.262, 0.185, -0.30), Vector3(side * 0.262, 0.185, 0.30), 0.12, Vector3(side, 0, 0), 4)
	return s

static func porter_body(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.of("enamel")
	for y: float in [0.24, 0.34, 0.44]:                       # three bands, as a barrel that is counted has
		s.bar(Vector3(0, y, 0.02), Vector3(0, y + 0.035, 0.02), 0.215, 0.215, 18, WHITE if y != 0.34 else BLACK)
	return s

## The oak is the usual one; its leaves are light above and dark below, as a woodcut has them.
static func oak(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, 0.78 + 0.40 * smoothstep(-0.4, 0.9, out.y)) if p.y > 2.2 else c)
	return s

static func great_oak(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, 0.78 + 0.40 * smoothstep(-0.4, 0.9, out.y)) if p.y > 3.6 else c)
	return s

## The lighthouse wears the bands lighthouses wear.
static func lighthouse(usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s: RefCounted = usual.call()
	if level < 2:
		s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return (Color(0.12, 0.12, 0.12, c.a) if int(floor((p.y - 0.6) / 2.1)) % 2 == 0 else Color(0.95, 0.95, 0.95, c.a)) if p.y > 0.6 and p.y < 10.9 and Vector2(p.x, p.z).length() > 0.9 else c)
	return s
