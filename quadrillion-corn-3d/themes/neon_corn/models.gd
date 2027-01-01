extends RefCounted
## Neon Corn (#291): the same farm some hundred years on. Everything grows in clean trays under lamps: pale shells with soft corners, dark glass, and thin lines of
## light that say where an edge is. Cyan is what stands and can be used, magenta what grows and works, amber is corn and money. Nothing stands elsewhere than it did.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const SHELL := Color(0.70, 0.72, 0.82, 0.45)            # (the last number: 1 has no shine)
const PANEL := Color(0.33, 0.33, 0.47, 0.45)
const DEEP := Color(0.135, 0.125, 0.225, 0.5)
const GLASS := Color(0.075, 0.075, 0.15, 0.12)
const CYAN := Color(0.10, 0.92, 0.92)
const PINK := Color(1.0, 0.27, 0.70)
const VIOLET := Color(0.56, 0.36, 1.0)
const AMBER := Color(1.0, 0.78, 0.25)
const WHITE := Color(0.90, 0.97, 1.0)
const LEAF := Color(0.30, 0.95, 0.62)

static func _new() -> RefCounted:
	var s := Shapes.new()
	s.as_is = true
	return s

static func _foot(s: RefCounted, from: int, foot := 1.2) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.72 + 0.28 * smoothstep(0.0, foot, p.y)) * (0.66 if out.y < -0.3 else 1.0)))

## A shell with soft corners that stands upright: its plan is a square with the corners cut round.
static func _pod(s: RefCounted, half: Vector2, y0: float, y1: float, round: float, c: Color, top := 1.0, steps := 4, lid := true) -> void:
	var plan := _plan(half, round, steps)
	for i in plan.size():
		var a: Array = plan[i]
		var b: Array = plan[(i + 1) % plan.size()]
		var p := Vector3(a[0].x, y0, a[0].y)
		var q := Vector3(b[0].x, y0, b[0].y)
		var p1 := Vector3(a[0].x * top, y1, a[0].y * top)
		var q1 := Vector3(b[0].x * top, y1, b[0].y * top)
		var na := Vector3(a[1].x, 0, a[1].y)
		var nb := Vector3(b[1].x, 0, b[1].y)
		s._corners([p, q, q1], [c, c, c], [na, nb, nb])
		s._corners([p, q1, p1], [c, c, c], [na, nb, na])
		if lid:
			s.tri(p1, q1, Vector3(0, y1, 0), c, Vector3.UP)

static func _plan(half: Vector2, round: float, steps: int) -> Array:
	var out: Array = []
	for i in 4:
		var mid := Vector2((half.x - round) * (1 if i in [0, 3] else -1), (half.y - round) * (1 if i in [0, 1] else -1))
		for k in steps + 1:
			var a := PI * 0.5 * (i + k / float(steps))
			out.append([mid + Vector2(cos(a), sin(a)) * round, Vector2(cos(a), sin(a))])
	return out

## A line of light round such a plan.
static func _hoop(s: RefCounted, half: Vector2, y: float, round: float, r: float, c: Color, steps := 4) -> void:
	var plan := _plan(half, round, steps)
	for i in plan.size():
		var a: Vector2 = plan[i][0]
		var b: Vector2 = plan[(i + 1) % plan.size()][0]
		P.tube(s, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), r, c, 4)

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
		s.box(mid + Vector3(0, 0.17, 0), flat.call(0.34, 0.42), DEEP)
		s.of("enamel")
		var n := maxi(1, roundi(long / 1.27)) if near else 1      # large plates with a dark joint between them; the lower third is darker, and a line of light parts the two
		P.sheet(s, from, along, out, 0.0, long, 0.34, 3.5, 0.135, DEEP.darkened(0.35))
		for k in n:
			var x0 := long * k / n + (0.018 if near else 0.0)
			var x1 := long * (k + 1) / n - (0.018 if near else 0.0)
			P.sheet(s, from, along, out, x0, x1, 0.36, 1.18, 0.150, P.aged(PANEL, 30 + k, 0.10))
			P.sheet(s, from, along, out, x0, x1, 1.24, 3.40, 0.165, P.aged(SHELL, 50 + k, 0.07))
			P.sheet(s, from, along, -out, x0, x1, 0.06, 3.5, 0.15, P.aged(PANEL.lightened(0.10), 70 + k, 0.10))
		P.tube(s, from + out * 0.165 + Vector3.UP * 1.21, from + along * long + out * 0.165 + Vector3.UP * 1.21, 0.022, CYAN, 4)
		s.of("metal")
		s.box(mid + Vector3(0, 3.46, 0), flat.call(0.08, 0.32), DEEP))
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._inside(p, out, c))
	var from: int = s.corners()
	s.of("enamel")
	P.room(s, Color(0.50, 0.51, 0.64, 0.5), 8 if near else 1, 0.03, 0.06)
	if near:                                                   # lines in its floor lead to what is for sale
		for x: float in [-4.2, -1.4, 1.4, 4.2]:
			P.pane(s, Vector3(x, 0.062, 6.4), Vector3(0.035, 0.004, 3.2), P.dim(CYAN, 0.75), 63 - 8)
		P.pane(s, Vector3(0, 0.062, 4.8), Vector3(8.43, 0.004, 0.035), P.dim(CYAN, 0.75), 63 - 8)
	s.of("metal")
	s.block(Vector3(0, 0.04, 2.16), Vector3(4.4, 0.09, 0.66), PANEL, 0.03)
	P.pane(s, Vector3(0, 0.055, 1.822), Vector3(4.2, 0.022, 0.012), CYAN, 63 - 16)
	s.of("enamel")
	for x: float in [-6.0, -2.2, 2.2, 6.0]:                   # posts like fins, a line of light down the inner edge of each
		s.block(Vector3(x, 1.80, 2.46), Vector3(0.36, 3.6, 0.46), SHELL.lightened(0.10), 0.09)
		if near:
			P.tube(s, Vector3(x - signf(x) * 0.10, 0.25, 2.222), Vector3(x - signf(x) * 0.10, 3.2, 2.222), 0.020, PINK if absf(x) < 3.0 else VIOLET, 4)
	s.block(Vector3(0, 3.36, 2.40), Vector3(12.5, 0.42, 0.44), SHELL.lightened(0.10), 0.09)
	P.tube(s, Vector3(-6.1, 3.16, 2.175), Vector3(6.1, 3.16, 2.175), 0.026, CYAN, 4 if near else 3)
	s.of("metal")
	for x: float in [-3.7, 3.7]:
		s.box(Vector3(x, 3.42, 6.7), Vector3(0.16, 0.14, 8.2), DEEP)
	for z: float in [4.6, 7.0, 9.4]:                          # ribs within, each with a lamp along it
		s.box(Vector3(0, 3.62, z), Vector3(11.6, 0.14, 0.14), DEEP)
		if near:
			P.tube(s, Vector3(-5.4, 3.53, z), Vector3(5.4, 3.53, z), 0.028, WHITE if z < 8.0 else PINK.lightened(0.25), 4)
	_windows(s, near)
	_roof(s, P.roof(data), near)
	_front(s, near)
	P.lamplight(s, 0, [[Vector3(-4.1, 1.95, 1.4), 1.7], [Vector3(4.1, 1.95, 1.4), 1.7]], PINK, 0.75)
	P.lamplight(s, 0, [[Vector3(-2.2, 1.6, 1.7), 1.3], [Vector3(2.2, 1.6, 1.7), 1.3], [Vector3(0, 4.62, 1.5), 1.7]], PINK.lerp(AMBER, 0.5), 0.7)
	return s

## Behind each window a rack of seedlings in three trays, under lamps of the colour they like.
static func _windows(s: RefCounted, near: bool) -> void:
	for x: float in [-4.1, 4.1]:
		var at := Vector3(x, 1.98, 2.30)
		s.of("enamel")
		s.block(at + Vector3(0, 0, 0.05), Vector3(1.86, 1.46, 0.12), SHELL.lightened(0.16), 0.05)
		P.pane(s, at + Vector3(0, 0, -0.012), Vector3(1.62, 1.22, 0.01), Color(0.40, 0.08, 0.34), 63 - 16)
		for row in 3:
			var y := -0.52 + row * 0.40
			P.pane(s, at + Vector3(0, y + 0.345, -0.022), Vector3(1.56, 0.026, 0.01), PINK.lightened(0.35), 63 - 16)
			s.of("plain")
			s.box(at + Vector3(0, y, -0.03), Vector3(1.56, 0.045, 0.03), WHITE.darkened(0.25), Basis.IDENTITY, 63 - 16)
			if near:
				s.of("lit")
				for i in 13:
					var p := at + Vector3(-0.72 + 0.12 * i, y + 0.03, -0.024)
					var high := 0.13 + 0.12 * P.some(i * 7 + row * 5 + int(x))
					for side: float in [-1.0, 1.0]:
						s.tri(p, p + Vector3(side * 0.055, high * 0.55, 0), p + Vector3(side * 0.030, high, 0), Color(0.16, 0.62, 0.40).lerp(LEAF, 0.6 * P.some(i + row)), Vector3.FORWARD)
			else:
				P.pane(s, at + Vector3(0, y + 0.11, -0.024), Vector3(1.5, 0.15, 0.006), Color(0.16, 0.55, 0.38), 63 - 16)
		_hoop_flat(s, at + Vector3(0, 0, -0.022), Vector2(0.86, 0.66), 0.10, 0.018, CYAN, 3 if near else 1)
		s.of("metal")
		s.block(at + Vector3(0, -0.80, -0.06), Vector3(1.90, 0.10, 0.26), DEEP, 0.03)

