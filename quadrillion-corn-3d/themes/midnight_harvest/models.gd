extends RefCounted
## Midnight Harvest (#291): the same farm as a small works that runs at night. Sheets of iron on frames, rust below, worn boards where hands are, lamps behind
## wire, and round dials that say how things stand. Everything stands where it stood and is as large as it was; no picture or model from anywhere.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const IRON := Color(0.33, 0.35, 0.33, 0.62)            # (the last number: 1 has no shine)
const STEEL := Color(0.50, 0.51, 0.47, 0.45)
const DARK := Color(0.15, 0.165, 0.16, 0.7)
const SHEET := Color(0.35, 0.385, 0.35, 0.85)           # painted once, green as such things are
const RUST := Color(0.42, 0.25, 0.14)
const BOARD := Color(0.40, 0.31, 0.21)
const BONE := Color(0.74, 0.69, 0.55, 0.85)
const OCHRE := Color(0.78, 0.55, 0.20, 0.7)
const BRASS := Color(0.70, 0.55, 0.29, 0.4)
const AMBER := Color(1.0, 0.66, 0.22)                   # what burns
const EMBER := Color(0.86, 0.42, 0.10)
const GREEN := Color(0.55, 0.95, 0.55)                  # what an old tube shows
const INK := Color(0.12, 0.09, 0.05)

static func _new() -> RefCounted:
	var s := Shapes.new()
	s.as_is = true                                       # its colours are this theme's already
	return s

## Older below and under edges, and rust in patches.
static func _weather(s: RefCounted, from: int, foot := 1.4, much := 1.0) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color:
		var by := 0.66 + 0.34 * smoothstep(0.0, foot, p.y)
		if out.y < -0.3:
			by *= 0.62
		var rust := smoothstep(0.12, 0.62, Shapes.uneven(p * 1.7, 9) + 0.42 * (1.0 - smoothstep(0.0, foot * 0.8, p.y))) * much
		var is_now := P.dim(c, by).lerp(Color(RUST.r * by, RUST.g * by, RUST.b * by, 1.0), rust * 0.62)
		return Color(is_now, lerpf(c.a, 1.0, rust)))

## A sheet of iron in ribs, on a side that looks along `out`.
static func _ribs(s: RefCounted, from: Vector3, along: Vector3, out: Vector3, x0: float, x1: float, y0: float, y1: float, d: float, c: Color, pitch := 0.30, deep := 0.05) -> void:
	var n := maxi(1, roundi((x1 - x0) / pitch))
	var step := (x1 - x0) / n
	for i in n:
		var a := x0 + i * step
		var o := from + out * d
		var one := P.aged(c, 60 + i / 3 + int(y0 * 10.0) + int(absf(from.x) * 3.0), 0.16)
		for k: Array in [[a, 0.0, a + step * 0.5, deep], [a + step * 0.5, deep, a + step, 0.0]]:
			var p := o + along * float(k[0]) + out * float(k[1])
			var q := o + along * float(k[2]) + out * float(k[3])
			var n1 := (out * step * 0.5 - along * (float(k[3]) - float(k[1]))).normalized()
			s.quad(p + Vector3.UP * y0, q + Vector3.UP * y0, q + Vector3.UP * y1, p + Vector3.UP * y1, one, n1)

## A lamp under a tin shade on an arm, before a wall that looks to -z.
static func _lamp(s: RefCounted, at: Vector3) -> void:
	s.of("metal")
	s.pipe(at + Vector3(0, 0.02, 0.34), at + Vector3(0, 0.16, 0.02), 0.022, 0.022, 5, DARK)
	s.pipe(at + Vector3(0, 0.16, 0), at + Vector3(0, -0.03, 0), 0.05, 0.21, 10, Color(0.24, 0.29, 0.25, 0.5))
	s.pipe(at + Vector3(0, -0.03, 0), at + Vector3(0, 0.13, 0), 0.20, 0.04, 10, BONE, true)
	P.bulb(s, at + Vector3(0, -0.02, 0), 0.075, AMBER.lightened(0.35))

# ---- the yard ----------------------------------------------------------------------------------------------------------------

static func house(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], true)

static func house_far(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], false)

static func _house(data: Dictionary, near: bool) -> RefCounted:
	var s := _new()
	P.walls(data, func(from: Vector3, along: Vector3, long: float, out: Vector3) -> void:
		s.of("stone")
		var mid := from + along * long * 0.5
		var flat := func(high: float, thick: float) -> Vector3: return Vector3(long, high, thick) if along.x > 0.5 else Vector3(thick, high, long)
		s.box(mid + Vector3(0, 0.17, 0), flat.call(0.34, 0.42), Color(0.42, 0.42, 0.39))
		s.of("metal")
		if near:                                          # two courses of sheets, the upper over the lower, and the irons they hang on
			_ribs(s, from, along, out, 0.0, long, 0.34, 1.86, 0.10, SHEET.darkened(0.10))
			_ribs(s, from, along, out, 0.0, long, 1.80, 3.50, 0.13, SHEET)
			for y: float in [0.42, 1.83, 3.36]:
				s.box(mid + out * 0.16 + Vector3(0, y, 0), flat.call(0.07, 0.07), IRON)
		else:
			P.sheet(s, from, along, out, 0.0, long, 0.34, 1.83, 0.13, SHEET.darkened(0.13))
			P.sheet(s, from, along, out, 0.0, long, 1.83, 3.50, 0.15, SHEET.darkened(0.04))
			s.box(mid + out * 0.16 + Vector3(0, 1.83, 0), flat.call(0.07, 0.07), IRON)
		s.of("wood")                                      # boards within, to the height of a man; bare sheets above
		for k in (roundi(long / 0.62) if near else 1):
			var n := roundi(long / 0.62) if near else 1
			P.sheet(s, from, along, -out, long * k / n + 0.006, long * (k + 1) / n - 0.006, 0.06, 2.10, 0.15, P.aged(BOARD, 90 + k, 0.24))
		s.of("metal")
		P.sheet(s, from, along, -out, 0.0, long, 2.10, 3.5, 0.13, Color(0.27, 0.29, 0.27, 0.9))
		s.box(mid - out * 0.16 + Vector3(0, 2.12, 0), flat.call(0.09, 0.06), DARK)
		s.box(mid + Vector3(0, 3.46, 0), flat.call(0.08, 0.30), DARK))
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._inside(p, out, c))
	_weather(s, 0, 1.6)
	var from: int = s.corners()
	s.of("wood")
	P.room(s, Color(0.44, 0.35, 0.24), 12 if near else 1)
	s.of("stone")
	s.box(Vector3(0, 0.04, 2.16), Vector3(4.4, 0.09, 0.66), Color(0.40, 0.40, 0.37), Basis.IDENTITY, Shapes.BOTTOM)
	s.of("metal")
	for i in (11 if near else 0):                             # the edge of the step in ochre and black: mind it
		s.box(Vector3(-2.0 + i * 0.4, 0.05, 1.828), Vector3(0.2, 0.07, 0.012), OCHRE, Basis.IDENTITY, 63 - 16)
	for x: float in [-6.0, -2.2, 2.2, 6.0]:                   # an I of iron at each side of the opening and at the corners
		s.box(Vector3(x, 1.80, 2.32), Vector3(0.30, 3.6, 0.05), IRON.darkened(0.12))
		s.box(Vector3(x, 1.80, 2.64), Vector3(0.30, 3.6, 0.05), IRON.darkened(0.12))
		s.box(Vector3(x, 1.80, 2.48), Vector3(0.06, 3.6, 0.30), IRON.darkened(0.30))
		if near:
			P.rivets(s, Vector3(x - 0.10, 0.3, 2.29), Vector3(x - 0.10, 3.5, 2.29), 9, 0.018, STEEL)
			P.rivets(s, Vector3(x + 0.10, 0.3, 2.29), Vector3(x + 0.10, 3.5, 2.29), 9, 0.018, STEEL)
	s.box(Vector3(0, 3.20, 2.36), Vector3(12.5, 0.05, 0.36), IRON.darkened(0.1))      # the girder over the front: two flanges and a lattice
	s.box(Vector3(0, 3.54, 2.36), Vector3(12.5, 0.05, 0.36), IRON.darkened(0.1))
	if near:
		for i in 24:
			s.box(Vector3(-6.0 + i * 0.5217, 3.37, 2.30), Vector3(0.43, 0.045, 0.03), IRON.darkened(0.2), Basis(Vector3.BACK, 0.72 if i % 2 == 0 else -0.72))
	s.box(Vector3(0, 3.37, 2.42), Vector3(12.4, 0.30, 0.02), DARK)
	for x: float in [-3.7, 3.7]:
		s.box(Vector3(x, 3.42, 6.7), Vector3(0.14, 0.20, 8.2), DARK)
	for z: float in [4.6, 7.0, 9.4]:                          # trusses within
		s.box(Vector3(0, 3.62, z), Vector3(11.6, 0.10, 0.10), DARK)
		if near:
			for i in 10:
				var a := Vector3(-4.6 + i * 0.92, 3.62, z)
				var b := Vector3(-4.6 + (i + 1) * 0.92, 3.62, z)
				s.pipe(a if i % 2 == 0 else Vector3(a.x, Farm.under(a.x) - 0.15, z), b if i % 2 == 1 else Vector3(b.x, Farm.under(b.x) - 0.15, z), 0.03, 0.03, 4, DARK)
	_windows(s, near)
	_roof(s, P.roof(data), near)
	_front(s, near)
	# the lamp over what is for sale: three, on one iron
	s.of("metal")
	s.bar(Vector3(-2.6, 3.36, 6.2), Vector3(2.6, 3.36, 6.2), 0.03, 0.03, 5, DARK)
	for x: float in [-2.4, 0.0, 2.4]:
		s.bar(Vector3(x, 3.36, 6.2), Vector3(x, 3.12, 6.2), 0.012, 0.012, 4, DARK)
		s.pipe(Vector3(x, 3.14, 6.2), Vector3(x, 2.94, 6.2), 0.05, 0.25, 10, Color(0.24, 0.29, 0.25, 0.5))
		s.pipe(Vector3(x, 2.94, 6.2), Vector3(x, 3.11, 6.2), 0.24, 0.05, 10, BONE, true)
		P.bulb(s, Vector3(x, 2.95, 6.2), 0.085, AMBER.lightened(0.45))
	P.lamplight(s, 0, [[Vector3(-4.1, 2.95, 1.95), 1.7], [Vector3(4.1, 2.95, 1.95), 1.7], [Vector3(-2.2, 3.0, 1.85), 1.3], [Vector3(2.2, 3.0, 1.85), 1.3], [Vector3(0, 4.7, 1.6), 1.9]], AMBER, 1.0)
	return s

