extends RefCounted
## Corn Laboratory (#292): the farm as a place where corn is studied. White modules that were carried here and put together, clear glass, grey feet, and one warm
## orange that says where a hand belongs: a grip, a valve, an edge. It is day, and everything can be looked into. Nothing stands elsewhere than it did.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const WHITE := Color(0.90, 0.915, 0.92, 0.42)           # (the last number: 1 has no shine)
const PALE := Color(0.755, 0.79, 0.815, 0.50)
const GREY := Color(0.50, 0.545, 0.585, 0.55)
const DARK := Color(0.205, 0.235, 0.27, 0.50)
const SCREEN := Color(0.085, 0.125, 0.16, 0.12)
const ORANGE := Color(0.95, 0.50, 0.12, 0.42)
const PANE := Color(0.46, 0.66, 0.74, 0.08)             # glass that one does not see through
const GREEN := Color(0.38, 0.66, 0.27, 0.8)
const CORN := Color(0.98, 0.78, 0.22, 0.5)
const LIGHT := Color(0.97, 0.99, 1.0)                   # and these shine
const WARM := Color(1.0, 0.74, 0.30)
const SKY := Color(0.72, 0.89, 0.95)

static func _new() -> RefCounted:
	var s := Shapes.new()
	s.as_is = true
	return s

static func _foot(s: RefCounted, from: int, foot := 1.0) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.80 + 0.20 * smoothstep(0.0, foot, p.y)) * (0.72 if out.y < -0.3 else 1.0)))

## A cob in relief, on a side that looks to -z or to +z.
static func _cob(s: RefCounted, at: Vector3, high: float, to: float, fine := true) -> void:
	s.of("cob")
	s.lump(at, Vector3(high * 0.36, high, 0.07), 12 if fine else 7, 8 if fine else 5, CORN)
	if fine:
		for row in 5:
			for k in range(-1, 2):
				var y := (row - 2.0) * high * 0.32
				var w := high * 0.30 * sqrt(maxf(0.1, 1.0 - (y / high) ** 2))
				s.lump(at + Vector3(k * w * 0.72, y, to * 0.055), Vector3(w * 0.30, high * 0.13, 0.03), 5, 3, CORN.lightened(0.12 + 0.12 * P.some(row * 3 + k)))
	s.of("leaf")
	for side: float in [-1.0, 1.0]:
		var a := at + Vector3(side * high * 0.10, -high * 1.08, to * 0.03)
		var b := at + Vector3(side * high * 0.66, -high * 0.10, to * 0.05)
		s.tri(a, at + Vector3(side * high * 0.30, -high * 0.16, to * 0.09), b, GREEN, Vector3(0, 0, to))
		s.tri(a, at + Vector3(side * high * 0.62, -high * 0.66, to * 0.05), b, GREEN.darkened(0.15), Vector3(0, 0, to))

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
		s.of("metal")
		s.box(mid + Vector3(0, 0.17, 0), flat.call(0.34, 0.40), GREY)
		P.sheet(s, from, along, out, 0.0, long, 0.34, 3.5, 0.13, GREY.darkened(0.30))
		s.of("enamel")
		var n := maxi(1, roundi(long / 2.05))                    # modules, each with its own joint, a band of orange through all of them, and a lid over it
		for k in n:
			var x0 := long * k / n + 0.03
			var x1 := long * (k + 1) / n - 0.03
			P.sheet(s, from, along, out, x0, x1, 0.38, 2.66, 0.165, P.aged(WHITE, 30 + k, 0.03))
			P.sheet(s, from, along, out, x0, x1, 2.78, 3.42, 0.165, P.aged(PALE, 50 + k, 0.05))
			P.sheet(s, from, along, -out, long * k / n, long * (k + 1) / n, 0.06, 3.5, 0.15, P.aged(WHITE.darkened(0.06), 70 + k, 0.04))      # (no gap within: one saw the yard through it, #292's review)
			if near:
				var m := from + along * (x0 + x1) * 0.5 + out * 0.168
				if (k + int(absf(from.x))) % 2 == 0:
					P.vent(s, m + Vector3.UP * 3.10, out, 0.90, 0.36, 5, GREY.darkened(0.15))
				else:
					P.stroke(s, m + Vector3.UP * 3.10 - along * 0.30, m + Vector3.UP * 3.10 + along * 0.30, out, 0.10, ORANGE)
				if absf(out.x) > 0.5:                                  # round windows along its sides, with a light behind them
					s.of("metal")
					P.disc(s, m + Vector3.UP * 1.72 - out * 0.02, out, 0.47, 0.06, GREY, SKY, 12, true)
					s.of("enamel")
		P.sheet(s, from, along, out, 0.0, long, 2.68, 2.76, 0.172, ORANGE)
		s.box(mid + Vector3(0, 3.46, 0), flat.call(0.08, 0.36), GREY))
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._inside(p, out, c))
	s.of("enamel")
	P.room(s, Color(0.80, 0.83, 0.85, 0.5), 7 if near else 1, 0.03, 0.03)
	s.of("metal")
	s.block(Vector3(0, 0.04, 2.16), Vector3(4.4, 0.09, 0.66), GREY, 0.03)
	s.box(Vector3(0, 0.088, 1.90), Vector3(4.2, 0.006, 0.07), ORANGE, Basis.IDENTITY, 63 - 4)
	s.of("enamel")
	for x: float in [-6.0, -2.2, 2.2, 6.0]:                   # round posts, each held by two clamps
		s.bar(Vector3(x, 0.0, 2.46), Vector3(x, 3.6, 2.46), 0.19, 0.19, 9 if near else 6, WHITE)
		if near:
			s.of("metal")
			s.bar(Vector3(x, 0.0, 2.46), Vector3(x, 0.26, 2.46), 0.245, 0.215, 9, DARK)
			for y: float in [1.02, 2.72]:
				s.bar(Vector3(x, y, 2.46), Vector3(x, y + 0.10, 2.46), 0.208, 0.208, 9, ORANGE)
			s.of("enamel")
	s.block(Vector3(0, 3.38, 2.40), Vector3(12.5, 0.42, 0.44), WHITE, 0.07)
	P.pane(s, Vector3(0, 3.155, 2.30), Vector3(4.0, 0.03, 0.16), LIGHT)
	s.of("metal")
	for x: float in [-3.7, 3.7]:
		s.box(Vector3(x, 3.42, 6.7), Vector3(0.16, 0.14, 8.2), GREY)
	for z: float in [4.6, 7.0, 9.4]:                          # within: beams, and flat lamps between them
		s.box(Vector3(0, 3.62, z), Vector3(11.6, 0.14, 0.14), GREY)
		if near:
			for x: float in [-2.6, 2.6]:
				P.pane(s, Vector3(x, 3.52, z - 0.9), Vector3(2.6, 0.04, 0.55), LIGHT)
	_windows(s, near)
	_roof(s, P.roof(data), near)
	_front(s, near)
	return s

## Long round-ended windows, and behind each a shelf of flasks in which something grows.
static func _windows(s: RefCounted, near: bool) -> void:
	for x: float in [-4.1, 4.1]:
		var at := Vector3(x, 1.86, 2.285)
		s.of("metal")
		_slab(s, at + Vector3(0, 0, 0.0), Vector2(1.16, 0.64), 0.64, 0.05, GREY, near)
		var was: String = s.of("lit")
		_slab(s, at + Vector3(0, 0, -0.012), Vector2(1.06, 0.54), 0.54, 0.05, SKY, near)
		s.of(was)
		s.of("metal")
		s.box(at + Vector3(0, -0.28, -0.075), Vector3(1.66, 0.035, 0.05), GREY)
		if not near:
			continue
		for i in 3:
			var p := at + Vector3(-0.40 + i * 0.40, -0.262, -0.075)
			var c: Color = [ORANGE, Color(0.50, 0.78, 0.34), CORN, Color(0.42, 0.72, 0.84)][(i + int(x + 5.0)) % 4]
			s.of("lit")
			var high := 0.20 + 0.06 * (i % 2)
			s.tri(p + Vector3(-0.13, 0, 0), p + Vector3(0.13, 0, 0), p + Vector3(0.0, high * 1.5, 0), LIGHT, Vector3.FORWARD)
			s.quad(p + Vector3(-0.032, high * 0.9, -0.001), p + Vector3(0.032, high * 0.9, -0.001), p + Vector3(0.032, high * 1.75, -0.001), p + Vector3(-0.032, high * 1.75, -0.001), LIGHT, Vector3.FORWARD)
			s.quad(p + Vector3(-0.122, 0.012, -0.002), p + Vector3(0.122, 0.012, -0.002), p + Vector3(0.072, high * 0.66, -0.002), p + Vector3(-0.072, high * 0.66, -0.002), Color(c, 1.0), Vector3.FORWARD)
			s.of("leaf")
			for side: float in [-1.0, 1.0]:                      # a seedling looks out of it
				s.tri(p + Vector3(0, high * 1.6, -0.004), p + Vector3(side * 0.10, high * 2.25, -0.004), p + Vector3(side * 0.03, high * 2.6, -0.004), GREEN if side > 0.0 else GREEN.lightened(0.15), Vector3.FORWARD)