## A line of light round a square with soft corners that looks to -z.
static func _hoop_flat(s: RefCounted, at: Vector3, half: Vector2, round: float, r: float, c: Color, steps := 3) -> void:
	var plan := _plan(half, round, steps)
	for i in plan.size():
		var a: Vector2 = plan[i][0]
		var b: Vector2 = plan[(i + 1) % plan.size()][0]
		P.tube(s, at + Vector3(a.x, a.y, 0), at + Vector3(b.x, b.y, 0), r, c, 4)

## Panes that drink the light by day: dark glass in frames, with a fine grid, and a line along every edge of the roof.
static func _roof(s: RefCounted, r: Dictionary, near: bool) -> void:
	var front := float(r["front"])
	var back := float(r["back"])
	for side: float in [-1.0, 1.0]:
		var up := P.roof_up(r, side)
		s.of("enamel")
		s.quad(P.on_roof(r, side, 0.0, front, 0.02), P.on_roof(r, side, 0.0, back, 0.02), P.on_roof(r, side, 1.0, back, 0.02), P.on_roof(r, side, 1.0, front, 0.02), SHELL.darkened(0.12), up)
		s.of("metal")
		for row in 3:
			for k in 5:
				var z0 := lerpf(front + 0.25, back - 0.25, k / 5.0) + 0.06
				var z1 := lerpf(front + 0.25, back - 0.25, (k + 1) / 5.0) - 0.06
				var a := 0.05 + row * 0.305
				var b := a + 0.28
				s.quad(P.on_roof(r, side, a, z0, 0.07), P.on_roof(r, side, a, z1, 0.07), P.on_roof(r, side, b, z1, 0.07), P.on_roof(r, side, b, z0, 0.07), P.aged(Color(0.10, 0.12, 0.30, 0.10), row * 5 + k, 0.25), up)
				if near:
					var was: String = s.of("lit")
					for i in range(1, 4):
						var z := lerpf(z0, z1, i / 4.0)
						s.quad(P.on_roof(r, side, a, z - 0.008, 0.075), P.on_roof(r, side, a, z + 0.008, 0.075), P.on_roof(r, side, b, z + 0.008, 0.075), P.on_roof(r, side, b, z - 0.008, 0.075), Color(0.14, 0.26, 0.55), up)
					var m := (a + b) * 0.5
					s.quad(P.on_roof(r, side, m - 0.0016, z0, 0.075), P.on_roof(r, side, m - 0.0016, z1, 0.075), P.on_roof(r, side, m + 0.0016, z1, 0.075), P.on_roof(r, side, m + 0.0016, z0, 0.075), Color(0.14, 0.26, 0.55), up)
					s.of(was)
		for z: float in [front - 0.02, back + 0.02]:
			P.tube(s, P.on_roof(r, side, 0.0, z, 0.05), P.on_roof(r, side, 1.0, z, 0.05), 0.035, PINK, 5 if near else 3)
		P.tube(s, P.on_roof(r, side, 0.0, front, 0.05), P.on_roof(r, side, 0.0, back, 0.05), 0.030, CYAN, 4 if near else 3)
	s.of("enamel")
	P.roof_under(s, r, DEEP, SHELL.darkened(0.05), 0.22)
	s.bar(Vector3(0, float(r["ridge"]) + 0.06, front - 0.03), Vector3(0, float(r["ridge"]) + 0.06, back + 0.03), 0.13, 0.13, 8, SHELL.lightened(0.05))
	s.of("metal")                                              # a mast and a dish where the chimney was
	s.bar(Vector3(3.3, 4.7, 8.7), Vector3(3.3, 6.9, 8.7), 0.09, 0.05, 8, SHELL)
	s.pipe(Vector3(3.3, 6.75, 8.60), Vector3(3.3, 6.95, 8.25), 0.06, 0.52, 14 if near else 8, SHELL.lightened(0.1), true)
	s.pipe(Vector3(3.3, 6.75, 8.60), Vector3(3.3, 6.95, 8.25), 0.07, 0.53, 14 if near else 8, PANEL)
	P.tube(s, Vector3(3.3, 6.76, 8.58), Vector3(3.3, 6.98, 8.12), 0.012, SHELL, 3)      # (it floated before the dish: #291's review)
	P.bulb(s, Vector3(3.3, 6.98, 8.12), 0.06, CYAN, 6)
	for z: float in [3.4, 5.2]:
		s.bar(Vector3(0, 6.4, z), Vector3(0, 6.80, z), 0.30, 0.26, 12 if near else 6, PANEL)
		P.halo(s, Vector3(0, 6.72, z), Vector3.UP, 0.29, 0.02, VIOLET, 12 if near else 6)

## Dark glass over the front, and on it a corncob drawn in light.
static func _front(s: RefCounted, near: bool) -> void:
	s.of("metal")
	P.gables(s, Color(0.105, 0.10, 0.20, 0.25), PANEL.darkened(0.25))
	s.of("enamel")
	for side: float in [-1.0, 1.0]:                           # frames that part the glass
		s.box(Vector3(side * 2.6, 4.28, 2.27), Vector3(0.09, 1.75, 0.05), SHELL.darkened(0.1), Basis.IDENTITY, 63 - 16 - 3)
		s.box(Vector3(side * 4.4, 3.86, 2.27), Vector3(0.09, 0.95, 0.05), SHELL.darkened(0.1), Basis.IDENTITY, 63 - 16 - 3)
	var at := Vector3(0, 4.66, 2.16)
	P.cob_of_light(s, at, 0.72, 0.030, AMBER, LEAF, -0.24, near)
	P.halo(s, at + Vector3(0, -0.02, 0.04), Vector3.BACK, 1.06, 0.032, CYAN, 32 if near else 14)

