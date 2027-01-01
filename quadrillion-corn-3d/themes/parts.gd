extends RefCounted
## What the shapes of the themes are put together from (#291): each theme's own models.gd says what a house or a robot is there, and these are the parts more than
## one of them needs. Everything keeps the measures the rules know (walls, roof, counter, grip), which are written once, here. No model or picture from anywhere.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const Marks := preload("res://src/view/landmarks.gd")
const FRONT := 2.4                         # where the front wall of the house stands in its own numbers (farm.gd, set_back)
const WALL := 3.5                          # metres to the top of its walls

static func some(n: int) -> float:
	return Farm.some(n)

static func dim(c: Color, by: float) -> Color:
	return Color(c.r * by, c.g * by, c.b * by, c.a)

## None quite like the next: `much` of it darker or half as much lighter.
static func aged(c: Color, n: int, much := 0.16) -> Color:
	return Farm._aged(c, n, much)

static func dull(c: Color, alpha: float) -> Color:      # 1 has no shine at all
	return Color(c, alpha)

# ---- what shines by itself ---------------------------------------------------------------------------------------------------

static func tube(s: RefCounted, from: Vector3, to: Vector3, r: float, c: Color, sides := 5) -> void:
	var was: String = s.of("lit")
	s.pipe(from, to, r, r, sides, c)
	s.of(was)

static func pane(s: RefCounted, centre: Vector3, size: Vector3, c: Color, without := 0) -> void:
	var was: String = s.of("lit")
	s.box(centre, size, c, Basis.IDENTITY, without)
	s.of(was)

static func bulb(s: RefCounted, at: Vector3, r: float, c: Color, sides := 7) -> void:
	var was: String = s.of("lit")
	s.lump(at, Vector3(r, r * 1.15, r), sides, 4, c)
	s.of(was)

## A ring of light round `at` that looks along `way`.
static func halo(s: RefCounted, at: Vector3, way: Vector3, r: float, thick: float, c: Color, steps := 20) -> void:
	var x := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized()
	var y := x.cross(way)
	for i in steps:
		tube(s, at + (x * cos(TAU * i / steps) + y * sin(TAU * i / steps)) * r, at + (x * cos(TAU * (i + 1) / steps) + y * sin(TAU * (i + 1) / steps)) * r, thick, c, 4)

## What falls of a lamp on what stands about it: added to colours that are there already, from the corner `from` on. `lamps`: [place, how far it reaches].
static func lamplight(s: RefCounted, from: int, lamps: Array, c: Color, much: float) -> void:
	var lit := (Shapes.looks()["matters"] as Dictionary).keys().find("lit")
	for i in range(from, s.corners()):
		if int(s._which[i].x) == lit:                          # what shines is as bright as it is
			continue
		var p: Vector3 = s._at[i]
		var out: Vector3 = s._normal[i]
		var was: Color = s._colour[i]
		var sum := 0.0
		for l: Array in lamps:
			var to: Vector3 = l[0] - p
			sum += maxf(0.0, 1.0 - to.length() / float(l[1])) ** 2 * (0.45 + 0.55 * maxf(0.0, out.dot(to.normalized())))
		sum = minf(sum * much, 1.6)
		s._colour[i] = Color(minf(1.0, was.r * (1.0 + sum * c.r * 1.6) + sum * c.r * 0.10), minf(1.0, was.g * (1.0 + sum * c.g * 1.6) + sum * c.g * 0.10), minf(1.0, was.b * (1.0 + sum * c.b * 1.6) + sum * c.b * 0.10), was.a)

# ---- what a house is ---------------------------------------------------------------------------------------------------------

## The walls as the rules have them: each.call(from: Vector3 on the floor, along: Vector3, long: float, out: Vector3) once for every one of them; `from` is on
## the middle of its thickness.
static func walls(data: Dictionary, each: Callable) -> void:
	var back := Vector2(0, Farm.set_back(data))
	for w: Dictionary in data["walls"]:
		var a := Vector2(w["x0"], w["z0"]) - back
		var b := Vector2(w["x1"], w["z1"]) - back
		var mid := (a + b) * 0.5
		if b.x - a.x > b.y - a.y:
			each.call(Vector3(a.x, 0, mid.y), Vector3.RIGHT, b.x - a.x, Vector3(0, 0, 1 if mid.y > 6.0 else -1))
		else:
			each.call(Vector3(mid.x, 0, a.y), Vector3.BACK, b.y - a.y, Vector3(signf(mid.x), 0, 0))