## Panes with a lamp on somewhere behind them, in squares of iron; a lamp of its own over each.
static func _windows(s: RefCounted, near: bool) -> void:
	for x: float in [-4.1, 4.1]:
		var at := Vector3(x, 1.95, 2.33)
		s.of("metal")
		s.box(at + Vector3(0, 0, 0.03), Vector3(1.62, 1.30, 0.06), IRON.darkened(0.25))
		if near:
			for i in 12:                                      # each pane as bright as what is behind it; one was broken once and is a board now
				var p := at + Vector3(-0.555 + 0.37 * (i % 4), -0.39 + 0.39 * (i / 4), -0.005)
				if i == 6 and x > 0.0:
					s.of("wood")
					s.box(p, Vector3(0.34, 0.36, 0.03), BOARD, Basis.IDENTITY, 63 - 16)
				else:
					P.pane(s, p, Vector3(0.34, 0.36, 0.02), P.dim(EMBER.lerp(AMBER, 0.75 * P.some(i * 3 + int(x))), 0.62 + 0.30 * P.some(i + 7)), 63 - 16)
			s.of("metal")
			for k in 3:
				s.pipe(at + Vector3(-0.37 + 0.37 * k, -0.64, -0.07), at + Vector3(-0.37 + 0.37 * k, 0.64, -0.07), 0.016, 0.016, 5, DARK)
		else:
			for i in 4:
				P.pane(s, at + Vector3(-0.555 + 0.37 * i, 0, -0.005), Vector3(0.34, 1.14, 0.02), P.dim(EMBER.lerp(AMBER, 0.4), 0.74), 63 - 16)
		s.of("metal")
		s.box(at + Vector3(0, -0.70, -0.06), Vector3(1.76, 0.08, 0.22), IRON)
		_lamp(s, Vector3(x, 2.93, 1.98))
	for x: float in [-2.2, 2.2]:
		_lamp(s, Vector3(x, 3.02, 1.90))

static func _roof(s: RefCounted, r: Dictionary, near: bool) -> void:
	var back := float(r["back"])
	var front := float(r["front"])
	for side: float in [-1.0, 1.0]:
		var up := P.roof_up(r, side)
		s.of("metal")
		for row in 3:                                         # three courses of ribbed iron, none laid on the same day
			var low := row / 3.0
			var top := minf(1.0, (row + 1.06) / 3.0)
			var n := 34 if near else 6
			for i in n:
				var a := lerpf(front, back, i / float(n))
				var b := lerpf(front, back, (i + 1) / float(n))
				var c := P.aged(Color(0.30, 0.325, 0.31, 0.8), i / (4 if near else 1) + row * 13 + int(side) * 5, 0.34)
				if near:
					var mid := (a + b) * 0.5
					var n1 := (up - Vector3(0, 0, 0.55)).normalized()
					var n2 := (up + Vector3(0, 0, 0.55)).normalized()
					s.quad(P.on_roof(r, side, low, a, 0.05 - 0.01 * row), P.on_roof(r, side, low, mid, 0.09 - 0.01 * row), P.on_roof(r, side, top, mid, 0.07 - 0.01 * row), P.on_roof(r, side, top, a, 0.03 - 0.01 * row), c, n1)
					s.quad(P.on_roof(r, side, low, mid, 0.09 - 0.01 * row), P.on_roof(r, side, low, b, 0.05 - 0.01 * row), P.on_roof(r, side, top, b, 0.03 - 0.01 * row), P.on_roof(r, side, top, mid, 0.07 - 0.01 * row), c, n2)
				else:
					s.quad(P.on_roof(r, side, low, a), P.on_roof(r, side, low, b), P.on_roof(r, side, top, b), P.on_roof(r, side, top, a), c, up)
		for i in 2:                                           # two lights in the roof: someone works late
			var z := 4.6 + i * 3.6
			var was: String = s.of("lit")
			for k in 3:
				s.quad(P.on_roof(r, side, 0.46, z + k * 0.62, 0.115), P.on_roof(r, side, 0.46, z + k * 0.62 + 0.55, 0.115), P.on_roof(r, side, 0.66, z + k * 0.62 + 0.55, 0.115), P.on_roof(r, side, 0.66, z + k * 0.62, 0.115), P.dim(AMBER, 0.44 + 0.12 * k), up)
			s.of(was)
	s.of("metal")
	P.roof_under(s, r, Color(0.16, 0.17, 0.16), IRON.darkened(0.2), 0.20)
	s.bar(Vector3(0, float(r["ridge"]) + 0.05, front - 0.03), Vector3(0, float(r["ridge"]) + 0.05, back + 0.03), 0.13, 0.13, 6, IRON.darkened(0.3))
	# a stack that is held by wires, a turning cowl's worth of vents along the ridge
	var c := Vector3(3.3, 0, 8.7)
	s.bar(c + Vector3(0, 4.5, 0), c + Vector3(0, 8.6, 0), 0.34, 0.28, 14 if near else 8, Color(0.36, 0.29, 0.24, 0.9), Color(0.20, 0.19, 0.18, 0.9))
	for y: float in [5.4, 6.6, 7.8]:
		s.bar(c + Vector3(0, y, 0), c + Vector3(0, y + 0.10, 0), 0.36, 0.36, 14 if near else 8, IRON)
	s.pipe(c + Vector3(0, 8.6, 0), c + Vector3(0, 8.78, 0), 0.35, 0.35, 14 if near else 8, DARK)
	s.bar(c + Vector3(0, 8.78, 0), c + Vector3(0, 8.90, 0), 0.03, 0.03, 5, DARK)
	P.bulb(s, c + Vector3(0, 8.95, 0), 0.10, Color(1.0, 0.30, 0.16))
	if near:
		for k in 3:
			var a := TAU * k / 3.0 + 0.4
			s.pipe(c + Vector3(0, 7.8, 0), c + Vector3(cos(a) * 2.2, 5.0 + 0.4 * k, sin(a) * 1.8), 0.012, 0.012, 3, DARK)
	for z: float in [3.2, 5.6]:
		s.bar(Vector3(0, 6.4, z), Vector3(0, 6.92, z), 0.20, 0.20, 10 if near else 6, IRON.darkened(0.1))
		s.lump(Vector3(0, 7.02, z), Vector3(0.36, 0.20, 0.36), 12 if near else 6, 5, STEEL.darkened(0.25))

## Boards over the front, and on them a dial as large as a wheel, lit from within: the hand stands at a corncob.
static func _front(s: RefCounted, near: bool) -> void:
	s.of("wood")
	P.gables(s, BOARD.darkened(0.30), Color(0.17, 0.15, 0.12))
	if near:
		for row in 9:
			var y := 3.45 + row * 0.33
			var half := (6.37 - y - 0.30) * 7.05 / 3.1
			if half > 0.3:
				for z: float in [2.27, 10.93]:
					s.box(Vector3(0, y + 0.15, z), Vector3(minf(12.3, half * 2.0), 0.30, 0.05), P.aged(BOARD.darkened(0.10), 820 + row, 0.26), Basis.IDENTITY, 63 - (16 if z < 5.0 else 32))
	var at := Vector3(0, 4.62, 2.22)
	s.of("metal")
	s.bar(at + Vector3(0, 0, 0.06), at - Vector3(0, 0, 0.10), 0.98, 0.94, 32 if near else 16, IRON.darkened(0.15))
	if near:
		for i in 12:
			var a := TAU * i / 12.0
			s.lump(at + Vector3(cos(a) * 0.90, sin(a) * 0.90, -0.11), Vector3(0.028, 0.028, 0.018), 6, 4, STEEL)
	var was: String = s.of("lit")
	s.bar(at - Vector3(0, 0, 0.09), at - Vector3(0, 0, 0.115), 0.82, 0.82, 32 if near else 16, Color(0.93, 0.72, 0.36))
	s.of(was)
	s.of("plain")
	for i in 11:
		var a := lerpf(-0.72, 0.72, i / 10.0) * PI
		var out := Vector3(-sin(a), cos(a), 0)
		P.stroke(s, at + out * (0.62 if i % 5 == 0 else 0.68) - Vector3(0, 0, 0.13), at + out * 0.77 - Vector3(0, 0, 0.13), Vector3.FORWARD, 0.016, INK)
	var turn := Basis(Vector3.BACK, -0.30)                      # the cob is cut out of black iron: the light stands round it
	var on := at - Vector3(0, 0.03, 0.135)
	s.lump(on, Vector3(0.20, 0.46, 0.03), 14 if near else 8, 8 if near else 5, INK, turn)
	for side: float in [-1.0, 1.0]:
		for f in 2:
			var p := [on + turn * Vector3(side * 0.05, -0.48, 0.0), on + turn * Vector3(side * 0.34, -0.12, 0.0), on + turn * Vector3(side * 0.36, 0.22, 0.0), on + turn * Vector3(side * 0.18, -0.10, 0.0)]
			s.quad(p[0], p[1], p[2], p[3], INK, Vector3.FORWARD)