static func machine(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a pod on a dark foot that seems not to touch the ground
	_pod(s, Vector2(0.80, 0.80), 0.0, 0.16, 0.20, DEEP, 1.0, 3, false)
	_pod(s, Vector2(0.94, 0.94), 0.20, 0.86, 0.26, SHELL)
	_pod(s, Vector2(1.03, 1.03), 0.86, 0.98, 0.28, SHELL.lightened(0.14))
	_foot(s, 0, 0.8)
	_hoop(s, Vector2(0.86, 0.86), 0.18, 0.22, 0.026, CYAN, 3)
	_hoop(s, Vector2(1.035, 1.035), 0.90, 0.28, 0.016, PINK, 4)
	for side: float in [-1.0, 1.0]:                           # on either side a dark screen: how it goes, in bars, and a popcorn
		var z := side * 0.945
		var out := Vector3(0, 0, side)
		s.of("metal")
		s.box(Vector3(0, 0.55, z), Vector3(1.20, 0.42, 0.02), GLASS, Basis.IDENTITY, 63 - (32 if side > 0.0 else 16))
		for i in 7:
			P.stroke(s, Vector3(-0.50 + 0.085 * i, 0.40, z + side * 0.013), Vector3(-0.50 + 0.085 * i, 0.46 + 0.20 * P.some(i * 3 + 2), z + side * 0.013), out, 0.026, CYAN.lerp(PINK, i / 7.0), true)
		for i in 5:
			var a := i * TAU / 5.0 + 0.3
			var was: String = s.of("lit")
			s.lump(Vector3(0.34 + cos(a) * 0.075, 0.55 + sin(a) * 0.075, z + side * 0.012), Vector3(0.062, 0.062, 0.008), 9, 4, WHITE if i % 2 == 0 else AMBER.lightened(0.5))
			s.of(was)
	s.of("metal")
	s.box(Vector3(-0.945, 0.55, 0), Vector3(0.02, 0.42, 1.20), GLASS, Basis.IDENTITY, 63 - 1)
	for i in 5:
		P.stroke(s, Vector3(-0.957, 0.40 + 0.075 * i, -0.50), Vector3(-0.957, 0.40 + 0.075 * i, -0.50 + 0.95 * (0.4 + 0.6 * P.some(i * 11))), Vector3.LEFT, 0.016, CYAN if i % 2 == 0 else VIOLET, true)
	s.of("enamel")
	for x: float in [-0.90, 0.90]:                            # slender posts, lit from within
		for z: float in [-0.90, 0.90]:
			s.bar(Vector3(x * 0.985, 0.96, z * 0.985), Vector3(x * 0.985, 2.48, z * 0.985), 0.050, 0.050, 8, SHELL.lightened(0.10))
			P.tube(s, Vector3(x * 1.035, 1.02, z * 1.035), Vector3(x * 1.035, 2.42, z * 1.035), 0.016, CYAN, 4)
	# a roof like a leaf of white, thin at its rim, and over it a popcorn made of light
	_pod(s, Vector2(1.12, 1.12), 2.50, 2.58, 0.40, SHELL.lightened(0.16), 1.0, 5, false)
	_pod(s, Vector2(1.12, 1.12), 2.58, 2.76, 0.40, SHELL.lightened(0.20), 0.66, 5)
	_pod(s, Vector2(0.52, 0.52), 2.76, 2.84, 0.30, PANEL, 0.9, 5)
	s.quad(Vector3(-1.05, 2.50, -1.05), Vector3(1.05, 2.50, -1.05), Vector3(1.05, 2.50, 1.05), Vector3(-1.05, 2.50, 1.05), Color(0.62, 0.62, 0.74), Vector3.DOWN)
	_hoop(s, Vector2(1.13, 1.13), 2.54, 0.40, 0.024, PINK, 5)
	_hoop(s, Vector2(0.86, 0.86), 2.485, 0.24, 0.020, WHITE, 3)
	for i in 5:
		var a := i * TAU / 5.0
		P.bulb(s, Vector3(cos(a) * 0.13, 3.07 + 0.07 * (i % 2), sin(a) * 0.13), 0.115, WHITE if i != 2 else AMBER.lightened(0.35), 9)
	P.bulb(s, Vector3(0, 3.20, 0), 0.125, WHITE, 9)
	P.halo(s, Vector3(0, 3.05, 0), Vector3(0.25, 1, 0.1).normalized(), 0.34, 0.012, CYAN, 20)
	# the kettle floats between two rings
	s.of("metal")
	s.lump(Vector3(0, 1.90, 0), Vector3(0.35, 0.20, 0.35), 18, 9, Color(0.80, 0.80, 0.90, 0.25))
	P.halo(s, Vector3(0, 1.98, 0), Vector3.UP, 0.37, 0.020, PINK, 20)
	s.bar(Vector3(0, 2.50, 0), Vector3(0, 2.05, 0), 0.05, 0.05, 8, SHELL)
	# the trough
	s.of("enamel")
	for z: float in [-0.74, 0.74]:
		s.block(Vector3(1.24, 0.82, z), Vector3(0.54, 0.48, 0.07), SHELL, 0.03)
	s.block(Vector3(1.50, 0.82, 0), Vector3(0.07, 0.48, 1.55), SHELL.lightened(0.10), 0.03)
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.06, 1.44), DEEP)
	P.tube(s, Vector3(1.50, 1.065, -0.74), Vector3(1.50, 1.065, 0.74), 0.016, AMBER, 4)
	for z: float in [-0.74, 0.74]:
		P.tube(s, Vector3(1.0, 1.065, z), Vector3(1.50, 1.065, z), 0.016, AMBER, 4)
	P.lamplight(s, 0, [[Vector3(0, 0.12, 1.2), 0.9], [Vector3(0, 0.12, -1.2), 0.9], [Vector3(-1.2, 0.12, 0), 0.9]], CYAN, 0.7)
	return s