## Something flat with round ends that looks to -z.
static func _slab(s: RefCounted, at: Vector3, half: Vector2, round: float, deep: float, c: Color, near := true) -> void:
	var plan := P.plan(half, round, 3 if near else 2)
	for i in plan.size():
		var a: Vector2 = plan[i][0]
		var b: Vector2 = plan[(i + 1) % plan.size()][0]
		s.tri(at + Vector3(a.x, a.y, -deep), at + Vector3(b.x, b.y, -deep), at + Vector3(0, 0, -deep), c, Vector3.FORWARD)
		s.quad(at + Vector3(a.x, a.y, 0), at + Vector3(b.x, b.y, 0), at + Vector3(b.x, b.y, -deep), at + Vector3(a.x, a.y, -deep), c, Vector3(plan[i][1].x, plan[i][1].y, 0))

## A greenhouse on top: white ribs, panes between them, a duct along the ridge and what breathes for the house.
static func _roof(s: RefCounted, r: Dictionary, near: bool) -> void:
	var front := float(r["front"])
	var back := float(r["back"])
	for side: float in [-1.0, 1.0]:
		var up := P.roof_up(r, side)
		s.of("enamel")
		s.quad(P.on_roof(r, side, 0.0, front, 0.02), P.on_roof(r, side, 0.0, back, 0.02), P.on_roof(r, side, 0.30, back, 0.02), P.on_roof(r, side, 0.30, front, 0.02), WHITE, up)
		s.of("metal")
		for row in 2:
			for k in 3 if near else 1:
				var n := 3.0 if near else 1.0
				var z0 := lerpf(front, back, k / n) + 0.05
				var z1 := lerpf(front, back, (k + 1) / n) - 0.05
				var a := 0.31 + row * 0.33
				s.quad(P.on_roof(r, side, a, z0, 0.04), P.on_roof(r, side, a, z1, 0.04), P.on_roof(r, side, a + 0.32, z1, 0.04), P.on_roof(r, side, a + 0.32, z0, 0.04), P.aged(PANE, row * 5 + k, 0.14), up)
		s.of("enamel")
		for k in 4:                                            # ribs across, two rails along
			var z := lerpf(front + 0.06, back - 0.06, k / 3.0)
			s.quad(P.on_roof(r, side, 0.0, z - 0.06, 0.12), P.on_roof(r, side, 0.0, z + 0.06, 0.12), P.on_roof(r, side, 1.0, z + 0.06, 0.12), P.on_roof(r, side, 1.0, z - 0.06, 0.12), WHITE, up)
			if near:
				for f: float in [-1.0, 1.0]:
					s.quad(P.on_roof(r, side, 0.0, z + 0.06 * f, 0.02), P.on_roof(r, side, 1.0, z + 0.06 * f, 0.02), P.on_roof(r, side, 1.0, z + 0.06 * f, 0.12), P.on_roof(r, side, 0.0, z + 0.06 * f, 0.12), PALE, Vector3(0, 0, f))
		for a: float in [0.30, 0.635]:
			s.quad(P.on_roof(r, side, a - 0.008, front, 0.10), P.on_roof(r, side, a - 0.008, back, 0.10), P.on_roof(r, side, a + 0.008, back, 0.10), P.on_roof(r, side, a + 0.008, front, 0.10), WHITE, up)
		s.of("metal")                                          # its edge
		s.pipe(P.on_roof(r, side, 0.0, front - 0.02, 0.03), P.on_roof(r, side, 0.0, back + 0.02, 0.03), 0.09, 0.09, 5 if near else 4, PALE)
	s.of("enamel")
	P.roof_under(s, r, WHITE.darkened(0.10), WHITE, 0.26)
	var ridge := float(r["ridge"])
	s.bar(Vector3(0, ridge + 0.10, front - 0.10), Vector3(0, ridge + 0.10, back + 0.10), 0.21, 0.21, 8 if near else 6, WHITE)
	s.of("metal")
	for k in 4 if near else 2:
		var z := lerpf(front + 0.3, back - 0.5, k / (3.0 if near else 1.0))
		s.bar(Vector3(0, ridge + 0.10, z), Vector3(0, ridge + 0.10, z + 0.16), 0.235, 0.235, 8 if near else 6, ORANGE)
	for z: float in [4.6, 7.4]:                               # two that breathe
		s.of("enamel")
		s.bar(Vector3(-2.9, 4.7, z), Vector3(-2.9, 5.65, z), 0.46, 0.46, 10 if near else 7, WHITE)
		s.of("metal")
		if near:
			s.bar(Vector3(-2.9, 5.65, z), Vector3(-2.9, 5.78, z), 0.36, 0.36, 12, DARK)
		s.lump(Vector3(-2.9, 5.78, z), Vector3(0.52, 0.26, 0.52), 10 if near else 7, 5 if near else 4, PALE)
	s.of("enamel")                                            # and a tall one, where the chimney was
	s.bar(Vector3(3.3, 4.6, 8.7), Vector3(3.3, 7.1, 8.7), 0.26, 0.26, 14 if near else 6, WHITE)
	s.of("metal")
	s.bar(Vector3(3.3, 6.7, 8.7), Vector3(3.3, 6.9, 8.7), 0.275, 0.275, 14 if near else 6, ORANGE)
	s.pipe(Vector3(3.3, 7.1, 8.7), Vector3(3.3, 7.42, 8.7), 0.30, 0.42, 14 if near else 6, PALE)

## The front over the door: ribs, two round panes, and the sign: a cob on a white plate in an orange ring.
static func _front(s: RefCounted, near: bool) -> void:
	s.of("enamel")
	P.gables(s, PALE, WHITE.darkened(0.08))
	if near:
		for k in range(-7, 8):
			var x := k * 0.72
			s.box(Vector3(x, (3.55 + Farm.under(x)) * 0.5, 2.285), Vector3(0.05, Farm.under(x) - 3.60, 0.03), GREY, Basis.IDENTITY, 63 - 32 - 4 - 8)
	s.of("metal")
	for x: float in [-2.75, 2.75]:
		P.disc(s, Vector3(x, 4.12, 2.28), Vector3.FORWARD, 0.36, 0.07, GREY, SKY, 18 if near else 8, true)
	var at := Vector3(0, 4.66, 2.28)
	s.of("enamel")
	s.bar(at, at + Vector3(0, 0, -0.10), 1.00, 1.00, 20 if near else 12, ORANGE)
	s.bar(at + Vector3(0, 0, -0.10), at + Vector3(0, 0, -0.13), 0.88, 0.88, 20 if near else 12, WHITE)
	_cob(s, at + Vector3(0, 0.02, -0.16), 0.58, -1.0, near)