static func machine(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	# a boiler's cupboard on rails' wheels: plates and rivets, a fly-wheel, and three dials that are lit
	s.of("metal")
	s.block(Vector3(0, 0.56, 0), Vector3(1.84, 0.66, 1.84), Color(0.30, 0.36, 0.31, 0.7), 0.04)
	s.block(Vector3(0, 0.92, 0), Vector3(2.04, 0.10, 2.04), IRON, 0.02)
	s.block(Vector3(0, 0.22, 0), Vector3(1.92, 0.10, 1.92), DARK, 0.02)
	for side: float in [-1.0, 1.0]:
		for x: float in [-0.56, 0.56]:
			var hub := Vector3(x, 0.30, side * 0.97)
			s.bar(hub, hub + Vector3(0, 0, side * 0.09), 0.30, 0.28, 14, IRON.darkened(0.25))
			s.bar(hub + Vector3(0, 0, side * 0.09), hub + Vector3(0, 0, side * 0.12), 0.20, 0.18, 10, STEEL.darkened(0.25))
			s.bar(hub + Vector3(0, 0, side * 0.12), hub + Vector3(0, 0, side * 0.16), 0.06, 0.05, 6, OCHRE)
		for y: float in [0.33, 0.82]:
			P.rivets(s, Vector3(-0.86, y, side * 0.922), Vector3(0.86, y, side * 0.922), 8, 0.016, STEEL)
		for k in 3:
			P.gauge(s, Vector3(-0.42 + 0.42 * k, 0.60, side * 0.92), Vector3(0, 0, side), 0.155, BRASS, [Color(0.95, 0.74, 0.38), Color(0.62, 0.90, 0.60), Color(0.95, 0.74, 0.38)][k], INK, [0.62, 0.35, 0.80][k])
	for y: float in [0.33, 0.82]:
		P.rivets(s, Vector3(-0.922, y, -0.86), Vector3(-0.922, y, 0.86), 8, 0.016, STEEL)
	P.gear(s, Vector3(-0.93, 0.58, 0.34), Vector3.LEFT, 0.30, 0.06, 12, OCHRE.darkened(0.25), DARK)
	P.gear(s, Vector3(-0.93, 0.50, -0.22), Vector3.LEFT, 0.20, 0.06, 10, STEEL.darkened(0.2), DARK)
	_weather(s, 0, 0.7, 0.8)
	var from: int = s.corners()
	s.of("metal")
	for x: float in [-0.90, 0.90]:                            # angle irons at the corners, bolted
		for z: float in [-0.90, 0.90]:
			s.box(Vector3(x, 1.71, z), Vector3(0.10, 1.50, 0.10), IRON.darkened(0.15))
			for y: float in [1.05, 2.36]:
				s.lump(Vector3(x * 1.06, y, z * 1.06), Vector3(0.03, 0.03, 0.03), 6, 4, STEEL)
	for side: float in [-1.0, 1.0]:                           # and a bar across the middle of each pane
		s.box(Vector3(0, 1.0, side * 0.90), Vector3(1.8, 0.05, 0.05), IRON)
		s.box(Vector3(side * 0.90, 1.0, 0), Vector3(0.05, 0.05, 1.8), IRON)
		s.box(Vector3(0, 1.74, side * 0.91), Vector3(1.8, 0.03, 0.02), IRON)
		s.box(Vector3(side * 0.91, 1.74, 0), Vector3(0.02, 0.03, 1.8), IRON)
	# a hood of iron with a pipe out of it, and bulbs along its edge
	var low := 2.50
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		s.quad(turn * Vector3(-1.12, low, 1.12), turn * Vector3(1.12, low, 1.12), turn * Vector3(0.34, 3.02, 0.34), turn * Vector3(-0.34, 3.02, 0.34), P.aged(Color(0.36, 0.40, 0.35, 0.6), 30 + i, 0.12), turn * Vector3(0, 0.84, 0.54))
		s.box(turn * Vector3(0, low - 0.04, 1.10), Vector3(2.24, 0.12, 0.05), OCHRE.darkened(0.15), turn)
		for k in 5:
			P.bulb(s, turn * Vector3(-0.92 + 0.46 * k, low - 0.13, 1.10), 0.045, AMBER.lightened(0.25), 6)
		s.of("metal")
		s.pipe(turn * Vector3(1.12, low, 1.12), turn * Vector3(0.34, 3.02, 0.34), 0.025, 0.025, 4, IRON)
	s.box(Vector3(0, 2.47, 0), Vector3(1.98, 0.05, 1.98), Color(0.66, 0.58, 0.42), Basis.IDENTITY)
	s.bar(Vector3(0, 3.0, 0), Vector3(0, 3.42, 0), 0.20, 0.17, 12, DARK)
	s.pipe(Vector3(0, 3.42, 0), Vector3(0, 3.50, 0), 0.22, 0.22, 12, IRON)
	s.lump(Vector3(0, 3.60, 0), Vector3(0.26, 0.09, 0.26), 12, 5, IRON.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.46, 2.46, 0), Vector3(side * 0.46, 1.92, 0), 0.022, 0.022, 6, STEEL)
	s.bar(Vector3(-0.50, 1.92, 0), Vector3(0.50, 1.92, 0), 0.020, 0.020, 6, STEEL)
	s.bar(Vector3(0, 1.72, 0), Vector3(0, 2.06, 0), 0.30, 0.36, 16, Color(0.52, 0.33, 0.20, 0.35))      # the kettle is of copper
	Farm._ring(s, Vector3(0, 2.05, 0), Vector3.UP, 0.40, 0.34, 0.05, BRASS, 16)
	for z: float in [-0.74, 0.74]:
		s.block(Vector3(1.24, 0.82, z), Vector3(0.54, 0.48, 0.07), IRON, 0.02)
	s.block(Vector3(1.50, 0.82, 0), Vector3(0.07, 0.48, 1.55), IRON.lightened(0.06), 0.02)
	for i in 6:                                               # the trough's edge in ochre and black: here one takes
		s.box(Vector3(1.538, 0.99, -0.65 + i * 0.26), Vector3(0.01, 0.10, 0.13), OCHRE, Basis.IDENTITY, 63 - 2)
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.06, 1.44), DARK)
	for z: float in [-0.62, 0.62]:
		s.bar(Vector3(1.42, 0.60, z), Vector3(1.05, 0.30, z), 0.03, 0.03, 6, IRON)
	P.lamplight(s, 0, [[Vector3(0, 2.3, 1.2), 1.5], [Vector3(0, 2.3, -1.2), 1.5], [Vector3(1.2, 2.3, 0), 1.7], [Vector3(-1.2, 2.3, 0), 1.5]], AMBER, 0.9)
	return s