static func machine_glass(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		s.quad(turn * Vector3(-0.86, 1.02, 0.905), turn * Vector3(0.86, 1.02, 0.905), turn * Vector3(0.86, 2.46, 0.905), turn * Vector3(-0.86, 2.46, 0.905), Color(0.50, 0.75, 1.0, 0.09), turn * Vector3.BACK)
		s.quad(turn * Vector3(-0.30, 1.05, 0.906), turn * Vector3(-0.10, 1.05, 0.906), turn * Vector3(0.62, 2.42, 0.906), turn * Vector3(0.42, 2.42, 0.906), Color(0.75, 0.95, 1.0, 0.13), turn * Vector3.BACK)
	return s

static func stall(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	_pod(s, Vector2(1.20, 0.62), 0.0, 0.14, 0.22, DEEP, 1.0, 3, false)
	_pod(s, Vector2(1.36, 0.76), 0.16, 0.96, 0.30, SHELL)
	_pod(s, Vector2(1.48, 0.92), 0.97, 1.08, 0.34, SHELL.lightened(0.18))
	_foot(s, 0, 0.8)
	_hoop(s, Vector2(1.27, 0.68), 0.15, 0.25, 0.024, CYAN, 3)
	_hoop(s, Vector2(1.485, 0.925), 1.02, 0.34, 0.016, PINK, 4)
	for side: float in [-1.0, 1.0]:                           # what it sells, on both of its long sides: popcorn, an arrow, a coin
		var z := side * 0.765
		var out := Vector3(0, 0, side)
		s.of("metal")
		s.box(Vector3(0, 0.56, z), Vector3(1.90, 0.52, 0.02), GLASS, Basis.IDENTITY, 63 - (32 if side > 0.0 else 16))
		var was: String = s.of("lit")
		for i in 5:
			var a := i * TAU / 5.0 + 0.3
			s.lump(Vector3(-0.55 + cos(a) * 0.085, 0.56 + sin(a) * 0.085, z + side * 0.012), Vector3(0.070, 0.070, 0.008), 9, 4, WHITE if i % 2 == 0 else AMBER.lightened(0.5))
		s.of(was)
		for k in 3:
			for half: float in [-1.0, 1.0]:
				P.stroke(s, Vector3(-0.17 + 0.13 * k, 0.56 + half * 0.10, z + side * 0.013), Vector3(-0.07 + 0.13 * k, 0.56, z + side * 0.013), out, 0.016, P.dim(CYAN, 0.45 + 0.27 * k), true)
		P.halo(s, Vector3(0.58, 0.56, z + side * 0.012), out, 0.15, 0.016, AMBER, 18)
		P.stroke(s, Vector3(0.58, 0.48, z + side * 0.013), Vector3(0.58, 0.64, z + side * 0.013), out, 0.022, AMBER, true)
	s.of("enamel")
	for x: float in [-1.30, 1.30]:                            # two arms from behind carry the roof
		s.bar(Vector3(x, 1.05, 0.0), Vector3(x, 2.56, 0.0), 0.085, 0.060, 8, SHELL)
		P.tube(s, Vector3(x * 0.945, 1.12, 0.0), Vector3(x * 0.955, 2.5, 0.0), 0.016, CYAN, 4)
	var n := 12                                               # a wing of dark glass and white, bent like the roof it stands for
	var on := func(t: float, lift: float) -> Vector3: return Vector3(0, 2.94 - 0.52 * absf(t) ** 1.7 + lift, t * 1.32)
	for i in n:
		var a := i / float(n) * 2.0 - 1.0
		var b := (i + 1) / float(n) * 2.0 - 1.0
		var pa: Vector3 = on.call(a, 0.05)
		var pb: Vector3 = on.call(b, 0.05)
		var up := Vector3(0, (pb - pa).z, -(pb - pa).y).normalized()
		for part: Array in [[-1.72, -1.42, SHELL.lightened(0.15)], [-1.42, 1.42, Color(0.17, 0.15, 0.36, 0.12)], [1.42, 1.72, SHELL.lightened(0.15)]]:
			s.quad(pa + Vector3(part[0], 0, 0), pa + Vector3(part[1], 0, 0), pb + Vector3(part[1], 0, 0), pb + Vector3(part[0], 0, 0), part[2], up)
		s.quad(on.call(a, -0.03) + Vector3(-1.72, 0, 0), on.call(a, -0.03) + Vector3(1.72, 0, 0), on.call(b, -0.03) + Vector3(1.72, 0, 0), on.call(b, -0.03) + Vector3(-1.72, 0, 0), Color(0.46, 0.46, 0.60), -up)
		for x: float in [-1.72, 1.72]:
			P.tube(s, on.call(a, 0.01) + Vector3(x, 0, 0), on.call(b, 0.01) + Vector3(x, 0, 0), 0.024, PINK, 4)
	for side: float in [-1.0, 1.0]:
		P.tube(s, on.call(side, 0.01) + Vector3(-1.72, 0, 0), on.call(side, 0.01) + Vector3(1.72, 0, 0), 0.024, PINK, 4)
		P.tube(s, on.call(side * 0.62, -0.06) + Vector3(-1.3, 0, 0), on.call(side * 0.62, -0.06) + Vector3(1.3, 0, 0), 0.020, WHITE, 4)
	# the coin: a ring that stands in the air, and a plate of light in it
	P.halo(s, Vector3(0, 3.62, 0), Vector3.BACK, 0.42, 0.030, AMBER, 28)
	for side: float in [-1.0, 1.0]:
		P.halo(s, Vector3(0, 3.62, side * 0.03), Vector3.BACK, 0.30, 0.012, AMBER.lightened(0.25), 20)
		var was: String = s.of("lit")
		s.lump(Vector3(0, 3.62, side * 0.02), Vector3(0.075, 0.17, 0.02), 9, 5, AMBER)
		s.of(was)
	P.tube(s, Vector3(0, 3.0, 0), Vector3(0, 3.18, 0), 0.010, CYAN, 4)
	# on the counter: a screen that says how much, and cups
	s.of("enamel")
	s.block(Vector3(-0.82, 1.20, 0.06), Vector3(0.58, 0.24, 0.20), SHELL, 0.05)
	for side: float in [-1.0, 1.0]:
		s.of("metal")
		s.box(Vector3(-0.82, 1.21, 0.06 + side * 0.102), Vector3(0.48, 0.16, 0.006), GLASS, Basis.IDENTITY, 63 - (32 if side > 0.0 else 16))
		for k in 4:
			P.stroke(s, Vector3(-1.0 + 0.12 * k, 1.155, 0.06 + side * 0.108), Vector3(-1.0 + 0.12 * k, 1.265, 0.06 + side * 0.108), Vector3(0, 0, side), 0.030, AMBER if k < 3 else CYAN, true)
	for i in 3:
		_cup(s, Vector3(0.36 + i * 0.36, 1.08, 0.12 * (i % 2) - 0.12), 0.15, 0.34)
	return s

## Popcorn in a white cup with a line of light round it.
static func _cup(s: RefCounted, at: Vector3, wide: float, high: float) -> void:
	s.of("enamel")
	s.pipe(at, at + Vector3(0, high, 0), wide * 0.68, wide, 14, WHITE.darkened(0.06))
	P.halo(s, at + Vector3(0, high * 0.62, 0), Vector3.UP, wide * 0.90, 0.010, PINK, 14)
	s.of("plain")
	for i in 7:
		var a := i * 2.4
		var r := wide * 0.72 * sqrt(i / 7.0)
		Farm.popcorn(s, at + Vector3(cos(a) * r, high + wide * (0.36 * (1.0 - r / wide) - 0.04), sin(a) * r), wide * 0.48, 2)

# ---- what is held ------------------------------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a white staff with a line in it, and nine tines that are nothing but light
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.58), 0.022, 0.020, 14, SHELL.lightened(0.25))
	P.tube(s, Vector3(0, -0.028, 0.10), Vector3(0, 0.107, -0.56), 0.006, CYAN, 4)
	s.lump(Vector3(0, -0.12, 0.465), Vector3(0.026, 0.026, 0.030), 12, 7, DEEP)
	P.halo(s, Vector3(0, -0.114, 0.43), Vector3(0, 0.2, -1).normalized(), 0.025, 0.004, PINK, 12)
	s.of("rubber")
	s.bar(Vector3(0, -0.068, 0.215), Vector3(0, -0.040, 0.075), 0.0275, 0.0265, 14, DEEP)
	s.of("enamel")
	s.block(Vector3(0, 0.095, -0.60), Vector3(0.085, 0.060, 0.12), SHELL.lightened(0.1), 0.02)
	for side: float in [-1.0, 1.0]:                           # a wing on either side
		s.bar(Vector3(side * 0.03, 0.10, -0.62), Vector3(side * 0.30, 0.10, -0.675), 0.032, 0.014, 10, SHELL.lightened(0.2))
		s.lump(Vector3(side * 0.302, 0.10, -0.675), Vector3(0.020, 0.018, 0.018), 8, 5, PINK)
	P.tube(s, Vector3(-0.27, 0.088, -0.700), Vector3(0.27, 0.088, -0.700), 0.008, PINK, 4)
	for i in 9:
		var x := -0.272 + i * 0.068
		var c := CYAN.lerp(WHITE, 0.35 if i % 2 == 0 else 0.0)
		P.tube(s, Vector3(x, 0.095, -0.690), Vector3(x * 1.05, 0.035, -0.780), 0.0095, c, 5)
		P.tube(s, Vector3(x * 1.05, 0.035, -0.780), Vector3(x * 1.07, -0.075, -0.752), 0.0085, c, 5)
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a white turbine: its rings glow, and one sees into it from behind
	s.lump(Vector3(0, 0.02, 0.15), Vector3(0.126, 0.126, 0.200), 24, 15, SHELL.lightened(0.22))
	s.of("metal")
	s.bar(Vector3(0, 0.02, 0.115), Vector3(0, 0.02, 0.185), 0.1285, 0.1285, 24, GLASS)
	P.halo(s, Vector3(0, 0.02, 0.115), Vector3.BACK, 0.1295, 0.005, CYAN, 28)
	P.halo(s, Vector3(0, 0.02, 0.185), Vector3.BACK, 0.1295, 0.005, CYAN, 28)
	s.pipe(Vector3(0, 0.02, 0.29), Vector3(0, 0.02, 0.365), 0.098, 0.080, 22, DEEP)
	P.halo(s, Vector3(0, 0.02, 0.366), Vector3.BACK, 0.076, 0.006, PINK, 22)
	for i in 6:                                               # its blades
		var a := TAU * i / 6.0
		P.stroke(s, Vector3(cos(a) * 0.018, 0.02 + sin(a) * 0.018, 0.362), Vector3(cos(a + 0.5) * 0.066, 0.02 + sin(a + 0.5) * 0.066, 0.362), Vector3.BACK, 0.010, VIOLET.lerp(PINK, 0.5), true)
	s.of("metal")
	s.bar(Vector3(0, 0.02, 0.35), Vector3(0, 0.02, 0.368), 0.022, 0.016, 12, SHELL)
	for i in 5:                                               # a throat of rings, light between them
		var z := -0.045 - i * 0.062
		s.pipe(Vector3(0, 0.024, z), Vector3(0, 0.024, z - 0.044), 0.060 - 0.001 * i, 0.060 - 0.001 * i, 18, SHELL)
		s.pipe(Vector3(0, 0.024, z - 0.044), Vector3(0, 0.024, z - 0.062), 0.050, 0.050, 18, DEEP)
		P.halo(s, Vector3(0, 0.024, z - 0.053), Vector3.BACK, 0.052, 0.004, CYAN if i % 2 == 0 else VIOLET, 16)
	s.of("enamel")
	s.pipe(Vector3(0, 0.03, -0.35), Vector3(0, 0.03, -0.53), 0.058, 0.120, 26, SHELL.lightened(0.16))
	s.pipe(Vector3(0, 0.03, -0.53), Vector3(0, 0.03, -0.645), 0.120, 0.212, 26, SHELL.lightened(0.22))
	P.halo(s, Vector3(0, 0.03, -0.650), Vector3.BACK, 0.214, 0.009, PINK, 30)
	s.pipe(Vector3(0, 0.03, -0.648), Vector3(0, 0.03, -0.53), 0.207, 0.112, 26, DEEP, true)
	s.pipe(Vector3(0, 0.03, -0.53), Vector3(0, 0.03, -0.355), 0.112, 0.045, 26, GLASS, true)
	P.halo(s, Vector3(0, 0.03, -0.56), Vector3.BACK, 0.128, 0.006, VIOLET, 22)
	s.of("rubber")
	s.block(Vector3(0, 0.186, 0.13), Vector3(0.036, 0.030, 0.23), DEEP, 0.012)
	for z: float in [0.040, 0.220]:
		s.block(Vector3(0, 0.155, z), Vector3(0.034, 0.055, 0.030), SHELL, 0.010)
	s.block(Vector3(0, -0.125, 0.10), Vector3(0.050, 0.17, 0.070), DEEP, 0.018)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # two rails with light between them, a clear drum of popcorn on top
	s.block(Vector3(0, 0.015, 0.05), Vector3(0.112, 0.120, 0.36), SHELL.lightened(0.18), 0.030)
	s.of("metal")
	s.block(Vector3(0, 0.030, 0.05), Vector3(0.118, 0.040, 0.30), GLASS, 0.008)
	for side: float in [-1.0, 1.0]:
		P.tube(s, Vector3(side * 0.0595, 0.030, -0.08), Vector3(side * 0.0595, 0.030, 0.18), 0.006, PINK, 4)
	s.box(Vector3(0, 0.026, 0.2325), Vector3(0.072, 0.056, 0.004), GLASS, Basis.IDENTITY, 63 - 32)      # behind, what is left, as three bars
	for i in 3:
		P.pane(s, Vector3(-0.022 + 0.022 * i, 0.026, 0.235), Vector3(0.014, 0.036, 0.002), CYAN if i < 2 else AMBER, 63 - 32)
	s.of("rubber")
	s.block(Vector3(0, -0.13, 0.13), Vector3(0.056, 0.18, 0.082), DEEP, 0.020, Basis(Vector3.RIGHT, 0.25))
	s.of("metal")
	s.bar(Vector3(0, -0.050, 0.03), Vector3(0, -0.100, 0.045), 0.010, 0.010, 6, PINK)
	s.bar(Vector3(0, -0.048, -0.03), Vector3(0, -0.120, 0.0), 0.008, 0.008, 6, SHELL)
	s.bar(Vector3(0, -0.120, 0.0), Vector3(0, -0.125, 0.09), 0.008, 0.008, 6, SHELL)
	s.bar(Vector3(0, 0.03, -0.12), Vector3(0, 0.03, -0.46), 0.022, 0.022, 12, DEEP)
	s.of("enamel")
	for side: float in [-1.0, 1.0]:                           # the rails
		s.block(Vector3(side * 0.042, 0.03, -0.32), Vector3(0.024, 0.072, 0.42), SHELL.lightened(0.10), 0.010)
	for i in 5:
		P.halo(s, Vector3(0, 0.03, -0.165 - i * 0.072), Vector3.BACK, 0.030, 0.007, PINK.lerp(CYAN, i / 4.0), 14)
	s.pipe(Vector3(0, 0.03, -0.49), Vector3(0, 0.03, -0.545), 0.066, 0.092, 24, SHELL.lightened(0.2))
	s.pipe(Vector3(0, 0.03, -0.545), Vector3(0, 0.03, -0.49), 0.087, 0.055, 24, DEEP, true)
	P.halo(s, Vector3(0, 0.03, -0.547), Vector3.BACK, 0.090, 0.006, CYAN, 24)
	s.of("enamel")                                            # the drum
	s.bar(Vector3(0, 0.078, 0.03), Vector3(0, 0.100, 0.03), 0.080, 0.092, 20, SHELL)
	P.halo(s, Vector3(0, 0.103, 0.03), Vector3.UP, 0.092, 0.006, AMBER, 22)
	for i in 6:
		var a := TAU * i / 6.0
		s.pipe(Vector3(cos(a) * 0.098, 0.10, 0.03 + sin(a) * 0.098), Vector3(cos(a) * 0.104, 0.232, 0.03 + sin(a) * 0.104), 0.006, 0.006, 5, SHELL)
	P.halo(s, Vector3(0, 0.234, 0.03), Vector3.UP, 0.105, 0.006, PINK, 22)
	for k in 3:
		for i in 7:
			var a := i * TAU / 7.0 + k * 0.5
			Farm.popcorn(s, Vector3(cos(a) * 0.060, 0.128 + 0.046 * k, 0.03 + sin(a) * 0.060), 0.042, 2)
	Farm.popcorn(s, Vector3(0, 0.262, 0.03), 0.055, 3)
	s.of("metal")                                             # the wire on its right, to the end that burns (fuse.gd)
	s.bar(Vector3(0.050, 0.020, 0.120), Vector3(0.082, 0.020, 0.120), 0.022, 0.018, 10, DEEP)
	var was := Vector3(0.080, 0.020, 0.120)
	for i in 7:
		var p := Vector3(0.080, 0.020, 0.120).bezier_interpolate(Vector3(0.140, 0.018, 0.125), Vector3(0.172, 0.030, 0.118), Fuse.END, (i + 1) / 7.0)
		s.pipe(was, p, 0.0085, 0.0085, 6, SHELL if i % 2 == 0 else DEEP)
		was = p
	return s

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a white tube cut open along its sides; one sees the light that waits in it
	s.pipe(Vector3(0, 0.08, 0.46), Vector3(0, 0.08, -0.40), 0.113, 0.113, 28, SHELL.lightened(0.16))
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.465), 0.104, 0.104, 28, DEEP.darkened(0.25), true)
	for z: float in [0.468, -0.352]:
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.050), 0.126, 0.126, 28, DEEP)
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z + 0.001), 0.126, 0.104, 28, DEEP)
	P.halo(s, Vector3(0, 0.08, 0.471), Vector3.BACK, 0.115, 0.007, PINK, 30)
	P.halo(s, Vector3(0, 0.08, -0.404), Vector3.BACK, 0.115, 0.007, CYAN, 30)
	for k in 3:                                               # and three rings within: it is loaded
		P.halo(s, Vector3(0, 0.08, 0.34 - 0.16 * k), Vector3.BACK, 0.102, 0.004, P.dim(PINK, 0.9 - 0.22 * k), 24)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var out := Vector3(cos(a), sin(a), 0)
		s.of("metal")
		s.block(Vector3(0, 0.08, 0.03) + out * 0.112, Vector3(0.050, 0.016, 0.42), GLASS, 0.006, Basis(Vector3.BACK, a - PI * 0.5))
		P.tube(s, Vector3(0, 0.08, -0.14) + out * 0.121, Vector3(0, 0.08, 0.20) + out * 0.121, 0.006, CYAN, 4)
	s.of("enamel")
	for i in 3:                                               # fins behind
		var a := TAU * i / 3.0 + PI * 0.5
		var out := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-sin(a), cos(a), 0)
		for f: float in [-1.0, 1.0]:
			s.quad(Vector3(0, 0.08, 0.26) + out * 0.112 + side * 0.008 * f, Vector3(0, 0.08, 0.46) + out * 0.112 + side * 0.008 * f, Vector3(0, 0.08, 0.47) + out * 0.170 + side * 0.004 * f, Vector3(0, 0.08, 0.40) + out * 0.170 + side * 0.004 * f, SHELL, side * f)
	s.of("rubber")
	s.block(Vector3(0, -0.12, 0.22), Vector3(0.048, 0.25, 0.070), DEEP, 0.018)
	s.block(Vector3(0, -0.09, -0.12), Vector3(0.046, 0.19, 0.060), DEEP, 0.016)
	s.of("metal")
	s.block(Vector3(0, 0.222, -0.06), Vector3(0.028, 0.050, 0.12), SHELL, 0.010)
	_hoop_flat(s, Vector3(0, 0.285, -0.06), Vector2(0.036, 0.030), 0.012, 0.004, AMBER, 2)
	s.of("cob")
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 14, 11, Color(1.0, 0.76, 0.26, 0.5))
	P.halo(s, Vector3(0, 0.08, -0.45), Vector3.BACK, 0.084, 0.005, AMBER, 20)
	s.of("lit")
	for i in 6:
		var a := TAU * i / 6.0
		s.leaf(Vector3(cos(a) * 0.075, 0.08 + sin(a) * 0.075, -0.36), Vector3(cos(a), sin(a), -0.9).normalized(), 0.13, 0.050, 0.0, 0.0, 2, Color(0.10, 0.45, 0.32), LEAF)
	return s