static func machine(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")                                             # a bench on four feet, and on it a vessel in which corn is heated and watched
	for x: float in [-0.70, 0.70]:
		for z: float in [-0.70, 0.70]:
			s.bar(Vector3(x, 0, z), Vector3(x, 0.03, z), 0.14, 0.14, 12, DARK)
			s.bar(Vector3(x, 0.03, z), Vector3(x, 0.14, z), 0.06, 0.06, 8, GREY)
	s.of("enamel")
	P.pod(s, Vector2(0.92, 0.92), 0.13, 0.84, 0.16, WHITE, 1.0, 4)
	P.pod(s, Vector2(1.03, 1.03), 0.84, 0.98, 0.20, PALE.lightened(0.25), 1.0, 4)
	P.pod(s, Vector2(0.935, 0.935), 0.70, 0.76, 0.17, ORANGE, 1.0, 4, false)
	_foot(s, 0, 0.7)
	for side: float in [-1.0, 1.0]:                           # on two sides what one reads and what one turns
		var out := Vector3(0, 0, side)
		var z := side * 0.93
		s.of("metal")
		s.box(Vector3(0, 0.42, z), Vector3(1.42, 0.44, 0.03), PALE.darkened(0.06), Basis.IDENTITY, 63 - (32 if side > 0.0 else 16))
		for i in 2:
			P.gauge(s, Vector3(-0.52 + 0.30 * i, 0.43, z + side * 0.012), out, 0.125, GREY, LIGHT, DARK, 0.35 + 0.30 * i)
		for i in 3:
			var x := 0.02 + 0.14 * i
			P.stroke(s, Vector3(x, 0.28, z + side * 0.018), Vector3(x, 0.57, z + side * 0.018), out, 0.013, DARK)
			s.block(Vector3(x, 0.33 + 0.17 * P.some(i * 5 + 3), z + side * 0.040), Vector3(0.085, 0.050, 0.05), ORANGE, 0.012)
		for i in 4:
			P.bulb(s, Vector3(0.46 + 0.10 * (i % 2), 0.36 + 0.13 * (i / 2), z + side * 0.012), 0.030, [WARM, LIGHT, Color(0.50, 0.86, 0.52), WARM][i], 8)
	s.of("metal")                                             # a hatch with a wheel on its back
	s.bar(Vector3(-0.92, 0.44, 0), Vector3(-0.975, 0.44, 0), 0.25, 0.25, 22, GREY)
	s.bar(Vector3(-0.975, 0.44, 0), Vector3(-0.99, 0.44, 0), 0.21, 0.21, 22, PALE)
	for i in 3:
		s.box(Vector3(-1.01, 0.44, 0), Vector3(0.022, 0.34, 0.030), ORANGE, Basis(Vector3.RIGHT, PI * i / 3.0))
	for x: float in [-0.90, 0.90]:                            # rods, clamped twice
		for z: float in [-0.90, 0.90]:
			s.bar(Vector3(x, 0.96, z), Vector3(x, 2.52, z), 0.034, 0.034, 10, PALE.lightened(0.2))
			for y: float in [1.03, 2.36]:
				s.block(Vector3(x, y, z), Vector3(0.11, 0.09, 0.11), ORANGE, 0.02)
	s.of("enamel")
	P.pod(s, Vector2(1.12, 1.12), 2.50, 2.62, 0.30, WHITE, 1.0, 5)
	P.pod(s, Vector2(1.13, 1.13), 2.535, 2.575, 0.31, ORANGE, 1.0, 5, false)
	s.quad(Vector3(-1.0, 2.50, -1.0), Vector3(1.0, 2.50, -1.0), Vector3(1.0, 2.50, 1.0), Vector3(-1.0, 2.50, 1.0), PALE, Vector3.DOWN)
	P.pane(s, Vector3(0, 2.49, 0), Vector3(1.3, 0.02, 1.3), LIGHT)
	s.bar(Vector3(0, 2.62, 0), Vector3(0, 2.76, 0), 0.62, 0.50, 20, PALE)
	s.of("metal")                                             # a round flask over it all: what rises is kept, and comes down by two pipes
	s.lump(Vector3(0, 3.08, 0), Vector3(0.36, 0.36, 0.36), 20, 12, WHITE.lightened(0.05))
	s.bar(Vector3(0, 3.045, 0), Vector3(0, 3.115, 0), 0.372, 0.372, 20, ORANGE)
	s.bar(Vector3(0, 3.40, 0), Vector3(0, 3.56, 0), 0.09, 0.09, 10, PALE)
	s.lump(Vector3(0, 3.58, 0), Vector3(0.12, 0.07, 0.12), 10, 6, ORANGE)
	for side: float in [-1.0, 1.0]:
		var was := Vector3(0, 3.50, side * 0.05)
		for p: Vector3 in [Vector3(0, 3.52, side * 0.34), Vector3(0, 3.42, side * 0.52), Vector3(0, 3.2, side * 0.58), Vector3(0, 2.60, side * 0.58)]:
			s.pipe(was, p, 0.045, 0.045, 8, PALE)
			was = p
	# the kettle is a flask that hangs in a claw, and the ring under it is hot
	s.bar(Vector3(0, 2.50, 0), Vector3(0, 2.06, 0), 0.035, 0.035, 8, GREY)
	s.lump(Vector3(0, 1.90, 0), Vector3(0.35, 0.19, 0.35), 20, 10, Color(0.80, 0.84, 0.87, 0.22))
	s.bar(Vector3(0, 2.02, 0), Vector3(0, 2.07, 0), 0.17, 0.15, 14, ORANGE)
	P.halo(s, Vector3(0, 1.76, 0), Vector3.UP, 0.24, 0.018, WARM, 18)
	# the trough: a tray that was pulled out
	s.of("enamel")
	for z: float in [-0.74, 0.74]:
		s.block(Vector3(1.24, 0.82, z), Vector3(0.54, 0.48, 0.07), WHITE, 0.02)
	s.block(Vector3(1.50, 0.82, 0), Vector3(0.07, 0.48, 1.55), WHITE, 0.02)
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.06, 1.44), GREY)
	s.of("metal")
	s.block(Vector3(1.50, 1.065, 0), Vector3(0.085, 0.035, 1.57), ORANGE, 0.01)
	for z: float in [-0.74, 0.74]:
		s.block(Vector3(1.24, 1.065, z), Vector3(0.54, 0.035, 0.085), ORANGE, 0.01)
	s.block(Vector3(1.555, 0.84, 0), Vector3(0.05, 0.05, 0.50), GREY, 0.015)
	return s