## A flat piece of a wall, `d` metres before its middle, from `x0` to `x1` along it and from `y0` to `y1`.
static func sheet(s: RefCounted, from: Vector3, along: Vector3, out: Vector3, x0: float, x1: float, y0: float, y1: float, d: float, c: Color) -> void:
	var o := from + out * d
	s.quad(o + along * x0 + Vector3.UP * y0, o + along * x1 + Vector3.UP * y0, o + along * x1 + Vector3.UP * y1, o + along * x0 + Vector3.UP * y1, c, out)

static func roof(data: Dictionary) -> Dictionary:
	var r: Dictionary = data["house"]["roof"]
	var back := Farm.set_back(data)
	return {"ridge": float(r["ridge_m"]), "eave": float(r["eave_m"]), "half": float(r["half_x"]), "front": float(r["z0"]) - back, "back": float(r["z1"]) - back}

## A place on the roof: on which side, how far up (0 the eaves, 1 the ridge), at which z, and how far over it.
static func on_roof(r: Dictionary, side: float, part: float, z: float, over := 0.07) -> Vector3:
	return Vector3(side * float(r["half"]) * (1.0 - part), lerpf(r["eave"], r["ridge"], part), z) + roof_up(r, side) * over

static func roof_up(r: Dictionary, side: float) -> Vector3:
	return Vector3(side * (float(r["ridge"]) - float(r["eave"])), r["half"], 0.0).normalized()

## What the roof is from below, and the boards at its ends.
static func roof_under(s: RefCounted, r: Dictionary, under: Color, ends: Color, high := 0.24) -> void:
	for side: float in [-1.0, 1.0]:
		s.quad(on_roof(r, side, 0.0, r["front"], -0.02), on_roof(r, side, 1.0, r["front"], -0.02), on_roof(r, side, 1.0, r["back"], -0.02), on_roof(r, side, 0.0, r["back"], -0.02), under, -roof_up(r, side))
		for z: float in [float(r["front"]) + 0.01, float(r["back"]) - 0.01]:
			s.box(Vector3(side * float(r["half"]) * 0.5, (float(r["ridge"]) + float(r["eave"])) * 0.5 - 0.05, z), Vector3(Vector2(r["half"], float(r["ridge"]) - float(r["eave"])).length() + 0.02, high, 0.10), ends, Basis(Vector3.BACK, -side * atan2(float(r["ridge"]) - float(r["eave"]), r["half"])))

## The two triangles over the front and the back wall, as they are seen from without and from within.
static func gables(s: RefCounted, c: Color, within: Color) -> void:
	for z: float in [2.30, 10.90]:
		var out := Vector3(0, 0, -1 if z < 5.0 else 1)
		s.tri(Vector3(-6.2, 3.4, z), Vector3(6.2, 3.4, z), Vector3(0, Farm.under(0.0), z), c, out)
		s.tri(Vector3(-6.2, 3.4, z - out.z * 0.12), Vector3(6.2, 3.4, z - out.z * 0.12), Vector3(0, Farm.under(0.0), z - out.z * 0.12), within, -out)

## The room: a floor in `rows` pieces, and as dark as it is in there (farm.gd, _inside).
static func room(s: RefCounted, floor_c: Color, rows := 12, joint := 0.02, much := 0.14) -> void:
	s.box(Vector3(0, 0.008, 6.7), Vector3(11.4, 0.016, 8.4), dim(floor_c, 0.4), Basis.IDENTITY, 63 - 8)
	for i in rows:
		var wide := 11.4 / rows
		s.box(Vector3(-5.7 + (i + 0.5) * wide, 0.03, 6.7), Vector3(wide - joint, 0.06, 8.4), dim(aged(floor_c, 400 + i, much), 0.72), Basis.IDENTITY, 63 - 8)