static func machine_glass(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for i in 4:                                               # old glass: a little green, and not wiped at its corners
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		for k in 2:
			var y := 1.02 + 0.71 * k
			s.quad(turn * Vector3(-0.86, y, 0.905), turn * Vector3(0.86, y, 0.905), turn * Vector3(0.86, y + 0.70, 0.905), turn * Vector3(-0.86, y + 0.70, 0.905), Color(0.95, 0.72, 0.36, 0.10), turn * Vector3.BACK)
		s.quad(turn * Vector3(-0.55, 1.10, 0.906), turn * Vector3(-0.42, 1.10, 0.906), turn * Vector3(0.20, 2.36, 0.906), turn * Vector3(0.07, 2.36, 0.906), Color(1, 0.92, 0.75, 0.13), turn * Vector3.BACK)
	return s

static func stall(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	for side: float in [-1.0, 1.0]:                           # a counter of plates, a shutter's ribs before it
		_ribs(s, Vector3(-1.32, 0, side * 0.68), Vector3.RIGHT, Vector3(0, 0, side), 0.0, 2.64, 0.14, 0.98, 0.0, Color(0.33, 0.37, 0.33, 0.7), 0.22, 0.05)
		_ribs(s, Vector3(side * 1.30, 0, -0.70), Vector3.BACK, Vector3(side, 0, 0), 0.0, 1.40, 0.14, 0.98, 0.0, Color(0.33, 0.37, 0.33, 0.7), 0.22, 0.05)
	s.block(Vector3(0, 0.09, 0), Vector3(2.76, 0.16, 1.56), DARK, 0.03)
	_weather(s, 0, 0.8, 0.9)
	var from: int = s.corners()
	s.of("wood")
	for i in 4:                                               # its top: four boards worn by elbows
		s.block(Vector3(0, 1.03, -0.69 + i * 0.46), Vector3(2.96, 0.10, 0.45), P.aged(Color(0.52, 0.39, 0.24, 0.9), 70 + i, 0.2), 0.02)
	s.of("metal")
	for z: float in [-0.93, 0.93]:
		s.box(Vector3(0, 1.02, z), Vector3(2.98, 0.13, 0.025), BRASS)
	for x: float in [-1.34, 1.34]:
		for z: float in [-0.74, 0.74]:
			s.bar(Vector3(x, 1.06, z), Vector3(x, 2.52, z), 0.045, 0.045, 8, IRON)
	for side: float in [-1.0, 1.0]:                           # a roof of ribbed iron, and lamps under its edge
		var hem := Vector3(0, 2.40, side * 1.32)
		var ridge := Vector3(0, 2.94, 0)
		var n := 15
		for i in n:
			var a := -1.72 + 3.44 * i / n
			var b := -1.72 + 3.44 * (i + 1) / n
			var mid := (a + b) * 0.5
			var c := P.aged(Color(0.40, 0.24, 0.16, 0.85) if i / 3 % 2 == 0 else Color(0.36, 0.38, 0.35, 0.8), 80 + i, 0.18)
			var up := Vector3(0, 0.93, side * 0.38)
			s.quad(hem + Vector3(a, 0, 0), hem + Vector3(mid, 0.04, 0), ridge + Vector3(mid, 0.04, 0), ridge + Vector3(a, 0, 0), c, (up - Vector3(0.4, 0, 0)).normalized())
			s.quad(hem + Vector3(mid, 0.04, 0), hem + Vector3(b, 0, 0), ridge + Vector3(b, 0, 0), ridge + Vector3(mid, 0.04, 0), c, (up + Vector3(0.4, 0, 0)).normalized())
		s.quad(hem + Vector3(-1.72, -0.01, 0), hem + Vector3(1.72, -0.01, 0), ridge + Vector3(1.72, -0.01, 0), ridge + Vector3(-1.72, -0.01, 0), Color(0.30, 0.25, 0.18), Vector3(0, -0.93, -side * 0.37))
		s.box(hem + Vector3(0, -0.07, 0), Vector3(3.44, 0.13, 0.03), IRON.darkened(0.2))
		for k in 7:
			P.bulb(s, hem + Vector3(-1.5 + 0.5 * k, -0.18, 0), 0.05, AMBER.lightened(0.25), 6)
		s.of("metal")
	s.bar(Vector3(-1.74, 2.97, 0), Vector3(1.74, 2.97, 0), 0.05, 0.05, 6, DARK)
	# over it the coin: a wheel of light round a plate of brass
	s.bar(Vector3(0, 2.95, 0), Vector3(0, 3.24, 0), 0.04, 0.04, 6, DARK)
	s.bar(Vector3(0, 3.62, -0.05), Vector3(0, 3.62, 0.05), 0.40, 0.40, 24, DARK)
	for side: float in [-1.0, 1.0]:
		s.of("metal")
		s.bar(Vector3(0, 3.62, side * 0.05), Vector3(0, 3.62, side * 0.07), 0.29, 0.28, 20, BRASS)
		s.lump(Vector3(0, 3.62, side * 0.08), Vector3(0.09, 0.18, 0.03), 10, 6, Color(1.0, 0.80, 0.42, 0.4))
		for k in 12:
			var a := TAU * k / 12.0
			P.bulb(s, Vector3(cos(a) * 0.345, 3.62 + sin(a) * 0.345, side * 0.06), 0.036, AMBER.lightened(0.3), 5)
	# a till with keys and a green tube that counts, and the bags
	s.of("metal")
	s.block(Vector3(-0.80, 1.17, -0.10), Vector3(0.60, 0.18, 0.56), BRASS.darkened(0.35), 0.03)
	s.block(Vector3(-0.80, 1.36, 0.06), Vector3(0.60, 0.26, 0.26), BRASS.darkened(0.28), 0.04)
	for side: float in [-1.0, 1.0]:
		P.pane(s, Vector3(-0.80, 1.40, 0.06 + side * 0.134), Vector3(0.44, 0.13, 0.008), Color(0.05, 0.11, 0.06), 63 - (32 if side > 0.0 else 16))
		for k in 4:
			P.pane(s, Vector3(-0.965 + 0.11 * k, 1.40, 0.06 + side * 0.140), Vector3(0.05, 0.085, 0.004), GREEN, 63 - (32 if side > 0.0 else 16))
	s.of("plain")
	for i in 12:
		s.bar(Vector3(-0.99 + 0.125 * (i % 4), 1.25, -0.32 + 0.085 * (i / 4)), Vector3(-0.99 + 0.125 * (i % 4), 1.29, -0.32 + 0.085 * (i / 4)), 0.030, 0.030, 7, BONE)
	for i in 3:
		_bag(s, Vector3(0.36 + i * 0.36, 1.08, 0.12 * (i % 2) - 0.12), 0.16, 0.34)
	P.lamplight(s, 0, [[Vector3(-0.8, 2.2, -1.2), 1.6], [Vector3(0.8, 2.2, -1.2), 1.6], [Vector3(-0.8, 2.2, 1.2), 1.6], [Vector3(0.8, 2.2, 1.2), 1.6]], AMBER, 1.0)
	return s

## Popcorn in brown paper with a stamp on it.
static func _bag(s: RefCounted, at: Vector3, wide: float, high: float) -> void:
	s.of("plain")
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		var low := func(t: float) -> Vector3: return at + Vector3(cos(t) * wide * 0.66, 0, sin(t) * wide * 0.66)
		var top := func(t: float) -> Vector3: return at + Vector3(cos(t) * wide, high, sin(t) * wide)
		s.quad(low.call(a), low.call(b), top.call(b), top.call(a), Color(0.60, 0.44, 0.27) if i % 3 != 0 else Color(0.30, 0.34, 0.26), Vector3(cos((a + b) * 0.5), -0.1, sin((a + b) * 0.5)).normalized())
	for i in 7:
		var a := i * 2.4
		var r := wide * 0.72 * sqrt(i / 7.0)
		Farm.popcorn(s, at + Vector3(cos(a) * r, high + wide * (0.36 * (1.0 - r / wide) - 0.04), sin(a) * r), wide * 0.48, 2)

# ---- what is held ------------------------------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")                                             # a water pipe with a joint in it, tape where the hands are, and tines that were welded on
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, -0.015, -0.02), 0.023, 0.023, 12, Color(0.42, 0.40, 0.36, 0.5))
	s.bar(Vector3(0, -0.015, -0.02), Vector3(0, 0.09, -0.58), 0.020, 0.020, 12, Color(0.46, 0.44, 0.40, 0.5))
	s.bar(Vector3(0, -0.028, 0.035), Vector3(0, -0.004, -0.075), 0.031, 0.031, 8, BRASS)
	s.lump(Vector3(0, -0.12, 0.465), Vector3(0.027, 0.027, 0.020), 10, 5, OCHRE)
	s.of("cloth")
	for i in 7:
		var z := 0.07 + i * 0.022
		s.bar(Vector3(0, -0.041 - z * 0.05, z + 0.011), Vector3(0, -0.041 - z * 0.05, z - 0.010), 0.0275, 0.0270, 12, Color(0.23, 0.21, 0.18) if i % 2 == 0 else Color(0.28, 0.25, 0.21))
	s.of("metal")
	s.bar(Vector3(0, 0.074, -0.50), Vector3(0, 0.10, -0.65), 0.032, 0.036, 8, DARK)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(0, 0.082, -0.52), Vector3(side * 0.22, 0.10, -0.66), 0.011, 0.011, 6, IRON)
		s.block(Vector3(side * 0.29, 0.10, -0.67), Vector3(0.035, 0.075, 0.065), OCHRE, 0.01)
	s.block(Vector3(0, 0.115, -0.67), Vector3(0.60, 0.018, 0.060), Color(0.40, 0.26, 0.16, 0.9), 0.005)      # an angle iron
	s.block(Vector3(0, 0.095, -0.645), Vector3(0.60, 0.050, 0.014), Color(0.36, 0.24, 0.15, 0.9), 0.004)
	for i in 9:
		var x := -0.272 + i * 0.068
		var c := P.aged(STEEL, 20 + i, 0.3)
		s.lump(Vector3(x, 0.128, -0.67), Vector3(0.010, 0.006, 0.010), 6, 4, STEEL)
		s.bar(Vector3(x, 0.105, -0.690), Vector3(x * 1.05, 0.045, -0.785), 0.0095, 0.0095, 6, c)
		s.bar(Vector3(x * 1.05, 0.045, -0.785), Vector3(x * 1.07, -0.075, -0.750), 0.0095, 0.003, 6, c)
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a drum with clamps, a dial at its back that one reads, a dented horn
	s.bar(Vector3(0, 0.02, 0.32), Vector3(0, 0.02, 0.02), 0.125, 0.125, 20, Color(0.29, 0.38, 0.31, 0.55))
	for z: float in [0.32, 0.17, 0.03]:
		s.bar(Vector3(0, 0.02, z + 0.012), Vector3(0, 0.02, z - 0.012), 0.132, 0.132, 20, IRON)
	s.of("metal")
	P.gauge(s, Vector3(0, 0.035, 0.335), Vector3.BACK, 0.080, BRASS, Color(0.95, 0.74, 0.38), INK, 0.70, 18)
	for side: float in [-1.0, 1.0]:
		s.block(Vector3(side * 0.137, 0.02, 0.10), Vector3(0.014, 0.05, 0.10), STEEL, 0.004)
		P.vent(s, Vector3(side * 0.130, 0.0, 0.24), Vector3(side, 0, 0), 0.07, 0.10, 4, DARK)
	P.bulb(s, Vector3(0.075, 0.125, 0.25), 0.017, Color(1.0, 0.35, 0.18), 8)
	s.of("rubber")
	for i in 11:
		var z := 0.02 - i * 0.034
		s.pipe(Vector3(0, 0.024, z), Vector3(0, 0.024, z - 0.017), 0.050, 0.062, 14, Color(0.17, 0.17, 0.16, 0.7))
		s.pipe(Vector3(0, 0.024, z - 0.017), Vector3(0, 0.024, z - 0.034), 0.062, 0.050, 14, Color(0.21, 0.21, 0.20, 0.7))
	s.of("metal")
	s.pipe(Vector3(0, 0.03, -0.35), Vector3(0, 0.03, -0.52), 0.058, 0.115, 18, Color(0.52, 0.36, 0.22, 0.45))
	s.pipe(Vector3(0, 0.03, -0.52), Vector3(0, 0.03, -0.635), 0.115, 0.208, 18, Color(0.58, 0.40, 0.24, 0.42))
	s.pipe(Vector3(0, 0.03, -0.635), Vector3(0, 0.03, -0.655), 0.212, 0.218, 18, BRASS)
	s.pipe(Vector3(0, 0.03, -0.655), Vector3(0, 0.03, -0.52), 0.206, 0.108, 18, Color(0.27, 0.19, 0.13, 0.8), true)
	s.pipe(Vector3(0, 0.03, -0.52), Vector3(0, 0.03, -0.355), 0.108, 0.045, 18, DARK.darkened(0.4), true)
	for i in 8:
		var a := TAU * i / 8.0 + 0.3
		s.lump(Vector3(cos(a) * 0.119, 0.03 + sin(a) * 0.119, -0.525), Vector3(0.008, 0.008, 0.008), 5, 3, STEEL)
	s.of("wood")
	s.block(Vector3(0, 0.190, 0.13), Vector3(0.038, 0.034, 0.21), BOARD.lightened(0.12), 0.010)
	s.block(Vector3(0, -0.125, 0.10), Vector3(0.046, 0.17, 0.066), BOARD.lightened(0.12), 0.012)
	s.of("metal")
	for z: float in [0.045, 0.215]:
		s.block(Vector3(0, 0.160, z), Vector3(0.030, 0.050, 0.024), IRON, 0.006)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a receiver like an old wireless: a dial at the back, a valve that glows, a hopper of tin
	s.block(Vector3(0, 0.02, 0.05), Vector3(0.118, 0.132, 0.36), Color(0.36, 0.20, 0.15, 0.6), 0.014)
	s.of("metal")
	s.block(Vector3(0, -0.038, 0.05), Vector3(0.126, 0.018, 0.36), BRASS, 0.005)
	s.block(Vector3(0, 0.082, 0.05), Vector3(0.126, 0.014, 0.36), BRASS, 0.005)
	P.gauge(s, Vector3(0, 0.030, 0.232), Vector3.BACK, 0.040, BRASS, Color(0.95, 0.74, 0.38), INK, 0.55, 16)
	for side: float in [-1.0, 1.0]:
		P.rivets(s, Vector3(side * 0.060, 0.066, -0.11), Vector3(side * 0.060, 0.066, 0.21), 7, 0.006, STEEL)
		P.vent(s, Vector3(side * 0.0595, 0.022, -0.05), Vector3(side, 0, 0), 0.10, 0.06, 4, DARK.darkened(0.3))
	s.of("wood")
	s.block(Vector3(0, -0.13, 0.13), Vector3(0.056, 0.18, 0.080), BOARD.lightened(0.10), 0.016, Basis(Vector3.RIGHT, 0.25))
	s.of("metal")
	s.bar(Vector3(0, -0.055, 0.03), Vector3(0, -0.105, 0.045), 0.010, 0.010, 6, BRASS)
	s.bar(Vector3(0, -0.055, -0.03), Vector3(0, -0.125, 0.0), 0.008, 0.008, 6, DARK)
	s.bar(Vector3(0, -0.125, 0.0), Vector3(0, -0.125, 0.09), 0.008, 0.008, 6, DARK)
	s.bar(Vector3(0, 0.03, -0.12), Vector3(0, 0.03, -0.44), 0.040, 0.040, 16, IRON.darkened(0.1))
	for i in 6:                                               # fins that cool it
		s.bar(Vector3(0, 0.03, -0.155 - i * 0.030), Vector3(0, 0.03, -0.163 - i * 0.030), 0.060, 0.060, 16, STEEL.darkened(0.15))
	s.pipe(Vector3(0, 0.03, -0.42), Vector3(0, 0.03, -0.55), 0.046, 0.102, 16, BRASS.darkened(0.1))
	s.pipe(Vector3(0, 0.03, -0.55), Vector3(0, 0.03, -0.42), 0.097, 0.036, 16, DARK.darkened(0.4), true)
	# the hopper, with popcorn over its brim
	s.pipe(Vector3(0, 0.088, 0.03), Vector3(0, 0.150, 0.03), 0.050, 0.108, 14, STEEL.darkened(0.2))
	s.pipe(Vector3(0, 0.150, 0.03), Vector3(0, 0.245, 0.03), 0.108, 0.112, 14, STEEL.darkened(0.12))
	s.pipe(Vector3(0, 0.232, 0.03), Vector3(0, 0.250, 0.03), 0.117, 0.117, 14, OCHRE)
	for i in 8:
		var a := i * 2.4
		var r := 0.080 * sqrt(i / 8.0)
		Farm.popcorn(s, Vector3(cos(a) * r, 0.262 + 0.035 * (1.0 - r / 0.08), 0.03 + sin(a) * r), 0.052, 2)
	s.of("metal")                                             # on its left the valve: it glows as long as there is a night
	s.bar(Vector3(-0.060, 0.050, 0.120), Vector3(-0.092, 0.050, 0.120), 0.020, 0.020, 8, DARK)
	s.bar(Vector3(-0.092, 0.040, 0.120), Vector3(-0.092, 0.052, 0.120), 0.019, 0.019, 8, DARK)
	P.bulb(s, Vector3(-0.092, 0.080, 0.120), 0.017, AMBER, 9)
	_fuse(s)
	return s