static func machine_glass(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		s.quad(turn * Vector3(-0.86, 1.00, 0.895), turn * Vector3(0.86, 1.00, 0.895), turn * Vector3(0.86, 2.49, 0.895), turn * Vector3(-0.86, 2.49, 0.895), Color(0.78, 0.92, 0.97, 0.12), turn * Vector3.BACK)
		for k in 8:                                            # and how full it is, in lines
			var y := 1.12 + k * 0.17
			s.quad(turn * Vector3(0.62 if k % 2 == 0 else 0.72, y, 0.899), turn * Vector3(0.80, y, 0.899), turn * Vector3(0.80, y + 0.016, 0.899), turn * Vector3(0.62 if k % 2 == 0 else 0.72, y + 0.016, 0.899), Color(0.10, 0.20, 0.26, 0.55), turn * Vector3.BACK)
		s.quad(turn * Vector3(-0.70, 1.05, 0.898), turn * Vector3(-0.56, 1.05, 0.898), turn * Vector3(-0.20, 2.44, 0.898), turn * Vector3(-0.34, 2.44, 0.898), Color(1, 1, 1, 0.20), turn * Vector3.BACK)
	return s

static func stall(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	P.pod(s, Vector2(1.22, 0.62), 0.0, 0.10, 0.16, DARK, 1.0, 3, false)
	s.of("enamel")
	P.pod(s, Vector2(1.36, 0.76), 0.09, 0.96, 0.34, WHITE, 1.0, 3)
	P.pod(s, Vector2(1.48, 0.92), 0.97, 1.08, 0.40, PALE.lightened(0.28), 1.0, 3)
	P.pod(s, Vector2(1.375, 0.775), 0.82, 0.89, 0.35, ORANGE, 1.0, 3, false)
	_foot(s, 0, 0.7)
	for side: float in [-1.0, 1.0]:                           # popcorn in, a coin out: two plates, and an arrow between them
		var out := Vector3(0, 0, side)
		var z := side * 0.76
		for x: float in [-0.56, 0.56]:
			s.of("enamel")
			s.bar(Vector3(x, 0.48, z), Vector3(x, 0.48, z + side * 0.035), 0.25, 0.25, 14, ORANGE if x < 0.0 else GREY)
			s.bar(Vector3(x, 0.48, z + side * 0.035), Vector3(x, 0.48, z + side * 0.045), 0.215, 0.215, 14, WHITE.lightened(0.05))
		s.of("plain")
		for i in 6:
			var a := i * TAU / 5.0 + 0.3
			var r := 0.075 if i < 5 else 0.0
			s.lump(Vector3(-0.56 + cos(a) * r, 0.48 + sin(a) * r, z + side * 0.055), Vector3(0.062, 0.062, 0.030), 9, 5, Color(1.0, 0.93, 0.74).darkened(0.05 * (i % 2)))
		s.of("metal")
		s.bar(Vector3(0.56, 0.48, z + side * 0.045), Vector3(0.56, 0.48, z + side * 0.07), 0.145, 0.145, 20, CORN)
		s.box(Vector3(0.56, 0.48, z + side * 0.075), Vector3(0.035, 0.15, 0.012), ORANGE.darkened(0.15))
		P.stroke(s, Vector3(-0.15, 0.48, z + side * 0.006), Vector3(0.10, 0.48, z + side * 0.006), out, 0.022, GREY)
		s.tri(Vector3(0.08, 0.405, z + side * 0.006), Vector3(0.08, 0.555, z + side * 0.006), Vector3(0.19, 0.48, z + side * 0.006), GREY, out)
	s.of("enamel")                                            # two hoops carry a flat roof that is one lamp from below
	for z: float in [-0.42, 0.42]:
		var was := Vector3(-1.28, 1.05, z)
		for p: Vector2 in [Vector2(-1.28, 2.18), Vector2(-1.18, 2.42), Vector2(-0.96, 2.54), Vector2(0.96, 2.54), Vector2(1.18, 2.42), Vector2(1.28, 2.18), Vector2(1.28, 1.05)]:
			s.pipe(was, Vector3(p.x, p.y, z), 0.055, 0.055, 10, WHITE)
			was = Vector3(p.x, p.y, z)
		s.of("metal")
		for x: float in [-1.28, 1.28]:
			s.bar(Vector3(x, 1.07, z), Vector3(x, 1.15, z), 0.085, 0.075, 12, ORANGE)
		s.of("enamel")
	P.pod(s, Vector2(1.74, 1.32), 2.60, 2.74, 0.52, WHITE, 1.0, 4)
	P.pod(s, Vector2(1.755, 1.335), 2.64, 2.69, 0.53, ORANGE, 1.0, 4, false)
	s.quad(Vector3(-1.6, 2.60, -1.05), Vector3(1.6, 2.60, -1.05), Vector3(1.6, 2.60, 1.05), Vector3(-1.6, 2.60, 1.05), PALE, Vector3.DOWN)
	P.pane(s, Vector3(0, 2.585, 0), Vector3(2.5, 0.02, 1.5), LIGHT)
	s.of("metal")                                             # the coin on its rod
	s.bar(Vector3(0, 2.74, 0), Vector3(0, 3.24, 0), 0.035, 0.035, 8, GREY)
	s.bar(Vector3(0, 3.62, -0.05), Vector3(0, 3.62, 0.05), 0.42, 0.42, 20, ORANGE)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(0, 3.62, side * 0.05), Vector3(0, 3.62, side * 0.065), 0.35, 0.35, 20, CORN)
		s.block(Vector3(0, 3.62, side * 0.07), Vector3(0.08, 0.36, 0.02), ORANGE, 0.008)
	# on the counter: what it says, and cups in a stand
	s.of("enamel")
	s.block(Vector3(-0.82, 1.22, 0.06), Vector3(0.56, 0.28, 0.16), WHITE, 0.04)
	for side: float in [-1.0, 1.0]:
		s.of("metal")
		s.box(Vector3(-0.82, 1.23, 0.06 + side * 0.082), Vector3(0.46, 0.18, 0.006), SCREEN, Basis.IDENTITY, 63 - (32 if side > 0.0 else 16))
		for k in 5:
			P.stroke(s, Vector3(-1.0 + 0.09 * k, 1.16, 0.06 + side * 0.088), Vector3(-1.0 + 0.09 * k, 1.19 + 0.10 * P.some(k * 3 + 4), 0.06 + side * 0.088), Vector3(0, 0, side), 0.026, WARM if k < 4 else LIGHT, true)
	for i in 3:
		_cup(s, Vector3(0.34 + i * 0.36, 1.08, 0.10 * (i % 2) - 0.08), 0.145, 0.34)
	return s

## Popcorn in a cup with a band round it.
static func _cup(s: RefCounted, at: Vector3, wide: float, high: float) -> void:
	s.of("enamel")
	s.pipe(at, at + Vector3(0, high, 0), wide * 0.72, wide, 14, WHITE.lightened(0.04))
	s.pipe(at + Vector3(0, high * 0.42, 0), at + Vector3(0, high * 0.66, 0), wide * 0.845, wide * 0.915, 14, ORANGE)
	s.of("plain")
	for i in 7:
		var a := i * 2.4
		var r := wide * 0.72 * sqrt(i / 7.0)
		Farm.popcorn(s, at + Vector3(cos(a) * r, high + wide * (0.36 * (1.0 - r / wide) - 0.04), sin(a) * r), wide * 0.48, 2)

# ---- what is held ------------------------------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")                                             # a rod of light metal, a grip where the hand is, and a comb as it was made for counting plants
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.58), 0.019, 0.019, 14, PALE.lightened(0.20))
	s.lump(Vector3(0, -0.12, 0.465), Vector3(0.025, 0.025, 0.022), 12, 7, ORANGE)
	for k in 5:                                               # marks along it
		var t := 0.44 + 0.10 * k
		s.bar(Vector3(0, -0.12, 0.46).lerp(Vector3(0, 0.09, -0.58), t), Vector3(0, -0.12, 0.46).lerp(Vector3(0, 0.09, -0.58), t + 0.008), 0.0196, 0.0196, 14, DARK)
	s.of("rubber")
	s.bar(Vector3(0, -0.075, 0.245), Vector3(0, -0.034, 0.045), 0.0265, 0.0265, 16, ORANGE)
	for k in 5:
		var t := 0.12 + 0.19 * k
		s.bar(Vector3(0, -0.075, 0.245).lerp(Vector3(0, -0.034, 0.045), t), Vector3(0, -0.075, 0.245).lerp(Vector3(0, -0.034, 0.045), t + 0.05), 0.0282, 0.0282, 16, ORANGE.darkened(0.12))
	s.of("metal")
	s.block(Vector3(0, 0.094, -0.605), Vector3(0.075, 0.058, 0.11), DARK, 0.014)
	s.bar(Vector3(-0.045, 0.094, -0.60), Vector3(0.045, 0.094, -0.60), 0.014, 0.014, 8, GREY)
	s.of("enamel")
	s.block(Vector3(0, 0.098, -0.680), Vector3(0.60, 0.048, 0.050), WHITE, 0.012)
	for side: float in [-1.0, 1.0]:
		s.block(Vector3(side * 0.298, 0.098, -0.680), Vector3(0.030, 0.056, 0.058), ORANGE, 0.010)
	s.of("metal")                                             # a level, with its bubble
	s.block(Vector3(0, 0.126, -0.680), Vector3(0.105, 0.018, 0.034), GREY, 0.006)
	P.pane(s, Vector3(0, 0.137, -0.680), Vector3(0.080, 0.006, 0.020), Color(0.78, 0.92, 0.36))
	P.pane(s, Vector3(0.008, 0.141, -0.680), Vector3(0.018, 0.003, 0.014), LIGHT)
	for i in 9:
		var x := -0.264 + i * 0.066
		s.pipe(Vector3(x, 0.085, -0.690), Vector3(x, 0.030, -0.765), 0.0085, 0.0085, 8, PALE.lightened(0.25))
		s.pipe(Vector3(x, 0.030, -0.765), Vector3(x, -0.072, -0.755), 0.0085, 0.0070, 8, PALE.lightened(0.25))
		s.lump(Vector3(x, -0.074, -0.755), Vector3(0.0105, 0.014, 0.0105), 7, 5, ORANGE)
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a clear drum between two lids: one sees what it took
	s.bar(Vector3(0, 0.02, 0.315), Vector3(0, 0.02, 0.245), 0.118, 0.128, 26, WHITE)
	s.bar(Vector3(0, 0.02, 0.060), Vector3(0, 0.02, -0.010), 0.128, 0.090, 26, WHITE)
	s.of("metal")
	s.bar(Vector3(0, 0.02, 0.246), Vector3(0, 0.02, 0.058), 0.119, 0.119, 26, Color(0.72, 0.85, 0.89, 0.08))
	for z: float in [0.246, 0.072]:
		s.bar(Vector3(0, 0.02, z), Vector3(0, 0.02, z - 0.014), 0.130, 0.130, 26, ORANGE)
	for i in 4:                                               # rods that hold the lids together
		var a := TAU * (i + 0.5) / 4.0
		s.bar(Vector3(cos(a) * 0.126, 0.02 + sin(a) * 0.126, 0.25), Vector3(cos(a) * 0.126, 0.02 + sin(a) * 0.126, 0.055), 0.006, 0.006, 6, GREY)
	s.of("plain")
	for i in 9:
		var a := i * 2.4
		s.lump(Vector3(cos(a) * 0.112, 0.02 + sin(a) * 0.112, 0.085 + 0.016 * i), Vector3(0.020, 0.020, 0.016), 7, 5, [CORN, GREEN.lightened(0.2), CORN.lightened(0.2)][i % 3])
	s.of("metal")
	s.bar(Vector3(0, 0.02, 0.315), Vector3(0, 0.02, 0.325), 0.090, 0.090, 22, DARK)
	for i in 5:
		var a := TAU * i / 5.0
		P.stroke(s, Vector3(cos(a) * 0.018, 0.02 + sin(a) * 0.018, 0.327), Vector3(cos(a + 0.55) * 0.076, 0.02 + sin(a + 0.55) * 0.076, 0.327), Vector3.BACK, 0.013, PALE)
	s.bar(Vector3(0, 0.02, 0.325), Vector3(0, 0.02, 0.338), 0.022, 0.018, 12, ORANGE)
	s.of("rubber")                                            # a hose in folds
	for i in 6:
		var z := -0.010 - i * 0.052
		s.pipe(Vector3(0, 0.024, z), Vector3(0, 0.024, z - 0.026), 0.048, 0.062, 18, GREY.lightened(0.1))
		s.pipe(Vector3(0, 0.024, z - 0.026), Vector3(0, 0.024, z - 0.052), 0.062, 0.048, 18, GREY)
	s.of("enamel")
	s.bar(Vector3(0, 0.026, -0.315), Vector3(0, 0.028, -0.375), 0.070, 0.064, 22, ORANGE)
	s.pipe(Vector3(0, 0.03, -0.37), Vector3(0, 0.03, -0.55), 0.060, 0.128, 28, WHITE)
	s.pipe(Vector3(0, 0.03, -0.55), Vector3(0, 0.03, -0.645), 0.128, 0.206, 28, WHITE.lightened(0.05))
	s.pipe(Vector3(0, 0.03, -0.645), Vector3(0, 0.03, -0.662), 0.212, 0.212, 28, ORANGE)
	s.pipe(Vector3(0, 0.03, -0.662), Vector3(0, 0.03, -0.6621), 0.212, 0.198, 28, ORANGE)
	s.pipe(Vector3(0, 0.03, -0.661), Vector3(0, 0.03, -0.55), 0.199, 0.118, 28, GREY, true)
	s.pipe(Vector3(0, 0.03, -0.55), Vector3(0, 0.03, -0.375), 0.118, 0.045, 28, DARK, true)
	s.of("rubber")
	s.block(Vector3(0, 0.190, 0.150), Vector3(0.036, 0.030, 0.25), ORANGE, 0.012)
	s.of("metal")
	for z: float in [0.050, 0.250]:
		s.block(Vector3(0, 0.158, z), Vector3(0.034, 0.055, 0.030), GREY, 0.010)
	s.of("rubber")
	s.block(Vector3(0, -0.125, 0.10), Vector3(0.050, 0.17, 0.070), ORANGE, 0.018)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # an instrument: a clear tube between four rods, and a flask that stands on its mouth
	s.block(Vector3(0, 0.015, 0.05), Vector3(0.108, 0.120, 0.34), WHITE, 0.022)
	s.block(Vector3(0, -0.014, 0.05), Vector3(0.114, 0.022, 0.32), ORANGE, 0.006)
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		for i in 3:
			s.bar(Vector3(side * 0.053, 0.040, -0.06 + 0.10 * i), Vector3(side * 0.060, 0.040, -0.06 + 0.10 * i), 0.012, 0.012, 8, GREY)
	P.gauge(s, Vector3(0, 0.092, 0.205), Vector3(0, 0.35, 1).normalized(), 0.040, GREY, LIGHT, DARK, 0.62)
	s.of("rubber")
	s.block(Vector3(0, -0.13, 0.13), Vector3(0.056, 0.18, 0.082), DARK, 0.020, Basis(Vector3.RIGHT, 0.25))
	s.of("metal")
	s.bar(Vector3(0, -0.050, 0.03), Vector3(0, -0.100, 0.045), 0.011, 0.010, 6, ORANGE)
	s.bar(Vector3(0, -0.048, -0.03), Vector3(0, -0.120, 0.0), 0.008, 0.008, 6, GREY)
	s.bar(Vector3(0, -0.120, 0.0), Vector3(0, -0.125, 0.09), 0.008, 0.008, 6, GREY)
	s.bar(Vector3(0, 0.03, -0.11), Vector3(0, 0.03, -0.47), 0.030, 0.030, 16, Color(0.70, 0.84, 0.88, 0.08))
	for i in 6:                                               # marks on the tube
		s.bar(Vector3(0, 0.03, -0.17 - 0.045 * i), Vector3(0, 0.03, -0.175 - 0.045 * i), 0.0306, 0.0306, 16, DARK)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		s.bar(Vector3(cos(a) * 0.045, 0.03 + sin(a) * 0.045, -0.11), Vector3(cos(a) * 0.045, 0.03 + sin(a) * 0.045, -0.48), 0.007, 0.007, 8, PALE)
	for z: float in [-0.13, -0.30, -0.46]:
		s.bar(Vector3(0, 0.03, z), Vector3(0, 0.03, z - 0.018), 0.060, 0.060, 20, WHITE if z > -0.4 else ORANGE)
	s.of("enamel")
	s.pipe(Vector3(0, 0.03, -0.478), Vector3(0, 0.03, -0.545), 0.050, 0.086, 24, WHITE)
	s.pipe(Vector3(0, 0.03, -0.545), Vector3(0, 0.03, -0.552), 0.088, 0.088, 24, ORANGE)
	s.pipe(Vector3(0, 0.03, -0.552), Vector3(0, 0.03, -0.49), 0.082, 0.040, 24, DARK, true)
	s.of("metal")                                             # the flask
	s.bar(Vector3(0, 0.072, 0.03), Vector3(0, 0.098, 0.03), 0.040, 0.034, 14, ORANGE)
	s.bar(Vector3(0, 0.098, 0.03), Vector3(0, 0.125, 0.03), 0.030, 0.034, 16, Color(0.76, 0.88, 0.92, 0.08))
	s.pipe(Vector3(0, 0.125, 0.03), Vector3(0, 0.228, 0.03), 0.034, 0.108, 24, Color(0.76, 0.88, 0.92, 0.08))
	s.pipe(Vector3(0, 0.228, 0.03), Vector3(0, 0.240, 0.03), 0.113, 0.113, 24, WHITE)
	s.pipe(Vector3(0, 0.240, 0.03), Vector3(0, 0.150, 0.03), 0.104, 0.030, 24, PALE, true)
	for k in 2:
		for i in 8:
			var a := i * TAU / 8.0 + k * 0.4
			Farm.popcorn(s, Vector3(cos(a) * (0.070 + 0.006 * k), 0.226 + 0.024 * k, 0.03 + sin(a) * (0.070 + 0.006 * k)) * Vector3(1, 1, 1), 0.040, 2)
	Farm.popcorn(s, Vector3(0, 0.268, 0.03), 0.060, 3)
	s.of("metal")                                             # the wire on its right, to the end that burns (fuse.gd)
	s.bar(Vector3(0.050, 0.020, 0.120), Vector3(0.082, 0.020, 0.120), 0.022, 0.018, 10, ORANGE)
	s.of("rubber")
	var was := Vector3(0.080, 0.020, 0.120)
	for i in 7:
		var p := Vector3(0.080, 0.020, 0.120).bezier_interpolate(Vector3(0.140, 0.018, 0.125), Vector3(0.172, 0.030, 0.118), Fuse.END, (i + 1) / 7.0)
		s.pipe(was, p, 0.0085, 0.0085, 6, GREY if i % 2 == 0 else DARK)
		was = p
	return s

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a white tube in a cradle of two rails, with a lens to look through
	s.pipe(Vector3(0, 0.08, 0.47), Vector3(0, 0.08, -0.40), 0.113, 0.113, 28, WHITE)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.47), 0.104, 0.104, 28, DARK, true)
	s.bar(Vector3(0, 0.08, 0.462), Vector3(0, 0.08, 0.476), 0.118, 0.118, 28, PALE)      # (closed behind)
	for z: float in [0.475, 0.16, -0.345]:
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.060), 0.124, 0.124, 28, ORANGE if z != 0.16 else GREY)
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z + 0.001), 0.124, 0.104, 28, ORANGE if z != 0.16 else GREY)
		s.pipe(Vector3(0, 0.08, z - 0.061), Vector3(0, 0.08, z - 0.060), 0.104, 0.124, 28, ORANGE if z != 0.16 else GREY)
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.118, 0.055, 0.42), Vector3(side * 0.118, 0.055, -0.36), 0.012, 0.012, 8, PALE)
		for i in 4:
			s.block(Vector3(side * 0.118, 0.055, 0.34 - 0.20 * i), Vector3(0.030, 0.036, 0.036), GREY, 0.006)
	for i in 8:                                               # a scale on top of it
		P.stroke(s, Vector3(-0.030 if i % 2 == 0 else -0.018, 0.1945, 0.06 - 0.024 * i), Vector3(0.030 if i % 2 == 0 else 0.018, 0.1945, 0.06 - 0.024 * i), Vector3.UP, 0.003, DARK)
	s.of("rubber")
	s.block(Vector3(0, -0.12, 0.22), Vector3(0.048, 0.25, 0.070), DARK, 0.018)
	s.block(Vector3(0, -0.09, -0.12), Vector3(0.046, 0.19, 0.060), DARK, 0.016)
	s.of("metal")
	s.block(Vector3(0, 0.215, -0.16), Vector3(0.028, 0.040, 0.08), GREY, 0.010)
	s.pipe(Vector3(0, 0.275, -0.14), Vector3(0, 0.275, -0.18), 0.046, 0.046, 20, ORANGE)
	s.pipe(Vector3(0, 0.275, -0.18), Vector3(0, 0.275, -0.14), 0.038, 0.038, 20, GREY, true)
	P.stroke(s, Vector3(-0.037, 0.275, -0.16), Vector3(0.037, 0.275, -0.16), Vector3.BACK, 0.0018, DARK)
	P.stroke(s, Vector3(0, 0.238, -0.16), Vector3(0, 0.312, -0.16), Vector3.BACK, 0.0018, DARK)
	s.of("cob")
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 14, 11, CORN)
	s.of("enamel")
	s.bar(Vector3(0, 0.08, -0.43), Vector3(0, 0.08, -0.47), 0.087, 0.087, 20, ORANGE)
	s.of("leaf")
	for i in 6:
		var a := TAU * i / 6.0
		s.leaf(Vector3(cos(a) * 0.075, 0.08 + sin(a) * 0.075, -0.36), Vector3(cos(a), sin(a), -0.9).normalized(), 0.13, 0.050, 0.0, 0.0, 2, GREEN.darkened(0.2), GREEN.lightened(0.1))
	return s