# ---- things ------------------------------------------------------------------------------------------------------------------

## Something flat and round: a rim, a face, and what is on it as lines. `at` is its middle, it looks along `way`.
static func disc(s: RefCounted, at: Vector3, way: Vector3, r: float, deep: float, rim: Color, face: Color, sides := 20, lit := false) -> void:
	s.bar(at, at + way * deep, r, r, sides, rim)
	var was: String = s.of("lit") if lit else ""
	s.bar(at + way * deep, at + way * (deep + 0.004 + r * 0.02), r * 0.86, r * 0.86, sides, face)
	if lit:
		s.of(was)

## A gauge: a round face with marks and a hand that points at `to` (0 to 1).
static func gauge(s: RefCounted, at: Vector3, way: Vector3, r: float, rim: Color, face: Color, ink: Color, to: float, sides := 16) -> void:
	disc(s, at, way, r, r * 0.22, rim, face, sides, true)
	var x := Vector3.UP.cross(way).normalized() if absf(way.y) < 0.9 else Vector3.RIGHT
	var y := way.cross(x)
	var on := at + way * (r * 0.22 + 0.008 + r * 0.03)
	for i in 7:
		var a := lerpf(-0.75, 0.75, i / 6.0) * PI
		var out := x * sin(a) + y * cos(a)
		_stroke(s, on + out * r * 0.62, on + out * r * 0.78, way, r * 0.045, ink)
	var h := lerpf(-0.75, 0.75, to) * PI
	_stroke(s, on - (x * sin(h) + y * cos(h)) * r * 0.16, on + (x * sin(h) + y * cos(h)) * r * 0.66, way, r * 0.055, ink)

static func _stroke(s: RefCounted, from: Vector3, to: Vector3, way: Vector3, half: float, c: Color) -> void:
	var side := (to - from).normalized().cross(way) * half
	s.quad(from - side, from + side, to + side, to - side, c, way)

## A line that lies on a side which looks along `way`.
static func stroke(s: RefCounted, from: Vector3, to: Vector3, way: Vector3, half: float, c: Color, lit := false) -> void:
	var was: String = s.of("lit") if lit else ""
	_stroke(s, from, to, way, half, c)
	if lit:
		s.of(was)

static func gear(s: RefCounted, at: Vector3, way: Vector3, r: float, deep: float, teeth: int, c: Color, hub: Color) -> void:
	s.bar(at, at + way * deep, r * 0.86, r * 0.86, teeth * 2, c)
	var x := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized()
	for i in teeth:
		var turn := Basis(way.normalized(), TAU * i / teeth)
		var out := turn * x
		s.box(at + way * deep * 0.5 + out * r * 0.92, Vector3(r * 0.30, r * 0.22, deep), c, Basis(out, way.cross(out), way.normalized()))
	s.bar(at + way * deep, at + way * (deep + r * 0.12), r * 0.30, r * 0.24, 10, hub)

## Slots one over the other, on a side that looks along `way`.
static func vent(s: RefCounted, at: Vector3, way: Vector3, wide: float, high: float, rows: int, c: Color) -> void:
	var x := Vector3.UP.cross(way).normalized()
	for i in rows:
		_stroke(s, at + Vector3.UP * high * ((i + 0.5) / rows - 0.5) - x * wide * 0.5, at + Vector3.UP * high * ((i + 0.5) / rows - 0.5) + x * wide * 0.5, way, high / rows * 0.28, c)

static func rivets(s: RefCounted, from: Vector3, to: Vector3, count: int, r: float, c: Color) -> void:
	for i in count:
		s.lump(from.lerp(to, (i + 0.5) / count), Vector3(r, r, r), 5, 3, c)