## The cord on the right side, to where it burns (fuse.gd): the same place in every theme.
static func _fuse(s: RefCounted, a := Color(0.50, 0.42, 0.30), b := Color(0.26, 0.20, 0.15)) -> void:
	s.of("metal")
	s.bar(Vector3(0.052, 0.020, 0.120), Vector3(0.084, 0.020, 0.120), 0.024, 0.019, 8, STEEL)
	s.of("cloth")
	var was := Vector3(0.080, 0.020, 0.120)
	for i in 7:
		var p := Vector3(0.080, 0.020, 0.120).bezier_interpolate(Vector3(0.140, 0.018, 0.125), Vector3(0.172, 0.030, 0.118), Fuse.END, (i + 1) / 7.0)
		s.pipe(was, p, 0.0105, 0.0100, 6, (a if i % 2 == 0 else b) if i < 6 else Color(0.10, 0.08, 0.07))
		was = p

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a length of stove pipe with ochre and black round its mouth
	s.pipe(Vector3(0, 0.08, 0.46), Vector3(0, 0.08, -0.40), 0.113, 0.113, 22, Color(0.27, 0.30, 0.25, 0.75))
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.471), 0.104, 0.104, 22, DARK.darkened(0.3), true)
	s.of("metal")
	for z: float in [0.47, 0.10, -0.36]:
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.050), 0.126, 0.126, 22, IRON.darkened(0.1))
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z + 0.001), 0.126, 0.104, 22, IRON.darkened(0.2))
		for i in 8:
			var a := TAU * i / 8.0 + 0.4
			s.lump(Vector3(cos(a) * 0.126, 0.08 + sin(a) * 0.126, z - 0.025), Vector3(0.008, 0.008, 0.008), 5, 3, STEEL)
	s.of("enamel")
	for i in 20:                                              # the warning goes round it aslant
		var a := TAU * i / 20.0
		var b := TAU * (i + 1) / 20.0
		var on := func(t: float, z: float) -> Vector3: return Vector3(cos(t) * 0.1155, 0.08 + sin(t) * 0.1155, z)
		s.quad(on.call(a, -0.24), on.call(b, -0.24), on.call(b + 0.16, -0.32), on.call(a + 0.16, -0.32), OCHRE if i % 2 == 0 else DARK, Vector3(cos((a + b) * 0.5), sin((a + b) * 0.5), 0))
	s.of("metal")
	s.pipe(Vector3(0.10, 0.17, 0.38), Vector3(0.10, 0.17, -0.10), 0.016, 0.016, 7, Color(0.52, 0.33, 0.20, 0.35))      # a copper pipe along it
	P.gauge(s, Vector3(-0.060, 0.185, 0.30), Vector3(-0.30, 0.55, 0.78).normalized(), 0.045, BRASS, Color(0.62, 0.90, 0.60), INK, 0.85, 14)
	s.of("wood")
	s.block(Vector3(0, -0.12, 0.22), Vector3(0.046, 0.25, 0.066), BOARD.lightened(0.10), 0.012)
	s.block(Vector3(0, -0.09, -0.12), Vector3(0.044, 0.19, 0.058), BOARD.lightened(0.10), 0.012)
	s.of("metal")
	s.block(Vector3(0, 0.225, -0.06), Vector3(0.022, 0.060, 0.10), DARK, 0.005)
	Farm._ring(s, Vector3(0, 0.275, -0.06), Vector3.BACK, 0.032, 0.024, 0.008, BRASS, 12)
	_shell(s, Vector3(0, 0.08, -0.46), 0.082, 0.255)
	return s

## What it fires: a corncob, bright where everything else is dark.
static func _shell(s: RefCounted, at: Vector3, thick: float, long: float) -> void:
	s.of("cob")
	s.lump(at, Vector3(thick, thick, long), 14, 11, Color(0.96, 0.68, 0.20, 0.7))
	s.of("plain")
	for i in 6:
		var a := TAU * i / 6.0
		s.leaf(at + Vector3(cos(a) * thick * 0.9, sin(a) * thick * 0.9, long * 0.39), Vector3(cos(a), sin(a), -0.9).normalized(), 0.13, 0.058, 0.0, 0.0, 2, Color(0.24, 0.34, 0.18), Color(0.44, 0.54, 0.30))

# ---- who works ---------------------------------------------------------------------------------------------------------------

static func robot_hull(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.block(Vector3(0, 0.27, 0.02), Vector3(0.50, 0.20, 0.74), Color(0.33, 0.42, 0.34, 0.6), 0.02)
	s.of("metal")
	s.block(Vector3(0, 0.165, 0.02), Vector3(0.46, 0.05, 0.66), DARK, 0.01)
	for side: float in [-1.0, 1.0]:
		s.box(Vector3(side * 0.253, 0.27, 0.02), Vector3(0.008, 0.035, 0.70), OCHRE)
		P.rivets(s, Vector3(side * 0.254, 0.345, -0.32), Vector3(side * 0.254, 0.345, 0.36), 8, 0.009, STEEL)
		s.block(Vector3(side * 0.27, 0.21, -0.40), Vector3(0.030, 0.06, 0.17), IRON, 0.006, Basis(Vector3.RIGHT, 0.35))
		s.pipe(Vector3(side * 0.20, 0.30, 0.38), Vector3(side * 0.20, 0.46, 0.44), 0.022, 0.026, 7, Color(0.30, 0.24, 0.20, 0.7))      # two small exhausts
	s.block(Vector3(0, 0.30, -0.352), Vector3(0.52, 0.09, 0.03), DARK, 0.01)
	for i in 7:                                               # a bumper in ochre and black
		s.box(Vector3(-0.225 + i * 0.075, 0.30, -0.369), Vector3(0.036, 0.085, 0.006), OCHRE, Basis(Vector3.BACK, 0.35), 63 - 16)
	_weather(s, 0, 0.4, 0.45)
	return s

static func robot_crate(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	var c := Vector3(0, 0.45, 0.24)
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), DARK)
	for side: float in [-1.0, 1.0]:                           # a basket of iron bars
		for y: float in [-0.06, 0.03, 0.135]:
			s.box(c + Vector3(side * 0.235, y, 0), Vector3(0.018, 0.022, 0.40), IRON)
			s.box(c + Vector3(0, y, side * 0.19), Vector3(0.47, 0.022, 0.018), IRON)
		for k in 5:
			s.box(c + Vector3(side * 0.232, 0.03, -0.16 + k * 0.08), Vector3(0.010, 0.20, 0.012), STEEL.darkened(0.2))
			s.box(c + Vector3(-0.18 + k * 0.09, 0.03, side * 0.187), Vector3(0.012, 0.20, 0.010), STEEL.darkened(0.2))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			s.box(c + Vector3(x * 0.232, 0.03, z * 0.187), Vector3(0.036, 0.26, 0.036), IRON.darkened(0.15))
	return s