# ---- who works ---------------------------------------------------------------------------------------------------------------

static func robot_hull(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	P.pod(s, Vector2(0.25, 0.37), 0.16, 0.34, 0.09, WHITE, 1.0, 3)
	s.of("metal")
	P.pod(s, Vector2(0.20, 0.32), 0.11, 0.17, 0.06, DARK, 1.0, 2, false)
	s.of("rubber")
	P.pod(s, Vector2(0.272, 0.392), 0.185, 0.235, 0.10, ORANGE, 1.0, 3)
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		s.block(Vector3(side * 0.27, 0.21, -0.40), Vector3(0.032, 0.06, 0.17), GREY, 0.012, Basis(Vector3.RIGHT, 0.35))
		s.bar(Vector3(side * 0.14, 0.285, -0.365), Vector3(side * 0.14, 0.285, -0.385), 0.034, 0.034, 12, GREY)
		P.bulb(s, Vector3(side * 0.14, 0.285, -0.385), 0.024, LIGHT, 10)
		P.pane(s, Vector3(side * 0.15, 0.285, 0.373), Vector3(0.075, 0.024, 0.012), WARM, 63 - 32)
	P.vent(s, Vector3(0, 0.285, 0.372), Vector3.BACK, 0.14, 0.07, 4, GREY)
	return s

static func robot_crate(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	var c := Vector3(0, 0.45, 0.24)
	s.of("enamel")
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), PALE)
	for side: float in [-1.0, 1.0]:                           # a tray, as samples lie in
		s.box(c + Vector3(side * 0.232, 0.01, 0), Vector3(0.016, 0.20, 0.38), WHITE)
		s.box(c + Vector3(0, 0.01, side * 0.187), Vector3(0.46, 0.20, 0.016), WHITE)
		s.of("metal")
		s.block(c + Vector3(side * 0.236, 0.125, 0), Vector3(0.030, 0.026, 0.41), ORANGE, 0.008)
		s.block(c + Vector3(0, 0.125, side * 0.190), Vector3(0.49, 0.026, 0.030), ORANGE, 0.008)
		for k in 3:
			P.stroke(s, c + Vector3(side * 0.2415, -0.045, -0.10 + 0.10 * k), c + Vector3(side * 0.2415, 0.065, -0.10 + 0.10 * k), Vector3(side, 0, 0), 0.020, GREY)
		s.of("enamel")
	return s