# ---- who works ---------------------------------------------------------------------------------------------------------------

static func robot_hull(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	_pod(s, Vector2(0.25, 0.37), 0.17, 0.30, 0.13, SHELL.lightened(0.12), 1.04, 4, false)
	_pod(s, Vector2(0.26, 0.385), 0.30, 0.37, 0.135, SHELL.lightened(0.20), 0.90, 4)
	_pod(s, Vector2(0.21, 0.32), 0.13, 0.18, 0.10, DEEP, 1.0, 3, false)
	_hoop(s, Vector2(0.262, 0.387), 0.300, 0.135, 0.009, CYAN, 4)
	for side: float in [-1.0, 1.0]:
		s.of("metal")
		s.block(Vector3(side * 0.27, 0.21, -0.40), Vector3(0.032, 0.06, 0.17), DEEP, 0.012, Basis(Vector3.RIGHT, 0.35))
		P.pane(s, Vector3(side * 0.13, 0.245, -0.374), Vector3(0.075, 0.022, 0.012), WHITE, 63 - 16)      # its lamps
		P.pane(s, Vector3(side * 0.15, 0.245, 0.373), Vector3(0.075, 0.018, 0.012), PINK, 63 - 32)
	return s

static func robot_crate(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	var c := Vector3(0, 0.45, 0.24)
	s.of("metal")
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), DEEP)
	for side: float in [-1.0, 1.0]:                           # walls of dark glass in a white frame, lit along the rim
		s.box(c + Vector3(side * 0.232, 0.01, 0), Vector3(0.010, 0.18, 0.38), Color(0.16, 0.18, 0.36, 0.15))
		s.box(c + Vector3(0, 0.01, side * 0.187), Vector3(0.45, 0.18, 0.010), Color(0.16, 0.18, 0.36, 0.15))
		P.tube(s, c + Vector3(side * 0.236, 0.135, -0.19), c + Vector3(side * 0.236, 0.135, 0.19), 0.010, AMBER, 4)
		P.tube(s, c + Vector3(-0.236, 0.135, side * 0.19), c + Vector3(0.236, 0.135, side * 0.19), 0.010, AMBER, 4)
	s.of("enamel")
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			s.bar(c + Vector3(x * 0.232, -0.10, z * 0.187), c + Vector3(x * 0.232, 0.13, z * 0.187), 0.020, 0.020, 6, SHELL.lightened(0.15))
	return s