## A head like a small television: a case with rounded corners, a dark tube for a face, two knobs for ears.
static func robot_head(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("rubber")
	for i in 3:
		s.bar(Vector3(0, 0.34 + i * 0.04, -0.10), Vector3(0, 0.375 + i * 0.04, -0.10), 0.066, 0.060, 10, DARK)
	s.of("enamel")
	s.block(Vector3(0, 0.555, -0.075), Vector3(0.45, 0.30, 0.29), Color(0.40, 0.49, 0.40, 0.55), 0.045)
	s.block(Vector3(0, 0.550, -0.215), Vector3(0.37, 0.235, 0.04), BONE.darkened(0.12), 0.03)
	s.of("plain")
	s.lump(Vector3(0, 0.545, -0.222), Vector3(0.158, 0.098, 0.030), 16, 9, Color(0.045, 0.075, 0.055, 0.15))      # the tube
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.222, 0.565, -0.09), Vector3(side * 0.262, 0.565, -0.09), 0.045, 0.040, 12, BRASS)
		s.bar(Vector3(side * 0.258, 0.565, -0.09), Vector3(side * 0.274, 0.565, -0.09), 0.018, 0.016, 6, DARK)
	P.vent(s, Vector3(0, 0.58, 0.072), Vector3.BACK, 0.26, 0.16, 5, DARK)
	s.pipe(Vector3(0, 0.70, -0.08), Vector3(0, 0.87, -0.06), 0.010, 0.008, 5, STEEL)
	for a: float in [-1.0, 1.0]:                              # an aerial of two rods
		s.pipe(Vector3(0, 0.70, -0.06), Vector3(a * 0.15, 0.90, -0.02), 0.006, 0.004, 4, STEEL)
		s.lump(Vector3(a * 0.15, 0.90, -0.02), Vector3(0.012, 0.012, 0.012), 6, 4, BRASS)
	return s

static func robot_eyes(_usual: Callable, of: Array) -> RefCounted:
	var s := _new()
	var plain: bool = not of.is_empty() and of[0]
	s.of("lit")
	for side: float in [-1.0, 1.0]:
		var at := Robot.EYES + Vector3(side * 0.075, 0.025, 0.004)
		if plain:
			s.lump(at, Vector3(0.036, 0.048, 0.022), 6, 4, GREEN)
			continue
		for row in 6:                                         # drawn in lines, as such a tube draws
			var y := -0.041 + row * 0.0165
			var half := 0.037 * sqrt(maxf(0.05, 1.0 - (y / 0.050) ** 2))
			s.box(at + Vector3(0, y, -0.012 + 0.05 * y * y), Vector3(half * 2.0, 0.0115, 0.014), GREEN if row < 4 else GREEN.lightened(0.45))
	return s

static func robot_lids(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("lit")
	for side: float in [-1.0, 1.0]:
		s.box(Robot.EYES + Vector3(side * 0.075, 0.012, -0.010), Vector3(0.080, 0.012, 0.012), P.dim(GREEN, 0.8))
	return s

static func robot_wheel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("rubber")
	s.bar(Vector3(-0.045, 0, 0), Vector3(0.045, 0, 0), Robot.WHEEL - 0.008, Robot.WHEEL - 0.008, 16, Color(0.13, 0.13, 0.12, 0.9))
	for i in 10:
		var turn := Basis(Vector3.RIGHT, TAU * i / 10.0)
		s.box(turn * Vector3(0, Robot.WHEEL - 0.004, 0), Vector3(0.105, 0.016, 0.034), Color(0.10, 0.10, 0.095, 0.95), turn)
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.045, 0, 0), Vector3(side * 0.060, 0, 0), 0.085, 0.078, 12, IRON)
		for i in 5:
			var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
			s.lump(Vector3(side * 0.062, 0, 0) + turn * Vector3(0, 0.050, 0), Vector3(0.008, 0.010, 0.010), 5, 3, BRASS)
	return s

static func robot_shed(_usual: Callable, of: Array) -> RefCounted:
	var half: Vector2 = of[0]
	var s := _new()
	var tall := Robot.SHED_TALL
	s.of("metal")
	s.box(Vector3(0, 0.02, 0), Vector3(half.x * 2.0, 0.05, half.y * 2.0), IRON.darkened(0.2), Basis.IDENTITY, Shapes.BOTTOM)
	for side: float in [-1.0, 1.0]:
		_ribs(s, Vector3(side * (half.x - 0.06), 0, -half.y), Vector3.BACK, Vector3(side, 0, 0), 0.0, half.y * 2.0, 0.04, tall + 0.10, 0.0, SHEET, 0.20, 0.035)
		P.sheet(s, Vector3(side * (half.x - 0.06), 0, -half.y), Vector3.BACK, Vector3(-side, 0, 0), 0.0, half.y * 2.0, 0.04, tall + 0.10, 0.0, SHEET.darkened(0.45))
		s.box(Vector3(side * (half.x - 0.05), tall * 0.5, -half.y + 0.03), Vector3(0.12, tall, 0.08), OCHRE.darkened(0.2))
	for face: float in [-1.0, 1.0]:
		var z := half.y - 0.05 + face * 0.02
		var c := SHEET.darkened(0.45 if face < 0.0 else 0.05)
		s.quad(Vector3(-half.x, 0, z), Vector3(half.x, 0, z), Vector3(half.x, Robot.under(half, half.x), z), Vector3(-half.x, Robot.under(half, half.x), z), c, Vector3(0, 0, face))
		s.tri(Vector3(-half.x, Robot.under(half, half.x), z), Vector3(half.x, Robot.under(half, half.x), z), Vector3(0, Robot.under(half, 0.0), z), c, Vector3(0, 0, face))
	s.box(Vector3(0, tall - 0.02, -half.y + 0.03), Vector3(half.x * 2.0, 0.10, 0.10), OCHRE.darkened(0.2))
	var ridge := tall + 0.58
	var out := half.x + 0.20
	for side: float in [-1.0, 1.0]:
		var n := 12
		var up := Vector3(side * (ridge - tall + 0.05), out, 0).normalized()
		for i in n:
			var a := -half.y - 0.17 + (half.y * 2.0 + 0.34) * i / n
			var b := -half.y - 0.17 + (half.y * 2.0 + 0.34) * (i + 1) / n
			var mid := (a + b) * 0.5
			var lo := Vector3(side * out, tall - 0.05, 0)
			var hi := Vector3(0, ridge, 0)
			var c := P.aged(Color(0.38, 0.24, 0.17, 0.85), 40 + i / 2, 0.24)
			s.quad(lo + up * 0.03 + Vector3(0, 0, a), lo + up * 0.06 + Vector3(0, 0, mid), hi + up * 0.06 + Vector3(0, 0, mid), hi + up * 0.03 + Vector3(0, 0, a), c, (up - Vector3(0, 0, 0.45)).normalized())
			s.quad(lo + up * 0.06 + Vector3(0, 0, mid), lo + up * 0.03 + Vector3(0, 0, b), hi + up * 0.03 + Vector3(0, 0, b), hi + up * 0.06 + Vector3(0, 0, mid), c, (up + Vector3(0, 0, 0.45)).normalized())
		s.quad(Vector3(side * out, tall - 0.05, -half.y - 0.17), Vector3(0, ridge, -half.y - 0.17), Vector3(0, ridge, half.y + 0.17), Vector3(side * out, tall - 0.05, half.y + 0.17), DARK, -up)
	for face: float in [-1.0, 1.0]:
		s.tri(Vector3(-half.x, tall + 0.03, -half.y + 0.02), Vector3(half.x, tall + 0.03, -half.y + 0.02), Vector3(0, ridge, -half.y + 0.02), SHEET.lightened(0.05) if face < 0.0 else DARK, Vector3(0, 0, face))
	_weather(s, 0, 0.8, 0.8)
	s.of("metal")
	s.pipe(Vector3(0, tall + 0.34, -half.y - 0.02), Vector3(0, tall + 0.22, -half.y - 0.10), 0.04, 0.13, 9, Color(0.24, 0.29, 0.25, 0.5))
	P.bulb(s, Vector3(0, tall + 0.22, -half.y - 0.10), 0.05, AMBER.lightened(0.3), 6)
	P.lamplight(s, 0, [[Vector3(0, tall + 0.2, -half.y - 0.2), 1.3]], AMBER, 0.9)
	return s