## A head like an instrument: a rounded case, and its whole front is one dark pane with the eyes in it.
static func robot_head(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("rubber")
	for k in 3:
		s.bar(Vector3(0, 0.335 + 0.036 * k, -0.09), Vector3(0, 0.360 + 0.036 * k, -0.09), 0.055, 0.055, 12, GREY if k % 2 == 0 else DARK)
	s.of("enamel")
	s.block(Vector3(0, 0.555, -0.11), Vector3(0.44, 0.27, 0.28), WHITE, 0.055)
	s.of("rubber")
	s.block(Vector3(0, 0.545, -0.235), Vector3(0.385, 0.215, 0.050), ORANGE, 0.030)
	s.of("metal")
	s.block(Vector3(0, 0.545, -0.247), Vector3(0.345, 0.175, 0.040), SCREEN, 0.022)
	for side: float in [-1.0, 1.0]:                           # two handles, to carry it by
		s.of("metal")
		s.bar(Vector3(side * 0.218, 0.555, -0.10), Vector3(side * 0.250, 0.555, -0.10), 0.070, 0.064, 16, GREY)
		s.bar(Vector3(side * 0.250, 0.555, -0.10), Vector3(side * 0.258, 0.555, -0.10), 0.046, 0.040, 16, ORANGE)
	s.of("metal")
	s.pipe(Vector3(0.12, 0.685, -0.06), Vector3(0.12, 0.845, -0.06), 0.008, 0.006, 6, GREY)
	s.lump(Vector3(0.12, 0.855, -0.06), Vector3(0.022, 0.022, 0.022), 10, 6, ORANGE)
	s.block(Vector3(-0.07, 0.698, -0.10), Vector3(0.16, 0.020, 0.13), PALE, 0.008)
	return s

static func robot_eyes(_usual: Callable, of: Array) -> RefCounted:
	var s := _new()
	var plain: bool = not of.is_empty() and of[0]
	s.of("lit")
	for side: float in [-1.0, 1.0]:
		var at := Robot.EYES + Vector3(side * 0.085, 0.024, -0.008)
		s.lump(at, Vector3(0.032, 0.046, 0.012), 6 if plain else 14, 4 if plain else 8, WARM)
		if not plain:
			s.lump(at + Vector3(0.009, 0.018, -0.010), Vector3(0.010, 0.012, 0.005), 6, 4, LIGHT)
	return s

static func robot_lids(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for side: float in [-1.0, 1.0]:
		var was := Vector3.ZERO
		for i in 6:
			var t := i / 5.0 * 2.0 - 1.0
			var p := Robot.EYES + Vector3(side * 0.085 + t * 0.040, 0.034 - 0.026 * t * t, -0.014)
			if i > 0:
				P.tube(s, was, p, 0.0075, WARM, 4)
			was = p
	return s

static func robot_wheel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("rubber")
	s.bar(Vector3(-0.045, 0, 0), Vector3(0.045, 0, 0), Robot.WHEEL, Robot.WHEEL, 22, DARK)
	for side: float in [-1.0, 1.0]:
		s.of("enamel")
		s.bar(Vector3(side * 0.045, 0, 0), Vector3(side * 0.058, 0, 0), 0.098, 0.092, 18, WHITE)
		s.of("metal")
		s.bar(Vector3(side * 0.058, 0, 0), Vector3(side * 0.068, 0, 0), 0.036, 0.030, 12, ORANGE)
		for i in 5:
			var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
			s.bar(Vector3(side * 0.056, 0, 0) + turn * Vector3(0, 0.066, 0), Vector3(side * 0.064, 0, 0) + turn * Vector3(0, 0.066, 0), 0.010, 0.010, 6, GREY)
		s.of("rubber")
	return s

static func robot_reel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	s.bar(Vector3(-0.27, 0, 0), Vector3(0.27, 0, 0), 0.032, 0.032, 12, GREY)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.244, 0, 0), Vector3(side * 0.260, 0, 0), 0.108, 0.108, 18, ORANGE)
		s.bar(Vector3(side * 0.260, 0, 0), Vector3(side * 0.264, 0, 0), 0.060, 0.060, 14, PALE)
	for i in 5:
		var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
		s.box(turn * Vector3(0, 0.075, 0), Vector3(0.48, 0.090, 0.010), WHITE, turn)
		for k in 6:                                            # and teeth along each
			s.box(turn * Vector3(-0.20 + 0.08 * k, 0.122, 0), Vector3(0.036, 0.020, 0.012), GREY, turn)
	return s

static func robot_shed(_usual: Callable, of: Array) -> RefCounted:
	var half: Vector2 = of[0]
	var s := _new()
	var tall := Robot.SHED_TALL
	s.of("metal")
	s.box(Vector3(0, 0.02, 0), Vector3(half.x * 2.0, 0.05, half.y * 2.0), GREY, Basis.IDENTITY, Shapes.BOTTOM)
	var n := 16                                               # one module of the house, a small one, open at the front
	var on := func(t: float, r: float) -> Vector3:
		var c := cos(PI * t)
		return Vector3(signf(c) * absf(c) ** 0.42 * (half.x + r), maxf(0.0, sin(PI * t)) ** 0.42 * (tall + 0.42 + r), 0)
	var z0 := Vector3(0, 0, -half.y - 0.12)
	var z1 := Vector3(0, 0, half.y + 0.05)
	s.of("enamel")
	for i in n:
		var a := i / float(n)
		var b := (i + 1) / float(n)
		var along: Vector3 = on.call(b, 0.0) - on.call(a, 0.0)
		var out := Vector3(along.y, -along.x, 0).normalized()
		s.quad(on.call(a, 0.06) + z0, on.call(b, 0.06) + z0, on.call(b, 0.06) + z1, on.call(a, 0.06) + z1, WHITE, out)
		s.quad(on.call(a, -0.03) + z0, on.call(b, -0.03) + z0, on.call(b, -0.03) + z1, on.call(a, -0.03) + z1, PALE.darkened(0.12), -out)
		s.quad(on.call(a, -0.05) + z0 + Vector3(0, 0, -0.03), on.call(b, -0.05) + z0 + Vector3(0, 0, -0.03), on.call(b, 0.09) + z0 + Vector3(0, 0, -0.03), on.call(a, 0.09) + z0 + Vector3(0, 0, -0.03), ORANGE, Vector3.FORWARD)
		s.quad(on.call(a, 0.09) + z0 + Vector3(0, 0, -0.03), on.call(b, 0.09) + z0 + Vector3(0, 0, -0.03), on.call(b, 0.09) + z0 + Vector3(0, 0, 0.14), on.call(a, 0.09) + z0 + Vector3(0, 0, 0.14), ORANGE, out)
		for f: float in [-1.0, 1.0]:
			s.tri(on.call(a, 0.06) + z1 + Vector3(0, 0, 0.01 * f), on.call(b, 0.06) + z1 + Vector3(0, 0, 0.01 * f), Vector3(0, 0, half.y + 0.05 + 0.01 * f), (WHITE if f > 0.0 else PALE.darkened(0.12)), Vector3(0, 0, f))
	P.pane(s, Vector3(0, tall + 0.34, -0.1), Vector3(half.x * 1.1, 0.03, 0.30), LIGHT)
	s.of("metal")
	for x: float in [-0.3, 0.3]:
		s.box(Vector3(x, 0.047, 0), Vector3(0.05, 0.006, half.y * 1.8), ORANGE, Basis.IDENTITY, 63 - 8)
	for side: float in [-1.0, 1.0]:
		P.disc(s, Vector3(side * (half.x + 0.055), 0.95, 0.1), Vector3(side, 0, 0), 0.24, 0.04, GREY, SKY, 18, true)
	return s

static func porter_body(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a round case with a belt, and a port in front with popcorn in it
	s.bar(Vector3(0, 0.145, 0.02), Vector3(0, 0.215, 0.02), 0.145, 0.195, 24, PALE)
	s.bar(Vector3(0, 0.215, 0.02), Vector3(0, 0.455, 0.02), 0.200, 0.200, 24, WHITE)
	s.bar(Vector3(0, 0.455, 0.02), Vector3(0, 0.505, 0.02), 0.198, 0.150, 24, WHITE)
	s.of("rubber")
	s.bar(Vector3(0, 0.235, 0.02), Vector3(0, 0.275, 0.02), 0.208, 0.208, 24, ORANGE)
	s.of("metal")
	s.bar(Vector3(0, 0.365, -0.155), Vector3(0, 0.365, -0.192), 0.086, 0.086, 20, GREY)
	s.bar(Vector3(0, 0.365, -0.192), Vector3(0, 0.365, -0.196), 0.072, 0.072, 20, SCREEN)
	var was: String = s.of("lit")
	for i in 6:
		var a := i * TAU / 5.0 + 0.3
		var r := 0.026 if i < 5 else 0.0
		s.lump(Vector3(cos(a) * r, 0.365 + sin(a) * r, -0.198), Vector3(0.021, 0.021, 0.006), 8, 4, WARM if i < 5 else LIGHT)
	s.of(was)
	s.of("metal")
	s.bar(Vector3(-0.20, Porter.WHEEL, 0.03), Vector3(0.20, Porter.WHEEL, 0.03), 0.035, 0.035, 12, GREY)
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 10, 7, DARK)
	s.pipe(Vector3(0, 0.10, 0.19), Vector3(0, 0.22, 0.12), 0.022, 0.030, 6, GREY)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.19, 0.40, 0.02), Vector3(side * 0.228, 0.40, 0.02), 0.042, 0.036, 14, ORANGE)
	return s