## A head like a drop: white, and before it a visor of black glass with the eyes in it.
static func robot_head(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	s.bar(Vector3(0, 0.34, -0.10), Vector3(0, 0.46, -0.10), 0.050, 0.042, 12, DEEP)
	P.halo(s, Vector3(0, 0.385, -0.10), Vector3.UP, 0.062, 0.007, CYAN, 14)
	s.of("enamel")
	s.lump(Vector3(0, 0.55, -0.09), Vector3(0.235, 0.175, 0.190), 22, 14, SHELL.lightened(0.24))
	s.of("metal")
	s.lump(Vector3(0, 0.540, -0.150), Vector3(0.198, 0.112, 0.148), 20, 12, Color(0.05, 0.05, 0.12, 0.05))
	s.of("enamel")
	for side: float in [-1.0, 1.0]:                           # ears that stand up like two blades, lit at the edge
		s.bar(Vector3(side * 0.205, 0.56, -0.08), Vector3(side * 0.255, 0.56, -0.08), 0.055, 0.045, 14, PANEL)
		P.halo(s, Vector3(side * 0.256, 0.56, -0.08), Vector3(side, 0, 0), 0.040, 0.006, PINK, 14)
		s.block(Vector3(side * 0.245, 0.665, -0.05), Vector3(0.014, 0.17, 0.055), SHELL.lightened(0.1), 0.006, Basis(Vector3.BACK, -side * 0.18))
	s.pipe(Vector3(0, 0.71, -0.08), Vector3(0, 0.87, -0.06), 0.009, 0.007, 5, SHELL)
	return s

static func robot_eyes(_usual: Callable, of: Array) -> RefCounted:
	var s := _new()
	var plain: bool = not of.is_empty() and of[0]
	s.of("lit")
	for side: float in [-1.0, 1.0]:
		var at := Robot.EYES + Vector3(side * 0.078, 0.022, -0.026)
		s.lump(at, Vector3(0.034, 0.050, 0.020), 6 if plain else 14, 4 if plain else 8, CYAN)
		if not plain:
			s.lump(at + Vector3(0.010, 0.020, -0.016), Vector3(0.011, 0.013, 0.007), 6, 4, WHITE)
	return s

static func robot_lids(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for side: float in [-1.0, 1.0]:
		var was := Vector3.ZERO
		for i in 6:
			var t := i / 5.0 * 2.0 - 1.0
			var p := Robot.EYES + Vector3(side * 0.078 + t * 0.042, 0.034 - 0.026 * t * t, -0.038 + 0.010 * t * t)
			if i > 0:
				P.tube(s, was, p, 0.0075, CYAN, 4)
			was = p
	return s

static func robot_wheel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("rubber")
	s.bar(Vector3(-0.045, 0, 0), Vector3(0.045, 0, 0), Robot.WHEEL, Robot.WHEEL, 20, DEEP)
	for side: float in [-1.0, 1.0]:
		s.pipe(Vector3(side * 0.045, 0, 0), Vector3(side * 0.058, 0, 0), Robot.WHEEL, Robot.WHEEL - 0.020, 20, DEEP.lightened(0.06))
		s.of("enamel")
		s.bar(Vector3(side * 0.045, 0, 0), Vector3(side * 0.060, 0, 0), 0.095, 0.088, 16, SHELL)
		P.halo(s, Vector3(side * 0.060, 0, 0), Vector3(side, 0, 0), 0.076, 0.006, CYAN, 16)
		for i in 3:
			var turn := Basis(Vector3.RIGHT, TAU * i / 3.0)
			s.of("metal")
			s.box(Vector3(side * 0.062, 0, 0) + turn * Vector3(0, 0.038, 0), Vector3(0.008, 0.062, 0.018), DEEP, turn)
		s.of("rubber")
	return s

static func robot_reel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	s.bar(Vector3(-0.27, 0, 0), Vector3(0.27, 0, 0), 0.030, 0.030, 10, SHELL)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.250, 0, 0), Vector3(side * 0.258, 0, 0), 0.105, 0.105, 16, DEEP)
		P.halo(s, Vector3(side * 0.260, 0, 0), Vector3(side, 0, 0), 0.090, 0.006, PINK, 14)
	for i in 5:                                               # what cuts is light
		var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
		s.box(turn * Vector3(0, 0.070, 0), Vector3(0.50, 0.070, 0.012), SHELL.darkened(0.1), turn)
		P.tube(s, turn * Vector3(-0.25, 0.118, 0.004), turn * Vector3(0.25, 0.118, 0.004), 0.010, PINK.lightened(0.2), 4)
	return s

static func robot_shed(_usual: Callable, of: Array) -> RefCounted:
	var half: Vector2 = of[0]
	var s := _new()
	var tall := Robot.SHED_TALL
	s.of("enamel")
	s.box(Vector3(0, 0.02, 0), Vector3(half.x * 2.0, 0.05, half.y * 2.0), DEEP, Basis.IDENTITY, Shapes.BOTTOM)
	var n := 14                                               # an arch: white without, dark within, a line of light round its mouth
	var on := func(t: float, r: float) -> Vector3: return Vector3(cos(PI * t) * (half.x + r), maxf(0.0, sin(PI * t)) * (tall + 0.52 + r), 0)
	for i in n:
		var a := i / float(n)
		var b := (i + 1) / float(n)
		var out := Vector3(cos(PI * (a + b) * 0.5), sin(PI * (a + b) * 0.5), 0)
		var z0 := Vector3(0, 0, -half.y - 0.12)
		var z1 := Vector3(0, 0, half.y + 0.05)
		s.quad(on.call(a, 0.05) + z0, on.call(b, 0.05) + z0, on.call(b, 0.05) + z1, on.call(a, 0.05) + z1, SHELL.lightened(0.14) if i % 7 != 3 else PANEL, out)
		s.quad(on.call(a, -0.03) + z0, on.call(b, -0.03) + z0, on.call(b, -0.03) + z1, on.call(a, -0.03) + z1, PANEL.darkened(0.25), -out)
		s.quad(on.call(a, -0.03) + z0, on.call(b, -0.03) + z0, on.call(b, 0.05) + z0, on.call(a, 0.05) + z0, SHELL, Vector3.FORWARD)
		P.tube(s, on.call(a, -0.04) + z0, on.call(b, -0.04) + z0, 0.018, CYAN, 4)
		for f: float in [-1.0, 1.0]:
			s.tri(on.call(a, 0.05) + z1 + Vector3(0, 0, 0.01 * f), on.call(b, 0.05) + z1 + Vector3(0, 0, 0.01 * f), Vector3(0, 0, half.y + 0.05 + 0.01 * f), (SHELL if f > 0.0 else PANEL.darkened(0.1)), Vector3(0, 0, f))
	for x: float in [-0.3, 0.3]:                              # two lines in the floor to drive between, and a socket for the night
		P.pane(s, Vector3(x, 0.047, 0), Vector3(0.025, 0.004, half.y * 1.8), AMBER, 63 - 8)
	P.halo(s, Vector3(0, 0.62, half.y), Vector3.FORWARD, 0.13, 0.014, PINK, 16)
	return s

static func porter_body(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a drop that stands on two wheels, with a heart of light
	s.lump(Vector3(0, 0.33, 0.02), Vector3(0.212, 0.205, 0.200), 24, 15, SHELL.lightened(0.24))
	s.of("metal")
	s.lump(Vector3(0, 0.325, -0.100), Vector3(0.125, 0.125, 0.108), 18, 12, Color(0.05, 0.05, 0.12, 0.05))
	var was: String = s.of("lit")
	for side: float in [-1.0, 1.0]:                           # a heart: two lumps and a point
		s.lump(Vector3(side * 0.022, 0.345, -0.206), Vector3(0.027, 0.027, 0.006), 9, 4, PINK)
	s.tri(Vector3(-0.047, 0.336, -0.210), Vector3(0.047, 0.336, -0.210), Vector3(0, 0.282, -0.205), PINK, Vector3.FORWARD)
	s.of(was)
	s.of("metal")
	s.bar(Vector3(-0.20, Porter.WHEEL, 0.03), Vector3(0.20, Porter.WHEEL, 0.03), 0.035, 0.035, 12, DEEP)
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 10, 7, DEEP)
	s.pipe(Vector3(0, 0.10, 0.19), Vector3(0, 0.22, 0.12), 0.022, 0.030, 6, DEEP)
	P.halo(s, Vector3(0, 0.455, 0.02), Vector3.UP, 0.162, 0.008, PINK, 22)
	for side: float in [-1.0, 1.0]:
		s.of("enamel")
		s.lump(Vector3(side * 0.215, 0.40, 0.0), Vector3(0.030, 0.060, 0.052), 12, 8, PANEL)
	return s