static func porter_body(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")                                            # a small boiler that goes about, with a dial for a belly
	s.bar(Vector3(0, 0.19, 0.02), Vector3(0, 0.45, 0.02), 0.200, 0.196, 20, Color(0.44, 0.21, 0.15, 0.6))
	s.lump(Vector3(0, 0.45, 0.02), Vector3(0.196, 0.075, 0.196), 20, 8, Color(0.44, 0.21, 0.15, 0.6))
	s.lump(Vector3(0, 0.19, 0.02), Vector3(0.200, 0.065, 0.200), 20, 8, Color(0.36, 0.17, 0.13, 0.6))
	s.of("metal")
	for y: float in [0.20, 0.44]:
		s.bar(Vector3(0, y - 0.010, 0.02), Vector3(0, y + 0.010, 0.02), 0.207, 0.207, 20, BRASS.darkened(0.2))
	P.gauge(s, Vector3(0, 0.33, -0.172), Vector3.FORWARD, 0.088, BRASS, Color(0.95, 0.74, 0.38), INK, 0.66, 18)
	s.bar(Vector3(-0.20, Porter.WHEEL, 0.03), Vector3(0.20, Porter.WHEEL, 0.03), 0.035, 0.035, 10, DARK)
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 8, 6, DARK)
	s.pipe(Vector3(0, 0.10, 0.19), Vector3(0, 0.22, 0.12), 0.022, 0.030, 6, DARK)
	s.pipe(Vector3(0.10, 0.44, 0.16), Vector3(0.10, 0.62, 0.21), 0.024, 0.020, 7, Color(0.30, 0.24, 0.20, 0.7))
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.215, 0.40, 0.0), Vector3(0.035, 0.05, 0.05), 8, 5, IRON)
	_weather(s, 0, 0.35, 0.35)
	return s

static func porter_top(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("enamel")
	s.block(Vector3(0, 0.645, 0.02), Vector3(0.40, 0.24, 0.28), Color(0.47, 0.24, 0.17, 0.55), 0.045)
	s.block(Vector3(0, 0.645, -0.112), Vector3(0.33, 0.185, 0.04), BONE.darkened(0.12), 0.03)
	s.of("plain")
	s.lump(Vector3(0, 0.638, -0.122), Vector3(0.142, 0.078, 0.030), 16, 9, Color(0.06, 0.05, 0.03, 0.15))
	s.of("metal")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.196, 0.65, 0.02), Vector3(side * 0.232, 0.65, 0.02), 0.036, 0.032, 10, BRASS)
	var n := 16                                               # the bucket is one: tin, in staves, with a stripe of ochre
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var on := func(t: float, k: float) -> Vector3: return Vector3(cos(t) * lerpf(0.150, 0.205, k), lerpf(0.775, Porter.RIM, k), sin(t) * lerpf(0.150, 0.205, k))
		var out := Vector3(cos((a + b) * 0.5), -0.2, sin((a + b) * 0.5)).normalized()
		var c := P.aged(Color(0.50, 0.50, 0.46, 0.4), 11 + i, 0.24)
		s.quad(on.call(a, 0.0), on.call(b, 0.0), on.call(b, 0.55), on.call(a, 0.55), c, out)
		s.quad(on.call(a, 0.55), on.call(b, 0.55), on.call(b, 0.78), on.call(a, 0.78), OCHRE, out)
		s.quad(on.call(a, 0.78), on.call(b, 0.78), on.call(b, 1.0), on.call(a, 1.0), c, out)
		s.quad(on.call(a, 0.0) * Vector3(0.94, 1, 0.94), on.call(b, 0.0) * Vector3(0.94, 1, 0.94), on.call(b, 1.0) * Vector3(0.94, 1, 0.94), on.call(a, 1.0) * Vector3(0.94, 1, 0.94), Color(0.30, 0.29, 0.26, 0.6), -out)
		s.bar(on.call(a, 1.0), on.call(b, 1.0), 0.011, 0.011, 4, STEEL)
	s.bar(Vector3(0, 0.775, 0), Vector3(0, 0.79, 0), 0.150, 0.150, 16, Color(0.30, 0.29, 0.26))
	return s

static func porter_wheels(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for side: float in [-1.0, 1.0]:
		s.of("rubber")
		s.bar(Vector3(side * 0.243, 0, 0), Vector3(side * 0.298, 0, 0), Porter.WHEEL, Porter.WHEEL, 20, Color(0.13, 0.13, 0.12, 0.9))
		s.of("metal")
		s.bar(Vector3(side * 0.298, 0, 0), Vector3(side * 0.308, 0, 0), 0.115, 0.110, 16, IRON)
		for i in 6:
			var turn := Basis(Vector3.RIGHT, TAU * i / 6.0)
			s.box(Vector3(side * 0.311, 0, 0) + turn * Vector3(0, 0.060, 0), Vector3(0.008, 0.080, 0.020), OCHRE if i % 3 == 0 else STEEL, turn)
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

## A tree that has seen too much smoke: a black trunk, arms, and leaves only where they still come.
static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _old_tree(1.0, int(of[0]) if not of.is_empty() else 0, 5)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _old_tree(1.78, int(of[0]) if not of.is_empty() else 0, 8)

static func _old_tree(big: float, level: int, arms: int) -> RefCounted:
	var s := _new()
	var bark := Color(0.20, 0.175, 0.15)
	s.of("bark")
	var sides: int = [10, 6, 4][level]
	s.pipe(Vector3(0, -0.4, 0), Vector3(0.02, 0.60, 0) * big, 0.44 * big, 0.26 * big, sides, bark)
	s.pipe(Vector3(0.02, 0.60, 0) * big, Vector3(0.12, 2.35, 0.05) * big, 0.26 * big, 0.17 * big, sides, bark)
	if level < 2 and big > 1.2:
		for i in 6:
			var a := TAU * i / 6.0 + 0.3
			s.pipe(Vector3(cos(a) * 0.42, 0.62, sin(a) * 0.42), Vector3(cos(a) * 1.35, -0.12, sin(a) * 1.35), 0.24, 0.07, [6, 4][level], bark.darkened(0.05))
	var from: int = s.corners()
	var leaf := Color(0.19, 0.255, 0.175)
	for i in arms:
		var a := TAU * i / arms + 0.7 + 0.5 * P.some(i * 5)
		var out := Vector3(cos(a), 0, sin(a))
		var rises := 0.75 + 0.55 * P.some(i * 3 + 1)
		var knee := (Vector3(0.12, 2.1 + 0.28 * (i % 3), 0.05) + out * 0.70 + Vector3.UP * 0.55 * rises) * big
		var tip := (Vector3(0.12, 2.9 + 0.30 * (i % 3), 0.05) + out * (1.45 + 0.25 * (i % 2)) + Vector3.UP * 0.75 * rises) * big
		s.of("bark")
		if level < 2:
			s.pipe(Vector3(0.12, 1.75 + 0.18 * (i % 3), 0.05) * big, knee, 0.12 * big, 0.075 * big, [6, 4][level], bark)
			s.pipe(knee, tip, 0.075 * big, 0.03 * big, [6, 4][level], bark)
			if level == 0:                                    # bare twigs that stand out of what leaves there are
				for k in 3:
					var way := (out.rotated(Vector3.UP, (k - 1) * 0.9) + Vector3.UP * (0.8 - 0.3 * k)).normalized()
					s.pipe(tip.lerp(knee, 0.15 * k), tip.lerp(knee, 0.15 * k) + way * (0.75 + 0.3 * P.some(i * 7 + k)) * big, 0.030 * big, 0.008, 3, bark)
		s.of("leaves")
		s.knob(tip + Vector3(0, 0.05, 0) * big, Vector3(0.90, 0.46, 0.86) * big * (0.92 + 0.25 * P.some(i + 40)), [9, 6, 5][level], [6, 3, 2][level], P.aged(leaf, i, 0.25), 0.34, i + 2)
	s.of("leaves")
	s.knob(Vector3(0.1, 4.25, 0.0) * big, Vector3(1.15, 0.62, 1.10) * big, [10, 7, 6][level], [6, 4, 2][level], leaf.lightened(0.05), 0.32, 11)
	if level == 0:
		s.of("plain")
		s.twigs(Vector3(0.1, 4.25, 0.0) * big, Vector3(1.15, 0.62, 1.10) * big, 26, 0.34 * big, 0.06 * big, leaf.darkened(0.15), leaf.lightened(0.16), 3)
	Marks._crown_light(s, from, Vector3(0, 3.6, 0) * big, 2.3 * big, 5.2 * big)
	return s

## A pump that the wind turns: a tower of iron on four legs, as wide as its solid is.
static func windmill(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("stone")
	s.box(Vector3(0, -0.52, 0), Vector3(3.5, 1.5, 3.5), Color(0.37, 0.37, 0.34), Basis.IDENTITY, Shapes.BOTTOM)
	s.of("metal")
	var foot := 1.42
	var head := 0.34
	var top := 6.7
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		s.bar(turn * Vector3(foot, 0.35, foot), turn * Vector3(head, top, head), 0.085, 0.06, [6, 4, 4][level], IRON.darkened(0.15))
		for k in 4 if level < 2 else 1:
			var n := 4 if level < 2 else 1
			var t0 := k / float(n)
			var t1 := (k + 1) / float(n)
			var a := turn * Vector3(lerpf(foot, head, t0), lerpf(0.4, top, t0), lerpf(foot, head, t0))
			var b := turn * Vector3(-lerpf(foot, head, t1), lerpf(0.4, top, t1), lerpf(foot, head, t1))
			var c := turn * Vector3(lerpf(foot, head, t1), lerpf(0.4, top, t1), lerpf(foot, head, t1))
			s.pipe(a, b, 0.035, 0.035, 4 if level < 2 else 3, IRON.darkened(0.25))
			s.pipe(b, c, 0.035, 0.035, 4 if level < 2 else 3, IRON.darkened(0.25))
			if level == 0:
				s.pipe(turn * Vector3(-lerpf(foot, head, t0), lerpf(0.4, top, t0), lerpf(foot, head, t0)), c, 0.03, 0.03, 4, IRON.darkened(0.25))
	s.of("wood")                                              # a tank in the tower: it is what is solid of it
	s.bar(Vector3(0, 0.40, 0), Vector3(0, 2.55, 0), 1.42, 1.36, [18, 12, 8][level], BOARD.darkened(0.12), BOARD)
	s.of("metal")
	for y: float in [0.7, 1.45, 2.2] if level < 2 else []:
		s.bar(Vector3(0, y, 0), Vector3(0, y + 0.07, 0), 1.44, 1.44, [18, 12, 8][level], DARK)
	s.lump(Vector3(0, 2.55, 0), Vector3(1.42, 0.55, 1.42), [18, 12, 8][level], [5, 5, 3][level], SHEET.darkened(0.1))
	s.box(Vector3(0, top + 0.05, 0), Vector3(1.1, 0.10, 1.1), IRON)
	s.bar(Vector3(0, Marks.AXLE.y, -0.9), Marks.AXLE + Vector3(0, 0, 0.10), 0.16, 0.13, 8, IRON.darkened(0.1))
	s.block(Vector3(0, Marks.AXLE.y, 0.1), Vector3(0.55, 0.62, 1.2), SHEET, 0.05)
	s.quad(Vector3(0, 6.75, -2.6), Vector3(0, 7.0, -0.9), Vector3(0, 7.2, -0.9), Vector3(0, 7.55, -2.6), OCHRE.darkened(0.2), Vector3.RIGHT)      # its vane
	s.quad(Vector3(0, 6.75, -2.6), Vector3(0, 7.0, -0.9), Vector3(0, 7.2, -0.9), Vector3(0, 7.55, -2.6), OCHRE.darkened(0.2), Vector3.LEFT)
	_weather(s, 0, 3.0, 0.7)
	P.bulb(s, Vector3(0, 7.62, 0.1), 0.15, Color(1.0, 0.30, 0.16), [8, 6, 4][level])
	return s

## Its wheel: eighteen blades of tin on two hoops.
static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.of("metal")
	var n := 18
	for i in n:
		var turn := Basis(Vector3.BACK, TAU * i / n)
		var lean := Basis(Vector3.UP, 0.55)
		s.box(turn * Vector3(0, 2.30, 0), Vector3(0.52, 1.90, 0.03), P.aged(Color(0.46, 0.47, 0.43, 0.5), 9 + i, 0.3), turn * lean)
		if i % 3 == 0:
			s.box(turn * Vector3(0, 1.0, 0.02), Vector3(0.07, 2.0, 0.05), IRON, turn)
		var next := Basis(Vector3.BACK, TAU * (i + 1) / n)
		for r: float in [1.42, 3.12]:
			s.pipe(turn * Vector3(0, r, 0.03), next * Vector3(0, r, 0.03), 0.03, 0.03, 4, IRON)
	s.lump(Vector3(0, 0, 0.06), Vector3(0.24, 0.24, 0.20), 12, 7, RUST)
	return s

## A signal tower: iron below, a lamp room above that is seen from everywhere.
static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [20, 12, 8][level]
	s.of("stone")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 1.2, 0), 2.36, 2.16, round, Color(0.34, 0.34, 0.31), Color(0.42, 0.42, 0.38))
	s.of("metal")
	for i in 5:                                               # a chimney of plates, course over course, ringed in ochre
		var y := 1.2 + i * 1.94
		var r0 := lerpf(1.95, 1.22, i / 5.0)
		var r1 := lerpf(1.95, 1.22, (i + 1) / 5.0)
		s.bar(Vector3(0, y, 0), Vector3(0, y + 1.94, 0), r0, r1, round, SHEET.darkened(0.16) if i % 2 == 0 else Color(0.36, 0.25, 0.18, 0.85))
		s.bar(Vector3(0, y - 0.05, 0), Vector3(0, y + 0.08, 0), r0 + 0.05, r0 + 0.05, round, IRON)
		if level == 0:
			for k in 14:
				var a := TAU * k / 14.0
				s.lump(Vector3(cos(a) * (r0 + 0.055), y + 0.02, sin(a) * (r0 + 0.055)), Vector3(0.04, 0.04, 0.04), 5, 3, STEEL)
	s.bar(Vector3(0, 10.9, 0), Vector3(0, 11.15, 0), 1.80, 1.80, round, IRON.darkened(0.25))
	_weather(s, 0, 4.0, 0.8)
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.95, 0), 0.92, 0.92, round, AMBER.lightened(0.18))
	s.of(was)
	s.bar(Vector3(0, 12.95, 0), Vector3(0, 13.45, 0), 1.30, 1.05, round, SHEET.darkened(0.2))
	s.bar(Vector3(0, 13.45, 0), Vector3(0, 14.3, 0), 1.05, 0.12, round, IRON.darkened(0.2))
	P.bulb(s, Vector3(0, 14.45, 0), 0.14, Color(1.0, 0.30, 0.16), [8, 6, 4][level])
	if level == 2:
		return s
	s.of("metal")
	for i in 8:
		var a := TAU * i / 8.0
		var post := Vector3(cos(a) * 1.68, 11.15, sin(a) * 1.68)
		var next := Vector3(cos(a + TAU / 8.0) * 1.68, 11.15, sin(a + TAU / 8.0) * 1.68)
		s.bar(post, post + Vector3(0, 0.85, 0), 0.035, 0.035, 4, IRON)
		for h: float in [0.45, 0.85]:
			s.bar(post + Vector3(0, h, 0), next + Vector3(0, h, 0), 0.025, 0.025, 4, IRON)
		s.bar(Vector3(cos(a) * 0.94, 11.15, sin(a) * 0.94), Vector3(cos(a) * 0.94, 12.95, sin(a) * 0.94), 0.05, 0.05, 4, DARK)
	for k in 12:                                              # a ladder up its front
		s.bar(Vector3(-0.22, 1.5 + k * 0.78, lerpf(2.05, 1.38, k / 12.0)), Vector3(0.22, 1.5 + k * 0.78, lerpf(2.05, 1.38, k / 12.0)), 0.025, 0.025, 4, STEEL)
	for x: float in [-0.22, 0.22]:
		s.pipe(Vector3(x, 1.2, 2.06), Vector3(x, 10.9, 1.34), 0.03, 0.03, 4, STEEL)
	return s