static func porter_top(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.block(Vector3(0, 0.675, -0.02), Vector3(0.38, 0.26, 0.265), WHITE, 0.055)
	s.of("rubber")
	s.block(Vector3(0, 0.700, -0.148), Vector3(0.335, 0.190, 0.040), ORANGE, 0.028)
	s.of("metal")
	s.block(Vector3(0, 0.700, -0.158), Vector3(0.300, 0.155, 0.034), SCREEN, 0.020)      # (its eyes are at 0.71: porter_view.gd, FACE)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.188, 0.675, -0.02), Vector3(side * 0.214, 0.675, -0.02), 0.050, 0.044, 14, GREY)
	s.of("enamel")                                            # a beaker, with its marks
	s.pipe(Vector3(0, 0.765, 0), Vector3(0, Porter.RIM, 0), 0.150, 0.203, 26, WHITE.lightened(0.04))
	s.pipe(Vector3(0, Porter.RIM, 0), Vector3(0, 0.775, 0), 0.194, 0.142, 26, PALE, true)
	s.bar(Vector3(0, 0.765, 0), Vector3(0, 0.79, 0), 0.150, 0.150, 20, PALE)
	s.of("metal")
	s.pipe(Vector3(0, Porter.RIM - 0.022, 0), Vector3(0, Porter.RIM + 0.006, 0), 0.205, 0.211, 26, ORANGE)
	s.pipe(Vector3(0, Porter.RIM + 0.006, 0), Vector3(0, Porter.RIM + 0.007, 0), 0.211, 0.192, 26, ORANGE)
	for k in 5:
		var y := 0.815 + 0.036 * k
		var r := lerpf(0.150, 0.203, (y - 0.765) / (Porter.RIM - 0.765)) + 0.003
		for i in 4 if k % 2 == 0 else 2:
			var a := -PI * 0.5 - 0.20 + 0.10 * i
			s.box(Vector3(cos(a) * r, y, sin(a) * r), Vector3(r * 0.105, 0.007, 0.004), DARK, Basis(Vector3.UP, -a + PI * 0.5))
	return s

static func porter_wheels(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for side: float in [-1.0, 1.0]:
		s.of("rubber")
		s.bar(Vector3(side * 0.243, 0, 0), Vector3(side * 0.292, 0, 0), Porter.WHEEL, Porter.WHEEL, 24, DARK)
		s.of("enamel")
		s.bar(Vector3(side * 0.292, 0, 0), Vector3(side * 0.304, 0, 0), 0.122, 0.116, 20, WHITE)
		s.of("metal")
		for i in 3:
			var turn := Basis(Vector3.RIGHT, TAU * i / 3.0)
			s.box(Vector3(side * 0.306, 0, 0) + turn * Vector3(0, 0.058, 0), Vector3(0.008, 0.085, 0.026), ORANGE, turn)
		s.bar(Vector3(side * 0.304, 0, 0), Vector3(side * 0.314, 0, 0), 0.030, 0.024, 12, GREY)
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

## Trees that were cut as round as balls, each in a white ring with a number's worth of orange on it.
static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.0, int(of[0]) if not of.is_empty() else 0)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.75, int(of[0]) if not of.is_empty() else 0)

static func _tree(big: float, level: int) -> RefCounted:
	var s := _new()
	var sides: int = [14, 8, 5][level]
	s.of("bark")
	var stem := Color(0.66, 0.58, 0.48, 0.85)
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 2.9, 0) * big, 0.26 * big, 0.17 * big, [10, 6, 5][level], stem)
	if level < 2:
		s.of("enamel")
		s.bar(Vector3(0, -0.4, 0), Vector3(0, 0.34, 0) * big, 0.60 * big, 0.56 * big, [20, 10][level], WHITE)
		s.bar(Vector3(0, 0.16, 0) * big, Vector3(0, 0.24, 0) * big, 0.60 * big, 0.59 * big, [20, 10][level], ORANGE)
	var from: int = s.corners()
	s.of("leaves")
	var leaf := Color(0.38, 0.62, 0.26, 0.85)
	var crown := [[Vector3(0.0, 3.95, 0.0), 1.70, 0], [Vector3(1.40, 3.15, 0.55), 0.98, 1], [Vector3(-1.35, 3.25, -0.60), 1.05, 2], [Vector3(-0.20, 5.35, 0.10), 1.02, 1], [Vector3(0.25, 3.10, -1.30), 0.85, 2]]
	for c: Array in crown if level == 0 else (crown.slice(0, 4) if level == 1 else crown.slice(0, 1)):
		var r: float = float(c[1]) * big * (1.0 if level < 2 else 1.14)
		s.lump(c[0] * big, Vector3(r, r, r), sides, [10, 5, 4][level], [leaf, leaf.lightened(0.12), leaf.darkened(0.06)][c[2]])
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.62 + 0.42 * smoothstep(-0.9, 0.7, out.y)) * (0.86 + 0.16 * smoothstep(2.4, 5.6, p.y / big))))
	return s

static func pine(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 1.5, 0), 0.20, 0.15, [10, 6, 4][level], Color(0.62, 0.55, 0.46, 0.85))
	if level < 2:
		s.of("enamel")
		s.bar(Vector3(0, -0.4, 0), Vector3(0, 0.30, 0), 0.46, 0.43, [18, 8][level], WHITE)
		s.bar(Vector3(0, 0.14, 0), Vector3(0, 0.21, 0), 0.46, 0.45, [18, 8][level], ORANGE)
	s.of("needles")
	var from: int = s.corners()
	var tiers: int = [4, 4, 2][level]                          # smooth cones, one in the other
	for i in tiers:
		var t := i / float(tiers)
		var low := lerpf(1.15, 5.9, t)
		var wide := lerpf(1.55, 0.42, t)
		s.bar(Vector3(0, low, 0), Vector3(0, minf(low + 7.2 / tiers + 0.9, 7.35), 0), wide, 0.03, [16, 8, 6][level], P.aged(Color(0.25, 0.50, 0.33, 0.85), i, 0.10))
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.55 if out.y < -0.5 else 1.0) * (0.84 + 0.20 * smoothstep(1.0, 7.0, p.y))))
	return s

static func palm(usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s: RefCounted = usual.call()
	s.as_is = true
	var names: Array = (Shapes.looks()["matters"] as Dictionary).keys()
	var bark := names.find("bark")
	for i in s.corners():
		var c: Color = s._colour[i]
		s._colour[i] = Color(0.70, 0.64, 0.54, 0.9).darkened(0.30 * (1.0 - c.get_luminance())) if int(s._which[i].x) == bark else Color(0.20, 0.44, 0.24, 0.85).lerp(Color(0.56, 0.80, 0.38, 0.85), clampf(c.get_luminance() * 1.7, 0.0, 1.0))
	if level < 2:
		s.of("enamel")
		s.bar(Vector3(0, -0.3, 0), Vector3(0, 0.30, 0), 0.50, 0.47, [18, 8][level], WHITE)
		s.bar(Vector3(0, 0.14, 0), Vector3(0, 0.21, 0), 0.50, 0.49, [18, 8][level], ORANGE)
	return s

## A stone that is being asked how old it is: smooth, drilled twice, and a small flag in it.
static func boulder(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("stone")
	s.knob(Vector3(0, 0.50, 0), Vector3(1.24, 1.20, 1.12), [13, 8, 6][level], [8, 5, 4][level], Color(0.74, 0.755, 0.76, 0.9), 0.12, 4, 0.0, Basis(Vector3.UP, 0.4))
	if level < 2:
		s.knob(Vector3(0.74, 0.18, 0.50), Vector3(0.64, 0.56, 0.60), [10, 7][level], [6, 4][level], Color(0.66, 0.685, 0.70, 0.9), 0.14, 7, 0.0, Basis(Vector3.UP, 1.1))
	if level == 0:
		for i in 6:
			var c := Marks.chip(i)
			s.knob(c[0], c[1], 6, 4, Color(0.70, 0.72, 0.73, 0.9), 0.15, i, 0.0)
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return P.dim(c, 0.72 + 0.30 * smoothstep(-0.1, 1.1, p.y)))
	if level < 2:
		s.of("metal")
		s.bar(Vector3(-0.30, 1.35, -0.10), Vector3(-0.30, 2.15, -0.10), 0.018, 0.018, 5, GREY)
		for f: float in [-1.0, 1.0]:
			s.tri(Vector3(-0.30, 2.14, -0.10 + 0.004 * f), Vector3(-0.30, 1.86, -0.10 + 0.004 * f), Vector3(0.10, 2.00, -0.10 + 0.004 * f), ORANGE, Vector3(0, 0, f))
	return s

## It measures the wind: a drum with a door, a mast held by rings, and a wheel in a hoop.
static func windmill(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [26, 14, 8][level]
	s.of("metal")
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 0.4, 0), 2.28, 2.24, round, GREY)
	s.of("enamel")
	s.bar(Vector3(0, 0.4, 0), Vector3(0, 2.3, 0), 2.10, 2.02, round, WHITE)
	s.bar(Vector3(0, 2.3, 0), Vector3(0, 2.75, 0), 2.14, 1.10, round, PALE)
	s.bar(Vector3(0, 2.7, 0), Vector3(0, 6.9, 0), 0.50, 0.34, [18, 10, 6][level], WHITE)
	s.bar(Vector3(0, Marks.AXLE.y, -0.9), Vector3(0, Marks.AXLE.y, 1.95), 0.50, 0.44, [18, 10, 6][level], WHITE)
	s.of("rubber")
	s.bar(Vector3(0, 2.02, 0), Vector3(0, 2.20, 0), 2.12, 2.115, round, ORANGE)
	if level < 2:
		for y: float in [3.9, 5.4]:
			s.bar(Vector3(0, y, 0), Vector3(0, y + 0.16, 0), 0.50, 0.49, [18, 10][level], ORANGE)
		s.of("metal")
		for k in 8:                                            # round windows, and between two of them a door
			var a := TAU * k / 8.0
			var out := Vector3(cos(a), 0, sin(a))
			P.disc(s, out * 2.02 + Vector3(0, 1.30, 0), out, 0.34, 0.07, GREY, SKY, [14, 8][level], true)
		s.of("enamel")
		s.quad(Vector3(0, Marks.AXLE.y - 0.1, -0.9), Vector3(0, Marks.AXLE.y + 0.1, -0.9), Vector3(0, Marks.AXLE.y + 0.75, -1.9), Vector3(0, Marks.AXLE.y - 0.55, -1.9), ORANGE, Vector3.RIGHT)
		s.quad(Vector3(-0.01, Marks.AXLE.y - 0.1, -0.9), Vector3(-0.01, Marks.AXLE.y + 0.1, -0.9), Vector3(-0.01, Marks.AXLE.y + 0.75, -1.9), Vector3(-0.01, Marks.AXLE.y - 0.55, -1.9), ORANGE, Vector3.LEFT)
	return s