static func porter_top(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.lump(Vector3(0, 0.64, 0.0), Vector3(0.205, 0.145, 0.170), 24, 15, SHELL.lightened(0.24))
	s.of("metal")
	s.lump(Vector3(0, 0.632, -0.070), Vector3(0.170, 0.090, 0.116), 20, 12, Color(0.05, 0.05, 0.12, 0.05))
	for side: float in [-1.0, 1.0]:
		s.of("enamel")
		s.bar(Vector3(side * 0.185, 0.65, 0.0), Vector3(side * 0.226, 0.65, 0.0), 0.040, 0.034, 14, PANEL)
		P.halo(s, Vector3(side * 0.227, 0.65, 0.0), Vector3(side, 0, 0), 0.030, 0.005, CYAN, 12)
	s.of("enamel")                                            # a clear bucket is hard to see: a white one, with two rings
	s.pipe(Vector3(0, 0.775, 0), Vector3(0, Porter.RIM, 0), 0.150, 0.203, 24, SHELL.lightened(0.30))
	s.pipe(Vector3(0, Porter.RIM, 0), Vector3(0, 0.775, 0), 0.194, 0.142, 24, PANEL, true)
	s.bar(Vector3(0, 0.775, 0), Vector3(0, 0.79, 0), 0.150, 0.150, 20, PANEL)
	P.halo(s, Vector3(0, Porter.RIM, 0), Vector3.UP, 0.199, 0.011, PINK, 26)
	P.halo(s, Vector3(0, 0.875, 0), Vector3.UP, 0.172, 0.007, AMBER, 24)
	return s

static func porter_wheels(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for side: float in [-1.0, 1.0]:
		s.of("rubber")
		s.bar(Vector3(side * 0.243, 0, 0), Vector3(side * 0.292, 0, 0), Porter.WHEEL, Porter.WHEEL, 24, DEEP)
		s.of("enamel")
		s.bar(Vector3(side * 0.292, 0, 0), Vector3(side * 0.304, 0, 0), 0.125, 0.118, 20, SHELL.lightened(0.1))
		P.halo(s, Vector3(side * 0.305, 0, 0), Vector3(side, 0, 0), 0.105, 0.007, PINK, 20)
		for i in 3:
			var turn := Basis(Vector3.RIGHT, TAU * i / 3.0)
			s.of("metal")
			s.box(Vector3(side * 0.306, 0, 0) + turn * Vector3(0, 0.050, 0), Vector3(0.008, 0.085, 0.024), DEEP, turn)
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

## A tree that was drawn before it grew: a pale stem with light in it, and crowns like cut stones, a few of whose corners glow.
static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.0, int(of[0]) if not of.is_empty() else 0)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.75, int(of[0]) if not of.is_empty() else 0)

static func _tree(big: float, level: int) -> RefCounted:
	var s := _new()
	s.of("bark")
	var stem := Color(0.42, 0.40, 0.56, 0.7)
	var sides: int = [8, 6, 5][level]
	s.pipe(Vector3(0, -0.4, 0), Vector3(0, 0.70, 0) * big, 0.42 * big, 0.22 * big, sides, stem.darkened(0.15))
	s.pipe(Vector3(0, 0.70, 0) * big, Vector3(0, 2.75, 0) * big, 0.22 * big, 0.17 * big, sides, stem)
	if level < 2:
		for k in 3:                                            # veins
			var a := TAU * k / 3.0 + 0.4
			var way := Vector3(cos(a), 0, sin(a))
			P.tube(s, (way * 0.25 + Vector3(0, 0.65, 0)) * big, (way * 0.185 + Vector3(0, 2.7, 0)) * big, 0.018 * big, CYAN, 3)
	var from: int = s.corners()
	s.of("leaves")
	var leaf := Color(0.10, 0.34, 0.38, 0.75)
	var crown := [[Vector3(0.0, 3.95, 0.0), Vector3(1.95, 1.35, 1.90), 0], [Vector3(1.25, 3.25, 0.65), Vector3(1.05, 0.72, 1.05), 1], [Vector3(-1.20, 3.30, -0.70), Vector3(1.10, 0.76, 1.05), 2], [Vector3(-0.30, 5.05, 0.25), Vector3(1.05, 0.66, 1.05), 1]]
	for c: Array in crown if level < 2 else crown.slice(0, 1):
		var size: Vector3 = (c[1] as Vector3) * (1.0 if level < 2 else 1.18)
		s.knob(c[0] * big, size * big, [8, 7, 6][level], [5, 4, 4][level], [leaf, leaf.lightened(0.10), leaf.darkened(0.08)][c[2]], 0.12, int(c[2]) + 2, 1.0)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color:
		var high := clampf((p.y / big - 2.5) / 3.2, 0.0, 1.0)
		return Color(lerpf(c.r, VIOLET.r * 0.62, high * 0.75), lerpf(c.g, VIOLET.g * 0.62, high * 0.55), lerpf(c.b, VIOLET.b * 0.62, high * 0.75), c.a) * Color(1, 1, 1, 1) if out.y > -0.2 else P.dim(c, 0.6))
	if level < 2:
		for i in (22 if level == 0 else 5):                    # fruit that glows
			var a := i * 2.39996
			var up := lerpf(-0.35, 0.8, i / (22.0 if level == 0 else 5.0))
			var way := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
			P.bulb(s, (Vector3(0, 3.95, 0) + way * Vector3(1.70, 1.18, 1.66)) * big, 0.050 * big, PINK if i % 3 == 0 else AMBER.lightened(0.1), 5)
	return s

static func pine(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 1.8, 0), 0.26, 0.16, [8, 6, 4][level], Color(0.40, 0.38, 0.54, 0.7))
	s.of("needles")
	var tiers := 5 if level < 2 else 3
	for i in tiers:                                           # cones, each with its rim lit
		var t := i / float(tiers)
		var low := lerpf(1.05, 5.9, t)
		var wide := lerpf(1.72, 0.55, t)
		var tall := 6.0 / tiers + 0.55
		var sides: int = [8, 6, 5][level]
		var c := Color(0.09, 0.36, 0.42, 0.75).lerp(Color(0.26, 0.26, 0.56, 0.75), t)
		for k in sides:
			var a := TAU * k / sides + i * 0.3
			var b := TAU * (k + 1) / sides + i * 0.3
			var p := Vector3(cos(a) * wide, low, sin(a) * wide)
			var q := Vector3(cos(b) * wide, low, sin(b) * wide)
			var peak := Vector3(0, minf(low + tall, 7.25), 0)
			var out := (q - p).cross(peak - p).normalized()
			if out.y < 0.0:
				out = -out
			s.tri(p, q, peak, P.aged(c, i * 7 + k, 0.2), out)
			s.tri(p, q, Vector3(0, low + 0.15, 0), P.dim(c, 0.45), Vector3.DOWN)
			if level < 2:
				P.tube(s, p, q, 0.022, CYAN if i % 2 == 0 else VIOLET, 3)
	P.bulb(s, Vector3(0, 6.84, 0), 0.09, WHITE, 6 if level == 0 else 4)
	return s

static func palm(usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s: RefCounted = usual.call()
	s.as_is = true
	var names: Array = (Shapes.looks()["matters"] as Dictionary).keys()
	var bark := names.find("bark")
	for i in s.corners():
		var c: Color = s._colour[i]
		s._colour[i] = Color(0.42, 0.40, 0.56, 0.7).darkened(0.25 * (1.0 - c.get_luminance())) if int(s._which[i].x) == bark else Color(0.06, 0.30, 0.36, 0.8).lerp(Color(0.24, 0.78, 0.74, 0.8), clampf(c.get_luminance() * 1.5 - 0.35, 0.0, 1.0))
	if level < 2:
		var top := Vector3(0.20 * 5.0 - 0.03 * 12.5, 1.05 * 5.0, 0)
		for i in 5:
			P.bulb(s, top + Vector3(cos(i * 1.26) * 0.20, -0.16, sin(i * 1.26) * 0.20), 0.11, PINK if i % 2 == 0 else AMBER, 6)
	return s

## Dark glass that was poured and broke; light stands in its cracks.
static func boulder(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("stone")
	s.knob(Vector3(0, 0.50, 0), Vector3(1.24, 1.26, 1.14), [9, 7, 6][level], [6, 5, 4][level], Color(0.30, 0.28, 0.44, 0.45), 0.24, 4, 1.0, Basis(Vector3.UP, 0.4))
	if level < 2:
		s.knob(Vector3(0.70, 0.16, 0.52), Vector3(0.66, 0.60, 0.62), 7, 4, Color(0.36, 0.33, 0.52, 0.45), 0.26, 7, 1.0, Basis(Vector3.UP, 1.1))
	if level == 0:
		for i in 6:
			var c := Marks.chip(i)
			s.knob(c[0], c[1], 5, 3, Color(0.34, 0.32, 0.48, 0.45), 0.25, i, 1.0)
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, 0.62 + 0.40 * smoothstep(-0.1, 1.1, p.y)).lerp(Color(0.10, 0.62, 0.66, c.a), 0.35 * smoothstep(0.6, 0.95, out.y)))
	if level < 2:
		for k: Array in [[Vector3(-0.96, 0.10, -0.72), Vector3(-0.80, 0.62, -0.84)], [Vector3(-0.80, 0.62, -0.84), Vector3(-0.36, 1.12, -0.90)], [Vector3(0.55, 0.05, -1.10), Vector3(0.72, 0.60, -0.86)]]:
			P.tube(s, k[0], k[1], 0.030, PINK, 4)
	return s