static func boulder(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.as_is = true
	s.shade(0, func(_p: Vector3, _n: Vector3, c: Color) -> Color:
		var l := c.get_luminance()
		return Color(l * 0.56, l * 0.60, l * 0.56, c.a))
	return s

## A post of iron with a cap, three wires, and a reflector that catches what light there is.
static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := _new()
	s.of("metal")
	s.box(Vector3(0, 0.66, 0), Vector3(0.09, 1.32, 0.09), IRON.darkened(0.2))
	s.box(Vector3(0, 1.33, 0), Vector3(0.13, 0.05, 0.13), OCHRE.darkened(0.15))
	for i in 3:
		s.pipe(Vector3(0, 0.40 + i * 0.36, 0.05), Vector3(long, 0.40 + i * 0.36, 0.05), 0.020, 0.020, 4, STEEL.darkened(0.1))
	P.pane(s, Vector3(0, 1.08, -0.05), Vector3(0.05, 0.08, 0.02), Color(0.95, 0.45, 0.12), 63 - 16)
	return s

## A dummy of sacking whose eyes are two small lamps.
static func scarecrow(usual: Callable, of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var high: float = of[0]
	for side: float in [-1.0, 1.0]:
		P.bulb(s, Vector3(side * 0.075, high - 0.20, -0.155), 0.028, AMBER, 6)
	return s

## The works behind the fields: long roofs with teeth, stacks, a gas tank, and windows where somebody is.
static func horizon(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	var Sky := preload("res://src/view/sky.gd")
	var wall := Color(0.055, 0.075, 0.078)
	for i in 9:
		var a := i * 0.698 + 0.22 * P.some(i * 13)
		var wide := 0.13 + 0.10 * P.some(i * 7 + 3)
		var high := 0.030 + 0.022 * P.some(i * 5 + 1)
		var kind := i % 3
		Sky.board(s, a, a + wide, -0.01, high, wall, 0.972, 0.10)
		if kind == 0:                                          # teeth
			var n := 5
			for k in n:
				Sky.board(s, a + wide * k / n, a + wide * (k + 1) / n, high - 0.002, high, wall, 0.972, 0.0, high + 0.016)
		elif kind == 1:                                        # stacks
			for k in 2 + i % 2:
				var x := a + wide * (0.2 + 0.28 * k)
				Sky.board(s, x, x + 0.009, high - 0.002, high + 0.055 + 0.012 * k, wall, 0.972, 0.0)
				Sky.board(s, x + 0.003, x + 0.006, high + 0.055 + 0.012 * k, high + 0.058 + 0.012 * k, Color(0.80, 0.22, 0.10), 0.971, 0.0)
		else:                                                  # a tank in its frame
			Sky.board(s, a + wide * 0.3, a + wide * 0.75, high - 0.002, high + 0.034, wall.lightened(0.02), 0.972, 0.0)
			for k in 4:
				Sky.board(s, a + wide * (0.27 + 0.16 * k), a + wide * (0.27 + 0.16 * k) + 0.0022, high - 0.002, high + 0.048, wall, 0.971, 0.0)
		for k in 9:                                            # windows
			if P.some(i * 31 + k) > 0.45:
				var x := a + wide * (0.06 + 0.10 * k)
				Sky.board(s, x, x + 0.005, high * 0.52, high * 0.52 + 0.004, Color(0.85, 0.55, 0.20).darkened(0.35 * P.some(i + k * 3)), 0.970, 0.0)
	for i in 90:                                               # and stars, more of them higher up; none of them anywhere twice
		var a := TAU * P.some(i * 17 + 5)
		var y := 0.16 + 0.80 * P.some(i * 29 + 11)
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		var x := d.cross(Vector3.UP).normalized()
		var big := 0.0011 + 0.0013 * P.some(i * 41) ** 3
		var c := Color(Color(0.86, 0.88, 0.80).darkened(0.45 * P.some(i * 3)), 0.0)
		var up := x.cross(d)
		s._leaf_part([(d - x * big).normalized() * 0.99, (d + up * big).normalized() * 0.99, (d + x * big).normalized() * 0.99], [c, c, c], Vector3.UP)
		s._leaf_part([(d - x * big).normalized() * 0.99, (d + x * big).normalized() * 0.99, (d - up * big).normalized() * 0.99], [c, c, c], Vector3.UP)
	return s