## A corncob drawn with tubes of light on a side that looks to -z: its outline, three rows and three seams of kernels, and two leaves. `r`: how thick a tube is.
static func cob_of_light(s: RefCounted, at: Vector3, high: float, r: float, c: Color, leaf: Color, lean := -0.22, fine := true) -> void:
	var turn := Basis(Vector3.BACK, lean)
	var wide := high * 0.42
	var on := func(x: float, y: float) -> Vector3: return at + turn * Vector3(x, y, 0)
	var steps := 14 if fine else 8
	for i in steps:
		var a := TAU * i / steps
		var b := TAU * (i + 1) / steps
		tube(s, on.call(cos(a) * wide * (1.0 - 0.18 * sin(a)), sin(a) * high), on.call(cos(b) * wide * (1.0 - 0.18 * sin(b)), sin(b) * high), r, c, 5 if fine else 3)
	if fine:
		for k in range(-1, 2):
			var y := k * high * 0.42 + high * 0.08
			var x := wide * sqrt(1.0 - (y / high) ** 2) * (1.0 - 0.18 * y / high) * 0.92
			tube(s, on.call(-x, y - high * 0.05), on.call(0, y + high * 0.03), r * 0.6, c, 4)
			tube(s, on.call(0, y + high * 0.03), on.call(x, y - high * 0.05), r * 0.6, c, 4)
		for x: float in [-0.36, 0.36]:
			tube(s, on.call(x * wide, -high * 0.80), on.call(x * wide * 0.86, high * 0.78), r * 0.6, c, 4)
	for side: float in [-1.0, 1.0]:
		var was: Vector3 = on.call(side * wide * 0.15, -high * 1.02)
		var points := [Vector2(1.30, -0.62), Vector2(1.72, 0.02), Vector2(1.62, 0.52), Vector2(1.18, 0.02), Vector2(0.80, -0.56)] if fine else [Vector2(1.60, -0.10), Vector2(1.62, 0.52), Vector2(0.80, -0.56)]
		for p: Vector2 in points:
			var next: Vector3 = on.call(side * wide * p.x, high * p.y)
			tube(s, was, next, r, leaf, 5 if fine else 3)
			was = next

## The outline of a rectangle with round corners, once round: [[place, outward], …]. (`round` as large as the smaller half makes a pill or a circle.)
static func plan(half: Vector2, round: float, steps := 4) -> Array:
	var out := []
	var r := minf(round, minf(half.x, half.y))
	for corner in 4:
		var centre := Vector2([1.0, -1.0, -1.0, 1.0][corner] * (half.x - r), [1.0, 1.0, -1.0, -1.0][corner] * (half.y - r))
		for k in steps + 1:
			var a := PI * 0.5 * (corner + k / float(steps))
			var p := centre + Vector2(cos(a), sin(a)) * r
			if out.is_empty() or (p.distance_to(out[-1][0]) > 0.0005 and p.distance_to(out[0][0]) > 0.0005):
				out.append([p, Vector2(cos(a), sin(a))])
	return out

## A case with round corners that stands on the ground plan `half` (x and z) from `low` to `high`; `top` makes it narrower or wider above, `lid` closes it.
static func pod(s: RefCounted, half: Vector2, low: float, high: float, round: float, c: Color, top := 1.0, steps := 4, lid := true) -> void:
	var under := plan(half, round, steps)
	var over := plan(half * top, round * top, steps)
	var pale := c.lightened(0.10)
	pale.a = c.a
	for i in under.size():
		var j := (i + 1) % under.size()
		var a: Vector2 = under[i][0]
		var b: Vector2 = under[j][0]
		var a1: Vector2 = over[i][0]
		var b1: Vector2 = over[j][0]
		var n: Vector2 = (under[i][1] + under[j][1]).normalized()
		s.quad(Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b1.x, high, b1.y), Vector3(a1.x, high, a1.y), c, Vector3(n.x, 0, n.y))
		if lid:
			s.tri(Vector3(a1.x, high, a1.y), Vector3(b1.x, high, b1.y), Vector3(0, high, 0), pale, Vector3.UP)

## A rail that goes once round the same plan, at one height.
static func hoop(s: RefCounted, half: Vector2, at: float, round: float, thick: float, c: Color, steps := 4, lit := false) -> void:
	var on := plan(half, round, steps)
	var was: String = s.of("lit") if lit else ""
	for i in on.size():
		var a: Vector2 = on[i][0]
		var b: Vector2 = on[(i + 1) % on.size()][0]
		s.pipe(Vector3(a.x, at, a.y), Vector3(b.x, at, b.y), thick, thick, 4, c)
	if lit:
		s.of(was)