## A slender mast with three long blades. What is solid is its foot: a tank as wide as the rules have it.
static func windmill(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [26, 14, 8][level]
	s.of("enamel")
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 0.5, 0), 2.28, 2.20, round, DEEP)
	s.bar(Vector3(0, 0.5, 0), Vector3(0, 1.7, 0), 2.08, 1.90, round, SHELL)
	s.bar(Vector3(0, 1.7, 0), Vector3(0, 2.3, 0), 1.90, 0.62, round, SHELL.lightened(0.08))
	s.bar(Vector3(0, 2.2, 0), Vector3(0, 6.9, 0), 0.62, 0.34, round, SHELL, SHELL.lightened(0.12))
	s.lump(Vector3(0, Marks.AXLE.y, 0.55), Vector3(0.55, 0.52, 1.55), round, [12, 8, 4][level], SHELL.lightened(0.15))
	P.halo(s, Vector3(0, 0.52, 0), Vector3.UP, 2.14, 0.04, CYAN, [36, 18, 8][level])
	P.halo(s, Vector3(0, 2.32, 0), Vector3.UP, 0.66, 0.03, PINK, [22, 12, 5][level])
	if level < 2:
		for k in 4:
			var a := TAU * k / 4.0 + 0.4
			P.tube(s, Vector3(cos(a) * 0.60, 2.5, sin(a) * 0.60), Vector3(cos(a) * 0.36, 6.6, sin(a) * 0.36), 0.022, VIOLET, 3)
		for k in 12:                                          # in the foot, windows with seedlings behind them
			var a := TAU * k / 12.0
			var out := Vector3(cos(a), 0, sin(a))
			s.of("lit")
			s.box(out * 2.01 + Vector3(0, 1.10, 0), Vector3(0.62, 0.42, 0.05), Color(0.45, 0.09, 0.38), Basis(Vector3.UP, -a + PI * 0.5))
			s.box(out * 2.03 + Vector3(0, 1.00, 0), Vector3(0.52, 0.12, 0.05), Color(0.18, 0.62, 0.42), Basis(Vector3.UP, -a + PI * 0.5))
	P.bulb(s, Vector3(0, 7.72, -0.3), 0.10, PINK, [8, 6, 4][level])
	return s

static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for i in 3:
		var turn := Basis(Vector3.BACK, TAU * i / 3.0)
		s.of("enamel")
		var steps := 5
		for k in steps:                                       # a blade that is wide by the hub, and thin at its tip
			var a := k / float(steps)
			var b := (k + 1) / float(steps)
			var y0 := lerpf(0.25, Marks.ARM, a)
			var y1 := lerpf(0.25, Marks.ARM, b)
			var w0 := lerpf(0.42, 0.10, a) * (0.55 if k == 0 else 1.0)
			var w1 := lerpf(0.42, 0.10, b)
			for f: float in [-1.0, 1.0]:
				s.quad(turn * Vector3(-0.08, y0, 0.03 * f), turn * Vector3(w0, y0, 0.03 * f + 0.10 * (1.0 - a)), turn * Vector3(w1, y1, 0.03 * f + 0.10 * (1.0 - b)), turn * Vector3(-0.08, y1, 0.03 * f), SHELL.lightened(0.25), Vector3(0, 0, f))
		P.tube(s, turn * Vector3(-0.09, 0.4, 0), turn * Vector3(-0.09, Marks.ARM, 0), 0.030, CYAN if i > 0 else PINK, 4)
	s.of("enamel")
	s.lump(Vector3(0, 0, 0.10), Vector3(0.36, 0.36, 0.40), 14, 9, SHELL.lightened(0.1))
	P.halo(s, Vector3(0, 0, 0.12), Vector3.BACK, 0.37, 0.022, PINK, 18)
	return s

## A tower that sends: a needle in rings of light. It is seen from every field, as the lighthouse is.
static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [24, 14, 8][level]
	s.of("enamel")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 0.7, 0), 2.36, 2.24, round, DEEP)
	s.bar(Vector3(0, 0.7, 0), Vector3(0, 3.2, 0), 2.05, 1.30, round, SHELL.darkened(0.06), SHELL)
	s.bar(Vector3(0, 3.2, 0), Vector3(0, 10.9, 0), 1.30, 0.92, round, SHELL, SHELL.lightened(0.12))
	s.of("metal")
	for i in 3:                                               # bands of dark glass
		var y := 4.2 + i * 2.1
		s.bar(Vector3(0, y, 0), Vector3(0, y + 1.1, 0), lerpf(1.30, 0.92, (y - 3.2) / 7.7) + 0.015, lerpf(1.30, 0.92, (y - 2.1) / 7.7) + 0.015, round, GLASS)
		if level < 2:
			P.halo(s, Vector3(0, y, 0), Vector3.UP, lerpf(1.30, 0.92, (y - 3.2) / 7.7) + 0.03, 0.035, CYAN, [28, 14][level])
	P.halo(s, Vector3(0, 0.72, 0), Vector3.UP, 2.12, 0.045, PINK, [34, 16, 7][level])
	s.of("enamel")
	s.bar(Vector3(0, 10.9, 0), Vector3(0, 11.25, 0), 0.95, 1.72, round, SHELL.lightened(0.08))
	s.bar(Vector3(0, 11.25, 0), Vector3(0, 11.40, 0), 1.72, 1.66, round, SHELL.lightened(0.18))
	P.halo(s, Vector3(0, 11.33, 0), Vector3.UP, 1.71, 0.035, PINK, [30, 16, 7][level])
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.4, 0), Vector3(0, 12.9, 0), 0.78, 0.70, round, Color(0.55, 0.98, 1.0))
	s.of(was)
	s.of("enamel")
	s.bar(Vector3(0, 12.9, 0), Vector3(0, 13.2, 0), 1.10, 0.86, round, SHELL.lightened(0.18))
	s.bar(Vector3(0, 13.2, 0), Vector3(0, 14.6, 0), 0.30, 0.04, 8, SHELL)
	for k in 3 if level < 2 else 1:                           # and three rings about the needle
		P.halo(s, Vector3(0, 13.45 + 0.34 * k, 0), Vector3.UP, 0.62 - 0.17 * k, 0.025, [CYAN, VIOLET, PINK][k], [22, 12, 8][level])
	return s

## Posts of white, and between them two lines of light: one sees through, and knows not to go.
static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := _new()
	s.of("enamel")
	s.block(Vector3(0, 0.66, 0), Vector3(0.13, 1.34, 0.13), SHELL, 0.03)
	P.pane(s, Vector3(0, 1.20, 0), Vector3(0.14, 0.05, 0.14), CYAN)
	for y: float in [0.50, 1.02]:
		P.tube(s, Vector3(0, y, 0), Vector3(long, y, 0), 0.018, PINK if y > 0.8 else VIOLET, 3)
	return s

## A city behind the fields: three rows of towers, each paler than the one before it, with windows, and a sun that has set into bars.
static func horizon(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var Sky := preload("res://src/view/sky.gd")
	for row in 3:
		var near: float = [0.978, 0.975, 0.972][row]
		var c: Color = [Color(0.36, 0.17, 0.46), Color(0.22, 0.12, 0.36), Color(0.12, 0.08, 0.24)][row]
		var a := row * 0.13
		var i := 0
		while a < TAU + row * 0.13 - 0.02:
			var k := i * 3 + row * 101
			var wide := 0.018 + 0.034 * P.some(k)
			var cluster := 0.5 + 0.5 * sin(a * 3.0 + row * 1.3)      # (it stands closer in three places, and is open between)
			var high: float = (0.018 + 0.085 * P.some(k + 1) * cluster) * [1.25, 1.0, 0.70][row]
			if P.some(k + 2) < 0.28 + 0.60 * cluster:
				Sky.board(s, a, a + wide, -0.01, high, c, near, 0.25)
				if P.some(k + 5) > 0.55 and high > 0.03:              # a needle on it
					Sky.board(s, a + wide * 0.46, a + wide * 0.54, high - 0.001, high + 0.022, c, near, 0.0)
				if row > 0:
					for w in roundi(wide * 90.0):
						for f in roundi(high * 60.0):
							if P.some(k * 7 + w * 13 + f * 5) > 0.80:      # (one window in five: the city is seen from everywhere, and each is two triangles)
								var x := a + wide * (0.14 + 0.72 * (w + 0.5) / maxf(1.0, roundi(wide * 90.0)))
								var y: float = high * (0.16 + 0.76 * (f + 0.5) / maxf(1.0, roundi(high * 60.0)))
								var lit: Color = [CYAN, PINK, AMBER, VIOLET][int(P.some(k + w * 3 + f) * 3.99)]
								Sky.board(s, x, x + 0.0034, y, y + 0.0030, c.lerp(lit, 0.75), near - 0.001, 0.0)
			a += wide + 0.008 + 0.03 * P.some(k + 3)
			i += 1
	return s