static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	var n := 28
	for i in n:                                               # the hoop
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		s.pipe(Vector3(cos(a), sin(a), 0) * (Marks.ARM - 0.12), Vector3(cos(b), sin(b), 0) * (Marks.ARM - 0.12), 0.10, 0.10, 6, WHITE if i % 7 > 0 else ORANGE)
	for i in 7:
		var turn := Basis(Vector3.BACK, TAU * i / 7.0)
		for f: float in [-1.0, 1.0]:
			s.quad(turn * Vector3(-0.10, 0.3, 0.05 * f), turn * Vector3(0.26, 0.3, 0.05 * f + 0.14), turn * Vector3(0.20, Marks.ARM - 0.15, 0.05 * f + 0.05), turn * Vector3(-0.08, Marks.ARM - 0.15, 0.05 * f), PALE if i % 2 == 0 else WHITE, Vector3(0, 0, f))
	s.lump(Vector3(0, 0, 0.10), Vector3(0.42, 0.42, 0.44), 16, 9, WHITE)
	s.of("metal")
	s.bar(Vector3(0, 0, 0.42), Vector3(0, 0, 0.58), 0.20, 0.10, 12, ORANGE)
	return s

## The one that looks out: a white tower with a line that winds up it, and a dome that is open to one side.
static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [24, 14, 8][level]
	s.of("metal")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 0.6, 0), 2.36, 2.30, round, GREY)
	s.of("enamel")
	s.bar(Vector3(0, 0.6, 0), Vector3(0, 2.6, 0), 2.06, 1.92, round, WHITE)
	s.bar(Vector3(0, 2.6, 0), Vector3(0, 3.0, 0), 1.98, 1.24, round, PALE)
	s.bar(Vector3(0, 3.0, 0), Vector3(0, 10.9, 0), 1.22, 1.02, round, WHITE)
	s.of("rubber")
	s.bar(Vector3(0, 2.30, 0), Vector3(0, 2.50, 0), 1.96, 1.95, round, ORANGE)
	var turns := [30, 18, 8][level] as int                     # the line: three times round
	for i in turns:
		var a := TAU * 2.0 * i / turns
		var b := TAU * 2.0 * (i + 1) / turns
		var y0 := lerpf(3.2, 9.4, i / float(turns))
		var y1 := lerpf(3.2, 9.4, (i + 1) / float(turns))
		var r0 := lerpf(1.22, 1.02, (y0 - 3.0) / 7.9) + 0.05
		var r1 := lerpf(1.22, 1.02, (y1 - 3.0) / 7.9) + 0.05
		var p := Vector3(cos(a) * r0, y0, sin(a) * r0)
		var q := Vector3(cos(b) * r1, y1, sin(b) * r1)
		s.quad(p, q, q + Vector3(0, 0.62, 0), p + Vector3(0, 0.62, 0), ORANGE, Vector3(cos((a + b) * 0.5), 0, sin((a + b) * 0.5)))
	s.of("enamel")
	s.bar(Vector3(0, 10.9, 0), Vector3(0, 11.20, 0), 1.06, 1.74, round, WHITE)
	s.bar(Vector3(0, 11.20, 0), Vector3(0, 11.36, 0), 1.74, 1.70, round, PALE)
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.36, 0), Vector3(0, 12.9, 0), 1.10, 1.10, round, Color(0.86, 0.95, 1.0))
	s.of(was)
	s.of("metal")
	for k in [10, 6, 0][level]:
		var a: float = TAU * k / ([10.0, 6.0, 1.0][level] as float)
		s.box(Vector3(cos(a) * 1.11, 12.13, sin(a) * 1.11), Vector3(0.10, 1.55, 0.06), PALE, Basis(Vector3.UP, -a + PI * 0.5), 63 - 8 - 4)
	if level < 2:
		for y: float in [11.75, 12.15]:
			P.hoop(s, Vector2(1.70, 1.70), y, 1.70, 0.030, GREY, [6, 3][level], false)
	s.of("enamel")
	s.lump(Vector3(0, 12.88, 0), Vector3(1.42, 1.45, 1.42), round, [12, 7, 5][level], WHITE)
	s.of("rubber")
	s.bar(Vector3(0, 12.80, 0), Vector3(0, 12.98, 0), 1.46, 1.45, round, ORANGE)
	if level < 2:                                             # what looks out of it
		s.of("metal")
		s.bar(Vector3(0, 13.35, -0.6), Vector3(0, 14.15, -1.75), 0.26, 0.30, [14, 8][level], GREY)
		s.bar(Vector3(0, 14.15, -1.75), Vector3(0, 14.20, -1.82), 0.32, 0.32, [14, 8][level], ORANGE)
	return s

static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := _new()
	s.of("enamel")
	s.bar(Vector3(0, -0.02, 0), Vector3(0, 1.26, 0), 0.065, 0.065, 5, WHITE)
	s.of("metal")
	s.bar(Vector3(0, 1.26, 0), Vector3(0, 1.36, 0), 0.075, 0.060, 5, ORANGE)
	for y: float in [0.45, 1.0]:                              # (a fence is there a thousand times: two rails of three sides)
		s.pipe(Vector3(0, y, 0), Vector3(long, y, 0), 0.024, 0.024, 3, PALE)
	return s

## Far off more of the same place: domes, long white halls, and masts with a round ear on them, all of it pale with distance.
static func horizon(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var Sky := preload("res://src/view/sky.gd")
	for row in 2:
		var near: float = [0.978, 0.974][row]
		var c: Color = [Color(0.79, 0.87, 0.90), Color(0.90, 0.94, 0.95)][row]
		var a := row * 0.17
		var i := 0
		while a < TAU + row * 0.17 - 0.06:
			var k := i * 5 + row * 77
			var kind := P.some(k)
			if kind < 0.34:                                          # a dome
				var wide := 0.030 + 0.045 * P.some(k + 1)
				var n := 6
				for j in n:
					var x0 := j / float(n) * 2.0 - 1.0
					var x1 := (j + 1) / float(n) * 2.0 - 1.0
					Sky.board(s, a + wide * (x0 + 1.0) * 0.5, a + wide * (x1 + 1.0) * 0.5, -0.01, wide * 0.55 * sqrt(maxf(0.0, 1.0 - x0 * x0)) + 0.006, c if j % 2 == 0 else c.darkened(0.04), near, 0.35, wide * 0.55 * sqrt(maxf(0.0, 1.0 - x1 * x1)) + 0.006)
				Sky.board(s, a - 0.003, a + wide + 0.003, 0.006, 0.0095, Color(0.97, 0.72, 0.46), near - 0.001, 0.1)
				a += wide
			elif kind < 0.66:                                        # a hall
				var wide := 0.045 + 0.06 * P.some(k + 2)
				Sky.board(s, a, a + wide, -0.01, 0.016 + 0.012 * P.some(k + 3), c, near, 0.30)
				for j in 5:
					Sky.board(s, a + wide * (j + 0.25) / 5.0, a + wide * (j + 0.75) / 5.0, 0.007, 0.011, Color(0.62, 0.78, 0.85), near - 0.001, 0.1)
				a += wide
			elif kind < 0.80:                                        # a mast with an ear
				var high := 0.055 + 0.030 * P.some(k + 4)
				Sky.board(s, a, a + 0.0035, -0.01, high, c.darkened(0.08), near, 0.2)
				for j in 6:
					var x0 := j / 6.0 * 2.0 - 1.0
					var x1 := (j + 1) / 6.0 * 2.0 - 1.0
					Sky.board(s, a + 0.0017 + 0.013 * x0, a + 0.0017 + 0.013 * x1, high - 0.011 * sqrt(maxf(0.0, 1.0 - x0 * x0)), high + 0.004, c, near - 0.001, 0.0)
			a += 0.10 + 0.14 * P.some(k + 6)      # (seen from everywhere: fewer of them)
			i += 1
	return s
